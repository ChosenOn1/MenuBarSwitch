// Standalone tests. No SystemMenuBarStore instance or system notifications.
private final class FakeStore: MenuBarStore {
    var current: MenuBarValues
    var responses: [(reportedSuccess: Bool, actual: MenuBarValues)] = []
    var externalBeforeWrite: [Int: MenuBarValues] = [:]
    var writes: [MenuBarValues] = []
    var notifications: [MenuBarValues] = []

    init(_ values: MenuBarValues) { current = values }
    func read() -> MenuBarValues { current }
    func notifySystem() { notifications.append(current) }

    func write(_ values: MenuBarValues, replacing expected: MenuBarValues) throws -> Bool {
        if let external = externalBeforeWrite[writes.count] { current = external }
        guard current == expected else { throw ChangeError.conflict }
        writes.append(values)
        guard !responses.isEmpty else {
            current = values
            return true
        }
        let result = responses.removeFirst()
        current = result.actual
        return result.reportedSuccess
    }
}

@main
enum MenuBarTests {
    static func main() throws {
        let modes: [(MenuBarMode, MenuBarValues)] = [
            (.alwaysHide,       .init(visible: false, hideDesktop: true,  option: 0)),
            (.hideOnDesktop,    .init(visible: true,  hideDesktop: true,  option: 1)),
            (.hideInFullScreen, .init(visible: false, hideDesktop: false, option: 2)),
            (.neverHide,        .init(visible: true,  hideDesktop: false, option: 3))
        ]
        let hide = modes[2].1, show = modes[3].1
        for (mode, original) in modes {
            precondition(mode.rawValue == original.option && original.mode == mode)
            var flagsOnly = original
            flagsOnly.option = nil
            precondition(flagsOnly.mode == mode)
            let optionOnly = MenuBarValues(visible: nil, hideDesktop: nil, option: original.option)
            precondition(optionOnly.mode == (mode.hidesOnDesktop ? .alwaysHide : .hideInFullScreen))
            for target in [show, hide] {
                let store = FakeStore(original)
                let writer = MenuBarWriter(store: store)
                let didWrite = try writer.apply(show: target == show)
                let repeated = try writer.apply(show: target == show)
                precondition(didWrite == (original != target) && !repeated)
                let changes = original == target ? [] : [target]
                precondition(store.current == target && store.writes == changes)
                precondition(store.notifications == changes)
            }
        }

        let missing = MenuBarValues(visible: nil, hideDesktop: nil, option: nil)
        precondition(missing.mode == .hideInFullScreen)
        precondition(MenuBarValues(visible: nil, hideDesktop: nil, option: 99).mode == .hideInFullScreen)
        // The sandboxed control only sees the global flags. The host must agree
        // about full-screen visibility even if the control-center option is stale.
        for visible: Bool? in [true, false, nil] {
            for desktop: Bool? in [true, false, nil] {
                let control = MenuBarValues(visible: visible, hideDesktop: desktop, option: nil)
                precondition(control.mode.showsInFullScreen == (visible ?? false))
                for option: Int? in [0, 1, 2, 3, nil, 99] {
                    let host = MenuBarValues(visible: visible, hideDesktop: desktop, option: option)
                    precondition(host.mode.showsInFullScreen == control.mode.showsInFullScreen)
                }
            }
        }
        let stale = FakeStore(.init(visible: true, hideDesktop: false, option: 2))
        precondition(stale.current.mode == .neverHide)
        let repaired = try MenuBarWriter(store: stale).apply(show: true)
        precondition(repaired && stale.writes == [show] && stale.notifications == [show])

        // Simulate a failed sync, a partial write, and a false success on readback.
        let partial = MenuBarValues(visible: nil, hideDesktop: nil, option: 3)
        func expectFailure(_ results: [(Bool, MenuBarValues)], _ expected: ChangeError,
                           writes: [MenuBarValues], final: MenuBarValues) throws {
            let store = FakeStore(missing)
            store.responses = results
            do {
                try MenuBarWriter(store: store).apply(show: true)
                fatalError("Expected \(expected)")
            } catch let error as ChangeError {
                precondition(error == expected && store.current == final)
                precondition(store.writes == writes && store.responses.isEmpty)
                precondition(store.notifications == (writes.count == 1 ? [] : [final]))
            }
        }
        try expectFailure([(false, missing)], .rejected, writes: [show], final: missing)
        try expectFailure([(false, show)], .rejected, writes: [show, missing], final: missing)
        for reportedSuccess in [false, true] {
            try expectFailure([(reportedSuccess, partial)], .rejected, writes: [show, missing], final: missing)
            try expectFailure([(false, partial), (reportedSuccess, partial)], .incomplete,
                              writes: [show, missing], final: partial)
        }

        // A foreign value in either domain must never be rolled back to a stale snapshot.
        func expectConflict(_ external: MenuBarValues, after results: [(Bool, MenuBarValues)],
                            beforeWrite: Int? = nil) throws {
            let store = FakeStore(hide)
            store.responses = results
            if let beforeWrite { store.externalBeforeWrite[beforeWrite] = external }
            do {
                try MenuBarWriter(store: store).apply(show: true)
                fatalError("Expected a conflicting change")
            } catch ChangeError.conflict {
                precondition(store.current == external && store.responses.isEmpty)
                precondition(store.writes == Array([show, hide].prefix(results.count)))
                precondition(store.notifications.isEmpty)
            }
        }
        let external = modes[1].1
        // Another process changed the mode after the menu bar read its target.
        let raced = FakeStore(external)
        do {
            try MenuBarWriter(store: raced).apply(show: true, basedOn: hide)
            fatalError("A stale toggle must not overwrite an external change")
        } catch ChangeError.conflict {
            precondition(raced.writes.isEmpty && raced.notifications.isEmpty && raced.current == external)
        }
        let optionChanged = MenuBarValues(visible: true, hideDesktop: false, option: 1)
        let desktopChanged = MenuBarValues(visible: true, hideDesktop: true, option: 3)
        let optionWritten = MenuBarValues(visible: false, hideDesktop: false, option: 3)
        try expectConflict(external, after: [], beforeWrite: 0)
        for success in [false, true] {
            for changed in [external, optionChanged, desktopChanged] {
                try expectConflict(changed, after: [(success, changed)])
            }
            try expectConflict(external, after: [(success, optionWritten)], beforeWrite: 1)
            try expectConflict(external, after: [(false, show), (success, external)])
        }
        print("PASS: modes, idempotent writes, 54 host/control combinations, repair, rollback and concurrent changes")
    }
}

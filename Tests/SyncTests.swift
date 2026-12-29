import Foundation
import ServiceManagement

private final class MockPreferences: MenuBarStore {
    var values = MenuBarValues.target(show: true)
    var writeCount = 0
    var notificationCount = 0
    var rejectWrites = false

    func read() -> MenuBarValues { values }
    func notifySystem() { notificationCount += 1 }
    func write(_ values: MenuBarValues, replacing expected: MenuBarValues) -> Bool {
        precondition(self.values == expected)
        writeCount += 1
        if rejectWrites { return false }
        self.values = values
        return true
    }
}

private final class MockLoginItem: LoginItemService {
    var status: SMAppService.Status = .notRegistered
    var failure: NSError?
    var requests: [Bool] = []

    func register() throws {
        requests.append(true)
        if let failure { throw failure }
        status = .enabled
    }

    func unregister() throws {
        requests.append(false)
        if let failure { throw failure }
        status = .notRegistered
    }
}

@main
enum SyncTests {
    @MainActor
    static func testDeferredControlReload() throws {
        for initial in [true, false] {
            let store = MockPreferences()
            store.values = .target(show: initial)
            let model = MenuBarController(store: store, loginItem: MockLoginItem(),
                                          itemDefaults: nil, reload: {})
            // The archived control still shows the state before the menu click.
            try model.toggleFromMenuBar()
            model.refresh()
            try model.handleControl(!initial, snapshotID: "old", displayed: initial)
            precondition(store.values == .target(show: initial) && store.writeCount == 2)
            try model.handleControl(!initial, snapshotID: "old", displayed: initial)
            precondition(store.values == .target(show: initial) && store.writeCount == 2)

            // A fresh presentation must still respond to the same target.
            try model.handleControl(!initial, snapshotID: "fresh", displayed: initial)
            precondition(store.values == .target(show: !initial) && store.writeCount == 3)
            try model.toggleFromMenuBar()
            try model.handleControl(!initial, snapshotID: "fresh", displayed: initial)
            precondition(store.values == .target(show: initial) && store.writeCount == 4)
            try model.handleControl(!initial, snapshotID: "latest", displayed: initial)
            precondition(store.values == .target(show: !initial) && store.writeCount == 5)

            // External changes and legacy requests must not trigger a blind toggle.
            try model.toggleFromMenuBar()
            store.values = .target(show: !initial)
            model.refresh()
            try model.handleControl(!initial, snapshotID: "external", displayed: initial)
            precondition(store.writeCount == 6)
            try model.toggleFromMenuBar()
            try model.handleControl(initial, snapshotID: nil, displayed: nil)
            precondition(store.values == .target(show: initial) && store.writeCount == 7)
        }
        print("PASS: deferred control reload, fresh and duplicate requests, external and legacy values")
    }

    @MainActor
    static func main() throws {
        try testDeferredControlReload()
        let store = MockPreferences()
        let login = MockLoginItem()
        var reloads = 0
        let model = MenuBarController(store: store, loginItem: login, itemDefaults: nil,
                                      reload: { reloads += 1 })
        func check(_ mode: MenuBarMode, writes: Int, refreshes: Int) {
            precondition(model.mode == mode && store.values.mode == mode)
            precondition(store.writeCount == writes && store.notificationCount == writes)
            precondition(reloads == refreshes)
        }
        check(.neverHide, writes: 0, refreshes: 0)

        // WidgetKit sends the requested value. Retrying it must not invert the state.
        try model.setVisible(true)
        check(.neverHide, writes: 0, refreshes: 0)
        try model.setVisible(false)
        check(.hideInFullScreen, writes: 1, refreshes: 1)
        try model.setVisible(false)
        check(.hideInFullScreen, writes: 1, refreshes: 1)
        try model.setVisible(true)
        check(.neverHide, writes: 2, refreshes: 2)

        // Duplicate external notifications should trigger only one control reload.
        store.values = .target(show: false)
        model.refresh()
        model.refresh()
        check(.hideInFullScreen, writes: 2, refreshes: 3)

        // The preference may already have changed before a control request arrives.
        store.values = .target(show: true)
        try model.setVisible(true)
        check(.neverHide, writes: 2, refreshes: 4)
        store.values = .init(visible: true, hideDesktop: true, option: 1)
        model.refresh()
        check(.hideOnDesktop, writes: 2, refreshes: 5)
        try model.setVisible(false)
        check(.hideInFullScreen, writes: 3, refreshes: 6)
        precondition(store.values == .target(show: false))

        // Alternate between a menu bar click and an explicit Control Center value.
        try model.toggleFromMenuBar()
        check(.neverHide, writes: 4, refreshes: 7)
        try model.setVisible(true)
        check(.neverHide, writes: 4, refreshes: 7)
        try model.setVisible(false)
        check(.hideInFullScreen, writes: 5, refreshes: 8)
        try model.toggleFromMenuBar()
        check(.neverHide, writes: 6, refreshes: 9)
        try model.toggleFromMenuBar()
        try model.setVisible(false)
        check(.hideInFullScreen, writes: 7, refreshes: 10)

        // A click can precede delivery of an external change notification.
        // Invert the live preference, even if this returns to the cached mode.
        for liveMode in MenuBarMode.allCases {
            let actual = MenuBarValues(visible: liveMode.showsInFullScreen,
                                       hideDesktop: liveMode.hidesOnDesktop,
                                       option: liveMode.rawValue)
            let target = MenuBarValues.target(show: !liveMode.showsInFullScreen)
            store.values = target
            model.refresh()
            let before = store.writeCount
            let beforeClick = reloads
            store.values = actual
            try model.toggleFromMenuBar()
            precondition(store.values == target && model.mode == target.mode)
            precondition(reloads == beforeClick + 1)
            try model.setVisible(target.mode.showsInFullScreen)
            model.refresh()
            check(target.mode, writes: before + 1, refreshes: beforeClick + 1)
        }

        // A failed write needs one reload whether or not the cached mode is stale.
        store.rejectWrites = true
        for stale in [false, true] {
            if stale { store.values = .target(show: !model.mode.showsInFullScreen) }
            let before = reloads
            do {
                try model.toggleFromMenuBar()
                fatalError("Expected rejected write")
            } catch {
                precondition(model.problem != nil && model.mode == store.values.mode)
                model.refresh()
                precondition(reloads == before + 1)
            }
        }
        store.rejectWrites = false
        try model.setVisible(model.mode.showsInFullScreen)
        precondition(model.problem == nil)

        // Approval can be withdrawn in System Settings. Cancellation must not
        // register the app again or modify a menu bar preference.
        let priorWrites = store.writeCount
        let priorReloads = reloads
        login.status = .requiresApproval
        model.refreshSettings()
        precondition(model.loginStatus == .requiresApproval)
        model.changeLogin(false)
        precondition(login.requests == [false] && model.loginStatus == .notRegistered)

        login.failure = NSError(domain: SMAppServiceErrorDomain, code: Int(kSMErrorInvalidSignature))
        model.changeLogin(true)
        model.refreshSettings()
        precondition(model.problem?.contains("签名") == true)
        login.status = .enabled
        model.refreshSettings()
        precondition(model.problem == nil && model.loginStatus == .enabled)

        // Suppress errors when the desired status was already set externally.
        login.status = .notRegistered
        login.failure = NSError(domain: SMAppServiceErrorDomain, code: Int(kSMErrorJobNotFound))
        model.changeLogin(false)
        precondition(model.problem == nil && model.loginStatus == .notRegistered)
        login.status = .enabled
        login.failure = NSError(domain: SMAppServiceErrorDomain, code: Int(kSMErrorAlreadyRegistered))
        model.changeLogin(true)
        precondition(model.problem == nil && model.loginStatus == .enabled)

        login.status = .requiresApproval
        login.failure = NSError(domain: SMAppServiceErrorDomain, code: Int(kSMErrorLaunchDeniedByUser))
        model.changeLogin(true)
        precondition(model.problem == nil && model.loginStatus == .requiresApproval)
        model.changeLogin(false)
        precondition(model.problem?.contains("权限") == true)
        login.failure = nil
        model.changeLogin(false)
        precondition(model.problem == nil && model.loginStatus == .notRegistered)
        precondition(store.writeCount == priorWrites && reloads == priorReloads)
        print("PASS: manual toggles, idempotent retries, external changes, one reload per write or failure, login approval and recovery")
    }
}

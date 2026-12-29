import Foundation

protocol MenuBarStore {
    func read() -> MenuBarValues
    func write(_ values: MenuBarValues, replacing expected: MenuBarValues) throws -> Bool
    func notifySystem()
}

enum ChangeError: LocalizedError {
    case rejected, incomplete, conflict
    var errorDescription: String? {
        switch self {
        case .rejected: "切换失败，已保留原设置。请检查系统设置中的「菜单栏」。"
        case .incomplete: "未能完整写入或恢复设置，请在系统设置中检查「菜单栏」。"
        case .conflict: "菜单栏设置与预期不符，已停止写入。请检查系统设置中的「菜单栏」。"
        }
    }
}

private extension MenuBarValues {
    // The control-center option is written first, followed by both global flags.
    func withOption(_ value: Int?) -> Self {
        var copy = self
        copy.option = value
        return copy
    }
}

struct MenuBarWriter {
    let store: MenuBarStore

    /// No defaults are changed until an explicit status item or widget action.
    @discardableResult
    func apply(show: Bool, basedOn snapshot: MenuBarValues? = nil) throws -> Bool {
        let original = snapshot ?? store.read()
        let desired = MenuBarValues.target(show: show)
        guard original != desired else { return false }

        let written = try store.write(desired, replacing: original)
        let current = store.read()
        if written && current == desired {
            store.notifySystem()
            return true
        }
        if current == original { throw ChangeError.rejected }

        // Only our intermediate or final snapshot is eligible for rollback.
        // A newer change in either domain must survive even if our sync failed.
        guard current == original.withOption(desired.option) || current == desired else {
            throw ChangeError.conflict
        }
        let restored = try store.write(original, replacing: current)
        let final = store.read()
        guard final == original || final == current || final == current.withOption(original.option) else {
            throw ChangeError.conflict
        }
        store.notifySystem()
        throw restored && final == original ? ChangeError.rejected : ChangeError.incomplete
    }
}

struct SystemMenuBarStore: MenuBarStore {
    func read() -> MenuBarValues { MenuBarKeys.read() }

    func write(_ values: MenuBarValues, replacing expected: MenuBarValues) throws -> Bool {
        let user = kCFPreferencesCurrentUser
        let host = kCFPreferencesAnyHost
        // CFPreferences has no cross-domain compare-and-swap. Check immediately
        // before each domain update, including during a rollback.
        if values.option != expected.option {
            guard read() == expected else { throw ChangeError.conflict }
            CFPreferencesSetValue(MenuBarKeys.option as CFString, values.option.map(NSNumber.init(value:)),
                                  MenuBarKeys.controlDomain, user, host)
            guard CFPreferencesSynchronize(MenuBarKeys.controlDomain, user, host) else { return false }
        }
        var updates: [String: NSNumber] = [:]
        var removals: [String] = []
        func stage(_ key: String, _ old: Bool?, _ new: Bool?) {
            guard old != new else { return }
            if let new { updates[key] = NSNumber(value: new) }
            else { removals.append(key) }
        }
        stage(MenuBarKeys.desktop, expected.hideDesktop, values.hideDesktop)
        stage(MenuBarKeys.visible, expected.visible, values.visible)
        guard !updates.isEmpty || !removals.isEmpty else { return true }
        guard read() == expected.withOption(values.option) else { throw ChangeError.conflict }
        CFPreferencesSetMultiple(updates as CFDictionary, removals as CFArray,
                                 MenuBarKeys.globalDomain, user, host)
        return CFPreferencesSynchronize(MenuBarKeys.globalDomain, user, host)
    }

    func notifySystem() {
        for name in MenuBarKeys.notifications {
            DistributedNotificationCenter.default()
                .postNotificationName(name, object: nil, userInfo: nil, deliverImmediately: true)
        }
    }
}

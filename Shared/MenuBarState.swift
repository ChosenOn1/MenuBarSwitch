import Foundation

/// macOS stores the full-screen and desktop choices separately. Only explicit
/// user actions select a new pair. Reading either of the other two modes is safe.
enum MenuBarMode: Int, CaseIterable {
    case alwaysHide = 0, hideOnDesktop = 1, hideInFullScreen = 2, neverHide = 3

    var showsInFullScreen: Bool { self == .neverHide || self == .hideOnDesktop }
    var hidesOnDesktop: Bool { self == .alwaysHide || self == .hideOnDesktop }
    var symbol: String { showsInFullScreen ? "menubar.rectangle" : "menubar.arrow.up.rectangle" }

    static func selected(show: Bool) -> Self { show ? .neverHide : .hideInFullScreen }
}

struct MenuBarValues: Equatable {
    var visible: Bool?
    var hideDesktop: Bool?
    var option: Int?

    var mode: MenuBarMode {
        let fallback = option.flatMap(MenuBarMode.init(rawValue:)) ?? .hideInFullScreen
        // Only the host can read the Control Center domain. A missing global
        // flag must still give the host and sandboxed control the same value.
        let full = visible ?? false
        let desktop = hideDesktop ?? fallback.hidesOnDesktop
        if desktop { return full ? .hideOnDesktop : .alwaysHide }
        return .selected(show: full)
    }

    static func target(show: Bool) -> Self {
        .init(visible: show, hideDesktop: false, option: MenuBarMode.selected(show: show).rawValue)
    }
}

enum MenuBarKeys {
    static let visible = "AppleMenuBarVisibleInFullscreen"
    static let desktop = "_HIHideMenuBar"
    static let option = "AutoHideMenuBarOption"
    static let controlDomain = "com.apple.controlcenter" as CFString
    static let globalDomain = kCFPreferencesAnyApplication
    static let widgetKind = Bundle.main.object(forInfoDictionaryKey: "MenuBarControlKind") as? String
        ?? "io.github.ChosenOn1.MenuBarSwitch.FullScreen"
    static let notifications = [
        Notification.Name("AppleInterfaceMenuBarHidingChangedNotification"),
        Notification.Name("AppleInterfaceFullScreenMenuBarVisibilityChangedNotification")
    ]

    static func read() -> MenuBarValues {
        // The widget can read global preferences. It never needs to access
        // another app's preference domain or write to the user's settings.
        #if CONTROL_EXTENSION
        return MenuBarValues(visible: UserDefaults.standard.object(forKey: visible) as? Bool,
                             hideDesktop: UserDefaults.standard.object(forKey: desktop) as? Bool,
                             option: nil)
        #else
        let user = kCFPreferencesCurrentUser
        let host = kCFPreferencesAnyHost
        // Keep the flags in one domain snapshot, retaining missing keys for rollback.
        let flags = CFPreferencesCopyMultiple([visible, desktop] as CFArray, globalDomain,
                                              user, host) as NSDictionary
        let selection = CFPreferencesCopyValue(option as CFString, controlDomain, user, host)
        return MenuBarValues(visible: (flags[visible] as? NSNumber)?.boolValue,
                             hideDesktop: (flags[desktop] as? NSNumber)?.boolValue,
                             option: (selection as? NSNumber)?.intValue)
        #endif
    }
}

import AppKit
import Combine
import ServiceManagement
import WidgetKit

protocol LoginItemService {
    var status: SMAppService.Status { get }
    func register() throws
    func unregister() throws
}

extension SMAppService: LoginItemService {}

@MainActor
final class MenuBarController: ObservableObject {
    static let shared = MenuBarController()

    @Published private(set) var mode: MenuBarMode
    @Published private(set) var loginStatus: SMAppService.Status = .notRegistered
    @Published private var menuProblem: String?
    @Published private var loginProblem: String?
    var problem: String? {
        let messages = [menuProblem, loginProblem].compactMap { $0 }
        return messages.isEmpty ? nil : messages.joined(separator: "\n")
    }

    @Published var showsItem: Bool {
        didSet {
            guard showsItem != oldValue else { return }
            itemDefaults?.set(showsItem, forKey: Self.itemKey)
        }
    }

    private static let itemKey = "showStatusItem"
    private let writer: MenuBarWriter
    private let loginItem: LoginItemService
    private let itemDefaults: UserDefaults?
    private let reloadControl: () -> Void
    private var lastMenuChange: MenuBarValues?
    private struct ControlRequest: Equatable {
        let snapshotID: String
        let target: Bool
    }
    private var handled: [ControlRequest] = []

    init(store: MenuBarStore = SystemMenuBarStore(),
         loginItem: LoginItemService = SMAppService.mainApp,
         itemDefaults: UserDefaults? = .standard,
         reload: @escaping () -> Void = {
             ControlCenter.shared.reloadControls(ofKind: MenuBarKeys.widgetKind)
         }) {
        writer = MenuBarWriter(store: store)
        mode = store.read().mode
        self.loginItem = loginItem
        self.itemDefaults = itemDefaults
        reloadControl = reload
        showsItem = itemDefaults?.object(forKey: Self.itemKey) as? Bool ?? true
    }

    func startObserving() {
        for name in MenuBarKeys.notifications {
            DistributedNotificationCenter.default().addObserver(
                self, selector: #selector(externalChange), name: name, object: nil,
                suspensionBehavior: .deliverImmediately)
        }
        refresh(forceReload: true)
    }

    @objc private func externalChange(_ notification: Notification) {
        refresh()
    }

    func refresh(forceReload: Bool = false) {
        let snapshot = writer.store.read()
        if snapshot != lastMenuChange { lastMenuChange = nil }
        let current = snapshot.mode
        let changed = mode != current
        if changed {
            mode = current
            menuProblem = nil
        }
        if changed || forceReload { reloadControl() }
    }

    func refreshSettings() {
        refresh()
        let status = loginItem.status
        if status != loginStatus {
            loginStatus = status
            loginProblem = nil
        }
    }

    func toggleFromMenuBar() throws {
        // Check the same snapshot we inverted when committing the change.
        let snapshot = writer.store.read()
        let target = !snapshot.mode.showsInFullScreen
        try setVisible(target, basedOn: snapshot)
        lastMenuChange = .target(show: target)
    }

    func handleControl(_ value: Bool, snapshotID: String?, displayed: Bool?) throws {
        guard let snapshotID, let displayed else {
            // A control archived by an older version carries only the target.
            try setVisible(value)
            return
        }
        let request = ControlRequest(snapshotID: snapshotID, target: value)
        guard !handled.contains(request) else {
            refresh(forceReload: true)
            return
        }
        // macOS can defer reloading a hidden control. If our own menu click
        // already set its requested target, honor this new click exactly once.
        let live = writer.store.read()
        let stale = live == lastMenuChange && displayed != value && live.mode.showsInFullScreen == value
        try setVisible(stale ? !value : value, basedOn: live)
        handled.append(request)
        if handled.count > 16 { handled.removeFirst() }
    }

    func setVisible(_ show: Bool, basedOn snapshot: MenuBarValues? = nil) throws {
        menuProblem = nil
        lastMenuChange = nil
        do {
            // A write can restore the cached mode before an external change
            // notification arrives. The control still needs the final value.
            let changed = try writer.apply(show: show, basedOn: snapshot)
            refresh(forceReload: changed)
        } catch {
            refresh(forceReload: true)
            menuProblem = error.localizedDescription
            throw error
        }
    }

    func changeLogin(_ enabled: Bool) {
        loginProblem = nil
        do {
            if enabled {
                try loginItem.register()
            } else {
                try loginItem.unregister()
            }
        } catch {
            // A concurrent change in System Settings may have completed the request.
            loginStatus = loginItem.status
            if enabled && (loginStatus == .enabled || loginStatus == .requiresApproval) { return }
            if !enabled && loginStatus == .notRegistered { return }
            loginProblem = Self.loginFailure(error as NSError, enabling: enabled)
            return
        }
        loginStatus = loginItem.status
    }

    private static func loginFailure(_ error: NSError, enabling: Bool) -> String {
        if error.domain == SMAppServiceErrorDomain {
            switch error.code {
            case Int(kSMErrorInvalidSignature):
                return "应用签名无效，无法更改登录项。"
            case Int(kSMErrorLaunchDeniedByUser), Int(kSMErrorAuthorizationFailure):
                return "没有更改登录项的权限，请在「系统设置」中检查登录项。"
            case Int(kSMErrorJobNotFound):
                return "找不到登录项，请在「系统设置」中检查。"
            case Int(kSMErrorAlreadyRegistered):
                return "登录项已注册，请在「系统设置」中检查。"
            default: break
            }
        }
        let action = enabling ? "注册" : "取消注册"
        return "无法\(action)登录项。\(error.localizedDescription)"
    }
}

import AppIntents

struct SetMenuBarIntent: SetValueIntent {
    static let title: LocalizedStringResource = "全屏显示菜单栏"
    static var isDiscoverable: Bool { false }
    static var supportedModes: IntentModes { .background }
    static var allowedExecutionTargets: IntentExecutionTargets { .main }

    @Parameter(title: "在全屏应用中显示菜单栏")
    var value: Bool

    @Parameter(title: "控件状态标识")
    var snapshotID: String?

    @Parameter(title: "控件显示的状态")
    var displayed: Bool?

    init() {}

    init(snapshotID: String, displayed: Bool) {
        self.snapshotID = snapshotID
        self.displayed = displayed
    }

    @MainActor
    func perform() async throws -> IntentResultContainer<Never, Never, Never, Never> {
        #if HOST_APP
        try MenuBarController.shared.handleControl(value, snapshotID: snapshotID, displayed: displayed)
        return .result()
        #else
        throw AppIntentError(description: "请打开「顶栏开关」后重试。")
        #endif
    }
}

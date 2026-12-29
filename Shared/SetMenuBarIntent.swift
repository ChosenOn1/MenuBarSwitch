import AppIntents

struct SetMenuBarIntent: SetValueIntent {
    static let title: LocalizedStringResource = "全屏显示菜单栏"
    static var isDiscoverable: Bool { false }
    static var supportedModes: IntentModes { .background }
    static var allowedExecutionTargets: IntentExecutionTargets { .main }

    @Parameter(title: "在全屏应用中显示菜单栏")
    var value: Bool

    @MainActor
    func perform() async throws -> IntentResultContainer<Never, Never, Never, Never> {
        #if HOST_APP
        // Set the requested value, don't invert cached state on delivery.
        try MenuBarController.shared.setVisible(value)
        return .result()
        #else
        throw AppIntentError(description: "请打开「顶栏开关」后重试。")
        #endif
    }
}

import AppIntents
import Foundation

// Compile the real intent in isolation. Stop before touching any OS preferences.
@MainActor
final class MenuBarController {
    static let shared = MenuBarController()
    private(set) var requests: [Bool] = []
    func handleControl(_ value: Bool, snapshotID: String?, displayed: Bool?) throws {
        if requests.isEmpty {
            precondition(snapshotID == nil && displayed == nil)
        } else {
            precondition(snapshotID == "render-1" && displayed == !value)
        }
        requests.append(value)
    }
}

@main
enum IntentTests {
    @MainActor
    static func main() async throws {
        precondition(SetMenuBarIntent.allowedExecutionTargets == .main)
        precondition(SetMenuBarIntent.supportedModes == .background)
        precondition(!SetMenuBarIntent.isDiscoverable)
        let states = [true, false, false, true]
        for (index, state) in states.enumerated() {
            let intent = index == 0 ? SetMenuBarIntent() : SetMenuBarIntent(snapshotID: "render-1", displayed: !state)
            intent.value = state
            _ = try await intent.perform()
        }
        precondition(MenuBarController.shared.requests == states)
        print("PASS: the background intent forwards explicit values to the host")
    }
}

import AppIntents
import Foundation

// Compile the real intent in isolation. Stop before touching any OS preferences.
@MainActor
final class MenuBarController {
    static let shared = MenuBarController()
    private(set) var requests: [Bool] = []
    func setVisible(_ value: Bool) throws { requests.append(value) }
}

@main
enum IntentTests {
    @MainActor
    static func main() async throws {
        precondition(SetMenuBarIntent.allowedExecutionTargets == .main)
        precondition(SetMenuBarIntent.supportedModes == .background)
        precondition(!SetMenuBarIntent.isDiscoverable)
        let states = [true, false, false, true]
        for state in states {
            let intent = SetMenuBarIntent()
            intent.value = state
            _ = try await intent.perform()
        }
        precondition(MenuBarController.shared.requests == states)
        print("PASS: the background intent forwards explicit values to the host")
    }
}

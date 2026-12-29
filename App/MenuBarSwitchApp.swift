import AppKit
import Combine
import SwiftUI

@main
@MainActor
final class MenuBarSwitchApp: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let model = MenuBarController.shared
    private var item: NSStatusItem?
    private var itemVisibility: NSKeyValueObservation?
    private var settings: NSWindow?
    private var subscriptions = Set<AnyCancellable>()

    static func main() {
        let delegate = MenuBarSwitchApp()
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        model.$showsItem.removeDuplicates().sink { [weak self] shown in
            self?.setItemVisible(shown)
        }.store(in: &subscriptions)
        model.$mode.removeDuplicates().sink { [weak self] mode in
            self?.updateIcon(mode)
        }.store(in: &subscriptions)
        model.startObserving()
        // Only a regular, interactive launch should open settings. An intent
        // from Control Center must be able to launch the agent silently.
        if let event = NSAppleEventManager.shared().currentAppleEvent,
           event.eventID == kAEOpenApplication,
           !isBackgroundLaunch(event) {
            showSettings()
        }
    }

    private func isBackgroundLaunch(_ event: NSAppleEventDescriptor) -> Bool {
        let reason = event.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue
        return reason == keyAELaunchedAsLogInItem || reason == keyAELaunchedAsServiceItem
            || event.paramDescriptor(forKeyword: keyAELaunchedAsLogInItem) != nil
            || event.paramDescriptor(forKeyword: keyAELaunchedAsServiceItem) != nil
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettings()
        return false
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        model.refreshSettings()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    private func setItemVisible(_ shown: Bool) {
        // Reuse the same item across every off/on cycle and settings reopen.
        if shown && item == nil {
            let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            item = statusItem
            statusItem.behavior = .removalAllowed
            statusItem.button?.target = self
            statusItem.button?.action = #selector(statusClicked(_:))
            statusItem.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
            updateIcon(model.mode)
            // Command-dragging the item out should also turn off its setting.
            itemVisibility = statusItem.observe(\.isVisible) { [weak self] _, _ in
                Task { @MainActor [weak self] in
                    guard let self, let item = self.item,
                          self.model.showsItem != item.isVisible else { return }
                    self.model.showsItem = item.isVisible
                }
            }
        }
        if let item, item.isVisible != shown { item.isVisible = shown }
    }

    private func updateIcon(_ mode: MenuBarMode) {
        guard let button = item?.button else { return }
        let current = mode.showsInFullScreen ? "全屏时常显" : "全屏时自动隐藏"
        let image = NSImage(systemSymbolName: mode.symbol, accessibilityDescription: current)
        image?.isTemplate = true
        button.image = image
        button.toolTip = "顶栏开关 · " + current + "\n点按切换，右键打开菜单"
        button.setAccessibilityLabel("全屏显示菜单栏")
        button.setAccessibilityValue(mode.showsInFullScreen ? "已开启" : "已关闭")
    }

    @objc private func statusClicked(_ button: NSStatusBarButton) {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            let menu = NSMenu()
            let preferences = menu.addItem(withTitle: "设置…", action: #selector(showSettings), keyEquivalent: ",")
            preferences.target = self
            preferences.image = NSImage(systemSymbolName: "gearshape", accessibilityDescription: nil)
            menu.addItem(.separator())
            let quit = menu.addItem(withTitle: "退出顶栏开关", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
            quit.target = NSApp
            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 4), in: button)
            return
        }
        guard event?.modifierFlags.contains(.command) != true else { return }
        do { try model.toggleFromMenuBar() }
        catch { showSettings() }
    }

    @objc private func showSettings() {
        model.refreshSettings()
        if settings == nil {
            let hosted = NSHostingController(rootView: SettingsView(model: model))
            hosted.sizingOptions = .preferredContentSize
            let window = NSWindow(contentViewController: hosted)
            window.title = "顶栏开关"
            window.styleMask = [.titled, .closable, .miniaturizable]
            window.isReleasedWhenClosed = false
            window.isRestorable = false
            window.delegate = self
            window.titlebarAppearsTransparent = true
            window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
            window.setContentSize(hosted.view.fittingSize)
            window.center()
            settings = window
        }
        NSApp.activate()
        settings?.deminiaturize(nil)
        settings?.makeKeyAndOrderFront(nil)
    }

    func windowDidBecomeKey(_ notification: Notification) {
        model.refreshSettings()
    }

    func windowWillClose(_ notification: Notification) {
        NSApp.hide(nil)
    }
}

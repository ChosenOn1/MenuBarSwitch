import AppIntents
import SwiftUI
import WidgetKit

@main
struct MenuBarControls: WidgetBundle {
    var body: some Widget {
        FullScreenControl()
    }
}

struct FullScreenControl: ControlWidget {
    struct Provider: ControlValueProvider {
        var previewValue: Bool { true }
        func currentValue() async throws -> Bool {
            MenuBarKeys.read().mode.showsInFullScreen
        }
    }

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: MenuBarKeys.widgetKind, provider: Provider()) { visible in
            ControlWidgetToggle("全屏显示菜单栏", isOn: visible, action: SetMenuBarIntent()) { on in
                Label(on ? "始终显示" : "全屏时自动隐藏",
                      systemImage: MenuBarMode.selected(show: on).symbol)
            }
            .tint(.orange)
        }
        .displayName("全屏显示菜单栏")
        .description("在全屏应用中切换常显和自动隐藏。桌面上始终显示菜单栏。")
    }
}

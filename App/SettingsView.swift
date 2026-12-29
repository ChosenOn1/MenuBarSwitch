import AppKit
import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @ObservedObject var model: MenuBarController
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            FullScreenPreview(mode: model.mode)
            VStack(spacing: 0) {
                row("menubar.rectangle", .blue, "显示菜单栏图标", "左键切换常显和自动隐藏，右键打开设置或退出。") {
                    Toggle("显示菜单栏图标", isOn: $model.showsItem)
                        .labelsHidden().toggleStyle(.switch)
                }
                Divider().padding(.leading, 54)
                row("switch.2", .orange, "控制中心", "在「编辑控制」中添加「全屏显示菜单栏」。") {
                    EmptyView()
                }
                Divider().padding(.leading, 54)
                row("power", .indigo, "登录时启动",
                    model.loginStatus == .requiresApproval ? "已注册，等待批准。" : "启动时保留当前的菜单栏设置。") {
                    if model.loginStatus == .requiresApproval {
                        HStack(spacing: 8) {
                            Button("取消注册") { model.changeLogin(false) }
                            Button("前往系统设置…") { SMAppService.openSystemSettingsLoginItems() }
                        }
                        .controlSize(.small)
                        .fixedSize()
                    } else {
                        Toggle("登录时启动", isOn: Binding(
                            get: { model.loginStatus == .enabled },
                            set: model.changeLogin
                        )).labelsHidden().toggleStyle(.switch)
                    }
                }
            }
            .background(.background.opacity(scheme == .dark ? 0.38 : 0.68), in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.primary.opacity(0.08), lineWidth: 1))

            if let problem = model.problem {
                Label(problem, systemImage: "exclamationmark.triangle.fill")
                    .font(.callout).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 8) {
                Image(systemName: "info.circle")
                Text(model.showsItem ? "仅在点按开关时切换" : "重新打开应用可返回设置")
                Spacer()
                Button("退出顶栏开关") { NSApp.terminate(nil) }
                    .keyboardShortcut("q", modifiers: .command)
                    .controlSize(.regular)
            }
            .font(.callout).foregroundStyle(.secondary)
            .padding(.horizontal, 2)
        }
        .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 18)
        .frame(width: 458)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func row<Accessory: View>(_ icon: String, _ color: Color, _ name: String, _ detail: String,
                                       @ViewBuilder accessory: () -> Accessory) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .medium)).foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(color.gradient, in: RoundedRectangle(cornerRadius: 8))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(name).font(.system(size: 13, weight: .medium))
                Text(detail).font(.system(size: 12)).lineSpacing(2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            accessory()
        }
        .padding(.horizontal, 14).padding(.vertical, 13)
    }
}

/// A live illustration of the menu bar, never a captured desktop.
private struct FullScreenPreview: View {
    let mode: MenuBarMode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var visible: Bool { mode.showsInFullScreen }
    private var caption: String {
        if mode.hidesOnDesktop { return "当前桌面也会自动隐藏菜单栏" }
        return visible ? "桌面和全屏应用中都能看到菜单栏" : "将指针移到屏幕顶部即可查看"
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Landscape()
            HStack(spacing: 7) {
                Image(systemName: "menubar.rectangle").font(.system(size: 13, weight: .medium))
                ForEach([27, 17, 18], id: \.self) { n in
                    Capsule().frame(width: CGFloat(n), height: 3).opacity(0.76)
                }
                Spacer()
                Image(systemName: "wifi")
                Image(systemName: "battery.100percent")
                Image(systemName: "switch.2")
            }
            .padding(.horizontal, 13).frame(height: 24)
            .font(.system(size: 10, weight: .semibold))
            .background(.white.opacity(0.20))
            .offset(y: visible ? 0 : -27)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text(visible ? "全屏时常显" : "全屏时自动隐藏")
                    .font(.system(size: 23, weight: .semibold))
                Text(caption).font(.system(size: 12.5)).opacity(0.90)
            }
            .shadow(color: .black.opacity(0.18), radius: 3, y: 1)
            .padding(.leading, 20).padding(.top, 52)
        }
        .foregroundStyle(.white).frame(height: 135)
        .clipShape(RoundedRectangle(cornerRadius: 17))
        .overlay(RoundedRectangle(cornerRadius: 17).strokeBorder(.white.opacity(0.16)))
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.22), value: visible)
        .accessibilityElement(children: .combine)
    }
}

private struct Landscape: View {
    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            let bounds = CGRect(origin: .zero, size: size)
            let sun = CGPoint(x: w * 0.797, y: h * 0.64)
            func rgb(_ hex: Int) -> Color {
                Color(red: Double(hex >> 16) / 255, green: Double((hex >> 8) & 255) / 255,
                      blue: Double(hex & 255) / 255)
            }
            context.fill(Path(bounds), with: .radialGradient(
                Gradient(colors: [rgb(0xffd09a), rgb(0xfc9071), rgb(0x9c72bd), rgb(0x4651a0), rgb(0x192353)]),
                center: sun, startRadius: 8, endRadius: w * 0.77))
            for i in 1...19 {
                let point = CGPoint(x: CGFloat((i * 89) % 401), y: CGFloat((i * 37) % 64) + 3)
                let r: CGFloat = i % 3 == 0 ? 1.7 : 1
                context.fill(Path(ellipseIn: CGRect(origin: point, size: CGSize(width: r, height: r))),
                             with: .color(.white.opacity(0.55)))
            }
            context.fill(Path(ellipseIn: .init(x: sun.x - 22, y: sun.y - 22, width: 44, height: 44)),
                         with: .linearGradient(Gradient(colors: [rgb(0xfff5cf), rgb(0xffc489)]),
                          startPoint: CGPoint(x: sun.x, y: sun.y - 22), endPoint: CGPoint(x: sun.x, y: sun.y + 22)))
            func ridge(_ points: [(CGFloat, CGFloat)], _ start: Int, _ end: Int) {
                var path = Path()
                path.move(to: CGPoint(x: 0, y: h))
                for (x,y) in points { path.addLine(to: CGPoint(x: w*x, y: h*y)) }
                path.addLine(to: CGPoint(x: w, y: h))
                path.closeSubpath()
                context.fill(path, with: .linearGradient(Gradient(colors: [rgb(start), rgb(end)]),
                    startPoint: .init(x: 0.42*w, y: 0), endPoint: .init(x: w, y: h)))
            }
            ridge([(0,0.71),(0.38,0.82),(0.5,0.72),(0.54,0.75),(0.61,0.61),(0.64,0.63),(0.71,0.76),
                   (0.75,0.74),(0.83,0.80),(0.98,0.54),(1,0.56)],0x343665,0xd77082)
            ridge([(0,0.74),(0.13,0.80),(0.29,0.86),(0.43,0.88),(0.53,0.81),(0.60,0.84),(0.69,0.75),
                   (0.75,0.83),(0.82,0.78),(0.88,0.69),(0.91,0.67),(1,0.52)],0x222a56,0x70528a)
            ridge([(0,0.85),(0.26,0.94),(0.48,0.91),(0.59,0.86),(0.67,0.89),(0.71,0.87),(0.79,0.91),
                   (0.87,0.82),(0.93,0.8),(1,0.66)],0x131d43,0x302e69)
        }
        .accessibilityHidden(true)
    }
}

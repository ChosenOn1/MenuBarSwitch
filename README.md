# 顶栏开关 · MenuBarSwitch

用菜单栏图标或控制中心开关，手动切换 Mac 全屏应用里的菜单栏。两个入口共享系统设置。应用只在点按开关时写入偏好，启动、退出和插拔显示器都不会改变当前选择。

支持 macOS 27 及以上版本。使用 Swift、AppKit、SwiftUI、WidgetKit 和 App Intents，无第三方依赖。

| 开关 | 桌面 | 全屏应用 |
| --- | --- | --- |
| 开 | 常显 | 常显 |
| 关 | 常显 | 自动隐藏，将指针移到顶部即可查看 |

## 使用

1. 从「应用程序」打开 MenuBarSwitch。应用有一个设置窗口，不在 Dock 显示。
2. 左键点按菜单栏图标切换模式，右键打开设置或退出。在设置中可以隐藏或恢复图标，也可以按住 ⌘ 把图标拖出菜单栏。
3. 打开控制中心，点「编辑控制」，添加「全屏显示菜单栏」。如果菜单栏已有应用图标，保留控制中心里的开关即可。
4. 需要登录时自动运行，可开启「登录时启动」。若系统需要批准，可前往系统设置或取消注册。隐藏图标后，重新打开应用即可返回设置。

### 常见问题

**菜单栏出现两个图标**
macOS 允许把控制中心控件单独固定到菜单栏。先在应用里关闭「显示菜单栏图标」，按住 ⌘ 把剩下的「全屏显示菜单栏」系统控件拖出菜单栏，再开启「显示菜单栏图标」。

**全屏窗口仍使用原来的布局**
部分应用自行管理全屏界面。可以退出全屏再进入。若系统原本设为桌面隐藏，应用会保留它，直到你主动切换到表格中的一种模式。

**如何移除**
关闭「登录时启动」或取消待批准的注册，在「编辑控制」中移除控件，再退出并移除应用。上次选择的全屏模式会保留，可以在「系统设置 → 菜单栏」调整。

## 从源码构建

使用 Xcode 27 或更高版本，打开 `MenuBarSwitch.xcodeproj`，选择 `MenuBarSwitch` 方案。也可以在仓库根目录运行以下命令。

```sh
xcodebuild -project MenuBarSwitch.xcodeproj -scheme MenuBarSwitch \
  -configuration Release -destination 'platform=macOS' \
  -derivedDataPath build build
```

产物在 `build/Build/Products/Release/MenuBarSwitch.app`。仓库默认使用本机临时签名。实测控制中心交互时，建议使用同一 Apple Development 证书签名主应用和嵌入的扩展。可以在 `Config/Local.xcconfig` 填入自己的信息后重新构建。这个文件已由 Git 忽略。

```xcconfig
MENUBAR_APP_ID = com.example.MenuBarSwitch
DEVELOPMENT_TEAM = YOUR_TEAM_ID
CODE_SIGN_IDENTITY = Apple Development
```

将示例标识和团队编号换成自己的值。主程序、扩展和控件标识由同一配置派生。升级时应保留原有标识和签名团队。更改标识可能需要重新添加控件或重新设置登录项。把构建出的应用拷贝到「应用程序」后打开，避免同时启动多个副本。

## 测试

```sh
./Tests/run-tests.sh
```

脚本用独立的 Swift 测试程序验证四种系统模式、缺失偏好、重复请求、两个入口的同步、写入冲突、失败回滚、登录项授权和后台意图传值，并检查控件扩展能否通过类型检查。测试不修改实际菜单栏设置或登录项。

安装后可再检查以下操作。

- 连续两次隐藏和恢复应用图标，确认菜单栏中只有一个应用图标。
- 先点菜单栏，再点控制中心，两个入口和设置窗口应一起变更，最后回到初始状态。
- 关闭设置窗口后重新打开，确认模式和登录启动状态保持不变。

## 实现与限制

- AppKit 只创建一个 `NSStatusItem`。WidgetKit 的 `ControlWidgetToggle` 用 `SetValueIntent` 将目标值交给主应用。主线程写入后回读并请求刷新，系统决定控件的实际绘制时间。
- 控制中心关闭时，macOS 可能延迟刷新。若上次操作来自菜单栏，控件还停留在旧画面，应用会根据当前状态处理这次点按。主进程会记住最近 16 个控件请求，防止重复投递导致再次切换。
- 全屏与桌面状态分别读取 `AppleMenuBarVisibleInFullscreen` 和 `_HIHideMenuBar`。主应用也维护 `com.apple.controlcenter` 中的 `AutoHideMenuBarOption`。如果全屏标记缺失，两个入口统一按全屏自动隐藏显示，读取时不会补写。
- 写入或回滚前会核对现值。检测到其他进程的改动时会停止并提示检查。两个偏好域之间没有原子事务，仍应避免同时运行自动切换脚本。
- 这些偏好键和变更通知属于 macOS 的实现细节。升级系统后建议重新验证。

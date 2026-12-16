import AppKit
import ServiceManagement
import Sparkle
import SwiftUI

struct SettingsSidebar: View {
    @ObservedObject var store: Store

    var body: some View {
        List(selection: Binding<String?>(get: { store.page }, set: { if let page = $0, page != store.page { store.page = page } })) {
            Section(store.text("切换器")) {
                destination("配置", "square.grid.2x2")
                destination("外观", "circle.lefthalf.filled")
                destination("静默模式", "moon")
            }
            Section(store.text("设置")) {
                destination("通用", "gearshape")
                destination("高级", "slider.horizontal.3")
            }
            Section {
                destination("用量", "chart.bar.xaxis")
                destination("关于", "info.circle")
            }
        }
        .listStyle(.sidebar)
        .accessibilityLabel(store.text("设置"))
    }

    private func destination(_ page: String, _ symbol: String) -> some View {
        Label(store.text(page), systemImage: symbol)
            .tag(page)
            .accessibilityIdentifier("quick.page." + page)
    }
}

struct ContentView: View {
    @ObservedObject var store: Store
    let updater: SPUUpdater

    var body: some View {
        Group {
            switch store.page {
            case "配置": ConfigurationView(store: store)
            case "静默模式": SilentAppsView(store: store)
            case "用量": UsageView(store: store)
            case "关于": about
            default:
                Form {
                    switch store.page {
                    case "外观": appearance
                    case "高级": advanced
                    default: general
                    }
                }
                .formStyle(.grouped)
            }
        }
        .id(store.page)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .environment(\.locale, store.language.locale)
        .onAppear { store.refreshLoginItemStatus() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            store.refreshLoginItemStatus()
        }
        .alert(store.text("提示"), isPresented: Binding(
            get: { !store.message.isEmpty },
            set: { if !$0 { store.message = "" } }
        )) {
            Button(store.text("好")) { store.message = "" }
        } message: {
            Text(store.message)
        }
    }

    private var general: some View {
        Group {
            Section(store.text("启动与菜单栏")) {
                Toggle(store.text("启用切换器"), isOn: $store.enabled)
                Toggle(store.text("显示菜单栏图标"), isOn: $store.saved.showStatus)
                Toggle(store.text("登录时启动"), isOn: Binding(
                    get: { store.loginItemStatus == .enabled || store.loginItemStatus == .requiresApproval },
                    set: { store.setLaunchAtLogin($0) }
                ))
                if store.loginItemStatus == .requiresApproval {
                    Text(store.text("已注册登录项，等待系统批准。请在系统设置的“登录项与扩展”中允许 quick 登录时启动。"))
                        .font(.callout).foregroundStyle(.secondary)
                    Button(store.text("打开登录项设置")) { SMAppService.openSystemSettingsLoginItems() }
                }
            }
            Section(store.text("语言")) {
                Picker(store.text("语言"), selection: Binding(get: { store.language }, set: { store.saved.language = $0 })) {
                    ForEach(AppLanguage.allCases, id: \.self) { Text($0.name).tag($0) }
                }
            }
            Section(store.text("系统权限")) {
                Label(
                    store.text(store.globalShortcutsAvailable ? "全局快捷键已就绪" : "长按显示浮层后，可使用按键切换"),
                    systemImage: store.globalShortcutsAvailable ? "checkmark.shield" : "keyboard"
                )
                Text(store.text("辅助功能授权后，可恢复并前置目标主窗口、设置键盘焦点，并直接使用快捷键；授权状态会自动更新。"))
                    .font(.callout).foregroundStyle(.secondary)
                Button(store.text("打开辅助功能设置")) {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
                }
            }
            Section(store.text("软件更新")) {
                UpdateControls(store: store, updater: updater)
            }
        }
    }

    private var appearance: some View {
        Group {
            Section {
                SwitcherPreview(store: store)
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
            } header: {
                Text(store.text("实时预览"))
            } footer: {
                Text(store.text("在工具栏中选择“预览切换器”，查看它在桌面上的实际效果。"))
            }
            Section(store.text("背景")) {
                Picker(store.text("背景透明度"), selection: Binding(
                    get: { store.saved.glassTransparency ?? .high },
                    set: { store.saved.glassTransparency = $0 }
                )) {
                    ForEach(GlassTransparency.allCases, id: \.self) { Text(store.text($0.rawValue)).tag($0) }
                }
                slider("大小", value: $store.saved.size, range: 0.3...1.5)
            }
            Section(store.text("位置")) {
                Picker(store.text("位置"), selection: $store.saved.position) {
                    ForEach(Placement.allCases, id: \.self) { Text(store.text($0.rawValue)).tag($0) }
                }
                slider("水平位置", value: $store.saved.x, range: 0...1)
                slider("垂直位置", value: $store.saved.y, range: 0...1)
                    .disabled(store.saved.position != .center)
                Button(store.text("还原默认")) {
                    store.saved.glassTransparency = .high
                    store.saved.size = Mechanics.overlaySize
                    store.saved.x = 0.5
                    store.saved.y = 0.5
                    store.saved.position = .center
                }
            }
        }
    }

    private var advanced: some View {
        Group {
            Section {
                Picker(store.text("按住"), selection: $store.saved.modifier) {
                    ForEach(ActivationKey.allCases, id: \.self) { Text(store.text($0.rawValue)).tag($0) }
                }
                slider("显示延迟（2.5 为从不显示）", value: $store.saved.delay, range: 0...Mechanics.neverDisplayDelay, seconds: true)
                slider("自动隐藏（0 为从不）", value: $store.saved.hideAfter, range: 0...15, seconds: true)
                Toggle(store.text("双击激活键以暂停或启用"), isOn: $store.saved.doublePress)
            } header: {
                Text(store.text("激活快捷键"))
            } footer: {
                if store.saved.modifier != .option {
                    Text(store.text("为避免快捷键冲突，浮层出现后才能选取应用。关闭浮层或允许静默直达时，请注意与系统快捷键的冲突。"))
                }
            }
            Section(store.text("切换行为")) {
                Toggle(store.text("App 已在最前时，再次切换会隐藏它"), isOn: $store.saved.hideFront)
                Toggle(store.text("在光标所在屏幕显示"), isOn: $store.saved.activeScreen)
            }
        }
    }

    private var about: some View {
        VStack(spacing: QuickLayout.spacing) {
            Image(nsImage: AppArtwork.icon)
                .resizable().frame(width: 80, height: 80)
                .accessibilityHidden(true)
            VStack(spacing: 5) {
                Text("quick").font(.title2.weight(.semibold))
                Text(store.text("版本 %@", Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1.2"))
                    .font(.callout).foregroundStyle(.secondary)
            }
            Text(store.text("按住激活键，再按对应字符，即可切换 App。"))
                .foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
        .padding(QuickLayout.pageInset)
    }

    private func slider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, seconds: Bool = false) -> some View {
        let display = value.wrappedValue.formatted(.number.precision(.fractionLength(2)).locale(store.language.locale))
        return LabeledContent(store.text(title)) {
            HStack(spacing: QuickLayout.spacing) {
                Slider(value: value, in: range) { Text(store.text(title)) }
                    .labelsHidden().frame(minWidth: 96, idealWidth: 150, maxWidth: 180)
                Text(seconds ? store.text("%@ 秒", display) : display)
                    .monospacedDigit().foregroundStyle(.secondary)
                    .frame(minWidth: seconds ? 55 : 30, alignment: .trailing)
                    .accessibilityHidden(true)
            }
        }
    }
}

private struct UpdateControls: View {
    @ObservedObject var store: Store
    let updater: SPUUpdater
    @State private var automatic = false
    @State private var canCheck = false

    var body: some View {
        Toggle(isOn: Binding(get: { automatic }, set: { updater.automaticallyChecksForUpdates = $0 })) {
            Text(store.text("自动检查更新"))
            Text(store.text("每天检查一次，安装前会征求你的确认。"))
        }
        Button(store.text("检查更新…")) { updater.checkForUpdates() }
            .disabled(!canCheck)
            .onReceive(updater.publisher(for: \.automaticallyChecksForUpdates)) { automatic = $0 }
            .onReceive(updater.publisher(for: \.canCheckForUpdates)) { canCheck = $0 }
    }
}

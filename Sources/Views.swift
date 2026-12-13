import SwiftUI
import Sparkle
import Combine
import AppKit
import ServiceManagement
import UniformTypeIdentifiers

private struct AppDrag: Codable, Transferable {
    let path: String
    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType:UTType(exportedAs:"local.craft.glassswitch.app-entry")).visibility(.ownProcess)
    }
}

struct AppTile: View {
    let entry: Entry; var language: AppLanguage = .simplifiedChinese; var scale = 0.7
    var body: some View {
        VStack(spacing:7) {
            Image(nsImage:NSWorkspace.shared.icon(forFile:entry.path))
                .resizable().interpolation(.high)
                .frame(width:56 + scale * 32,height:56 + scale * 32)
            Text(entry.name).font(.system(size:12,weight:.medium))
                .lineLimit(1).truncationMode(.middle).frame(maxWidth:.infinity)
            Text(entry.key.isEmpty ? "—" : entry.key)
                .font(.system(size:11,weight:.medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal,7).frame(minWidth:24,minHeight:17)
                .background(.primary.opacity(0.07),in:RoundedRectangle(cornerRadius:6))
        }
        .frame(width:74 + scale * 32).padding(.vertical,4).padding(.horizontal,2)
        .accessibilityElement(children:.ignore)
        .accessibilityLabel(entry.name)
        .accessibilityValue(entry.key.isEmpty ? "" : language.text("快捷键 %@",entry.key))
    }
}
struct SwitchBarGlass<Content: View>: NSViewRepresentable {
    var transparency: GlassTransparency
    var content: Content
    func makeNSView(context: Context) -> NSGlassEffectView {
        let glass = NSGlassEffectView()
        glass.cornerRadius = 26
        let hosting = NSHostingView(rootView:content)
        hosting.sizingOptions = []
        glass.contentView = hosting
        return glass
    }
    func updateNSView(_ glass: NSGlassEffectView, context: Context) {
        // Embed the icons inside the native material so AppKit composites one glass surface.
        (glass.contentView as? NSHostingView<Content>)?.rootView = content
        glass.style = transparency == .high ? .clear : .regular
        glass.tintColor = transparency == .low ? NSColor.windowBackgroundColor.withAlphaComponent(0.35) : nil
    }
}
struct SwitchBar: View {
    @ObservedObject var store: Store; var compact: Bool
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    private let shape = RoundedRectangle(cornerRadius:26,style:.continuous)
    var body: some View {
        if !compact {
            content
        } else if reduceTransparency || contrast == .increased {
            content
                .background(Color(nsColor:.windowBackgroundColor),in:shape)
                .overlay { shape.strokeBorder(.primary.opacity(contrast == .increased ? 0.5 : 0.12),lineWidth:1) }
        } else {
            SwitchBarGlass(transparency:store.saved.glassTransparency ?? .high,content:content)
                .frame(height:store.overlayHeight)
        }
    }
    private var content: some View {
        ScrollView(.horizontal,showsIndicators:false) {
            HStack(spacing:4) {
                if store.apps.isEmpty {
                    Text(store.text("暂无 App，请在设置中添加")).font(.callout).foregroundStyle(.secondary).frame(minWidth:260).frame(height:118)
                }
                ForEach(store.apps) { app in
                    AppTile(entry:app,language:store.language,scale:store.saved.size)
                }
            }.padding(.horizontal,10).padding(.vertical,6)
        }
        .frame(maxWidth:.infinity).frame(height:store.overlayHeight)
    }
}
struct SettingsBackdrop: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .sidebar
        view.blendingMode = .behindWindow
        view.state = .followsWindowActiveState
        return view
    }
    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}
struct SettingsGlass: ViewModifier {
    var cornerRadius: CGFloat = 22
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius:cornerRadius,style:.continuous)
        if reduceTransparency || contrast == .increased {
            content
                .background(Color(nsColor:.windowBackgroundColor),in:shape)
                .overlay { shape.strokeBorder(.primary.opacity(contrast == .increased ? 0.5 : 0.12),lineWidth:1) }
        } else {
            content
                .background(.white.opacity(0.06),in:shape)
                .glassEffect(.regular,in:shape)
                .overlay {
                    shape.strokeBorder(LinearGradient(colors:[.white.opacity(0.45),.white.opacity(0.08)],
                                                      startPoint:.topLeading,endPoint:.bottomTrailing),lineWidth:1)
                }
        }
    }
}
struct ContentView: View {
    @ObservedObject var store: Store
    let updater: SPUUpdater
    @State private var confirmClearUsage = false
    let pages = [("配置","square.grid.2x2"),("通用","gearshape"),("外观","paintpalette"),("高级","slider.horizontal.3"),("静默模式","moon"),("用量","chart.bar"),("关于","info.circle")]
    @FocusState var shortcutFocused: Bool
    @State var profileName=""
    var body: some View {
        HStack(spacing:0) {
            VStack(alignment:.leading,spacing:8) {
                HStack(spacing:10) {
                    Image(nsImage:AppArtwork.icon).resizable().frame(width:38,height:38)
                    VStack(alignment:.leading,spacing:3) {
                        Text("quick").font(.system(size:18,weight:.semibold))
                        Text(store.text("应用快捷切换")).font(.system(size:11)).foregroundStyle(.secondary)
                    }
                }.padding(.horizontal,10).padding(.top,12).padding(.bottom,20)
                ForEach(pages,id:\.0) { page,icon in
                    Button { store.page=page } label: {
                        Label {
                            Text(store.text(page)).frame(maxWidth:.infinity,alignment:.leading)
                        } icon: {
                            Image(systemName:icon).foregroundStyle(Color.accentColor).frame(width:20)
                        }
                        .font(.system(size:13,weight:store.page==page ? .semibold : .medium))
                        .padding(.horizontal,12).padding(.vertical,11)
                        .foregroundStyle(store.page == page ? .primary : .secondary)
                        .contentShape(RoundedRectangle(cornerRadius:12,style:.continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(store.text(page))
                    .accessibilityAddTraits(store.page == page ? .isSelected : [])
                }
                Spacer(minLength:20)
                HStack {
                    Circle().fill(store.enabled ? .green : .secondary).frame(width:6,height:6)
                    Text(store.text(store.enabled ? "已启用" : "已暂停")).font(.system(size:12,weight:.medium))
                    Spacer()
                    Toggle(store.text("启用切换器"),isOn:$store.enabled).labelsHidden().toggleStyle(.switch).controlSize(.mini)
                }.padding(.horizontal,10).padding(.vertical,8)
                Text(store.text("按住 %@ 即刻切换",store.saved.modifier.rawValue))
                    .font(.system(size:11)).foregroundStyle(.secondary).padding(.horizontal,10)
                Button { NSApp.terminate(nil) } label: {
                    Label(store.text("退出 quick"),systemImage:"power")
                        .font(.system(size:12,weight:.medium))
                        .frame(maxWidth:.infinity)
                        .padding(.vertical,4)
                }
                .buttonStyle(.glass)
                .controlSize(.regular)
                .accessibilityIdentifier("quick.quit")
                .help(store.text("退出 quick（⌘Q）"))
                .padding(.top,10)
            }
            .padding(14).frame(width:184)
            .modifier(SettingsGlass(cornerRadius:24))
            .padding(.leading,12).padding(.vertical,12)
            VStack(alignment:.leading,spacing:0) {
                HStack(alignment:.center,spacing:20) {
                    VStack(alignment:.leading,spacing:6) {
                        Text(store.text(store.page)).font(.system(size:26,weight:.bold))
                        Text(store.text(subtitle)).font(.system(size:12)).foregroundStyle(.secondary)
                    }
                    Spacer(minLength:0)
                    Button { if store.showing { store.endSession() } else { store.present() } } label: {
                        Label(store.text("预览切换器"),systemImage:"play.fill")
                    }.buttonStyle(.glass).controlSize(.large)
                }.padding(.horizontal,28).padding(.top,28).padding(.bottom,20)
                ScrollView {
                    GlassEffectContainer(spacing:8) {
                        VStack(alignment:.leading,spacing:20) { pageContent }
                            .padding(.horizontal,28).padding(.vertical,12)
                            .frame(maxWidth:.infinity,alignment:.leading)
                    }
                }
                HStack(spacing:7) {
                    Image(systemName:"keyboard")
                    Text(store.text("%@ + 对应按键",store.saved.modifier.rawValue))
                    Spacer()
                    Text("quick")
                }
                .font(.system(size:11)).foregroundStyle(.secondary)
                .padding(.horizontal,28).padding(.vertical,16)
            }.frame(maxWidth:.infinity)
        }
        .environment(\.locale,store.language.locale)
        .background {
            SettingsBackdrop()
                .overlay {
                    LinearGradient(colors:[Color.accentColor.opacity(0.12),.clear,.cyan.opacity(0.09)],
                                   startPoint:.topLeading,endPoint:.bottomTrailing)
                }
                .ignoresSafeArea()
        }
        .buttonStyle(.bordered)
        .toggleStyle(.switch)
        .frame(minWidth:860,minHeight:650)
        .onChange(of: shortcutFocused) { _, focused in store.editingShortcut = focused }
        .onAppear { store.refreshLoginItemStatus() }
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)) { _ in store.refreshLoginItemStatus() }
        .onDisappear { store.editingShortcut = false }
        .alert(store.text("提示"),isPresented:Binding(get:{!store.message.isEmpty},set:{if !$0 {store.message=""}})) { Button(store.text("好")) {store.message=""} } message:{ Text(store.message) }
    }
    var subtitle: String { switch store.page { case "配置":return "为每一个 App，安排一个顺手的快捷键。"; case "外观":return "让切换器融入你的桌面。"; case "静默模式":return "专注时，让切换器安静下来。"; case "高级":return "调整激活方式与切换行为。"; case "用量":return "记录每一次更流畅的切换。"; default:return "按你的习惯，设置快捷切换。" } }
    func card<Content:View>(_ title:String,@ViewBuilder content:()->Content)->some View {
        VStack(alignment:.leading,spacing:16) {
            Text(store.text(title)).font(.system(size:13,weight:.semibold))
            content()
        }
        .padding(22).frame(maxWidth:.infinity,alignment:.leading)
        .modifier(SettingsGlass())
    }
    @ViewBuilder var pageContent: some View {
        switch store.page {
        case "配置": configuration
        case "外观":
            card("实时预览") { SwitchBar(store:store,compact:true); Text(store.text("原生 Liquid Glass 背景，透明度越高越通透；开启系统“减少透明度”时使用不透明背景。")).font(.caption).foregroundStyle(.secondary) }
            card("App 条") {
                Picker(store.text("背景透明度"),selection:Binding(get:{store.saved.glassTransparency ?? .high},set:{store.saved.glassTransparency=$0})) {
                    ForEach(GlassTransparency.allCases,id:\.self) { Text(store.text($0.rawValue)).tag($0) }
                }.pickerStyle(.segmented)
                slider("大小",value:$store.saved.size,range:0.3...1.5)
                Picker(store.text("位置"),selection:$store.saved.position) { ForEach(Placement.allCases,id:\.self) {Text(store.text($0.rawValue)).tag($0)} }.pickerStyle(.segmented)
                slider("水平位置",value:$store.saved.x,range:0...1); slider("垂直位置",value:$store.saved.y,range:0...1).disabled(store.saved.position != .center)
                Button(store.text("还原默认")) {store.saved.glassTransparency = .high;store.saved.size=0.7;store.saved.x=0.5;store.saved.y=0.5;store.saved.position = .center}
            }
        case "高级":
            card("激活快捷键") { Picker(store.text("按住"),selection:$store.saved.modifier) { ForEach(ActivationKey.allCases,id:\.self) {Text(store.text($0.rawValue)).tag($0)} }
                if store.saved.modifier != .option {
                    Text(store.text("为避免快捷键冲突，浮层出现后才能选取应用。关闭浮层或允许静默直达时，请注意与系统快捷键的冲突。")).font(.caption).foregroundStyle(.secondary)
                }
                slider("显示延迟（2.5 为从不显示）",value:$store.saved.delay,range:0...Mechanics.neverDisplayDelay); slider("自动隐藏（0 为从不）",value:$store.saved.hideAfter,range:0...15); Toggle(store.text("双击激活键以暂停或启用"),isOn:$store.saved.doublePress) }
            card("切换行为") { Toggle(store.text("App 已在最前时，再次切换会隐藏它"),isOn:$store.saved.hideFront); Toggle(store.text("在光标所在屏幕显示"),isOn:$store.saved.activeScreen) }
        case "静默模式":
            card("静默名单") { Text(store.text("当前 App 在此列表中时，不显示切换器。")).font(.caption).foregroundStyle(.secondary); entries(store.saved.silent,target:"静默模式"); Button(store.text("添加 App…"),systemImage:"plus") {store.pick("静默模式")}; Toggle(store.text("同时禁用这些 App 内的切换快捷键"),isOn:$store.saved.disableSilentKeys) }
        case "用量":
            card("切换统计") {
                HStack {
                    HStack(alignment:.firstTextBaseline) {
                        Text("\(store.usage.count)").font(.system(size:48,weight:.light,design:.rounded))
                        Text(store.text("次切换")).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(store.text("清空用量…"),systemImage:"trash") { confirmClearUsage = true }
                        .disabled(store.usage.count == 0)
                        .alert(store.text("清空所有用量记录？"),isPresented:$confirmClearUsage) {
                            Button(store.text("取消"),role:.cancel) {}
                            Button(store.text("清空"),role:.destructive) { store.clearUsage() }
                        } message: {
                            Text(store.text("总切换次数和每个 App 的记录都将清零，无法撤销。"))
                        }
                }
                if store.usage.count == 0 {
                    Text(store.text("开始使用后，你的切换记录会显示在这里。")).foregroundStyle(.secondary)
                }
                ForEach(store.usage.counts.sorted{$0.value > $1.value},id:\.key) { path,count in
                    HStack {
                        Text(Entry(path:path,key:"").name).frame(width:130,alignment:.leading)
                        GeometryReader { g in
                            Capsule().fill(Color.accentColor.gradient)
                                .frame(width:max(4,g.size.width*CGFloat(count)/CGFloat(max(store.usage.count,1))))
                        }.frame(height:12)
                        Text("\(count)").monospacedDigit()
                    }
                }
            }
        case "关于":card("quick") { Image(nsImage:AppArtwork.icon).resizable().frame(width:80,height:80); Text(store.text("Swift 原生应用")).font(.title2); Text(store.text("为 macOS 27 构建，使用系统 Liquid Glass 材质。\n独立重建的应用切换工具，未使用原应用品牌素材。")).foregroundStyle(.secondary); Text(store.text("版本 %@",Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.9")).font(.caption) }
        default:
            card("语言") {
                Picker(store.text("语言"),selection:Binding(get:{store.language},set:{store.saved.language=$0})) {
                    ForEach(AppLanguage.allCases,id:\.self) { Text($0.name).tag($0) }
                }
            }
            card("软件更新") {
                UpdateControls(store:store,updater:updater)
            }
            card("启动与菜单栏") {
                Toggle(store.text("显示菜单栏图标"),isOn:$store.saved.showStatus)
                Toggle(store.text("登录时启动"),isOn:Binding(get:{store.loginItemStatus == .enabled},set:{store.setLaunchAtLogin($0)}))
                if store.loginItemStatus == .requiresApproval {
                    Text(store.text("已注册登录项，等待系统批准。请在系统设置的“登录项与扩展”中允许 quick 登录时启动。")).font(.caption).foregroundStyle(.secondary)
                    Button(store.text("打开登录项设置")) { SMAppService.openSystemSettingsLoginItems() }
                }
            }
            card("系统权限") { Label(store.text(store.globalShortcutsAvailable ? "全局快捷键已就绪" : "长按显示浮层后，可使用按键切换"),systemImage:store.globalShortcutsAvailable ? "checkmark.shield" : "keyboard"); Text(store.text("辅助功能授权后，可恢复并前置目标主窗口、设置键盘焦点，并直接使用快捷键；授权状态会自动更新。")).font(.caption).foregroundStyle(.secondary); Button(store.text("打开辅助功能设置")) {NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)} }
        }
    }
    func slider(_ name:String,value:Binding<Double>,range:ClosedRange<Double>)->some View {
        VStack(alignment:.leading,spacing:8) {
            HStack(alignment:.firstTextBaseline) {
                Text(store.text(name))
                Spacer(minLength:12)
                Text(String(format:"%.2f",value.wrappedValue))
                    .monospacedDigit().foregroundStyle(.secondary)
            }.font(.system(size:12))
            Slider(value:value,in:range).accessibilityLabel(store.text(name))
        }
    }
    var configuration: some View {
        VStack(alignment:.leading,spacing:20) {
            Picker(store.text("模式"),selection:$store.saved.mode) {ForEach(SwitchMode.allCases,id:\.self){Text(store.text($0.rawValue)).tag($0)}}.pickerStyle(.segmented).labelsHidden().controlSize(.large)
            card(store.text("%@ 模式",store.text(store.saved.mode.rawValue))) {
                Text(store.text(store.saved.mode == .dock ? "与 Dock 中的 App 保持一致，按对应按键快速直达。" : store.saved.mode == .running ? "显示正在运行的 App，保留系统顺序，切换后位置不变。" : "自由添加 App，拖动排序，并为每个 App 设置快捷键。")).font(.system(size:12)).foregroundStyle(.secondary)
                SwitchBar(store:store,compact:false)
                HStack {Label(store.text("按住 %@",store.saved.modifier.rawValue),systemImage:"option"); Text("→").foregroundStyle(.tertiary);Text(store.text("按下对应字符"));Spacer();Text(store.text("%@ 个 App",String(store.apps.count))).foregroundStyle(.secondary)}.font(.caption)
                if store.saved.mode == .dock {Toggle(store.text("将访达作为第一个 App"),isOn:$store.saved.finderFirst)}
            }
            if store.saved.mode == .custom {
                card("App 与快捷键") {entries(store.saved.apps,target:"自定义");HStack {Button(store.text("添加 App…"),systemImage:"plus"){store.pick("自定义")};Button(store.text("从 Dock 载入")){store.refreshDock();store.saved.apps=store.assignedApps(store.dock())};Button(store.text("从切换器载入")){store.saved.apps=store.assignedApps(store.running())}}}
                card("自定义配置") {HStack {TextField(store.text("配置名称"),text:$profileName);Button(store.text("保存配置")){store.saved.profiles.append(Profile(name:profileName.isEmpty ? store.text("新配置") : profileName,apps:store.saved.apps))}};ForEach(store.saved.profiles){p in HStack {Text(p.name);Spacer();Button(store.text("载入")){store.saved.apps=p.apps};Button(role:.destructive){store.saved.profiles.removeAll{$0.id==p.id}}label:{Image(systemName:"trash")}.help(store.text("删除配置 %@",p.name)).accessibilityLabel(store.text("删除配置 %@",p.name))}};HStack {Button(store.text("导入…")){store.importProfile()};Button(store.text("导出…")){store.exportProfile()}} }
            } else {
                card("快捷键设置") {Picker(store.text("字符"),selection:$store.saved.characters){ForEach(CharacterSetChoice.allCases,id:\.self){Text(store.text($0.rawValue)).tag($0)}};Picker(store.text("键盘布局"),selection:$store.saved.keyboard){ForEach(KeyboardArea.allCases,id:\.self){Text(store.text($0.rawValue)).tag($0)}}}
                if store.saved.mode == .running {card("过滤 App") {entries(store.saved.excluded,target:"过滤");Button(store.text("添加要排除的 App…")){store.pick("过滤")}}}
            }
        }
    }
    func entries(_ list:[Entry],target:String)->some View {
        VStack(spacing:8) {if list.isEmpty {Text(store.text("尚未添加 App")).font(.caption).foregroundStyle(.secondary).padding(10)}
            ForEach(list) {entry in HStack {Image(nsImage:NSWorkspace.shared.icon(forFile:entry.path)).resizable().frame(width:28,height:28);Text(entry.name);Spacer();if target=="自定义" {TextField(store.text("按键"),text:Binding(get:{store.saved.apps.first{$0.path==entry.path}?.key ?? ""},set:{new in let key=new.uppercased();guard Entry.validKey(key) else {store.message=store.text("请输入单个英文字母或数字。");return};guard !store.saved.apps.contains(where:{$0.path != entry.path && $0.key==key && !key.isEmpty}) else {store.message=store.text("按键 %@ 已被其他 App 使用，请选择其他按键。",key);return};if let i=store.saved.apps.firstIndex(where:{$0.path==entry.path}){store.saved.apps[i].key=key}})).frame(width:45).textFieldStyle(.roundedBorder).focused($shortcutFocused)};Button {switch target{case "静默模式":store.saved.silent.removeAll{$0.path==entry.path};case "过滤":store.saved.excluded.removeAll{$0.path==entry.path};default:store.saved.apps.removeAll{$0.path==entry.path}}}label:{Image(systemName:"minus.circle").foregroundStyle(.secondary)}.buttonStyle(.borderless).help(store.text("移除 %@",entry.name)).accessibilityLabel(store.text("移除 %@",entry.name))}.padding(6).background(.primary.opacity(0.025),in:RoundedRectangle(cornerRadius:7))
                .draggable(AppDrag(path:entry.path))
                .dropDestination(for:AppDrag.self) { items,_ in
                    guard target == "自定义", let path = items.first?.path,
                          let from = store.saved.apps.firstIndex(where:{$0.path == path}),
                          let to = store.saved.apps.firstIndex(where:{$0.path == entry.path}) else { return false }
                    store.saved.apps.move(fromOffsets:IndexSet(integer:from),toOffset:to > from ? to + 1 : to)
                    return true
                }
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
        HStack {
            VStack(alignment:.leading,spacing:5) {
                Toggle(store.text("自动检查更新"),isOn:Binding(get:{automatic},set:{updater.automaticallyChecksForUpdates = $0}))
                Text(store.text("每天检查一次，安装前会征求你的确认。")).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button(store.text("检查更新…"),systemImage:"arrow.clockwise") { updater.checkForUpdates() }
                .buttonStyle(.glass).disabled(!canCheck)
        }
        .onReceive(updater.publisher(for:\.automaticallyChecksForUpdates)) { automatic = $0 }
        .onReceive(updater.publisher(for:\.canCheckForUpdates)) { canCheck = $0 }
    }
}

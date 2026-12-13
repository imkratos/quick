import SwiftUI
import AppKit
import Sparkle

let suite = "quick.check." + UUID().uuidString
let defaults = UserDefaults(suiteName:suite)!
defer { defaults.removePersistentDomain(forName:suite) }
let app = NSApplication.shared
let legacyKey = "GlassSwitch.settings.v1"
// Existing settings without a language must retain their apps, shortcuts and profiles.
var existing = Saved()
existing.mode = .custom
existing.apps = [Entry(path:"/System/Library/CoreServices/Finder.app",key:"F")]
existing.profiles = [Profile(name:"我的配置",apps:existing.apps)]
existing.characters = .letters
existing.keyboard = .left
existing.position = .top
var legacy = try JSONSerialization.jsonObject(with:JSONEncoder().encode(existing)) as! [String:Any]
legacy.removeValue(forKey:"language")
legacy.removeValue(forKey:"version")
legacy["count"] = 2
legacy["counts"] = ["Finder":2]
legacy.removeValue(forKey:"showStatus")
let original = try JSONSerialization.data(withJSONObject:legacy)
defaults.set(original,forKey:legacyKey)
let store = Store(defaults:defaults)
precondition(store.language == .simplifiedChinese)
precondition(store.saved.apps == existing.apps && store.saved.profiles.first?.name == "我的配置")
let originalKeys = store.keys
store.saved.language = .english
precondition(store.text("配置") == "Configuration")
precondition(store.text("%@ 模式",store.text(store.saved.mode.rawValue)) == "Custom Mode")
precondition(store.text("删除配置 %@","我的配置 100%") == "Delete profile 我的配置 100%")
precondition(store.keys == originalKeys && store.availableApps == existing.apps)
precondition(store.saved.position == .top && store.saved.characters == .letters)
store.persist()
let settingsKey = store.defaultsKey
precondition(defaults.data(forKey:legacyKey) == original && defaults.data(forKey:settingsKey) != nil)
let reloaded = Store(defaults:defaults)
precondition(reloaded.usage.count == 2 && reloaded.usage.counts["Finder"] == 2)
reloaded.clearUsage()
precondition(reloaded.usage.count == 0 && reloaded.usage.counts.isEmpty)
let cleared = Store(defaults:defaults)
precondition(cleared.usage.count == 0 && cleared.usage.counts.isEmpty && cleared.saved.apps == existing.apps)
cleared.recordSwitch("Finder")
precondition(cleared.usage.count == 1 && cleared.usage.counts == ["Finder":1])
precondition(reloaded.language == .english && reloaded.saved.apps == existing.apps)
precondition(reloaded.saved.profiles.first?.name == "我的配置")
store.saved.language = .simplifiedChinese
precondition(store.text("%@ 模式",store.text(store.saved.mode.rawValue)) == "自定义 模式")
precondition(store.text("按住 %@","⌥ Option") == "按住 ⌥ Option")
for (key,value) in AppLanguage.englishText {
    precondition(value.range(of:"\\p{Han}",options:.regularExpression) == nil, "Untranslated: \(key)")
    precondition(key.components(separatedBy:"%@").count == value.components(separatedBy:"%@").count)
}

let damaged = Data("invalid".utf8)
defaults.set(damaged,forKey:settingsKey)
let recovered = Store(defaults:defaults)
precondition(recovered.saved.apps == existing.apps && !recovered.message.isEmpty)
recovered.saved.showStatus = false
recovered.persist()
precondition(defaults.data(forKey:settingsKey+".unreadable") == damaged)
precondition(Store(defaults:defaults).saved.apps == existing.apps)
print("配置备份与恢复检查通过")

let delegate = Delegate()
delegate.store.saved.language = .english
delegate.updateMenus()
precondition(app.mainMenu?.items.first?.submenu?.items.first?.title == "Open Settings…")
let updateItem = app.mainMenu!.items.first!.submenu!.items[1]
precondition(updateItem.title == "Check for Updates…")
precondition(updateItem.target === delegate.updaterController)
precondition(updateItem.action == #selector(SPUStandardUpdaterController.checkForUpdates(_:)))
delegate.store.saved.language = .simplifiedChinese
delegate.updateMenus()
precondition(app.mainMenu?.items.first?.submenu?.items.first?.title == "打开设置…")
precondition(app.mainMenu?.items.first?.submenu?.items[1].title == "检查更新…")
print("语言检查通过：旧配置兼容、双向切换、持久化、快捷键和自定义名称保留、格式占位符、菜单翻译")

if CommandLine.arguments.count > 1 {
    let directory = URL(fileURLWithPath:CommandLine.arguments[1])
    try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
    let window = NSWindow(contentRect:NSRect(x:0,y:0,width:1000,height:740),styleMask:[.titled],backing:.buffered,defer:false)
    window.isReleasedWhenClosed = false
    store.saved.language = .english
    let view = NSHostingView(rootView:ContentView(store:store,updater:delegate.updaterController.updater))
    window.contentView = view
    window.orderFront(nil)
    for (index,page) in ["通用","配置","外观","高级","静默模式","用量","关于"].enumerated() {
        store.page = page
        RunLoop.main.run(until:Date().addingTimeInterval(0.2))
        window.displayIfNeeded()
        let bitmap = view.bitmapImageRepForCachingDisplay(in:view.bounds)!
        view.cacheDisplay(in:view.bounds,to:bitmap)
        try bitmap.representation(using:.png,properties:[:])!.write(to:directory.appendingPathComponent("english-\(index).png"))
    }
    window.orderOut(nil)
    print("已保存七个英语页面预览")
}

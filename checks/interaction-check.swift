import AppKit

let suite = "quick.check." + UUID().uuidString
let defaults = UserDefaults(suiteName:suite)!
defer { defaults.removePersistentDomain(forName:suite) }
let app = NSApplication.shared
let store = Store(defaults:defaults)
func key(_ code: UInt16, _ flags: NSEvent.ModifierFlags, _ text: String) -> NSEvent {
    NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:flags,timestamp:0,windowNumber:0,context:nil,characters:text,charactersIgnoringModifiers:text,isARepeat:false,keyCode:code)!
}
precondition(store.needsMonitorChange(trusted:false,tapWorking:true))
precondition(store.needsMonitorChange(trusted:true,tapWorking:false))
precondition(store.needsMonitorChange(trusted:true,tapWorking:nil))
precondition(!store.needsMonitorChange(trusted:false,tapWorking:nil))
store.phase = .hidden
precondition(!store.needsMonitorChange(trusted:true,tapWorking:nil))
precondition(!store.handle(key(12,.command,"q")), "松开激活键后必须放行退出快捷键")
precondition(!store.held, "漏掉松键事件后必须恢复状态")
store.consumedKeys.insert(0)
precondition(!store.handle(key(0,[],"a")) && store.consumedKeys.isEmpty, "漏掉松键后不能吞掉下一次真实按键")
store.enabled = false
_ = store.handle(key(0,.option,"a"))
precondition(!store.held, "暂停时不建立会话")
store.editingShortcut = true
store.resetInteraction()
precondition(!store.held && !store.editingShortcut && !store.showing)
store.removeMonitor()
store.removeMonitor()
print("交互检查通过：修饰键恢复、主界面重开状态、重复清理")

store.saved.mode = .running
store.saved.excluded = []
let systemOrder = store.running().map(\.path)
precondition(store.availableApps.map(\.path) == systemOrder, "运行 App 必须保留系统顺序")
store.saved.mode = .custom
store.saved.characters = .numbers
store.saved.keyboard = .left
store.addApp("/A.app")
store.addApp("/B.app")
store.saved.apps.removeFirst()
store.addApp("/C.app")
precondition(store.saved.apps.map(\.key) == ["2","1"])
for path in ["D","E","F","G"] { store.addApp("/" + path + ".app") }
precondition(store.saved.apps.last?.key == "")
precondition(store.assignedApps(store.saved.apps).map(\.key) == ["1","2","3","4","5",""])
store.enabled = true
store.saved.modifier = .shift
store.saved.apps = [Entry(path:"/A.app",key:"A")]
precondition(!store.handle(key(0,.shift,"A")), "正常输入大写字母时放行")
store.saved.characters = .all
store.saved.keyboard = .full
store.saved.apps = [
    Entry(path:"/System/Library/CoreServices/Finder.app",key:"1"),
    Entry(path:"/Applications/Safari.app",key:"2"),
    Entry(path:"/System/Applications/Messages.app",key:"3"),
    Entry(path:"/System/Applications/Notes.app",key:"4"),
    Entry(path:"/System/Applications/System Settings.app",key:"5")
]
store.saved.modifier = .option
store.saved.delay = 0.01
store.saved.hideAfter = 0
store.saved.silent = []

store.saved.doublePress = false
store.enabled = true
store.present()
precondition(store.showing && !store.held, "工具栏预览必须独立于激活键会话")
precondition(store.handle(key(53, [], "")) && !store.showing, "Esc 必须关闭工具栏打开的预览")
store.resetInteraction()
func modifier(_ down: Bool) -> NSEvent {
    let event = CGEvent(keyboardEventSource:nil,virtualKey:58,keyDown:down)!
    event.type = .flagsChanged
    event.flags = down ? .maskAlternate : []
    return NSEvent(cgEvent:event)!
}
_ = store.handle(modifier(true))
precondition(!store.handle(key(123,[.command,.option],"")), "放行额外修饰键组合")
precondition(!store.handle(key(124,.option,"")), "浮层出现前放行方向键")
precondition(!store.handle(key(53,.option,"")), "浮层出现前放行 Esc")
_ = store.handle(modifier(false))
_ = store.handle(modifier(true))
RunLoop.main.run(until:Date().addingTimeInterval(0.08))
precondition(store.showing)
_ = store.handle(key(0,[],"a"))
precondition(!store.held && !store.showing && store.sessionApps == nil, "漏松键后必须完整结束会话")
_ = store.handle(modifier(true))
RunLoop.main.run(until:Date().addingTimeInterval(0.08))
store.enabled = false
precondition(!store.showing && !store.held && store.sessionApps == nil, "暂停时释放浮层和会话")
store.enabled = true
store.saved.delay = Mechanics.neverDisplayDelay
_ = store.handle(modifier(true))
precondition(!store.handle(key(48,.option,"\t")) && !store.showing)
_ = store.handle(modifier(false))
store.saved.delay = 0.01
for _ in 0..<3 {
    _ = store.handle(modifier(true))
    RunLoop.main.run(until:Date().addingTimeInterval(0.08))
    precondition(store.showing && store.overlay?.isVisible == true, "再次长按必须重新显示浮层")
    precondition(store.overlay?.hidesOnDeactivate == false, "切到其他 App 后浮层仍需可见")
    precondition(!store.handle(key(18,[.option,.command],"1")), "浮层可见时仍要放行额外修饰键")
    for (code,character) in [(123,""),(124,""),(48,"\t"),(36,"\r")] {
        precondition(!store.handle(key(UInt16(code),.option,character)))
        precondition(store.fallbackHotKeys[UInt16(code)] == nil)
    }
    precondition(store.handle(key(53,.option,"")) && !store.showing, "Esc 仍能关闭浮层")
    let release = NSEvent.keyEvent(with:.keyUp,location:.zero,modifierFlags:.option,timestamp:0,windowNumber:0,context:nil,characters:"",charactersIgnoringModifiers:"",isARepeat:false,keyCode:53)!
    precondition(store.handle(release))
    let session = store.apps
    store.saved.apps.reverse()
    precondition(store.apps == session, "一次长按中的 App 按键映射必须稳定")
    _ = store.handle(modifier(false))
    precondition(!store.showing && !store.held && store.sessionApps == nil, "松开必须结束本轮会话")
}
print("连续触发检查通过：三轮长按、浮层重开、后台显示、会话释放")
let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
defer { try? FileManager.default.removeItem(at:temp) }
let finder = Entry(path:"/System/Library/CoreServices/Finder.app",key:"f")
let notes = Entry(path:"/System/Applications/Notes.app",key:"F")
func writeProfile(_ apps: [Entry]) throws {
    try JSONEncoder().encode(Profile(name:"test",apps:apps)).write(to:temp)
}
try writeProfile([finder])
let first = try Profile.read(from:temp)
let second = try Profile.read(from:temp)
precondition(first.id != second.id && first.apps.first?.key == "F")
for entries in [[finder,notes],[finder,finder],[Entry(path:finder.path,key:"AA")],[Entry(path:"/Missing.app",key:"")],Array(repeating:finder,count:513)] {
    try writeProfile(entries)
    precondition((try? Profile.read(from:temp)) == nil)
}
try Data(count:1_048_577).write(to:temp)
precondition((try? Profile.read(from:temp)) == nil)
store.recordSwitch(finder.path)
precondition(store.repository.loadUsage().counts[finder.path] == 1)
store.message = ""
let before = store.usage.count
let staleRequest = store.activationRequest
store.activate(Entry(path:"/missing-quick-test.app",key:""))
store.finishOpen(request:staleRequest,path:finder.path,app:nil,error:CocoaError(.fileReadCorruptFile))
precondition(store.message.isEmpty && store.pendingFocus == nil)
let deadline = Date().addingTimeInterval(4)
while store.message.isEmpty && Date() < deadline {
    RunLoop.main.run(until:Date().addingTimeInterval(0.02))
}
precondition(store.usage.count == before && !store.message.isEmpty)
print("配置与切换检查通过：按键分配、导入校验、失败不计数")
if CommandLine.arguments.count > 1 {
    store.present()
    RunLoop.main.run(until:Date().addingTimeInterval(0.2))
    let view = store.overlay!.contentView!
    store.overlay!.displayIfNeeded()
    let bitmap = view.bitmapImageRepForCachingDisplay(in:view.bounds)!
    view.cacheDisplay(in:view.bounds,to:bitmap)
    try bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:CommandLine.arguments[1]))
    print("已保存浮层预览")
}
store.resetInteraction()

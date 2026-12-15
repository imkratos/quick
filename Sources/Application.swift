import SwiftUI
import Sparkle
import Combine
import AppKit

enum AppArtwork {
    static let statusIcon: NSImage = {
        let image = NSImage(size:NSSize(width:18,height:18),flipped:false) { _ in
            NSColor.black.setStroke()
            let ring = NSBezierPath(ovalIn:NSRect(x:2.5,y:3.5,width:12,height:12))
            ring.lineWidth = 2.2
            ring.stroke()
            let tail = NSBezierPath()
            tail.move(to:NSPoint(x:10,y:7))
            tail.line(to:NSPoint(x:15.5,y:1.5))
            tail.lineWidth = 2.6
            tail.lineCapStyle = .round
            tail.stroke()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "quick"
        return image
    }()
    static let icon: NSImage = {
        if let url = Bundle.main.url(forResource:"AppIcon",withExtension:"icns"),
           let image = NSImage(contentsOf:url) { return image }
        return NSImage(systemSymbolName:"q.square.fill",accessibilityDescription:"quick")!
    }()
}

class Delegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let updaterController = SPUStandardUpdaterController(startingUpdater:false,updaterDelegate:nil,userDriverDelegate:nil)
    let store: Store
    private var settingsWindow: SettingsWindowController?
    var window: NSWindow! { settingsWindow?.window }
    private var status: NSStatusItem?
    private var screenshot: String?
    private var menuObservers = Set<AnyCancellable>()

    init(store: Store = Store()) {
        self.store = store
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let args = CommandLine.arguments
        if let index = args.firstIndex(of: "--screenshot"), args.count > index + 1 {
            screenshot = args[index + 1]
        }
        let event = NSAppleEventManager.shared().currentAppleEvent
        let launchedAtLogin = event?.eventID == kAEOpenApplication &&
            (event?.paramDescriptor(forKeyword: keyAELaunchedAsLogInItem) != nil ||
             event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem)
        NSApp.setActivationPolicy(launchedAtLogin && screenshot == nil ? .accessory : .regular)
        NSApp.applicationIconImage = AppArtwork.icon
        settingsWindow = SettingsWindowController(store: store, updater: updaterController.updater, restoreFrame: screenshot == nil)
        window.delegate = self
        if screenshot == nil {
            if !launchedAtLogin {
                window.makeKeyAndOrderFront(nil)
                NSApp.activate(ignoringOtherApps: true)
            }
            store.installMonitor()
        } else {
            window.orderFront(nil)
        }
        status=NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        status?.button?.image = AppArtwork.statusIcon
        status?.button?.toolTip = "quick"
        status?.button?.setAccessibilityLabel("quick")
        status?.isVisible = store.saved.showStatus
        if screenshot == nil { updaterController.startUpdater() }
        updateMenus()
        store.$saved.map { $0.language }.removeDuplicates().dropFirst().sink { [weak self] _ in
            // @Published emits before the new settings are assigned.
            DispatchQueue.main.async { self?.updateMenus() }
        }.store(in:&menuObservers)
        store.$saved.map { $0.showStatus }.removeDuplicates().sink { [weak self] visible in
            self?.status?.isVisible = visible
        }.store(in:&menuObservers)
        if let screenshot { var frames=0;Timer.scheduledTimer(withTimeInterval:1.0/60,repeats:true){[weak self]t in frames+=1;guard frames>=120,let self,let view=self.window.contentView else{return};t.invalidate();self.window.displayIfNeeded();guard let bitmap=view.bitmapImageRepForCachingDisplay(in:view.bounds) else{exit(2)};view.cacheDisplay(in:view.bounds,to:bitmap);guard let png=bitmap.representation(using:.png,properties:[:]) else{exit(3)};do{try FileManager.default.createDirectory(at:URL(fileURLWithPath:screenshot).deletingLastPathComponent(),withIntermediateDirectories:true);try png.write(to:URL(fileURLWithPath:screenshot));print("Screenshot saved: \(screenshot)")}catch{print(error);exit(4)};NSApp.terminate(nil)} }
    }
    func updateMenus() {
        let mainMenu = NSMenu()
        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle:store.text("打开设置…"),action:#selector(openSettings),keyEquivalent:",").target = self
        appMenu.addItem(withTitle:store.text("检查更新…"),action:#selector(SPUStandardUpdaterController.checkForUpdates(_:)),keyEquivalent:"").target = updaterController
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle:store.text("退出quick"),action:#selector(quit),keyEquivalent:"q").target = self
        appItem.submenu = appMenu
        mainMenu.addItem(appItem)
        let editItem = NSMenuItem()
        let editMenu = NSMenu(title: store.text("编辑"))
        editMenu.addItem(withTitle: store.text("撤销"), action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: store.text("重做"), action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: store.text("剪切"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: store.text("拷贝"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: store.text("粘贴"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: store.text("全选"), action: #selector(NSResponder.selectAll(_:)), keyEquivalent: "a")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: store.text("搜索 App"), action: #selector(find), keyEquivalent: "f").target = self
        editItem.submenu = editMenu
        mainMenu.addItem(editItem)

        let viewItem = NSMenuItem()
        let viewMenu = NSMenu(title: store.text("显示"))
        let sidebar = viewMenu.addItem(withTitle: store.text("显示或隐藏侧边栏"),
                                       action: #selector(NSSplitViewController.toggleSidebar(_:)), keyEquivalent: "s")
        sidebar.keyEquivalentModifierMask = [.control, .command]
        let fullScreen = viewMenu.addItem(withTitle: store.text("进入或退出全屏"),
                                          action: #selector(NSWindow.toggleFullScreen(_:)), keyEquivalent: "f")
        fullScreen.keyEquivalentModifierMask = [.control, .command]
        viewItem.submenu = viewMenu
        mainMenu.addItem(viewItem)

        let windowItem = NSMenuItem()
        let windowMenu = NSMenu(title: store.text("窗口"))
        windowMenu.addItem(withTitle: store.text("关闭窗口"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowMenu.addItem(withTitle: store.text("最小化"), action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: store.text("缩放"), action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        windowItem.submenu = windowMenu
        mainMenu.addItem(windowItem)
        NSApp.windowsMenu = windowMenu
        NSApp.mainMenu = mainMenu
        let menu = NSMenu()
        menu.addItem(withTitle:store.text("打开设置…"),action:#selector(openSettings),keyEquivalent:",").target = self
        menu.addItem(withTitle:store.text("启用 / 暂停"),action:#selector(toggle),keyEquivalent:"").target = self
        menu.addItem(withTitle:store.text("检查更新…"),action:#selector(SPUStandardUpdaterController.checkForUpdates(_:)),keyEquivalent:"").target = updaterController
        menu.addItem(.separator())
        menu.addItem(withTitle:store.text("退出quick"),action:#selector(quit),keyEquivalent:"q").target = self
        status?.menu = menu
    }
    func windowWillClose(_ notification:Notification) {
        guard let closingWindow = notification.object as? NSWindow, closingWindow === window else { return }
        store.resetInteraction()
        NSApp.setActivationPolicy(.accessory)
    }
    @objc func openSettings(){store.resetInteraction();NSApp.setActivationPolicy(.regular);window.makeKeyAndOrderFront(nil);NSApp.activate(ignoringOtherApps:true)}
    @objc func find() {
        if window?.isKeyWindow != true { openSettings() }
        settingsWindow?.find(nil)
    }
    @objc func toggle(){store.enabled.toggle()}
    @objc func quit(){store.removeMonitor();NSApp.terminate(nil)}
    func applicationWillTerminate(_ notification:Notification){store.removeMonitor();store.persist()}
    func applicationDidBecomeActive(_ notification:Notification){store.refreshMonitor()}
    func applicationDidResignActive(_ notification:Notification){store.editingShortcut = false}
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool{openSettings();return true}
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool{false}
}

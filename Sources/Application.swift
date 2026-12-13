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
    let store=Store(); var window:NSWindow!;var status:NSStatusItem?; var screenshot:String?; var menuObservers = Set<AnyCancellable>()
    func applicationDidFinishLaunching(_ notification:Notification) {
        let args=CommandLine.arguments
        if let i=args.firstIndex(of:"--screenshot"),args.count>i+1{screenshot=args[i+1]}
        NSApp.setActivationPolicy(.regular)
        NSApp.applicationIconImage = AppArtwork.icon
        window=NSWindow(contentRect:NSRect(x:0,y:0,width:1000,height:740),styleMask:[.titled,.closable,.miniaturizable,.resizable,.fullSizeContentView],backing:.buffered,defer:false)
        window.delegate = self
        window.title="quick";window.titleVisibility = .hidden;window.titlebarAppearsTransparent=true;window.isReleasedWhenClosed=false
        window.titlebarSeparatorStyle = .none
        window.isOpaque=false;window.backgroundColor = .clear
        let settingsView = NSHostingView(rootView:ContentView(store:store,updater:updaterController.updater))
        settingsView.wantsLayer = true
        settingsView.layer?.cornerRadius = 26
        settingsView.layer?.cornerCurve = .continuous
        settingsView.layer?.masksToBounds = true
        window.contentView=settingsView;window.center()
        if screenshot == nil {window.makeKeyAndOrderFront(nil);NSApp.activate(ignoringOtherApps:true);store.installMonitor()} else {window.orderFront(nil)}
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
    @objc func toggle(){store.enabled.toggle()}
    @objc func quit(){store.removeMonitor();NSApp.terminate(nil)}
    func applicationWillTerminate(_ notification:Notification){store.removeMonitor();store.persist()}
    func applicationDidBecomeActive(_ notification:Notification){store.refreshMonitor()}
    func applicationDidResignActive(_ notification:Notification){store.editingShortcut = false}
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool{openSettings();return true}
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool{false}
}

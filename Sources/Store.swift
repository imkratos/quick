import AppKit
import Combine
import Carbon
import ServiceManagement

final class Store: ObservableObject {
    @Published var saved: Saved { didSet {
        if saved.modifier != oldValue.modifier { endSession() }
        if saved.mode == .dock && oldValue.mode != .dock { refreshDock() }
        saveTimer?.invalidate()
        saveTimer = Timer.scheduledTimer(withTimeInterval:0.3,repeats:false) { [weak self] _ in self?.persist() }
    } }
    @Published var usage: Usage
    @Published var page = "配置"
    @Published var enabled = true {
        didSet { if !enabled { endSession() } }
    }
    enum Phase { case idle, waiting, visible, hidden, preview }
    @Published var phase = Phase.idle
    var held: Bool { phase != .idle && phase != .preview }
    var showing: Bool { phase == .visible || phase == .preview }
    @Published var selected = 0
    @Published var editingShortcut = false { didSet { if editingShortcut { endSession() } } }
    @Published var globalShortcutsAvailable = false
    @Published var loginItemStatus = SMAppService.mainApp.status
    @Published var message = ""
    var overlay: NSPanel?; var timer: Timer?; var hideTimer: Timer?; var doublePressWindow = DoublePressWindow()
    var global: Any?; var local: Any?; var eventTap: CFMachPort?; var eventSource: CFRunLoopSource?; var monitorRetry: Timer?
    let repository: SettingsRepository
    var defaultsKey: String { repository.key }
    private var saveTimer: Timer?
    @Published var runningApps: [Entry] = []
    @Published var dockApps: [Entry] = []
    private var subscriptions = Set<AnyCancellable>()
    init(defaults: UserDefaults = .standard) {
        let repository = SettingsRepository(defaults:defaults)
        self.repository = repository
        let (settings,recovered) = repository.load()
        saved = settings
        usage = repository.loadUsage()
        if recovered { message = text("配置读取失败，已保留原始数据并载入备份或默认设置。") }
        refreshDock()
        let workspace = NSWorkspace.shared
        workspace.publisher(for:\.runningApplications).receive(on:RunLoop.main).sink { [weak self] _ in
            guard let self else { return }
            self.runningApps = self.running()
        }.store(in:&subscriptions)
        runningApps = running()
        workspace.notificationCenter.publisher(for:NSWorkspace.didActivateApplicationNotification)
            .receive(on:RunLoop.main).sink { [weak self] n in
                guard let self, let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                      let pending = self.pendingFocus, pending.pid == app.processIdentifier, app.isActive else { return }
                self.pendingFocus = nil
                guard ProcessInfo.processInfo.systemUptime < pending.deadline else { return }
                self.raiseMainWindow(of:app)
                self.recordSwitch(pending.path)
            }.store(in:&subscriptions)
    }
    var language: AppLanguage { saved.language ?? .simplifiedChinese }
    func text(_ key: String, _ arguments: String...) -> String {
        let template = language.text(key)
        return arguments.isEmpty ? template : String(format:template,locale:language.locale,arguments:arguments)
    }
    var sessionApps: [Entry]?
    var pendingFocus: (pid:pid_t, path:String, deadline:TimeInterval)?
    var activationRequest = 0
    var consumedKeys: Set<UInt16> = []
    var fallbackHandler: EventHandlerRef?
    var fallbackHotKeys: [UInt16: EventHotKeyRef] = [:]
    var fallbackCharacters: [UInt16: String] = [:]
    func persist() {
        guard saveTimer != nil else { return }
        saveTimer?.invalidate()
        saveTimer = nil
        do { try repository.save(saved) }
        catch { message = error.localizedDescription }
    }
    func refreshLoginItemStatus() { loginItemStatus = SMAppService.mainApp.status }
    func setLaunchAtLogin(_ enabled: Bool) {
        let service = SMAppService.mainApp
        do {
            if enabled {
                if service.status != .enabled && service.status != .requiresApproval { try service.register() }
            } else if service.status != .notRegistered {
                try service.unregister()
            }
            refreshLoginItemStatus()
            if enabled && loginItemStatus == .requiresApproval {
                SMAppService.openSystemSettingsLoginItems()
            } else if enabled && loginItemStatus != .enabled {
                message = text("未能启用登录时启动，请确认 quick 位于“应用程序”文件夹中，然后重试。")
            }
        } catch {
            refreshLoginItemStatus()
            message = text(enabled ? "无法启用登录时启动：%@" : "无法关闭登录时启动：%@",error.localizedDescription)
        }
    }
    var keys: [String] {
        let base = saved.characters == .letters ? "ABCDEFGHIJKLMNOPQRSTUVWXYZ" : saved.characters == .numbers ? "1234567890" : "1234567890ABCDEFGHIJKLMNOPQRSTUVWXYZ"
        return Array((saved.keyboard == .left ? "12345QWERTASDFGZXCVB" : saved.keyboard == .right ? "67890YUIOPHJKLNM" : base)).map(String.init).filter { base.contains($0) }
    }
}

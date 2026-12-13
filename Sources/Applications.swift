import AppKit
import ApplicationServices

extension Store {
    func running() -> [Entry] {
        Entry.normalized(NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }.compactMap { a in a.bundleURL.map { Entry(path: $0.path, key: "") } })
    }
    func refreshDock() {
        let domain = UserDefaults.standard.persistentDomain(forName: "com.apple.dock")
        let list = (domain?["persistent-apps"] as? [[String:Any]] ?? []).compactMap { item -> Entry? in
            guard let tile = item["tile-data"] as? [String:Any], let file = tile["file-data"] as? [String:Any], let url = file["_CFURLString"] as? String, let path = URL(string: url)?.path else { return nil }
            return Entry(path: path, key: "")
        }
        if list != dockApps { dockApps = list }
    }
    func dock() -> [Entry] {
        var list = dockApps
        if saved.finderFirst { list.insert(Entry(path: "/System/Library/CoreServices/Finder.app", key: ""), at: 0) }
        return list
    }
    var apps: [Entry] { sessionApps ?? availableApps }
    var availableApps: [Entry] {
        let list: [Entry]
        if saved.mode == .custom { return saved.apps }
        if saved.mode == .dock { list = dock() } else {
            list = runningApps.filter { a in !saved.excluded.contains { $0.path == a.path } }
        }
        return assignedApps(list)
    }
    func assignedApps(_ entries: [Entry]) -> [Entry] {
        let list = Entry.normalized(entries)
        let keys = self.keys
        return list.enumerated().map { Entry(path: $0.element.path, key: $0.offset < keys.count ? keys[$0.offset] : "") }
    }
    func activate(_ entry: Entry) {
        dismiss()
        pendingFocus = nil
        activationRequest += 1
        let request = activationRequest
        // Workspace activation must not block the keyboard event-tap callback.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            guard request == self.activationRequest else { return }
            let running = NSWorkspace.shared.runningApplications.first { $0.bundleURL?.path == entry.path }
            if let running, running.isActive && self.saved.hideFront {
                if running.hide() { self.recordSwitch(entry.path) }
            } else {
                // Reopen through Launch Services so an already-running app also
                // restores its windows, even without Accessibility permission.
                let configuration = NSWorkspace.OpenConfiguration()
                configuration.activates = true
                NSWorkspace.shared.openApplication(at:URL(fileURLWithPath:entry.path),configuration:configuration) { app, error in
                    Task { @MainActor in
                        self.finishOpen(request:request,path:entry.path,app:app,error:error)
                    }
                }
            }
        }
    }
    func finishOpen(request: Int, path: String, app: NSRunningApplication?, error: Error?) {
        guard request == activationRequest else { return }
        if let error { message = error.localizedDescription }
        else if let app { bringToFront(app,path:path) }
    }

    func clearUsage() {
        do {
            try repository.saveUsage(Usage())
            usage = Usage()
        } catch { message = error.localizedDescription }
    }

    func recordSwitch(_ path: String) {
        usage.record(path)
        do { try repository.saveUsage(usage) }
        catch { message = error.localizedDescription }
    }
    func bringToFront(_ app: NSRunningApplication, path: String) {
        app.unhide()
        pendingFocus = (app.processIdentifier,path,ProcessInfo.processInfo.systemUptime + 3)
        if !app.isActive { app.activate(options:[.activateAllWindows]) }
        finishActivation(app)
        let request = activationRequest
        DispatchQueue.main.asyncAfter(deadline:.now() + 0.15) { [weak self] in
            guard let self, request == self.activationRequest, self.pendingFocus != nil else { return }
            if !app.isActive { app.activate(options:[.activateAllWindows]) }
            self.finishActivation(app)
        }
    }
    func finishActivation(_ app: NSRunningApplication) {
        guard let pending = pendingFocus, pending.pid == app.processIdentifier, app.isActive else { return }
        pendingFocus = nil
        guard ProcessInfo.processInfo.systemUptime < pending.deadline else { return }
        raiseMainWindow(of:app)
        recordSwitch(pending.path)
        // Window restoration can reorder panels after the activation notification.
        let request = activationRequest
        DispatchQueue.main.asyncAfter(deadline:.now() + 0.15) { [weak self] in
            guard let self, request == self.activationRequest, app.isActive else { return }
            self.raiseMainWindow(of:app)
        }
    }
    func raiseMainWindow(of app: NSRunningApplication) {
        guard AXIsProcessTrusted() else { return }
        let application = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(application,0.25)
        var window: AXUIElement?
        for attribute in [kAXMainWindowAttribute,kAXFocusedWindowAttribute] {
            var value: CFTypeRef?
            if AXUIElementCopyAttributeValue(application,attribute as CFString,&value) == .success,
               let value, CFGetTypeID(value) == AXUIElementGetTypeID() {
                window = (value as! AXUIElement)
                break
            }
        }
        if window == nil {
            var value: CFTypeRef?
            if AXUIElementCopyAttributeValue(application,kAXWindowsAttribute as CFString,&value) == .success,
               let windows = value as? [AXUIElement] {
                window = windows.first { item in
                    var subrole: CFTypeRef?
                    AXUIElementCopyAttributeValue(item,kAXSubroleAttribute as CFString,&subrole)
                    return subrole as? String == kAXStandardWindowSubrole
                }
            }
        }
        guard let window else { return }
        AXUIElementSetAttributeValue(window,kAXMinimizedAttribute as CFString,kCFBooleanFalse)
        AXUIElementSetAttributeValue(window,kAXMainAttribute as CFString,kCFBooleanTrue)
        AXUIElementPerformAction(window,kAXRaiseAction as CFString)
        AXUIElementSetAttributeValue(window,kAXFocusedAttribute as CFString,kCFBooleanTrue)
    }
}

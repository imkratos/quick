import AppKit
import Carbon
import ApplicationServices

extension Store {
    var modifierFlag: NSEvent.ModifierFlags { switch saved.modifier { case .command: return .command; case .control: return .control; case .shift: return .shift; default: return .option } }
    var silentNow: Bool {
        guard !saved.silent.isEmpty, let path = NSWorkspace.shared.frontmostApplication?.bundleURL?.path else { return false }
        return saved.silent.contains { $0.path == path }
    }
    func choose(_ entry: Entry, with event: NSEvent) {
        consumedKeys.insert(event.keyCode)
        guard eventTap != nil || fallbackHotKeys[event.keyCode] != nil else {
            message = text("此快捷键无法注册，请更换按键或授权辅助功能。")
            return
        }
        if let index = apps.firstIndex(of:entry) { selected = index }
        activate(entry)
    }
    func endSession() {
        dismiss()
        phase = .idle
        sessionApps = nil
        unregisterFallbackHotKeys(keeping:consumedKeys)
    }

    func handle(_ event: NSEvent) -> Bool {
        if event.type == .keyUp, consumedKeys.remove(event.keyCode) != nil {
            if !held { unregisterFallbackHotKeys(keeping:consumedKeys) }
            else if !showing { removeNavigationKeys() }
            return true
        }
        if event.type == .keyDown, consumedKeys.contains(event.keyCode) { return true }
        guard !editingShortcut, event.type == .flagsChanged || event.type == .keyDown else { return false }
        let flags = event.modifierFlags.intersection([.option,.command,.control,.shift,.function])
        guard flags.contains(modifierFlag) else {
            if held { endSession() }
            return false
        }
        // Arrow keys carry the function flag even on a standard keyboard.
        let arrows = [123,124].contains(event.keyCode)
        guard flags == modifierFlag || (arrows && flags == modifierFlag.union(.function)) else { return false }
        if event.type == .flagsChanged {
            if phase == .preview { dismiss() }
            guard !held else { return false }
            if saved.doublePress && doublePressWindow.press(at:ProcessInfo.processInfo.systemUptime) {
                enabled.toggle()
                return false
            }
            guard enabled, !(silentNow && saved.disableSilentKeys) else { return false }
            sessionApps = availableApps
            phase = .waiting
            if eventTap == nil && directKeys { registerFallbackHotKeys() }
            if saved.delay != Mechanics.neverDisplayDelay {
                let display = Timer(timeInterval:saved.delay,repeats:false) { [weak self] _ in
                    guard let self, self.phase == .waiting else { return }
                    self.present()
                }
                timer = display
                RunLoop.main.add(display,forMode:.common)
            }
            return false
        }
        guard enabled, !event.isARepeat, !(silentNow && saved.disableSilentKeys) else { return false }
        if NSApp.isActive && flags == .command && [12,43].contains(event.keyCode) { return false }
        if event.keyCode == 53 {
            guard showing else { return false }
            consumedKeys.insert(event.keyCode)
            dismiss()
            return true
        }
        if arrows || event.keyCode == 48 {
            guard showing, !apps.isEmpty else { return false }
            consumedKeys.insert(event.keyCode)
            selected = (selected + (event.keyCode == 123 ? apps.count - 1 : 1)) % apps.count
            return true
        }
        if event.keyCode == 36, showing, apps.indices.contains(selected) {
            choose(apps[selected],with:event)
            return true
        }
        guard showing || directKeys else { return false }
        let key = event.charactersIgnoringModifiers?.uppercased() ?? ""
        if let entry = apps.first(where: { !$0.key.isEmpty && $0.key == key }) {
            if !held { phase = .hidden; sessionApps = availableApps }
            choose(entry,with:event)
            return true
        }
        return false
    }

    // Protect typing and standard Command/Control shortcuts before the overlay opens.
    var directKeys: Bool { phase == .hidden || modifierFlag == .option || saved.delay == Mechanics.neverDisplayDelay || (silentNow && !saved.disableSilentKeys) }

    func installMonitor() {
        guard eventTap == nil, local == nil, global == nil else { return }
        // A session event tap consumes assigned keys so they never type into the active app.
        let mask = (1 << CGEventType.flagsChanged.rawValue) | (1 << CGEventType.keyDown.rawValue) | (1 << CGEventType.keyUp.rawValue)
        eventTap = AXIsProcessTrusted() ? CGEvent.tapCreate(tap:.cgSessionEventTap, place:.headInsertEventTap, options:.defaultTap, eventsOfInterest:CGEventMask(mask), callback: { _, type, event, context in
            guard let context else { return Unmanaged.passUnretained(event) }
            let store = Unmanaged<Store>.fromOpaque(context).takeUnretainedValue()
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput { store.resetInteraction(); if let tap = store.eventTap { CGEvent.tapEnable(tap:tap,enable:true) }; return Unmanaged.passUnretained(event) }
            guard let e = NSEvent(cgEvent:event) else { return Unmanaged.passUnretained(event) }
            return store.handle(e) ? nil : Unmanaged.passUnretained(event)
        }, userInfo:Unmanaged.passUnretained(self).toOpaque()) : nil
        globalShortcutsAvailable = eventTap != nil && AXIsProcessTrusted()
        if let tap = eventTap { eventSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault,tap,0); CFRunLoopAddSource(CFRunLoopGetMain(),eventSource,.commonModes); CGEvent.tapEnable(tap:tap,enable:true) }
        else { installFallbackMonitor() }
        monitorRetry = Timer.scheduledTimer(withTimeInterval:2,repeats:true) { [weak self] _ in
            self?.refreshMonitor()
        }
    }
    func refreshMonitor() {
        guard monitorRetry != nil else { return }
        if saved.mode == .dock { refreshDock() }
        let working = eventTap.map { CFMachPortIsValid($0) && CGEvent.tapIsEnabled(tap:$0) }
        guard needsMonitorChange(trusted:AXIsProcessTrusted(),tapWorking:working) else { return }
        removeMonitor()
        installMonitor()
    }

    func needsMonitorChange(trusted: Bool, tapWorking: Bool?) -> Bool {
        if let tapWorking { return !trusted || !tapWorking }
        return trusted && !held && !showing && consumedKeys.isEmpty
    }
    func installFallbackMonitor() {
        var types = [EventTypeSpec(eventClass:OSType(kEventClassKeyboard),eventKind:UInt32(kEventHotKeyPressed)),
                     EventTypeSpec(eventClass:OSType(kEventClassKeyboard),eventKind:UInt32(kEventHotKeyReleased))]
        let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            var id = EventHotKeyID()
            let result = GetEventParameter(event,EventParamName(kEventParamDirectObject),EventParamType(typeEventHotKeyID),nil,MemoryLayout<EventHotKeyID>.size,nil,&id)
            guard result == noErr, id.signature == 0x47535743 else { return OSStatus(eventNotHandledErr) }
            let store = Unmanaged<Store>.fromOpaque(context).takeUnretainedValue()
            let code = UInt16(id.id)
            let down = GetEventKind(event) == UInt32(kEventHotKeyPressed)
            let key = store.fallbackCharacters[code] ?? ""
            if let e = NSEvent.keyEvent(with:down ? .keyDown : .keyUp,location:.zero,modifierFlags:store.modifierFlag,timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:0,context:nil,characters:key,charactersIgnoringModifiers:key,isARepeat:false,keyCode:code) { _ = store.handle(e) }
            return noErr
        },types.count,&types,Unmanaged.passUnretained(self).toOpaque(),&fallbackHandler)
        if status != noErr { message = text("此快捷键无法注册，请更换按键或授权辅助功能。") }
        local = NSEvent.addLocalMonitorForEvents(matching:[.flagsChanged,.keyDown,.keyUp]) { [weak self] event in self?.handle(event) == true ? nil : event }
        global = NSEvent.addGlobalMonitorForEvents(matching:[.flagsChanged]) { [weak self] e in _ = self?.handle(e) }
    }
    func registerFallbackHotKeys() {
        guard fallbackHandler != nil else { return }
        // Resolve ASCII keys using the current layout, including Chinese input sources.
        let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource().takeRetainedValue()
        guard let raw = TISGetInputSourceProperty(source,kTISPropertyUnicodeKeyLayoutData) else { return }
        let data = unsafeBitCast(raw,to:CFData.self)
        let layout = UnsafeRawPointer(CFDataGetBytePtr(data)!).assumingMemoryBound(to:UCKeyboardLayout.self)
        let assigned = Set(apps.map { $0.key.uppercased() }.filter { !$0.isEmpty })
        let modifiers: UInt32 = modifierFlag == .command ? UInt32(cmdKey) : modifierFlag == .control ? UInt32(controlKey) : modifierFlag == .shift ? UInt32(shiftKey) : UInt32(optionKey)
        for code in UInt16(0)..<128 {
            var dead: UInt32 = 0; var length = 0
            var chars = [UniChar](repeating:0,count:4)
            let result = UCKeyTranslate(layout,code,UInt16(kUCKeyActionDown),0,UInt32(LMGetKbdType()),OptionBits(kUCKeyTranslateNoDeadKeysMask),&dead,chars.count,&length,&chars)
            let key = result == noErr ? String(utf16CodeUnits:chars,count:length).uppercased() : ""
            guard fallbackHotKeys[code] == nil,
                  assigned.contains(key) || (showing && navigationKeys.contains(code)) else { continue }
            var reference: EventHotKeyRef?
            if RegisterEventHotKey(UInt32(code),modifiers,EventHotKeyID(signature:0x47535743,id:UInt32(code)),GetApplicationEventTarget(),0,&reference) == noErr, let reference {
                fallbackHotKeys[code] = reference; fallbackCharacters[code] = key
            } else {
                message = text("此快捷键无法注册，请更换按键或授权辅助功能。")
            }
        }
    }
    private var navigationKeys: Set<UInt16> { [36,48,53,123,124] }
    func removeNavigationKeys() {
        let keep = directKeys ? Set(fallbackHotKeys.keys).subtracting(navigationKeys) : []
        unregisterFallbackHotKeys(keeping:keep.union(consumedKeys))
    }
    func unregisterFallbackHotKeys(keeping keys: Set<UInt16> = []) {
        for (code, reference) in fallbackHotKeys where !keys.contains(code) {
            UnregisterEventHotKey(reference)
            fallbackHotKeys.removeValue(forKey:code)
            fallbackCharacters.removeValue(forKey:code)
        }
    }
    func resetInteraction() {
        editingShortcut = false; pendingFocus = nil
        consumedKeys.removeAll()
        endSession()
    }
    func removeMonitor() {
        resetInteraction()
        globalShortcutsAvailable = false
        monitorRetry?.invalidate(); monitorRetry = nil
        if let fallbackHandler { RemoveEventHandler(fallbackHandler); self.fallbackHandler = nil }
        if let local { NSEvent.removeMonitor(local); self.local = nil }
        if let global { NSEvent.removeMonitor(global); self.global = nil }
        if let eventTap { CGEvent.tapEnable(tap:eventTap,enable:false); CFMachPortInvalidate(eventTap); self.eventTap = nil }
        if let eventSource { CFRunLoopRemoveSource(CFRunLoopGetMain(),eventSource,.commonModes); self.eventSource = nil }
    }
}

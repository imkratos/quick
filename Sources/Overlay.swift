import SwiftUI
import AppKit

extension Store {
    var overlayHeight: CGFloat { 126 + saved.size * 32 }
    func present() {
        guard enabled, !silentNow else { return }
        selected = 0
        phase = held ? .visible : .preview
        if held && eventTap == nil { registerFallbackHotKeys() }
        if overlay == nil {
            let p = NSPanel(contentRect: .zero, styleMask: [.borderless,.nonactivatingPanel], backing: .buffered, defer: false)
            p.hidesOnDeactivate = false; p.isReleasedWhenClosed = false
            p.level = .statusBar; p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = true
            p.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary]; overlay = p
        }
        if NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency || NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast {
            overlay?.contentView = NSHostingView(rootView:SwitchBar(store:self,compact:true))
        } else {
            // Put the glass at the window root so its backdrop is the desktop, not another hosting layer.
            let glass = NSGlassEffectView()
            glass.cornerRadius = 26
            let transparency = saved.glassTransparency ?? .high
            glass.style = transparency == .high ? .clear : .regular
            glass.tintColor = transparency == .low ? NSColor.windowBackgroundColor.withAlphaComponent(0.35) : nil
            let hosting = NSHostingView(rootView:SwitchBar(store:self,compact:false))
            hosting.sizingOptions = []
            glass.contentView = hosting
            overlay?.contentView = glass
        }
        let point = NSEvent.mouseLocation
        let screen = (saved.activeScreen ? NSScreen.screens.first { $0.frame.contains(point) } : NSScreen.main) ?? NSScreen.screens[0]
        let width = min(max(apps.isEmpty ? 280 : 0, CGFloat(apps.count) * (82 + saved.size * 32) + 16), screen.visibleFrame.width - 60)
        let height = overlayHeight
        let area = screen.visibleFrame
        let y = saved.position == .bottom ? area.minY + 40 : saved.position == .top ? area.maxY - height - 40 : area.minY + (area.height-height)*saved.y
        overlay?.setFrame(NSRect(x:area.minX + (area.width-width)*saved.x,y:y,width:width,height:height), display:true)
        overlay?.orderFrontRegardless()
        hideTimer?.invalidate()
        if saved.hideAfter > 0 { hideTimer = Timer.scheduledTimer(withTimeInterval:saved.hideAfter,repeats:false) { [weak self] _ in self?.dismiss() } }
    }
    func dismiss() {
        phase = held ? .hidden : .idle
        overlay?.orderOut(nil)
        timer?.invalidate(); timer = nil
        hideTimer?.invalidate(); hideTimer = nil
        if !fallbackHotKeys.isEmpty { removeNavigationKeys() }
    }
}

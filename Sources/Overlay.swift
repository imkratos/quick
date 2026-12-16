import AppKit
import SwiftUI

private struct SwitcherStrip: View {
    @Environment(\.colorScheme) private var colorScheme
    let apps: [Entry]
    let language: AppLanguage
    let scale: Double

    var iconSize: CGFloat { 62 + scale * 32 }
    var tileWidth: CGFloat { iconSize + 12 }
    var height: CGFloat { iconSize + 70 }
    var width: CGFloat { apps.isEmpty ? 280 : 32 + CGFloat(apps.count) * (tileWidth + 4) - 4 }
    private var backdrop: Color { colorScheme == .dark ? .black : .white }
    private var outline: RoundedRectangle { RoundedRectangle(cornerRadius: QuickLayout.switcherCorner) }

    var body: some View {
        if apps.isEmpty {
            EmptyList(title: language.text("暂无 App，请在设置中添加"), symbol: "square.grid.2x2")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(backdrop.opacity(0.45), in: outline)
        } else {
            ScrollView(.horizontal) {
                LazyHStack(spacing: 4) {
                    ForEach(apps) { entry in
                        VStack(spacing: 5) {
                            Image(nsImage: entry.icon)
                                .resizable().interpolation(.high)
                                .frame(width: iconSize, height: iconSize)
                            Text(entry.name)
                                .font(.callout)
                                .lineLimit(1).truncationMode(.middle)
                            Text(entry.key.isEmpty ? "—" : entry.key)
                                .font(.system(.subheadline, design: .rounded, weight: .semibold))
                                .frame(minWidth: 25, minHeight: 18)
                                .background(backdrop.opacity(0.32), in: RoundedRectangle(cornerRadius: 6))
                                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.primary.opacity(0.15), lineWidth: 0.5))
                        }
                        .frame(width: tileWidth)
                        .help(entry.name)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(entry.name)
                        .accessibilityValue(entry.key.isEmpty ? "" : language.text("快捷键 %@", entry.key))
                    }
                }
                .padding(.horizontal, 16)
                .frame(height: height)
            }
            .scrollIndicators(.never)
            .background {
                outline.fill(LinearGradient(colors: [.clear, backdrop.opacity(colorScheme == .dark ? 0.48 : 0.28)],
                                            startPoint: UnitPoint(x: 0.5, y: 0.2), endPoint: UnitPoint(x: 0.5, y: 0.67)))
            }
            .overlay {
                outline.strokeBorder(LinearGradient(colors: [.white.opacity(0.55), .white.opacity(0.06), .white.opacity(0.25)],
                                                    startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 0.75)
                    .allowsHitTesting(false)
            }
        }
    }
}

private func applyTransparency(_ transparency: GlassTransparency, to view: NSView) {
    if #available(macOS 26.0, *), let glass = view as? NSGlassEffectView {
        glass.style = transparency == .high ? .clear : .regular
        switch transparency {
        case .high: glass.tintColor = nil
        case .medium: glass.tintColor = NSColor.windowBackgroundColor.withAlphaComponent(0.20)
        case .low: glass.tintColor = NSColor.windowBackgroundColor.withAlphaComponent(0.45)
        }
    } else if let material = view as? NSVisualEffectView {
        switch transparency {
        case .high: material.material = .sidebar
        case .medium: material.material = .popover
        case .low: material.material = .sheet
        }
    }
}

private func switcherSurface(
    _ host: NSHostingView<SwitcherStrip>, transparency: GlassTransparency,
    opaque: Bool, contrast: Bool, behindWindow: Bool
) -> NSView {
    host.sizingOptions = []
    if #available(macOS 26.0, *), !opaque {
        let glass = NSGlassEffectView()
        glass.cornerRadius = QuickLayout.switcherCorner
        glass.contentView = host
        applyTransparency(transparency, to: glass)
        return glass
    }

    if opaque {
        let box = NSBox()
        box.boxType = .custom
        box.titlePosition = .noTitle
        box.cornerRadius = QuickLayout.switcherCorner
        box.fillColor = .windowBackgroundColor
        box.borderWidth = contrast ? 1 : 0
        box.borderColor = .separatorColor
        box.contentViewMargins = .zero
        box.contentView = host
        return box
    }

    let surface = NSVisualEffectView()
    surface.blendingMode = behindWindow ? .behindWindow : .withinWindow
    surface.state = .active
    applyTransparency(transparency, to: surface)
    surface.wantsLayer = true
    surface.layer?.cornerRadius = QuickLayout.switcherCorner
    surface.layer?.cornerCurve = .continuous
    surface.layer?.masksToBounds = true
    host.translatesAutoresizingMaskIntoConstraints = false
    surface.addSubview(host)
    NSLayoutConstraint.activate([
        host.leadingAnchor.constraint(equalTo: surface.leadingAnchor),
        host.trailingAnchor.constraint(equalTo: surface.trailingAnchor),
        host.topAnchor.constraint(equalTo: surface.topAnchor),
        host.bottomAnchor.constraint(equalTo: surface.bottomAnchor)
    ])
    return surface
}

struct SwitcherPreview: View {
    @ObservedObject var store: Store
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let strip = SwitcherStrip(apps: store.availableApps, language: store.language, scale: store.saved.size)
        Surface(strip: strip, transparency: store.saved.glassTransparency ?? .high,
                opaque: reduceTransparency || contrast == .increased, contrast: contrast == .increased)
            .id(contrast == .increased ? 2 : reduceTransparency ? 1 : 0)
            .frame(height: strip.height)
            .frame(maxWidth: strip.width)
    }

    private struct Surface: NSViewRepresentable {
        let strip: SwitcherStrip
        let transparency: GlassTransparency
        let opaque: Bool
        let contrast: Bool

        func makeCoordinator() -> NSHostingView<SwitcherStrip> { NSHostingView(rootView: strip) }

        func makeNSView(context: Context) -> NSView {
            switcherSurface(context.coordinator, transparency: transparency, opaque: opaque,
                            contrast: contrast, behindWindow: false)
        }

        func updateNSView(_ view: NSView, context: Context) {
            context.coordinator.rootView = strip
            applyTransparency(transparency, to: view)
        }
    }
}

extension Store {
    func present() {
        guard enabled, !silentNow else { return }
        phase = held ? .visible : .preview
        if held && eventTap == nil { registerFallbackHotKeys() }
        if overlay == nil {
            let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            panel.hidesOnDeactivate = false
            panel.isReleasedWhenClosed = false
            panel.level = .statusBar
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = true
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            overlay = panel
        }
        overlay?.animationBehavior = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? .none : .utilityWindow
        updateOverlay()
        overlay?.orderFrontRegardless()
        hideTimer?.invalidate()
        if saved.hideAfter > 0 {
            hideTimer = Timer.scheduledTimer(withTimeInterval: saved.hideAfter, repeats: false) { [weak self] _ in self?.dismiss() }
        }
    }

    func updateOverlay() {
        guard let overlay, showing else { return }
        let strip = SwitcherStrip(apps: apps, language: language, scale: saved.size)
        let workspace = NSWorkspace.shared
        let contrast = workspace.accessibilityDisplayShouldIncreaseContrast
        overlay.contentView = switcherSurface(
            NSHostingView(rootView: strip), transparency: saved.glassTransparency ?? .high,
            opaque: workspace.accessibilityDisplayShouldReduceTransparency || contrast,
            contrast: contrast, behindWindow: true
        )
        let point = NSEvent.mouseLocation
        let screen = (saved.activeScreen ? NSScreen.screens.first { $0.frame.contains(point) } : NSScreen.main) ?? NSScreen.screens.first
        guard let area = screen?.visibleFrame else { return }
        let width = min(strip.width, area.width - 60)
        let height = strip.height
        let y: CGFloat
        switch saved.position {
        case .bottom: y = area.minY + 40
        case .top: y = area.maxY - height - 40
        case .center: y = area.minY + (area.height - height) * saved.y
        }
        overlay.setFrame(NSRect(x: area.minX + (area.width - width) * saved.x, y: y, width: width, height: height), display: true)
    }

    func dismiss() {
        phase = held ? .hidden : .idle
        overlay?.orderOut(nil)
        timer?.invalidate(); timer = nil
        hideTimer?.invalidate(); hideTimer = nil
        if !fallbackHotKeys.isEmpty { removeOverlayHotKeys() }
    }
}

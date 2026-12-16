import AppKit
import SwiftUI

private struct SwitcherStrip: View {
    @Environment(\.colorScheme) private var colorScheme
    let apps: [Entry]
    let language: AppLanguage
    let scale: Double
    let transparency: GlassTransparency
    let opaque: Bool

    var clear: Bool { transparency == .high && !opaque }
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
                .background(backdrop.opacity(clear ? 0.75 : 0.45), in: outline)
        } else {
            ScrollView(.horizontal) {
                LazyHStack(spacing: 4) {
                    ForEach(apps) { entry in
                        VStack(spacing: 5) {
                            Image(nsImage: entry.icon)
                                .resizable().interpolation(.high)
                                .frame(width: iconSize, height: iconSize)
                            Text(entry.name)
                                .font(.callout.weight(clear ? .medium : .regular))
                                .lineLimit(1).truncationMode(.middle)
                                .shadow(color: .black.opacity(clear ? 0.95 : 0), radius: 1, y: 0.5)
                                .shadow(color: .black.opacity(clear ? 0.8 : 0), radius: 2)
                            Text(entry.key.isEmpty ? "—" : entry.key)
                                .font(.system(.subheadline, design: .rounded, weight: .semibold))
                                .frame(minWidth: 25, minHeight: 18)
                                .background(clear ? .black.opacity(0.55) : backdrop.opacity(0.32), in: RoundedRectangle(cornerRadius: 6))
                                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.primary.opacity(0.15), lineWidth: 0.5))
                        }
                        .foregroundStyle(clear ? Color.white : Color.primary)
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
                if clear {
                    if #available(macOS 26.0, *) {
                        // Only fade the glass. Icons and labels stay fully opaque.
                        Color.clear.glassEffect(.clear, in: outline)
                            .environment(\.colorScheme, .dark)
                            .opacity(0.62)
                    } else {
                        outline.fill(.black.opacity(0.15))
                    }
                } else {
                    outline.fill(LinearGradient(colors: [.clear, backdrop.opacity(colorScheme == .dark ? 0.48 : 0.28)],
                                                startPoint: UnitPoint(x: 0.5, y: 0.2), endPoint: UnitPoint(x: 0.5, y: 0.67)))
                }
            }
            .overlay {
                outline.strokeBorder(LinearGradient(colors: [.white.opacity(0.55), .white.opacity(0.06), .white.opacity(0.25)],
                                                    startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 0.75)
                    .allowsHitTesting(false)
            }
        }
    }
}

private func switcherSurface(
    _ host: NSHostingView<SwitcherStrip>, contrast: Bool, behindWindow: Bool
) -> NSView {
    host.sizingOptions = []
    let strip = host.rootView
    if strip.clear { return host }

    if strip.opaque {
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

    if #available(macOS 26.0, *) {
        let glass = NSGlassEffectView()
        glass.cornerRadius = QuickLayout.switcherCorner
        glass.contentView = host
        glass.style = .regular
        glass.tintColor = NSColor.windowBackgroundColor.withAlphaComponent(strip.transparency == .medium ? 0.20 : 0.45)
        return glass
    }

    let surface = NSVisualEffectView()
    surface.blendingMode = behindWindow ? .behindWindow : .withinWindow
    surface.state = .active
    surface.material = strip.transparency == .medium ? .popover : .sheet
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
        let strip = SwitcherStrip(apps: store.availableApps, language: store.language, scale: store.saved.size,
                                  transparency: store.saved.glassTransparency ?? .high,
                                  opaque: reduceTransparency || contrast == .increased)
        Surface(strip: strip, contrast: contrast == .increased)
            .id(strip.transparency)
            .id(contrast == .increased ? 2 : reduceTransparency ? 1 : 0)
            .frame(height: strip.height)
            .frame(maxWidth: strip.width)
    }

    private struct Surface: NSViewRepresentable {
        let strip: SwitcherStrip
        let contrast: Bool

        func makeCoordinator() -> NSHostingView<SwitcherStrip> { NSHostingView(rootView: strip) }

        func makeNSView(context: Context) -> NSView {
            switcherSurface(context.coordinator, contrast: contrast, behindWindow: false)
        }

        func updateNSView(_ view: NSView, context: Context) {
            context.coordinator.rootView = strip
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
        let workspace = NSWorkspace.shared
        let contrast = workspace.accessibilityDisplayShouldIncreaseContrast
        let strip = SwitcherStrip(apps: apps, language: language, scale: saved.size,
                                  transparency: saved.glassTransparency ?? .high,
                                  opaque: workspace.accessibilityDisplayShouldReduceTransparency || contrast)
        overlay.contentView = switcherSurface(NSHostingView(rootView: strip), contrast: contrast, behindWindow: true)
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

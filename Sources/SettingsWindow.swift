import AppKit
import Combine
import Sparkle
import SwiftUI

final class SettingsWindowController: NSWindowController, NSToolbarDelegate, NSSearchFieldDelegate {
    private static let previewID = NSToolbarItem.Identifier("quick.preview")
    private static let searchID = NSToolbarItem.Identifier("quick.search")
    private let store: Store
    private let split = NSSplitViewController()
    private var previewItem: NSToolbarItem?
    private var searchItem: NSSearchToolbarItem?
    private var observers = Set<AnyCancellable>()

    init(store: Store, updater: SPUUpdater, restoreFrame: Bool) {
        self.store = store
        let sidebarHost = NSHostingController(rootView: SettingsSidebar(store: store))
        let contentHost = NSHostingController(rootView: ContentView(store: store, updater: updater))
        sidebarHost.sizingOptions = []
        contentHost.sizingOptions = []
        let sidebar = NSSplitViewItem(sidebarWithViewController: sidebarHost)
        sidebar.canCollapse = true
        sidebar.minimumThickness = 170
        sidebar.maximumThickness = 254
        sidebar.preferredThicknessFraction = 0.23
        let content = NSSplitViewItem(viewController: contentHost)
        content.minimumThickness = 470
        split.splitView.isVertical = true
        split.addSplitViewItem(sidebar)
        split.addSplitViewItem(content)

        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 850, height: 590),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.contentViewController = split
        window.contentMinSize = NSSize(width: 650, height: 455)
        window.collectionBehavior.insert(.fullScreenPrimary)
        window.isReleasedWhenClosed = false
        window.tabbingMode = .disallowed
        window.toolbarStyle = .unified
        super.init(window: window)

        let toolbar = NSToolbar(identifier: "quick.settings.toolbar")
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        window.toolbar = toolbar
        window.setContentSize(NSSize(width: 850, height: 590))
        window.center()
        if restoreFrame { window.setFrameAutosaveName("quick.settings") }
        refreshChrome()

        store.$page.removeDuplicates().dropFirst().receive(on: RunLoop.main).sink { [weak self] page in
            guard let self else { return }
            if self.store.searchText.isEmpty && self.searchItem?.searchField.stringValue.isEmpty == false { self.clearSearch() }
            self.refreshChrome(page: page)
        }.store(in: &observers)
        store.$saved.map { $0.language }.removeDuplicates().dropFirst().sink { [weak self] _ in
            DispatchQueue.main.async { self?.refreshChrome() }
        }.store(in: &observers)
        Publishers.CombineLatest(store.$enabled.removeDuplicates(), store.$phase.removeDuplicates())
            .sink { [weak self] enabled, phase in
                self?.refreshPreview(enabled: enabled, phase: phase)
            }.store(in: &observers)
        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification)
            .receive(on: RunLoop.main)
            .sink { [weak store] _ in store?.updateOverlay() }
            .store(in: &observers)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.toggleSidebar, .sidebarTrackingSeparator, .flexibleSpace, Self.previewID, Self.searchID]
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarAllowedItemIdentifiers(toolbar)
    }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier identifier: NSToolbarItem.Identifier,
                 willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        switch identifier {
        case Self.previewID:
            let item = NSToolbarItem(itemIdentifier: identifier)
            item.target = self
            item.action = #selector(togglePreview)
            item.autovalidates = false
            previewItem = item
            refreshPreview(enabled: store.enabled, phase: store.phase)
            return item
        case Self.searchID:
            let item = NSSearchToolbarItem(itemIdentifier: identifier)
            item.searchField.delegate = self
            item.preferredWidthForSearchField = 212
            let searchWidth = item.searchField.widthAnchor.constraint(lessThanOrEqualToConstant: 214)
            searchWidth.priority = .defaultHigh
            searchWidth.isActive = true
            searchItem = item
            return item
        default:
            return nil
        }
    }

    @objc private func togglePreview() {
        if store.showing { store.endSession() } else { store.present() }
    }

    @objc func find(_ sender: Any?) {
        if !canSearch(store.page) { store.page = "配置" }
        searchItem?.beginSearchInteraction()
    }

    private func canSearch(_ page: String) -> Bool { ["配置", "静默模式", "用量"].contains(page) }

    private func clearSearch() {
        searchItem?.searchField.stringValue = ""
        searchItem?.endSearchInteraction()
        store.editingSearch = false
        store.searchText = ""
    }

    func controlTextDidBeginEditing(_ notification: Notification) {
        store.editingSearch = true
        store.endSession()
    }

    func controlTextDidChange(_ notification: Notification) {
        guard let field = notification.object as? NSSearchField else { return }
        let query = field.stringValue
        if !canSearch(store.page) && !query.isEmpty { store.page = "配置" }
        store.searchText = query
    }

    func controlTextDidEndEditing(_ notification: Notification) { store.editingSearch = false }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        guard commandSelector == #selector(NSResponder.cancelOperation(_:)) else { return false }
        clearSearch()
        return true
    }

    private func refreshChrome(page: String? = nil) {
        window?.title = store.text(page ?? store.page)
        searchItem?.label = store.text("搜索")
        searchItem?.paletteLabel = store.text("搜索")
        searchItem?.searchField.placeholderString = store.text("搜索 App")
        searchItem?.searchField.setAccessibilityLabel(store.text("搜索 App"))
        refreshPreview(enabled: store.enabled, phase: store.phase)
    }

    private func refreshPreview(enabled: Bool, phase: Store.Phase) {
        let visible = phase == .preview || phase == .visible
        let title = store.text(visible ? "关闭预览" : "预览切换器")
        previewItem?.label = title
        previewItem?.paletteLabel = title
        previewItem?.toolTip = title
        previewItem?.image = NSImage(systemSymbolName: visible ? "stop" : "play", accessibilityDescription: title)
        previewItem?.isEnabled = enabled
    }
}

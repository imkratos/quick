import AppKit
import SwiftUI
import UniformTypeIdentifiers

private struct AppDrag: Codable, Transferable {
    let path: String

    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .json)
            .visibility(.ownProcess)
    }
}

struct ConfigurationView: View {
    @ObservedObject var store: Store
    @State private var selection: String?
    @State private var showOptions = false
    @State private var showProfiles = false
    @State private var showExcluded = false
    @State private var shortcutError: String?
    @FocusState private var shortcutFocus: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var custom: Bool { store.saved.mode == .custom }
    private var search: String { store.searchText.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        let apps = custom ? store.saved.apps : store.availableApps
        let visible = apps.filter { $0.matches(search) }

        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: QuickLayout.spacing) {
                    Picker(store.text("模式"), selection: $store.saved.mode) {
                        ForEach(SwitchMode.allCases, id: \.self) { Text(store.text($0.rawValue)).tag($0) }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    Spacer(minLength: 0)
                    Text(store.text(store.enabled ? "已启用" : "已暂停"))
                        .foregroundStyle(.secondary)
                    Toggle(store.text("启用切换器"), isOn: $store.enabled)
                        .labelsHidden().toggleStyle(.switch).controlSize(.small)
                }
                Text(store.text(modeHelp))
                    .font(.callout).foregroundStyle(.secondary)
            }
            .padding(.horizontal, QuickLayout.pageInset)
            .padding(.top, 13).padding(.bottom, 15)

            Group {
                if visible.isEmpty {
                    EmptyList(
                        title: store.text(search.isEmpty ? "尚未添加 App" : "没有搜索结果"),
                        symbol: search.isEmpty ? "square.grid.2x2" : "magnifyingglass",
                        detail: search.isEmpty && custom ? store.text("添加 App 后即可设置切换快捷键。") : nil
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .transition(.opacity)
                } else {
                    Table(of: Entry.self, selection: $selection) {
                        TableColumn("App") { AppName(entry: $0) }
                        TableColumn(store.text("快捷键") + " · " + String(store.saved.modifier.rawValue.prefix(1))) { entry in
                            if custom {
                                ShortcutField(entry: entry, store: store, error: $shortcutError, focus: $shortcutFocus)
                            } else {
                                Text(entry.key.isEmpty ? "—" : entry.key)
                                    .font(.body.monospaced())
                                    .foregroundStyle(entry.key.isEmpty ? .secondary : .primary)
                            }
                        }
                        .width(min: 85, ideal: 98, max: 115)
                    } rows: {
                        ForEach(visible) { entry in
                            if custom {
                                TableRow(entry)
                                    .draggable(AppDrag(path: entry.path))
                                    .dropDestination(for: AppDrag.self) { items in
                                        if let path = items.first?.path { move(path, to: entry.path) }
                                    }
                            } else {
                                TableRow(entry)
                            }
                        }
                    }
                    .tableStyle(.inset(alternatesRowBackgrounds: false))
                    .contextMenu(forSelectionType: String.self) { ids in
                        if let id = ids.first, let entry = apps.first(where: { $0.id == id }), !entry.key.isEmpty {
                            Button(store.text("拷贝快捷键"), systemImage: "document.on.document") {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(store.saved.modifier.rawValue + " + " + entry.key, forType: .string)
                            }
                        }
                        if custom && !ids.isEmpty {
                            Button(store.text("移除 App"), systemImage: "minus.circle", role: .destructive) {
                                store.saved.apps.removeAll { ids.contains($0.id) }
                            }
                        }
                    }
                }
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.14), value: visible.isEmpty)

            if let shortcutError {
                Label(shortcutError, systemImage: "exclamationmark.circle")
                    .font(.callout)
                    .foregroundStyle(.red)
                    .padding(.horizontal, QuickLayout.pageInset)
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            Divider()
            HStack(spacing: 8) {
                if custom {
                    Button(store.text("添加 App…"), systemImage: "plus") { store.pick("自定义") }
                        .labelStyle(.iconOnly).help(store.text("添加 App…"))
                    Button(store.text("移除 App"), systemImage: "minus") {
                        if let selection { store.saved.apps.removeAll { $0.id == selection } }
                    }
                    .labelStyle(.iconOnly).help(store.text("移除 App")).disabled(selection == nil)
                    Menu(store.text("配置"), systemImage: "ellipsis.circle") {
                        Button(store.text("从 Dock 载入")) {
                            store.refreshDock()
                            store.saved.apps = store.assignedApps(store.dock())
                        }
                        Button(store.text("从切换器载入")) { store.saved.apps = store.assignedApps(store.running()) }
                        Divider()
                        Button(store.text("管理配置…")) { showProfiles = true }
                        Button(store.text("导入…")) { store.importProfile() }
                        Button(store.text("导出…")) { store.exportProfile() }
                    }
                    .labelStyle(.iconOnly)
                    .help(store.text("管理配置…"))
                    .fixedSize()
                } else {
                    Button(store.text("快捷键设置"), systemImage: "keyboard") { showOptions = true }
                        .popover(isPresented: $showOptions) { shortcutOptions }
                    if store.saved.mode == .running {
                        Button(store.text("过滤 App"), systemImage: "line.3.horizontal.decrease") { showExcluded = true }
                    }
                }
                Spacer(minLength: 0)
                Text(store.text("%@ 个 App", visible.count.formatted(.number.locale(store.language.locale))))
                    .font(.callout.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .controlSize(.small)
            .padding(.horizontal, QuickLayout.pageInset)
            .padding(.vertical, 10)
        }
        .onChange(of: shortcutFocus) { _, value in
            store.editingShortcut = value != nil
            shortcutError = nil
        }
        .onChange(of: store.saved.mode) { _, _ in selection = nil; shortcutFocus = nil }
        .onChange(of: visible) { _, list in
            if let selection, !list.contains(where: { $0.id == selection }) { self.selection = nil }
        }
        .onDisappear { store.editingShortcut = false }
        .sheet(isPresented: $showProfiles) { ProfilesSheet(store: store) }
        .sheet(isPresented: $showExcluded) {
            VStack(alignment: .leading, spacing: QuickLayout.spacing) {
                Text(store.text("过滤 App")).font(.headline)
                AppRemovalList(store: store, entries: $store.saved.excluded, target: "过滤",
                               emptyTitle: "尚未添加 App", detail: "指定不应出现在运行中列表里的 App。")
                HStack {
                    Spacer()
                    Button(store.text("完成")) { showExcluded = false }.keyboardShortcut(.defaultAction)
                }
            }
            .padding(QuickLayout.pageInset)
            .frame(width: 480, height: 380)
        }
    }

    private var modeHelp: String {
        switch store.saved.mode {
        case .dock: return "跟随 Dock 中的 App。"
        case .running: return "显示正在运行的 App。"
        case .custom: return "拖动 App 可以排序，点击快捷键可以修改。"
        }
    }

    private var shortcutOptions: some View {
        Form {
            Picker(store.text("字符"), selection: $store.saved.characters) {
                ForEach(CharacterSetChoice.allCases, id: \.self) { Text(store.text($0.rawValue)).tag($0) }
            }
            Picker(store.text("键盘布局"), selection: $store.saved.keyboard) {
                ForEach(KeyboardArea.allCases, id: \.self) { Text(store.text($0.rawValue)).tag($0) }
            }
            if store.saved.mode == .dock {
                Toggle(store.text("将访达作为第一个 App"), isOn: $store.saved.finderFirst)
            }
        }
        .padding(16)
        .frame(width: 340)
    }

    private func move(_ path: String, to destination: String) {
        guard path != destination,
              let from = store.saved.apps.firstIndex(where: { $0.path == path }),
              let to = store.saved.apps.firstIndex(where: { $0.path == destination }) else { return }
        store.saved.apps.move(fromOffsets: IndexSet(integer: from), toOffset: to > from ? to + 1 : to)
    }
}

private struct ShortcutField: View {
    let entry: Entry
    let store: Store
    @Binding var error: String?
    var focus: FocusState<String?>.Binding
    @State private var draft: String?

    var body: some View {
        TextField("—", text: Binding(get: { draft ?? entry.key }, set: updateKey))
            .font(.body.monospaced())
            .textFieldStyle(.roundedBorder)
            .controlSize(.small)
            .frame(width: 45)
            .focused(focus, equals: entry.id)
            .accessibilityLabel(store.text("%@ 的快捷键", entry.name))
            .onChange(of: focus.wrappedValue) { _, id in
                if id != entry.id { draft = nil }
            }
            .onSubmit {
                if error == nil { focus.wrappedValue = nil }
            }
    }

    private func updateKey(_ value: String) {
        draft = value
        let key = value.uppercased()
        guard Entry.validKey(key) else {
            error = store.text("请输入单个英文字母或数字。")
            return
        }
        guard key.isEmpty || !store.saved.apps.contains(where: { $0.id != entry.id && $0.key == key }) else {
            error = store.text("按键 %@ 已被其他 App 使用，请选择其他按键。", key)
            return
        }
        error = nil
        if key != entry.key, let index = store.saved.apps.firstIndex(where: { $0.id == entry.id }) {
            store.saved.apps[index].key = key
        }
    }
}

struct SilentAppsView: View {
    @ObservedObject var store: Store

    var body: some View {
        VStack(alignment: .leading, spacing: QuickLayout.spacing) {
            Text(store.text("当前 App 在此列表中时，不显示切换器。"))
                .font(.callout).foregroundStyle(.secondary)
            AppRemovalList(store: store, entries: $store.saved.silent, target: "静默模式",
                           emptyTitle: "尚未添加 App", detail: "添加需要隐藏切换器的 App。", search: store.searchText)
            Toggle(store.text("同时禁用这些 App 内的切换快捷键"), isOn: $store.saved.disableSilentKeys)
        }
        .padding(QuickLayout.pageInset)
    }
}

private struct AppRemovalList: View {
    let store: Store
    @Binding var entries: [Entry]
    let target: String
    let emptyTitle: String
    let detail: String
    var search = ""
    @State private var selection: String?

    var body: some View {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let visible = entries.filter { $0.matches(query) }
        List(visible, selection: $selection) { entry in
            AppName(entry: entry)
        }
        .listStyle(.bordered(alternatesRowBackgrounds: false))
        .contextMenu(forSelectionType: String.self) { ids in
            if !ids.isEmpty {
                Button(store.text("移除 App"), systemImage: "minus.circle", role: .destructive) {
                    entries.removeAll { ids.contains($0.id) }
                }
            }
        }
        .overlay {
            if visible.isEmpty {
                EmptyList(
                    title: store.text(query.isEmpty ? emptyTitle : "没有搜索结果"),
                    symbol: query.isEmpty ? "square.grid.2x2" : "magnifyingglass",
                    detail: query.isEmpty ? store.text(detail) : nil
                )
                .allowsHitTesting(false)
            }
        }
        .onChange(of: visible) { _, list in
            if let selection, !list.contains(where: { $0.id == selection }) { self.selection = nil }
        }

        HStack {
            Button(store.text("添加 App…"), systemImage: "plus") { store.pick(target) }
            Button(store.text("移除 App"), systemImage: "minus") {
                if let selection { entries.removeAll { $0.id == selection } }
            }
            .labelStyle(.iconOnly).help(store.text("移除 App")).disabled(selection == nil)
        }
    }
}

struct UsageView: View {
    @ObservedObject var store: Store
    @State private var confirmClear = false

    var body: some View {
        let query = store.searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let rows = store.usage.counts.map { UsageRow(entry: Entry(path: $0.key, key: ""), count: $0.value) }
            .filter { $0.entry.matches(query) }
            .sorted {
                if $0.count == $1.count { return $0.entry.name.localizedStandardCompare($1.entry.name) == .orderedAscending }
                return $0.count > $1.count
            }

        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(store.usage.count.formatted(.number.locale(store.language.locale)))
                    .font(.title2.weight(.semibold).monospacedDigit())
                Text(store.text("次切换")).foregroundStyle(.secondary)
                Spacer()
                Button(store.text("清空用量…"), systemImage: "trash") { confirmClear = true }
                    .disabled(store.usage.count == 0)
            }
            .padding(.horizontal, QuickLayout.pageInset).padding(.vertical, 16)

            Table(rows) {
                TableColumn("App") { AppName(entry: $0.entry) }
                TableColumn(store.text("次数")) {
                    Text($0.count.formatted(.number.locale(store.language.locale))).monospacedDigit()
                }
                .width(min: 65, ideal: 82, max: 100)
                TableColumn(store.text("占比")) { row in
                    let share = Double(row.count) / Double(max(store.usage.count, 1))
                    ProgressView(value: min(max(share, 0), 1))
                        .accessibilityLabel(store.text("占比"))
                        .accessibilityValue(share.formatted(.percent.locale(store.language.locale)))
                }
                .width(min: 90, ideal: 140, max: 210)
            }
            .tableStyle(.inset(alternatesRowBackgrounds: false))
            .overlay {
                if rows.isEmpty {
                    EmptyList(title: store.text(query.isEmpty ? "暂无切换记录" : "没有搜索结果"),
                              symbol: query.isEmpty ? "chart.bar.xaxis" : "magnifyingglass")
                        .allowsHitTesting(false)
                }
            }
        }
        .alert(store.text("清空所有用量记录？"), isPresented: $confirmClear) {
            Button(store.text("取消"), role: .cancel) {}
            Button(store.text("清空"), role: .destructive) { store.clearUsage() }
        } message: {
            Text(store.text("总切换次数和每个 App 的记录都将清零，无法撤销。"))
        }
    }

    private struct UsageRow: Identifiable {
        let entry: Entry
        let count: Int
        var id: String { entry.id }
    }
}

private struct ProfilesSheet: View {
    @ObservedObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""

    var body: some View {
        VStack(alignment: .leading, spacing: QuickLayout.spacing) {
            Text(store.text("自定义配置")).font(.headline)
            HStack {
                TextField(store.text("配置名称"), text: $name)
                Button(store.text("保存配置")) {
                    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    store.saved.profiles.append(Profile(name: trimmed.isEmpty ? store.text("新配置") : trimmed, apps: store.saved.apps))
                    name = ""
                }
            }
            List(store.saved.profiles) { profile in
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(profile.name).lineLimit(1)
                        Text(store.text("%@ 个 App", profile.apps.count.formatted(.number.locale(store.language.locale))))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(store.text("载入")) { store.saved.apps = profile.apps; dismiss() }
                    Button(role: .destructive) {
                        store.saved.profiles.removeAll { $0.id == profile.id }
                    } label: {
                        Label(store.text("删除配置 %@", profile.name), systemImage: "trash")
                    }
                    .labelStyle(.iconOnly)
                }
            }
            .listStyle(.bordered(alternatesRowBackgrounds: false))
            .overlay {
                if store.saved.profiles.isEmpty {
                    EmptyList(title: store.text("尚未保存配置"), symbol: "folder")
                        .allowsHitTesting(false)
                }
            }
            HStack {
                Spacer()
                Button(store.text("完成")) { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(QuickLayout.pageInset)
        .frame(width: 480, height: 345)
    }
}

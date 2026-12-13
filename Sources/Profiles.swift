import AppKit
import UniformTypeIdentifiers

extension Profile {
    static func read(from url: URL) throws -> Profile {
        let limit = 1_048_576
        let file = try FileHandle(forReadingFrom:url)
        defer { try? file.close() }
        guard let data = try file.read(upToCount:limit + 1), data.count <= limit else {
            throw CocoaError(.fileReadTooLarge)
        }
        var profile = try JSONDecoder().decode(Profile.self,from:data)
        guard profile.apps.count <= 512 else { throw CocoaError(.fileReadTooLarge) }
        profile.id = UUID()
        var paths = Set<String>(), shortcuts = Set<String>()
        for i in profile.apps.indices {
            let path = profile.apps[i].path
            let key = profile.apps[i].key.uppercased()
            let app = URL(fileURLWithPath:path).standardizedFileURL
            guard path.hasPrefix("/"), app.pathExtension.lowercased() == "app",
                  let executable = Bundle(url:app)?.executableURL, FileManager.default.isExecutableFile(atPath:executable.path),
                  paths.insert(app.resolvingSymlinksInPath().path).inserted,
                  Entry.validKey(key), key.isEmpty || shortcuts.insert(key).inserted else {
                throw CocoaError(.fileReadCorruptFile)
            }
            profile.apps[i] = Entry(path:app.path,key:key)
        }
        return profile
    }
}

extension Store {
    func addApp(_ path: String) {
        guard !saved.apps.contains(where: { $0.path == path }) else { return }
        let used = Set(saved.apps.map(\.key))
        saved.apps.append(Entry(path:path,key:keys.first { !used.contains($0) } ?? ""))
    }

    func pick(_ target: String) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.applicationBundle]
        panel.allowsMultipleSelection = true
        panel.directoryURL = URL(fileURLWithPath:"/Applications")
        guard panel.runModal() == .OK else { return }
        for url in panel.urls {
            let entry = Entry(path:url.path,key:"")
            switch target {
            case "静默模式":
                if !saved.silent.contains(where:{$0.path == entry.path}) { saved.silent.append(entry) }
            case "过滤":
                if !saved.excluded.contains(where:{$0.path == entry.path}) { saved.excluded.append(entry) }
            default: addApp(url.path)
            }
        }
    }

    func exportProfile() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = text("quick配置.json")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try JSONEncoder().encode(Profile(name:text("自定义配置"),apps:saved.apps)).write(to:url,options:.atomic) }
        catch { message = error.localizedDescription }
    }

    func importProfile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let profile = try Profile.read(from:url)
            let confirm = NSAlert()
            confirm.messageText = text("导入配置 %@（%@ 个 App）？",profile.name,String(profile.apps.count))
            confirm.informativeText = text("导入将替换当前列表，未保存的列表会自动备份。")
            confirm.addButton(withTitle:text("导入"))
            confirm.addButton(withTitle:text("取消"))
            guard confirm.runModal() == .alertFirstButtonReturn else { return }
            if !saved.apps.isEmpty && !saved.profiles.contains(where: { $0.apps == saved.apps }) {
                saved.profiles.append(Profile(name:text("导入前备份"),apps:saved.apps))
            }
            saved.profiles.append(profile)
            saved.apps = profile.apps
            saved.mode = .custom
        } catch { message = text("无法导入：") + error.localizedDescription }
    }
}

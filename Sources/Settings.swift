import Foundation

struct Entry: Codable, Identifiable, Equatable {
    var id: String { path }
    var path: String
    var key: String
    var name: String { FileManager.default.displayName(atPath: path).replacingOccurrences(of: ".app", with: "") }
}
struct Profile: Codable, Identifiable { var id = UUID(); var name: String; var apps: [Entry] }
enum GlassTransparency: String, Codable, CaseIterable {
    case low = "低", medium = "中", high = "高"
}
// Raw values are the on-disk identifiers used by earlier releases.
enum SwitchMode: String, Codable, CaseIterable { case dock = "Dock", running = "切换器", custom = "自定义" }
enum CharacterSetChoice: String, Codable, CaseIterable { case all = "数字和字母", numbers = "仅数字", letters = "仅字母" }
enum KeyboardArea: String, Codable, CaseIterable { case full = "全键盘", left = "左手区域", right = "右手区域" }
enum Placement: String, Codable, CaseIterable { case top = "顶部", center = "中部", bottom = "底部" }
enum ActivationKey: String, Codable, CaseIterable { case option = "⌥ Option", command = "⌘ Command", control = "⌃ Control", shift = "⇧ Shift" }

struct Saved: Codable {
    var version = 2
    var language: AppLanguage?
    var glassTransparency: GlassTransparency?

    var mode = SwitchMode.dock; var apps: [Entry] = []; var silent: [Entry] = []; var excluded: [Entry] = []
    var profiles: [Profile] = []; var delay = Mechanics.activationDelay; var hideAfter = Mechanics.autoHide; var size = Mechanics.overlaySize
    var hideFront = true; var finderFirst = true; var doublePress = false
    var modifier = ActivationKey.option; var characters = CharacterSetChoice.all; var keyboard = KeyboardArea.full; var position = Placement.center
    var disableSilentKeys = true; var activeScreen = true; var x = 0.5; var y = 0.5
    var showStatus = true
}

struct Usage: Codable {
    var count = 0
    var counts: [String:Int] = [:]

    mutating func record(_ path: String) {
        count += 1
        counts[path,default:0] += 1
    }
}

extension Saved {
    static func decode(_ data: Data) throws -> Saved {
        let decoder = JSONDecoder()
        guard let fields = try JSONSerialization.jsonObject(with:data) as? [String:Any],
              let defaults = try JSONSerialization.jsonObject(with:JSONEncoder().encode(Saved())) as? [String:Any] else {
            throw CocoaError(.coderReadCorrupt)
        }
        let merged = defaults.merging(fields) { _, stored in stored }
        var value = try decoder.decode(Saved.self,from:JSONSerialization.data(withJSONObject:merged))
        guard value.version <= 2 else { throw CocoaError(.coderReadCorrupt) }
        value.version = 2
        value.apps = Entry.normalized(value.apps)
        var ids = Set<UUID>()
        for i in value.profiles.indices {
            if !ids.insert(value.profiles[i].id).inserted { value.profiles[i].id = UUID() }
            value.profiles[i].apps = Entry.normalized(value.profiles[i].apps)
        }
        return value
    }
}

extension Entry {
    static func normalized(_ entries: [Entry]) -> [Entry] {
        var paths = Set<String>(), keys = Set<String>()
        return entries.compactMap { entry in
            guard paths.insert(entry.path).inserted else { return nil }
            let key = entry.key.uppercased()
            let valid = validKey(key) && keys.insert(key).inserted
            return Entry(path:entry.path,key:valid ? key : "")
        }
    }
    static func validKey(_ key: String) -> Bool {
        key.isEmpty || (key.count == 1 && "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789".contains(key))
    }
}

struct SettingsRepository {
    let defaults: UserDefaults
    let key = "GlassSwitch.settings.v2"
    private let legacyKey = "GlassSwitch.settings.v1"

    // Keep the v1 payload intact so a rollback can still read it.
    private var currentData: Data? {
        defaults.data(forKey:key) ?? defaults.data(forKey:legacyKey)
    }

    func load() -> (Saved, Bool) {
        guard let data = currentData else { return (Saved(),false) }
        if let value = try? Saved.decode(data) { return (value,false) }
        defaults.set(data,forKey:key+".unreadable")
        let recovered = [key+".backup",legacyKey].lazy.compactMap { source in
            self.defaults.data(forKey:source).flatMap { try? Saved.decode($0) }
        }.first
        return (recovered ?? Saved(),true)
    }

    func loadUsage() -> Usage {
        if let data = defaults.data(forKey:key+".usage"),
           let usage = try? JSONDecoder().decode(Usage.self,from:data) { return usage }
        // Older versions embedded the counters in the main settings.
        for source in [key,key+".backup",legacyKey] {
            if let data = defaults.data(forKey:source),
               let usage = try? JSONDecoder().decode(Usage.self,from:data) {
                try? saveUsage(usage)
                return usage
            }
        }
        return Usage()
    }

    func saveUsage(_ usage: Usage) throws {
        defaults.set(try JSONEncoder().encode(usage),forKey:key+".usage")
    }

    func save(_ settings: Saved) throws {
        let data = try JSONEncoder().encode(settings)
        if let previous = currentData, previous != defaults.data(forKey:key+".unreadable") {
            defaults.set(previous,forKey:key+".backup")
        }
        defaults.set(data,forKey:key)
    }
}

import Foundation
import SwiftSignalKit
import SGSimpleSettings

/// "Larp": profile decorations (a +888 number, extra usernames, collectible gifts, a gift as the status) kept
/// only on this device. They used to be read from a server run by the original developer; now the person writes them in
/// the Larp plugin's page and the profile screens draw them as they drew that server's data.
public enum AyuGramLarp {
    public static let didChange = Notification.Name("AyuGram.Larp.didChange")
    public static let maximumNfts = 30
    public static let maximumPinned = 6
    public static let maximumUsernames = 10

    private static let activeKey = "ayuGram.larp.active"
    private static let entriesKey = "ayuGram.larp.entries"
    private static let namesKey = "ayuGram.larp.names"
    private static let lock = NSLock()
    private static var cachedEntries: [Int64: AyuGramProfileEntry]?

    /// On while the Larp plugin is installed and enabled; the plugin manager sets it.
    public static var isActive: Bool {
        get {
            return UserDefaults.standard.bool(forKey: AyuGramLarp.activeKey)
        }
        set {
            UserDefaults.standard.set(newValue, forKey: AyuGramLarp.activeKey)
            AyuGramLarp.announceChange()
            // The fake Stars and TON balance goes with the plugin too.
            DispatchQueue.main.async {
                NotificationCenter.default.post(name: AyuGramLarpBalance.didChange, object: nil)
            }
        }
    }

    /// A profile with nothing set yet.
    public static func emptyEntry(rawId: Int64) -> AyuGramProfileEntry {
        return AyuGramProfileEntry(id: rawId, nfts: [], usernames: [], background: nil, updatedAt: 0)
    }

    // MARK: - Entries

    private static func loadEntries() -> [Int64: AyuGramProfileEntry] {
        if let cached = AyuGramLarp.cachedEntries {
            return cached
        }
        var result: [Int64: AyuGramProfileEntry] = [:]
        if let data = UserDefaults.standard.data(forKey: AyuGramLarp.entriesKey), let list = try? JSONDecoder().decode([AyuGramProfileEntry].self, from: data) {
            for entry in list {
                result[entry.id] = entry
            }
        }
        AyuGramLarp.cachedEntries = result
        return result
    }

    private static func storeEntries(_ entries: [Int64: AyuGramProfileEntry]) {
        AyuGramLarp.cachedEntries = entries
        if let data = try? JSONEncoder().encode(Array(entries.values)) {
            UserDefaults.standard.set(data, forKey: AyuGramLarp.entriesKey)
        }
    }

    public static func entry(rawId: Int64) -> AyuGramProfileEntry? {
        AyuGramLarp.lock.lock()
        defer {
            AyuGramLarp.lock.unlock()
        }
        return AyuGramLarp.loadEntries()[rawId]
    }

    /// The entry whose fake number this is.
    public static func entry(number: String) -> AyuGramProfileEntry? {
        guard let normalized = AyuGramProfileEntry.normalizeNumber(number) else {
            return nil
        }
        return AyuGramLarp.allEntries().first(where: { $0.number == normalized })
    }

    /// Newest change first.
    public static func allEntries() -> [AyuGramProfileEntry] {
        AyuGramLarp.lock.lock()
        defer {
            AyuGramLarp.lock.unlock()
        }
        return AyuGramLarp.loadEntries().values.sorted(by: { $0.updatedAt > $1.updatedAt })
    }

    public static func save(_ entry: AyuGramProfileEntry) {
        var entry = entry
        entry.updatedAt = Date().timeIntervalSince1970
        AyuGramLarp.lock.lock()
        var entries = AyuGramLarp.loadEntries()
        entries[entry.id] = entry
        AyuGramLarp.storeEntries(entries)
        AyuGramLarp.lock.unlock()
        AyuGramLarp.announceChange()
    }

    public static func remove(rawId: Int64) {
        AyuGramLarp.lock.lock()
        var entries = AyuGramLarp.loadEntries()
        let backgroundName = entries[rawId]?.background?.url
        entries[rawId] = nil
        AyuGramLarp.storeEntries(entries)
        var names = AyuGramLarp.loadNames()
        names[String(rawId)] = nil
        UserDefaults.standard.set(names, forKey: AyuGramLarp.namesKey)
        AyuGramLarp.lock.unlock()
        if let backgroundName {
            AyuGramLarp.deleteBackgroundFile(named: backgroundName)
        }
        AyuGramLarp.announceChange()
    }

    // MARK: - Names (the entry itself carries none)

    private static func loadNames() -> [String: String] {
        return (UserDefaults.standard.dictionary(forKey: AyuGramLarp.namesKey) as? [String: String]) ?? [:]
    }

    public static func name(rawId: Int64) -> String? {
        AyuGramLarp.lock.lock()
        defer {
            AyuGramLarp.lock.unlock()
        }
        return AyuGramLarp.loadNames()[String(rawId)]
    }

    public static func setName(_ name: String, rawId: Int64) {
        AyuGramLarp.lock.lock()
        var names = AyuGramLarp.loadNames()
        names[String(rawId)] = name
        UserDefaults.standard.set(names, forKey: AyuGramLarp.namesKey)
        AyuGramLarp.lock.unlock()
    }

    // MARK: - Background media

    /// A photo or a video kept for the header of a profile.
    public struct Background: Equatable {
        public let url: URL
        public let isVideo: Bool
    }

    /// Where the copies live: the app's own files, so a cache clean never takes them.
    public static var backgroundFolder: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("AyuGramLarp", isDirectory: true)
    }

    /// A fresh file for a profile's background. The name changes every time, so the screens see a new file as a change.
    public static func newBackgroundFile(rawId: Int64, isVideo: Bool) -> URL {
        try? FileManager.default.createDirectory(at: AyuGramLarp.backgroundFolder, withIntermediateDirectories: true)
        let stamp = Int(Date().timeIntervalSince1970 * 1000.0)
        return AyuGramLarp.backgroundFolder.appendingPathComponent("bg-\(rawId)-\(stamp).\(isVideo ? "mp4" : "jpg")")
    }

    /// The profile's background, if it has one and its file is still there.
    public static func background(rawId: Int64) -> Background? {
        guard let background = AyuGramLarp.entry(rawId: rawId)?.background else {
            return nil
        }
        // The entry keeps the file's name only: the folder's path changes when the app is installed again.
        let url = AyuGramLarp.backgroundFolder.appendingPathComponent((background.url as NSString).lastPathComponent)
        guard FileManager.default.fileExists(atPath: url.path) else {
            return nil
        }
        return Background(url: url, isVideo: background.isVideo)
    }

    /// Keeps `file` (made by `newBackgroundFile`) as the profile's background and deletes the file it replaces.
    public static func setBackground(file: URL, isVideo: Bool, width: Int, height: Int, duration: Double?, rawId: Int64) {
        let size = ((try? FileManager.default.attributesOfItem(atPath: file.path))?[.size] as? NSNumber)?.intValue ?? 0
        var json: [String: Any] = [
            "isVideo": isVideo,
            "url": file.lastPathComponent,
            "width": width,
            "height": height,
            "mime": isVideo ? "video/mp4" : "image/jpeg",
            "size": size,
            "updatedAt": Date().timeIntervalSince1970
        ]
        if let duration {
            json["duration"] = duration
        }
        // The model's own initialiser is not public: it is read from its fields as a stored entry is.
        guard let data = try? JSONSerialization.data(withJSONObject: json), let background = try? JSONDecoder().decode(AyuGramProfileBackground.self, from: data) else {
            try? FileManager.default.removeItem(at: file)
            return
        }
        var entry = AyuGramLarp.entry(rawId: rawId) ?? AyuGramLarp.emptyEntry(rawId: rawId)
        let previous = entry.background?.url
        entry.background = background
        AyuGramLarp.save(entry)
        if let previous, previous != file.lastPathComponent {
            AyuGramLarp.deleteBackgroundFile(named: previous)
        }
    }

    public static func clearBackground(rawId: Int64) {
        guard var entry = AyuGramLarp.entry(rawId: rawId), let previous = entry.background?.url else {
            return
        }
        entry.background = nil
        AyuGramLarp.save(entry)
        AyuGramLarp.deleteBackgroundFile(named: previous)
    }

    private static func deleteBackgroundFile(named name: String) {
        let url = AyuGramLarp.backgroundFolder.appendingPathComponent((name as NSString).lastPathComponent)
        try? FileManager.default.removeItem(at: url)
    }

    // MARK: - Who shows a gift

    public static func holders(slug: String) -> [AyuGramProfileHolder] {
        let key = slug.lowercased()
        return AyuGramLarp.allEntries().compactMap { entry -> AyuGramProfileHolder? in
            guard let nft = entry.nfts.first(where: { $0.slug?.lowercased() == key }) else {
                return nil
            }
            return AyuGramProfileHolder(id: entry.id, pinned: nft.pinned)
        }
    }

    // MARK: - Changes

    public static func announceChange() {
        // Next turn, never inside the update that asked for it. A profile lays its gift list out while it is already
        // updating, and a notification delivered on that stack asks the same view to update again.
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: AyuGramLarp.didChange, object: nil)
        }
    }

    /// Fires now and after every change.
    public static func changes() -> Signal<Void, NoError> {
        return Signal { subscriber in
            subscriber.putNext(Void())
            let observer = NotificationCenter.default.addObserver(forName: AyuGramLarp.didChange, object: nil, queue: nil, using: { _ in
                subscriber.putNext(Void())
            })
            return ActionDisposable {
                NotificationCenter.default.removeObserver(observer)
            }
        }
    }
}

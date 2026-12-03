import Foundation

// Two kinds of plugin catalogs. A repository is any GitHub repository (or an https link) that holds an
// `ayugram-plugins.json` index describing downloadable plugins; the only host that sees a request is the host of the
// repository the user added. The third-party marketplace is somebody else's server, described at
// the end of this file; it is opened only after the user has been told so.

public struct AyuGramCatalogPlugin: Equatable {
    public let id: String
    public let name: String
    public let version: String
    public let description: String
    public let author: String
    public let url: URL
    public let sha256: String
    public let size: Int
    public let categories: [String]
    public let domains: [String]
    public let permissions: [String]
    /// "js" or "zip": how the downloaded file is installed.
    public let fileExtension: String
    /// What the catalog's own server says about the file ("clean", "warn", "danger"); nil when the catalog does not scan.
    public let verdict: String?
}

public struct AyuGramCatalogIndex: Equatable {
    public let name: String
    public let homepage: String?
    public let plugins: [AyuGramCatalogPlugin]
}

public enum AyuGramPluginCatalogIndex {
    public static let fileName = "ayugram-plugins.json"
    public static let schemaVersion = 1
    public static let maxIndexBytes = 1_048_576
    public static let maxPluginBytes = 8 * 1_048_576

    fileprivate static let maxPlugins = 500
    private static let githubAddress = try! NSRegularExpression(pattern: "^github\\.com/([A-Za-z0-9-]+)/([A-Za-z0-9._-]+?)(?:\\.git)?(?:/tree/([^/]+)(/.+)?)?$", options: [.caseInsensitive])
    fileprivate static let pluginId = try! NSRegularExpression(pattern: "^[a-z0-9][a-z0-9._-]{0,63}$")
    fileprivate static let host = try! NSRegularExpression(pattern: "^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+$")

    /// The address of the index for what the user typed: a GitHub repository (optionally a branch and a
    /// folder, `github.com/owner/repo/tree/branch/folder`) or a direct https link to the index file.
    public static func indexURL(forRepository input: String) -> URL? {
        var value = input.trimmingCharacters(in: .whitespacesAndNewlines)
        while value.hasSuffix("/") {
            value.removeLast()
        }
        guard !value.isEmpty, !value.contains(where: { $0.isWhitespace }) else {
            return nil
        }
        let bare = value
            .replacingOccurrences(of: "https://", with: "", options: [.anchored, .caseInsensitive])
            .replacingOccurrences(of: "http://", with: "", options: [.anchored, .caseInsensitive])
            .replacingOccurrences(of: "www.", with: "", options: [.anchored, .caseInsensitive])
        let range = NSRange(bare.startIndex..., in: bare)
        if let match = githubAddress.firstMatch(in: bare, options: [], range: range) {
            func group(_ index: Int) -> String {
                let nsRange = match.range(at: index)
                guard nsRange.location != NSNotFound, let swiftRange = Range(nsRange, in: bare) else {
                    return ""
                }
                return String(bare[swiftRange])
            }
            let owner = group(1).lowercased()
            let repository = group(2).lowercased()
            let reference = group(3).isEmpty ? "HEAD" : group(3)
            let folder = group(4).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            let path = folder.isEmpty ? fileName : folder + "/" + fileName
            return URL(string: "https://raw.githubusercontent.com/\(owner)/\(repository)/\(reference)/\(path)")
        }
        if !value.contains("://") {
            value = "https://" + value
        }
        guard let url = URL(string: value), url.scheme == "https", url.host != nil, url.lastPathComponent == fileName else {
            return nil
        }
        return url
    }

    /// Reads an index. Entries that do not pass validation are skipped; an unreadable index gives nil.
    public static func parse(_ data: Data) -> AyuGramCatalogIndex? {
        guard data.count <= maxIndexBytes, let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              (root["schema"] as? Int) == schemaVersion, let rawPlugins = root["plugins"] as? [Any] else {
            return nil
        }
        let name = text(root["name"], limit: 80) ?? ""
        let homepage = (root["homepage"] as? String).flatMap { URL(string: $0)?.scheme == "https" ? $0 : nil }
        var seen = Set<String>()
        var plugins: [AyuGramCatalogPlugin] = []
        for case let item as [String: Any] in rawPlugins.prefix(maxPlugins) {
            guard let id = item["id"] as? String, matches(pluginId, id), !seen.contains(id),
                  let pluginName = text(item["name"], limit: 80), let version = text(item["version"], limit: 32),
                  let urlString = item["url"] as? String, let url = URL(string: urlString), url.scheme == "https", url.host != nil,
                  let sha256 = item["sha256"] as? String, isSHA256(sha256) else {
                continue
            }
            let size = (item["size"] as? Int) ?? 0
            guard size >= 0, size <= maxPluginBytes else {
                continue
            }
            seen.insert(id)
            plugins.append(AyuGramCatalogPlugin(
                id: id,
                name: pluginName,
                version: version,
                description: text(item["description"], limit: 400) ?? "",
                author: text(item["author"], limit: 80) ?? "",
                url: url,
                sha256: sha256.lowercased(),
                size: size,
                categories: Array(strings(item["categories"], limit: 32).prefix(3)),
                domains: strings(item["domains"], limit: 253).filter { matches(host, $0) },
                permissions: strings(item["permissions"], limit: 64),
                fileExtension: url.pathExtension.lowercased() == "js" ? "js" : "zip",
                verdict: nil
            ))
        }
        return AyuGramCatalogIndex(name: name, homepage: homepage, plugins: plugins)
    }

    public static func isSHA256(_ value: String) -> Bool {
        return value.count == 64 && value.allSatisfy { $0.isHexDigit }
    }

    fileprivate static func text(_ value: Any?, limit: Int) -> String? {
        guard let string = (value as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !string.isEmpty, string.count <= limit else {
            return nil
        }
        return string
    }

    fileprivate static func strings(_ value: Any?, limit: Int) -> [String] {
        return (value as? [Any] ?? []).compactMap { text($0, limit: limit)?.lowercased() }
    }

    fileprivate static func matches(_ expression: NSRegularExpression, _ value: String) -> Bool {
        return expression.firstMatch(in: value, options: [], range: NSRange(value.startIndex..., in: value)) != nil
    }
}

/// The third-party marketplace. It is somebody else's server, so the app treats it as a list to read
/// and a place to fetch files from, and nothing more: no account, no identifier, no upload. Whatever it sends is validated,
/// the address a file is downloaded from is built here from the plugin's name and never taken from the listing, and the
/// file must match the checksum the listing gives.
public enum AyuGramMarketplace {
    public static let host = "marketplace.mapixdev.com"
    /// Also the key under which the loaded list is kept.
    public static let listAddress = "https://marketplace.mapixdev.com/api/plugins?q=&sort=popular"

    public static func isMarketplace(_ address: String) -> Bool {
        return address == AyuGramMarketplace.listAddress
    }

    /// Where the file of a plugin is served from; nil unless the name is a plain plugin name.
    public static func downloadURL(slug: String) -> URL? {
        guard AyuGramPluginCatalogIndex.matches(AyuGramPluginCatalogIndex.pluginId, slug) else {
            return nil
        }
        return URL(string: "https://" + AyuGramMarketplace.host + "/api/plugins/" + slug + "/download")
    }

    /// Reads the list. Entries that are not live, have no checksum or are not a script or a package are skipped.
    public static func parse(_ data: Data) -> AyuGramCatalogIndex? {
        guard data.count <= AyuGramPluginCatalogIndex.maxIndexBytes, let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let items = root["items"] as? [Any] else {
            return nil
        }
        var seen = Set<String>()
        var plugins: [AyuGramCatalogPlugin] = []
        for case let item as [String: Any] in items.prefix(AyuGramPluginCatalogIndex.maxPlugins) {
            guard let id = item["slug"] as? String, !seen.contains(id), let url = downloadURL(slug: id),
                  (item["status"] as? String ?? "live") == "live",
                  let name = shortened(item["name"], limit: 80), let version = shortened(item["version"], limit: 32),
                  let file = item["file"] as? [String: Any], let sha256 = file["sha256"] as? String, AyuGramPluginCatalogIndex.isSHA256(sha256),
                  let fileExtension = (file["ext"] as? String)?.lowercased(), fileExtension == "js" || fileExtension == "zip" else {
                continue
            }
            let size = (file["size"] as? Int) ?? 0
            guard size >= 0, size <= AyuGramPluginCatalogIndex.maxPluginBytes else {
                continue
            }
            seen.insert(id)
            let author = item["author"] as? [String: Any]
            let authorName = shortened(author?["name"], limit: 80) ?? shortened(author?["username"], limit: 64).map { "@" + $0 } ?? ""
            let scanned = ((item["scan"] as? [String: Any])?["verdict"] as? String)?.lowercased()
            plugins.append(AyuGramCatalogPlugin(
                id: id,
                name: name,
                version: version,
                description: shortened(item["description"], limit: 400) ?? "",
                author: authorName,
                url: url,
                sha256: sha256.lowercased(),
                size: size,
                categories: [],
                domains: AyuGramPluginCatalogIndex.strings(item["domains"], limit: 253).filter { AyuGramPluginCatalogIndex.matches(AyuGramPluginCatalogIndex.host, $0) },
                permissions: AyuGramPluginCatalogIndex.strings(item["permissions"], limit: 64),
                fileExtension: fileExtension,
                verdict: scanned.flatMap { word in word.count <= 12 && word.allSatisfy({ $0.isLetter }) ? word : nil }
            ))
        }
        return AyuGramCatalogIndex(name: "", homepage: nil, plugins: plugins)
    }

    /// Text from a server that is not ours: trimmed, and cut instead of refused when it runs long.
    private static func shortened(_ value: Any?, limit: Int) -> String? {
        guard let string = (value as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !string.isEmpty else {
            return nil
        }
        return String(string.prefix(limit))
    }
}

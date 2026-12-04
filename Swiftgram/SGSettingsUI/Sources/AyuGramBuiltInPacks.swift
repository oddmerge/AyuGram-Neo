import Foundation
import UIKit
import Display
import AccountContext

// The plugins that come with the app. Each one is a small manifest in the `plugins` folder plus native code that stays dormant until the
// plugin is installed and on (iOS cannot load code from a plugin). What belongs to one plugin lives in its own file and in its row of
// the table below; the plugin manager, the plugin list and the links only walk the table. A plugin that is not installed leaves nothing in
// the settings: its page is reached through its own row of the plugin list, never from the app's own pages.

struct AyuGramBuiltInPack {
    /// The plugin's id, the `@id` of its manifest and the name of its file in the app.
    let id: String
    /// What may follow `ayugram://plugin/` to reach it (the id works too).
    let links: [String]
    /// The permission its manifest asks for: an installed, enabled plugin that has it gets this page behind its row.
    let permission: String
    let fallbackName: String
    let symbol: String
    let color: UIColor
    /// The strings of the offer row the plugin list shows until the plugin is installed.
    let offerTitle: String
    let offerSubtitle: String
    /// Puts the dormant native code in step with the plugin: on while it is installed and enabled, off otherwise.
    let sync: () -> Void
    let isInstalled: () -> Bool
    let settings: (AccountContext) -> ViewController
    /// Runs once the plugin manager has started, with the app's language.
    let didStart: ((String) -> Void)?
}

/// In the order the plugin list offers them.
let ayuGramBuiltInPacks: [AyuGramBuiltInPack] = [
    AyuGramBuiltInPack(
        id: ayuGramAssistantPackId, links: ["assistant"], permission: "assistant", fallbackName: "AI assistant",
        symbol: "text.bubble.fill", color: UIColor(red: 0.20, green: 0.55, blue: 0.95, alpha: 1.0),
        offerTitle: "Ayu.Assistant.Offer.Title", offerSubtitle: "Ayu.Assistant.Offer.Sub",
        sync: { AyuGramAssistantPack.sync() }, isInstalled: { AyuGramAssistantPack.isInstalled },
        settings: { ayuGramAssistantPackController(context: $0) }, didStart: nil
    ),
    AyuGramBuiltInPack(
        id: ayuGramAppearancePackId, links: ["appearance", "look"], permission: "appearance", fallbackName: "Extra appearance",
        symbol: "sparkles", color: UIColor(red: 0.50, green: 0.30, blue: 0.95, alpha: 1.0),
        offerTitle: "Ayu.Look.Offer.Title", offerSubtitle: "Ayu.Look.Offer.Sub",
        sync: { AyuGramAppearancePack.sync() }, isInstalled: { AyuGramAppearancePack.isInstalled },
        settings: { ayuGramAppearancePackController(context: $0) }, didStart: { ayuGramPresentMaxTourIfNeeded(locale: $0) }
    ),
    AyuGramBuiltInPack(
        id: ayuGramLarpPackId, links: ["larp"], permission: "larp", fallbackName: "Larp",
        symbol: "theatermasks.fill", color: UIColor(red: 0.95, green: 0.35, blue: 0.55, alpha: 1.0),
        offerTitle: "Ayu.Larp.Offer.Title", offerSubtitle: "Ayu.Larp.Offer.Sub",
        sync: { AyuGramLarpPack.sync() }, isInstalled: { AyuGramLarpPack.isInstalled },
        settings: { ayuGramLarpController(context: $0) }, didStart: nil
    )
]

/// The row icon of a plugin that is not one of these.
func ayuGramPluginDefaultIcon() -> UIImage {
    return ayuGramRowIcon("puzzlepiece.extension.fill", color: UIColor(red: 0.18, green: 0.62, blue: 0.38, alpha: 1.0))
}

/// The icon of a plugin in the plugin list: its own for a built-in plugin, the puzzle piece for any other.
func ayuGramPluginIcon(permissions: [String]) -> UIImage {
    if let pack = ayuGramBuiltInPack(permissions: permissions) {
        return ayuGramRowIcon(pack.symbol, color: pack.color)
    }
    return ayuGramPluginDefaultIcon()
}

func ayuGramBuiltInPack(id: String) -> AyuGramBuiltInPack? {
    return ayuGramBuiltInPacks.first(where: { $0.id == id })
}

/// The plugin a link name stands for: `ayugram://plugin/<name>`.
func ayuGramBuiltInPack(link name: String) -> AyuGramBuiltInPack? {
    return ayuGramBuiltInPacks.first(where: { $0.id == name || $0.links.contains(name) })
}

/// The plugin whose settings page a plugin with these permissions opens.
func ayuGramBuiltInPack(permissions: [String]) -> AyuGramBuiltInPack? {
    return ayuGramBuiltInPacks.first(where: { permissions.contains($0.permission) })
}

/// Puts the native code of every built-in plugin in step with the plugin list.
func ayuGramSyncBuiltInPacks() {
    for pack in ayuGramBuiltInPacks {
        pack.sync()
    }
}

func ayuGramStartBuiltInPacks(locale: String) {
    for pack in ayuGramBuiltInPacks {
        pack.didStart?(locale)
    }
}

/// The plugins that come with the app and can be installed from the plugin list or by a link, read from the files the build
/// copied in, so they install without a network.
public func ayuGramBuiltInPackages() -> [AyuGramPluginPackage] {
    var result: [AyuGramPluginPackage] = []
    for pack in ayuGramBuiltInPacks {
        if let path = Bundle.main.path(forResource: pack.id, ofType: "js"), let source = try? String(contentsOfFile: path, encoding: .utf8), !source.isEmpty {
            result.append(AyuGramPluginPackage(info: ayuGramParsePluginSource(source, fallbackName: pack.fallbackName), source: source, files: nil))
        }
    }
    return result
}

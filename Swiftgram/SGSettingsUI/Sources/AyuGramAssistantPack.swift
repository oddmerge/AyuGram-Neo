import Foundation
import UIKit
import Display
import AccountContext
import SGStrings

// The AI assistant is one plugin, like the extra appearance and Larp: a small file that asks for the `assistant` permission, with
// the work done by native code that stays dormant until the plugin is installed and on. While it is on, chats get the AI panel
// and Settings gets an "AI assistant" row next to "AyuGram"; the provider, key and the rest are on the plugin's own settings page
// (Plugins, the plugin's row), not in the AyuGram settings. The plugin can be installed from the plugin list.

/// The id of the plugin that switches the assistant on.
public let ayuGramAssistantPackId = "assistant-pack"

public enum AyuGramAssistantPack {
    public static let didChange = Notification.Name("AyuGram.Assistant.didChange")
    private static let activeKey = "ayuGram.assistant.active"

    /// Whether the assistant is on. It is kept in the defaults, so the chats and the Settings list know it before the plugins load.
    public static var isActive: Bool {
        return UserDefaults.standard.bool(forKey: AyuGramAssistantPack.activeKey)
    }

    /// The assistant follows the plugin: on while it is installed and enabled, off otherwise.
    public static func sync() {
        let on = AyuGramPluginManager.shared.plugins.contains(where: { $0.id == ayuGramAssistantPackId && $0.enabled })
        if AyuGramAssistantPack.isActive != on {
            UserDefaults.standard.set(on, forKey: AyuGramAssistantPack.activeKey)
            NotificationCenter.default.post(name: AyuGramAssistantPack.didChange, object: nil)
        }
    }

    public static var isInstalled: Bool {
        return AyuGramPluginManager.shared.plugins.contains(where: { $0.id == ayuGramAssistantPackId })
    }
}

/// The plugin's settings page: the provider, the key, the model, the language and the persona.
public func ayuGramAssistantPackController(context: AccountContext) -> ViewController {
    let locale = context.sharedContext.currentPresentationData.with { $0 }.strings.baseLanguageCode
    return ayuSettingsController(context: context, title: i18n("Ayu.Hub.Assistant", locale), ayuAssistantPage)
}

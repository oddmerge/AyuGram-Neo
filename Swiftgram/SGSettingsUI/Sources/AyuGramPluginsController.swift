import Foundation
import UIKit
import UniformTypeIdentifiers
import Display
import SwiftSignalKit
import Postbox
import TelegramCore
import AccountContext
import TelegramPresentationData
import PresentationDataUtils
import ItemListUI
import PromptUI
import UndoUI
import SGStrings

private final class AyuGramPluginsArguments {
    let toggle: (String, Bool) -> Void
    let open: (AyuGramPluginInfo) -> Void
    let installFile: () -> Void
    let installURL: () -> Void
    let installBuiltIn: (String) -> Void

    init(toggle: @escaping (String, Bool) -> Void, open: @escaping (AyuGramPluginInfo) -> Void, installFile: @escaping () -> Void, installURL: @escaping () -> Void, installBuiltIn: @escaping (String) -> Void) {
        self.toggle = toggle
        self.open = open
        self.installFile = installFile
        self.installURL = installURL
        self.installBuiltIn = installBuiltIn
    }
}

private enum AyuGramPluginsEntry: ItemListNodeEntry {
    case header(Int, String)
    case plugin(Int, AyuGramPluginInfo)
    case empty(Int, String, String)
    case installFile(Int, String)
    case installURL(Int, String)
    case offer(Int, String, String, String)
    case footer(Int, String)

    var section: ItemListSectionId {
        switch self {
        case .header, .plugin, .empty:
            return 1
        case .installFile, .installURL, .offer, .footer:
            return 2
        }
    }

    var stableId: Int {
        switch self {
        case let .header(id, _), let .plugin(id, _), let .empty(id, _, _), let .installFile(id, _), let .installURL(id, _), let .footer(id, _), let .offer(id, _, _, _):
            return id
        }
    }

    static func < (lhs: AyuGramPluginsEntry, rhs: AyuGramPluginsEntry) -> Bool {
        return lhs.stableId < rhs.stableId
    }

    static func == (lhs: AyuGramPluginsEntry, rhs: AyuGramPluginsEntry) -> Bool {
        switch (lhs, rhs) {
        case let (.header(lId, lText), .header(rId, rText)):
            return lId == rId && lText == rText
        case let (.plugin(lId, lInfo), .plugin(rId, rInfo)):
            return lId == rId && lInfo == rInfo
        case let (.empty(lId, lTitle, lSubtitle), .empty(rId, rTitle, rSubtitle)):
            return lId == rId && lTitle == rTitle && lSubtitle == rSubtitle
        case let (.installFile(lId, lText), .installFile(rId, rText)):
            return lId == rId && lText == rText
        case let (.installURL(lId, lText), .installURL(rId, rText)):
            return lId == rId && lText == rText
        case let (.footer(lId, lText), .footer(rId, rText)):
            return lId == rId && lText == rText
        case let (.offer(lId, lPack, lTitle, lSubtitle), .offer(rId, rPack, rTitle, rSubtitle)):
            return lId == rId && lPack == rPack && lTitle == rTitle && lSubtitle == rSubtitle
        default:
            return false
        }
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let args = arguments as! AyuGramPluginsArguments
        switch self {
        case let .header(_, text):
            return ItemListSectionHeaderItem(presentationData: presentationData, text: text, sectionId: self.section)
        case let .plugin(_, info):
            let detail = ([info.version] + (info.author.isEmpty ? [] : [info.author])).joined(separator: " · ")
            let isLook = info.permissions.contains("appearance")
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, icon: isLook ? ayuGramRowIcon("sparkles", color: UIColor(red: 0.50, green: 0.30, blue: 0.95, alpha: 1.0)) : (info.permissions.contains("larp") ? ayuGramRowIcon("theatermasks.fill", color: UIColor(red: 0.95, green: 0.35, blue: 0.55, alpha: 1.0)) : ayuGramRowIcon("puzzlepiece.extension.fill", color: UIColor(red: 0.18, green: 0.62, blue: 0.38, alpha: 1.0))), title: info.displayName(presentationData.strings.baseLanguageCode), text: detail, value: info.enabled, maximumNumberOfLines: 1, sectionId: self.section, style: .blocks, updated: { value in
                args.toggle(info.id, value)
            }, action: {
                args.open(info)
            })
        case let .empty(_, title, subtitle):
            return AyuGramPlaceholderItem(presentationData: presentationData, symbol: "puzzlepiece.extension", spinning: false, title: title, subtitle: subtitle, sectionId: self.section)
        case let .installFile(_, text):
            return ItemListActionItem(presentationData: presentationData, systemStyle: .glass, title: text, kind: .generic, alignment: .natural, sectionId: self.section, style: .blocks, action: {
                args.installFile()
            })
        case let .installURL(_, text):
            return ItemListActionItem(presentationData: presentationData, systemStyle: .glass, title: text, kind: .generic, alignment: .natural, sectionId: self.section, style: .blocks, action: {
                args.installURL()
            })
        case let .footer(_, text):
            return ItemListTextItem(presentationData: presentationData, text: .markdown(text), sectionId: self.section)
        case let .offer(_, packId, title, subtitle):
            let offerIcon = packId == ayuGramLarpPackId ? ayuGramRowIcon("theatermasks.fill", color: UIColor(red: 0.95, green: 0.35, blue: 0.55, alpha: 1.0)) : ayuGramRowIcon("sparkles", color: UIColor(red: 0.50, green: 0.30, blue: 0.95, alpha: 1.0))
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, icon: offerIcon, title: title, label: "", sgDetailMaximumNumberOfLines: 4, additionalDetailLabel: subtitle, sectionId: self.section, style: .blocks, action: {
                args.installBuiltIn(packId)
            })
        }
    }
}

final class AyuGramPluginPickerDelegate: NSObject, UIDocumentPickerDelegate {
    let picked: (URL) -> Void
    var keepAlive: AyuGramPluginPickerDelegate?

    init(picked: @escaping (URL) -> Void) {
        self.picked = picked
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        if let url = urls.first {
            self.picked(url)
        }
        self.keepAlive = nil
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        self.keepAlive = nil
    }
}

private func ayuGramPluginPermissionTitle(_ permission: String, locale: String) -> String {
    return i18n("Ayu.Plugins.Perm." + permission, locale)
}

public func ayuGramPresentPluginInstall(context: AccountContext, package: AyuGramPluginPackage, notice: String? = nil, present: @escaping (ViewController) -> Void, completion: (() -> Void)? = nil) {
    let presentationData = context.sharedContext.currentPresentationData.with { $0 }
    let locale = presentationData.strings.baseLanguageCode
    var lines: [String] = []
    lines.append(package.info.displayName(locale) + " " + package.info.version)
    if !package.info.author.isEmpty {
        lines.append(i18n("Ayu.Market.Author", locale) + " " + package.info.author)
    }
    if !package.info.displayDescription(locale).isEmpty {
        lines.append("\n" + package.info.displayDescription(locale))
    }
    if package.info.permissions.isEmpty {
        lines.append("\n" + i18n("Ayu.Plugins.NoPermissions", locale))
    } else {
        lines.append("\n" + i18n("Ayu.Plugins.Requests", locale))
        for permission in package.info.permissions {
            lines.append("• " + ayuGramPluginPermissionTitle(permission, locale: locale))
        }
    }
    if !package.info.domains.isEmpty {
        lines.append("\n" + i18n("Ayu.Plugins.Domains", locale) + " " + package.info.domains.joined(separator: ", "))
    }
    if let notice, !notice.isEmpty {
        lines.append("\n" + notice)
    }
    lines.append("\n" + i18n("Ayu.Plugins.Warning", locale))
    let exists = AyuGramPluginManager.shared.plugins.contains(where: { $0.id == package.info.id })
    present(textAlertController(context: context, title: i18n(exists ? "Ayu.Plugins.UpdateTitle" : "Ayu.Plugins.InstallTitle", locale), text: lines.joined(separator: "\n"), actions: [
        TextAlertAction(type: .genericAction, title: presentationData.strings.Common_Cancel, action: {}),
        TextAlertAction(type: .defaultAction, title: i18n(exists ? "Ayu.Plugins.Update" : "Ayu.Plugins.Install", locale), action: {
            AyuGramPluginManager.shared.install(package)
            completion?()
        })
    ]))
}

public func ayuGramInstallPlugin(context: AccountContext, fileURL: URL, present: @escaping (ViewController) -> Void) {
    let presentationData = context.sharedContext.currentPresentationData.with { $0 }
    let locale = presentationData.strings.baseLanguageCode
    do {
        let package = try ayuGramReadPluginPackage(at: fileURL)
        ayuGramPresentPluginInstall(context: context, package: package, present: present)
    } catch {
        present(textAlertController(context: context, title: nil, text: i18n("Ayu.Plugins.BadFile", locale), actions: [TextAlertAction(type: .defaultAction, title: presentationData.strings.Common_OK, action: {})]))
    }
}

public func ayuGramIsPluginFileName(_ name: String) -> Bool {
    let lower = name.lowercased()
    return lower.hasSuffix(".js") || lower.hasSuffix(".plugin") || lower.hasSuffix(".wgplugin")
}

public func ayuGramInstallPluginFromMessage(context: AccountContext, message: Message, present: @escaping (ViewController) -> Void) {
    guard let file = message.media.first(where: { $0 is TelegramMediaFile }) as? TelegramMediaFile else {
        return
    }
    let name = file.fileName ?? "plugin.js"
    let _ = (context.account.postbox.mediaBox.resourceData(file.resource, option: .complete(waitUntilFetchStatus: false))
    |> filter { $0.complete }
    |> take(1)
    |> deliverOnMainQueue).startStandalone(next: { data in
        let target = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "-" + name)
        try? FileManager.default.removeItem(at: target)
        guard (try? FileManager.default.copyItem(at: URL(fileURLWithPath: data.path), to: target)) != nil else {
            return
        }
        ayuGramInstallPlugin(context: context, fileURL: target, present: present)
    })
    let _ = fetchedMediaResource(mediaBox: context.account.postbox.mediaBox, userLocation: .peer(message.id.peerId), userContentType: .file, reference: .media(media: .message(message: MessageReference(message), media: file), resource: file.resource)).startStandalone()
}

/// Downloads a plugin from an https address and shows the install dialog for it.
public func ayuGramInstallPluginFromURL(context: AccountContext, url: URL, present: @escaping (ViewController) -> Void) {
    let presentationData = context.sharedContext.currentPresentationData.with { $0 }
    let locale = presentationData.strings.baseLanguageCode
    func failed() {
        present(textAlertController(context: context, title: nil, text: i18n("Ayu.Plugins.BadFile", locale), actions: [TextAlertAction(type: .defaultAction, title: presentationData.strings.Common_OK, action: {})]))
    }
    guard url.scheme?.lowercased() == "https" else {
        failed()
        return
    }
    URLSession.shared.downloadTask(with: url, completionHandler: { location, response, _ in
        DispatchQueue.main.async {
            guard let location, (response as? HTTPURLResponse)?.statusCode == 200 else {
                failed()
                return
            }
            let name = url.lastPathComponent.isEmpty ? "plugin.js" : url.lastPathComponent
            let target = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "-" + (ayuGramIsPluginFileName(name) ? name : name + ".js"))
            try? FileManager.default.moveItem(at: location, to: target)
            ayuGramInstallPlugin(context: context, fileURL: target, present: present)
        }
    }).resume()
}

/// Shows the install dialog for one of the plugins that come with the app.
public func ayuGramInstallBuiltIn(context: AccountContext, id: String, present: @escaping (ViewController) -> Void, completion: (() -> Void)? = nil) {
    guard let package = ayuGramBuiltInPackages().first(where: { $0.info.id == id }) else {
        return
    }
    ayuGramPresentPluginInstall(context: context, package: package, present: present, completion: completion)
}

public func ayuGramPluginsController(context: AccountContext) -> ViewController {
    var presentImpl: ((ViewController) -> Void)?
    var pushImpl: ((ViewController) -> Void)?
    var openImpl: ((AyuGramPluginInfo) -> Void)?
    var installFileImpl: (() -> Void)?
    var installURLImpl: (() -> Void)?
    let arguments = AyuGramPluginsArguments(toggle: { id, value in
        AyuGramPluginManager.shared.setEnabled(id, value)
    }, open: { info in
        openImpl?(info)
    }, installFile: {
        installFileImpl?()
    }, installURL: {
        installURLImpl?()
    }, installBuiltIn: { packId in
        ayuGramInstallBuiltIn(context: context, id: packId, present: { next in
            presentImpl?(next)
        }, completion: {
            if packId == ayuGramLarpPackId {
                pushImpl?(ayuGramLarpController(context: context))
            } else if packId == ayuGramAssistantPackId {
                pushImpl?(ayuGramAssistantPackController(context: context))
            } else {
                pushImpl?(ayuGramAppearancePackController(context: context))
            }
        })
    })
    let changes = Signal<Int, NoError> { subscriber in
        subscriber.putNext(0)
        let observer = NotificationCenter.default.addObserver(forName: AyuGramPluginManager.didChange, object: nil, queue: .main, using: { _ in
            subscriber.putNext(0)
        })
        return ActionDisposable {
            NotificationCenter.default.removeObserver(observer)
        }
    }
    let signal = combineLatest(context.sharedContext.presentationData, changes)
    |> map { presentationData, _ -> (ItemListControllerState, (ItemListNodeState, Any)) in
        let locale = presentationData.strings.baseLanguageCode
        var entries: [AyuGramPluginsEntry] = []
        entries.append(.header(0, i18n("Ayu.Plugins.Installed", locale)))
        let plugins = AyuGramPluginManager.shared.plugins.sorted(by: { $0.installedAt < $1.installedAt })
        if plugins.isEmpty {
            entries.append(.empty(1, i18n("Ayu.Plugins.EmptyTitle", locale), i18n("Ayu.Plugins.EmptyHint", locale)))
        }
        for (index, plugin) in plugins.enumerated() {
            entries.append(.plugin(10 + index, plugin))
        }
        if !AyuGramAppearancePack.isInstalled {
            entries.append(.offer(998, ayuGramAppearancePackId, i18n("Ayu.Look.Offer.Title", locale), i18n("Ayu.Look.Offer.Sub", locale)))
        }
        if !AyuGramLarpPack.isInstalled {
            entries.append(.offer(999, ayuGramLarpPackId, i18n("Ayu.Larp.Offer.Title", locale), i18n("Ayu.Larp.Offer.Sub", locale)))
        }
        if !AyuGramAssistantPack.isInstalled {
            entries.append(.offer(997, ayuGramAssistantPackId, i18n("Ayu.Assistant.Offer.Title", locale), i18n("Ayu.Assistant.Offer.Sub", locale)))
        }
        entries.append(.installFile(1000, i18n("Ayu.Plugins.FromFile", locale)))
        entries.append(.installURL(1001, i18n("Ayu.Plugins.FromURL", locale)))
        entries.append(.footer(1002, i18n("Ayu.Plugins.Footer", locale)))
        let state = ItemListControllerState(presentationData: ItemListPresentationData(presentationData), title: .text(i18n("Ayu.Plugins.Title", locale)), leftNavigationButton: nil, rightNavigationButton: nil, backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back))
        return (state, (ItemListNodeState(presentationData: ItemListPresentationData(presentationData), entries: entries, style: .blocks), arguments))
    }
    let controller = ItemListController(context: context, state: signal)
    presentImpl = { [weak controller] next in
        controller?.present(next, in: .window(.root))
    }
    pushImpl = { [weak controller] next in
        (controller?.navigationController as? NavigationController)?.pushViewController(next)
    }
    installFileImpl = { [weak controller] in
        guard let controller else {
            return
        }
        var types: [UTType] = [.javaScript, .zip, .plainText]
        if let plugin = UTType(filenameExtension: "plugin") {
            types.append(plugin)
        }
        types.append(.data)
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: true)
        let delegate = AyuGramPluginPickerDelegate(picked: { url in
            ayuGramInstallPlugin(context: context, fileURL: url, present: { next in
                presentImpl?(next)
            })
        })
        delegate.keepAlive = delegate
        picker.delegate = delegate
        controller.view.window?.rootViewController?.present(picker, animated: true)
    }
    installURLImpl = {
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        let locale = presentationData.strings.baseLanguageCode
        presentImpl?(promptController(context: context, text: i18n("Ayu.Plugins.URLPrompt", locale), value: "", placeholder: "https://…/plugin.js", characterLimit: 1000, apply: { value in
            guard let value, let url = URL(string: value.trimmingCharacters(in: .whitespacesAndNewlines)) else {
                return
            }
            ayuGramInstallPluginFromURL(context: context, url: url, present: { next in
                presentImpl?(next)
            })
        }))
    }
    openImpl = { info in
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        let locale = presentationData.strings.baseLanguageCode
        var actions: [AyuMenuAction] = []
        if info.enabled && info.permissions.contains("appearance") {
            actions.append(AyuMenuAction(i18n("Ayu.Plugins.Settings", locale), symbol: "slider.horizontal.3", apply: {
                pushImpl?(ayuGramAppearancePackController(context: context))
            }))
        }
        if info.enabled && info.permissions.contains("larp") {
            actions.append(AyuMenuAction(i18n("Ayu.Plugins.Settings", locale), symbol: "slider.horizontal.3", apply: {
                pushImpl?(ayuGramLarpController(context: context))
            }))
        }
        if info.enabled && info.permissions.contains("assistant") {
            actions.append(AyuMenuAction(i18n("Ayu.Plugins.Settings", locale), symbol: "slider.horizontal.3", apply: {
                pushImpl?(ayuGramAssistantPackController(context: context))
            }))
        }
        actions.append(AyuMenuAction(i18n("Ayu.Plugins.About", locale), symbol: "info.circle", apply: {
            var lines: [String] = [info.displayName(locale) + " " + info.version]
            if !info.displayDescription(locale).isEmpty {
                lines.append(info.displayDescription(locale))
            }
            if !info.permissions.isEmpty {
                lines.append(info.permissions.map { ayuGramPluginPermissionTitle($0, locale: locale) }.joined(separator: ", "))
            }
            presentImpl?(textAlertController(context: context, title: nil, text: lines.joined(separator: "\n\n"), actions: [
                TextAlertAction(type: .defaultAction, title: presentationData.strings.Common_OK, action: {})
            ]))
        }))
        actions.append(AyuMenuAction(i18n("Ayu.Plugins.Log", locale), symbol: "doc.plaintext", apply: {
            let log = AyuGramPluginManager.shared.log(info.id)
            let text = log.isEmpty ? i18n("Ayu.Plugins.LogEmpty", locale) : log.suffix(40).joined(separator: "\n")
            presentImpl?(textAlertController(context: context, title: info.displayName(locale), text: text, actions: [
                TextAlertAction(type: .genericAction, title: i18n("Ayu.AICopy", locale), action: {
                    UIPasteboard.general.string = log.joined(separator: "\n")
                }),
                TextAlertAction(type: .defaultAction, title: presentationData.strings.Common_OK, action: {})
            ]))
        }))
        if info.enabled {
            actions.append(AyuMenuAction(i18n("Ayu.Plugins.Reload", locale), symbol: "arrow.clockwise", apply: {
                AyuGramPluginManager.shared.reload(info.id)
            }))
        }
        actions.append(AyuMenuAction(i18n("Ayu.Plugins.Delete", locale), symbol: "trash", destructive: true, apply: {
            AyuGramPluginManager.shared.remove(info.id)
        }))
        ayuPresentActions(presentationData: presentationData, present: { presentImpl?($0) }, actions: actions)
    }
    return controller
}

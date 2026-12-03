import Foundation
import UIKit
import CryptoKit
import Display
import AccountContext
import TelegramPresentationData
import PresentationDataUtils
import UndoUI
import SGSimpleSettings
import SGStrings

// The plugin catalog screens. The formats and their validation live in SGSimpleSettings (AyuGramPluginCatalogIndex for
// repositories, AyuGramMarketplace for the third-party marketplace); this file keeps the list of repositories,
// downloads files and shows it all.

/// What has been loaded from the catalogs the user can reach: their own repositories and the third-party marketplace.
final class AyuGramPluginCatalogStore {
    static let shared = AyuGramPluginCatalogStore()

    enum State {
        case loading
        case failed
        case loaded(AyuGramCatalogIndex)
    }

    private let key = "ayugram.pluginCatalog.repositories"
    private let lock = NSLock()
    private var indexes: [String: AyuGramCatalogIndex] = [:]
    private var loading = Set<String>()
    private var failed = Set<String>()
    /// The screen that is waiting. Replaced on every rebuild, so a refresh always reaches the screen that is open.
    private var waiters: [String: () -> Void] = [:]
    /// Bumped when a load is dropped, so a late reply cannot paint over the next attempt.
    private var generation: [String: Int] = [:]
    private let session = URLSession(configuration: .ephemeral)

    /// Index addresses of the repositories, in the order they were added.
    var repositories: [String] {
        return UserDefaults.standard.stringArray(forKey: self.key) ?? []
    }

    /// Adds what the user typed; false if it is not a repository address.
    func add(_ input: String) -> Bool {
        guard let url = AyuGramPluginCatalogIndex.indexURL(forRepository: input) else {
            return false
        }
        var list = self.repositories
        if !list.contains(url.absoluteString) {
            list.append(url.absoluteString)
            UserDefaults.standard.set(list, forKey: self.key)
        }
        return true
    }

    func remove(_ address: String) {
        UserDefaults.standard.set(self.repositories.filter { $0 != address }, forKey: self.key)
        self.forget(address)
    }

    func reload(_ address: String) {
        self.forget(address)
    }

    /// The loaded list of a catalog. The first call starts the download; `changed` runs when it ends.
    func state(of address: String, changed: @escaping () -> Void) -> State {
        self.lock.lock()
        if let index = self.indexes[address] {
            self.lock.unlock()
            return .loaded(index)
        }
        if self.failed.contains(address) {
            self.lock.unlock()
            return .failed
        }
        self.waiters[address] = changed
        let started = self.loading.insert(address).inserted
        let token = self.generation[address] ?? 0
        self.lock.unlock()
        if started {
            self.fetch(address, token: token)
        }
        return .loading
    }

    /// Downloads a plugin; the file is returned only if it matches the checksum written in the list.
    func download(_ plugin: AyuGramCatalogPlugin, completion: @escaping (URL?) -> Void) {
        var request = URLRequest(url: plugin.url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 60.0)
        request.setValue("application/octet-stream", forHTTPHeaderField: "Accept")
        self.session.dataTask(with: request, completionHandler: { data, response, _ in
            var result: URL?
            if (response as? HTTPURLResponse)?.statusCode == 200, let data, data.count <= AyuGramPluginCatalogIndex.maxPluginBytes,
               SHA256.hash(data: data).map({ String(format: "%02x", $0) }).joined() == plugin.sha256 {
                let directory = FileManager.default.temporaryDirectory.appendingPathComponent("ayugram-catalog-" + UUID().uuidString, isDirectory: true)
                let file = directory.appendingPathComponent(plugin.id + "." + plugin.fileExtension)
                if (try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)) != nil, (try? data.write(to: file)) != nil {
                    result = file
                }
            }
            DispatchQueue.main.async {
                completion(result)
            }
        }).resume()
    }

    private func forget(_ address: String) {
        self.lock.lock()
        self.indexes[address] = nil
        self.failed.remove(address)
        self.loading.remove(address)
        self.waiters[address] = nil
        self.generation[address, default: 0] += 1
        self.lock.unlock()
    }

    private func fetch(_ address: String, token: Int) {
        guard let url = URL(string: address) else {
            self.finish(address, token: token, index: nil)
            return
        }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20.0)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let isMarketplace = AyuGramMarketplace.isMarketplace(address)
        self.session.dataTask(with: request, completionHandler: { [weak self] data, response, _ in
            var index: AyuGramCatalogIndex?
            if (response as? HTTPURLResponse)?.statusCode == 200, let data {
                index = isMarketplace ? AyuGramMarketplace.parse(data) : AyuGramPluginCatalogIndex.parse(data)
            }
            self?.finish(address, token: token, index: index)
        }).resume()
    }

    private func finish(_ address: String, token: Int, index: AyuGramCatalogIndex?) {
        self.lock.lock()
        guard self.generation[address] ?? 0 == token else {
            self.lock.unlock()
            return
        }
        self.loading.remove(address)
        if let index {
            self.indexes[address] = index
            self.failed.remove(address)
        } else {
            self.failed.insert(address)
        }
        let waiter = self.waiters.removeValue(forKey: address)
        self.lock.unlock()
        DispatchQueue.main.async {
            waiter?()
        }
    }
}

// MARK: - Pages

private let ayuMarketplaceAcceptedKey = "ayugram.catalog.marketplace.accepted"

/// The marketplace and the list of repositories.
func ayuPluginCatalogPage(_ e: AyuSettingsEnvironment) -> AyuSettingsPage {
    let store = AyuGramPluginCatalogStore.shared
    var rows: [AyuSettingsRow] = []
    for (position, address) in store.repositories.enumerated() {
        let host = URL(string: address)?.host ?? address
        let title: String
        let label: String
        switch store.state(of: address, changed: { e.refresh() }) {
        case .loading:
            title = host
            label = e.s("Ayu.Catalog.Loading")
        case .failed:
            title = host
            label = "⚠︎"
        case let .loaded(index):
            title = index.name.isEmpty ? host : index.name
            label = "\(index.plugins.count)"
        }
        rows.append(.link("repository\(position)", .symbol("shippingbox.fill", .teal), title, label: label) {
            e.open(title: title, ayuCatalogRepositoryPage(address: address, removable: true))
        })
    }
    rows.append(.link("add", .symbol("plus.circle.fill", .green), e.s("Ayu.Catalog.Add")) {
        e.prompt(text: e.s("Ayu.Catalog.AddPrompt"), value: "", placeholder: "github.com/owner/repository", characterLimit: 200) { value in
            if store.add(value) {
                e.refresh()
            } else {
                e.present(textAlertController(context: e.context, title: nil, text: e.s("Ayu.Catalog.Invalid"), actions: [
                    TextAlertAction(type: .defaultAction, title: e.presentationData.strings.Common_OK, action: {})
                ]))
            }
        }
    })
    return AyuSettingsPage(hero: nil, sections: [
        AyuSettingsSection(footer: e.s("Ayu.Market.Footer"), [
            .link("marketplace", .symbol("storefront.fill", .orange), e.s("Ayu.Market.Title")) {
                ayuOpenMarketplace(e)
            }
        ]),
        AyuSettingsSection(e.s("Ayu.Catalog.Repositories"), footer: e.s("Ayu.Catalog.Footer"), rows)
    ])
}

/// Opens the third-party marketplace. The first time, the user is told whose server it is and what that server learns;
/// nothing is requested from it before they agree.
private func ayuOpenMarketplace(_ e: AyuSettingsEnvironment) {
    let show = {
        e.open(title: e.s("Ayu.Market.Title"), ayuCatalogRepositoryPage(address: AyuGramMarketplace.listAddress, removable: false))
    }
    if UserDefaults.standard.bool(forKey: ayuMarketplaceAcceptedKey) {
        show()
        return
    }
    e.present(textAlertController(context: e.context, title: e.s("Ayu.Market.WarnTitle"), text: e.s("Ayu.Market.WarnText"), actions: [
        TextAlertAction(type: .genericAction, title: e.presentationData.strings.Common_Cancel, action: {}),
        TextAlertAction(type: .defaultAction, title: e.s("Ayu.Market.Open"), action: {
            UserDefaults.standard.set(true, forKey: ayuMarketplaceAcceptedKey)
            show()
        })
    ]))
}

/// The plugins of one catalog. A repository the user added can be removed; the marketplace cannot.
private func ayuCatalogRepositoryPage(address: String, removable: Bool) -> (AyuSettingsEnvironment) -> AyuSettingsPage {
    return { e in
        let store = AyuGramPluginCatalogStore.shared
        var sections: [AyuSettingsSection] = []
        switch store.state(of: address, changed: { e.refresh() }) {
        case .loading:
            sections.append(AyuSettingsSection([
                .placeholder("loading", symbol: nil, spinning: true, e.s("Ayu.Catalog.Opening"), subtitle: e.s("Ayu.Catalog.OpeningHint"))
            ]))
        case .failed:
            sections.append(AyuSettingsSection([
                .placeholder("failed", symbol: "exclamationmark.triangle", spinning: false, e.s("Ayu.Catalog.LoadFailed"), subtitle: e.s("Ayu.Catalog.FailedHint")),
                .link("retry", .symbol("arrow.clockwise", .blue), e.s("Ayu.Catalog.Retry")) {
                    store.reload(address)
                    e.refresh()
                }
            ]))
        case let .loaded(index):
            if index.plugins.isEmpty {
                sections.append(AyuSettingsSection([
                    .placeholder("empty", symbol: "shippingbox", spinning: false, e.s("Ayu.Catalog.EmptyTitle"), subtitle: e.s("Ayu.Catalog.EmptyHint"))
                ]))
            } else {
                let source = URL(string: address)?.host ?? address
                let installed = Set(AyuGramPluginManager.shared.plugins.map { $0.id })
                // Only what the catalog says about each plugin is shown: its name, its own description, its version, and a line when
                // its scan found something. The verdict of a clean plugin is in the install dialog, not on every row.
                sections.append(AyuSettingsSection(index.plugins.map { plugin -> AyuSettingsRow in
                    var lines: [String] = []
                    if !plugin.description.isEmpty {
                        lines.append(plugin.description)
                    }
                    if let warning = ayuCatalogWarning(e, plugin.verdict) {
                        lines.append(warning)
                    }
                    let label = installed.contains(plugin.id) ? e.s("Ayu.Market.Installed") : "v" + plugin.version
                    return .link("plugin-" + plugin.id, .symbol("puzzlepiece.extension.fill", .green), plugin.name, subtitle: lines.isEmpty ? nil : lines.joined(separator: "\n"), subtitleLines: 3, label: label) {
                        ayuCatalogInstall(e, plugin: plugin, source: source)
                    }
                }))
            }
        }
        if removable {
            sections.append(AyuSettingsSection([
                .link("remove", .symbol("trash.fill", .red), e.s("Ayu.Catalog.Remove")) {
                    store.remove(address)
                    e.dismiss()
                }
            ]))
        }
        return AyuSettingsPage(hero: nil, sections: sections, animates: false)
    }
}

/// What the catalog's own scan said, in words with a mark in front. The mark alone never says what it means.
private func ayuCatalogVerdictText(_ e: AyuSettingsEnvironment, _ verdict: String?) -> String {
    switch verdict {
    case "clean":
        return "✓ " + e.s("Ayu.Catalog.Verdict.clean")
    case "warn":
        return "⚠︎ " + e.s("Ayu.Catalog.Verdict.warn")
    case "danger":
        return "⛔︎ " + e.s("Ayu.Catalog.Verdict.danger")
    case let other?:
        return "⚠︎ " + other
    case nil:
        return e.s("Ayu.Catalog.Verdict.none")
    }
}

/// The line under a plugin that the catalog's scan did not pass cleanly; nil for a clean or an unscanned plugin.
private func ayuCatalogWarning(_ e: AyuSettingsEnvironment, _ verdict: String?) -> String? {
    switch verdict {
    case "warn":
        return "⚠︎ " + e.s("Ayu.Catalog.Verdict.warn")
    case "danger":
        return "⛔︎ " + e.s("Ayu.Catalog.Verdict.danger")
    case let other?:
        return other == "clean" ? nil : "⚠︎ " + other
    case nil:
        return nil
    }
}

/// The "downloading" notice of one install: made only when the download takes a moment, and taken away when it ends.
private final class AyuCatalogDownloadNotice {
    var isFinished = false
    var controller: UndoOverlayController?
}

/// Downloads a plugin, checks it against the list and hands it to the regular install dialog, which shows what the
/// file itself asks for. The dialog also carries where the file came from, what the catalog's scan says, and a warning
/// when the file asks for more than its catalog entry admits.
private func ayuCatalogInstall(_ e: AyuSettingsEnvironment, plugin: AyuGramCatalogPlugin, source: String) {
    // The "downloading" notice is for a download that takes a moment; a quick one goes straight to the install dialog,
    // and the notice never stays under it.
    let notice = AyuCatalogDownloadNotice()
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
        if notice.isFinished {
            return
        }
        let controller = UndoOverlayController(presentationData: e.presentationData, content: .info(title: nil, text: e.s("Ayu.Catalog.Downloading"), timeout: 30.0, customUndoText: nil), elevatedLayout: false, action: { _ in return false })
        notice.controller = controller
        e.present(controller)
    }
    AyuGramPluginCatalogStore.shared.download(plugin, completion: { file in
        notice.isFinished = true
        notice.controller?.dismiss()
        notice.controller = nil
        guard let file, let package = try? ayuGramReadPluginPackage(at: file) else {
            e.present(textAlertController(context: e.context, title: nil, text: e.s("Ayu.Catalog.HashMismatch"), actions: [
                TextAlertAction(type: .defaultAction, title: e.presentationData.strings.Common_OK, action: {})
            ]))
            return
        }
        var notice = [i18n("Ayu.Catalog.CheckLine", e.locale, ayuCatalogVerdictText(e, plugin.verdict)), i18n("Ayu.Catalog.Source", e.locale, source)]
        let extraPermissions = Set(package.info.permissions).subtracting(plugin.permissions)
        let extraDomains = Set(package.info.domains.map { $0.lowercased() }).subtracting(plugin.domains)
        if !extraPermissions.isEmpty || !extraDomains.isEmpty {
            notice.append(e.s("Ayu.Catalog.Mismatch"))
        }
        ayuGramPresentPluginInstall(context: e.context, package: package, notice: notice.joined(separator: "\n"), present: { e.present($0) }, completion: {
            e.present(UndoOverlayController(presentationData: e.presentationData, content: .succeed(text: i18n("Ayu.Catalog.Installed", e.locale, package.info.displayName(e.locale)), timeout: 2.5, customUndoText: nil), elevatedLayout: false, action: { _ in return false }))
            e.refresh()
        })
    })
}

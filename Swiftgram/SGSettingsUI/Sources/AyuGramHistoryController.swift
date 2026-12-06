import Foundation
import UIKit
import AVKit
import QuickLook
import Display
import SwiftSignalKit
import TelegramCore
import Postbox
import AccountContext
import TelegramPresentationData
import PresentationDataUtils
import ItemListUI
import SGItemListUI
import SGStrings
import ConvertOpusToAAC

private enum HistoryAction: Hashable { case media(String, String), author(Int64), chat(Int64, Int32), menu(Int64, Int32, String, Int32, String?, String) }
private typealias HistoryArguments = SGItemListArguments<Int, Int, Int, Int, HistoryAction>

private enum HistoryEntry: ItemListNodeEntry {
    case empty(Int, String)
    case day(Int, String, Int)
    case record(Int, AyuGramHistoryEntry, EnginePeer?)
    var section: ItemListSectionId { return 0 }
    var stableId: Int {
        switch self {
        case let .empty(id, _), let .day(id, _, _), let .record(id, _, _): return id
        }
    }
    static func < (lhs: HistoryEntry, rhs: HistoryEntry) -> Bool { lhs.stableId < rhs.stableId }
    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let args = arguments as! HistoryArguments
        switch self {
        case let .empty(_, text):
            return AyuGramHistoryEmptyItem(data: presentationData, text: text, buttonTitle: nil, sectionId: section, action: {})
        case let .day(_, text, count):
            return ItemListSectionHeaderItem(presentationData: presentationData, text: text, accessoryText: ItemListSectionHeaderAccessoryText(value: "\(count)", color: .generic), sectionId: section)
        case let .record(_, record, peer):
            return AyuGramHistoryCardItem(context: args.context, data: presentationData, record: record, peer: peer, sectionId: section, openAuthor: { if let id = record.authorId { args.action(.author(id)) } }, openChat: { args.action(.chat(record.peerId, record.messageId)) }, openMedia: { if let name = record.photoFileName { args.action(.media(name, record.mediaKind ?? "photo")) } }, openMenu: { args.action(.menu(record.peerId, record.messageId, record.event, record.timestamp, record.photoFileName, record.mediaKind ?? "photo")) })
        }
    }
}

private func historyDayTitle(_ timestamp: Int32, locale: String) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: locale)
    formatter.dateStyle = .long
    formatter.timeStyle = .none
    formatter.doesRelativeDateFormatting = true
    return formatter.string(from: Date(timeIntervalSince1970: TimeInterval(timestamp)))
}

/// Without arguments (Settings) this is the list of every chat that has deleted messages kept on this device: nothing has
/// to be added first, a chat opens its deleted messages and media. With a message, a chat or `deletedIn` it is the list of
/// records for them (the versions of an edited message, a chat's archive entries, a chat's kept deleted messages).
public func ayuGramHistoryController(context: AccountContext, messageId: MessageId? = nil, deletedIn: EnginePeer.Id? = nil, chat: EnginePeer.Id? = nil) -> ViewController {
    if messageId == nil && deletedIn == nil && chat == nil {
        return ayuGramDeletedChatsController(context: context, keptMessages: true, titleKey: "Ayu.History")
    }
    let records = Promise<[AyuGramHistoryEntry]>()
    if let messageId {
        records.set(context.engine.ayuGramMessageVersions(messageId: messageId))
    } else if let chat {
        let chatValue = chat.toInt64()
        records.set(context.engine.ayuGramMessageHistory() |> map { entries in
            return entries.filter { $0.peerId == chatValue }
        })
    } else if let deletedIn {
        records.set(context.engine.ayuGramKeptDeletedEntries(peerId: deletedIn))
    } else {
        records.set(.single([]))
    }
    var actionImpl: ((HistoryAction) -> Void)?
    let arguments = HistoryArguments(context: context, action: { actionImpl?($0) })
    // Authors' (or, without an author, the chats') current peers for real avatars.
    let peers = records.get()
    |> mapToSignal { records -> Signal<[Int64: EnginePeer], NoError> in
        let ids = Set(records.map { $0.authorId ?? $0.peerId })
        return context.engine.data.subscribe(EngineDataMap(ids.map { TelegramEngine.EngineData.Item.Peer.Peer(id: PeerId($0)) }))
        |> map { result -> [Int64: EnginePeer] in
            var peers: [Int64: EnginePeer] = [:]
            for (id, peer) in result {
                if let peer {
                    peers[id.toInt64()] = peer
                }
            }
            return peers
        }
    }
    let signal = combineLatest(context.sharedContext.presentationData, records.get(), peers)
    |> deliverOnMainQueue
    |> map { presentationData, records, peersById -> (ItemListControllerState, (ItemListNodeState, HistoryArguments)) in
        let locale = presentationData.strings.baseLanguageCode
        let visible = records.filter { messageId == nil || ($0.peerId == messageId?.peerId.toInt64() && $0.messageId == messageId?.id) }
        var entries: [HistoryEntry] = []
        if visible.isEmpty {
            entries.append(.empty(3, i18n(deletedIn != nil ? "Ayu.ViewDeletedEmpty" : "Ayu.HistoryEmptyInfo", locale)))
        }
        // Records arrive newest first; group them under one header per calendar day.
        let calendar = Calendar.current
        var index = 0
        while index < visible.count {
            let day = calendar.startOfDay(for: Date(timeIntervalSince1970: TimeInterval(visible[index].timestamp)))
            var next = index
            while next < visible.count && calendar.startOfDay(for: Date(timeIntervalSince1970: TimeInterval(visible[next].timestamp))) == day { next += 1 }
            entries.append(.day(10 + index * 2, historyDayTitle(visible[index].timestamp, locale: locale), next - index))
            for position in index ..< next {
                entries.append(.record(10 + position * 2 + 1, visible[position], peersById[visible[position].authorId ?? visible[position].peerId]))
            }
            index = next
        }
        let state = ItemListControllerState(presentationData: ItemListPresentationData(presentationData), title: .text(i18n(deletedIn != nil ? "Ayu.ViewDeleted" : "Ayu.History", locale)), leftNavigationButton: nil, rightNavigationButton: nil, backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back))
        return (state, (ItemListNodeState(presentationData: ItemListPresentationData(presentationData), entries: entries, style: .blocks), arguments))
    }
    let controller = ItemListController(context: context, state: signal)
    actionImpl = { [weak controller] action in
        guard let controller else { return }
        let data = context.sharedContext.currentPresentationData.with { $0 }
        switch action {
        case let .menu(peerId, messageId, event, timestamp, fileName, kind):
            let locale = data.strings.baseLanguageCode
            var actions: [AyuMenuAction] = []
            // Voice and round messages are stored as Opus, which most apps cannot open; export them as M4A.
            if (kind == "voice" || kind == "round"), let fileName, let url = context.engine.ayuGramArchivedPhotoURL(fileName), FileManager.default.fileExists(atPath: url.path) {
                actions.append(AyuMenuAction(i18n("Ayu.HistorySaveAudio", locale), symbol: "square.and.arrow.up", apply: { [weak controller] in
                    let temp: () -> String = { NSTemporaryDirectory() + "ayu-voice-\(Int64.random(in: 0 ... Int64.max)).m4a" }
                    let _ = (convertOpusToAAC(sourcePath: url.path, allocateTempFile: temp) |> deliverOnMainQueue).startStandalone(next: { outputPath in
                        guard let controller else { return }
                        let shareURL: URL
                        if let outputPath {
                            shareURL = URL(fileURLWithPath: outputPath)
                        } else {
                            shareURL = url
                        }
                        let activity = UIActivityViewController(activityItems: [shareURL], applicationActivities: nil)
                        activity.popoverPresentationController?.sourceView = controller.view
                        controller.present(activity, animated: true)
                    })
                }))
            }
            actions.append(AyuMenuAction(i18n("Ayu.HistoryDeleteEntry", locale), symbol: "trash", destructive: true, apply: {
                if let deletedIn {
                    records.set(context.engine.ayuGramDeleteKeptMessage(peerId: deletedIn, messageId: messageId) |> mapToSignal { context.engine.ayuGramKeptDeletedEntries(peerId: deletedIn) })
                } else {
                    records.set(context.engine.ayuGramDeleteHistoryEntry(peerId: peerId, messageId: messageId, event: event, timestamp: timestamp) |> mapToSignal { context.engine.ayuGramMessageHistory() })
                }
            }))
            ayuPresentActions(presentationData: data, present: { controller.present($0, in: .window(.root)) }, actions: actions)
        case let .author(id):
            let _ = (context.engine.data.get(TelegramEngine.EngineData.Item.Peer.Peer(id: PeerId(id))) |> deliverOnMainQueue).startStandalone(next: { peer in
                guard let peer else {
                    return
                }
                Task { @MainActor in
                    if let profile = await context.sharedContext.makePeerInfoController(context: context, updatedPresentationData: nil, peer: peer, mode: .generic, avatarInitiallyExpanded: false, fromChat: false, requestsContext: nil) {
                        (controller.navigationController as? NavigationController)?.pushViewController(profile)
                    }
                }
            })
        case let .chat(peer, id):
            context.sharedContext.navigateToChat(accountId: context.account.id, peerId: PeerId(peer), messageId: MessageId(peerId: PeerId(peer), namespace: Namespaces.Message.Cloud, id: id))
        case let .media(name, kind):
            guard let url = context.engine.ayuGramArchivedPhotoURL(name), FileManager.default.fileExists(atPath: url.path) else { return }
            if kind == "video" || kind == "round" || (kind == "gif" && url.pathExtension.lowercased() != "gif") {
                let video = AVPlayerViewController()
                video.player = AVPlayer(url: url)
                controller.present(video, animated: true) { video.player?.play() }
                return
            }
            guard let image = ayuGramArchivedImage(url, maximumPixels: min(4096, Int(max(UIScreen.main.bounds.width, UIScreen.main.bounds.height) * UIScreen.main.scale))) else {
                controller.present(UINavigationController(rootViewController: AyuArchiveDocumentController(url: url, strings: data.strings)), animated: true)
                return
            }
            let photo = AyuArchivePhotoController(image: image, url: url, strings: data.strings)
            controller.present(UINavigationController(rootViewController: photo), animated: true)
        }
    }
    return controller
}

private final class AyuArchivePhotoController: UIViewController {
    private let image: UIImage
    private let url: URL
    private let strings: PresentationStrings
    init(image: UIImage, url: URL, strings: PresentationStrings) {
        self.image = image
        self.url = url
        self.strings = strings
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        let imageView = UIImageView(image: image)
        imageView.contentMode = .scaleAspectFit
        imageView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(imageView)
        NSLayoutConstraint.activate([imageView.leadingAnchor.constraint(equalTo: view.leadingAnchor), imageView.trailingAnchor.constraint(equalTo: view.trailingAnchor), imageView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor), imageView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor)])
        navigationItem.leftBarButtonItem = UIBarButtonItem(title: strings.Common_Close, style: .plain, target: self, action: #selector(closePhoto))
        navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .action, target: self, action: #selector(sharePhoto))
    }
    @objc private func closePhoto() { dismiss(animated: true) }
    @objc private func sharePhoto() {
        let activity = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        activity.popoverPresentationController?.barButtonItem = navigationItem.rightBarButtonItem
        present(activity, animated: true)
    }
}

private final class AyuArchiveDocumentController: QLPreviewController, QLPreviewControllerDataSource {
    private let url: URL
    private let strings: PresentationStrings
    init(url: URL, strings: PresentationStrings) {
        self.url = url
        self.strings = strings
        super.init(nibName: nil, bundle: nil)
        self.dataSource = self
    }
    required init?(coder: NSCoder) { fatalError() }
    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.leftBarButtonItem = UIBarButtonItem(title: strings.Common_Close, style: .plain, target: self, action: #selector(closePreview))
    }
    func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }
    func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem { url as NSURL }
    @objc private func closePreview() { dismiss(animated: true) }
}

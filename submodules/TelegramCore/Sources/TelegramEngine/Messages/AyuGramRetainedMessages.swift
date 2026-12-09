import Foundation
import Postbox
import SGSimpleSettings

private func ayuGramPeerLabel(_ peerId: PeerId) -> String {
    switch peerId.namespace {
    case Namespaces.Peer.CloudUser:
        return "user\(peerId.id._internalGetInt64Value())"
    case Namespaces.Peer.CloudGroup:
        return "group\(peerId.id._internalGetInt64Value())"
    case Namespaces.Peer.CloudChannel:
        return "channel\(peerId.id._internalGetInt64Value())"
    default:
        return "peer\(peerId.toInt64())"
    }
}

private func ayuGramDeletionOutcome(transaction: Transaction, id: MessageId) -> String {
    guard AyuGramSettings.shared.snapshot.messageHistory else { return "saving is off" }
    guard let message = transaction.getMessage(id) else { return "not in database" }
    if message.ayuHistory?.deletedAt != nil { return "already kept" }
    if id.namespace != Namespaces.Message.Cloud && id.peerId.namespace != Namespaces.Peer.SecretChat { return "not a cloud message" }
    if message.text.isEmpty && message.media.isEmpty && !ayuGramHasRichText(message.attributes) { return "empty" }
    return "kept"
}

/// Writes what happens to each remote deletion to the AyuGram log.
func ayuGramLogDeletion(transaction: Transaction, source: String, ids: [MessageId], unresolved: Int = 0) {
    var parts: [String] = []
    for id in ids.prefix(20) {
        parts.append("\(ayuGramPeerLabel(id.peerId)):\(id.id) \(ayuGramDeletionOutcome(transaction: transaction, id: id))")
    }
    if ids.count > 20 {
        parts.append("+\(ids.count - 20) more")
    }
    if unresolved > 0 {
        parts.append("\(unresolved) ids not found in any private chat or group")
    }
    if !parts.isEmpty {
        AyuGramSessionLog.log("delete \(source): " + parts.joined(separator: ", "))
    }
}

func ayuGramDeleteRemoteMessages(transaction: Transaction, mediaBox: MediaBox, ids: [MessageId], manualAddMessageThreadStatsDifference: ((MessageThreadKey, Int, Int) -> Void)? = nil) {
    let ids = ids.filter { transaction.getMessage($0)?.ayuHistory?.deletedAt == nil }
    guard !ids.isEmpty else { return }
    let recorded = ayuGramRecordHistory(transaction: transaction, mediaBox: mediaBox, ids: ids, event: "deleted")
    var retained: [StoreMessage] = []
    // Every chat keeps its deleted messages; only the selected chats are also listed in Message history.
    let keepAll = AyuGramSettings.shared.snapshot.messageHistory
    for id in ids where recorded.contains(id) || (keepAll && ayuGramIsRetainable(transaction: transaction, id: id)) {
        guard let message = transaction.getMessage(id) else { continue }
        // A kept copy of a one-time or timer message must not expire again.
        var attributes = message.attributes.filter { !($0 is AyuHistoryMessageAttribute || $0 is AutoremoveTimeoutMessageAttribute || $0 is AutoclearTimeoutMessageAttribute) }
        attributes.append(AyuHistoryMessageAttribute(originalText: message.ayuHistory?.originalText ?? ayuGramContentText(text: message.text, attributes: message.attributes), editedAt: message.ayuHistory?.editedAt, deletedAt: message.ayuHistory?.deletedAt ?? Int32(Date().timeIntervalSince1970)))
        var flags = StoreMessageFlags(message.flags)
        flags.insert(.AyuLocallyDeleted)
        flags.remove(.TopIndexable)
        flags.remove(.ReactionsArePossible)
        retained.append(StoreMessage(id: .Id(id), customStableId: message.stableId, globallyUniqueId: message.globallyUniqueId, groupingKey: message.groupingKey, threadId: message.threadId, timestamp: message.timestamp, flags: flags, tags: [], globalTags: [], localTags: [], forwardInfo: message.forwardInfo.map(StoreMessageForwardInfo.init), authorId: message.author?.id, text: message.text, attributes: attributes, media: ayuGramKeptMedia(mediaBox: mediaBox, media: ayuGramRetainedMedia(transaction: transaction, mediaBox: mediaBox, message: message))))
    }
    _internal_deleteMessages(transaction: transaction, mediaBox: mediaBox, ids: ids, manualAddMessageThreadStatsDifference: manualAddMessageThreadStatsDifference)
    let _ = transaction.addMessages(retained, location: .Random)
    ayuGramNoteKeptPeers(transaction: transaction, peerIds: Set(retained.compactMap { message -> PeerId? in
        if case let .Id(id) = message.id {
            return id.peerId
        }
        return nil
    }))
    ayuGramFlagDeletedChats(transaction: transaction, retained: retained.compactMap { message -> MessageId? in
        if case let .Id(id) = message.id {
            return id
        }
        return nil
    })
}

/// Deletes stored private-chat and basic-group messages the way a received deletion does (by global id, or found missing by a
/// confirmation): every one goes through `ayuGramDeleteRemoteMessages`, and the cached files of a message that is really gone are
/// removed with it, while a kept copy keeps its files.
func ayuGramDeleteReceivedCloudMessages(transaction: Transaction, mediaBox: MediaBox, ids: [MessageId]) {
    var resourceIdsByMessage: [MessageId: [MediaResourceId]] = [:]
    for id in ids {
        if let message = transaction.getMessage(id), message.ayuHistory?.deletedAt == nil {
            var resourceIds: [MediaResourceId] = []
            addMessageMediaResourceIdsToRemove(message: message, resourceIds: &resourceIds)
            resourceIdsByMessage[id] = resourceIds
        }
    }
    ayuGramDeleteRemoteMessages(transaction: transaction, mediaBox: mediaBox, ids: ids)
    var resourceIds: [MediaResourceId] = []
    for (id, messageResourceIds) in resourceIdsByMessage where transaction.getMessage(id) == nil {
        resourceIds.append(contentsOf: messageResourceIds)
    }
    if !resourceIds.isEmpty {
        let _ = mediaBox.removeCachedResources(Array(Set(resourceIds)), force: true).start()
    }
}

/// Retain the stored part of a private chat or basic group before clearing its history.
func ayuGramRetainClearedHistory(transaction: Transaction, mediaBox: MediaBox, peerId: PeerId, through maxId: MessageId.Id) {
    guard maxId > 0 else {
        return
    }
    let ids = transaction.messageIdsInRange(peerId: peerId, namespace: Namespaces.Message.Cloud, range: 1 ... maxId, limit: 0)
    ayuGramDeleteReceivedCloudMessages(transaction: transaction, mediaBox: mediaBox, ids: ids)
    transaction.recordMessageHistoryDeletion(peerId: peerId, namespace: Namespaces.Message.Cloud, range: 1 ... maxId)
    transaction.removeHole(peerId: peerId, threadId: nil, namespace: Namespaces.Message.Cloud, space: .everywhere, range: 1 ... min(maxId, Int32.max - 1))
    raiseHistoryAnchor(transaction: transaction, peerId: peerId, to: maxId)
}

/// A clear can be sent as a service message at the same id as the old last message.
/// Keep that message under its original id when there is a local copy of it.
func ayuGramRetainServerClearedHistory(transaction: Transaction, mediaBox: MediaBox, message: StoreMessage) -> Bool {
    guard AyuGramSettings.shared.snapshot.messageHistory, case let .Id(id) = message.id,
          id.namespace == Namespaces.Message.Cloud, id.peerId != (transaction.getState() as? AuthorizedAccountState)?.peerId,
          id.peerId.namespace == Namespaces.Peer.CloudUser || id.peerId.namespace == Namespaces.Peer.CloudGroup,
          ayuGramIsHistoryClear(message) else {
        return false
    }
    ayuGramRetainClearedHistory(transaction: transaction, mediaBox: mediaBox, peerId: id.peerId, through: id.id)
    return transaction.getMessage(id)?.flags.contains(.AyuLocallyDeleted) == true
}

func ayuGramIsHistoryClear(_ message: StoreMessage) -> Bool {
    return message.media.contains {
        guard let action = $0 as? TelegramMediaAction, case .historyCleared = action.action else { return false }
        return true
    }
}

func ayuGramRecordEdit(transaction: Transaction, mediaBox: MediaBox, id: MessageId, updated: StoreMessage) -> AyuHistoryMessageAttribute? {
    guard let previous = transaction.getMessage(id), previous.ayuHistory?.deletedAt == nil else { return nil }
    // Reactions, view counters and refreshed file references also arrive as
    // edit updates; only a changed text or a replaced photo/file is an edit.
    let changed = previous.text != updated.text || ayuGramRichText(previous.attributes, full: false) != ayuGramRichText(updated.attributes, full: false) || ayuGramEditableMediaIds(previous.media) != ayuGramEditableMediaIds(updated.media)
    guard changed else { return previous.ayuHistory }
    let saved = ayuGramRecordHistory(transaction: transaction, mediaBox: mediaBox, ids: [id], event: "edited")
    if saved.contains(id) {
        ayuGramCompleteEditSnapshot(transaction: transaction, id: id, updatedText: ayuGramContentText(text: updated.text, attributes: updated.attributes))
    } else if !(AyuGramSettings.shared.snapshot.messageHistory && ayuGramIsHistoryCandidate(transaction: transaction, id: id)) {
        return previous.ayuHistory
    }
    // Chats outside Message history keep the version before the first edit on the message
    // itself, like deleted messages, so it can still be shown.
    let kept = previous.ayuHistory.flatMap { $0.editedAt == nil || $0.originalText.isEmpty ? nil : $0.originalText }
    return AyuHistoryMessageAttribute(originalText: kept ?? ayuGramContentText(text: previous.text, attributes: previous.attributes), editedAt: Int32(Date().timeIntervalSince1970), deletedAt: nil)
}

private func ayuGramEditableMediaIds(_ media: [Media]) -> [MediaId] {
    return media.filter { !($0 is TelegramMediaWebpage) }.compactMap { $0.id }
}

func ayuGramClearLocalEditMarker(transaction: Transaction, ids: Set<MessageId>) {
    for id in ids {
        guard let message = transaction.getMessage(id), let marker = message.ayuHistory, marker.deletedAt == nil else { continue }
        let attributes = message.attributes.filter { !($0 is AyuHistoryMessageAttribute) } + [AyuHistoryMessageAttribute(originalText: "", editedAt: nil, deletedAt: nil)]
        transaction.updateMessage(id) { _ in
            return .update(StoreMessage(id: .Id(id), customStableId: nil, globallyUniqueId: message.globallyUniqueId, groupingKey: message.groupingKey, threadId: message.threadId, timestamp: message.timestamp, flags: StoreMessageFlags(message.flags), tags: message.tags, globalTags: message.globalTags, localTags: message.localTags, forwardInfo: message.forwardInfo.map(StoreMessageForwardInfo.init), authorId: message.author?.id, text: message.text, attributes: attributes, media: message.media))
        }
    }
}

func ayuGramHasRichText(_ attributes: [MessageAttribute]) -> Bool {
    return attributes.contains(where: { $0 is RichTextMessageAttribute })
}

func ayuGramRichText(_ attributes: [MessageAttribute], full: Bool) -> String {
    for attribute in attributes {
        if let attribute = attribute as? RichTextMessageAttribute {
            let page = full ? (attribute.fullInstantPage ?? attribute.instantPage) : attribute.instantPage
            return ayuGramBlocksText(page.blocks)
        }
    }
    return ""
}

func ayuGramContentText(text: String, attributes: [MessageAttribute]) -> String {
    let rich = ayuGramRichText(attributes, full: true)
    return rich.isEmpty ? text : rich
}

private func ayuGramJoined(_ pieces: [String]) -> String {
    return pieces.filter { !$0.isEmpty }.joined(separator: "\n")
}

private func ayuGramBlocksText(_ blocks: [InstantPageBlock]) -> String {
    var pieces: [String] = []
    for block in blocks {
        switch block {
        case let .title(text), let .subtitle(text), let .header(text), let .subheader(text), let .paragraph(text), let .footer(text), let .kicker(text):
            pieces.append(text.plainText)
        case let .heading(text, _):
            pieces.append(text.plainText)
        case let .formula(latex):
            pieces.append(latex)
        case let .preformatted(text, _):
            pieces.append(text.plainText)
        case let .list(items, ordered):
            var index = 0
            for item in items {
                index += 1
                var marker = ordered ? "\(index). " : "• "
                var body = ""
                switch item {
                case let .text(text, _, checked):
                    body = text.plainText
                    if let checked {
                        marker = checked ? "☑ " : "☐ "
                    }
                case let .blocks(blocks, _, checked):
                    body = ayuGramBlocksText(blocks)
                    if let checked {
                        marker = checked ? "☑ " : "☐ "
                    }
                case .unknown:
                    break
                }
                if !body.isEmpty {
                    pieces.append(marker + body)
                }
            }
        case let .blockQuote(blocks, caption, _):
            pieces.append(ayuGramJoined([ayuGramBlocksText(blocks), caption.plainText]))
        case let .pullQuote(text, caption):
            pieces.append(ayuGramJoined([text.plainText, caption.plainText]))
        case let .image(_, caption, _, _, _):
            pieces.append(caption.text.plainText)
        case let .video(_, caption, _, _, _):
            pieces.append(caption.text.plainText)
        case let .audio(_, caption):
            pieces.append(caption.text.plainText)
        case let .document(_, caption):
            pieces.append(caption.text.plainText)
        case let .cover(block):
            pieces.append(ayuGramBlocksText([block]))
        case let .collage(items, caption):
            pieces.append(ayuGramJoined([ayuGramBlocksText(items), caption.text.plainText]))
        case let .slideshow(items, caption):
            pieces.append(ayuGramJoined([ayuGramBlocksText(items), caption.text.plainText]))
        case let .table(title, rows, _, _, _):
            var lines: [String] = [title.plainText]
            for row in rows {
                lines.append(row.cells.map { $0.text?.plainText ?? "" }.joined(separator: " | "))
            }
            pieces.append(ayuGramJoined(lines))
        case let .details(title, blocks, _):
            pieces.append(ayuGramJoined([title.plainText, ayuGramBlocksText(blocks)]))
        default:
            break
        }
    }
    return ayuGramJoined(pieces)
}

/// The page's text nodes, in the order `ayuGramTranslatedPage` writes them back. Empty nodes are skipped.
func ayuGramPageTexts(_ page: InstantPage) -> [String] {
    var pieces: [String] = []
    ayuGramCollectBlocks(page.blocks, into: &pieces)
    return pieces
}

/// The same page, with each text node replaced by the next translated string. Images, files and layout stay.
/// Nil when the translated list does not match the page, so a short answer cannot be written into the wrong block.
func ayuGramTranslatedPage(_ page: InstantPage, texts: [String]) -> InstantPage? {
    let cursor = AyuPageTextCursor(texts)
    let blocks = ayuGramReplaceBlocks(page.blocks, cursor: cursor)
    guard !cursor.failed, cursor.texts.isEmpty else {
        return nil
    }
    return InstantPage(blocks: blocks, rawMedia: page.rawMedia, isComplete: page.isComplete, rtl: page.rtl, url: page.url, views: page.views, noAnimatePaths: page.noAnimatePaths)
}

private final class AyuPageTextCursor {
    var texts: [String]
    var failed = false

    init(_ texts: [String]) {
        self.texts = texts
    }

    func take(_ text: RichText) -> RichText {
        let plain = text.plainText
        guard !plain.isEmpty else {
            return text
        }
        guard !self.texts.isEmpty else {
            self.failed = true
            return text
        }
        return .plain(self.texts.removeFirst())
    }

    func takeString(_ value: String) -> String {
        guard !value.isEmpty else {
            return value
        }
        guard !self.texts.isEmpty else {
            self.failed = true
            return value
        }
        return self.texts.removeFirst()
    }

    func takeOptional(_ value: String?) -> String? {
        guard let value, !value.isEmpty else {
            return value
        }
        return self.takeString(value)
    }
}

private func ayuGramCollectText(_ text: RichText, into pieces: inout [String]) {
    let plain = text.plainText
    if !plain.isEmpty {
        pieces.append(plain)
    }
}

private func ayuGramCollectString(_ value: String, into pieces: inout [String]) {
    if !value.isEmpty {
        pieces.append(value)
    }
}

private func ayuGramCollectOptional(_ value: String?, into pieces: inout [String]) {
    if let value {
        ayuGramCollectString(value, into: &pieces)
    }
}

private func ayuGramCollectCaption(_ caption: InstantPageCaption, into pieces: inout [String]) {
    ayuGramCollectText(caption.text, into: &pieces)
    ayuGramCollectText(caption.credit, into: &pieces)
}

private func ayuGramReplaceCaption(_ caption: InstantPageCaption, cursor: AyuPageTextCursor) -> InstantPageCaption {
    return InstantPageCaption(text: cursor.take(caption.text), credit: cursor.take(caption.credit))
}

private func ayuGramCollectBlocks(_ blocks: [InstantPageBlock], into pieces: inout [String]) {
    for block in blocks {
        switch block {
        case let .title(text), let .subtitle(text), let .header(text), let .subheader(text), let .paragraph(text), let .footer(text), let .kicker(text), let .thinking(text):
            ayuGramCollectText(text, into: &pieces)
        case let .heading(text, _):
            ayuGramCollectText(text, into: &pieces)
        case let .preformatted(text, _):
            ayuGramCollectText(text, into: &pieces)
        case let .authorDate(author, _):
            ayuGramCollectText(author, into: &pieces)
        case let .list(items, _):
            for item in items {
                switch item {
                case let .text(text, _, _):
                    ayuGramCollectText(text, into: &pieces)
                case let .blocks(blocks, _, _):
                    ayuGramCollectBlocks(blocks, into: &pieces)
                case .unknown:
                    break
                }
            }
        case let .blockQuote(blocks, caption, _):
            ayuGramCollectBlocks(blocks, into: &pieces)
            ayuGramCollectText(caption, into: &pieces)
        case let .pullQuote(text, caption):
            ayuGramCollectText(text, into: &pieces)
            ayuGramCollectText(caption, into: &pieces)
        case let .image(_, caption, _, _, _), let .video(_, caption, _, _, _), let .webEmbed(_, _, _, caption, _, _, _), let .map(_, _, _, _, caption):
            ayuGramCollectCaption(caption, into: &pieces)
        case let .audio(_, caption), let .document(_, caption):
            ayuGramCollectCaption(caption, into: &pieces)
        case let .buttonRow(_, buttons):
            for button in buttons {
                ayuGramCollectText(button.text, into: &pieces)
            }
        case let .cover(block):
            ayuGramCollectBlocks([block], into: &pieces)
        case let .postEmbed(_, _, _, author, _, blocks, caption):
            ayuGramCollectString(author, into: &pieces)
            ayuGramCollectBlocks(blocks, into: &pieces)
            ayuGramCollectCaption(caption, into: &pieces)
        case let .collage(items, caption), let .slideshow(items, caption):
            ayuGramCollectBlocks(items, into: &pieces)
            ayuGramCollectCaption(caption, into: &pieces)
        case let .table(title, rows, _, _, _):
            ayuGramCollectText(title, into: &pieces)
            for row in rows {
                for cell in row.cells {
                    if let text = cell.text {
                        ayuGramCollectText(text, into: &pieces)
                    }
                }
            }
        case let .details(title, blocks, _):
            ayuGramCollectText(title, into: &pieces)
            ayuGramCollectBlocks(blocks, into: &pieces)
        case let .relatedArticles(title, articles):
            ayuGramCollectText(title, into: &pieces)
            for article in articles {
                ayuGramCollectOptional(article.title, into: &pieces)
                ayuGramCollectOptional(article.description, into: &pieces)
                ayuGramCollectOptional(article.author, into: &pieces)
            }
        case .unsupported, .formula, .divider, .anchor, .channelBanner:
            break
        }
    }
}

private func ayuGramReplaceBlocks(_ blocks: [InstantPageBlock], cursor: AyuPageTextCursor) -> [InstantPageBlock] {
    return blocks.map { block in
        switch block {
        case let .title(text):
            return .title(cursor.take(text))
        case let .subtitle(text):
            return .subtitle(cursor.take(text))
        case let .header(text):
            return .header(cursor.take(text))
        case let .subheader(text):
            return .subheader(cursor.take(text))
        case let .paragraph(text):
            return .paragraph(cursor.take(text))
        case let .footer(text):
            return .footer(cursor.take(text))
        case let .kicker(text):
            return .kicker(cursor.take(text))
        case let .thinking(text):
            return .thinking(cursor.take(text))
        case let .heading(text, level):
            return .heading(text: cursor.take(text), level: level)
        case let .preformatted(text, language):
            return .preformatted(text: cursor.take(text), language: language)
        case let .authorDate(author, date):
            return .authorDate(author: cursor.take(author), date: date)
        case let .list(items, ordered):
            let replaced: [InstantPageListItem] = items.map { item in
                switch item {
                case let .text(text, num, checked):
                    return .text(cursor.take(text), num, checked)
                case let .blocks(blocks, num, checked):
                    return .blocks(ayuGramReplaceBlocks(blocks, cursor: cursor), num, checked)
                case .unknown:
                    return item
                }
            }
            return .list(items: replaced, ordered: ordered)
        case let .blockQuote(blocks, caption, collapsed):
            return .blockQuote(blocks: ayuGramReplaceBlocks(blocks, cursor: cursor), caption: cursor.take(caption), collapsed: collapsed)
        case let .pullQuote(text, caption):
            return .pullQuote(text: cursor.take(text), caption: cursor.take(caption))
        case let .image(id, caption, url, webpageId, spoiler):
            return .image(id: id, caption: ayuGramReplaceCaption(caption, cursor: cursor), url: url, webpageId: webpageId, spoiler: spoiler)
        case let .video(id, caption, autoplay, loop, spoiler):
            return .video(id: id, caption: ayuGramReplaceCaption(caption, cursor: cursor), autoplay: autoplay, loop: loop, spoiler: spoiler)
        case let .audio(id, caption):
            return .audio(id: id, caption: ayuGramReplaceCaption(caption, cursor: cursor))
        case let .document(id, caption):
            return .document(id: id, caption: ayuGramReplaceCaption(caption, cursor: cursor))
        case let .webEmbed(url, html, dimensions, caption, stretchToWidth, allowScrolling, coverId):
            return .webEmbed(url: url, html: html, dimensions: dimensions, caption: ayuGramReplaceCaption(caption, cursor: cursor), stretchToWidth: stretchToWidth, allowScrolling: allowScrolling, coverId: coverId)
        case let .map(latitude, longitude, zoom, dimensions, caption):
            return .map(latitude: latitude, longitude: longitude, zoom: zoom, dimensions: dimensions, caption: ayuGramReplaceCaption(caption, cursor: cursor))
        case let .buttonRow(alignment, buttons):
            let replaced = buttons.map { button in
                return InstantPageButton(text: cursor.take(button.text), action: button.action, color: button.color, isLink: button.isLink)
            }
            return .buttonRow(alignment: alignment, buttons: replaced)
        case let .cover(block):
            return .cover(ayuGramReplaceBlocks([block], cursor: cursor)[0])
        case let .postEmbed(url, webpageId, avatarId, author, date, blocks, caption):
            return .postEmbed(url: url, webpageId: webpageId, avatarId: avatarId, author: cursor.takeString(author), date: date, blocks: ayuGramReplaceBlocks(blocks, cursor: cursor), caption: ayuGramReplaceCaption(caption, cursor: cursor))
        case let .collage(items, caption):
            return .collage(items: ayuGramReplaceBlocks(items, cursor: cursor), caption: ayuGramReplaceCaption(caption, cursor: cursor))
        case let .slideshow(items, caption):
            return .slideshow(items: ayuGramReplaceBlocks(items, cursor: cursor), caption: ayuGramReplaceCaption(caption, cursor: cursor))
        case let .table(title, rows, bordered, striped, compact):
            let replacedRows = rows.map { row in
                let cells = row.cells.map { cell in
                    let text = cell.text.map { cursor.take($0) }
                    return InstantPageTableCell(text: text, header: cell.header, alignment: cell.alignment, verticalAlignment: cell.verticalAlignment, colspan: cell.colspan, rowspan: cell.rowspan)
                }
                return InstantPageTableRow(cells: cells)
            }
            return .table(title: cursor.take(title), rows: replacedRows, bordered: bordered, striped: striped, compact: compact)
        case let .details(title, blocks, expanded):
            return .details(title: cursor.take(title), blocks: ayuGramReplaceBlocks(blocks, cursor: cursor), expanded: expanded)
        case let .relatedArticles(title, articles):
            let replaced = articles.map { article in
                return InstantPageRelatedArticle(url: article.url, webpageId: article.webpageId, title: cursor.takeOptional(article.title), description: cursor.takeOptional(article.description), photoId: article.photoId, author: cursor.takeOptional(article.author), date: article.date)
            }
            return .relatedArticles(title: cursor.take(title), articles: replaced)
        case .unsupported, .formula, .divider, .anchor, .channelBanner:
            return block
        }
    }
}

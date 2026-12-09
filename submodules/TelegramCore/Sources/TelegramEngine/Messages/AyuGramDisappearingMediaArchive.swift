import Foundation
import Postbox
import SwiftSignalKit

private struct ArchiveKey: Hashable {
    let accountPath: String
    let messageId: MessageId
    let mediaId: MediaId
}

private let pendingArchives = Atomic(value: Set<ArchiveKey>())

private func disappearingMedia(_ message: Message) -> Media? {
    guard let media = message.media.first else {
        return nil
    }
    if let expired = media as? TelegramMediaExpiredContent {
        return expired.locallyRetainedMedia
    }
    return media
}

private func hasArchive(_ message: Message, sourceId: MediaId) -> Bool {
    return message.attributes.contains(where: {
        guard let archive = $0 as? AyuArchivedDisappearingMediaAttribute else { return false }
        return archive.sourceId == sourceId && archive.media != nil
    })
}

func ayuGramPrefetchDisappearingMedia(postbox: Postbox, ids: [MessageId]) {
    let candidates = ids.filter { $0.namespace == Namespaces.Message.Cloud && $0.peerId.namespace == Namespaces.Peer.CloudUser }
    guard !candidates.isEmpty else {
        return
    }
    let mediaBox = postbox.mediaBox
    let _ = postbox.transaction { transaction -> [Message] in
        return candidates.compactMap { id in
            guard let message = transaction.getMessage(id), !message.isCopyProtected(),
                  message.hasMediaViewTimer || message.media.first is TelegramMediaExpiredContent else {
                return nil
            }
            return message
        }
    }.startStandalone(next: { messages in
        for message in messages {
            guard let media = disappearingMedia(message), let sourceId = media.id, !hasArchive(message, sourceId: sourceId) else {
                continue
            }

            let resource: TelegramMediaResource
            let contentType: MediaResourceUserContentType
            if let image = media as? TelegramMediaImage, let representation = largestImageRepresentation(image.representations) {
                resource = representation.resource
                contentType = .image
            } else if let file = media as? TelegramMediaFile, file.isVideo {
                resource = file.resource
                contentType = MediaResourceUserContentType(file: file)
            } else {
                continue
            }

            let key = ArchiveKey(accountPath: mediaBox.basePath, messageId: message.id, mediaId: sourceId)
            var inserted = false
            let _ = pendingArchives.modify { keys in
                var keys = keys
                inserted = keys.insert(key).inserted
                return keys
            }
            guard inserted else {
                continue
            }
            let finish = {
                let _ = pendingArchives.modify { keys in
                    var keys = keys
                    keys.remove(key)
                    return keys
                }
            }
            let archive = {
                Queue.concurrentDefaultQueue().async {
                    guard let saved = ayuGramKeptMedia(mediaBox: mediaBox, media: [media], fullSize: true).first, saved.id != sourceId else {
                        finish()
                        return
                    }
                    let _ = postbox.transaction { transaction -> Bool in
                        guard let current = transaction.getMessage(message.id), !current.isCopyProtected(),
                              disappearingMedia(current)?.id == sourceId, !hasArchive(current, sourceId: sourceId) else {
                            return false
                        }
                        var attributes = current.attributes.filter { !($0 is AyuArchivedDisappearingMediaAttribute) }
                        attributes.append(AyuArchivedDisappearingMediaAttribute(sourceId: sourceId, media: saved))
                        transaction.updateMessage(current.id) { _ in
                            return .update(StoreMessage(id: current.id, customStableId: nil, globallyUniqueId: current.globallyUniqueId, groupingKey: current.groupingKey, threadId: current.threadId, timestamp: current.timestamp, flags: StoreMessageFlags(current.flags), tags: current.tags, globalTags: current.globalTags, localTags: current.localTags, forwardInfo: current.forwardInfo.map(StoreMessageForwardInfo.init), authorId: current.author?.id, text: current.text, attributes: attributes, media: current.media))
                        }
                        return true
                    }.startStandalone(next: { attached in
                        if !attached {
                            let resource = (saved as? TelegramMediaFile)?.resource ?? (saved as? TelegramMediaImage)?.representations.first?.resource
                            if let resource = resource as? LocalFileReferenceMediaResource {
                                try? FileManager.default.removeItem(atPath: resource.localFilePath)
                            }
                        }
                        finish()
                    })
                }
            }
            if mediaBox.completedResourceStoragePath(resource) != nil {
                archive()
            } else if message.media.first is TelegramMediaExpiredContent {
                finish()
            } else {
                let _ = fetchedMediaResource(mediaBox: mediaBox, userLocation: .peer(message.id.peerId), userContentType: contentType, reference: .media(media: .message(message: MessageReference(message), media: media), resource: resource), continueInBackground: true).startStandalone(error: { _ in
                    finish()
                }, completed: archive)
            }
        }
    })
}

public extension TelegramEngine {
    func ayuGramPrefetchDisappearingMediaIfNeeded(messageId: MessageId) {
        ayuGramPrefetchDisappearingMedia(postbox: self.account.postbox, ids: [messageId])
    }
}

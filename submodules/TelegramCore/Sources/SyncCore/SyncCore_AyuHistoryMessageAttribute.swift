import Foundation
import Postbox

public final class AyuHistoryMessageAttribute: MessageAttribute {
    public var retainedOnServerRefresh: Bool { true }
    public let originalText: String
    public let editedAt: Int32?
    public let deletedAt: Int32?
    public init(originalText: String, editedAt: Int32?, deletedAt: Int32?) {
        self.originalText = originalText
        self.editedAt = editedAt
        self.deletedAt = deletedAt
    }
    public func ayuRestoredOnServerRefresh() -> MessageAttribute {
        guard self.deletedAt != nil else {
            return self
        }
        return AyuHistoryMessageAttribute(originalText: self.editedAt == nil ? "" : self.originalText, editedAt: self.editedAt, deletedAt: nil)
    }
    public init(decoder: PostboxDecoder) {
        self.originalText = decoder.decodeStringForKey("t", orElse: "")
        self.editedAt = decoder.decodeOptionalInt32ForKey("e")
        self.deletedAt = decoder.decodeOptionalInt32ForKey("d")
    }
    public func encode(_ encoder: PostboxEncoder) {
        encoder.encodeString(self.originalText, forKey: "t")
        if let editedAt { encoder.encodeInt32(editedAt, forKey: "e") } else { encoder.encodeNil(forKey: "e") }
        if let deletedAt { encoder.encodeInt32(deletedAt, forKey: "d") } else { encoder.encodeNil(forKey: "d") }
    }
}

final class AyuArchivedDisappearingMediaAttribute: MessageAttribute {
    let sourceId: MediaId
    let media: Media?

    var retainedOnServerRefresh: Bool { true }

    init(sourceId: MediaId, media: Media) {
        self.sourceId = sourceId
        self.media = media
    }

    init(decoder: PostboxDecoder) {
        self.sourceId = MediaId(namespace: decoder.decodeInt32ForKey("n", orElse: 0), id: decoder.decodeInt64ForKey("i", orElse: 0))
        self.media = decoder.decodeObjectForKey("m") as? Media
    }

    func encode(_ encoder: PostboxEncoder) {
        encoder.encodeInt32(self.sourceId.namespace, forKey: "n")
        encoder.encodeInt64(self.sourceId.id, forKey: "i")
        if let media = self.media {
            encoder.encodeObject(media, forKey: "m")
        }
    }
}

public extension Message {
    var ayuHistory: AyuHistoryMessageAttribute? {
        guard let marker = self.attributes.first(where: { $0 is AyuHistoryMessageAttribute }) as? AyuHistoryMessageAttribute, marker.editedAt != nil || marker.deletedAt != nil else { return nil }
        return marker
    }

    var ayuArchivedExpiredMedia: Media? {
        guard !self.isCopyProtected(), let current = self.media.first, let archive = self.attributes.first(where: { $0 is AyuArchivedDisappearingMediaAttribute }) as? AyuArchivedDisappearingMediaAttribute else {
            return nil
        }
        if let expired = current as? TelegramMediaExpiredContent {
            if let sourceId = expired.locallyRetainedMedia?.id, sourceId != archive.sourceId {
                return nil
            }
            switch expired.data {
            case .image:
                return archive.media as? TelegramMediaImage
            case .file, .videoMessage:
                return archive.media as? TelegramMediaFile
            case .voiceMessage:
                return nil
            }
        }
        if !self.hasMediaViewTimer, current.id == archive.sourceId {
            return archive.media
        }
        return nil
    }
}

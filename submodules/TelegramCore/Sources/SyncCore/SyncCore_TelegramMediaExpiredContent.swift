import Foundation
import Postbox

public enum TelegramMediaExpiredContentData: Int32 {
    case image
    case file
    case voiceMessage
    case videoMessage
}

public final class TelegramMediaExpiredContent: Media, Equatable {
    public let data: TelegramMediaExpiredContentData
    public let locallyRetainedMedia: Media?
    
    public let id: MediaId? = nil
    public let peerIds: [PeerId] = []
    
    public init(data: TelegramMediaExpiredContentData) {
        self.data = data
        self.locallyRetainedMedia = nil
    }

    private init(data: TelegramMediaExpiredContentData, locallyRetainedMedia: Media) {
        self.data = data
        self.locallyRetainedMedia = locallyRetainedMedia
    }
    
    public init(decoder: PostboxDecoder) {
        self.data = TelegramMediaExpiredContentData(rawValue: decoder.decodeInt32ForKey("d", orElse: 0))!
        self.locallyRetainedMedia = decoder.decodeObjectForKey("ayuMedia") as? Media
    }
    
    public func encode(_ encoder: PostboxEncoder) {
        encoder.encodeInt32(self.data.rawValue, forKey: "d")
        if let locallyRetainedMedia = self.locallyRetainedMedia {
            encoder.encodeObject(locallyRetainedMedia, forKey: "ayuMedia")
        }
    }
    
    public static func ==(lhs: TelegramMediaExpiredContent, rhs: TelegramMediaExpiredContent) -> Bool {
        return lhs.isEqual(to: rhs)
    }
    
    public func isEqual(to other: Media) -> Bool {
        if let other = other as? TelegramMediaExpiredContent {
            guard self.data == other.data else {
                return false
            }
            if let locallyRetainedMedia = self.locallyRetainedMedia, let otherMedia = other.locallyRetainedMedia {
                return locallyRetainedMedia.isEqual(to: otherMedia)
            }
            return self.locallyRetainedMedia == nil && other.locallyRetainedMedia == nil
        } else {
            return false
        }
    }
    
    public func isSemanticallyEqual(to other: Media) -> Bool {
        return self.isEqual(to: other)
    }

    static func retainingPreviousMedia(messageId: MessageId, previousMedia: () -> [Media], updatedMedia: [Media]) -> [Media] {
        guard messageId.peerId.namespace == Namespaces.Peer.CloudUser, messageId.namespace == Namespaces.Message.Cloud,
              updatedMedia.count == 1, let expired = updatedMedia.first as? TelegramMediaExpiredContent,
              expired.locallyRetainedMedia == nil, expired.data != .voiceMessage else {
            return updatedMedia
        }
        let previous = previousMedia()
        guard previous.count == 1, let previousItem = previous.first else {
            return updatedMedia
        }
        let original: Media
        if let previousExpired = previousItem as? TelegramMediaExpiredContent,
           let retainedMedia = previousExpired.locallyRetainedMedia {
            original = retainedMedia
        } else {
            original = previousItem
        }
        switch expired.data {
        case .image:
            guard original is TelegramMediaImage else { return updatedMedia }
        case .file:
            guard let file = original as? TelegramMediaFile, file.isVideo, !file.isInstantVideo else { return updatedMedia }
        case .videoMessage:
            guard let file = original as? TelegramMediaFile, file.isInstantVideo else { return updatedMedia }
        case .voiceMessage:
            return updatedMedia
        }
        return [TelegramMediaExpiredContent(data: expired.data, locallyRetainedMedia: original)]
    }
}

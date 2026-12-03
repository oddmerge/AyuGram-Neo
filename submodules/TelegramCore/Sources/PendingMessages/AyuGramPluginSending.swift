import Foundation
import Postbox
import SwiftSignalKit
import SGSimpleSettings

/// How long the plugins have to answer before a text goes out unchanged.
private let ayuPluginSendTimeout = 1.5

/// Lets the enabled plugins change or cancel the texts about to be sent. Nothing blocks: every text is a signal that
/// ends when its plugins answer, or after `ayuPluginSendTimeout`, whichever comes first.
func ayuApplyPluginSendHooks(peerId: PeerId, messages: [(Bool, EnqueueMessage)]) -> Signal<[(Bool, EnqueueMessage)], NoError> {
    guard let hook = AyuGramPluginHooks.beforeSend, peerId.namespace != Namespaces.Peer.SecretChat else {
        return .single(messages)
    }
    let results = messages.map { entry -> Signal<[(Bool, EnqueueMessage)], NoError> in
        let (transformed, message) = entry
        guard case let .message(text, attributes, inlineStickers, mediaReference, threadId, replyToMessageId, replyToStoryId, localGroupingKey, correlationId, bubbleUpEmojiOrStickersets) = message, !text.isEmpty else {
            return .single([entry])
        }
        let answer = Signal<AyuGramPluginSendDecision, NoError> { subscriber in
            hook(peerId.toInt64(), text, { decision in
                subscriber.putNext(decision)
                subscriber.putCompletion()
            })
            return EmptyDisposable
        }
        |> take(1)
        |> timeout(ayuPluginSendTimeout, queue: Queue.concurrentDefaultQueue(), alternate: .single(.keep))
        return answer
        |> map { decision -> [(Bool, EnqueueMessage)] in
            switch decision {
            case .keep:
                AyuGramPluginHooks.didSend?(peerId.toInt64(), text)
                return [entry]
            case .cancel:
                return []
            case let .replace(updated):
                if updated == text {
                    AyuGramPluginHooks.didSend?(peerId.toInt64(), text)
                    return [entry]
                }
                if updated.isEmpty && mediaReference == nil {
                    return []
                }
                let cleaned = attributes.filter { !($0 is TextEntitiesMessageAttribute) }
                AyuGramPluginHooks.didSend?(peerId.toInt64(), updated)
                return [(transformed, .message(text: updated, attributes: cleaned, inlineStickers: inlineStickers, mediaReference: mediaReference, threadId: threadId, replyToMessageId: replyToMessageId, replyToStoryId: replyToStoryId, localGroupingKey: localGroupingKey, correlationId: correlationId, bubbleUpEmojiOrStickersets: bubbleUpEmojiOrStickersets))]
            }
        }
    }
    return combineLatest(results)
    |> map { lists -> [(Bool, EnqueueMessage)] in
        return lists.flatMap { $0 }
    }
}

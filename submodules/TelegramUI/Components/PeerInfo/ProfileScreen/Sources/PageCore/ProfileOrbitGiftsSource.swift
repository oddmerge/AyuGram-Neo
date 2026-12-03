import Foundation
import UIKit
import SwiftSignalKit
import TelegramCore
import AccountContext
import ProfileModel
import AyuGramProfileExtras

/// The gifts on orbits around a peer's avatar (slice 8a, P §0, §1.1): its pinned collectibles, without the one it wears
/// as its emoji status, up to `stargifts_pinned_to_top_limit` (6), as its gifts context and its status change. Shared by
/// the profile (`ProfileScreen`) and Settings v2 (`SettingsScreen`); a move out of the profile's subscription.
func profileOrbitGiftsSignal(context: AccountContext, giftsContext: ProfileGiftsContext, peerId: EnginePeer.Id) -> Signal<[ProfileGiftOrbitsView.Gift], NoError> {
    let limit = (context.currentAppConfiguration.with({ $0 }).data?["stargifts_pinned_to_top_limit"] as? Double).map { Int($0) } ?? 6
    // The status the peer really has (a user's or a channel's): the gift worn as it leaves the orbits (P §5 #6).
    let realStatus = context.engine.data.subscribe(TelegramEngine.EngineData.Item.Peer.Peer(id: peerId))
    |> map { peer -> PeerEmojiStatus? in
        return peer?.emojiStatus
    }
    |> distinctUntilChanged
    // The local decorations (Larp): empty unless the plugin is on and this peer has some.
    let larpGifts = ayuGramFakeNftItems(engine: context.engine, peerId: peerId)
    let larpEntry = ayuGramProfileEntrySignal(peerId: peerId)
    return combineLatest(queue: Queue.mainQueue(), giftsContext.state, realStatus, larpGifts, larpEntry)
    |> map { state, realStatus, larpGifts, larpEntry -> [ProfileGiftOrbitsView.Gift] in
        // What the profile shows as the status: a local gift worn through the Larp page replaces the real one, which then
        // takes its place on the orbits again, so the gift that leaves them is the one the header draws.
        var wornId: Int64?
        if case let .starGift(id, _, _, _, _, _, _, _, _) = ayuGramLarpEmojiStatus(peerId: peerId, real: realStatus)?.content {
            wornId = id
        }
        var details: [String: ProfileGiftOrbitsView.Gift] = [:]
        var candidates: [ProfileOrbitGiftCandidate] = []
        func add(_ gift: StarGift.UniqueGift, isPinned: Bool) {
            var model: TelegramMediaFile?
            var pattern: TelegramMediaFile?
            var color = UIColor.white
            for attribute in gift.attributes {
                switch attribute {
                case let .model(_, file, _, _):
                    model = file
                case let .pattern(_, file, _):
                    pattern = file
                case let .backdrop(_, _, innerColor, _, _, _, _):
                    color = UIColor(rgb: UInt32(bitPattern: innerColor))
                default:
                    break
                }
            }
            guard let model else {
                return
            }
            candidates.append(ProfileOrbitGiftCandidate(id: gift.slug, isPinned: isPinned, uniqueId: gift.id))
            details[gift.slug] = ProfileGiftOrbitsView.Gift(id: gift.slug, title: gift.title, number: gift.number, model: model, pattern: pattern, color: color)
        }
        for item in larpGifts where item.nft.pinned {
            if let gift = item.gift {
                add(gift, isPinned: true)
            }
        }
        if !(larpEntry?.hideReal ?? false) {
            for item in state.gifts {
                guard case let .unique(gift) = item.gift else {
                    candidates.append(ProfileOrbitGiftCandidate(id: "", isPinned: item.pinnedToTop, uniqueId: nil))
                    continue
                }
                if let larpEntry, larpEntry.hiddenGifts.contains(ayuGramGiftHideKey(gift: item.gift, date: item.date)) {
                    continue
                }
                add(gift, isPinned: item.pinnedToTop)
            }
        }
        return profileOrbitGifts(candidates, wornGiftId: wornId, limit: limit).compactMap { details[$0] }
    }
}

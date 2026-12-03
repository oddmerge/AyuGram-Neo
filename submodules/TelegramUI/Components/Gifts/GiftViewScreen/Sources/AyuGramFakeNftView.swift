import Foundation
import TelegramCore
import AccountContext
import TelegramPresentationData
import AyuGramProfileExtras

public func ayuGramFakeNftViewScreen(context: AccountContext, peerId: EnginePeer.Id, gift: StarGift.UniqueGift) -> GiftViewScreen {
    return GiftViewScreen(
        context: context,
        subject: .uniqueGift(ayuGramLarpOwnedGift(gift, owner: peerId), nil),
        ayuFakeNft: true,
        ayuFakePeerId: peerId
    )
}

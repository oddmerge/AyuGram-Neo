import Foundation
import SwiftSignalKit
import TelegramCore
import SGSimpleSettings
import SGStrings

// Profile customisations (fake number, usernames and gifts) used to be read from a server run by the
// original AyuGram developer. That server is no longer contacted: the data now comes from `AyuGramLarp`, the local
// store the Larp plugin's page writes, and exists only while that plugin is on.

public struct AyuGramFakeNftItem: Equatable {
    public let nft: AyuGramProfileNft
    public let gift: StarGift.UniqueGift?

    public init(nft: AyuGramProfileNft, gift: StarGift.UniqueGift?) {
        self.nft = nft
        self.gift = gift
    }

    public var key: String {
        return self.nft.key
    }

    /// The gift as this profile shows it: the profile is the owner, and the real owner's name, host and sale are not drawn.
    public func starGift(owner: EnginePeer.Id) -> ProfileGiftsContext.State.StarGift? {
        guard let gift else {
            return nil
        }
        return ayuGramFakeStarGift(ayuGramLarpOwnedGift(gift, owner: owner), pinned: self.nft.pinned)
    }
}

public func ayuGramRawPeerId(_ peerId: EnginePeer.Id) -> Int64 {
    return peerId.id._internalGetInt64Value()
}

public func ayuGramPeerId(rawId: Int64) -> EnginePeer.Id {
    return EnginePeer.Id(namespace: Namespaces.Peer.CloudUser, id: EnginePeer.Id.Id._internalFromInt64Value(rawId))
}

/// The local decorations that are on screen for this peer: nil unless the Larp plugin is on and the profile has something set.
public func ayuGramProfileEntry(peerId: EnginePeer.Id) -> AyuGramProfileEntry? {
    guard AyuGramLarp.isActive, peerId.namespace == Namespaces.Peer.CloudUser, let entry = AyuGramLarp.entry(rawId: ayuGramRawPeerId(peerId)), !entry.isEmpty else {
        return nil
    }
    return entry
}

public func ayuGramProfileExtrasSupported(_ peerId: EnginePeer.Id) -> Bool {
    return ayuGramProfileEntry(peerId: peerId) != nil
}

/// The usernames a profile shows: the real ones, then the local ones the account does not own (names compare without case).
/// A profile with no real username takes its first local name as the main one; `isLocalMain` tells the caller that
/// the main name is not the peer's, so it has no QR code and nothing to copy.
public func ayuGramMergedUsernames(peerId: EnginePeer.Id, main: String?, additional: [String]) -> (main: String?, additional: [String], isLocalMain: Bool) {
    guard let entry = ayuGramProfileEntry(peerId: peerId), !entry.usernames.isEmpty else {
        return (main, additional, false)
    }
    var mergedMain = main
    var mergedAdditional = additional
    var known = Set(([main].compactMap { $0 } + additional).map { $0.lowercased() })
    for name in entry.usernames where known.insert(name.lowercased()).inserted {
        if mergedMain == nil {
            mergedMain = name
        } else {
            mergedAdditional.append(name)
        }
    }
    return (mergedMain, mergedAdditional, main == nil && mergedMain != nil)
}

public func ayuGramProfileEntrySignal(peerId: EnginePeer.Id) -> Signal<AyuGramProfileEntry?, NoError> {
    return AyuGramLarp.changes()
    |> map { _ -> AyuGramProfileEntry? in
        return ayuGramProfileEntry(peerId: peerId)
    }
    |> distinctUntilChanged
}

/// The photo or video shown behind this person's header on the profile screen (Profile v2): nil while the Larp plugin is off or
/// the profile has none.
public func ayuGramLarpBackground(peerId: EnginePeer.Id) -> AyuGramLarp.Background? {
    guard AyuGramLarp.isActive, peerId.namespace == Namespaces.Peer.CloudUser else {
        return nil
    }
    return AyuGramLarp.background(rawId: ayuGramRawPeerId(peerId))
}

private let ayuGramLarpGiftLock = NSLock()
private var ayuGramLarpGifts: [String: StarGift.UniqueGift] = [:]

/// A local NFT's gift, once it has been fetched from Telegram.
public func ayuGramLarpCachedGift(slug: String) -> StarGift.UniqueGift? {
    ayuGramLarpGiftLock.lock()
    defer {
        ayuGramLarpGiftLock.unlock()
    }
    return ayuGramLarpGifts[slug.lowercased()]
}

private func ayuGramLarpGift(engine: TelegramEngine, slug: String) -> Signal<StarGift.UniqueGift?, NoError> {
    if let cached = ayuGramLarpCachedGift(slug: slug) {
        return .single(cached)
    }
    return engine.payments.getUniqueStarGift(slug: slug)
    |> map { gift -> StarGift.UniqueGift? in
        return gift
    }
    |> `catch` { _ -> Signal<StarGift.UniqueGift?, NoError> in
        return .single(nil)
    }
    |> map { gift -> StarGift.UniqueGift? in
        guard let gift else {
            return nil
        }
        ayuGramLarpGiftLock.lock()
        let key = slug.lowercased()
        let isNew = ayuGramLarpGifts[key] == nil
        ayuGramLarpGifts[key] = gift
        ayuGramLarpGiftLock.unlock()
        if isNew {
            // The status reads the cache, so the profile is told once, when the gift first arrives.
            AyuGramLarp.announceChange()
        }
        return gift
    }
}

/// The profile's local NFTs, pinned first, each with its gift once Telegram has answered for it. Re-emits when the
/// entry changes or a gift arrives.
public func ayuGramFakeNftItems(engine: TelegramEngine, peerId: EnginePeer.Id) -> Signal<[AyuGramFakeNftItem], NoError> {
    return ayuGramProfileEntrySignal(peerId: peerId)
    |> mapToSignal { entry -> Signal<[AyuGramFakeNftItem], NoError> in
        guard let entry, !entry.nfts.isEmpty else {
            return .single([])
        }
        var signals: [Signal<AyuGramFakeNftItem, NoError>] = []
        for nft in entry.orderedNfts {
            guard let slug = nft.slug else {
                signals.append(.single(AyuGramFakeNftItem(nft: nft, gift: nil)))
                continue
            }
            let first: Signal<AyuGramFakeNftItem, NoError> = .single(AyuGramFakeNftItem(nft: nft, gift: ayuGramLarpCachedGift(slug: slug)))
            let fetched: Signal<AyuGramFakeNftItem, NoError> = ayuGramLarpGift(engine: engine, slug: slug)
            |> map { gift -> AyuGramFakeNftItem in
                return AyuGramFakeNftItem(nft: nft, gift: gift)
            }
            signals.append(first |> then(fetched))
        }
        return combineLatest(signals)
    }
}

/// The gift this profile wears as its status through the Larp page, once Telegram has answered for it.
public func ayuGramLarpStatusGift(entry: AyuGramProfileEntry) -> StarGift.UniqueGift? {
    guard let slug = entry.statusSlug else {
        return nil
    }
    return ayuGramLarpCachedGift(slug: slug)
}

/// The status a profile shows, given the one the person really has. The gift picked as "wearing" in the Larp page replaces
/// it whatever it is (a real collectible included: wearing both is how the page is used). Until Telegram has answered for
/// that gift the real status stays. A profile that hides its real gifts shows no real collectible as its status.
public func ayuGramLarpEmojiStatus(peerId: EnginePeer.Id, real: PeerEmojiStatus?) -> PeerEmojiStatus? {
    guard let entry = ayuGramProfileEntry(peerId: peerId) else {
        return real
    }
    if let gift = ayuGramLarpStatusGift(entry: entry), let status = ayuGramFakeEmojiStatus(gift: gift) {
        return status
    }
    if entry.hideReal, let real, case .starGift = real.content {
        return nil
    }
    return real
}

/// `peer` as a profile shows it with the local decorations.
public func ayuGramLarpPeer(_ peer: EnginePeer) -> EnginePeer {
    guard case let .user(user) = peer else {
        return peer
    }
    let status = ayuGramLarpEmojiStatus(peerId: user.id, real: user.emojiStatus)
    if status == user.emojiStatus {
        return peer
    }
    return .user(user.withUpdatedEmojiStatus(status))
}

public func ayuGramProfileHidesRealGiftsSignal(peerId: EnginePeer.Id) -> Signal<Bool, NoError> {
    return ayuGramProfileEntrySignal(peerId: peerId)
    |> map { entry -> Bool in
        return entry?.hideReal ?? false
    }
    |> distinctUntilChanged
}

public func ayuGramProfileHiddenGiftKeysSignal(peerId: EnginePeer.Id) -> Signal<Set<String>, NoError> {
    return ayuGramProfileEntrySignal(peerId: peerId)
    |> map { entry -> Set<String> in
        return Set(entry?.hiddenGifts ?? [])
    }
    |> distinctUntilChanged
}

/// The profiles that show this gift (each is a local entry).
public func ayuGramNftHoldersSignal(slug: String) -> Signal<[AyuGramProfileHolder], NoError> {
    return AyuGramLarp.changes()
    |> map { _ -> [AyuGramProfileHolder] in
        return AyuGramLarp.isActive ? AyuGramLarp.holders(slug: slug) : []
    }
    |> distinctUntilChanged
}

/// Searching for a fake number finds the profile that shows it.
public func ayuGramFakeNumberHolderPeer(engine: TelegramEngine, query: String) -> Signal<EnginePeer?, NoError> {
    guard AyuGramLarp.isActive, let entry = AyuGramLarp.entry(number: query) else {
        return .single(nil)
    }
    return engine.data.get(TelegramEngine.EngineData.Item.Peer.Peer(id: ayuGramPeerId(rawId: entry.id)))
}

/// A collectible drawn on a profile: that profile is the owner. The person who really holds it, the host, the sale and the
/// original receipt stay off the card.
public func ayuGramLarpOwnedGift(_ gift: StarGift.UniqueGift, owner: EnginePeer.Id) -> StarGift.UniqueGift {
    return gift
        .withOwner(.peerId(owner))
        .withHostPeerId(nil)
        .withResellAmounts(nil)
        .withAttributes(gift.attributes.filter { $0.attributeType != .originalInfo })
}

public func ayuGramFakeStarGift(_ gift: StarGift.UniqueGift, pinned: Bool) -> ProfileGiftsContext.State.StarGift {
    return ProfileGiftsContext.State.StarGift(
        gift: .unique(gift),
        reference: nil,
        fromPeer: nil,
        date: 0,
        text: nil,
        entities: nil,
        nameHidden: false,
        savedToProfile: true,
        pinnedToTop: pinned,
        convertStars: nil,
        canUpgrade: false,
        canExportDate: nil,
        upgradeStars: nil,
        transferStars: nil,
        canTransferDate: nil,
        canResaleDate: nil,
        collectionIds: nil,
        prepaidUpgradeHash: nil,
        upgradeSeparate: false,
        dropOriginalDetailsStars: nil,
        number: nil,
        isRefunded: false,
        canCraftAt: nil
    )
}

public func ayuGramGiftHideKey(gift: StarGift, date: Int32) -> String {
    switch gift {
    case let .unique(uniqueGift):
        return "u:" + uniqueGift.slug.lowercased()
    case let .generic(genericGift):
        return "g:\(genericGift.id):\(date)"
    }
}

public func ayuGramFakeEmojiStatus(gift: StarGift.UniqueGift) -> PeerEmojiStatus? {
    var fileId: Int64?
    var patternFileId: Int64?
    var colors: (inner: Int32, outer: Int32, pattern: Int32, text: Int32)?
    for attribute in gift.attributes {
        switch attribute {
        case let .model(_, file, _, _):
            fileId = file.fileId.id
        case let .pattern(_, file, _):
            patternFileId = file.fileId.id
        case let .backdrop(_, _, innerColor, outerColor, patternColor, textColor, _):
            colors = (inner: innerColor, outer: outerColor, pattern: patternColor, text: textColor)
        default:
            break
        }
    }
    guard let fileId, let patternFileId, let colors else {
        return nil
    }
    return PeerEmojiStatus(content: .starGift(id: gift.id, fileId: fileId, title: gift.title, slug: gift.slug, patternFileId: patternFileId, innerColor: colors.inner, outerColor: colors.outer, patternColor: colors.pattern, textColor: colors.text), expirationDate: nil)
}

public enum AyuGramOwnNftAction: Equatable {
    case togglePinned(key: String)
    /// This local gift becomes the profile's status, replacing whatever it wore before.
    case wear(slug: String)
    /// The status is cleared when it is this gift. Another gift's status stays.
    case takeOff(slug: String)
    case delete(key: String)
    case toggleHiddenGift(key: String)
}

public enum AyuGramOwnEditError: Error, Equatable {
    case unavailable

    public func text(locale: String) -> String {
        return i18n("Ayu.ProfileExtras.Error.Invalid", locale)
    }
}

/// Applies a change the person made on a profile's local gift (from its card or its context menu) to that profile's entry.
public func ayuGramApplyOwnNftAction(peerId: EnginePeer.Id, action: AyuGramOwnNftAction, completion: @escaping (AyuGramOwnEditError?) -> Void) {
    guard AyuGramLarp.isActive, var entry = AyuGramLarp.entry(rawId: ayuGramRawPeerId(peerId)) else {
        completion(.unavailable)
        return
    }
    switch action {
    case let .togglePinned(key):
        guard let index = entry.nfts.firstIndex(where: { $0.key == key }) else {
            completion(.unavailable)
            return
        }
        if !entry.nfts[index].pinned && entry.nfts.filter({ $0.pinned }).count >= AyuGramLarp.maximumPinned {
            completion(.unavailable)
            return
        }
        entry.nfts[index].pinned = !entry.nfts[index].pinned
    case let .wear(slug):
        guard let nft = entry.nfts.first(where: { $0.slug?.lowercased() == slug.lowercased() }) else {
            completion(.unavailable)
            return
        }
        entry.statusSlug = nft.slug
    case let .takeOff(slug):
        // Nothing to take off when another gift (or none) is worn: that is not an error.
        guard entry.statusSlug?.lowercased() == slug.lowercased() else {
            completion(nil)
            return
        }
        entry.statusSlug = nil
    case let .delete(key):
        if let removed = entry.nfts.first(where: { $0.key == key }), removed.slug?.lowercased() == entry.statusSlug?.lowercased() {
            entry.statusSlug = nil
        }
        entry.nfts.removeAll(where: { $0.key == key })
    case let .toggleHiddenGift(key):
        if entry.hiddenGifts.contains(key) {
            entry.hiddenGifts.removeAll(where: { $0 == key })
        } else {
            entry.hiddenGifts.append(key)
        }
    }
    AyuGramLarp.save(entry)
    completion(nil)
}

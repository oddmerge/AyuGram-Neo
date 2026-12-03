import Foundation
import UIKit
import Display
import SwiftSignalKit
import Postbox
import TelegramCore
import AccountContext
import TelegramPresentationData
import PresentationDataUtils
import SGSimpleSettings
import SGStrings
import AyuGramProfileExtras

// "Larp": profile decorations that live only on this device (a +888 number, extra usernames, collectible gifts, a gift as the
// status). Like the extra appearance, it is one plugin: a small file that asks for the `larp` permission, with the work done by
// native code that stays dormant until the plugin is installed and on. The page lives behind the plugin's own row in the plugin
// list; the plugin can be installed with ayugram://plugin/larp. The profile screens read the entries through
// `AyuGramProfileExtras`, which is empty while the plugin is off.

/// The id of the plugin that switches the decorations on.
public let ayuGramLarpPackId = "larp-pack"

public enum AyuGramLarpPack {
    /// The decorations follow the plugin: on while it is installed and enabled, off otherwise.
    public static func sync() {
        let on = AyuGramPluginManager.shared.plugins.contains(where: { $0.id == ayuGramLarpPackId && $0.enabled })
        if AyuGramLarp.isActive != on {
            AyuGramLarp.isActive = on
        }
    }

    public static var isInstalled: Bool {
        return AyuGramPluginManager.shared.plugins.contains(where: { $0.id == ayuGramLarpPackId })
    }
}

public func ayuGramLarpController(context: AccountContext) -> ViewController {
    let locale = context.sharedContext.currentPresentationData.with { $0 }.strings.baseLanguageCode
    return ayuSettingsController(context: context, title: i18n("Ayu.Larp.Title", locale), ayuLarpPage)
}

private func ayuLarpAlert(_ e: AyuSettingsEnvironment, _ key: String) {
    e.present(textAlertController(context: e.context, title: nil, text: e.s(key), actions: [
        TextAlertAction(type: .defaultAction, title: e.presentationData.strings.Common_OK, action: {})
    ]))
}

private func ayuLarpTitle(_ entry: AyuGramProfileEntry) -> String {
    return AyuGramLarp.name(rawId: entry.id) ?? ("ID " + String(entry.id))
}

private func ayuLarpSummary(_ entry: AyuGramProfileEntry, _ e: AyuSettingsEnvironment) -> String {
    var parts: [String] = []
    if let number = entry.number {
        parts.append(AyuGramProfileEntry.formatNumber(number))
    }
    if !entry.usernames.isEmpty {
        parts.append(entry.usernames.map { "@" + $0 }.joined(separator: ", "))
    }
    if !entry.nfts.isEmpty {
        parts.append("NFT " + String(entry.nfts.count))
    }
    if entry.background != nil {
        parts.append(e.s("Ayu.Larp.BackgroundShort"))
    }
    return parts.isEmpty ? e.s("Ayu.Larp.Nothing") : parts.joined(separator: " · ")
}

private func ayuLarpProfileController(_ e: AyuSettingsEnvironment, rawId: Int64) -> ViewController {
    let title = AyuGramLarp.name(rawId: rawId) ?? ("ID " + String(rawId))
    return ayuSettingsController(context: e.context, title: title, { environment in
        return ayuLarpProfilePage(environment, rawId: rawId)
    })
}

private func ayuLarpOpenProfile(_ e: AyuSettingsEnvironment, rawId: Int64) {
    e.push(ayuLarpProfileController(e, rawId: rawId))
}

/// Picks a person from the chats and contacts, adds them to the list and opens their page.
private func ayuLarpPickPeer(_ e: AyuSettingsEnvironment) {
    let presentationData = e.presentationData
    let picker = e.context.sharedContext.makePeerSelectionController(PeerSelectionControllerParams(context: e.context, filter: [.onlyPrivateChats, .excludeSecretChats, .excludeDisabled, .doNotSearchMessages], hasChatListSelector: true, hasContactSelector: true, hasGlobalSearch: true, title: e.s("Ayu.Larp.PickTitle"), attemptSelection: nil, selectForumThreads: false))
    picker.peerSelected = { [weak picker] peer, _ in
        guard case .user = peer else {
            return
        }
        let rawId = ayuGramRawPeerId(peer.id)
        if AyuGramLarp.entry(rawId: rawId) == nil {
            AyuGramLarp.save(AyuGramLarp.emptyEntry(rawId: rawId))
        }
        AyuGramLarp.setName(peer.displayTitle(strings: presentationData.strings, displayOrder: presentationData.nameDisplayOrder), rawId: rawId)
        e.refresh()
        // The person's page takes the picker's place: there is no pop to wait for before opening it.
        let profile = ayuLarpProfileController(e, rawId: rawId)
        if let navigationController = picker?.navigationController as? NavigationController {
            navigationController.replaceTopController(profile, animated: true)
        } else {
            e.push(profile)
        }
    }
    e.push(picker)
}

// MARK: - The plugin's page

private func ayuLarpPage(_ e: AyuSettingsEnvironment) -> AyuSettingsPage {
    let accountRawId = ayuGramRawPeerId(e.context.account.peerId)
    let entries = AyuGramLarp.allEntries()
    var rows: [AyuSettingsRow] = []
    if !entries.contains(where: { $0.id == accountRawId }) {
        rows.append(.link("larpMine", .symbol("person.crop.circle.fill", .blue), e.s("Ayu.Larp.MyProfile"), subtitle: e.s("Ayu.Larp.MyProfileSub")) {
            AyuGramLarp.save(AyuGramLarp.emptyEntry(rawId: accountRawId))
            AyuGramLarp.setName(e.s("Ayu.Larp.MyProfile"), rawId: accountRawId)
            e.refresh()
            ayuLarpOpenProfile(e, rawId: accountRawId)
        })
    }
    for entry in entries {
        rows.append(.link("larp\(entry.id)", .symbol("person.fill", .indigo), ayuLarpTitle(entry), subtitle: ayuLarpSummary(entry, e)) {
            ayuLarpOpenProfile(e, rawId: entry.id)
        })
    }
    rows.append(.link("larpAdd", .symbol("plus.circle.fill", .green), e.s("Ayu.Larp.AddProfile")) {
        ayuLarpPickPeer(e)
    })
    return AyuSettingsPage(sections: [
        AyuSettingsSection(e.s("Ayu.Larp.Profiles"), footer: e.s("Ayu.Larp.ProfilesFooter"), rows),
        AyuSettingsSection(e.s("Ayu.Larp.Balance"), footer: e.s("Ayu.Larp.BalanceFooter"), [
            .link("larpStars", .symbol("star.circle.fill", .orange), e.s("Ayu.LarpStars"), subtitle: e.s("Ayu.Sub.LarpStars"), label: AyuGramLarpBalance.stars.map { "\($0)" } ?? e.s("Ayu.LarpOff")) {
                e.prompt(text: e.s("Ayu.LarpStarsInfo"), value: AyuGramLarpBalance.stars.map { "\($0)" } ?? "", placeholder: "1000000", characterLimit: 15) { value in
                    AyuGramLarpBalance.stars = AyuGramLarpBalance.parseStars(value)
                    NotificationCenter.default.post(name: AyuGramSettings.didChange, object: nil)
                }
            },
            .link("larpTon", .symbol("diamond.fill", .blue), e.s("Ayu.LarpTon"), subtitle: e.s("Ayu.Sub.LarpTon"), label: AyuGramLarpBalance.tonNano.map { AyuGramLarpBalance.formatTon($0) } ?? e.s("Ayu.LarpOff")) {
                e.prompt(text: e.s("Ayu.LarpTonInfo"), value: AyuGramLarpBalance.tonNano.map { AyuGramLarpBalance.formatTon($0) } ?? "", placeholder: "12.5", characterLimit: 20) { value in
                    AyuGramLarpBalance.tonNano = AyuGramLarpBalance.parseTon(value)
                    NotificationCenter.default.post(name: AyuGramSettings.didChange, object: nil)
                }
            }
        ])
    ])
}

// MARK: - One profile

private func ayuLarpProfilePage(_ e: AyuSettingsEnvironment, rawId: Int64) -> AyuSettingsPage {
    guard let entry = AyuGramLarp.entry(rawId: rawId) else {
        return AyuSettingsPage(sections: [
            AyuSettingsSection([
                .placeholder("larpGone", symbol: "person.crop.circle.badge.xmark", spinning: false, e.s("Ayu.Larp.Gone"), subtitle: e.s("Ayu.Larp.GoneSub"))
            ])
        ])
    }
    // Every change starts from what is stored now, so a row tapped on an older page never undoes a newer one.
    func update(_ change: (inout AyuGramProfileEntry) -> Void) {
        var current = AyuGramLarp.entry(rawId: rawId) ?? AyuGramLarp.emptyEntry(rawId: rawId)
        change(&current)
        AyuGramLarp.save(current)
        e.refresh()
    }

    // The number.
    let numberRows: [AyuSettingsRow] = [
        .link("larpNumber", .symbol("phone.fill", .green), e.s("Ayu.Larp.Number"), label: entry.number.map { AyuGramProfileEntry.formatNumber($0) } ?? e.s("Ayu.Larp.None")) {
            e.prompt(text: e.s("Ayu.ProfileExtras.NumberPrompt"), value: entry.number.map { AyuGramProfileEntry.formatNumber($0) } ?? "", placeholder: "+888 1234 5678", characterLimit: 20) { value in
                if value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    update { current in
                        current.number = nil
                    }
                    return
                }
                guard let normalized = AyuGramProfileEntry.normalizeNumber(value) else {
                    ayuLarpAlert(e, "Ayu.ProfileExtras.Error.BadNumber")
                    return
                }
                update { current in
                    current.number = normalized
                }
            }
        },
        .link("larpNumberRandom", .symbol("dice.fill", .orange), e.s("Ayu.ProfileExtras.RandomNumber")) {
            let digits = (0 ..< 8).map { _ in String(Int.random(in: 0 ... 9)) }.joined()
            update { current in
                current.number = "+888" + digits
            }
        }
    ]

    // The usernames.
    var usernameRows: [AyuSettingsRow] = []
    for name in entry.usernames {
        usernameRows.append(.link("larpUser_" + name, .symbol("at", .blue), "@" + name) {
            ayuPresentActions(presentationData: e.presentationData, present: { e.present($0) }, actions: [
                AyuMenuAction(e.s("Ayu.ProfileExtras.Delete"), symbol: "trash", destructive: true, apply: {
                    update { current in
                        current.usernames.removeAll(where: { $0 == name })
                    }
                })
            ])
        })
    }
    usernameRows.append(.link("larpAddUser", .symbol("plus.circle.fill", .green), e.s("Ayu.ProfileExtras.AddUsername")) {
        e.prompt(text: e.s("Ayu.ProfileExtras.AddUsernamePrompt"), value: "", placeholder: "username", characterLimit: 60) { value in
            guard let name = AyuGramProfileEntry.normalizeUsername(value) else {
                ayuLarpAlert(e, "Ayu.ProfileExtras.Error.BadUsername")
                return
            }
            if (AyuGramLarp.entry(rawId: rawId)?.usernames.count ?? 0) >= AyuGramLarp.maximumUsernames {
                ayuLarpAlert(e, "Ayu.Larp.UsernameLimit")
                return
            }
            update { current in
                if !current.usernames.contains(name) {
                    current.usernames.append(name)
                }
            }
        }
    })

    // The gifts.
    var nftRows: [AyuSettingsRow] = []
    for nft in entry.orderedNfts {
        let isStatus = nft.slug != nil && entry.statusSlug?.lowercased() == nft.slug?.lowercased()
        var labels: [String] = []
        if nft.pinned {
            labels.append(e.s("Ayu.ProfileExtras.Pinned"))
        }
        if isStatus {
            labels.append(e.s("Ayu.ProfileExtras.Status"))
        }
        nftRows.append(.link("larpNft_" + nft.key, .symbol("gift.fill", .purple), nft.title, label: labels.joined(separator: ", ")) {
            var actions: [AyuMenuAction] = []
            actions.append(AyuMenuAction(e.s(nft.pinned ? "Ayu.ProfileExtras.Unpin" : "Ayu.ProfileExtras.Pin"), symbol: nft.pinned ? "pin.slash" : "pin", apply: {
                let pinnedCount = AyuGramLarp.entry(rawId: rawId)?.nfts.filter({ $0.pinned }).count ?? 0
                if !nft.pinned && pinnedCount >= AyuGramLarp.maximumPinned {
                    ayuLarpAlert(e, "Ayu.ProfileExtras.Error.PinLimit")
                    return
                }
                update { current in
                    for index in current.nfts.indices where current.nfts[index].key == nft.key {
                        current.nfts[index].pinned = !current.nfts[index].pinned
                    }
                }
            }))
            if let slug = nft.slug {
                actions.append(AyuMenuAction(e.s(isStatus ? "Ayu.ProfileExtras.RemoveStatus" : "Ayu.ProfileExtras.SetStatus"), symbol: "star.circle", apply: {
                    update { current in
                        current.statusSlug = isStatus ? nil : slug
                    }
                }))
            }
            actions.append(AyuMenuAction(e.s("Ayu.ProfileExtras.Delete"), symbol: "trash", destructive: true, apply: {
                update { current in
                    if isStatus {
                        current.statusSlug = nil
                    }
                    current.nfts.removeAll(where: { $0.key == nft.key })
                }
            }))
            ayuPresentActions(presentationData: e.presentationData, present: { e.present($0) }, actions: actions)
        })
    }
    nftRows.append(.link("larpAddNft", .symbol("plus.circle.fill", .green), e.s("Ayu.ProfileExtras.AddNft")) {
        e.prompt(text: e.s("Ayu.ProfileExtras.AddNftPrompt"), value: "", placeholder: "PlushPepe-1", characterLimit: 120) { value in
            guard let slug = AyuGramProfileNft.parseSlug(value) else {
                ayuLarpAlert(e, "Ayu.ProfileExtras.Error.NftNotFound")
                return
            }
            let current = AyuGramLarp.entry(rawId: rawId) ?? AyuGramLarp.emptyEntry(rawId: rawId)
            if current.nfts.contains(where: { $0.slug?.lowercased() == slug.lowercased() }) {
                ayuLarpAlert(e, "Ayu.ProfileExtras.Error.NftExists")
                return
            }
            if current.nfts.count >= AyuGramLarp.maximumNfts {
                ayuLarpAlert(e, "Ayu.Larp.NftLimit")
                return
            }
            // The gift is looked up first: a link to nothing is not added.
            let _ = (e.context.engine.payments.getUniqueStarGift(slug: slug)
            |> deliverOnMainQueue).startStandalone(next: { gift in
                update { latest in
                    if !latest.nfts.contains(where: { $0.slug?.lowercased() == gift.slug.lowercased() }) {
                        latest.nfts.append(AyuGramProfileNft(slug: gift.slug, pinned: false))
                    }
                }
            }, error: { _ in
                ayuLarpAlert(e, "Ayu.ProfileExtras.Error.NftNotFound")
            })
        }
    })

    // The background: a photo or video behind the header (Profile v2). The first tap opens the gallery; once there is one, the
    // row offers another or none.
    let background = AyuGramLarp.background(rawId: rawId)
    let backgroundRows: [AyuSettingsRow] = [
        .link("larpBackground", .symbol("photo.fill", .teal), e.s("Ayu.Larp.Background"), label: background.map { e.s($0.isVideo ? "Ayu.Larp.BackgroundVideo" : "Ayu.Larp.BackgroundPhoto") } ?? e.s("Ayu.Larp.None")) {
            let pick: () -> Void = {
                ayuLarpPickBackground(e, rawId: rawId, done: { success in
                    if success {
                        e.refresh()
                    } else {
                        ayuLarpAlert(e, "Ayu.Larp.BackgroundFailed")
                    }
                })
            }
            guard background != nil else {
                pick()
                return
            }
            ayuPresentActions(presentationData: e.presentationData, present: { e.present($0) }, actions: [
                AyuMenuAction(e.s("Ayu.Larp.BackgroundPick"), symbol: "photo.on.rectangle", apply: {
                    pick()
                }),
                AyuMenuAction(e.s("Ayu.Larp.BackgroundRemove"), symbol: "trash", destructive: true, apply: {
                    AyuGramLarp.clearBackground(rawId: rawId)
                    e.refresh()
                })
            ])
        }
    ]

    return AyuSettingsPage(sections: [
        AyuSettingsSection(e.s("Ayu.Larp.Number"), footer: e.s("Ayu.Larp.NumberFooter"), numberRows),
        AyuSettingsSection(e.s("Ayu.Larp.Usernames"), footer: e.s("Ayu.Larp.UsernamesFooter"), usernameRows),
        AyuSettingsSection(e.s("Ayu.Larp.Nfts"), footer: e.s("Ayu.Larp.NftsFooter"), nftRows),
        AyuSettingsSection(e.s("Ayu.Larp.Background"), footer: e.s("Ayu.Larp.BackgroundFooter"), backgroundRows),
        AyuSettingsSection(footer: e.s("Ayu.Larp.HideRealInfo"), [
            .toggle("larpHideReal", .symbol("eye.slash.fill", .gray), e.s("Ayu.ProfileExtras.HideReal"), value: entry.hideReal) { value in
                update { current in
                    current.hideReal = value
                }
            }
        ]),
        AyuSettingsSection([
            .link("larpDelete", .symbol("trash.fill", .red), e.s("Ayu.Larp.Delete")) {
                e.present(textAlertController(context: e.context, title: nil, text: e.s("Ayu.Larp.DeleteConfirm"), actions: [
                    TextAlertAction(type: .genericAction, title: e.presentationData.strings.Common_Cancel, action: {}),
                    TextAlertAction(type: .destructiveAction, title: e.s("Ayu.Larp.Delete"), action: {
                        AyuGramLarp.remove(rawId: rawId)
                        e.dismiss()
                    })
                ]))
            }
        ])
    ])
}

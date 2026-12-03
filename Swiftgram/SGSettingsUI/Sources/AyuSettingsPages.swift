import Foundation
import UIKit
import Display
import SwiftSignalKit
import Postbox
import TelegramCore
import AccountContext
import TelegramPresentationData
import TelegramUIPreferences
import PresentationDataUtils
import SettingsUI
import UndoUI
import SGSimpleSettings
import SGStrings

// The single AyuGram settings tree: one entry in the app's Settings, then a short list of pages. Each
// page is plain data (see AyuSettingsKit), so every setting looks and behaves the same everywhere.

private let settings = AyuGramSettings.shared

private func sg() -> SGSimpleSettings {
    return SGSimpleSettings.shared
}

private func iconSymbol(_ name: String, _ tint: AyuTint) -> AyuRowIcon {
    return .symbol(name, tint)
}

// MARK: - Home

public func ayuGramSettingsScreen(context: AccountContext) -> ViewController {
    return ayuSettingsController(context: context, title: "AyuGram", ayuHomePage)
}

/// The pages the search looks through, in the order they appear in the hub.
private func ayuSearchablePages(_ e: AyuSettingsEnvironment) -> [(key: String, title: String, build: (AyuSettingsEnvironment) -> AyuSettingsPage)] {
    return [
        ("ghost", e.s("Ayu.Ghost"), ayuGhostPage),
        ("protection", e.s("Ayu.Hub.Protection"), ayuProtectionPage),
        ("messages", e.s("Ayu.Hub.Messages"), ayuMessagesPage),
        ("contextMenu", e.s("Settings.ContextMenu"), ayuContextMenuPage),
        ("chatlist", e.s("Ayu.Hub.ChatList"), ayuChatListPage),
        ("profiles", e.s("Ayu.Hub.Profiles"), ayuProfilesPage),
        ("media", e.s("Ayu.Hub.Media"), ayuMediaPage),
        ("translation", e.s("Ayu.Hub.Translation"), ayuTranslationPage),
        ("appearance", e.s("Ayu.Hub.Appearance"), ayuAppearancePage),
        ("premium", e.s("Ayu.Hub.Premium"), ayuPremiumPage)
    ]
}

private func ayuHomePage(_ e: AyuSettingsEnvironment) -> AyuSettingsPage {
    let ghost = settings.snapshot.ghostMode
    // The header is only the brand.
    return AyuSettingsPage(hero: AyuSettingsHero(), sections: [
        AyuSettingsSection(e.s("Ayu.Hub.SectionPrivacy"), [
            .link("ghost", iconSymbol("eye.slash.fill", .purple), e.s("Ayu.Ghost"), subtitle: e.s("Ayu.Hub.GhostSub"), label: ghost ? e.s("Ayu.Hub.On") : "") {
                e.open(title: e.s("Ayu.Ghost"), ayuGhostPage)
            },
            .link("history", iconSymbol("clock.arrow.circlepath", .teal), e.s("Ayu.Hub.SavedMessages"), subtitle: e.s("Ayu.Hub.SavedMessagesSub")) {
                e.push(ayuGramHistoryController(context: e.context))
            },
            .link("protection", iconSymbol("lock.shield.fill", .red), e.s("Ayu.Hub.Protection"), subtitle: e.s("Ayu.Hub.ProtectionSub")) {
                e.open(title: e.s("Ayu.Hub.Protection"), ayuProtectionPage)
            }
        ]),
        AyuSettingsSection(e.s("Ayu.Hub.SectionChats"), [
            .link("messages", iconSymbol("bubble.left.and.bubble.right.fill", .blue), e.s("Ayu.Hub.Messages"), subtitle: e.s("Ayu.Hub.MessagesSub")) {
                e.open(title: e.s("Ayu.Hub.Messages"), ayuMessagesPage)
            },
            .link("chatlist", iconSymbol("list.bullet.rectangle.fill", .indigo), e.s("Ayu.Hub.ChatList"), subtitle: e.s("Ayu.Hub.ChatListSub")) {
                e.open(title: e.s("Ayu.Hub.ChatList"), ayuChatListPage)
            },
            .link("profiles", iconSymbol("person.text.rectangle.fill", .green), e.s("Ayu.Hub.Profiles"), subtitle: e.s("Ayu.Hub.ProfilesSub")) {
                e.open(title: e.s("Ayu.Hub.Profiles"), ayuProfilesPage)
            },
            .link("media", iconSymbol("photo.on.rectangle.angled", .orange), e.s("Ayu.Hub.Media"), subtitle: e.s("Ayu.Hub.MediaSub")) {
                e.open(title: e.s("Ayu.Hub.Media"), ayuMediaPage)
            },
            .link("translation", iconSymbol("translate", .teal), e.s("Ayu.Hub.Translation"), subtitle: e.s("Ayu.Hub.TranslationSub")) {
                e.open(title: e.s("Ayu.Hub.Translation"), ayuTranslationPage)
            },
            .link("appearance", iconSymbol("paintbrush.fill", .pink), e.s("Ayu.Hub.Appearance"), subtitle: e.s("Ayu.Hub.AppearanceSub")) {
                e.open(title: e.s("Ayu.Hub.Appearance"), ayuAppearancePage)
            }
        ]),
        AyuSettingsSection(e.s("Ayu.Hub.SectionExtras"), [
            .link("plugins", iconSymbol("puzzlepiece.extension.fill", .green), e.s("Ayu.Plugins.Title"), subtitle: e.s("Ayu.Hub.PluginsSub"), label: ayuEnabledPluginCount().map { "\($0)" } ?? "") {
                e.push(ayuGramPluginsController(context: e.context))
            },
            .link("catalog", iconSymbol("shippingbox.fill", .teal), e.s("Ayu.Catalog.Title"), subtitle: e.s("Ayu.Hub.CatalogSub")) {
                e.open(title: e.s("Ayu.Catalog.Title"), ayuPluginCatalogPage)
            },
            .link("messageFilter", iconSymbol("line.3.horizontal.decrease.circle.fill", .indigo), e.s("MessageFilter.Title"), subtitle: e.s("Ayu.Hub.FilterSub")) {
                e.push(sgMessageFilterController(presentationData: e.presentationData))
            },
            .link("premium", iconSymbol("star.fill", .orange), e.s("Ayu.Hub.Premium"), subtitle: e.s("Ayu.Hub.PremiumSub")) {
                e.open(title: e.s("Ayu.Hub.Premium"), ayuPremiumPage)
            }
        ]),
        AyuSettingsSection(e.s("Ayu.Hub.SectionData"), [
            .link("accounts", iconSymbol("person.2.fill", .blue), e.s("Ayu.Hub.Accounts"), subtitle: e.s("Ayu.Hub.AccountsSub")) {
                e.push(sgSessionBackupManagerController(context: e.context, presentationData: e.presentationData))
            },
            .link("importChat", iconSymbol("square.and.arrow.down.fill", .teal), e.s("Ayu.ImportChat"), subtitle: e.s("Ayu.Hub.ImportSub")) {
                ayuGramImportChat(context: e.context)
            }
        ])
    ], search: {
        e.push(ayuSearchController(context: e.context))
    })
}

/// How many plugins are switched on, or nil when there are none.
private func ayuEnabledPluginCount() -> Int? {
    let count = AyuGramPluginManager.shared.plugins.filter { $0.enabled }.count
    return count > 0 ? count : nil
}

// MARK: - Search

/// A page with a text field on top and, below it, the real settings that match: toggles and links that work in place.
private func ayuSearchController(context: AccountContext) -> ViewController {
    var query = ""
    let locale = context.sharedContext.currentPresentationData.with { $0 }.strings.baseLanguageCode
    return ayuSettingsController(context: context, title: i18n("Ayu.Search.Title", locale)) { e in
        let words = ayuFolded(query).split(separator: " ").map(String.init)
        var sections: [AyuSettingsSection] = [
            AyuSettingsSection([
                .field("query", text: query, placeholder: e.s("Ayu.Search.Placeholder")) { value in
                    query = value
                    e.refresh()
                }
            ])
        ]
        if words.isEmpty {
            sections.append(AyuSettingsSection([.placeholder("hint", symbol: "magnifyingglass", spinning: false, e.s("Ayu.Search.HintTitle"), subtitle: e.s("Ayu.Search.Hint"))]))
            return AyuSettingsPage(sections: sections, animates: false, focusesField: true)
        }
        var found = false
        for page in ayuSearchablePages(e) {
            for section in page.build(e).sections {
                let rows = section.rows.filter { row in
                    var parts = [row.title, page.title, section.header ?? ""]
                    switch row.content {
                    case let .toggle(_, _, subtitle):
                        parts.append(subtitle ?? "")
                    case let .link(label, subtitle, _, _):
                        parts.append(subtitle ?? "")
                        parts.append(label)
                    case .slider, .placeholder, .field:
                        break
                    }
                    let text = ayuFolded(parts.joined(separator: " "))
                    return words.allSatisfy { text.contains($0) }
                }
                if rows.isEmpty {
                    continue
                }
                found = true
                let header = [page.title, section.header].compactMap { $0 }.filter { !$0.isEmpty }.reduce(into: [String]()) { result, value in
                    if result.last != value {
                        result.append(value)
                    }
                }.joined(separator: " · ")
                sections.append(AyuSettingsSection(header, rows.map { row in
                    var row = row
                    row.id = page.key + "." + row.id
                    return row
                }))
            }
        }
        if !found {
            sections.append(AyuSettingsSection([.placeholder("empty", symbol: "magnifyingglass", spinning: false, e.s("Ayu.Search.NothingTitle"), subtitle: e.s("Ayu.Search.Nothing"))]))
        }
        return AyuSettingsPage(sections: sections, animates: false, focusesField: query.isEmpty)
    }
}

private func ayuFolded(_ text: String) -> String {
    return text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).trimmingCharacters(in: .whitespaces)
}

// MARK: - Ghost mode

private func ayuGhostPage(_ e: AyuSettingsEnvironment) -> AyuSettingsPage {
    let privacy = settings.snapshot
    let extra = settings.extra
    let ghost = privacy.ghostMode
    let silentLabels = ["Ayu.SilentNever", "Ayu.SilentInGhost", "Ayu.SilentAlways"]

    func hide(_ id: String, _ symbol: String, _ tint: AyuTint, _ key: String, _ sub: String, value: Bool, set: @escaping (inout AyuGramPrivacySettings, Bool) -> Void) -> AyuSettingsRow {
        return .toggle(id, iconSymbol(symbol, tint), e.s(key), subtitle: e.s(sub), value: value, enabled: !ghost) { value in
            settings.update { set(&$0, value) }
        }
    }

    return AyuSettingsPage(sections: [
        AyuSettingsSection(footer: e.s("Ayu.GhostFooter"), [
            .toggle("ghost", iconSymbol("eye.slash.fill", .purple), e.s("Ayu.Ghost"), subtitle: e.s("Ayu.GhostSubtitle"), value: ghost) { value in
                settings.update { $0.ghostMode = value }
            }
        ]),
        AyuSettingsSection(e.s("Ayu.HideSection"), [
            hide("read", "checkmark.circle.fill", .blue, "Ayu.HideRead", "Ayu.Sub.HideRead", value: privacy.suppressRead) { $0.antiRead = $1 },
            hide("online", "wifi.slash", .green, "Ayu.HideOnline", "Ayu.Sub.HideOnline", value: privacy.suppressOnline) { $0.antiOnline = $1 },
            hide("typing", "keyboard", .teal, "Ayu.HideTyping", "Ayu.Sub.HideTyping", value: privacy.suppressTyping) { $0.antiTyping = $1 },
            hide("recording", "mic.slash.fill", .red, "Ayu.HideRecording", "Ayu.Sub.HideRecording", value: privacy.suppressRecording) { $0.antiRecording = $1 },
            hide("uploading", "icloud.and.arrow.up.fill", .indigo, "Ayu.HideUploading", "Ayu.Sub.HideUploading", value: privacy.suppressUploading) { $0.antiUploading = $1 },
            hide("stories", "camera.circle.fill", .pink, "Ayu.HideStories", "Ayu.Sub.HideStories", value: privacy.suppressStoryViews) { $0.storyPrivacy = $1 }
        ]),
        AyuSettingsSection(e.s("Ayu.BehaviorSection"), [
            .toggle("offline", iconSymbol("moon.fill", .indigo), e.s("Ayu.OfflineAfterSending"), subtitle: e.s("Ayu.OfflineAfterSendingInfo"), value: extra.offlineAfterSending) { value in
                settings.updateExtra { $0.offlineAfterSending = value }
            },
            .toggle("readOnSend", iconSymbol("arrowshape.turn.up.left.fill", .blue), e.s("Ayu.ReadOnSend"), subtitle: e.s("Ayu.ReadOnSendInfo"), value: extra.readOnSend) { value in
                settings.updateExtra { $0.readOnSend = value }
            },
            .toggle("schedule", iconSymbol("clock.badge.checkmark.fill", .teal), e.s("Ayu.ScheduleInGhost"), subtitle: e.s("Ayu.ScheduleInGhostInfo"), value: extra.scheduleInGhost) { value in
                settings.updateExtra { $0.scheduleInGhost = value }
            },
            .link("silent", iconSymbol("bell.slash.fill", .gray), e.s("Ayu.SilentSending"), subtitle: e.s("Ayu.Sub.Silent"), label: e.s(silentLabels[Int(max(0, min(2, extra.silentSending)))])) {
                e.choose(options: silentLabels.enumerated().map { index, key in
                    (title: e.s(key), selected: Int32(index) == extra.silentSending, apply: { settings.updateExtra { $0.silentSending = Int32(index) } })
                }, symbols: ["bell.fill", "eye.slash.fill", "bell.slash.fill"])
            },
            .toggle("quickToggle", iconSymbol("hand.tap.fill", .orange), e.s("Ayu.QuickToggle"), subtitle: e.s("Ayu.Sub.QuickToggle"), value: extra.ghostQuickToggle) { value in
                settings.updateExtra { $0.ghostQuickToggle = value }
            }
        ])
    ])
}

// MARK: - Protection

private func ayuProtectionPage(_ e: AyuSettingsEnvironment) -> AyuSettingsPage {
    let extra = settings.extra
    let vulnerable = AyuGramLinkSafety.isVulnerableSystem
    return AyuSettingsPage(sections: [
        AyuSettingsSection(e.s("Ayu.ContentSection"), footer: e.s("Ayu.ContentFooter"), [
            .toggle("protection", iconSymbol("lock.open.fill", .orange), e.s("Ayu.IgnoreProtection"), subtitle: e.s("Ayu.IgnoreProtectionInfo"), value: extra.ignoreCopyProtection) { value in
                settings.updateExtra { $0.ignoreCopyProtection = value }
            },
            .toggle("screenshots", iconSymbol("camera.fill", .gray), e.s("Ayu.AllowScreenshots"), subtitle: e.s("Ayu.AllowScreenshotsInfo"), value: extra.allowScreenshots) { value in
                settings.updateExtra { $0.allowScreenshots = value }
            }
        ]),
        AyuSettingsSection(e.s("Ayu.Hub.Links"), [
            .toggle("scriptGuard", iconSymbol(vulnerable ? "exclamationmark.triangle.fill" : "checkmark.shield.fill", vulnerable ? .red : .green), e.s("Ayu.Guard.Script"),
                    subtitle: i18n(vulnerable ? "Ayu.Guard.ScriptVulnerable" : "Ayu.Guard.ScriptSafe", e.locale, AyuGramLinkSafety.systemVersionText), value: AyuGramLinkSafety.scriptGuard) { AyuGramLinkSafety.scriptGuard = $0 },
            .toggle("linkWarning", iconSymbol("link", .blue), e.s("Ayu.DisableLinkWarning"), subtitle: e.s("Ayu.Sub.LinkWarning"), value: extra.disableLinkWarning) { value in
                settings.updateExtra { $0.disableLinkWarning = value }
            }
        ]),
        AyuSettingsSection(e.s("Ayu.Sec.Confirm"), [
            .toggle("confirmStickers", iconSymbol("face.smiling.inverse", .pink), e.s("Ayu.ConfirmStickers"), subtitle: e.s("Ayu.Sub.ConfirmStickers"), value: extra.confirmStickers) { value in
                settings.updateExtra { $0.confirmStickers = value }
            },
            .toggle("confirmGifs", iconSymbol("play.rectangle.fill", .purple), e.s("Ayu.ConfirmGifs"), subtitle: e.s("Ayu.Sub.ConfirmGifs"), value: extra.confirmGifs) { value in
                settings.updateExtra { $0.confirmGifs = value }
            },
            .toggle("confirmRead", iconSymbol("checkmark.bubble.fill", .blue), e.s("Ayu.ConfirmReadReceipt"), subtitle: e.s("Ayu.Sub.ConfirmRead"), value: extra.confirmReadReceipt) { value in
                settings.updateExtra { $0.confirmReadReceipt = value }
            }
        ])
    ])
}

// MARK: - Messages

private func ayuMessagesPage(_ e: AyuSettingsEnvironment) -> AyuSettingsPage {
    let extra = settings.extra
    let pinned = sg().pinnedMessageNotifications
    let mentions = sg().mentionsAndRepliesNotifications
    return AyuSettingsPage(sections: [
        AyuSettingsSection(e.s("Ayu.Sec.Input"), [
            .toggle("returnKey", iconSymbol("return.left", .blue), e.s("Settings.SendWithReturnKey"), subtitle: e.s("Ayu.Sub.ReturnKey"), value: sg().sendWithReturnKey) { sg().sendWithReturnKey = $0 },
            .toggle("doubleTap", iconSymbol("hand.tap.fill", .indigo), e.s("Settings.messageDoubleTapActionOutgoingEdit"), subtitle: e.s("Ayu.Sub.DoubleTapEdit"), value: sg().messageDoubleTapActionOutgoing == SGSimpleSettings.MessageDoubleTapAction.edit.rawValue) { value in
                sg().messageDoubleTapActionOutgoing = value ? SGSimpleSettings.MessageDoubleTapAction.edit.rawValue : SGSimpleSettings.MessageDoubleTapAction.default.rawValue
            },
            .toggle("toolbar", iconSymbol("textformat", .teal), e.s("InputToolbar.Title"), subtitle: e.s("Ayu.Sub.Toolbar"), value: sg().inputToolbar) { sg().inputToolbar = $0 }
        ]),
        AyuSettingsSection(e.s("Ayu.Sec.Display"), [
            .toggle("seconds", iconSymbol("clock.fill", .teal), e.s("Settings.secondsInMessages"), subtitle: e.s("Ayu.Sub.Seconds"), value: sg().secondsInMessages) { sg().secondsInMessages = $0 },
            .toggle("hideReactions", iconSymbol("face.smiling", .gray), e.s("Settings.HideReactions"), subtitle: e.s("Ayu.Sub.HideReactions"), value: sg().hideReactions) { sg().hideReactions = $0 },
            .toggle("wideChannel", iconSymbol("rectangle.expand.vertical", .orange), e.s("Settings.wideChannelPosts"), subtitle: e.s("Ayu.Sub.WideChannel"), value: sg().wideChannelPosts) { sg().wideChannelPosts = $0 },
            .toggle("dimDeleted", iconSymbol("circle.lefthalf.filled", .red), e.s("Ayu.DimDeleted"), subtitle: e.s("Ayu.Sub.DimDeleted"), value: extra.dimDeletedMessages) { value in
                settings.updateExtra { $0.dimDeletedMessages = value }
            },
            .toggle("ads", iconSymbol("megaphone.fill", .orange), e.s("Ayu.DisableAds"), subtitle: e.s("Ayu.Sub.Ads"), value: extra.disableAds) { value in
                settings.updateExtra { $0.disableAds = value }
            },
            .toggle("greeting", iconSymbol("hand.wave.fill", .green), e.s("Ayu.DisableGreeting"), subtitle: e.s("Ayu.Sub.Greeting"), value: extra.disableGreetingSticker) { value in
                settings.updateExtra { $0.disableGreetingSticker = value }
            }
        ]),
        AyuSettingsSection(e.s("Ayu.Sec.MessageMenu"), [
            .toggle("repeat", iconSymbol("arrow.2.squarepath", .indigo), e.s("Ayu.RepeatMessage"), subtitle: e.s("Ayu.Sub.Repeat"), value: extra.repeatMessage) { value in
                settings.updateExtra { $0.repeatMessage = value }
            },
            .link("contextMenu", iconSymbol("ellipsis.circle.fill", .blue), e.s("Settings.ContextMenu"), subtitle: e.s("Ayu.Sub.ContextMenu")) {
                e.open(title: e.s("Settings.ContextMenu"), ayuContextMenuPage)
            }
        ]),
        AyuSettingsSection(e.s("Ayu.Sec.Notifications"), footer: e.s("Ayu.BackgroundMode.Notice"), [
            .link("background", iconSymbol("moon.zzz.fill", .indigo), e.s("Ayu.BackgroundMode"), subtitle: e.s("Ayu.Sub.Background"), label: e.s(AyuGramBackgroundMode.current.titleKey)) {
                let modes = AyuGramBackgroundMode.allCases
                e.choose(options: modes.map { mode in
                    (title: e.s(mode.titleKey), selected: mode == AyuGramBackgroundMode.current, apply: {
                        AyuGramBackgroundMode.current = mode
                        e.refresh()
                    })
                }, symbols: modes.map { mode in
                    switch mode {
                    case .audio:
                        return "waveform"
                    case .location:
                        return "location.fill"
                    case .audioAndLocation:
                        return "dot.radiowaves.left.and.right"
                    case .off:
                        return "moon.zzz.fill"
                    }
                })
            },
            .link("pinnedNotifications", iconSymbol("pin.fill", .orange), e.s("Notifications.PinnedMessages.Title"), subtitle: e.s("Ayu.Sub.Pinned"), label: e.s("Notifications.PinnedMessages.value.\(pinned)")) {
                e.choose(options: SGSimpleSettings.PinnedMessageNotificationsSettings.allCases.map { value in
                    (title: e.s("Notifications.PinnedMessages.value.\(value.rawValue)"), selected: pinned == value.rawValue, apply: {
                        sg().pinnedMessageNotifications = value.rawValue
                        sg().synchronizeShared()
                        e.refresh()
                    })
                }, symbols: SGSimpleSettings.PinnedMessageNotificationsSettings.allCases.map { value in
                    switch value {
                    case .default:
                        return "bell.fill"
                    case .silenced:
                        return "bell.slash"
                    case .disabled:
                        return "bell.slash.fill"
                    }
                })
            },
            .link("mentionNotifications", iconSymbol("at", .indigo), e.s("Notifications.MentionsAndReplies.Title"), subtitle: e.s("Ayu.Sub.Mentions"), label: e.s("Notifications.MentionsAndReplies.value.\(mentions)")) {
                e.choose(options: SGSimpleSettings.MentionsAndRepliesNotificationsSettings.allCases.map { value in
                    (title: e.s("Notifications.MentionsAndReplies.value.\(value.rawValue)"), selected: mentions == value.rawValue, apply: {
                        sg().mentionsAndRepliesNotifications = value.rawValue
                        sg().synchronizeShared()
                        e.refresh()
                    })
                }, symbols: SGSimpleSettings.MentionsAndRepliesNotificationsSettings.allCases.map { value in
                    switch value {
                    case .default:
                        return "at"
                    case .silenced:
                        return "bell.slash"
                    case .disabled:
                        return "bell.slash.fill"
                    }
                })
            }
        ])
    ])
}

private func ayuContextMenuPage(_ e: AyuSettingsEnvironment) -> AyuSettingsPage {
    let strings = e.presentationData.strings
    func row(_ id: String, _ symbol: String, _ tint: AyuTint, _ title: String, _ get: @escaping () -> Bool, _ set: @escaping (Bool) -> Void) -> AyuSettingsRow {
        return .toggle(id, iconSymbol(symbol, tint), title, value: get(), set: set)
    }
    return AyuSettingsPage(sections: [
        AyuSettingsSection(footer: e.s("Settings.ContextMenu.Notice"), [
            row("cloud", "cloud.fill", .blue, e.s("ContextMenu.SaveToCloud"), { sg().contextShowSaveToCloud }, { sg().contextShowSaveToCloud = $0 }),
            row("fromUser", "person.fill", .indigo, e.s("ContextMenu.SelectFromUser"), { sg().contextShowSelectFromUser }, { sg().contextShowSelectFromUser = $0 }),
            row("restrict", "hand.raised.fill", .red, strings.Conversation_ContextMenuBan, { sg().contextShowRestrict }, { sg().contextShowRestrict = $0 }),
            row("report", "exclamationmark.bubble.fill", .orange, strings.Conversation_ContextMenuReport, { sg().contextShowReport }, { sg().contextShowReport = $0 }),
            row("reply", "arrowshape.turn.up.left.fill", .blue, strings.Conversation_ContextMenuReply, { sg().contextShowReply }, { sg().contextShowReply = $0 }),
            row("pin", "pin.fill", .orange, strings.Conversation_Pin, { sg().contextShowPin }, { sg().contextShowPin = $0 }),
            row("saveMedia", "arrow.down.circle.fill", .green, strings.Conversation_SaveToFiles, { sg().contextShowSaveMedia }, { sg().contextShowSaveMedia = $0 }),
            row("thread", "bubble.left.and.bubble.right.fill", .teal, strings.Conversation_ContextViewThread, { sg().contextShowMessageReplies }, { sg().contextShowMessageReplies = $0 })
        ])
    ])
}

// MARK: - Chat list, folders and stories

private func ayuChatListPage(_ e: AyuSettingsEnvironment) -> AyuSettingsPage {
    let strings = e.presentationData.strings
    let context = e.context
    let hideTabBar = sg().hideTabBar
    let tabsEnabled = !hideTabBar
    return AyuSettingsPage(sections: [
        AyuSettingsSection(e.s("Settings.Tabs.Header"), [
            .toggle("hideTabBar", iconSymbol("rectangle.bottomthird.inset.filled", .gray), e.s("Settings.Tabs.HideTabBar"), subtitle: e.s("Ayu.Sub.HideTabBar"), value: hideTabBar) { value in
                sg().hideTabBar = value
                e.askRestart()
            },
            .toggle("contactsTab", iconSymbol("person.crop.circle.fill", .blue), e.s("Settings.Tabs.ShowContacts"), subtitle: e.s("Ayu.Sub.ContactsTab"), value: e.callListSettings.showContactsTab, enabled: tabsEnabled) { value in
                let _ = updateCallListSettingsInteractively(accountManager: context.sharedContext.accountManager, { $0.withUpdatedShowContactsTab(value) }).start()
            },
            .toggle("callsTab", iconSymbol("phone.fill", .green), strings.CallSettings_TabIcon, subtitle: e.s("Ayu.Sub.CallsTab"), value: e.callListSettings.showTab, enabled: tabsEnabled) { value in
                let _ = updateCallListSettingsInteractively(accountManager: context.sharedContext.accountManager, { $0.withUpdatedShowTab(value) }).start()
            },
            .toggle("tabNames", iconSymbol("textformat", .indigo), e.s("Settings.Tabs.ShowNames"), subtitle: e.s("Ayu.Sub.TabNames"), value: sg().showTabNames, enabled: tabsEnabled) { value in
                sg().showTabNames = value
                e.askRestart()
            },
            .toggle("tabSearch", iconSymbol("magnifyingglass", .teal), e.s("Settings.Tabs.SearchButton"), subtitle: e.s("Ayu.Sub.TabSearch"), value: sg().tabBarSearchEnabled, enabled: tabsEnabled) { sg().tabBarSearchEnabled = $0 }
        ]),
        AyuSettingsSection(strings.Settings_ChatFolders, [
            .toggle("foldersBottom", iconSymbol("folder.fill", .orange), e.s("Settings.Folders.BottomTab"), subtitle: e.s("Ayu.Sub.FoldersBottom"), value: e.experimentalUISettings.foldersTabAtBottom) { value in
                let _ = updateExperimentalUISettingsInteractively(accountManager: context.sharedContext.accountManager, { settings in
                    var settings = settings
                    settings.foldersTabAtBottom = value
                    return settings
                }).start()
            },
            .toggle("allChatsHidden", iconSymbol("tray.fill", .gray), i18n("Settings.Folders.AllChatsHidden", e.locale, strings.ChatList_Tabs_AllChats), subtitle: e.s("Ayu.Sub.AllChatsHidden"), value: sg().allChatsHidden) { value in
                sg().allChatsHidden = value
                e.askRestart()
            },
            .toggle("compactFolders", iconSymbol("arrow.down.right.and.arrow.up.left", .purple), e.s("Settings.Folders.CompactNames"), subtitle: e.s("Ayu.Sub.CompactFolders"), value: sg().compactFolderNames) { value in
                sg().compactFolderNames = value
                e.askRestart()
            },
            .toggle("rememberFolder", iconSymbol("clock.arrow.circlepath", .blue), e.s("Settings.Folders.RememberLast"), subtitle: e.s("Ayu.Sub.RememberFolder"), value: sg().rememberLastFolder) { sg().rememberLastFolder = $0 }
        ]),
        AyuSettingsSection(e.s("Settings.ChatList.Header"), [
            .toggle("compactList", iconSymbol("list.bullet.rectangle.fill", .indigo), e.s("Settings.CompactChatList"), subtitle: e.s("Ayu.Sub.CompactList"), value: sg().compactChatList) { value in
                sg().compactChatList = value
                e.askRestart()
            },
            .toggle("compactPreview", iconSymbol("text.alignleft", .teal), e.s("Settings.CompactMessagePreview"), subtitle: e.s("Ayu.Sub.CompactPreview"), value: sg().chatListLines != SGSimpleSettings.ChatListLines.three.rawValue) { value in
                sg().chatListLines = value ? SGSimpleSettings.ChatListLines.one.rawValue : SGSimpleSettings.ChatListLines.three.rawValue
                e.askRestart()
            },
            .toggle("swipeOptions", iconSymbol("arrow.left.arrow.right", .blue), e.s("Settings.ChatSwipeOptions"), subtitle: e.s("Ayu.Sub.SwipeOptions"), value: !sg().disableChatSwipeOptions) { value in
                sg().disableChatSwipeOptions = !value
                e.askRestart()
            },
            .toggle("swipeDelete", iconSymbol("trash.fill", .red), e.s("Settings.DeleteChatSwipeOption"), subtitle: e.s("Ayu.Sub.SwipeDelete"), value: !sg().disableDeleteChatSwipeOption, enabled: !sg().disableChatSwipeOptions) { value in
                sg().disableDeleteChatSwipeOption = !value
                e.askRestart()
            }
        ]),
        AyuSettingsSection(strings.AutoDownloadSettings_Stories, [
            .toggle("hideStoriesRow", iconSymbol("eye.slash.fill", .purple), e.s("Settings.Stories.Hide"), subtitle: e.s("Ayu.Sub.HideStoriesRow"), value: sg().hideStories) { sg().hideStories = $0 },
            .toggle("warnStories", iconSymbol("exclamationmark.triangle.fill", .orange), e.s("Settings.Stories.WarnBeforeView"), subtitle: e.s("Ayu.Sub.WarnStories"), value: sg().warnOnStoriesOpen) { sg().warnOnStoriesOpen = $0 },
            .toggle("swipeStory", iconSymbol("hand.draw.fill", .pink), e.s("Settings.Stories.DisableSwipeToRecord"), subtitle: e.s("Ayu.Sub.SwipeStory"), value: sg().disableSwipeToRecordStory) { sg().disableSwipeToRecordStory = $0 }
        ])
    ])
}

// MARK: - Profiles

private func ayuProfilesPage(_ e: AyuSettingsEnvironment) -> AyuSettingsPage {
    return AyuSettingsPage(sections: [
        AyuSettingsSection(e.s("Ayu.Sec.InProfile"), [
            .toggle("profileId", iconSymbol("number", .indigo), e.s("Settings.ShowProfileID"), subtitle: e.s("Ayu.Sub.ProfileId"), value: sg().showProfileId) { sg().showProfileId = $0 },
            .toggle("dc", iconSymbol("server.rack", .teal), e.s("Settings.ShowDC"), subtitle: e.s("Ayu.Sub.DC"), value: sg().showDC) { sg().showDC = $0 },
            .toggle("regDate", iconSymbol("calendar", .green), e.s("Settings.ShowRegDate"), subtitle: e.s("Ayu.Sub.RegDate"), value: sg().showRegDate) { sg().showRegDate = $0 },
            .toggle("created", iconSymbol("calendar.badge.clock", .orange), e.s("Settings.ShowCreationDate"), subtitle: e.s("Ayu.Sub.CreationDate"), value: sg().showCreationDate) { sg().showCreationDate = $0 }
        ]),
        AyuSettingsSection(e.s("Ayu.Sec.Phone"), footer: e.s("Settings.HidePhoneInSettingsUI.Notice"), [
            .toggle("hidePhone", iconSymbol("phone.down.fill", .gray), e.s("Settings.HidePhoneInSettingsUI"), subtitle: e.s("Ayu.Sub.HidePhone"), value: sg().hidePhoneInSettings) { value in
                sg().hidePhoneInSettings = value
                e.askRestart()
            }
        ])
    ])
}

// MARK: - Media

private func ayuMediaPage(_ e: AyuSettingsEnvironment) -> AyuSettingsPage {
    let strings = e.presentationData.strings
    return AyuSettingsPage(sections: [
        AyuSettingsSection(strings.PhotoEditor_QualityTool, [
            .slider("photoQuality", strings.PhotoEditor_QualityTool, value: sg().outgoingPhotoQuality) { sg().outgoingPhotoQuality = $0 },
            .toggle("largePhotos", iconSymbol("photo.fill", .orange), e.s("Settings.Photo.SendLarge"), subtitle: e.s("Ayu.Sub.LargePhotos"), value: sg().sendLargePhotos) { sg().sendLargePhotos = $0 }
        ]),
        AyuSettingsSection(strings.StickerPacksSettings_Title, [
            .slider("stickerSize", e.s("Settings.Stickers.Size"), value: sg().stickerSize) { sg().stickerSize = $0 },
            .toggle("stickerTime", iconSymbol("clock.fill", .teal), e.s("Settings.Stickers.Timestamp"), subtitle: e.s("Ayu.Sub.StickerTime"), value: sg().stickerTimestamp) { sg().stickerTimestamp = $0 }
        ]),
        AyuSettingsSection(e.s("Ayu.Hub.VideoCircles"), [
            .link("video", iconSymbol("video.fill", .orange), e.s("Ayu.Video.Title"), subtitle: e.s("Ayu.Sub.VideoSettings")) {
                e.push(ayuGramVideoSettingsController(context: e.context))
            },
            .toggle("rearCamera", iconSymbol("camera.rotate.fill", .indigo), e.s("Settings.VideoNotes.StartWithRearCam"), subtitle: e.s("Ayu.Sub.RearCam"), value: sg().startTelescopeWithRearCam) { sg().startTelescopeWithRearCam = $0 }
        ])
    ])
}

// MARK: - Translation and speech

private func ayuTranslationPage(_ e: AyuSettingsEnvironment) -> AyuSettingsPage {
    let strings = e.presentationData.strings
    return AyuSettingsPage(sections: [
        AyuSettingsSection(strings.Localization_TranslateMessages, footer: i18n("Common.NoTelegramPremiumNeeded", e.locale, strings.Settings_Premium), [
            .link("translateBackend", iconSymbol("character.bubble.fill", .blue), e.s("Settings.Translation.Backend"), subtitle: e.s("Ayu.Sub.TranslateBackend"), label: e.s("Settings.Translation.Backend.\(sg().translationBackend)")) {
                let backends = SGSimpleSettings.TranslationBackend.allCases.compactMap { value -> SGSimpleSettings.TranslationBackend? in
                    if value == .system, #unavailable(iOS 18.0) {
                        return nil
                    }
                    return value
                }
                e.choose(options: backends.map { value in
                    (title: e.s("Settings.Translation.Backend.\(value.rawValue)"), selected: sg().translationBackend == value.rawValue, apply: {
                        sg().translationBackend = value.rawValue
                        e.refresh()
                    })
                }, symbols: backends.map { value in
                    switch value {
                    case .default:
                        return "character.bubble"
                    case .gtranslate:
                        return "globe"
                    case .system:
                        return "iphone"
                    }
                })
            },
            .toggle("quickTranslate", iconSymbol("translate", .green), e.s("Settings.Translation.QuickTranslateButton"), subtitle: e.s("Ayu.Sub.QuickTranslate"), value: sg().quickTranslateButton) { sg().quickTranslateButton = $0 },
            .link("translateLanguages", iconSymbol("globe", .purple), strings.Localization_TranslateEntireChat) {
                e.push(e.context.sharedContext.makeLocalizationListController(context: e.context))
            }
        ]),
        AyuSettingsSection(e.s("Settings.Transcription.Header"), [
            .link("transcription", iconSymbol("waveform", .orange), e.s("Settings.Transcription.Backend"), subtitle: e.s("Ayu.Sub.Transcription"), label: e.s("Settings.Transcription.Backend.\(sg().transcriptionBackend)")) {
                e.choose(options: SGSimpleSettings.TranscriptionBackend.allCases.map { value in
                    (title: e.s("Settings.Transcription.Backend.\(value.rawValue)"), selected: sg().transcriptionBackend == value.rawValue, apply: {
                        sg().transcriptionBackend = value.rawValue
                        e.refresh()
                    })
                }, symbols: SGSimpleSettings.TranscriptionBackend.allCases.map { $0 == .apple ? "apple.logo" : "waveform" })
            }
        ])
    ])
}

// MARK: - Appearance

/// The badge drawn in the Dynamic Island: on or off, its style, and where exactly it sits. Changes reach the window at
/// once, so the badge can be adjusted while looking at it in a screenshot.
private func ayuAppBadgeSection(_ e: AyuSettingsEnvironment) -> AyuSettingsSection {
    let supported = e.context.sharedContext.mainWindow?.supportsAppBadge ?? false
    let active = AyuGramAppBadgeSettings.isEnabled && supported
    var rows: [AyuSettingsRow] = [
        .toggle("appBadge", iconSymbol("capsule.fill", .indigo), e.s("Ayu.AppBadge.Show"), subtitle: e.s("Ayu.Sub.BadgeShow"), value: active, enabled: supported) { value in
            AyuGramAppBadgeSettings.isEnabled = value
            e.refresh()
        }
    ]
    if supported {
        // The rows stay where they are and only dim while the badge is off, so switching it never slides them in and out.
        rows.append(.link("appBadgeStyle", iconSymbol("paintbrush.fill", .pink), e.s("Ayu.AppBadge.Style"), label: e.s(AyuGramAppBadgeSettings.style.titleKey), enabled: active) {
            e.chooseBadges(options: AyuGramAppBadgeSettings.Style.allCases.map { style in
                (title: e.s(style.titleKey), image: ayuGramAppBadgeImage(style: style, size: CGSize(width: 96, height: 34)), selected: AyuGramAppBadgeSettings.style == style, apply: {
                    AyuGramAppBadgeSettings.style = style
                    e.refresh()
                })
            })
        })
        rows.append(.slider("appBadgePosition", e.s("Ayu.AppBadge.Position"), value: AyuGramAppBadgeSettings.position, enabled: active) { AyuGramAppBadgeSettings.position = $0 })
        rows.append(.slider("appBadgeSize", e.s("Ayu.AppBadge.Size"), value: AyuGramAppBadgeSettings.size, enabled: active) { AyuGramAppBadgeSettings.size = $0 })
    }
    return AyuSettingsSection(e.s("Ayu.AppBadge.Header"), footer: e.s(supported ? "Ayu.AppBadge.Footer" : "Ayu.AppBadge.Unsupported"), rows)
}

private func ayuAppearancePage(_ e: AyuSettingsEnvironment) -> AyuSettingsPage {
    let extra = settings.extra
    let context = e.context
    return AyuSettingsPage(sections: [
        AyuSettingsSection([
            .link("appIcon", .logo, e.s("Ayu.Hub.AppIcon"), subtitle: e.s("Ayu.Sub.AppIcon")) {
                e.push(themeSettingsController(context: context, focusOnItemTag: .icon))
            },
            .link("theme", iconSymbol("paintpalette.fill", .pink), e.presentationData.strings.Appearance_Title, subtitle: e.s("Ayu.Sub.Theme")) {
                e.push(themeSettingsController(context: context))
            }
        ]),
        ayuAppBadgeSection(e),
        AyuSettingsSection(footer: e.s("Ayu.DisableLiquidGlassInfo") + (extra.disableLiquidGlass != AyuLegacyUI.isEnabled ? "\n" + e.s("Ayu.RestartPending") : ""), [
            .toggle("liquidGlass", iconSymbol("drop.fill", .teal), e.s("Ayu.DisableLiquidGlass"), value: extra.disableLiquidGlass) { value in
                settings.updateExtra { $0.disableLiquidGlass = value }
                if value != AyuLegacyUI.isEnabled {
                    e.askRestart()
                }
            }
        ])
    ])
}

// MARK: - AI assistant

func ayuAssistantPage(_ e: AyuSettingsEnvironment) -> AyuSettingsPage {
    let extra = settings.extra
    let config = AyuGramAssistantConfig.current
    return AyuSettingsPage(sections: [
        AyuSettingsSection(footer: e.s("Ayu.AIFooter") + "\n\n" + e.s("Ayu.Sub.AssistantWhere"), [
            .toggle("copilot", iconSymbol("wand.and.stars", .blue), e.s("Ayu.CopilotToggle"), subtitle: e.s("Ayu.Sub.Copilot"), value: extra.chatCopilot) { value in
                settings.updateExtra { $0.chatCopilot = value }
            }
        ]),
        AyuSettingsSection(e.s("Ayu.Hub.Provider"), [
            .link("provider", iconSymbol("server.rack", .teal), e.s("Ayu.AIProvider"), label: config.provider.title) {
                e.choose(options: AyuGramAssistantProvider.all.enumerated().map { index, provider in
                    (title: provider.title, selected: index == AyuGramAssistantConfig.providerIndex, apply: { AyuGramAssistantConfig.providerIndex = index })
                }, symbols: Array(repeating: "sparkles", count: AyuGramAssistantProvider.all.count))
            },
            .link("key", iconSymbol("key.fill", .orange), e.s("Ayu.AIKey"), label: config.provider.needsKey ? (config.key.isEmpty ? e.s("Ayu.AIKeyNone") : "••••") : "") {
                e.prompt(text: e.s("Ayu.AIKey") + " · " + config.provider.title, value: config.key, placeholder: config.provider.keyHint, characterLimit: 400) { value in
                    AyuGramAssistantConfig.setKey(value.trimmingCharacters(in: .whitespacesAndNewlines))
                }
            },
            .link("model", iconSymbol("cpu", .indigo), e.s("Ayu.AIModel"), label: config.model) {
                e.prompt(text: e.s("Ayu.AIModel") + " · " + config.provider.title, value: config.model, placeholder: config.provider.model, characterLimit: 200) { value in
                    AyuGramAssistantConfig.setModel(value.trimmingCharacters(in: .whitespacesAndNewlines))
                }
            }
        ]),
        AyuSettingsSection(e.s("Ayu.Hub.Personal"), footer: e.s("Ayu.AIStyleLearnInfo"), [
            .link("language", iconSymbol("globe", .green), e.s("Ayu.AILanguage"), label: AyuGramAssistantPreferences.language.isEmpty ? e.s("Ayu.AILanguageAuto") : AyuGramAssistantPreferences.language) {
                e.prompt(text: e.s("Ayu.AILanguageInfo"), value: AyuGramAssistantPreferences.language, placeholder: "English", characterLimit: 40) { AyuGramAssistantPreferences.language = $0 }
            },
            .link("persona", iconSymbol("person.fill", .purple), e.s("Ayu.AIPersona"), label: AyuGramAssistantPreferences.persona.isEmpty ? "" : "✓") {
                e.prompt(text: e.s("Ayu.AIPersonaInfo"), value: AyuGramAssistantPreferences.persona, placeholder: e.s("Ayu.AIPersonaHint"), characterLimit: 600) { AyuGramAssistantPreferences.persona = $0 }
            },
            .toggle("learnStyle", iconSymbol("text.bubble.fill", .orange), e.s("Ayu.AIStyleLearn"), value: AyuGramStyleLearning.enabled) { AyuGramStyleLearning.enabled = $0 },
            .link("style", iconSymbol("signature", .pink), e.s("Ayu.AIStyle"), label: AyuGramStyleLearning.notes.isEmpty ? "\(AyuGramStyleLearning.samples.count)" : "✓") {
                e.prompt(text: e.s("Ayu.AIStyleInfo"), value: AyuGramStyleLearning.notes, placeholder: e.s("Ayu.AIStyleHint"), characterLimit: 900) { value in
                    if value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        AyuGramStyleLearning.reset()
                    } else {
                        AyuGramStyleLearning.notes = value
                    }
                }
            }
        ]),
        AyuSettingsSection(e.s("Ayu.Hub.Search"), [
            .link("searchEngine", iconSymbol("magnifyingglass", .blue), e.s("Ayu.SearchEngine"), label: AyuGramSearchEngine.current.title) {
                e.choose(options: AyuGramSearchEngine.all.enumerated().map { index, engine in
                    (title: engine.title, selected: index == Int(settings.extra.searchEngine), apply: { settings.updateExtra { $0.searchEngine = Int32(index) } })
                }, symbols: Array(repeating: "magnifyingglass", count: AyuGramSearchEngine.all.count))
            }
        ])
    ])
}

// MARK: - Premium and balance

private func ayuPremiumPage(_ e: AyuSettingsEnvironment) -> AyuSettingsPage {
    let client = settings.client
    return AyuSettingsPage(sections: [
        AyuSettingsSection(footer: e.s("Ayu.Sub.PremiumFooter"), [
            .toggle("localPremium", iconSymbol("star.fill", .purple), e.s("Ayu.LocalPremium"), subtitle: e.s("Ayu.LocalPremiumInfo"), value: client.localPremium) { value in
                settings.updateClient { $0.localPremium = value }
            }
        ]),
        AyuSettingsSection(e.s("Ayu.Hub.Local"), [
            .link("larpStars", iconSymbol("star.circle.fill", .orange), e.s("Ayu.LarpStars"), subtitle: e.s("Ayu.Sub.LarpStars"), label: AyuGramLarpBalance.stars.map { "\($0)" } ?? e.s("Ayu.LarpOff")) {
                e.prompt(text: e.s("Ayu.LarpStarsInfo"), value: AyuGramLarpBalance.stars.map { "\($0)" } ?? "", placeholder: "1000000", characterLimit: 15) { value in
                    AyuGramLarpBalance.stars = AyuGramLarpBalance.parseStars(value)
                    NotificationCenter.default.post(name: AyuGramSettings.didChange, object: nil)
                }
            },
            .link("larpTon", iconSymbol("diamond.fill", .blue), e.s("Ayu.LarpTon"), subtitle: e.s("Ayu.Sub.LarpTon"), label: AyuGramLarpBalance.tonNano.map { AyuGramLarpBalance.formatTon($0) } ?? e.s("Ayu.LarpOff")) {
                e.prompt(text: e.s("Ayu.LarpTonInfo"), value: AyuGramLarpBalance.tonNano.map { AyuGramLarpBalance.formatTon($0) } ?? "", placeholder: "12.5", characterLimit: 20) { value in
                    AyuGramLarpBalance.tonNano = AyuGramLarpBalance.parseTon(value)
                    NotificationCenter.default.post(name: AyuGramSettings.didChange, object: nil)
                }
            }
        ])
    ])
}

// MARK: - Links (ayugram://)

/// Opens `ayugram://settings`, `ayugram://ghost`, `ayugram://history`, `ayugram://assistant` and
/// `ayugram://set/<ghost|hideread|hideonline|hidetyping|hiderecording|hideuploading|hidestories>/<on|off>`.
/// `ayugram://plugin`, `ayugram://plugin/appearance` and `ayugram://plugin?url=https://…` open or install plugins.
public func ayuGramHandleDeepLink(context: AccountContext, url: URL, navigationController: NavigationController) -> Bool {
    guard url.scheme?.lowercased() == "ayugram" else {
        return false
    }
    let parts = ([(url.host ?? "").lowercased()] + url.pathComponents.filter { $0 != "/" }.map { $0.lowercased() }).filter { !$0.isEmpty }
    guard let name = parts.first else {
        return false
    }
    let presentationData = context.sharedContext.currentPresentationData.with { $0 }
    let locale = presentationData.strings.baseLanguageCode
    func page(_ title: String, _ build: @escaping (AyuSettingsEnvironment) -> AyuSettingsPage) {
        navigationController.pushViewController(ayuSettingsController(context: context, title: title, build))
    }

    switch name {
    case "ghost":
        page(i18n("Ayu.Ghost", locale), ayuGhostPage)
    case "history":
        navigationController.pushViewController(ayuGramHistoryController(context: context))
    case "deletedchats":
        navigationController.pushViewController(ayuGramDeletedChatsController(context: context))
    case "assistant":
        if AyuGramAssistantPack.isActive {
            navigationController.pushViewController(ayuGramAssistantController(context: context))
        }
    case "plugin", "plugins":
        // ayugram://plugin opens the plugin list; ayugram://plugin/appearance installs or opens the extra appearance
        // plugin; ayugram://plugin?url=https://… installs a plugin from that address.
        let present: (ViewController) -> Void = { context.sharedContext.mainWindow?.present($0, on: .root) }
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        if let address = query.first(where: { $0.name == "url" })?.value, let target = URL(string: address) {
            ayuGramInstallPluginFromURL(context: context, url: target, present: present)
        } else if parts.count >= 2, ["appearance", "look", ayuGramAppearancePackId].contains(parts[1]) {
            let openSettings = {
                navigationController.pushViewController(ayuGramAppearancePackController(context: context))
            }
            if let plugin = AyuGramPluginManager.shared.plugins.first(where: { $0.id == ayuGramAppearancePackId }) {
                if plugin.enabled {
                    openSettings()
                } else {
                    present(textAlertController(context: context, title: nil, text: i18n("Ayu.Plugins.EnablePrompt", locale, plugin.displayName(locale)), actions: [
                        TextAlertAction(type: .genericAction, title: presentationData.strings.Common_Cancel, action: {}),
                        TextAlertAction(type: .defaultAction, title: i18n("Ayu.Plugins.Enable", locale), action: {
                            AyuGramPluginManager.shared.setEnabled(plugin.id, true)
                            openSettings()
                        })
                    ]))
                }
            } else {
                ayuGramInstallBuiltIn(context: context, id: ayuGramAppearancePackId, present: present, completion: openSettings)
            }
        } else if parts.count >= 2, ["larp", ayuGramLarpPackId].contains(parts[1]) {
            let openSettings = {
                navigationController.pushViewController(ayuGramLarpController(context: context))
            }
            if let plugin = AyuGramPluginManager.shared.plugins.first(where: { $0.id == ayuGramLarpPackId }) {
                if plugin.enabled {
                    openSettings()
                } else {
                    present(textAlertController(context: context, title: nil, text: i18n("Ayu.Plugins.EnablePrompt", locale, plugin.displayName(locale)), actions: [
                        TextAlertAction(type: .genericAction, title: presentationData.strings.Common_Cancel, action: {}),
                        TextAlertAction(type: .defaultAction, title: i18n("Ayu.Plugins.Enable", locale), action: {
                            AyuGramPluginManager.shared.setEnabled(plugin.id, true)
                            openSettings()
                        })
                    ]))
                }
            } else {
                ayuGramInstallBuiltIn(context: context, id: ayuGramLarpPackId, present: present, completion: openSettings)
            }
        } else {
            navigationController.pushViewController(ayuGramPluginsController(context: context))
        }
    case "set", "toggle":
        let setters: [String: (inout AyuGramPrivacySettings, Bool) -> Void] = [
            "ghost": { $0.ghostMode = $1 },
            "hideread": { $0.antiRead = $1 },
            "hideonline": { $0.antiOnline = $1 },
            "hidetyping": { $0.antiTyping = $1 },
            "hiderecording": { $0.antiRecording = $1 },
            "hideuploading": { $0.antiUploading = $1 },
            "hidestories": { $0.storyPrivacy = $1 }
        ]
        let raw = parts.count >= 3 ? parts[2] : (URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "value" })?.value ?? "").lowercased()
        guard parts.count >= 2, let setter = setters[parts[1]] else {
            navigationController.pushViewController(ayuGramSettingsScreen(context: context))
            return true
        }
        let value: Bool
        if ["on", "1", "true", "yes", "enable"].contains(raw) {
            value = true
        } else if ["off", "0", "false", "no", "disable"].contains(raw) {
            value = false
        } else {
            navigationController.pushViewController(ayuGramSettingsScreen(context: context))
            return true
        }
        let title = i18n(parts[1] == "ghost" ? "Ayu.Ghost" : "Ayu.Hide" + String(parts[1].dropFirst(4)).capitalized, locale)
        context.sharedContext.mainWindow?.present(textAlertController(context: context, title: nil, text: i18n(value ? "Ayu.DeepLink.TurnOn" : "Ayu.DeepLink.TurnOff", locale, title), actions: [
            TextAlertAction(type: .genericAction, title: presentationData.strings.Common_Cancel, action: {}),
            TextAlertAction(type: .defaultAction, title: presentationData.strings.Common_OK, action: {
                settings.update { setter(&$0, value) }
            })
        ]), on: .root)
    default:
        navigationController.pushViewController(ayuGramSettingsScreen(context: context))
    }
    return true
}

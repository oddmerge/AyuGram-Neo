import Foundation
import UIKit
import Display
import TelegramPresentationData

/// Icons for the rows of Telegram's own settings lists, which come without any. A row gets its tile when its title is
/// one of the names below, whatever the language: the table is written with the keys of Telegram's string table, and
/// the key is turned into the title the person actually sees. Rows that already bring an icon keep it.
enum AyuGramStockIcons {
    private struct Spec {
        let symbol: String
        let tint: AyuGramTint
    }

    private static let table: [(keys: [String], symbol: String, tint: AyuGramTint)] = [
        // Privacy and security
        (["Settings.BlockedUsers"], "nosign", .red),
        (["PrivacySettings.PhoneNumber", "Privacy.PhoneNumber", "LogoutOptions.ChangePhoneNumberTitle", "DeleteAccount.Options.ChangePhoneNumberTitle"], "iphone", .gray),
        (["PrivacySettings.LastSeen"], "eye.fill", .indigo),
        (["Privacy.ProfilePhoto"], "person.crop.circle.fill", .blue),
        (["Privacy.Bio"], "text.alignleft", .orange),
        (["Privacy.Gifts", "Privacy.Gifts.ShowGiftButton"], "gift.fill", .pink),
        (["Privacy.Birthday"], "birthday.cake.fill", .red),
        (["Privacy.SavedMusic"], "music.note", .pink),
        (["Privacy.Forwards"], "arrowshape.turn.up.right.fill", .blue),
        (["Privacy.Calls", "Settings.CallSettings", "SocksProxySetup.UseForCalls"], "phone.fill", .green),
        (["Privacy.VoiceMessages"], "mic.fill", .red),
        (["Settings.Privacy.Messages", "Privacy.Messages.Title"], "bubble.left.fill", .blue),
        (["PrivacySettings.InviteItem", "Privacy.GroupsAndChannels"], "person.2.fill", .teal),
        (["PrivacySettings.AutoArchive", "ArchiveSettings.KeepArchived", "StickerPacksSettings.ArchivedPacks", "StickerPacksSettings.ArchivedMasks", "StickersList.ArchivedEmojiItem", "AutoDownloadSettings.StoriesArchivedContacts"], "archivebox.fill", .gray),
        (["ArchiveSettings.AutomaticallyArchive"], "wand.and.stars", .purple),
        (["PrivacySettings.DeleteAccountIfAwayFor"], "calendar", .red),
        (["PrivacySettings.DataSettings"], "externaldrive.fill", .gray),
        (["ChatSettings.OpenLinksIn"], "safari.fill", .blue),
        (["PrivacySettings.Passcode", "PasscodeSettings.TurnPasscodeOn", "LogoutOptions.SetPasscodeTitle", "DeleteAccount.Options.SetPasscodeTitle"], "lock.fill", .green),
        (["PasscodeSettings.TurnPasscodeOff"], "lock.open.fill", .red),
        (["PasscodeSettings.ChangePasscode"], "key.fill", .orange),
        (["PasscodeSettings.AutoLock"], "clock.fill", .orange),
        (["PasscodeSettings.UnlockWithFaceId"], "faceid", .green),
        (["PasscodeSettings.UnlockWithTouchId"], "touchid", .green),
        (["PrivacySettings.TwoStepAuth", "DeleteAccount.Options.SetTwoStepAuthTitle"], "lock.shield.fill", .teal),
        (["PrivacySettings.Passkey"], "key.fill", .indigo),
        (["PrivacySettings.LoginEmail"], "envelope.fill", .blue),
        (["Settings.AutoDeleteTitle", "AuthSessions.TerminateIfAwayFor"], "timer", .orange),
        (["PrivacySettings.WebSessions", "AuthSessions.LogOutApplications"], "globe", .blue),
        (["AuthSessions.AddDevice"], "qrcode.viewfinder", .blue),
        (["Settings.BotListSettings"], "gearshape.fill", .gray),
        (["Privacy.ContactsReset", "DeleteAccount.Options.ClearSyncedContactsTitle"], "person.crop.circle.badge.xmark", .red),
        (["Privacy.ContactsSync"], "arrow.triangle.2.circlepath", .blue),
        (["Privacy.TopPeers", "Stickers.SuggestStickers", "AppearanceSettings.Animations"], "sparkles", .purple),
        (["Privacy.DeleteDrafts", "DeleteAccount.Options.DeleteChatsTitle"], "trash.fill", .red),
        (["Privacy.PaymentsClearInfo"], "creditcard.fill", .orange),
        (["Privacy.SecretChatsLinkPreviews"], "link", .teal),
        (["Settings.Privacy.ReadTime"], "eye.slash.fill", .purple),
        (["Privacy.Calls.P2P"], "arrow.left.arrow.right", .blue),
        // Appearance and chats
        (["ChatSettings.StickersAndReactions", "StickerPacksSettings.Emoji", "StickerPacksSettings.SuggestAnimatedEmoji", "Appearance.LargeEmoji"], "face.smiling.fill", .orange),
        (["Settings.ChatThemes"], "paintbrush.fill", .pink),
        (["Settings.ChatBackground"], "photo.fill", .teal),
        (["Settings.YourColor"], "paintpalette.fill", .pink),
        (["Appearance.BubbleMode"], "bubble.left.fill", .blue),
        (["Appearance.NightTheme"], "moon.fill", .indigo),
        (["Appearance.AutoNightTheme"], "moon.stars.fill", .purple),
        (["Appearance.TextSizeSetting"], "textformat.size", .blue),
        (["Appearance.BubbleCornersSetting"], "bubble.right.fill", .pink),
        (["Appearance.AppIcon"], "app.fill", .blue),
        (["Appearance.SendWithCmdEnter"], "return", .blue),
        (["Appearance.ShowNextMediaOnTap"], "hand.tap.fill", .teal),
        (["AutoNightTheme.UseSunsetSunrise"], "sunset.fill", .orange),
        (["AutoNightTheme.UpdateLocation"], "location.fill", .blue),
        // Stickers
        (["StickerPacksSettings.TrendingStickers"], "flame.fill", .orange),
        (["Settings.QuickReactionSetup.NavigationTitle", "Notifications.Reactions.ItemMessages"], "heart.fill", .red),
        (["StickerPacksSettings.DynamicOrder"], "arrow.up.arrow.down", .blue),
        (["StickerPacksSettings.ShowStickersButton"], "square.grid.2x2.fill", .teal),
        (["MaskStickerSettings.Title"], "theatermasks.fill", .purple),
        // Data, proxy, downloads
        (["ChatSettings.ConnectionType.UseProxy"], "network", .blue),
        (["SocksProxySetup.ShareProxyList"], "square.and.arrow.up.fill", .blue),
        (["IntentsSettings.MainAccount"], "person.crop.circle.fill", .blue),
        (["IntentsSettings.SuggestedChatsContacts", "AutoDownloadSettings.Contacts", "AutoDownloadSettings.TypeContacts", "Notifications.PrivateChats", "IntentsSettings.SuggestedChatsPrivateChats", "AutoDownloadSettings.PrivateChats", "Notifications.PrivateChatsTitle"], "person.fill", .blue),
        (["IntentsSettings.SuggestedChatsSavedMessages"], "bookmark.fill", .blue),
        (["Notifications.GroupChats", "IntentsSettings.SuggestedChatsGroups", "AutoDownloadSettings.GroupChats", "AutoDownloadSettings.TypeGroupChats", "Notifications.GroupChatsTitle"], "person.2.fill", .green),
        (["Notifications.Channels", "AutoDownloadSettings.Channels", "AutoDownloadSettings.TypeChannels", "Notifications.ChannelsTitle"], "megaphone.fill", .orange),
        (["AutoDownloadSettings.AutoDownload"], "arrow.down.circle.fill", .blue),
        (["Autosave.TypePhoto", "AutoDownloadSettings.Photos"], "photo.fill", .green),
        (["Autosave.TypeVideo", "AutoDownloadSettings.Videos"], "video.fill", .orange),
        (["AutoDownloadSettings.Files"], "doc.fill", .blue),
        (["AutoDownloadSettings.Stories", "Notifications.StoriesTitle", "Notifications.Stories.GlobalSetting", "Notifications.Reactions.ItemStories"], "circle.dashed", .pink),
        (["AutoDownloadSettings.PreloadVideo"], "bolt.fill", .orange),
        // Notifications of one kind of chat
        (["Notifications.MessageNotificationsAlert"], "bell.fill", .red),
        (["Notifications.MessageNotificationsPreview"], "text.bubble.fill", .blue),
        (["Notifications.MessageNotificationsSound"], "speaker.wave.2.fill", .pink),
        (["Notifications.MessageNotificationsExceptions"], "exclamationmark.bubble.fill", .orange),
        (["Notifications.Stories.Important"], "star.fill", .orange),
        (["Notifications.Stories.DisplayName"], "textformat", .blue),
        // Log out and delete account options
        (["LogoutOptions.AddAccountTitle", "DeleteAccount.Options.AddAccountTitle"], "person.crop.circle.badge.plus", .blue),
        (["LogoutOptions.ClearCacheTitle", "DeleteAccount.Options.ClearCacheTitle"], "trash.fill", .orange),
        (["LogoutOptions.ContactSupportTitle", "DeleteAccount.Options.ContactSupportTitle"], "questionmark.bubble.fill", .teal),
        (["DeleteAccount.Options.ChangePrivacyTitle"], "hand.raised.fill", .blue)
    ]

    private static let lock = NSLock()
    private static var titles: (strings: ObjectIdentifier, byTitle: [String: Spec])?
    private static var images: [String: UIImage] = [:]

    /// The tile for a row title, if the title is one the table knows.
    static func icon(title: String, strings: PresentationStrings) -> UIImage? {
        if title.isEmpty {
            return nil
        }
        self.lock.lock()
        defer {
            self.lock.unlock()
        }
        let identifier = ObjectIdentifier(strings)
        if self.titles?.strings != identifier {
            var byTitle: [String: Spec] = [:]
            for entry in self.table {
                let spec = Spec(symbol: entry.symbol, tint: entry.tint)
                for key in entry.keys {
                    // The language of the person first, then what Telegram falls back to.
                    let text = strings.primaryComponent.dict[key] ?? strings.secondaryComponent?.dict[key] ?? defaultPresentationStrings.primaryComponent.dict[key]
                    if let text, !text.isEmpty, byTitle[text] == nil {
                        byTitle[text] = spec
                    }
                }
            }
            self.titles = (identifier, byTitle)
        }
        guard let spec = self.titles?.byTitle[title] else {
            return nil
        }
        let cacheKey = spec.symbol + "|" + String(describing: spec.tint)
        if let image = self.images[cacheKey] {
            return image
        }
        let image = ayuGramRowIconTile(symbol: spec.symbol, color: spec.tint.color)
        self.images[cacheKey] = image
        return image
    }
}

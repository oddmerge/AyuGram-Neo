import Foundation
import UIKit
import Display
import AppBundle

/// The colours of MAX laid over the theme in use while the extra appearance plugin has the MAX look on. MAX is flat: a
/// white (or near black) page, grey cards and pinned chats, a light grey tab bar with grey icons and a blue accent, and no
/// separators between chats. The light palette is read off the screens of MAX itself; the dark one off its tour. Your own
/// messages keep the violet the plugin sets as the accent of the theme (see AyuGramAppearancePack).
private struct AyuMaxPalette {
    let isDark: Bool
    let accent: UIColor
    /// The chat list and plain pages.
    let page: UIColor
    /// Pinned chats and the archive row.
    let card: UIColor
    let cardHighlighted: UIColor
    /// A settings page and the cards on it.
    let listPage: UIColor
    let listCard: UIColor
    let bar: UIColor
    let barSeparator: UIColor
    let inactive: UIColor
    let secondary: UIColor
    let primary: UIColor
    let muted: UIColor
    let search: UIColor
    /// The messages you receive; nil keeps Telegram's.
    let incoming: UIColor?
    let archiveTop: UIColor
    let archiveBottom: UIColor
    let disclosure: UIColor

    static let light = AyuMaxPalette(
        isDark: false,
        accent: UIColor(rgb: 0x1479F0),
        page: UIColor(rgb: 0xFFFFFF),
        card: UIColor(rgb: 0xF2F3F5),
        cardHighlighted: UIColor(rgb: 0xE6E8EC),
        listPage: UIColor(rgb: 0xF2F3F5),
        listCard: UIColor(rgb: 0xFFFFFF),
        bar: UIColor(rgb: 0xF8F8F8),
        barSeparator: UIColor(rgb: 0xE4E6EA),
        inactive: UIColor(rgb: 0xA4A7B8),
        secondary: UIColor(rgb: 0x8D93A3),
        primary: UIColor(rgb: 0x000000),
        muted: UIColor(rgb: 0xB7BEC8),
        search: UIColor(rgb: 0xECEDEF),
        incoming: UIColor(rgb: 0xF0F1F5),
        archiveTop: UIColor(rgb: 0x69C8FC),
        archiveBottom: UIColor(rgb: 0x3BA2EE),
        disclosure: UIColor(rgb: 0xC4C7D1)
    )

    static let dark = AyuMaxPalette(
        isDark: true,
        accent: UIColor(rgb: 0x3F8CF0),
        page: UIColor(rgb: 0x17181C),
        card: UIColor(rgb: 0x24252A),
        cardHighlighted: UIColor(rgb: 0x2D2F35),
        listPage: UIColor(rgb: 0x17181C),
        listCard: UIColor(rgb: 0x24252A),
        bar: UIColor(rgb: 0x1B1F22),
        barSeparator: UIColor(rgb: 0x2A2C32),
        inactive: UIColor(rgb: 0x8E9099),
        secondary: UIColor(rgb: 0x8E9099),
        primary: UIColor(rgb: 0xFFFFFF),
        muted: UIColor(rgb: 0x4A4D57),
        search: UIColor(rgb: 0x24252A),
        incoming: UIColor(rgb: 0x373A55),
        archiveTop: UIColor(rgb: 0x5DB9F2),
        archiveBottom: UIColor(rgb: 0x3593E0),
        disclosure: UIColor(rgb: 0x5B5E69)
    )
}

func ayuMaxTheme(_ theme: PresentationTheme) -> PresentationTheme {
    guard AyuGramLook.isMax else {
        return theme
    }
    let p = theme.overallDarkAppearance ? AyuMaxPalette.dark : AyuMaxPalette.light

    let tabBar = theme.rootController.tabBar.withUpdated(backgroundColor: p.bar, separatorColor: p.barSeparator, iconColor: p.inactive, selectedIconColor: p.accent, textColor: p.inactive, selectedTextColor: p.accent)
    let navigationBar = theme.rootController.navigationBar.withUpdated(buttonColor: p.accent, accentTextColor: p.accent, blurredBackgroundColor: p.page.withAlphaComponent(0.94), opaqueBackgroundColor: p.page, separatorColor: p.isDark ? p.barSeparator : .clear)
    let searchBar = theme.rootController.navigationSearchBar.withUpdated(backgroundColor: p.page, accentColor: p.accent, inputFillColor: p.search)
    let rootController = theme.rootController.withUpdated(tabBar: tabBar, navigationBar: navigationBar, navigationSearchBar: searchBar)

    let list = theme.list.withUpdated(blocksBackgroundColor: p.listPage, plainBackgroundColor: p.page, itemSecondaryTextColor: p.secondary, itemAccentColor: p.accent, itemBlocksBackgroundColor: p.listCard, itemHighlightedBackgroundColor: p.cardHighlighted, itemBlocksSeparatorColor: p.barSeparator, itemPlainSeparatorColor: p.barSeparator, disclosureArrowColor: p.disclosure, sectionHeaderTextColor: p.secondary, itemCheckColors: theme.list.itemCheckColors.withUpdated(fillColor: p.accent, strokeColor: p.accent))

    let archive = PresentationThemeArchiveAvatarColors(backgroundColors: PresentationThemeGradientColors(topColor: p.archiveTop, bottomColor: p.archiveBottom), foregroundColor: .white)
    // No lines between chats: the separator takes the colour of the page, as it does where MAX draws none.
    let chatList = theme.chatList.withUpdated(
        backgroundColor: p.page,
        itemSeparatorColor: .clear,
        itemBackgroundColor: p.page,
        pinnedItemBackgroundColor: p.card,
        itemHighlightedBackgroundColor: p.cardHighlighted,
        pinnedItemHighlightedBackgroundColor: p.cardHighlighted,
        titleColor: p.primary,
        dateTextColor: p.secondary,
        authorNameColor: p.primary,
        messageTextColor: p.secondary,
        muteIconColor: p.secondary,
        unreadBadgeActiveBackgroundColor: p.accent,
        unreadBadgeActiveTextColor: .white,
        unreadBadgeInactiveBackgroundColor: p.muted,
        unreadBadgeInactiveTextColor: .white,
        pinnedBadgeColor: p.secondary,
        pinnedSearchBarColor: p.search,
        regularSearchBarColor: p.search,
        sectionHeaderFillColor: p.card,
        pinnedArchiveAvatarColor: archive,
        unpinnedArchiveAvatarColor: archive,
        storyUnseenColors: PresentationThemeGradientColors(topColor: UIColor(rgb: 0x9061F2), bottomColor: UIColor(rgb: 0x6B3FD4))
    )

    var chat = theme.chat
    if let incoming = p.incoming {
        let incomingBubble = theme.chat.message.incoming.bubble
        let highlighted = incoming.mixedWith(p.isDark ? .white : .black, alpha: p.isDark ? 0.08 : 0.06)
        let bubble = PresentationThemeBubbleColor(
            withWallpaper: incomingBubble.withWallpaper.withUpdated(fill: [incoming], highlightedFill: highlighted),
            withoutWallpaper: incomingBubble.withoutWallpaper.withUpdated(fill: [incoming], highlightedFill: highlighted)
        )
        let message = theme.chat.message.withUpdated(incoming: theme.chat.message.incoming.withUpdated(bubble: bubble))
        // MAX's input bar is flat: no field fill or outline, and grey controls with the blue microphone.
        let inputPanel = theme.chat.inputPanel.withUpdated(panelBackgroundColor: p.bar, panelBackgroundColorNoWallpaper: p.bar, panelControlColor: p.secondary, inputBackgroundColor: .clear, inputStrokeColor: .clear, inputControlColor: p.secondary)
        chat = theme.chat.withUpdated(message: message, inputPanel: inputPanel)
    }

    return PresentationTheme(name: theme.name, index: theme.index, referenceTheme: theme.referenceTheme, overallDarkAppearance: theme.overallDarkAppearance, intro: theme.intro, passcode: theme.passcode, rootController: rootController, list: list, chatList: chatList, chat: chat, actionSheet: theme.actionSheet, contextMenu: theme.contextMenu, inAppNotification: theme.inAppNotification, chart: theme.chart, preview: theme.preview)
}

/// The filled tab icons of MAX (the same glyphs its own flat tab bar draws): "contacts", "calls", "chats" or "settings".
/// Nil unless the MAX look is on, so the tab keeps Telegram's icon.
public func ayuGramMaxTabIcon(_ kind: String) -> UIImage? {
    if !AyuGramLook.isMax {
        return nil
    }
    let name: String
    switch kind {
    case "contacts":
        name = "chats_fill_28"
    case "calls":
        name = "call_fill_28"
    case "chats":
        name = "message_fill_28"
    case "settings":
        name = "settings_fill_28"
    default:
        return nil
    }
    return UIImage(bundleImageName: "AorusMax/" + name)
}

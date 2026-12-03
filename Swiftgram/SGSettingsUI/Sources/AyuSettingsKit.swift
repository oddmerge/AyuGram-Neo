import Foundation
import UIKit
import Display
import SwiftSignalKit
import Postbox
import TelegramCore
import TelegramUIPreferences
import AccountContext
import TelegramPresentationData
import PresentationDataUtils
import ItemListUI
import PromptUI
import SGItemListUI
import SGSimpleSettings
import SGStrings

// One set of building blocks for every AyuGram settings screen. A screen describes its content as
// sections of rows; the kit turns that into the standard item list (same rows, same icons, same spacing
// everywhere) and wires the handlers, so no screen declares its own entry type.

/// Colour of a row icon, taken from the system palette used by Settings (the palette lives in Display).
typealias AyuTint = AyuGramTint

enum AyuRowIcon: Equatable {
    /// A white SF Symbol on a coloured rounded square.
    case symbol(String, AyuTint)
    /// The AyuGram logo.
    case logo
    /// A picture drawn by the page itself.
    case picture(UIImage)

    func image() -> UIImage {
        switch self {
        case let .symbol(name, tint):
            return ayuGramRowIcon(name, color: tint.color)
        case .logo:
            return ayuGramSettingsIcon()
        case let .picture(image):
            return image
        }
    }
}

enum AyuRowAction {
    case toggle((Bool) -> Void)
    case tap(() -> Void)
    case slider((Int32) -> Void)
    case text((String) -> Void)
}

struct AyuSettingsRow {
    enum Content: Equatable {
        case toggle(value: Bool, enabled: Bool, subtitle: String?)
        case link(label: String, subtitle: String?, enabled: Bool, lines: Int)
        case slider(value: Int32, enabled: Bool)
        case placeholder(symbol: String?, spinning: Bool, subtitle: String)
        case field(text: String, placeholder: String)
    }

    var id: String
    var icon: AyuRowIcon?
    var title: String
    var content: Content
    var action: AyuRowAction

    static func toggle(_ id: String, _ icon: AyuRowIcon? = nil, _ title: String, subtitle: String? = nil, value: Bool, enabled: Bool = true, set: @escaping (Bool) -> Void) -> AyuSettingsRow {
        return AyuSettingsRow(id: id, icon: icon, title: title, content: .toggle(value: value, enabled: enabled, subtitle: subtitle), action: .toggle(set))
    }

    static func link(_ id: String, _ icon: AyuRowIcon? = nil, _ title: String, subtitle: String? = nil, subtitleLines: Int = 2, label: String = "", enabled: Bool = true, open: @escaping () -> Void) -> AyuSettingsRow {
        return AyuSettingsRow(id: id, icon: icon, title: title, content: .link(label: label, subtitle: subtitle, enabled: enabled, lines: subtitleLines), action: .tap(open))
    }

    /// A line of text the person types into. Every keystroke reaches `changed`.
    static func field(_ id: String, text: String, placeholder: String, changed: @escaping (String) -> Void) -> AyuSettingsRow {
        return AyuSettingsRow(id: id, icon: nil, title: placeholder, content: .field(text: text, placeholder: placeholder), action: .text(changed))
    }

    static func slider(_ id: String, _ title: String, value: Int32, enabled: Bool = true, set: @escaping (Int32) -> Void) -> AyuSettingsRow {
        return AyuSettingsRow(id: id, icon: nil, title: title, content: .slider(value: value, enabled: enabled), action: .slider(set))
    }

    /// A card with an icon and two lines, for a list that is empty or still loading.
    static func placeholder(_ id: String, symbol: String?, spinning: Bool, _ title: String, subtitle: String) -> AyuSettingsRow {
        return AyuSettingsRow(id: id, icon: nil, title: title, content: .placeholder(symbol: symbol, spinning: spinning, subtitle: subtitle), action: .tap({}))
    }
}

struct AyuSettingsSection {
    var header: String?
    var footer: String?
    var rows: [AyuSettingsRow]

    init(_ rows: [AyuSettingsRow]) {
        self.rows = rows
    }

    init(_ header: String, _ rows: [AyuSettingsRow]) {
        self.header = header
        self.rows = rows
    }

    init(footer: String, _ rows: [AyuSettingsRow]) {
        self.footer = footer
        self.rows = rows
    }

    init(_ header: String, footer: String, _ rows: [AyuSettingsRow]) {
        self.header = header
        self.footer = footer
        self.rows = rows
    }
}

struct AyuSettingsPage {
    var hero: AyuSettingsHero?
    var sections: [AyuSettingsSection]
    /// Row insertions on a page that is still loading look like the placeholder sliding away. Those pages stay still.
    var animates: Bool = true
    /// A magnifier in the navigation bar.
    var search: (() -> Void)?
    /// The keyboard opens on the page's text field as soon as the page appears.
    var focusesField: Bool = false

    init(hero: AyuSettingsHero? = nil, sections: [AyuSettingsSection], animates: Bool = true, search: (() -> Void)? = nil, focusesField: Bool = false) {
        self.hero = hero
        self.sections = sections
        self.animates = animates
        self.search = search
        self.focusesField = focusesField
    }
}

/// What a page may use while it builds its content and reacts to taps.
final class AyuSettingsEnvironment {
    let context: AccountContext
    let presentationData: PresentationData
    let callListSettings: CallListSettings
    let experimentalUISettings: ExperimentalUISettings
    fileprivate let pushController: (ViewController) -> Void
    fileprivate let presentController: (ViewController) -> Void
    fileprivate let popController: () -> Void
    fileprivate let requestRefresh: () -> Void

    fileprivate init(context: AccountContext, presentationData: PresentationData, callListSettings: CallListSettings, experimentalUISettings: ExperimentalUISettings, push: @escaping (ViewController) -> Void, present: @escaping (ViewController) -> Void, pop: @escaping () -> Void, refresh: @escaping () -> Void) {
        self.context = context
        self.presentationData = presentationData
        self.callListSettings = callListSettings
        self.experimentalUISettings = experimentalUISettings
        self.pushController = push
        self.presentController = present
        self.popController = pop
        self.requestRefresh = refresh
    }

    var locale: String {
        return self.presentationData.strings.baseLanguageCode
    }

    /// A string from AyuGram's own table. Strings with placeholders go through `i18n(key, locale, ...)` directly.
    func s(_ key: String) -> String {
        return SGLocalizationManager.shared.localizedString(key, self.locale)
    }

    func push(_ controller: ViewController) {
        self.pushController(controller)
    }

    func present(_ controller: ViewController) {
        self.presentController(controller)
    }

    /// Closes the current page.
    func dismiss() {
        self.popController()
    }

    func refresh() {
        self.requestRefresh()
    }

    /// Opens another page of the settings.
    func open(title: String, _ build: @escaping (AyuSettingsEnvironment) -> AyuSettingsPage) {
        self.push(ayuSettingsController(context: self.context, title: title, build))
    }

    func askRestart() {
        self.present(textAlertController(context: self.context, title: self.s("Common.RestartRequired"), text: self.s("Ayu.RestartToApply"), actions: [
            TextAlertAction(type: .genericAction, title: self.s("Ayu.Later"), action: {}),
            TextAlertAction(type: .defaultAction, title: self.s("Common.RestartNow"), action: {
                exit(0)
            })
        ]))
    }

    /// A list of choices, as the app's own context menu: icons on the left, a check on the current one,
    /// and the same open and close animation as a message menu.
    func choose(options: [(title: String, selected: Bool, apply: () -> Void)], symbols: [String] = []) {
        ayuPresentChoiceMenu(from: self, options: options, symbols: symbols)
    }

    /// The same menu, with a rendered badge in front of each name.
    func chooseBadges(options: [(title: String, image: UIImage, selected: Bool, apply: () -> Void)]) {
        ayuPresentBadgeMenu(from: self, options: options)
    }

    /// A one-line text prompt.
    func prompt(text: String, value: String, placeholder: String, characterLimit: Int, apply: @escaping (String) -> Void) {
        self.present(promptController(context: self.context, text: text, value: value, placeholder: placeholder, characterLimit: characterLimit, apply: { value in
            if let value {
                apply(value)
            }
        }))
    }
}

// MARK: - Entries

private final class AyuSettingsArguments {
    let actions: [String: AyuRowAction]

    init(actions: [String: AyuRowAction]) {
        self.actions = actions
    }
}

private enum AyuSettingsTag: ItemListItemTag {
    case field

    func isEqual(to other: ItemListItemTag) -> Bool {
        return other is AyuSettingsTag
    }
}

private enum AyuSettingsEntry: ItemListNodeEntry {
    case hero(index: Int, AyuSettingsHero)
    case header(index: Int, section: Int32, text: String)
    case footer(index: Int, section: Int32, text: String)
    case row(index: Int, section: Int32, id: String, icon: AyuRowIcon?, title: String, content: AyuSettingsRow.Content)
    case placeholder(index: Int, section: Int32, symbol: String?, spinning: Bool, title: String, subtitle: String)

    var section: ItemListSectionId {
        switch self {
        case .hero:
            return 0
        case let .header(_, section, _), let .footer(_, section, _), let .row(_, section, _, _, _, _), let .placeholder(_, section, _, _, _, _):
            return section
        }
    }

    /// Kind is part of the id. A loading card and the first real row would otherwise share a position, and the
    /// list would try to turn one node into the other and never finish the update.
    var stableId: Int {
        let index: Int
        let kind: Int
        switch self {
        case let .hero(value, _):
            index = value
            kind = 1
        case let .header(value, _, _):
            index = value
            kind = 2
        case let .row(value, _, _, _, _, _):
            index = value
            kind = 3
        case let .placeholder(value, _, _, _, _, _):
            index = value
            kind = 4
        case let .footer(value, _, _):
            index = value
            kind = 5
        }
        return index * 8 + kind
    }

    static func < (lhs: AyuSettingsEntry, rhs: AyuSettingsEntry) -> Bool {
        return lhs.stableId < rhs.stableId
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let arguments = arguments as! AyuSettingsArguments
        switch self {
        case let .hero(_, hero):
            return AyuGramSettingsHeroItem(data: presentationData, hero: hero, sectionId: self.section)
        case let .header(_, _, text):
            return ItemListSectionHeaderItem(presentationData: presentationData, text: text, sectionId: self.section)
        case let .footer(_, _, text):
            return ItemListTextItem(presentationData: presentationData, text: .markdown(text), sectionId: self.section)
        case let .placeholder(_, _, symbol, spinning, title, subtitle):
            return AyuGramPlaceholderItem(presentationData: presentationData, symbol: symbol, spinning: spinning, title: title, subtitle: subtitle, sectionId: self.section)
        case let .row(_, _, id, icon, title, content):
            switch content {
            case let .toggle(value, enabled, subtitle):
                return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, icon: icon?.image(), title: title, text: subtitle, value: value, enabled: enabled, maximumNumberOfLines: 0, sectionId: self.section, style: .blocks, updated: { value in
                    if case let .toggle(set)? = arguments.actions[id] {
                        set(value)
                    }
                })
            case let .link(label, subtitle, enabled, lines):
                return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, icon: icon?.image(), title: title, enabled: enabled, label: label, sgDetailMaximumNumberOfLines: lines, additionalDetailLabel: subtitle, sectionId: self.section, style: .blocks, action: {
                    if case let .tap(open)? = arguments.actions[id] {
                        open()
                    }
                })
            case let .field(text, placeholder):
                return ItemListSingleLineInputItem(presentationData: presentationData, systemStyle: .glass, title: NSAttributedString(string: ""), text: text, placeholder: placeholder, type: .regular(capitalization: false, autocorrection: false), returnKeyType: .search, clearType: .always, tag: AyuSettingsTag.field, sectionId: self.section, textUpdated: { value in
                    if case let .text(changed)? = arguments.actions[id] {
                        changed(value)
                    }
                }, action: {}, dismissKeyboardOnEnter: true)
            case let .slider(value, enabled):
                return SliderPercentageItem(theme: presentationData.theme, strings: presentationData.strings, value: value, sectionId: self.section, enabled: enabled, updated: { value in
                    if case let .slider(set)? = arguments.actions[id] {
                        set(value)
                    }
                })
            case let .placeholder(symbol, spinning, subtitle):
                return AyuGramPlaceholderItem(presentationData: presentationData, symbol: symbol, spinning: spinning, title: title, subtitle: subtitle, sectionId: self.section)
            }
        }
    }
}

private func ayuSettingsEntries(_ page: AyuSettingsPage) -> ([AyuSettingsEntry], AyuSettingsArguments) {
    var entries: [AyuSettingsEntry] = []
    var actions: [String: AyuRowAction] = [:]
    var index = 0
    func next() -> Int {
        index += 1
        return index
    }
    if let hero = page.hero {
        entries.append(.hero(index: next(), hero))
    }
    for (offset, section) in page.sections.enumerated() {
        // The caption stays in the card's section. A text row is not part of the card, so the row above it
        // keeps its bottom corners and the caption sits against the card instead of a section break below it.
        let sectionId = Int32(offset + 1) * 2
        if let header = section.header {
            entries.append(.header(index: next(), section: sectionId, text: header))
        }
        for row in section.rows {
            if case let .placeholder(symbol, spinning, subtitle) = row.content {
                entries.append(.placeholder(index: next(), section: sectionId, symbol: symbol, spinning: spinning, title: row.title, subtitle: subtitle))
                continue
            }
            if case .slider = row.content, section.header != row.title {
                // A slider has no label of its own, so its title goes above it. A section that is already
                // named the same thing does not say it twice.
                entries.append(.header(index: next(), section: sectionId, text: row.title))
            }
            entries.append(.row(index: next(), section: sectionId, id: row.id, icon: row.icon, title: row.title, content: row.content))
            actions[row.id] = row.action
        }
        if let footer = section.footer {
            entries.append(.footer(index: next(), section: sectionId, text: footer))
        }
    }
    return (entries, AyuSettingsArguments(actions: actions))
}

// MARK: - Controller

/// The standard list controller for an AyuGram settings page. It rebuilds the page whenever a setting
/// changes, the theme changes or a handler asks for a refresh.
func ayuSettingsController(context: AccountContext, title: String, _ build: @escaping (AyuSettingsEnvironment) -> AyuSettingsPage) -> ViewController {
    var pushImpl: ((ViewController) -> Void)?
    var presentImpl: ((ViewController) -> Void)?
    var popImpl: (() -> Void)?
    let refresh = ValuePromise(0, ignoreRepeated: false)
    var refreshCount = 0
    let requestRefresh: () -> Void = {
        refreshCount += 1
        refresh.set(refreshCount)
    }

    let settingsChanges = Signal<Int, NoError> { subscriber in
        subscriber.putNext(0)
        let observer = NotificationCenter.default.addObserver(forName: AyuGramSettings.didChange, object: nil, queue: .main) { _ in
            subscriber.putNext(0)
        }
        return ActionDisposable {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    let sharedData = context.sharedContext.accountManager.sharedData(keys: [ApplicationSpecificSharedDataKeys.callListSettings, ApplicationSpecificSharedDataKeys.experimentalUISettings])
    let signal = combineLatest(context.sharedContext.presentationData, settingsChanges, refresh.get(), sharedData)
    |> deliverOnMainQueue
    |> map { presentationData, _, _, sharedData -> (ItemListControllerState, (ItemListNodeState, Any)) in
        let callListSettings = sharedData.entries[ApplicationSpecificSharedDataKeys.callListSettings]?.get(CallListSettings.self) ?? CallListSettings.defaultSettings
        let experimentalUISettings = sharedData.entries[ApplicationSpecificSharedDataKeys.experimentalUISettings]?.get(ExperimentalUISettings.self) ?? ExperimentalUISettings.defaultSettings
        let environment = AyuSettingsEnvironment(context: context, presentationData: presentationData, callListSettings: callListSettings, experimentalUISettings: experimentalUISettings, push: { pushImpl?($0) }, present: { presentImpl?($0) }, pop: { popImpl?() }, refresh: requestRefresh)
        let page = build(environment)
        let (entries, arguments) = ayuSettingsEntries(page)
        var searchButton: ItemListNavigationButton?
        if let search = page.search {
            searchButton = ItemListNavigationButton(content: .icon(.search), style: .regular, enabled: true, action: search)
        }
        let state = ItemListControllerState(presentationData: ItemListPresentationData(presentationData), title: .text(title), leftNavigationButton: nil, rightNavigationButton: searchButton, backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back))
        let focusTag: ItemListItemTag? = page.focusesField ? AyuSettingsTag.field : nil
        let listState = ItemListNodeState(presentationData: ItemListPresentationData(presentationData), entries: entries, style: .blocks, focusItemTag: focusTag, animateChanges: page.animates)
        return (state, (listState, arguments))
    }
    let controller = ItemListController(context: context, state: signal)
    pushImpl = { [weak controller] next in
        (controller?.navigationController as? NavigationController)?.pushViewController(next)
    }
    presentImpl = { [weak controller] next in
        controller?.present(next, in: .window(.root))
    }
    popImpl = { [weak controller] in
        let _ = (controller?.navigationController as? NavigationController)?.popViewController(animated: true)
    }
    return controller
}

import Foundation
import UIKit
import Display
import SwiftSignalKit
import AccountContext
import TelegramPresentationData
import PresentationDataUtils
import ItemListUI
import SGSimpleSettings
import SGStrings

// The question asked once, the first time the app opens after the choice appeared: how the app stays connected while it is
// closed. The person choosing is not expected to know what a location or an audio background mode is, so every answer says in
// plain words what it costs in battery and what it needs, and carries a coloured line with the battery part.

/// Remembers that the question has been answered. The mode itself is stored by `AyuGramBackgroundMode`. Everyone is asked once,
/// also a person who picked a mode on the settings page earlier: the question is new, and the answer only confirms the pick.
public enum AyuGramBackgroundChoice {
    private static let askedKey = "ayuGram.backgroundModeAsked"

    /// True until a mode was picked, in the question or on the settings page.
    public static var needsAsking: Bool {
        return !UserDefaults.standard.bool(forKey: AyuGramBackgroundChoice.askedKey)
    }

    public static func markAsked() {
        UserDefaults.standard.set(true, forKey: AyuGramBackgroundChoice.askedKey)
    }
}

private final class AyuBackgroundChoiceArguments {
    let choose: (AyuGramBackgroundMode) -> Void

    init(choose: @escaping (AyuGramBackgroundMode) -> Void) {
        self.choose = choose
    }
}

private enum AyuBackgroundChoiceEntry: ItemListNodeEntry {
    case intro(String)
    case option(index: Int, mode: AyuGramBackgroundMode, symbol: String, tint: AyuGramTint, title: String, tag: String, tagTint: AyuGramTint, text: String)
    case note(String)

    var section: ItemListSectionId {
        switch self {
        case .intro:
            return 0
        case .option, .note:
            return 1
        }
    }

    var stableId: Int {
        switch self {
        case .intro:
            return 0
        case let .option(index, _, _, _, _, _, _, _):
            return 1 + index
        case .note:
            return 100
        }
    }

    static func < (lhs: AyuBackgroundChoiceEntry, rhs: AyuBackgroundChoiceEntry) -> Bool {
        return lhs.stableId < rhs.stableId
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let arguments = arguments as! AyuBackgroundChoiceArguments
        switch self {
        case let .intro(text):
            return ItemListTextItem(presentationData: presentationData, text: .markdown(text), sectionId: self.section, textSize: .larger)
        case let .option(_, mode, symbol, tint, title, tag, tagTint, text):
            // The name and, under it, the battery line in its own colour: green for the lighter option, orange for the heavier one.
            // A label on the right of the row would take its width from the description under the title.
            let baseSize = presentationData.fontSize.itemListBaseFontSize
            let attributedTitle = NSMutableAttributedString(string: title, attributes: [
                .font: Font.medium(baseSize),
                .foregroundColor: presentationData.theme.list.itemPrimaryTextColor
            ])
            attributedTitle.append(NSAttributedString(string: "\n\u{25CF} " + tag, attributes: [
                .font: Font.medium(floor(baseSize * 15.0 / 17.0)),
                .foregroundColor: tagTint.color
            ]))
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, icon: ayuGramRowIcon(symbol, color: tint.color), title: title, attributedTitle: attributedTitle, label: "", sgDetailMaximumNumberOfLines: 8, additionalDetailLabel: text, sectionId: self.section, style: .blocks, disclosureStyle: .none, action: {
                arguments.choose(mode)
            })
        case let .note(text):
            return ItemListTextItem(presentationData: presentationData, text: .markdown(text), sectionId: self.section)
        }
    }
}

private func ayuBackgroundChoiceEntries(locale: String) -> [AyuBackgroundChoiceEntry] {
    return [
        .intro(i18n("Ayu.BackgroundChoice.Intro", locale)),
        .option(index: 0, mode: .location, symbol: "location.fill", tint: .blue, title: i18n("Ayu.BackgroundMode.Location", locale), tag: i18n("Ayu.BackgroundChoice.Location.Tag", locale), tagTint: .green, text: i18n("Ayu.BackgroundChoice.Location.Text", locale)),
        .option(index: 1, mode: .audio, symbol: "waveform", tint: .purple, title: i18n("Ayu.BackgroundMode.Audio", locale), tag: i18n("Ayu.BackgroundChoice.Audio.Tag", locale), tagTint: .orange, text: i18n("Ayu.BackgroundChoice.Audio.Text", locale)),
        .option(index: 2, mode: .off, symbol: "moon.zzz.fill", tint: .gray, title: i18n("Ayu.BackgroundChoice.Off", locale), tag: i18n("Ayu.BackgroundChoice.Off.Tag", locale), tagTint: .green, text: i18n("Ayu.BackgroundChoice.Off.Text", locale)),
        .note(i18n("Ayu.BackgroundChoice.Note", locale))
    ]
}

/// The question as a sheet. `completion` gets the picked mode once the sheet has started to close, and the answer is remembered:
/// a sheet that is swiped away without a pick is asked about again the next time the app opens.
public func ayuGramBackgroundChoiceController(context: AccountContext, completion: @escaping (AyuGramBackgroundMode) -> Void) -> ViewController {
    var dismissImpl: (() -> Void)?
    let arguments = AyuBackgroundChoiceArguments(choose: { mode in
        AyuGramBackgroundChoice.markAsked()
        dismissImpl?()
        completion(mode)
    })
    let signal = context.sharedContext.presentationData
    |> map { presentationData -> (ItemListControllerState, (ItemListNodeState, Any)) in
        let locale = presentationData.strings.baseLanguageCode
        let controllerState = ItemListControllerState(presentationData: ItemListPresentationData(presentationData), title: .text(i18n("Ayu.BackgroundMode", locale)), leftNavigationButton: nil, rightNavigationButton: nil, backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back))
        let listState = ItemListNodeState(presentationData: ItemListPresentationData(presentationData), entries: ayuBackgroundChoiceEntries(locale: locale), style: .blocks, animateChanges: false)
        return (controllerState, (listState, arguments))
    }
    let controller = ItemListController(context: context, state: signal)
    controller.navigationPresentation = .modal
    dismissImpl = { [weak controller] in
        controller?.dismiss(animated: true)
    }
    return controller
}

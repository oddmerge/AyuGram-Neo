import Foundation
import UIKit
import Display
import SwiftSignalKit
import AccountContext
import TelegramPresentationData
import PresentationDataUtils
import ItemListUI
import SGItemListUI
import SGSimpleSettings
import SGStrings

private enum AyuVideoSection: Int32 {
    case round, video
}

private enum AyuVideoToggle: Equatable {
    case roundFromGallery, roundHEVC, bestQuality, highBitrate
}

private enum AyuVideoPicker: Equatable {
    case roundQuality, roundFrameRate, roundBitrate
}

private final class AyuVideoArguments {
    let toggle: (AyuVideoToggle, Bool) -> Void
    let pick: (AyuVideoPicker) -> Void

    init(toggle: @escaping (AyuVideoToggle, Bool) -> Void, pick: @escaping (AyuVideoPicker) -> Void) {
        self.toggle = toggle
        self.pick = pick
    }
}

private enum AyuVideoEntry: ItemListNodeEntry {
    case header(id: Int, section: AyuVideoSection, text: String)
    case toggle(id: Int, section: AyuVideoSection, key: AyuVideoToggle, symbol: String, color: UIColor, title: String, subtitle: String?, value: Bool)
    case picker(id: Int, section: AyuVideoSection, key: AyuVideoPicker, symbol: String, color: UIColor, title: String, label: String)
    case footer(id: Int, section: AyuVideoSection, text: String)

    var section: ItemListSectionId {
        switch self {
        case let .header(_, section, _), let .footer(_, section, _):
            return section.rawValue
        case let .toggle(_, section, _, _, _, _, _, _):
            return section.rawValue
        case let .picker(_, section, _, _, _, _, _):
            return section.rawValue
        }
    }

    var stableId: Int {
        switch self {
        case let .header(id, _, _), let .footer(id, _, _):
            return id
        case let .toggle(id, _, _, _, _, _, _, _):
            return id
        case let .picker(id, _, _, _, _, _, _):
            return id
        }
    }

    static func ==(lhs: AyuVideoEntry, rhs: AyuVideoEntry) -> Bool {
        switch (lhs, rhs) {
        case let (.header(lid, _, ltext), .header(rid, _, rtext)), let (.footer(lid, _, ltext), .footer(rid, _, rtext)):
            return lid == rid && ltext == rtext
        case let (.toggle(lid, _, _, _, _, ltitle, lsubtitle, lvalue), .toggle(rid, _, _, _, _, rtitle, rsubtitle, rvalue)):
            return lid == rid && ltitle == rtitle && lsubtitle == rsubtitle && lvalue == rvalue
        case let (.picker(lid, _, _, _, _, ltitle, llabel), .picker(rid, _, _, _, _, rtitle, rlabel)):
            return lid == rid && ltitle == rtitle && llabel == rlabel
        default:
            return false
        }
    }

    static func <(lhs: AyuVideoEntry, rhs: AyuVideoEntry) -> Bool {
        return lhs.stableId < rhs.stableId
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let arguments = arguments as! AyuVideoArguments
        switch self {
        case let .header(_, _, text):
            return ItemListSectionHeaderItem(presentationData: presentationData, text: text, sectionId: self.section)
        case let .toggle(_, _, key, symbol, color, title, subtitle, value):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, icon: ayuGramRowIcon(symbol, color: color), title: title, text: subtitle, value: value, enabled: true, maximumNumberOfLines: 0, sectionId: self.section, style: .blocks, updated: { value in
                arguments.toggle(key, value)
            })
        case let .picker(_, _, key, symbol, color, title, label):
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, icon: ayuGramRowIcon(symbol, color: color), title: title, label: label, sectionId: self.section, style: .blocks, action: {
                arguments.pick(key)
            })
        case let .footer(_, _, text):
            return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: self.section)
        }
    }
}

private func ayuVideoQualityTitle(_ index: Int32, locale: String) -> String {
    switch index {
    case 1:
        return i18n("Ayu.Video.RoundMax", locale)
    default:
        return i18n("Ayu.Video.RoundStandard", locale)
    }
}

private func ayuVideoBitrateTitle(_ value: Int32, locale: String) -> String {
    if value <= 0 {
        return i18n("Ayu.Video.RoundBitrateAuto", locale)
    }
    return "\(value) " + i18n("Ayu.Video.RoundBitrateUnit", locale)
}

private func ayuVideoFrameRateTitle(_ value: Int32) -> String {
    return "\(value) fps"
}

private func ayuVideoEntries(data: PresentationData, video: AyuGramVideoSettings) -> [AyuVideoEntry] {
    let locale = data.strings.baseLanguageCode
    func s(_ key: String) -> String {
        return i18n(key, locale)
    }
    var entries: [AyuVideoEntry] = []
    entries.append(.header(id: 10, section: .round, text: s("Ayu.Video.RoundSection")))
    entries.append(.picker(id: 20, section: .round, key: .roundQuality, symbol: "circle.circle.fill", color: AyuTint.purple.color, title: s("Ayu.Video.RoundQuality"), label: ayuVideoQualityTitle(video.roundQualityIndex, locale: locale)))
    entries.append(.picker(id: 30, section: .round, key: .roundFrameRate, symbol: "speedometer", color: AyuTint.orange.color, title: s("Ayu.Video.RoundFrameRate"), label: ayuVideoFrameRateTitle(Int32(video.roundFps))))
    entries.append(.picker(id: 32, section: .round, key: .roundBitrate, symbol: "gauge", color: AyuTint.red.color, title: s("Ayu.Video.RoundBitrate"), label: ayuVideoBitrateTitle(video.roundBitrateOverride == nil ? 0 : video.roundBitrateMbps, locale: locale)))
    entries.append(.toggle(id: 34, section: .round, key: .roundHEVC, symbol: "cpu", color: AyuTint.indigo.color, title: s("Ayu.Video.RoundHEVC"), subtitle: s("Ayu.Video.RoundHEVCInfo"), value: video.roundHEVC))
    entries.append(.toggle(id: 40, section: .round, key: .roundFromGallery, symbol: "photo.on.rectangle.angled", color: AyuTint.blue.color, title: s("Ayu.Video.RoundFromGallery"), subtitle: s("Ayu.Video.RoundFromGalleryInfo"), value: video.roundFromGallery))
    entries.append(.footer(id: 50, section: .round, text: s("Ayu.Video.RoundFooter")))

    entries.append(.header(id: 100, section: .video, text: s("Ayu.Video.VideoSection")))
    entries.append(.toggle(id: 110, section: .video, key: .bestQuality, symbol: "film.fill", color: AyuTint.teal.color, title: s("Ayu.Video.BestQuality"), subtitle: s("Ayu.Video.BestQualityInfo"), value: video.videoBestQuality))
    entries.append(.toggle(id: 120, section: .video, key: .highBitrate, symbol: "waveform.path.ecg", color: AyuTint.green.color, title: s("Ayu.Video.HighBitrate"), subtitle: s("Ayu.Video.HighBitrateInfo"), value: video.videoHighBitrate))
    entries.append(.footer(id: 130, section: .video, text: s("Ayu.Video.VideoFooter")))
    return entries
}

public func ayuGramVideoSettingsController(context: AccountContext) -> ViewController {
    var presentController: ((ViewController) -> Void)?
    let changes = Signal<Int, NoError> { subscriber in
        subscriber.putNext(0)
        let observer = NotificationCenter.default.addObserver(forName: AyuGramSettings.didChange, object: nil, queue: .main) { _ in
            subscriber.putNext(0)
        }
        return ActionDisposable {
            NotificationCenter.default.removeObserver(observer)
        }
    }
    let arguments = AyuVideoArguments(toggle: { key, value in
        AyuGramSettings.shared.updateVideo { video in
            switch key {
            case .roundFromGallery:
                video.roundFromGallery = value
            case .roundHEVC:
                video.roundHEVC = value
            case .bestQuality:
                video.videoBestQuality = value
                if value {
                    UserDefaults.standard.set(NSNumber(value: 5), forKey: "TG_preferredVideoPreset_v0")
                }
            case .highBitrate:
                video.videoHighBitrate = value
            }
        }
    }, pick: { key in
        let data = context.sharedContext.currentPresentationData.with { $0 }
        let locale = data.strings.baseLanguageCode
        let video = AyuGramSettings.shared.video
        var options: [(title: String, selected: Bool, apply: () -> Void)] = []
        switch key {
        case .roundQuality:
            for index in 0 ..< Int32(AyuGramVideoSettings.roundSides.count) {
                options.append((title: ayuVideoQualityTitle(index, locale: locale), selected: index == video.roundQualityIndex, apply: {
                    AyuGramSettings.shared.updateVideo { $0.roundQuality = index }
                }))
            }
        case .roundFrameRate:
            for value in AyuGramVideoSettings.roundFrameRates {
                options.append((title: ayuVideoFrameRateTitle(value), selected: Double(value) == video.roundFps, apply: {
                    AyuGramSettings.shared.updateVideo { $0.roundFrameRate = value }
                }))
            }
        case .roundBitrate:
            let current: Int32 = video.roundBitrateOverride == nil ? 0 : video.roundBitrateMbps
            for value in AyuGramVideoSettings.roundBitrateChoices {
                options.append((title: ayuVideoBitrateTitle(value, locale: locale), selected: value == current, apply: {
                    AyuGramSettings.shared.updateVideo { $0.roundBitrateMbps = value }
                }))
            }
        }
        ayuPresentChoices(presentationData: data, present: { presentController?($0) }, options: options)
    })
    let signal = combineLatest(context.sharedContext.presentationData, changes)
    |> deliverOnMainQueue
    |> map { data, _ -> (ItemListControllerState, (ItemListNodeState, AyuVideoArguments)) in
        let entries = ayuVideoEntries(data: data, video: AyuGramSettings.shared.video)
        let state = ItemListControllerState(presentationData: ItemListPresentationData(data), title: .text(i18n("Ayu.Video.Title", data.strings.baseLanguageCode)), leftNavigationButton: nil, rightNavigationButton: nil, backNavigationButton: ItemListBackButton(title: data.strings.Common_Back))
        let listState = ItemListNodeState(presentationData: ItemListPresentationData(data), entries: entries, style: .blocks, animateChanges: true)
        return (state, (listState, arguments))
    }
    let controller = ItemListController(context: context, state: signal)
    presentController = { [weak controller] next in
        controller?.present(next, in: .window(.root))
    }
    return controller
}

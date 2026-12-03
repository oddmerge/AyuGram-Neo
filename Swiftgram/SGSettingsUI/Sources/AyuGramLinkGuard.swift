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

public func ayuGramPresentVulnerableNoticeIfNeeded(context: AccountContext) {
    guard AyuGramLinkSafety.isVulnerableSystem, !AyuGramLinkSafety.noticeShown else {
        return
    }
    AyuGramLinkSafety.noticeShown = true
    Queue.mainQueue().after(2.0, {
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        let locale = presentationData.strings.baseLanguageCode
        let alert = textAlertController(context: context, title: i18n("Ayu.Guard.NoticeTitle", locale), text: i18n("Ayu.Guard.NoticeText", locale, AyuGramLinkSafety.systemVersionText), actions: [
            TextAlertAction(type: .defaultAction, title: presentationData.strings.Common_OK, action: {})
        ], actionLayout: .vertical, dismissOnOutsideTap: false)
        context.sharedContext.mainWindow?.present(alert, on: .root)
    })
}

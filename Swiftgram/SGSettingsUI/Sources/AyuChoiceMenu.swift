import Foundation
import UIKit
import AsyncDisplayKit
import Display
import SwiftSignalKit
import ContextUI
import TelegramPresentationData
import ItemListUI

/// Opens the app's context menu — the same one a phone number uses — on the row that was just tapped.
func ayuPresentChoiceMenu(from environment: AyuSettingsEnvironment, options: [(title: String, selected: Bool, apply: () -> Void)], symbols: [String]) {
    ayuPresentChoices(presentationData: environment.presentationData, present: { environment.present($0) }, options: options, symbols: symbols)
}

/// A list of choices in the context menu, a check on the current one.
func ayuPresentChoices(presentationData: PresentationData, present: @escaping (ViewController) -> Void, options: [(title: String, selected: Bool, apply: () -> Void)], symbols: [String] = []) {
    let items: [ContextMenuItem] = options.enumerated().map { index, option in
        let symbol: String? = index < symbols.count ? symbols[index] : nil
        let selected = option.selected
        let apply = option.apply
        return .action(ContextMenuActionItem(text: option.title, icon: { theme in
            return symbol.flatMap { ayuMenuSymbol($0, theme.contextMenu.primaryColor) }
        }, additionalLeftIcon: { theme in
            return selected ? ayuMenuSymbol("checkmark", theme.contextMenu.primaryColor, pointSize: 15, weight: .semibold) : nil
        }, action: { controller, _ in
            if let controller {
                controller.dismiss(completion: apply)
            } else {
                apply()
            }
        }, accessibilityIsSelected: selected))
    }
    ayuPresentMenu(presentationData: presentationData, present: present, items: items)
}

/// One entry of an action menu.
struct AyuMenuAction {
    let title: String
    let symbol: String
    let destructive: Bool
    let apply: () -> Void

    init(_ title: String, symbol: String, destructive: Bool = false, apply: @escaping () -> Void) {
        self.title = title
        self.symbol = symbol
        self.destructive = destructive
        self.apply = apply
    }
}

/// What an action sheet used to be: the app's context menu on the row that was tapped, or in the middle of the screen when
/// nothing was tapped. The action runs once the menu has closed.
func ayuPresentActions(presentationData: PresentationData, present: @escaping (ViewController) -> Void, actions: [AyuMenuAction]) {
    let items: [ContextMenuItem] = actions.map { action in
        let symbol = action.symbol
        let destructive = action.destructive
        let apply = action.apply
        return .action(ContextMenuActionItem(text: action.title, textColor: destructive ? .destructive : .primary, icon: { theme in
            return ayuMenuSymbol(symbol, destructive ? theme.contextMenu.destructiveColor : theme.contextMenu.primaryColor)
        }, action: { controller, _ in
            if let controller {
                controller.dismiss(completion: apply)
            } else {
                apply()
            }
        }))
    }
    ayuPresentMenu(presentationData: presentationData, present: present, items: items)
}

/// The same menu, with the real badge drawn in front of each style name. The menu's own icon slot is 32pt wide,
/// which clips a badge, so the row is a custom item inside that menu rather than a second kind of sheet.
func ayuPresentBadgeMenu(from environment: AyuSettingsEnvironment, options: [(title: String, image: UIImage, selected: Bool, apply: () -> Void)]) {
    let items: [ContextMenuItem] = options.map { option in
        return .custom(AyuBadgeChoiceItem(title: option.title, image: option.image, selected: option.selected, apply: option.apply), false)
    }
    ayuPresentMenu(presentationData: environment.presentationData, present: { environment.present($0) }, items: items)
}

private func ayuPresentMenu(presentationData: PresentationData, present: (ViewController) -> Void, items: [ContextMenuItem]) {
    let source: ContextContentSource
    if let node = ItemListDisclosureItem.lastTappedNode, node.view.window != nil, CFAbsoluteTimeGetCurrent() - ItemListDisclosureItem.lastTappedTime < 2.0 {
        source = .reference(AyuChoiceReferenceSource(view: ayuTrailingAnchor(in: node.view)))
    } else {
        source = .location(AyuChoiceLocationSource())
    }
    ItemListDisclosureItem.lastTappedNode = nil
    let controller = makeContextController(presentationData: presentationData, source: source, items: .single(ContextController.Items(content: .list(items))))
    present(controller)
}

/// A small invisible view at the trailing edge of the row. The menu opens from it, so it hangs from the right edge,
/// next to the value it changes, instead of the middle of a row that is as wide as the screen.
private func ayuTrailingAnchor(in row: UIView) -> UIView {
    let tag = 0x41_59_4F
    row.viewWithTag(tag)?.removeFromSuperview()
    let width: CGFloat = 44.0
    let anchor = UIView(frame: CGRect(x: max(0.0, row.bounds.width - 16.0 - width), y: 0.0, width: width, height: row.bounds.height))
    anchor.tag = tag
    anchor.isUserInteractionEnabled = false
    anchor.backgroundColor = .clear
    row.addSubview(anchor)
    return anchor
}

private func ayuMenuSymbol(_ name: String, _ color: UIColor, pointSize: CGFloat = 20, weight: UIImage.SymbolWeight = .regular) -> UIImage? {
    let configuration = UIImage.SymbolConfiguration(pointSize: pointSize, weight: weight)
    return generateTintedImage(image: UIImage(systemName: name, withConfiguration: configuration), color: color)
}

private final class AyuChoiceReferenceSource: ContextReferenceContentSource {
    let keepInPlace: Bool = true
    private let view: UIView

    init(view: UIView) {
        self.view = view
    }

    func transitionInfo() -> ContextControllerReferenceViewInfo? {
        let frame = self.view.convert(self.view.bounds, to: nil)
        let position: ContextControllerReferenceViewInfo.ActionsPosition = frame.midY > mainWindowScreenBounds.midY ? .top : .bottom
        return ContextControllerReferenceViewInfo(referenceView: self.view, contentAreaInScreenSpace: mainWindowScreenBounds, actionsPosition: position, morphedActionsAlignment: .trailing)
    }
}

private final class AyuChoiceLocationSource: ContextLocationContentSource {
    func transitionInfo() -> ContextControllerLocationViewInfo? {
        let bounds = mainWindowScreenBounds
        return ContextControllerLocationViewInfo(location: CGPoint(x: bounds.midX, y: bounds.midY), contentAreaInScreenSpace: bounds)
    }
}

private final class AyuBadgeChoiceItem: ContextMenuCustomItem {
    let title: String
    let image: UIImage
    let selected: Bool
    let apply: () -> Void

    init(title: String, image: UIImage, selected: Bool, apply: @escaping () -> Void) {
        self.title = title
        self.image = image
        self.selected = selected
        self.apply = apply
    }

    func node(presentationData: PresentationData, getController: @escaping () -> ContextControllerProtocol?, actionSelected: @escaping (ContextMenuActionResult) -> Void) -> ContextMenuCustomNode {
        return AyuBadgeChoiceNode(presentationData: presentationData, getController: getController, title: self.title, image: self.image, selected: self.selected, apply: self.apply)
    }
}

private final class AyuBadgeChoiceNode: ASDisplayNode, ContextMenuCustomNode {
    private var presentationData: PresentationData
    private let getController: () -> ContextControllerProtocol?
    private let title: String
    private let image: UIImage
    private let selected: Bool
    private let apply: () -> Void
    private let highlight = UIView()
    private let badge = UIImageView()
    private let titleLabel = UILabel()
    private let check = UIImageView()

    init(presentationData: PresentationData, getController: @escaping () -> ContextControllerProtocol?, title: String, image: UIImage, selected: Bool, apply: @escaping () -> Void) {
        self.presentationData = presentationData
        self.getController = getController
        self.title = title
        self.image = image
        self.selected = selected
        self.apply = apply
        super.init()
        self.highlight.isUserInteractionEnabled = false
        self.badge.isUserInteractionEnabled = false
        self.titleLabel.isUserInteractionEnabled = false
        self.check.isUserInteractionEnabled = false
        self.badge.image = image
        self.badge.contentMode = .scaleAspectFit
        self.titleLabel.text = title
        self.titleLabel.font = .systemFont(ofSize: 17)
        self.titleLabel.lineBreakMode = .byTruncatingTail
        self.view.addSubview(self.highlight)
        self.view.addSubview(self.badge)
        self.view.addSubview(self.titleLabel)
        self.view.addSubview(self.check)
        self.applyTheme()
    }

    func updateTheme(presentationData: PresentationData) {
        self.presentationData = presentationData
        self.applyTheme()
    }

    private func applyTheme() {
        let color = self.presentationData.theme.contextMenu.primaryColor
        self.highlight.backgroundColor = self.presentationData.theme.contextMenu.itemHighlightedBackgroundColor
        self.highlight.alpha = 0
        self.titleLabel.textColor = color
        self.check.image = self.selected ? ayuMenuSymbol("checkmark", color, pointSize: 15, weight: .semibold) : nil
    }

    func updateLayout(constrainedWidth: CGFloat, constrainedHeight: CGFloat) -> (CGSize, (CGSize, ContainedViewLayoutTransition) -> Void) {
        let badgeSize = self.image.size
        let titleWidth = ceil((self.title as NSString).size(withAttributes: [.font: self.titleLabel.font as Any]).width)
        let contentWidth = 16 + badgeSize.width + 12 + titleWidth + 36
        let width = constrainedWidth > 0 ? min(contentWidth, constrainedWidth) : contentWidth
        let height = max(52, badgeSize.height + 16)
        return (CGSize(width: width, height: height), { [weak self] size, _ in
            guard let self else {
                return
            }
            self.highlight.frame = CGRect(origin: .zero, size: size)
            let badgeFrame = CGRect(x: 16, y: (size.height - badgeSize.height) / 2, width: badgeSize.width, height: badgeSize.height)
            self.badge.frame = badgeFrame
            let checkSide = self.check.image?.size ?? CGSize(width: 16, height: 16)
            self.check.frame = CGRect(x: size.width - 16 - checkSide.width, y: (size.height - checkSide.height) / 2, width: checkSide.width, height: checkSide.height)
            let titleX = badgeFrame.maxX + 12
            self.titleLabel.frame = CGRect(x: titleX, y: 0, width: max(0, self.check.frame.minX - titleX - 8), height: size.height)
        })
    }

    func canBeHighlighted() -> Bool {
        return true
    }

    func updateIsHighlighted(isHighlighted: Bool) {
        self.highlight.alpha = isHighlighted ? 1 : 0
    }

    func performAction() {
        let apply = self.apply
        if let controller = self.getController() {
            controller.dismiss(completion: apply)
        } else {
            apply()
        }
    }
}

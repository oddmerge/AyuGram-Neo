import Foundation
import UIKit
import Display
import SwiftSignalKit
import ItemListUI
import TelegramPresentationData

/// A quiet card for a screen that has nothing to list yet, or is still fetching it. A grey sentence in the
/// footer slot reads as a broken layout; this is a real row, with an icon and a line that says what to do.
final class AyuGramPlaceholderItem: ListViewItem, ItemListItem {
    let presentationData: ItemListPresentationData
    let symbol: String?
    let spinning: Bool
    let title: String
    let subtitle: String
    let sectionId: ItemListSectionId
    var isAlwaysPlain: Bool { true }

    init(presentationData: ItemListPresentationData, symbol: String?, spinning: Bool, title: String, subtitle: String, sectionId: ItemListSectionId) {
        self.presentationData = presentationData
        self.symbol = symbol
        self.spinning = spinning
        self.title = title
        self.subtitle = subtitle
        self.sectionId = sectionId
    }

    func nodeConfiguredForParams(async: @escaping (@escaping () -> Void) -> Void, params: ListViewItemLayoutParams, synchronousLoads: Bool, neighbors: ListViewItemNeighbors, completion: @escaping (ListViewItemNode, @escaping () -> (Signal<Void, NoError>?, (ListViewItemApply) -> Void)) -> Void) {
        Queue.mainQueue().async {
            let node = AyuGramPlaceholderNode()
            let layout = node.update(self, params: params)
            node.contentSize = layout.contentSize
            node.insets = layout.insets
            completion(node, { (nil, { _ in }) })
        }
    }

    func updateNode(async: @escaping (@escaping () -> Void) -> Void, node: @escaping () -> ListViewItemNode, params: ListViewItemLayoutParams, neighbors: ListViewItemNeighbors, animation: ListViewItemUpdateAnimation, completion: @escaping (ListViewItemNodeLayout, @escaping (ListViewItemApply) -> Void) -> Void) {
        Queue.mainQueue().async {
            guard let node = node() as? AyuGramPlaceholderNode else {
                return
            }
            completion(node.update(self, params: params), { _ in })
        }
    }
}

private final class AyuGramPlaceholderNode: ListViewItemNode {
    private let card = UIView()
    private let iconPlate = UIView()
    private let iconView = UIImageView()
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private var didAppear = false

    init() {
        super.init(layerBacked: false)
        card.isUserInteractionEnabled = false
        card.layer.cornerCurve = .continuous
        card.layer.cornerRadius = 26.0
        iconPlate.layer.cornerCurve = .continuous
        iconPlate.layer.cornerRadius = 22.0
        iconView.contentMode = .scaleAspectFit
        titleLabel.font = .systemFont(ofSize: 17.0, weight: .semibold)
        titleLabel.textAlignment = .center
        titleLabel.numberOfLines = 2
        subtitleLabel.font = .systemFont(ofSize: 14.0, weight: .regular)
        subtitleLabel.textAlignment = .center
        subtitleLabel.numberOfLines = 3
        view.addSubview(card)
        card.addSubview(iconPlate)
        iconPlate.addSubview(iconView)
        iconPlate.addSubview(spinner)
        card.addSubview(titleLabel)
        card.addSubview(subtitleLabel)
        card.isAccessibilityElement = true
    }

    func update(_ item: AyuGramPlaceholderItem, params: ListViewItemLayoutParams) -> ListViewItemNodeLayout {
        let theme = item.presentationData.theme
        let width = max(200.0, params.width - params.leftInset - params.rightInset - 32.0)
        card.backgroundColor = theme.list.itemBlocksBackgroundColor
        titleLabel.textColor = theme.list.itemPrimaryTextColor
        subtitleLabel.textColor = theme.list.itemSecondaryTextColor
        let accent = theme.list.itemAccentColor
        iconPlate.backgroundColor = accent.withAlphaComponent(0.12)
        iconView.tintColor = accent
        spinner.color = accent

        let spinning = item.spinning
        iconView.isHidden = spinning
        spinner.isHidden = !spinning
        if spinning {
            spinner.startAnimating()
        } else {
            spinner.stopAnimating()
        }
        if let symbol = item.symbol {
            iconView.image = UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 22.0, weight: .semibold))?.withRenderingMode(.alwaysTemplate)
        } else {
            iconView.image = nil
        }
        titleLabel.text = item.title
        subtitleLabel.text = item.subtitle

        let inset: CGFloat = 18.0
        let textWidth = width - inset * 2.0
        iconPlate.frame = CGRect(x: (width - 56.0) / 2.0, y: 20.0, width: 56.0, height: 56.0)
        iconView.frame = iconPlate.bounds.insetBy(dx: 14.0, dy: 14.0)
        spinner.center = CGPoint(x: 28.0, y: 28.0)
        let titleSize = titleLabel.sizeThatFits(CGSize(width: textWidth, height: 60.0))
        titleLabel.frame = CGRect(x: inset, y: iconPlate.frame.maxY + 12.0, width: textWidth, height: ceil(titleSize.height))
        let subtitleSize = subtitleLabel.sizeThatFits(CGSize(width: textWidth, height: 80.0))
        subtitleLabel.frame = CGRect(x: inset, y: titleLabel.frame.maxY + 4.0, width: textWidth, height: ceil(subtitleSize.height))
        let cardHeight = subtitleLabel.frame.maxY + 20.0
        card.frame = CGRect(x: params.leftInset + 16.0, y: 8.0, width: width, height: cardHeight)
        card.accessibilityLabel = [item.title, item.subtitle].filter { !$0.isEmpty }.joined(separator: ". ")

        if !self.didAppear && !item.spinning {
            self.didAppear = true
            card.alpha = 0.0
            card.transform = CGAffineTransform(translationX: 0.0, y: 10.0)
            UIView.animate(withDuration: 0.45, delay: 0.02, usingSpringWithDamping: 0.82, initialSpringVelocity: 0.4, options: [.allowUserInteraction], animations: {
                self.card.alpha = 1.0
                self.card.transform = .identity
            })
        }
        return ListViewItemNodeLayout(contentSize: CGSize(width: params.width, height: cardHeight + 16.0), insets: .zero)
    }
}

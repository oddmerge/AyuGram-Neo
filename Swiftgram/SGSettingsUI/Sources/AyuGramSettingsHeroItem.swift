import Foundation
import UIKit
import Display
import SwiftSignalKit
import ItemListUI
import AppBundle

/// Rounded, Settings-style icon (the drawing lives in Display, shared with the stock lists).
func ayuGramRowIcon(_ symbol: String, color: UIColor) -> UIImage {
    return ayuGramRowIconTile(symbol: symbol, color: color)
}

/// The card at the top of the AyuGram hub (see AyuGramHeroCardView): the list only hosts it.
final class AyuGramSettingsHeroItem: ListViewItem, ItemListItem {
    let data: ItemListPresentationData
    let hero: AyuSettingsHero
    let sectionId: ItemListSectionId
    var isAlwaysPlain: Bool { true }

    init(data: ItemListPresentationData, hero: AyuSettingsHero, sectionId: ItemListSectionId) {
        self.data = data
        self.hero = hero
        self.sectionId = sectionId
    }

    func nodeConfiguredForParams(async: @escaping (@escaping () -> Void) -> Void, params: ListViewItemLayoutParams, synchronousLoads: Bool, neighbors: ListViewItemNeighbors, completion: @escaping (ListViewItemNode, @escaping () -> (Signal<Void, NoError>?, (ListViewItemApply) -> Void)) -> Void) {
        Queue.mainQueue().async {
            let node = AyuGramSettingsHeroNode()
            let layout = node.update(self, params: params)
            node.contentSize = layout.contentSize
            node.insets = layout.insets
            completion(node, { (nil, { _ in }) })
        }
    }

    func updateNode(async: @escaping (@escaping () -> Void) -> Void, node: @escaping () -> ListViewItemNode, params: ListViewItemLayoutParams, neighbors: ListViewItemNeighbors, animation: ListViewItemUpdateAnimation, completion: @escaping (ListViewItemNodeLayout, @escaping (ListViewItemApply) -> Void) -> Void) {
        Queue.mainQueue().async {
            guard let node = node() as? AyuGramSettingsHeroNode else { return }
            completion(node.update(self, params: params), { _ in })
        }
    }
}

private final class AyuGramSettingsHeroNode: ListViewItemNode {
    private let card = AyuGramHeroCardView(frame: .zero)

    init() {
        super.init(layerBacked: false)
        self.view.addSubview(self.card)
    }

    func update(_ item: AyuGramSettingsHeroItem, params: ListViewItemLayoutParams) -> ListViewItemNodeLayout {
        let width = max(200.0, params.width - params.leftInset - params.rightInset - 32.0)
        let height = self.card.update(hero: item.hero, width: width, animated: false)
        self.card.frame = CGRect(x: params.leftInset + 16.0, y: 8.0, width: width, height: height)
        return ListViewItemNodeLayout(contentSize: CGSize(width: params.width, height: height + 18.0), insets: .zero)
    }
}

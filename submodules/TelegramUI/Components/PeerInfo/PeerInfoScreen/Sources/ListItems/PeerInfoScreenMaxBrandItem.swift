import Foundation
import UIKit
import AsyncDisplayKit
import Display
import TelegramPresentationData
import AccountContext

/// A picture centred in a card of the settings list: the "госуслуги" mark above MAX's Digital ID row.
final class PeerInfoScreenMaxBrandItem: PeerInfoScreenItem {
    let id: AnyHashable
    let image: UIImage

    init(id: AnyHashable, image: UIImage) {
        self.id = id
        self.image = image
    }

    func node() -> PeerInfoScreenItemNode {
        return PeerInfoScreenMaxBrandItemNode()
    }
}

private final class PeerInfoScreenMaxBrandItemNode: PeerInfoScreenItemNode {
    private let imageNode: ASImageNode
    private let maskNode: ASImageNode

    override init() {
        self.imageNode = ASImageNode()
        self.imageNode.displaysAsynchronously = false
        self.imageNode.displayWithoutProcessing = true
        self.imageNode.isUserInteractionEnabled = false

        self.maskNode = ASImageNode()
        self.maskNode.isUserInteractionEnabled = false

        super.init()

        self.addSubnode(self.imageNode)
        self.addSubnode(self.maskNode)
    }

    override func update(context: AccountContext, width: CGFloat, safeInsets: UIEdgeInsets, presentationData: PresentationData, item: PeerInfoScreenItem, topItem: PeerInfoScreenItem?, bottomItem: PeerInfoScreenItem?, hasCorners: Bool, transition: ContainedViewLayoutTransition) -> CGFloat {
        guard let item = item as? PeerInfoScreenMaxBrandItem else {
            return 10.0
        }
        self.imageNode.image = item.image
        let size = item.image.size
        transition.updateFrame(node: self.imageNode, frame: CGRect(origin: CGPoint(x: floorToScreenPixels((width - size.width) / 2.0), y: 22.0), size: size))
        let height = size.height + 22.0 + 8.0
        // The card's corners, as every other row of a section draws them: this row opens the card, so it rounds the top.
        let hasCorners = hasCorners && (topItem == nil || bottomItem == nil)
        let hasTopCorners = hasCorners && topItem == nil
        let hasBottomCorners = hasCorners && bottomItem == nil
        self.maskNode.image = hasCorners ? PresentationResourcesItemList.cornersImage(presentationData.theme, top: hasTopCorners, bottom: hasBottomCorners, glass: true) : nil
        self.maskNode.frame = CGRect(origin: CGPoint(x: safeInsets.left, y: 0.0), size: CGSize(width: width - safeInsets.left - safeInsets.right, height: height))
        return height
    }
}

import Foundation
import CoreGraphics
import UIKitFoundationShims

// Optional delegate requirements that return items. A probe can't make up an array, so these defaults
// return none and tell the probe the conformer lacks the method (no items are added, as on iOS).

extension UIDragInteractionDelegate {
    public func dragInteraction(_ interaction: UIDragInteraction, itemsForAddingTo session: any UIDragSession, withTouchAt point: CGPoint) -> [UIDragItem] {
        _optionalRequirementProposal([])
    }
}

extension UITableViewDragDelegate {
    public func tableView(_ tableView: UITableView, itemsForAddingTo session: any UIDragSession, at indexPath: IndexPath, point: CGPoint) -> [UIDragItem] {
        _optionalRequirementProposal([])
    }
}

extension UICollectionViewDragDelegate {
    public func collectionView(_ collectionView: UICollectionView, itemsForAddingTo session: any UIDragSession, at indexPath: IndexPath, point: CGPoint) -> [UIDragItem] {
        _optionalRequirementProposal([])
    }
}

extension UITextDragDelegate {
    public func textDraggableView(_ textDraggableView: any UIView & UITextDraggable, itemsForDrag dragRequest: any UITextDragRequest) -> [UIDragItem] {
        _optionalRequirementProposal(dragRequest.suggestedItems)
    }
}

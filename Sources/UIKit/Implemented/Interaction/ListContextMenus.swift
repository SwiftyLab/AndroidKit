import Foundation
import CoreGraphics
import QuartzCore
import UIKitFoundationShims
import FoundationNetworking
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport

/// Context menus for table and collection view rows: each list has a context menu interaction whose
/// delegate asks the list's delegate (`tableView(_:contextMenuConfigurationForRowAt:point:)`,
/// `collectionView(_:contextMenuConfigurationForItemsAt:point:)`), lifts the row's cell, and reports
/// `willDisplayContextMenu`, `willEndContextMenuInteraction` and `willPerformPreviewActionForMenuWith`.
/// Lists whose delegate offers no menu are unaffected: the long press never begins.
final class _ListContextMenu: NSObject, UIContextMenuInteractionDelegate {
    private weak var list: UIScrollView?
    private var indexPath: IndexPath?

    static func install(on list: UIScrollView) {
        let delegate = _ListContextMenu()
        delegate.list = list
        let interaction = UIContextMenuInteraction(delegate: delegate)
        interaction._retainedDelegate = delegate
        list.addInteraction(interaction)
    }

    private var table: UITableView? { list as? UITableView }
    private var collection: UICollectionView? { list as? UICollectionView }

    func contextMenuInteraction(_ interaction: UIContextMenuInteraction, configurationForMenuAtLocation location: CGPoint) -> UIContextMenuConfiguration? {
        indexPath = nil
        if let table, let d = table.delegate as? any UITableViewDelegate, let ip = table.indexPathForRow(at: location) {
            indexPath = ip
            return d.tableView(table, contextMenuConfigurationForRowAt: ip, point: location)
        }
        if let collection, let d = collection.delegate as? any UICollectionViewDelegate, let ip = collection.indexPathForItem(at: location) {
            indexPath = ip
            return d.collectionView(collection, contextMenuConfigurationForItemsAt: [ip], point: location)
                ?? d.collectionView(collection, contextMenuConfigurationForItemAt: ip, point: location)
        }
        return nil
    }

    func contextMenuInteraction(_ interaction: UIContextMenuInteraction, previewForHighlightingMenuWithConfiguration configuration: UIContextMenuConfiguration) -> UITargetedPreview? {
        if let table, let d = table.delegate as? any UITableViewDelegate {
            if let preview = d.tableView(table, previewForHighlightingContextMenuWithConfiguration: configuration) { return preview }
            if let ip = indexPath, let cell = table.cellForRow(at: ip) { return UITargetedPreview(view: cell) }
        }
        if let collection, let d = collection.delegate as? any UICollectionViewDelegate {
            if let ip = indexPath, let preview = d.collectionView(collection, contextMenuConfiguration: configuration, highlightPreviewForItemAt: ip) { return preview }
            if let preview = d.collectionView(collection, previewForHighlightingContextMenuWithConfiguration: configuration) { return preview }
            if let ip = indexPath, let cell = collection.cellForItem(at: ip) { return UITargetedPreview(view: cell) }
        }
        return nil
    }

    func contextMenuInteraction(_ interaction: UIContextMenuInteraction, willDisplayMenuFor configuration: UIContextMenuConfiguration, animator: (any UIContextMenuInteractionAnimating)?) {
        if let table, let d = table.delegate as? any UITableViewDelegate { d.tableView(table, willDisplayContextMenu: configuration, animator: animator) }
        if let collection, let d = collection.delegate as? any UICollectionViewDelegate {
            d.collectionView(collection, willDisplayContextMenu: configuration, animator: animator)
        }
    }

    func contextMenuInteraction(_ interaction: UIContextMenuInteraction, willEndFor configuration: UIContextMenuConfiguration, animator: (any UIContextMenuInteractionAnimating)?) {
        if let table, let d = table.delegate as? any UITableViewDelegate { d.tableView(table, willEndContextMenuInteraction: configuration, animator: animator) }
        if let collection, let d = collection.delegate as? any UICollectionViewDelegate {
            d.collectionView(collection, willEndContextMenuInteraction: configuration, animator: animator)
        }
    }

    func contextMenuInteraction(_ interaction: UIContextMenuInteraction, willPerformPreviewActionForMenuWith configuration: UIContextMenuConfiguration, animator: any UIContextMenuInteractionCommitAnimating) {
        if let table, let d = table.delegate as? any UITableViewDelegate { d.tableView(table, willPerformPreviewActionForMenuWith: configuration, animator: animator) }
        if let collection, let d = collection.delegate as? any UICollectionViewDelegate {
            d.collectionView(collection, willPerformPreviewActionForMenuWith: configuration, animator: animator)
        }
    }
}

extension UITableView {
    /// The interaction that shows the rows' context menus (from the delegate's `contextMenuConfiguration…`).
    public var contextMenuInteraction: UIContextMenuInteraction? { _ListContextMenu.interaction(of: self) }
}

extension UICollectionView {
    /// The interaction that shows the items' context menus (from the delegate's `contextMenuConfiguration…`).
    public var contextMenuInteraction: UIContextMenuInteraction? { _ListContextMenu.interaction(of: self) }
}

extension _ListContextMenu {
    static func interaction(of list: UIScrollView) -> UIContextMenuInteraction? {
        list.interactions.lazy.compactMap { $0 as? UIContextMenuInteraction }.first { $0._retainedDelegate is _ListContextMenu }
    }
}

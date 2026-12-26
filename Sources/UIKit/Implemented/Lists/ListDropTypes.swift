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

// MARK: - Proposals

/// A table's drop proposal: the operation, and whether the drop goes between rows (a gap opens at the
/// destination) or onto the row under the finger (it highlights).
@preconcurrency @MainActor open class UITableViewDropProposal: UIDropProposal {
    private var _intent: UITableViewDropProposal.Intent = .unspecified

    public init(operation: UIDropOperation, intent: UITableViewDropProposal.Intent) {
        _intent = intent
        super.init(operation: operation)
    }

    public override init(operation: UIDropOperation) { super.init(operation: operation) }

    open var intent: UITableViewDropProposal.Intent { _intent }

    // MARK: @generated stubs begin UITableViewDropProposal
    // MARK: @generated stubs end
}

/// A collection view's drop proposal: the operation, and whether the drop goes between items or into one.
@preconcurrency @MainActor open class UICollectionViewDropProposal: UIDropProposal {
    private var _intent: UICollectionViewDropProposal.Intent = .unspecified

    public init(operation: UIDropOperation, intent: UICollectionViewDropProposal.Intent) {
        _intent = intent
        super.init(operation: operation)
    }

    public override init(operation: UIDropOperation) { super.init(operation: operation) }

    open var intent: UICollectionViewDropProposal.Intent { _intent }

    // MARK: @generated stubs begin UICollectionViewDropProposal
    // MARK: @generated stubs end
}

// MARK: - Placeholders

/// A row shown while its content loads (a drop whose data arrives later): a cell of the reuse identifier,
/// configured by `cellUpdateHandler`, at `insertionIndexPath`, until the placeholder's context commits or
/// deletes it.
@preconcurrency @MainActor open class UITableViewPlaceholder: NSObject {
    let _insertionIndexPath: IndexPath
    let _reuseIdentifier: String
    let _rowHeight: CGFloat

    public init(insertionIndexPath: IndexPath, reuseIdentifier: String, rowHeight: CGFloat) {
        _insertionIndexPath = insertionIndexPath
        _reuseIdentifier = reuseIdentifier
        _rowHeight = rowHeight
        super.init()
    }

    public override convenience init() { self.init(insertionIndexPath: IndexPath(row: 0, section: 0), reuseIdentifier: "", rowHeight: 44) }

    open var cellUpdateHandler: ((UITableViewCell) -> Void)?

    // MARK: @generated stubs begin UITableViewPlaceholder
    // MARK: @generated stubs end
}

@preconcurrency @MainActor open class UITableViewDropPlaceholder: UITableViewPlaceholder {
    open var previewParametersProvider: ((UITableViewCell) -> UIDragPreviewParameters?)?

    // MARK: @generated stubs begin UITableViewDropPlaceholder
    // MARK: @generated stubs end
}

/// An item shown while its content loads; see `UITableViewPlaceholder`.
@preconcurrency @MainActor open class UICollectionViewPlaceholder: NSObject {
    let _insertionIndexPath: IndexPath
    let _reuseIdentifier: String

    public init(insertionIndexPath: IndexPath, reuseIdentifier: String) {
        _insertionIndexPath = insertionIndexPath
        _reuseIdentifier = reuseIdentifier
        super.init()
    }

    public override convenience init() { self.init(insertionIndexPath: IndexPath(item: 0, section: 0), reuseIdentifier: "") }

    open var cellUpdateHandler: ((UICollectionViewCell) -> Void)?

    // MARK: @generated stubs begin UICollectionViewPlaceholder
    // MARK: @generated stubs end
}

@preconcurrency @MainActor open class UICollectionViewDropPlaceholder: UICollectionViewPlaceholder {
    open var previewParametersProvider: ((UICollectionViewCell) -> UIDragPreviewParameters?)?

    // MARK: @generated stubs begin UICollectionViewDropPlaceholder
    // MARK: @generated stubs end
}

// MARK: - Deprecated row actions

/// The iOS 8 row action: shown as a swipe action (`UIContextualAction`) when the delegate's
/// `editActionsForRowAt` gives some and `trailingSwipeActionsConfigurationForRowAt` doesn't.
@preconcurrency @MainActor open class UITableViewRowAction: NSObject {
    private let _style: UITableViewRowAction.Style
    let _handler: (UITableViewRowAction, IndexPath) -> Void

    init(_style style: UITableViewRowAction.Style, title: String?, handler: @escaping (UITableViewRowAction, IndexPath) -> Void) {
        _style = style
        _handler = handler
        self.title = title
        super.init()
    }

    public convenience init(style: UITableViewRowAction.Style, title: String?, handler: @escaping (UITableViewRowAction, IndexPath) -> Void) {
        self.init(_style: style, title: title, handler: handler)
    }

    public override convenience init() { self.init(_style: .default, title: nil, handler: { _, _ in }) }

    open var style: UITableViewRowAction.Style { _style }
    open var title: String?
    /// Nil: red for the default (destructive) style, gray for `.normal`.
    open var backgroundColor: UIColor?
    /// Kept; swipe actions draw solid colors.
    open var backgroundEffect: UIVisualEffect?

    /// The swipe action that stands in for this row action on a row.
    func _contextualAction(for indexPath: IndexPath) -> UIContextualAction {
        // The swipe action keeps the row action alive: delegates make row actions afresh each time and
        // don't hold on to them.
        let action = UIContextualAction(style: _style == .normal ? .normal : .destructive, title: title) { _, _, done in
            self._handler(self, indexPath)
            done(true)
        }
        action.backgroundColor = backgroundColor ?? (_style == .normal ? .systemGray : .systemRed)
        return action
    }

    // MARK: @generated stubs begin UITableViewRowAction
    // MARK: @generated stubs end
}

extension UITableViewRowAction.Style {
    public static var destructive: UITableViewRowAction.Style { .default }
}

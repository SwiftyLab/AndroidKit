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

// MARK: - Items

/// One thing being dragged: its data (the item provider), an optional in-app object, and how its preview
/// looks once it has left the view it was lifted from.
@preconcurrency @MainActor open class UIDragItem: NSObject {
    private let _itemProvider: NSItemProvider

    public init(itemProvider: NSItemProvider) {
        _itemProvider = itemProvider
        super.init()
    }

    public override convenience init() { self.init(itemProvider: NSItemProvider()) }

    open var itemProvider: NSItemProvider { _itemProvider }
    /// Only seen inside this app (by a drop in the app's own views).
    open var localObject: Any?
    /// The preview the item shows while it's dragged; nil keeps the lifted one.
    open var previewProvider: (() -> UIDragPreview?)? {
        didSet { _session?._previewProviderChanged(self) }
    }

    /// Asks the drop destination again for the item's drop preview (a list placeholder's cell).
    open func setNeedsDropPreviewUpdate() { _needsDropPreviewUpdate = true }

    var _needsDropPreviewUpdate = false
    weak var _session: _DragSession?
    /// The view the item was lifted from, and where its lifted preview sat in the window.
    weak var _sourceView: UIView?
    var _liftedPreview: UITargetedDragPreview?
    /// A table or collection view's index path, when the item came from one.
    var _sourceIndexPath: IndexPath?
    weak var _sourceList: UIScrollView?

    // MARK: @generated stubs begin UIDragItem
    // MARK: @generated stubs end
}

// MARK: - Previews

/// What an item looks like while it's dragged, away from where it was lifted.
@preconcurrency @MainActor open class UIDragPreview: NSObject {
    private let _view: UIView
    private let _parameters: UIDragPreviewParameters

    public init(view: UIView, parameters: UIDragPreviewParameters) {
        _view = view
        _parameters = parameters
        super.init()
    }

    public convenience init(view: UIView) { self.init(view: view, parameters: UIDragPreviewParameters()) }

    public convenience init(for url: URL) { self.init(for: url, title: nil) }

    /// A link's standard preview: a rounded card with the title (if any) over the URL.
    public convenience init(for url: URL, title: String?) {
        self.init(view: _UIDragLinkPreviewView(url: url, title: title), parameters: _UIDragLinkPreviewView.parameters(title: title))
    }

    public override convenience init() { self.init(view: UIView()) }

    open var view: UIView { _view }
    open var parameters: UIDragPreviewParameters { _parameters }

    // MARK: @generated stubs begin UIDragPreview
    // MARK: @generated stubs end
}

/// A drag preview placed in a container: where an item lifts from, or where it lands or returns to.
@preconcurrency @MainActor open class UITargetedDragPreview: UITargetedPreview {
    public convenience init(for url: URL, target: UIDragPreviewTarget) {
        self.init(for: url, title: nil, target: target)
    }

    public convenience init(for url: URL, title: String?, target: UIDragPreviewTarget) {
        self.init(view: _UIDragLinkPreviewView(url: url, title: title), parameters: _UIDragLinkPreviewView.parameters(title: title), target: target)
    }

    @discardableResult open func retargetedPreview(with newTarget: UIDragPreviewTarget) -> UITargetedDragPreview {
        UITargetedDragPreview(view: view, parameters: parameters, target: newTarget)
    }

    // MARK: @generated stubs begin UITargetedDragPreview
    // MARK: @generated stubs end
}

/// The card `UIDragPreview(for:title:)` shows for a link.
final class _UIDragLinkPreviewView: UIView {
    init(url: URL, title: String?) {
        let width: CGFloat = 240
        super.init(frame: CGRect(x: 0, y: 0, width: width, height: Self.height(title: title)))
        backgroundColor = .secondarySystemBackground
        layer.cornerRadius = 10
        var y: CGFloat = 8
        if let title {
            let label = UILabel(frame: CGRect(x: 12, y: y, width: width - 24, height: 22))
            label.text = title
            label.font = .boldSystemFont(ofSize: 15)
            label.textColor = .label
            addSubview(label)
            y += 22
        }
        let link = UILabel(frame: CGRect(x: 12, y: title == nil ? 12 : y, width: width - 24, height: 20))
        link.text = url.host ?? url.absoluteString
        link.font = .systemFont(ofSize: 13)
        link.textColor = .secondaryLabel
        addSubview(link)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) isn't supported") }

    static func height(title: String?) -> CGFloat { title == nil ? 44 : 60 }

    /// The card's rounded shape (shorter without a title).
    static func parameters(title: String?) -> UIDragPreviewParameters {
        let p = UIDragPreviewParameters()
        p.visiblePath = UIBezierPath(roundedRect: CGRect(x: 0, y: 0, width: 240, height: height(title: title)), cornerRadius: 10)
        return p
    }
}

// MARK: - Drop proposals

/// What a drop destination would do with the session where it is now.
@preconcurrency @MainActor open class UIDropProposal: NSObject {
    private let _operation: UIDropOperation

    public init(operation: UIDropOperation) {
        _operation = operation
        super.init()
    }

    public override convenience init() { self.init(operation: .cancel) }

    open var operation: UIDropOperation { _operation }
    /// Asks for precise placement: the drop point sits above the finger, as on iOS.
    open var isPrecise = false
    open var prefersFullSizePreview = false

    // MARK: @generated stubs begin UIDropProposal
    // MARK: @generated stubs end
}

// MARK: - Animators

/// The animator drag and drop hands delegates: their animations run alongside the lift, drop or cancel,
/// and completions once it's done.
final class _DragAnimator: NSObject, UIDragAnimating {
    private var animations: [() -> Void] = []
    private var completions: [(UIViewAnimatingPosition) -> Void] = []

    func addAnimations(_ animations: @escaping () -> Void) { self.animations.append(animations) }
    func addCompletion(_ completion: @escaping (UIViewAnimatingPosition) -> Void) { completions.append(completion) }

    /// The delegates' animations, to run inside the system's own animation block.
    func runAnimations() {
        let pending = animations
        animations = []
        for a in pending { a() }
    }

    func runCompletions(_ position: UIViewAnimatingPosition = .end) {
        let pending = completions
        completions = []
        for c in pending { c(position) }
    }
}

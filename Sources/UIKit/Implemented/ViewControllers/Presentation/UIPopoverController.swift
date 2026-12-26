import Foundation
import CoreGraphics
import QuartzCore
import UIKitFoundationShims
import UIKitPlatform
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

/// The deprecated popover controller, mapped onto popover presentation (as iOS 9 and later do): presenting
/// it presents the content view controller with `.popover` from the key window's frontmost controller,
/// anchored to the rect or bar button item. In compact widths the popover adapts to a sheet, as popover
/// presentations do, unless the content controller's presentation delegate says otherwise.
@preconcurrency @MainActor open class UIPopoverController: NSObject, UIAppearanceContainer {
    private var _content: UIViewController
    private var _contentSize: CGSize = .zero
    open weak var delegate: (any UIPopoverControllerDelegate)?
    open var passthroughViews: [UIView]? { didSet { _popover?.passthroughViews = passthroughViews } }
    open var backgroundColor: UIColor? { didSet { _popover?.backgroundColor = backgroundColor } }
    open var layoutMargins = UIEdgeInsets(top: 10, left: 10, bottom: 10, right: 10) {
        didSet { _popover?.popoverLayoutMargins = layoutMargins }
    }
    /// A `UIPopoverBackgroundView` subclass that draws the popover's background and arrow.
    open var backgroundViewClass: AnyClass?
    private var _relay: _PopoverControllerRelay?

    public init(contentViewController viewController: UIViewController) {
        _content = viewController
        super.init()
    }

    public override convenience init() { self.init(contentViewController: UIViewController()) }

    open var contentViewController: UIViewController {
        get { _content }
        set { setContentView(newValue, animated: false) }
    }

    open func setContentView(_ viewController: UIViewController, animated: Bool) {
        guard viewController !== _content else { return }
        let wasVisible = isPopoverVisible
        if wasVisible, let anchor = _lastAnchor {
            _content.dismiss(animated: false)
            _content = viewController
            _present(anchor, animated: false)
        } else {
            _content = viewController
        }
    }

    /// The content's size: its `preferredContentSize` unless set here, which the popover follows.
    open var contentSize: CGSize {
        get { _contentSize == .zero ? _content.preferredContentSize : _contentSize }
        set { setContentSize(newValue, animated: false) }
    }

    open func setContentSize(_ size: CGSize, animated: Bool) {
        _contentSize = size
        _content.preferredContentSize = size
        _popover?.containerView?.setNeedsLayout()
    }

    open var arrowDirection: UIPopoverArrowDirection { isPopoverVisible ? (_popover?.arrowDirection ?? .unknown) : .unknown }

    open var isPopoverVisible: Bool { _content.presentingViewController != nil && !_content.isBeingDismissed }

    private var _popover: UIPopoverPresentationController? {
        _content.presentingViewController != nil ? _content.popoverPresentationController : nil
    }

    private enum Anchor {
        case rect(CGRect, UIView, UIPopoverArrowDirection)
        case item(UIBarButtonItem, UIPopoverArrowDirection)
    }
    private var _lastAnchor: Anchor?

    open func present(from rect: CGRect, in view: UIView, permittedArrowDirections arrowDirections: UIPopoverArrowDirection, animated: Bool) {
        _present(.rect(rect, view, arrowDirections), animated: animated)
    }

    open func present(from item: UIBarButtonItem, permittedArrowDirections arrowDirections: UIPopoverArrowDirection, animated: Bool) {
        _present(.item(item, arrowDirections), animated: animated)
    }

    private func _present(_ anchor: Anchor, animated: Bool) {
        _lastAnchor = anchor
        let presenter: UIViewController?
        switch anchor {
        case let .rect(_, view, _): presenter = view._owningViewController ?? Self._frontmost()
        case .item: presenter = Self._frontmost()
        }
        guard let presenter else {
            Platforms.current?.log(.warning, "UIKit: UIPopoverController has no view controller to present from")
            return
        }
        _content.modalPresentationStyle = .popover
        if _contentSize != .zero { _content.preferredContentSize = _contentSize }
        guard let popover = _content.popoverPresentationController else { return }
        switch anchor {
        case let .rect(rect, view, directions):
            popover.sourceView = view
            popover.sourceRect = rect
            popover.permittedArrowDirections = directions
        case let .item(item, directions):
            popover.barButtonItem = item
            popover.permittedArrowDirections = directions
        }
        popover.passthroughViews = passthroughViews
        popover.backgroundColor = backgroundColor
        popover.popoverLayoutMargins = layoutMargins
        popover.popoverBackgroundViewClass = backgroundViewClass as? any UIPopoverBackgroundViewMethods.Type
        let relay = _PopoverControllerRelay(owner: self)
        _relay = relay
        popover.delegate = relay
        presenter.present(_content, animated: animated)
    }

    /// Dismisses the popover without telling the delegate, as on iOS.
    open func dismiss(animated: Bool) {
        guard isPopoverVisible else { return }
        _content.dismiss(animated: animated)
    }

    static func _frontmost() -> UIViewController? {
        guard var vc = UIApplication._shared?.keyWindow?.rootViewController else { return nil }
        while let presented = vc.presentedViewController, !presented.isBeingDismissed { vc = presented }
        return vc
    }

    fileprivate func _shouldDismiss() -> Bool {
        guard let delegate else { return true }
        return _OptionalRequirement.probe({ delegate.popoverControllerShouldDismissPopover(self) }) ?? true
    }

    fileprivate func _didDismiss() { delegate?.popoverControllerDidDismissPopover(self) }
}

/// Relays the popover presentation's delegate calls to the popover controller's delegate, and keeps the
/// popover in compact widths too (a `UIPopoverController` was iPad-only, and always a popover there).
@MainActor final class _PopoverControllerRelay: NSObject, UIPopoverPresentationControllerDelegate {
    weak var owner: UIPopoverController?
    init(owner: UIPopoverController) { self.owner = owner }

    func adaptivePresentationStyle(for controller: UIPresentationController, traitCollection: UITraitCollection) -> UIModalPresentationStyle { .none }

    func popoverPresentationControllerShouldDismissPopover(_ popoverPresentationController: UIPopoverPresentationController) -> Bool {
        owner?._shouldDismiss() ?? true
    }

    func popoverPresentationControllerDidDismissPopover(_ popoverPresentationController: UIPopoverPresentationController) {
        owner?._didDismiss()
    }
}

extension UIView {
    /// The view controller whose view holds this view, if any.
    var _owningViewController: UIViewController? {
        var v: UIView? = self
        while let current = v {
            if let vc = current._viewController { return vc }
            v = current.superview
        }
        return nil
    }
}

// MARK: - Custom popover backgrounds

/// Draws a popover's background and arrow, for `popoverBackgroundViewClass`. Subclasses override
/// `arrowHeight()`, `arrowBase()` and `contentViewInsets()`, and lay out their arrow from `arrowDirection` and
/// `arrowOffset` (the arrow's distance from the middle of its edge). The popover makes the view with
/// `init(frame:)`, so a subclass that declares initializers must override that one.
open class UIPopoverBackgroundView: UIView, UIPopoverBackgroundViewMethods {
    public required override init(frame: CGRect) { super.init(frame: frame) }
    public required init?(coder: NSCoder) { super.init(coder: coder) }

    open var arrowDirection: UIPopoverArrowDirection = .up { didSet { setNeedsLayout() } }
    open var arrowOffset: CGFloat = 0 { didSet { setNeedsLayout() } }
    /// Whether the content gets the default rounded corners and shadow; when false the content view is
    /// square, inside `contentViewInsets()`.
    open class var wantsDefaultContentAppearance: Bool { true }

    /// Subclasses must override these three, as on iOS (where the base class raises).
    open class func arrowBase() -> CGFloat {
        fatalError("UIKit: \(self) must override arrowBase(), as UIPopoverBackgroundView subclasses must on iOS")
    }
    open class func arrowHeight() -> CGFloat {
        fatalError("UIKit: \(self) must override arrowHeight(), as UIPopoverBackgroundView subclasses must on iOS")
    }
    open class func contentViewInsets() -> UIEdgeInsets {
        fatalError("UIKit: \(self) must override contentViewInsets(), as UIPopoverBackgroundView subclasses must on iOS")
    }
}

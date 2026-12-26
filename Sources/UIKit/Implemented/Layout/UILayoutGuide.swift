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


/// A rectangle in its owning view's coordinates that takes part in Auto Layout like a view, without
/// being drawn. The view's safe area, margins and readable content guides are layout guides whose frames
/// UIKit keeps in step with the view.
@preconcurrency @MainActor open class UILayoutGuide: NSObject, UIPopoverPresentationControllerSourceItem {
    enum _System { case safeArea, margins, readableContent, keyboard, scrollContent, scrollFrame }

    /// Set for the guides UIKit defines (`safeAreaLayoutGuide` and so on).
    var _system: _System?
    weak var _owningView: UIView?
    /// The frame the engine last solved, in the owning view's coordinates.
    var _solvedFrame: CGRect?
    private var _anchors: [Int: AnyObject] = [:]

    public override init() { super.init() }

    /// Guides can't be decoded on Android (there are no storyboards or nibs): this makes an empty guide.
    public required init?(coder: NSCoder) { super.init() }

    init(_system: _System, owner: UIView) {
        self._system = _system
        _owningView = owner
        super.init()
        switch _system {
        case .safeArea: identifier = "UIViewSafeAreaLayoutGuide"
        case .margins: identifier = "UIViewLayoutMarginsGuide"
        case .readableContent: identifier = "UIViewReadableContentGuide"
        case .keyboard: identifier = "UIViewKeyboardLayoutGuide"
        case .scrollContent: identifier = "UIScrollView-contentLayoutGuide"
        case .scrollFrame: identifier = "UIScrollView-frameLayoutGuide"
        }
    }

    open var identifier = ""

    /// Setting it adds the guide to the view (or removes it from its view), like `addLayoutGuide(_:)`.
    open var owningView: UIView? {
        get { _owningView }
        set {
            guard newValue !== _owningView else { return }
            if let newValue { newValue.addLayoutGuide(self) } else { _owningView?.removeLayoutGuide(self) }
        }
    }

    /// The guide's frame in its owning view's coordinates, from the last layout pass. UIKit's own guides
    /// read their view's current insets when they haven't been laid out.
    open var layoutFrame: CGRect {
        if let _solvedFrame { return _solvedFrame }
        guard let owner = _owningView, let _system else { return .zero }
        return _LayoutEngine.systemGuideFrame(_system, owner: owner, width: owner.bounds.width, height: owner.bounds.height)
    }

    public func frame(in referenceView: UIView) -> CGRect? {
        guard let owner = _owningView else { return nil }
        return owner.convert(layoutFrame, to: referenceView)
    }

    open var hasAmbiguousLayout: Bool { false }

    @discardableResult open func constraintsAffectingLayout(for axis: NSLayoutConstraint.Axis) -> [NSLayoutConstraint] {
        guard let owner = _owningView else { return [] }
        return _AutoLayout.constraints(affecting: self, in: owner._alRoot, axis: axis)
    }

    // MARK: Anchors

    private func _anchor<A: AnyObject>(_ attribute: NSLayoutConstraint.Attribute, _ make: (_LayoutAnchorRef) -> A) -> A {
        if let a = _anchors[attribute.rawValue] as? A { return a }
        let a = make(_LayoutAnchorRef(item: self, attribute: attribute))
        _anchors[attribute.rawValue] = a
        return a
    }

    open var leadingAnchor: NSLayoutXAxisAnchor { _anchor(.leading) { NSLayoutXAxisAnchor(_ref: $0) } }
    open var trailingAnchor: NSLayoutXAxisAnchor { _anchor(.trailing) { NSLayoutXAxisAnchor(_ref: $0) } }
    open var leftAnchor: NSLayoutXAxisAnchor { _anchor(.left) { NSLayoutXAxisAnchor(_ref: $0) } }
    open var rightAnchor: NSLayoutXAxisAnchor { _anchor(.right) { NSLayoutXAxisAnchor(_ref: $0) } }
    open var centerXAnchor: NSLayoutXAxisAnchor { _anchor(.centerX) { NSLayoutXAxisAnchor(_ref: $0) } }
    open var topAnchor: NSLayoutYAxisAnchor { _anchor(.top) { NSLayoutYAxisAnchor(_ref: $0) } }
    open var bottomAnchor: NSLayoutYAxisAnchor { _anchor(.bottom) { NSLayoutYAxisAnchor(_ref: $0) } }
    open var centerYAnchor: NSLayoutYAxisAnchor { _anchor(.centerY) { NSLayoutYAxisAnchor(_ref: $0) } }
    open var widthAnchor: NSLayoutDimension { _anchor(.width) { NSLayoutDimension(_ref: $0) } }
    open var heightAnchor: NSLayoutDimension { _anchor(.height) { NSLayoutDimension(_ref: $0) } }

    open override var description: String {
        MainActor.assumeIsolated { "<\(type(of: self)): \(_LayoutDescription.address(self)) - \(layoutFrame), identifier: '\(identifier)'>" }
    }

    // MARK: @generated stubs begin UILayoutGuide
    // MARK: @generated stubs end
}

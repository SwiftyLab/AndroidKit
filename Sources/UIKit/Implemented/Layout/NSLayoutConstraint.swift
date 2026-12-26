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


/// A linear relation between two layout attributes, `first relation second × multiplier + constant`,
/// solved by the view tree's layout engine (see `_LayoutEngine`) while active.
@preconcurrency @MainActor open class NSLayoutConstraint: NSObject {
    let _first: _LayoutAnchorRef
    let _second: _LayoutAnchorRef?
    let _relation: NSLayoutConstraint.Relation
    let _multiplier: CGFloat
    private var _constant: CGFloat
    private var _priority = UILayoutPriority.required
    private var _isActive = false
    /// The view the constraint is installed on while active: its items' nearest common ancestor, or the
    /// view `addConstraint(_:)` was called on.
    weak var _container: UIView?
    /// Why UIKit made the constraint, for log messages (stack views, for example); nil for the app's own.
    var _origin: String?

    init(_first: _LayoutAnchorRef, relation: NSLayoutConstraint.Relation, second: _LayoutAnchorRef?,
         multiplier: CGFloat, constant: CGFloat) {
        self._first = _first
        _second = second?.attribute == .notAnAttribute && second?.offset == nil ? nil : second
        _relation = relation
        _multiplier = multiplier
        _constant = constant
        super.init()
    }

    public override init() {
        _first = _LayoutAnchorRef(item: nil, attribute: .notAnAttribute)
        _second = nil
        _relation = .equal
        _multiplier = 1
        _constant = 0
        super.init()
    }

    public convenience init(item view1: Any, attribute attr1: NSLayoutConstraint.Attribute, relatedBy relation: NSLayoutConstraint.Relation,
                            toItem view2: Any?, attribute attr2: NSLayoutConstraint.Attribute, multiplier: CGFloat, constant c: CGFloat) {
        let second = view2.map { _LayoutAnchorRef(item: $0 as AnyObject, attribute: attr2) }
        self.init(_first: _LayoutAnchorRef(item: view1 as AnyObject, attribute: attr1), relation: relation,
                  second: attr2 == .notAnAttribute ? nil : second, multiplier: multiplier, constant: c)
    }

    // MARK: Properties

    open var firstItem: AnyObject? { _first.item }
    open var firstAttribute: NSLayoutConstraint.Attribute { _first.attribute }
    open var secondItem: AnyObject? { _second?.item }
    open var secondAttribute: NSLayoutConstraint.Attribute { _second?.attribute ?? .notAnAttribute }
    open var relation: NSLayoutConstraint.Relation { _relation }
    open var multiplier: CGFloat { _multiplier }

    open var firstAnchor: NSLayoutAnchor<AnyObject> { NSLayoutAnchor<AnyObject>(_ref: _first) }
    open var secondAnchor: NSLayoutAnchor<AnyObject>? { _second.map { NSLayoutAnchor<AnyObject>(_ref: $0) } }

    /// Changing the constant of an active constraint updates the layout at the next layout pass: the
    /// engine replaces just this constraint in the solver.
    open var constant: CGFloat {
        get { _constant }
        set {
            guard newValue != _constant else { return }
            _constant = newValue
            if _isActive { _container?._alConstantDidChange(self) }
        }
    }

    /// Unlike iOS, changing an active constraint between required and optional is allowed.
    open var priority: UILayoutPriority {
        get { _priority }
        set {
            let p = UILayoutPriority(min(max(newValue.rawValue, 0), 1000))
            guard p != _priority else { return }
            _priority = p
            if _isActive { _container?._alSetNeedsSolve() }
        }
    }

    open var identifier: String?
    open var shouldBeArchived = false

    // MARK: Activation

    /// Activating installs the constraint on the nearest common ancestor of its items. Items with no
    /// common ancestor can't be constrained: iOS raises an exception, here it's logged and the constraint
    /// stays inactive.
    open var isActive: Bool {
        get { _isActive }
        set {
            guard newValue != _isActive else { return }
            if newValue {
                guard let container = _commonAncestor() else {
                    _AutoLayout.log("Unable to activate constraint \(self) because its items have no common ancestor. "
                                    + "Does the constraint reference items in different view hierarchies?")
                    return
                }
                _install(on: container)
            } else {
                _uninstall()
            }
        }
    }

    open class func activate(_ constraints: [NSLayoutConstraint]) {
        for c in constraints { c.isActive = true }
    }

    open class func deactivate(_ constraints: [NSLayoutConstraint]) {
        for c in constraints { c.isActive = false }
    }

    /// The constraints a visual format string describes (see `_VisualFormat` in VisualFormat.swift), not yet active.
    @discardableResult open class func constraints(withVisualFormat format: String, options opts: NSLayoutConstraint.FormatOptions = [], metrics: [String : Any]?, views: [String : Any]) -> [NSLayoutConstraint] {
        _constraints(withVisualFormat: format, options: opts, metrics: metrics, views: views)
    }

    func _install(on view: UIView) {
        if _isActive { _uninstall() }
        _AutoLayout.inUse = true
        _isActive = true
        _container = view
        view._alState.constraints.append(self)
        for (item, _) in _first.leaves + (_second?.leaves ?? []) {
            if let v = item as? UIView { v._alState.isReferenced = true }
        }
        view._alSetNeedsSolve()
    }

    func _uninstall() {
        guard _isActive else { return }
        _isActive = false
        if let view = _container {
            view._alStorage?.constraints.removeAll { $0 === self }
            view._alSetNeedsSolve()
        }
        _container = nil
    }

    /// The views the constraint's items stand for: views themselves, and guides' owning views.
    var _itemViews: [UIView]? {
        var views: [UIView] = []
        for (item, _) in _first.leaves + (_second?.leaves ?? []) {
            if let v = item as? UIView { views.append(v) }
            else if let g = item as? UILayoutGuide, let owner = g.owningView { views.append(owner) }
            else { return nil }
        }
        return views
    }

    func _commonAncestor() -> UIView? {
        guard let views = _itemViews, var result = views.first else { return nil }
        for v in views.dropFirst() {
            guard let common = UIView._alCommonAncestor(result, v) else { return nil }
            result = common
        }
        return result
    }

    func _references(_ object: AnyObject) -> Bool {
        (_first.leaves + (_second?.leaves ?? [])).contains { $0.0 === object }
    }

    // MARK: Description

    open override var description: String { MainActor.assumeIsolated { _description } }

    private var _description: String {
        var text = "<NSLayoutConstraint:\(_LayoutDescription.address(self))"
        if let identifier { text += " '\(identifier)'" }
        text += " " + _LayoutDescription.anchor(_first)
        switch _relation {
        case .equal: text += " == "
        case .lessThanOrEqual: text += " <= "
        case .greaterThanOrEqual: text += " >= "
        }
        if let s = _second {
            var rhs = _LayoutDescription.anchor(s)
            if _multiplier != 1 { rhs = "\(_LayoutDescription.number(_multiplier))*" + rhs }
            if _constant > 0 { rhs += " + \(_LayoutDescription.number(_constant))" }
            if _constant < 0 { rhs += " - \(_LayoutDescription.number(-_constant))" }
            text += rhs
        } else {
            text += _LayoutDescription.number(_constant)
        }
        if _priority != .required { text += "   (priority \(_LayoutDescription.number(CGFloat(_priority.rawValue))))" }
        if _isActive { text += "   (active)" }
        if let _origin { text += "   (\(_origin))" }
        return text + ">"
    }

    // MARK: @generated stubs begin NSLayoutConstraint
    // MARK: @generated stubs end
}

/// Text for constraint and anchor descriptions, in iOS's format.
@MainActor enum _LayoutDescription {
    static func address(_ object: AnyObject) -> String {
        "0x" + String(UInt(bitPattern: ObjectIdentifier(object)), radix: 16)
    }

    static func item(_ item: AnyObject?) -> String {
        guard let item else { return "nil" }
        if let g = item as? UILayoutGuide, !g.identifier.isEmpty { return "'\(g.identifier)'" }
        return "\(type(of: item)):\(address(item))"
    }

    static func anchor(_ ref: _LayoutAnchorRef) -> String {
        if let offset = ref.offset { return "(\(anchor(offset.to)) - \(anchor(offset.from)))" }
        return "\(item(ref.item)).\(attribute(ref.attribute))"
    }

    static func attribute(_ a: NSLayoutConstraint.Attribute) -> String {
        switch a {
        case .left: "left"
        case .right: "right"
        case .top: "top"
        case .bottom: "bottom"
        case .leading: "leading"
        case .trailing: "trailing"
        case .width: "width"
        case .height: "height"
        case .centerX: "centerX"
        case .centerY: "centerY"
        case .lastBaseline: "lastBaseline"
        case .firstBaseline: "firstBaseline"
        case .leftMargin: "leftMargin"
        case .rightMargin: "rightMargin"
        case .topMargin: "topMargin"
        case .bottomMargin: "bottomMargin"
        case .leadingMargin: "leadingMargin"
        case .trailingMargin: "trailingMargin"
        case .centerXWithinMargins: "centerXWithinMargins"
        case .centerYWithinMargins: "centerYWithinMargins"
        case .notAnAttribute: "notAnAttribute"
        }
    }

    static func number(_ x: CGFloat) -> String {
        x == x.rounded() && abs(x) < 1e15 ? String(Int(x)) : String(Double(x))
    }
}

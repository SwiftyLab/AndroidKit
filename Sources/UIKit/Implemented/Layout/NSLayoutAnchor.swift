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


/// What an anchor stands for: one attribute of a view or layout guide, or (for `anchorWithOffset(to:)`)
/// the distance from one anchor to another. Items are held weakly, as constraints hold them on iOS.
final class _LayoutAnchorRef {
    weak var item: AnyObject?
    let attribute: NSLayoutConstraint.Attribute
    let offset: (from: _LayoutAnchorRef, to: _LayoutAnchorRef)?

    init(item: AnyObject?, attribute: NSLayoutConstraint.Attribute) {
        self.item = item
        self.attribute = attribute
        offset = nil
    }

    init(from: _LayoutAnchorRef, to: _LayoutAnchorRef) {
        item = nil
        attribute = .notAnAttribute
        offset = (from, to)
    }

    var isDimension: Bool { offset != nil || attribute == .width || attribute == .height }

    /// The items this anchor depends on, with their attributes.
    var leaves: [(AnyObject, NSLayoutConstraint.Attribute)] {
        if let offset { return offset.from.leaves + offset.to.leaves }
        guard let item, attribute != .notAnAttribute else { return [] }
        return [(item, attribute)]
    }
}

/// A view's or layout guide's attribute, from which constraints are made. Constraints made by anchors
/// start inactive, as on iOS.
@preconcurrency @MainActor open class NSLayoutAnchor<AnchorType>: NSObject where AnchorType: AnyObject {
    let _ref: _LayoutAnchorRef

    init(_ref: _LayoutAnchorRef) {
        self._ref = _ref
        super.init()
    }

    public override init() {
        _ref = _LayoutAnchorRef(item: nil, attribute: .notAnAttribute)
        super.init()
    }

    /// Anchors can't be decoded on Android (there are no storyboards or nibs).
    public required init?(coder: NSCoder) { return nil }

    func _constraint(_ relation: NSLayoutConstraint.Relation, _ other: NSLayoutAnchor<AnchorType>?,
                     multiplier: CGFloat = 1, constant: CGFloat = 0) -> NSLayoutConstraint {
        NSLayoutConstraint(_first: _ref, relation: relation, second: other?._ref, multiplier: multiplier, constant: constant)
    }

    @discardableResult open func constraint(equalTo anchor: NSLayoutAnchor<AnchorType>) -> NSLayoutConstraint {
        _constraint(.equal, anchor)
    }
    @discardableResult open func constraint(equalTo anchor: NSLayoutAnchor<AnchorType>, constant c: CGFloat) -> NSLayoutConstraint {
        _constraint(.equal, anchor, constant: c)
    }
    @discardableResult open func constraint(greaterThanOrEqualTo anchor: NSLayoutAnchor<AnchorType>) -> NSLayoutConstraint {
        _constraint(.greaterThanOrEqual, anchor)
    }
    @discardableResult open func constraint(greaterThanOrEqualTo anchor: NSLayoutAnchor<AnchorType>, constant c: CGFloat) -> NSLayoutConstraint {
        _constraint(.greaterThanOrEqual, anchor, constant: c)
    }
    @discardableResult open func constraint(lessThanOrEqualTo anchor: NSLayoutAnchor<AnchorType>) -> NSLayoutConstraint {
        _constraint(.lessThanOrEqual, anchor)
    }
    @discardableResult open func constraint(lessThanOrEqualTo anchor: NSLayoutAnchor<AnchorType>, constant c: CGFloat) -> NSLayoutConstraint {
        _constraint(.lessThanOrEqual, anchor, constant: c)
    }

    open override var description: String { MainActor.assumeIsolated { _description } }

    private var _description: String {
        if let offset = _ref.offset { return "<NSLayoutDimension offset from \(offset.from.attribute) to \(offset.to.attribute)>" }
        return "<\(type(of: self)) \(_LayoutDescription.item(_ref.item)).\(_LayoutDescription.attribute(_ref.attribute))>"
    }

    // MARK: @generated stubs begin NSLayoutAnchor
    // MARK: @generated stubs end
}

/// iOS's standard spacing between sibling views and between a view and its superview's edge.
let _systemSpacing: CGFloat = 8

@preconcurrency @MainActor open class NSLayoutXAxisAnchor: NSLayoutAnchor<NSLayoutXAxisAnchor> {
    /// A dimension: the distance from this anchor to `otherAnchor`.
    @discardableResult open func anchorWithOffset(to otherAnchor: NSLayoutXAxisAnchor) -> NSLayoutDimension {
        NSLayoutDimension(_ref: _LayoutAnchorRef(from: _ref, to: otherAnchor._ref))
    }
    /// `self == anchor + 8 × multiplier`: system spacing is 8 points.
    @discardableResult open func constraint(equalToSystemSpacingAfter anchor: NSLayoutXAxisAnchor, multiplier: CGFloat) -> NSLayoutConstraint {
        _constraint(.equal, anchor, constant: _systemSpacing * multiplier)
    }
    @discardableResult open func constraint(greaterThanOrEqualToSystemSpacingAfter anchor: NSLayoutXAxisAnchor, multiplier: CGFloat) -> NSLayoutConstraint {
        _constraint(.greaterThanOrEqual, anchor, constant: _systemSpacing * multiplier)
    }
    @discardableResult open func constraint(lessThanOrEqualToSystemSpacingAfter anchor: NSLayoutXAxisAnchor, multiplier: CGFloat) -> NSLayoutConstraint {
        _constraint(.lessThanOrEqual, anchor, constant: _systemSpacing * multiplier)
    }

    // MARK: @generated stubs begin NSLayoutXAxisAnchor
    // MARK: @generated stubs end
}

@preconcurrency @MainActor open class NSLayoutYAxisAnchor: NSLayoutAnchor<NSLayoutYAxisAnchor> {
    /// A dimension: the distance from this anchor to `otherAnchor`.
    @discardableResult open func anchorWithOffset(to otherAnchor: NSLayoutYAxisAnchor) -> NSLayoutDimension {
        NSLayoutDimension(_ref: _LayoutAnchorRef(from: _ref, to: otherAnchor._ref))
    }
    /// `self == anchor + 8 × multiplier`. iOS derives the spacing from the fonts when baselines are
    /// involved; here it's always 8 points.
    @discardableResult open func constraint(equalToSystemSpacingBelow anchor: NSLayoutYAxisAnchor, multiplier: CGFloat) -> NSLayoutConstraint {
        _constraint(.equal, anchor, constant: _systemSpacing * multiplier)
    }
    @discardableResult open func constraint(greaterThanOrEqualToSystemSpacingBelow anchor: NSLayoutYAxisAnchor, multiplier: CGFloat) -> NSLayoutConstraint {
        _constraint(.greaterThanOrEqual, anchor, constant: _systemSpacing * multiplier)
    }
    @discardableResult open func constraint(lessThanOrEqualToSystemSpacingBelow anchor: NSLayoutYAxisAnchor, multiplier: CGFloat) -> NSLayoutConstraint {
        _constraint(.lessThanOrEqual, anchor, constant: _systemSpacing * multiplier)
    }

    // MARK: @generated stubs begin NSLayoutYAxisAnchor
    // MARK: @generated stubs end
}

@preconcurrency @MainActor open class NSLayoutDimension: NSLayoutAnchor<NSLayoutDimension> {
    @discardableResult open func constraint(equalToConstant c: CGFloat) -> NSLayoutConstraint {
        _constraint(.equal, nil, constant: c)
    }
    @discardableResult open func constraint(greaterThanOrEqualToConstant c: CGFloat) -> NSLayoutConstraint {
        _constraint(.greaterThanOrEqual, nil, constant: c)
    }
    @discardableResult open func constraint(lessThanOrEqualToConstant c: CGFloat) -> NSLayoutConstraint {
        _constraint(.lessThanOrEqual, nil, constant: c)
    }
    @discardableResult open func constraint(equalTo anchor: NSLayoutDimension, multiplier m: CGFloat) -> NSLayoutConstraint {
        _constraint(.equal, anchor, multiplier: m)
    }
    @discardableResult open func constraint(equalTo anchor: NSLayoutDimension, multiplier m: CGFloat, constant c: CGFloat) -> NSLayoutConstraint {
        _constraint(.equal, anchor, multiplier: m, constant: c)
    }
    @discardableResult open func constraint(greaterThanOrEqualTo anchor: NSLayoutDimension, multiplier m: CGFloat) -> NSLayoutConstraint {
        _constraint(.greaterThanOrEqual, anchor, multiplier: m)
    }
    @discardableResult open func constraint(greaterThanOrEqualTo anchor: NSLayoutDimension, multiplier m: CGFloat, constant c: CGFloat) -> NSLayoutConstraint {
        _constraint(.greaterThanOrEqual, anchor, multiplier: m, constant: c)
    }
    @discardableResult open func constraint(lessThanOrEqualTo anchor: NSLayoutDimension, multiplier m: CGFloat) -> NSLayoutConstraint {
        _constraint(.lessThanOrEqual, anchor, multiplier: m)
    }
    @discardableResult open func constraint(lessThanOrEqualTo anchor: NSLayoutDimension, multiplier m: CGFloat, constant c: CGFloat) -> NSLayoutConstraint {
        _constraint(.lessThanOrEqual, anchor, multiplier: m, constant: c)
    }

    // MARK: @generated stubs begin NSLayoutDimension
    // MARK: @generated stubs end
}

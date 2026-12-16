import Foundation
import FoundationNetworking
import CoreGraphics
import QuartzCore
import UIKitFoundationShims
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport

/// Lays out only what's visible: asks its delegate for the viewport's bounds, lays out the fragments in them
/// and hands each to the delegate to show, between `textViewportLayoutControllerWillLayout(_:)` and
/// `textViewportLayoutControllerDidLayout(_:)`.
open class NSTextViewportLayoutController: NSObject {
    weak var _manager: NSTextLayoutManager?
    weak var _delegate: (any NSTextViewportLayoutControllerDelegate)?
    var _bounds: CGRect = .zero
    var _range: NSTextRange?

    public init(textLayoutManager: NSTextLayoutManager) {
        _manager = textLayoutManager
        super.init()
    }

    public override init() { super.init() }

    open var delegate: (any NSTextViewportLayoutControllerDelegate)? {
        get { _delegate }
        set { _delegate = newValue }
    }

    open var textLayoutManager: NSTextLayoutManager? { _manager }

    /// The bounds of the last layout, from the delegate.
    open var viewportBounds: CGRect { _bounds }

    /// The text the last layout showed.
    open var viewportRange: NSTextRange? { _range }

    /// The layout changed: tells the delegate, which typically lays out again soon.
    func _setNeedsLayout() {
        _delegate?.textViewportLayoutControllerReceivedSetNeedsLayout(self)
    }

    /// Lays out the fragments in the delegate's viewport bounds (and the empty last line after a final
    /// paragraph separator) and asks the delegate to show each.
    open func layoutViewport() {
        guard let delegate = _delegate else { return }
        delegate.textViewportLayoutControllerWillLayout(self)
        let bounds = delegate.viewportBounds(for: self)
        _bounds = bounds
        var range: NSTextRange?
        if let manager = _manager {
            manager._prepare()
            var list = manager._fragments
            if let extra = manager._extraFragment() { list.append(extra) }
            // The first fragment that reaches into the viewport (estimated positions until laid out).
            var i = list.isEmpty ? 0 : manager._firstFragmentIndex(in: list) { $0 >= bounds.minY }
            while i < list.count {
                let f = list[i]
                // A fragment's own layout doesn't move its top: stop before laying out one below the bounds.
                if range != nil && f.layoutFragmentFrame.minY > bounds.maxY { break }
                f._layoutIfNeeded()
                let frame = f.layoutFragmentFrame
                if frame.maxY + f.bottomMargin >= bounds.minY || range == nil {
                    manager._validateRenderingAttributes(f)
                    delegate.textViewportLayoutController(self, configureRenderingSurfaceFor: f)
                    range = range.map { $0.union(f.rangeInElement) } ?? f.rangeInElement
                }
                i += 1
            }
        }
        _range = range
        delegate.textViewportLayoutControllerDidLayout(self)
    }

    /// Lays out the text at `textLocation` and returns the y its fragment starts at, where the viewport
    /// should go to show it.
    open func relocateViewport(to textLocation: any NSTextLocation) -> CGFloat {
        guard let manager = _manager, let f = manager.textLayoutFragment(for: textLocation) else { return _bounds.minY }
        return f.layoutFragmentFrame.minY
    }

    /// Moves every fragment by `verticalOffset`, as when estimated heights above the viewport turn out
    /// different once laid out, so what's on screen stays put.
    open func adjustViewport(byVerticalOffset verticalOffset: CGFloat) {
        guard let manager = _manager, verticalOffset != 0 else { return }
        manager._verticalAdjustment += verticalOffset
        manager._originsValidThrough = -1
        _bounds.origin.y += verticalOffset
    }

    // MARK: @generated stubs begin NSTextViewportLayoutController
    // MARK: @generated stubs end
}

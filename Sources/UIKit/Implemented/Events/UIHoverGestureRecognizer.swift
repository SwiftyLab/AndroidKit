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

/// A pointer hovering over the view: a mouse, a touchpad, or a stylus near the screen (Android's hover
/// events). It begins when the pointer enters the view, changes as it moves, and ends when it leaves; touches
/// don't reach it.
open class UIHoverGestureRecognizer: UIGestureRecognizer {
    /// Touches aren't hovers.
    override func _shouldReceive(_ touch: UITouch, event: UIEvent? = nil) -> Bool { false }

    /// Where the pointer is, in the window's coordinates.
    var _hoverLocation: CGPoint?
    weak var _hoverWindow: UIWindow?

    open override func location(in view: UIView?) -> CGPoint {
        guard let point = _hoverLocation else { return super.location(in: view) }
        guard let view, let window = _hoverWindow else { return point }
        return view.convert(point, from: window)
    }

    func _hoverMoved(in window: UIWindow?) {
        _hoverWindow = window
        _hoverLocation = _HoverRouter.shared.location
        switch state {
        case .possible: state = .began
        case .began, .changed: state = .changed
        default: break
        }
    }

    func _hoverEnded() {
        guard state == .began || state == .changed else { return }
        state = .ended
        _touchesFinished()
        _hoverLocation = nil
    }

    // A stylus hovering reports no height, tilt or roll to UIKit here: a pen held upright at the screen.
    open var zOffset: CGFloat { 0 }
    open var altitudeAngle: CGFloat { .pi / 2 }
    @discardableResult open func azimuthAngle(in view: UIView?) -> CGFloat { 0 }
    @discardableResult open func azimuthUnitVector(in view: UIView?) -> CGVector { CGVector(dx: 1, dy: 0) }
    open var rollAngle: CGFloat { 0 }

    // MARK: @generated stubs begin UIHoverGestureRecognizer
    // MARK: @generated stubs end
}

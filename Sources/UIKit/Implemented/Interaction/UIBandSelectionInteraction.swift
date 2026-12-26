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

/// Drag-to-select with a pointer: pressing a mouse button and dragging draws a selection rectangle, and
/// the handler hears each change of `state` and `selectionRect`. As on iOS, fingers don't start it (a
/// device without a mouse never sees it begin). In a scroll view, a mouse drag selects rather than scrolls.
@preconcurrency @MainActor open class UIBandSelectionInteraction: NSObject, UIInteraction {
    private let _handler: (UIBandSelectionInteraction) -> Void
    private weak var _view: UIView?
    private var _state: UIBandSelectionInteraction.State = .possible
    private var _rect: CGRect?
    private var _flags: UIKeyModifierFlags = []
    private let _band = UIView()
    private let _gestureDelegate = _BandSelectionGestureDelegate()

    lazy var _pan: UIPanGestureRecognizer = {
        let pan = UIPanGestureRecognizer { [weak self] in self?._handlePan($0 as! UIPanGestureRecognizer) }
        pan.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.indirectPointer.rawValue)]
        pan.name = "com.apple.UIKit.bandSelection"
        pan.delegate = _gestureDelegate
        return pan
    }()

    public init(_ selectionHandler: @escaping (UIBandSelectionInteraction) -> Void) {
        _handler = selectionHandler
        super.init()
        _gestureDelegate.interaction = self
        _band.isUserInteractionEnabled = false
        _band.layer.borderWidth = 1
        _band.layer.cornerRadius = 2
    }

    public override init() {
        _handler = { _ in }
        super.init()
        _gestureDelegate.interaction = self
    }

    open var view: UIView? { _view }
    open var isEnabled = true { didSet { _pan.isEnabled = isEnabled } }
    open var state: UIBandSelectionInteraction.State { _state }
    /// The rectangle, in the view's coordinates, while a selection is under way.
    @preconcurrency @MainActor public var selectionRect: CGRect? { _rect }
    /// The keyboard modifiers held when the selection began (Shift to extend a selection, say).
    open var initialModifierFlags: UIKeyModifierFlags { _flags }
    /// Asked with the starting point before a selection begins; returning false lets the drag go on to the
    /// view's other gestures.
    open var shouldBeginHandler: ((UIBandSelectionInteraction, CGPoint) -> Bool)?

    open func willMove(to view: UIView?) {
        _view?.removeGestureRecognizer(_pan)
    }

    open func didMove(to view: UIView?) {
        _view = view
        guard let view else { return }
        _pan.isEnabled = isEnabled
        view.addGestureRecognizer(_pan)
        // A mouse drag in a scroll view selects first; the scroll view's pan waits for the band to fail.
        // Fingers never reach the band's recognizer, so they don't make scrolling wait.
        (view as? UIScrollView)?.panGestureRecognizer.require(toFail: _pan)
    }

    func _shouldBegin(_ pan: UIPanGestureRecognizer) -> Bool {
        guard let view = _view else { return false }
        let t = pan.translation(in: view), now = pan.location(in: view)
        let start = CGPoint(x: now.x - t.x, y: now.y - t.y)
        return shouldBeginHandler?(self, start) ?? true
    }

    private func _handlePan(_ pan: UIPanGestureRecognizer) {
        guard let view = _view else { return }
        let t = pan.translation(in: view), now = pan.location(in: view)
        let start = CGPoint(x: now.x - t.x, y: now.y - t.y)
        let rect = CGRect(x: min(start.x, now.x), y: min(start.y, now.y), width: abs(now.x - start.x), height: abs(now.y - start.y))
        switch pan.state {
        case .began:
            _flags = pan.modifierFlags
            _rect = rect
            _state = .began
            _showBand(rect, in: view)
            _handler(self)
            _state = .selecting
        case .changed:
            _rect = rect
            _state = .selecting
            _showBand(rect, in: view)
            _handler(self)
        case .ended, .cancelled, .failed:
            guard _state == .began || _state == .selecting else { return }
            _rect = rect
            _state = .ended
            _band.removeFromSuperview()
            _handler(self)
            _rect = nil
        default:
            break
        }
    }

    private func _showBand(_ rect: CGRect, in view: UIView) {
        let tint = view.tintColor ?? .tintColor
        _band.backgroundColor = tint.withAlphaComponent(0.15)
        _band.layer.borderColor = tint.withAlphaComponent(0.6).cgColor
        if _band.superview !== view { view.addSubview(_band) }
        view.bringSubviewToFront(_band)
        _band.frame = rect
    }

    // MARK: @generated stubs begin UIBandSelectionInteraction
    // MARK: @generated stubs end
}

final class _BandSelectionGestureDelegate: NSObject, UIGestureRecognizerDelegate {
    weak var interaction: UIBandSelectionInteraction?

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let interaction, let pan = gestureRecognizer as? UIPanGestureRecognizer else { return false }
        return interaction._shouldBegin(pan)
    }
}

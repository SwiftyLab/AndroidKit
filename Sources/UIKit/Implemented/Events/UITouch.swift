import Foundation
import CoreGraphics
import UIKitFoundationShims
import UIKitPlatform
import FoundationNetworking
import QuartzCore
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport

@preconcurrency @MainActor open class UITouch: NSObject {
    open internal(set) var phase: UITouch.Phase = .began
    open internal(set) var timestamp: TimeInterval = 0
    open internal(set) var tapCount = 1
    open internal(set) var type: UITouch.TouchType = .direct
    open internal(set) var force: CGFloat = 0
    open var maximumPossibleForce: CGFloat { 1 }
    open internal(set) var majorRadius: CGFloat = 20
    open var majorRadiusTolerance: CGFloat { 5 }
    open internal(set) weak var view: UIView?
    open internal(set) weak var window: UIWindow?
    var _gestureRecognizers: [UIGestureRecognizer] = []
    open var gestureRecognizers: [UIGestureRecognizer]? { _gestureRecognizers.isEmpty ? nil : _gestureRecognizers }

    /// Positions in the window's coordinates.
    var _location = CGPoint.zero
    var _previousLocation = CGPoint.zero
    /// Where the touch began, in the window's coordinates.
    var _startLocation = CGPoint.zero
    /// It has moved further than a tap may (a flick whose moves Android dropped, say).
    var _movedTooFarForTap: Bool { hypot(_location.x - _startLocation.x, _location.y - _startLocation.y) > 10 }
    /// Set once a gesture recognizer cancelled this touch for its view.
    var _cancelledForView = false
    /// Set once the view got `touchesBegan` for this touch; a recognizer that delays touches holds it back.
    var _viewBegan = false
    let _id: Int

    init(id: Int) {
        _id = id
        super.init()
    }

    public override convenience init() { self.init(id: -1) }

    open func location(in view: UIView?) -> CGPoint {
        guard let view, let window else { return _location }
        return view.convert(_location, from: window)
    }

    open func previousLocation(in view: UIView?) -> CGPoint {
        guard let view, let window else { return _previousLocation }
        return view.convert(_previousLocation, from: window)
    }

    open func preciseLocation(in view: UIView?) -> CGPoint { location(in: view) }
    open func precisePreviousLocation(in view: UIView?) -> CGPoint { previousLocation(in: view) }

    /// A stylus's tilt from the screen's normal and its orientation (Android's `AXIS_TILT` and
    /// `AXIS_ORIENTATION`: 0 toward the top of the screen, clockwise), in radians; 0 for fingers and mice.
    var _tilt: CGFloat = 0
    var _orientation: CGFloat = 0

    /// π/2 for a pen held upright (and for fingers), less as it tilts toward the screen.
    open var altitudeAngle: CGFloat { .pi / 2 - min(.pi / 2, max(0, _tilt)) }
    /// The direction the pen leans, in the window's plane (0 along +x, clockwise); 0 for fingers.
    @discardableResult open func azimuthAngle(in view: UIView?) -> CGFloat {
        guard type == .pencil else { return 0 }
        var angle = atan2(sin(_orientation - .pi / 2), cos(_orientation - .pi / 2))
        if abs(angle) < 1e-6 { angle = 0 }
        return angle < 0 ? angle + 2 * .pi : angle
    }
    @discardableResult open func azimuthUnitVector(in view: UIView?) -> CGVector {
        let a = azimuthAngle(in: view)
        return CGVector(dx: cos(a), dy: sin(a))
    }
    open var rollAngle: CGFloat { 0 }
    /// Android reports every property once, so nothing is estimated.
    open var estimatedProperties: UITouch.Properties { [] }
    open var estimatedPropertiesExpectingUpdates: UITouch.Properties { [] }
    open var estimationUpdateIndex: NSNumber? { nil }

    // MARK: @generated stubs begin UITouch
    // MARK: @generated stubs end
}

@preconcurrency @MainActor open class UIEvent: NSObject {
    open internal(set) var timestamp: TimeInterval = 0
    open var type: UIEvent.EventType { .touches }
    open var subtype: UIEvent.EventSubtype { .none }
    var _touches: [UITouch] = []
    /// Each moved touch's earlier positions that the platform batched into this event, oldest first, then the touch.
    var _coalesced: [ObjectIdentifier: [UITouch]] = [:]

    /// The event a window is delivering, while it does: the event controls send with their actions.
    static var _delivering: UIEvent?

    public override init() { super.init() }

    open var allTouches: Set<UITouch>? { Set(_touches) }

    open func touches(for window: UIWindow) -> Set<UITouch>? {
        let t = _touches.filter { $0.window === window }
        return t.isEmpty ? nil : Set(t)
    }

    open func touches(for view: UIView) -> Set<UITouch>? {
        let t = _touches.filter { $0.view.map { $0.isDescendant(of: view) } ?? false }
        return t.isEmpty ? nil : Set(t)
    }

    /// Mouse buttons down: the primary one while a mouse pointer touches.
    open var buttonMask: UIEvent.ButtonMask { _touches.contains { $0.type == .indirectPointer } ? .primary : [] }
    /// The hardware keyboard's modifier keys held as the event happened.
    open var modifierFlags: UIKeyModifierFlags { _KeyCommandRouter.modifierFlags }
    /// The positions Android batched into this move (its history), oldest first, ending with the touch itself.
    @discardableResult open func coalescedTouches(for touch: UITouch) -> [UITouch]? {
        _touches.contains(touch) ? _coalesced[ObjectIdentifier(touch)] ?? [touch] : nil
    }
    @discardableResult open func predictedTouches(for touch: UITouch) -> [UITouch]? { _touches.contains(touch) ? [] : nil }

    open func touches(for gesture: UIGestureRecognizer) -> Set<UITouch>? {
        let t = _touches.filter { $0._gestureRecognizers.contains { $0 === gesture } }
        return t.isEmpty ? nil : Set(t)
    }

    // MARK: @generated stubs begin UIEvent
    // MARK: @generated stubs end
}

/// Turns platform pointers into UITouches and delivers them: gesture recognizers first, then views.
@MainActor final class _TouchRouter {
    static let shared = _TouchRouter()
    private var touches: [Int: UITouch] = [:]
    private let event = UIEvent()
    private var lastTap: (time: TimeInterval, location: CGPoint, count: Int)?

    func handle(_ pointers: [PlatformTouch], app: UIApplication, scale: CGFloat) {
        handle(pointers, windows: app.windows, scale: scale) { app.sendEvent($0) }
    }

    /// The platform-independent part, which tests drive with their own windows.
    func handle(_ pointers: [PlatformTouch], windows: [UIWindow], scale: CGFloat, send: (UIEvent) -> Void) {
        guard let first = pointers.first else { return }
        let time = first.timestamp
        event._coalesced = [:]
        for p in pointers {
            let point = CGPoint(x: CGFloat(p.x) / scale, y: CGFloat(p.y) / scale)
            switch p.phase {
            case .began:
                let touch = UITouch(id: p.id)
                touch.timestamp = time
                touch.phase = .began
                touch.force = CGFloat(p.pressure)
                touch.majorRadius = CGFloat(p.majorRadius) / scale
                touch.type = p.tool == .stylus ? .pencil : p.tool == .mouse ? .indirectPointer : .direct
                touch._tilt = CGFloat(p.tilt)
                touch._orientation = CGFloat(p.orientation)
                // As on iOS, the frontmost window whose hit test finds a view gets the touch: a window that
                // answers nil (an overlay that passes touches through) lets the windows behind it have it.
                let candidates = windows.reversed().filter { !$0.isHidden && $0.isUserInteractionEnabled && $0.frame.contains(point) }
                var hit: (window: UIWindow, view: UIView)?
                for candidate in candidates {
                    let local = CGPoint(x: point.x - candidate.frame.minX, y: point.y - candidate.frame.minY)
                    if let view = candidate.hitTest(local, with: event) { hit = (candidate, view); break }
                }
                guard let window = hit?.window ?? candidates.first else { continue }
                touch.window = window
                let local = CGPoint(x: point.x - window.frame.minX, y: point.y - window.frame.minY)
                touch._location = local
                touch._previousLocation = local
                touch._startLocation = local
                touch.view = hit?.view
                if let last = lastTap, time - last.time < 0.35, hypot(last.location.x - local.x, last.location.y - local.y) < 44 {
                    touch.tapCount = last.count + 1
                }
                touches[p.id] = touch
            default:
                guard let touch = touches[p.id] else { continue }
                touch.timestamp = time
                touch.force = CGFloat(p.pressure)
                touch._tilt = CGFloat(p.tilt)
                touch._orientation = CGFloat(p.orientation)
                switch p.phase {
                case .moved: touch.phase = .moved
                case .stationary: touch.phase = .stationary
                case .ended: touch.phase = .ended
                case .cancelled: touch.phase = .cancelled
                case .began: break
                }
                if let window = touch.window {
                    let local = CGPoint(x: point.x - window.frame.minX, y: point.y - window.frame.minY)
                    if p.phase == .moved, !p.history.isEmpty {
                        var prior = touch._location
                        var samples: [UITouch] = p.history.map { sample in
                            let earlier = UITouch(id: p.id)
                            earlier.phase = .moved
                            earlier.timestamp = sample.timestamp
                            earlier.force = CGFloat(sample.pressure)
                            earlier.majorRadius = CGFloat(sample.majorRadius) / scale
                            earlier.type = touch.type
                            earlier.window = window
                            earlier.view = touch.view
                            earlier._tilt = touch._tilt
                            earlier._orientation = touch._orientation
                            earlier._startLocation = touch._startLocation
                            earlier._previousLocation = prior
                            prior = CGPoint(x: CGFloat(sample.x) / scale - window.frame.minX, y: CGFloat(sample.y) / scale - window.frame.minY)
                            earlier._location = prior
                            return earlier
                        }
                        samples.append(touch)
                        event._coalesced[ObjectIdentifier(touch)] = samples
                    }
                    touch._previousLocation = touch._location
                    touch._location = local
                }
            }
        }
        // Pointers the platform didn't mention this time are stationary.
        let mentioned = Set(pointers.map(\.id))
        for (id, t) in touches where !mentioned.contains(id) { t.phase = .stationary }

        event.timestamp = time
        event._touches = Array(touches.values)
        if let touch = touches.values.first(where: { $0.phase == .began || $0.phase == .moved || $0.phase == .ended }), let window = touch.window {
            _Ripple.touch = (touch._location, ObjectIdentifier(window), CACurrentMediaTime())
        }
        if touches.values.contains(where: { $0.phase == .began }) { _InteractivePopGestureRecognizer.lastPop = nil }
        send(event)

        for (id, t) in touches where t.phase == .ended || t.phase == .cancelled {
            if t.phase == .ended, !t._movedTooFarForTap { lastTap = (t.timestamp, t._location, t.tapCount) }
            touches[id] = nil
        }
        event._touches = Array(touches.values)
    }

    func deliver(_ event: UIEvent, in window: UIWindow) {
        let mine = event._touches.filter { $0.window === window }
        guard !mine.isEmpty else { return }
        let outer = UIEvent._delivering
        UIEvent._delivering = event
        defer { UIEvent._delivering = outer }

        // New touches pick up the recognizers of their view and its ancestors.
        for t in mine where t.phase == .began {
            var v = t.view
            while let current = v {
                for g in current.gestureRecognizers ?? [] where g.isEnabled && !t._gestureRecognizers.contains(where: { $0 === g }) {
                    if g._shouldReceive(t, event: event) { t._gestureRecognizers.append(g) }
                }
                v = current.superview
            }
        }

        // Recognizers see the touches first.
        var recognizers: [UIGestureRecognizer] = []
        for t in mine { for g in t._gestureRecognizers where !recognizers.contains(where: { $0 === g }) { recognizers.append(g) } }
        for g in recognizers {
            let theirs = mine.filter { $0._gestureRecognizers.contains { $0 === g } }
            g._deliver(theirs, event: event)
        }

        // A recognizer that recognized takes its touches away from their views. Views that never got
        // `touchesBegan` (it was delayed) aren't told.
        for g in recognizers where g._hasRecognized && g.cancelsTouchesInView {
            let taken = mine.filter { $0._gestureRecognizers.contains { $0 === g } && !$0._cancelledForView }
            guard !taken.isEmpty else { continue }
            for t in taken { t._cancelledForView = true }
            for (view, group) in Self.group(taken.filter(\._viewBegan)) {
                let phase = group.first!.phase
                group.forEach { $0.phase = .cancelled }
                view.touchesCancelled(Set(group), with: event)
                group.forEach { $0.phase = phase }
            }
        }

        // Then the views, grouped by phase.
        deliverToViews(mine, event: event, startingOnly: false)

        // Recognizers whose touches are all gone start over.
        for g in recognizers {
            let remaining = mine.filter { $0._gestureRecognizers.contains { $0 === g } && $0.phase != .ended && $0.phase != .cancelled }
            if remaining.isEmpty { g._touchesFinished() }
        }
    }

    /// Whether a recognizer that delays `touchesBegan` (`delaysTouchesBegan`) is still deciding on the touch.
    private static func isDelayed(_ touch: UITouch) -> Bool {
        touch._gestureRecognizers.contains { $0.delaysTouchesBegan && $0.isEnabled && $0.state == .possible }
    }

    /// Sends the views `touchesBegan` for touches no longer delayed, then (unless `startingOnly`) the
    /// touches' current phase to views that have begun.
    private func deliverToViews(_ touches: [UITouch], event: UIEvent, startingOnly: Bool) {
        let live = touches.filter { !$0._cancelledForView }
        let starting = live.filter { !$0._viewBegan && $0.phase != .cancelled && !Self.isDelayed($0) }
        for (view, group) in Self.group(starting) {
            // The scroll view the touch is in may keep it from its content.
            var ancestor = view.superview
            while let a = ancestor, !(a is UIScrollView) { ancestor = a.superview }
            if let scrollView = ancestor as? UIScrollView, !scrollView.touchesShouldBegin(Set(group), with: event, in: view) {
                group.forEach { $0._cancelledForView = true }
                continue
            }
            group.forEach { $0._viewBegan = true }
            let phases = group.map(\.phase)
            group.forEach { $0.phase = .began }
            view.touchesBegan(Set(group), with: event)
            for (t, phase) in zip(group, phases) { t.phase = phase }
        }
        guard !startingOnly else { return }
        let ongoing = live.filter { $0._viewBegan && !$0._cancelledForView }
        for phase in [UITouch.Phase.moved, .ended, .cancelled] {
            let ts = ongoing.filter { $0.phase == phase }
            for (view, group) in Self.group(ts) {
                let set = Set(group)
                switch phase {
                case .moved: view.touchesMoved(set, with: event)
                case .ended: view.touchesEnded(set, with: event)
                default: view.touchesCancelled(set, with: event)
                }
            }
        }
    }

    /// A recognizer recognized between events (a long press's timer): as on iOS, the views lose its touches
    /// now, not at the next touch event.
    func cancelTouches(recognizedBy recognizer: UIGestureRecognizer) {
        guard recognizer.cancelsTouchesInView else { return }
        let taken = touches.values.filter { $0._gestureRecognizers.contains { $0 === recognizer } && !$0._cancelledForView }
        guard !taken.isEmpty else { return }
        for t in taken { t._cancelledForView = true }
        for (view, group) in Self.group(taken.filter(\._viewBegan)) {
            let phases = group.map(\.phase)
            group.forEach { $0.phase = .cancelled }
            view.touchesCancelled(Set(group), with: event)
            for (t, phase) in zip(group, phases) { t.phase = phase }
        }
    }

    /// A recognizer that delays `touchesBegan` failed between events (a timer): the views get the
    /// touches it held back.
    func releaseDelayedTouches() {
        let held = touches.values.filter { !$0._viewBegan && !$0._cancelledForView }
        guard !held.isEmpty else { return }
        deliverToViews(Array(held), event: event, startingOnly: true)
    }

    private static func group(_ touches: [UITouch]) -> [(UIView, [UITouch])] {
        var result: [(UIView, [UITouch])] = []
        for t in touches {
            guard let v = t.view else { continue }
            if let i = result.firstIndex(where: { $0.0 === v }) { result[i].1.append(t) } else { result.append((v, [t])) }
        }
        return result
    }
}

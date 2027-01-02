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

extension UIGestureRecognizer.State {
    public static var recognized: UIGestureRecognizer.State { .ended }
}

@preconcurrency @MainActor open class UIGestureRecognizer: NSObject {
    /// Targets are held weakly, as on iOS: a recognizer never keeps its target alive.
    private var targets: [(target: _WeakTarget, action: Selector)] = []
    /// Objects the recognizer keeps for a target it made itself (Interface Builder's call forwarding).
    final var _retainedActionTargets: [AnyObject] = []
    private var handlers: [(UIGestureRecognizer) -> Void] = []

    public init(target: Any?, action: Selector?) {
        super.init()
        if let target, let action { addTarget(target, action: action) }
    }

    public override convenience init() { self.init(target: nil, action: nil) }
    public convenience init?(coder: NSCoder) { self.init(target: nil, action: nil) }

    /// Android addition: a recognizer that calls a closure, since `#selector` needs the ObjC runtime.
    public convenience init(handler: @escaping (UIGestureRecognizer) -> Void) {
        self.init(target: nil, action: nil)
        handlers.append(handler)
    }

    /// Android addition: another closure to call when the state changes, as `addTarget(_:action:)` would.
    public func addTarget(handler: @escaping (UIGestureRecognizer) -> Void) { handlers.append(handler) }

    /// The target must adopt `SelectorPerforming` to be called on Android.
    open func addTarget(_ target: Any, action: Selector) { targets.append((_WeakTarget(target as AnyObject), action)) }

    open func removeTarget(_ target: Any?, action: Selector?) {
        targets.removeAll { entry in
            (target == nil || entry.target.object === (target as AnyObject)) && (action == nil || entry.action == action!)
        }
    }

    weak var _view: UIView?
    open var view: UIView? { _view }
    open weak var delegate: (any UIGestureRecognizerDelegate)?
    open var isEnabled = true {
        didSet { if !isEnabled, state == .began || state == .changed { state = .cancelled } }
    }
    open var cancelsTouchesInView = true
    open var delaysTouchesBegan = false
    open var delaysTouchesEnded = true
    open var name: String?

    // The informal accessibility protocol, which iOS gives every NSObject: a recognizer isn't a UIResponder here,
    // so it gets the properties apps set on it. As on iOS, nothing reads them: a recognizer's view is what the
    // screen reader reads.
    open var isAccessibilityElement = false
    open var accessibilityLabel: String?
    open var accessibilityHint: String?
    open var accessibilityValue: String?

    /// Touches this recognizer is tracking.
    var _touches: [UITouch] = []
    open var numberOfTouches: Int { _touches.count }

    // MARK: State

    private var _state: UIGestureRecognizer.State = .possible
    open var state: UIGestureRecognizer.State {
        get { _state }
        set { _transition(to: newValue) }
    }

    var _hasRecognized: Bool { [.began, .changed, .ended].contains(_state) }
    /// Following a touch: touches it's tracking, or recognized and going.
    package var _isTracking: Bool { !_touches.isEmpty || _state == .began || _state == .changed }

    private func _transition(to newValue: UIGestureRecognizer.State) {
        var next = newValue
        // Leaving `possible` to begin or recognize asks the view, the delegate and any recognizers this one
        // waits for.
        if _state == .possible, next == .began || next == .ended {
            let requirements = _failureRequirements + _dynamicFailureRequirements()
            let allowed = _viewsAllowBegin()
                && (delegate.flatMap { d in _OptionalRequirement.probe { d.gestureRecognizerShouldBegin(self) } } ?? true)
            if !allowed || requirements.contains(where: { $0._hasRecognized }) {
                next = .failed
            } else if requirements.contains(where: { $0._blocksDependents }) {
                // Wait until the recognizers this one requires to fail have failed.
                for r in requirements where !r._dependents.contains(where: { $0.value === self }) {
                    r._dependents.append(WeakRecognizer(value: self))
                }
                _waitingFor = requirements
                _pendingState = next
                return
            }
        }
        _state = next
        switch next {
        case .began, .ended:
            _pendingState = nil
            _preventOthers()
            _dependentsFail()
            _sendActions()
        case .changed, .cancelled:
            _sendActions()
        case .failed:
            _pendingState = nil
            _dependentsMayProceed()
        default: break
        }
    }

    /// As on iOS, the views the touches are in, up to and including this recognizer's view, may each veto
    /// it with `gestureRecognizerShouldBegin(_:)` (so a control can keep an ancestor's recognizer away).
    private func _viewsAllowBegin() -> Bool {
        var asked: [UIView] = []
        func ask(_ v: UIView) -> Bool {
            guard !asked.contains(where: { $0 === v }) else { return true }
            asked.append(v)
            return v.gestureRecognizerShouldBegin(self)
        }
        for t in _touches {
            var v = t.view
            while let current = v, current !== view {
                if _isSingleTap, Self._editsOnTap(current) { return false }
                if !ask(current) { return false }
                v = current.superview
            }
        }
        if let view, !ask(view) { return false }
        return true
    }

    private var _isSingleTap: Bool {
        guard let tap = self as? UITapGestureRecognizer else { return false }
        return tap.numberOfTapsRequired == 1 && tap.numberOfTouchesRequired == 1
    }

    /// As on iOS, an enabled text field or an editable text view takes a one-finger single tap from a tap
    /// recognizer on one of its ancestors: its own text interaction recognizes the tap first, so it begins
    /// editing and the ancestor's action doesn't run. (Measured in the simulator: the ancestor's recognizer
    /// fails, though the field's `gestureRecognizerShouldBegin(_:)` returns true, so that stays as it is.)
    private static func _editsOnTap(_ view: UIView) -> Bool {
        if let field = view as? UITextField { return field.isEnabled }
        if let text = view as? UITextView { return text.isEditable }
        return false
    }

    private func _sendActions() {
        for h in handlers { h(self) }
        for t in targets {
            if let performer = t.target.object as? SelectorPerforming { performer.perform(t.action, with: self) }
        }
    }

    /// Fails or cancels the other recognizers on these touches, unless they may recognize together.
    private func _preventOthers() {
        var others: [UIGestureRecognizer] = []
        for t in _touches { for g in t._gestureRecognizers where g !== self && !others.contains(where: { $0 === g }) { others.append(g) } }
        for other in others where !_simultaneous(with: other) && !other._failureRequirements.contains(where: { $0 === self }) {
            guard canPrevent(other), other.canBePrevented(by: self) else { continue }
            switch other.state {
            case .possible: other.state = .failed
            case .began, .changed: other.state = .cancelled
            default: break
            }
        }
    }

    private func _simultaneous(with other: UIGestureRecognizer) -> Bool {
        let mine = delegate.flatMap { d in _OptionalRequirement.probe { d.gestureRecognizer(self, shouldRecognizeSimultaneouslyWith: other) } } ?? false
        let theirs = other.delegate.flatMap { d in _OptionalRequirement.probe { d.gestureRecognizer(other, shouldRecognizeSimultaneouslyWith: self) } } ?? false
        return mine || theirs
    }

    // MARK: Failure requirements

    private var _failureRequirements: [UIGestureRecognizer] = []
    private var _dependents: [WeakRecognizer] = []
    /// The state this recognizer will enter once the recognizers it waits for have failed.
    private var _pendingState: UIGestureRecognizer.State?
    private var _pendingRecognition: Bool { _pendingState != nil }
    /// The recognizers a pending recognition waits for: explicit and dynamic requirements.
    private var _waitingFor: [UIGestureRecognizer] = []
    private struct WeakRecognizer { weak var value: UIGestureRecognizer? }

    open func require(toFail otherGestureRecognizer: UIGestureRecognizer) {
        guard !_failureRequirements.contains(where: { $0 === otherGestureRecognizer }) else { return }
        _failureRequirements.append(otherGestureRecognizer)
        otherGestureRecognizer._dependents.append(WeakRecognizer(value: self))
    }

    /// Whether this recognizer is still deciding on touches, so recognizers that require it to fail wait.
    /// One that isn't receiving touches doesn't hold others up.
    var _blocksDependents: Bool { _state == .possible && (!_touches.isEmpty || _isAwaitingMoreTouches) }
    /// Overridden by recognizers that stay undecided between touches (a multi-tap between its taps).
    var _isAwaitingMoreTouches: Bool { false }

    /// Recognizers on the same touches that the subclass hooks or the delegates say this one must wait for.
    private func _dynamicFailureRequirements() -> [UIGestureRecognizer] {
        var others: [UIGestureRecognizer] = []
        for t in _touches { for g in t._gestureRecognizers where g !== self && !others.contains(where: { $0 === g }) { others.append(g) } }
        return others.filter { other in
            guard !_failureRequirements.contains(where: { $0 === other }) else { return false }
            if shouldRequireFailure(of: other) || other.shouldBeRequiredToFail(by: self) { return true }
            if let d = delegate, _OptionalRequirement.probe({ d.gestureRecognizer(self, shouldRequireFailureOf: other) }) == true { return true }
            if let d = other.delegate, _OptionalRequirement.probe({ d.gestureRecognizer(other, shouldBeRequiredToFailBy: self) }) == true { return true }
            return false
        }
    }

    private func _dependentsMayProceed() {
        for d in _dependents {
            guard let g = d.value, let pending = g._pendingState else { continue }
            let requirements = g._waitingFor.isEmpty ? g._failureRequirements : g._waitingFor
            if requirements.contains(where: { $0._hasRecognized }) {
                g._pendingState = nil
                g._waitingFor = []
                g._state = .failed
            } else if !requirements.contains(where: { $0._blocksDependents }) {
                g._pendingState = nil
                g._waitingFor = []
                g._state = .possible
                g.state = pending
            } else {
                continue
            }
            if g._touches.allSatisfy({ $0.phase == .ended || $0.phase == .cancelled }) { g._touchesFinished() }
        }
    }

    /// This one recognized: recognizers waiting for it to fail fail instead.
    private func _dependentsFail() {
        for d in _dependents {
            guard let g = d.value, g._pendingRecognition || g.state == .possible else { continue }
            // Only those that require this one (explicitly or dynamically) and share its touches are affected.
            let requires = g._failureRequirements.contains(where: { $0 === self }) || g._waitingFor.contains(where: { $0 === self })
            guard requires else { continue }
            if !g._pendingRecognition && !g._touches.contains(where: { t in _touches.contains { $0 === t } }) && !g._isAwaitingMoreTouches { continue }
            g._pendingState = nil
            g._waitingFor = []
            g._state = .failed
            if g._touches.allSatisfy({ $0.phase == .ended || $0.phase == .cancelled }) { g._touchesFinished() }
        }
    }

    open func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool { true }
    open func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool { true }
    open func shouldRequireFailure(of otherGestureRecognizer: UIGestureRecognizer) -> Bool { false }
    open func shouldBeRequiredToFail(by otherGestureRecognizer: UIGestureRecognizer) -> Bool { false }
    open func shouldReceive(_ event: UIEvent) -> Bool { true }

    /// Whether a new touch goes to this recognizer: its type must be allowed (and, with
    /// `requiresExclusiveTouchType`, the same as the touches it already tracks), then the subclass hook and
    /// the delegate are asked about the event, then the delegate about the touch, in iOS's order.
    func _shouldReceive(_ touch: UITouch, event: UIEvent? = nil) -> Bool {
        guard allowedTouchTypes.contains(where: { $0.intValue == touch.type.rawValue }) else { return false }
        if requiresExclusiveTouchType, _touches.contains(where: { $0.type != touch.type }) { return false }
        if let event {
            guard shouldReceive(event) else { return false }
            if let d = delegate, _OptionalRequirement.probe({ d.gestureRecognizer(self, shouldReceive: event) }) == false { return false }
        }
        return delegate.flatMap { d in _OptionalRequirement.probe { d.gestureRecognizer(self, shouldReceive: touch) } } ?? true
    }

    /// Whether a key press would go to this recognizer (its type allowed, and the delegate agrees).
    func _shouldReceive(_ press: UIPress) -> Bool {
        guard allowedPressTypes.contains(where: { $0.intValue == press.type.rawValue }) else { return false }
        return delegate.flatMap { d in _OptionalRequirement.probe { d.gestureRecognizer(self, shouldReceive: press) } } ?? true
    }

    // MARK: Input types

    /// `UITouch.TouchType` raw values this recognizer accepts: every type by default.
    open var allowedTouchTypes: [NSNumber] = [0, 1, 2, 3].map { NSNumber(value: $0) }
    /// `UIPress.PressType` raw values this recognizer accepts: every type by default.
    open var allowedPressTypes: [NSNumber] = [0, 1, 2, 3, 4, 5, 6].map { NSNumber(value: $0) }
    /// Whether the recognizer ignores touches of another type than the ones it's tracking (true, as on iOS).
    open var requiresExclusiveTouchType = true
    /// Mouse buttons down: none for touches from a finger or a pen.
    open var buttonMask: UIEvent.ButtonMask { _touches.contains { $0.type == .indirectPointer } ? .primary : [] }
    /// The hardware keyboard's modifier keys held now.
    open var modifierFlags: UIKeyModifierFlags { _KeyCommandRouter.modifierFlags }

    // MARK: Presses (subclasses override; Android delivers key presses to responders, not recognizers)

    open func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent) {}
    open func pressesChanged(_ presses: Set<UIPress>, with event: UIPressesEvent) {}
    open func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent) {}
    open func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent) {}
    /// Android reports touch properties once, so estimates are never updated.
    open func touchesEstimatedPropertiesUpdated(_ touches: Set<UITouch>) {}

    // MARK: Touches (subclasses override)

    open func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {}
    open func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {}
    open func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {}
    open func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        if state == .began || state == .changed { state = .cancelled } else if state == .possible { state = .failed }
    }

    open func ignore(_ touch: UITouch, for event: UIEvent) {
        _touches.removeAll { $0 === touch }
        touch._gestureRecognizers.removeAll { $0 === self }
    }

    /// Android delivers key presses to responders, not recognizers: there's nothing to stop tracking.
    open func ignore(_ button: UIPress, for event: UIPressesEvent) {}

    open func reset() {}

    func _deliver(_ touches: [UITouch], event: UIEvent) {
        guard isEnabled, state != .failed, state != .cancelled, state != .ended else { return }
        for t in touches where t.phase == .began && !_touches.contains(where: { $0 === t }) { _touches.append(t) }
        for phase in [UITouch.Phase.began, .moved, .ended, .cancelled] {
            let set = Set(touches.filter { $0.phase == phase })
            guard !set.isEmpty else { continue }
            switch phase {
            case .began: touchesBegan(set, with: event)
            case .moved: touchesMoved(set, with: event)
            case .ended: touchesEnded(set, with: event)
            default: touchesCancelled(set, with: event)
            }
        }
    }

    /// All touches ended: a finished recognizer goes back to `possible`.
    func _touchesFinished() {
        _touches.removeAll()
        if _pendingRecognition { return }
        _waitingFor = []
        switch _state {
        case .ended, .cancelled, .failed:
            _state = .possible
            reset()
        case .possible:
            break
        default:
            break
        }
    }

    // MARK: Location

    open func location(in view: UIView?) -> CGPoint {
        let live = _touches.isEmpty ? _lastTouches : _touches
        guard !live.isEmpty else { return .zero }
        var x: CGFloat = 0, y: CGFloat = 0
        for t in live { let p = t.location(in: view); x += p.x; y += p.y }
        return CGPoint(x: x / CGFloat(live.count), y: y / CGFloat(live.count))
    }

    open func location(ofTouch touchIndex: Int, in view: UIView?) -> CGPoint {
        let live = _touches.isEmpty ? _lastTouches : _touches
        guard live.indices.contains(touchIndex) else { return .zero }
        return live[touchIndex].location(in: view)
    }

    /// The touches of the last gesture, so `location(in:)` still answers in the action after they ended.
    var _lastTouches: [UITouch] = []

    // MARK: @generated stubs begin UIGestureRecognizer
    // MARK: @generated stubs end
}

// MARK: - Tap

@preconcurrency @MainActor open class UITapGestureRecognizer: UIGestureRecognizer {
    open var numberOfTapsRequired = 1
    open var numberOfTouchesRequired = 1
    /// Mouse buttons a pointer's click must use; taps from fingers and pens ignore it.
    open var buttonMaskRequired: UIEvent.ButtonMask = .primary
    private var taps = 0
    private var start = CGPoint.zero
    private var maxTouches = 0
    private var timeout: DispatchWorkItem?

    open override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        timeout?.cancel()
        // From where the fingers on the screen now are: another finger joining moves their middle.
        start = location(in: nil)
        maxTouches = max(maxTouches, _touches.count)
        _lastTouches = _touches
    }

    open override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        if hasMovedTooFar { state = .failed }
    }

    /// Further than a tap may move (10 pt).
    private var hasMovedTooFar: Bool {
        let p = location(in: nil)
        return hypot(p.x - start.x, p.y - start.y) > 10
    }

    open override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        _lastTouches = _touches
        let remaining = _touches.filter { $0.phase != .ended && $0.phase != .cancelled }
        guard remaining.isEmpty else { return }
        // A quick flick may have no moves between its start and end.
        guard maxTouches == numberOfTouchesRequired, !hasMovedTooFar else { state = .failed; return }
        taps += 1
        maxTouches = 0
        if taps >= numberOfTapsRequired {
            state = .ended
        } else {
            // Wait for the next tap; fail if it doesn't come in time.
            let work = DispatchWorkItem { [weak self] in
                guard let self, self.state == .possible else { return }
                self.state = .failed
                self._touchesFinished()
            }
            timeout = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: work)
        }
    }

    override var _isAwaitingMoreTouches: Bool { taps > 0 && taps < numberOfTapsRequired }

    override func _touchesFinished() {
        // Between the taps of a multi-tap, stay `possible` with the count so far.
        if state == .possible && taps > 0 && taps < numberOfTapsRequired { _touches.removeAll(); return }
        super._touchesFinished()
    }

    open override func reset() {
        taps = 0
        maxTouches = 0
        timeout?.cancel()
        timeout = nil
    }

    // MARK: @generated stubs begin UITapGestureRecognizer
    // MARK: @generated stubs end
}

// MARK: - Pan

@preconcurrency @MainActor open class UIPanGestureRecognizer: UIGestureRecognizer {
    open var minimumNumberOfTouches = 1
    open var maximumNumberOfTouches = Int.max
    /// Scroll-wheel and trackpad scrolls Android doesn't send as touches; stored only.
    open var allowedScrollTypesMask: UIScrollTypeMask = []
    /// The touches' centroid (window coordinates) the translation is measured from.
    private var origin = CGPoint.zero
    /// Translation (window coordinates) carried over from before the last rebase.
    private var offset = CGPoint.zero
    /// The translation as of the last event, in window coordinates.
    private var current = CGPoint.zero
    /// Recent translations in window coordinates, for `velocity(in:)`.
    private var samples: [(time: TimeInterval, point: CGPoint)] = []
    /// How far the touches must move before the pan begins, in points: 10, or what a SwiftUI drag gesture asks for.
    var _hysteresis: CGFloat { _minimumDistance ?? 10 }
    package var _minimumDistance: CGFloat?
    /// Whether a pan that has moved past the hysteresis may begin (a screen edge pan checks its direction).
    func _canBegin(translation: CGPoint) -> Bool { true }
    /// How much history `velocity(in:)` looks at.
    private static let velocityWindow: TimeInterval = 0.1

    private var liveTouches: [UITouch] { _touches.filter { $0.phase != .ended && $0.phase != .cancelled } }

    private static func centroid(_ touches: [UITouch]) -> CGPoint? {
        guard !touches.isEmpty else { return nil }
        var x: CGFloat = 0, y: CGFloat = 0
        for t in touches { x += t._location.x; y += t._location.y }
        return CGPoint(x: x / CGFloat(touches.count), y: y / CGFloat(touches.count))
    }

    /// Measures the translation from the centroid of `touches`.
    private func measure(_ touches: [UITouch]) {
        guard let p = Self.centroid(touches) else { return }
        current = CGPoint(x: p.x - origin.x + offset.x, y: p.y - origin.y + offset.y)
    }

    /// Touches came or went: measure from the new centroid so the translation doesn't jump.
    private func rebase() {
        offset = current
        origin = Self.centroid(liveTouches) ?? origin
    }

    private func addSample(_ time: TimeInterval) {
        samples.append((time, current))
        samples.removeAll { time - $0.time > Self.velocityWindow }
    }

    open override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        if state == .possible && _touches.count == touches.count {
            origin = Self.centroid(liveTouches) ?? .zero
            offset = .zero
            current = .zero
            samples = [(event.timestamp, .zero)]
        } else {
            rebase()
        }
        _lastTouches = _touches
    }

    open override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        // A single finger's positions batched into this move count toward the velocity, at their own times.
        if liveTouches.count == 1, let earlier = event.coalescedTouches(for: liveTouches[0])?.dropLast(), !earlier.isEmpty {
            for sample in earlier {
                current = CGPoint(x: sample._location.x - origin.x + offset.x, y: sample._location.y - origin.y + offset.y)
                addSample(sample.timestamp)
            }
        }
        measure(liveTouches)
        addSample(event.timestamp)
        if state == .possible {
            let count = liveTouches.count
            guard count >= minimumNumberOfTouches, count <= maximumNumberOfTouches else { return }
            if hypot(current.x, current.y) > _hysteresis { state = _canBegin(translation: current) ? .began : .failed }
        } else if state == .began || state == .changed {
            state = .changed
        }
    }

    open override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        _lastTouches = _touches
        // Measure with the lifting fingers' last positions, then carry on from the ones still down.
        measure(liveTouches + _touches.filter { touches.contains($0) })
        let remaining = liveTouches
        guard remaining.isEmpty else {
            rebase()
            return
        }
        // The lift counts as a sample, so a finger that rested before lifting has no velocity.
        addSample(event.timestamp)
        if state == .began || state == .changed { state = .ended } else if state == .possible { state = .failed }
    }

    /// Converts a window-space vector into `view`'s coordinates.
    private func vector(_ v: CGPoint, in view: UIView?) -> CGPoint {
        guard let view, let window = view.window else { return v }
        let a = view.convert(CGPoint.zero, from: window), b = view.convert(v, from: window)
        return CGPoint(x: b.x - a.x, y: b.y - a.y)
    }

    /// Movement since the gesture started, in the view's coordinates.
    open func translation(in view: UIView?) -> CGPoint { vector(current, in: view) }

    open func setTranslation(_ translation: CGPoint, in view: UIView?) {
        var t = translation
        if let view, let window = view.window {
            let a = window.convert(CGPoint.zero, from: view), b = window.convert(translation, from: view)
            t = CGPoint(x: b.x - a.x, y: b.y - a.y)
        }
        // Keep the velocity history continuous with the new translation.
        let shift = CGPoint(x: t.x - current.x, y: t.y - current.y)
        samples = samples.map { ($0.time, CGPoint(x: $0.point.x + shift.x, y: $0.point.y + shift.y)) }
        current = t
        rebase()
    }

    /// Points per second, from the movement over the last tenth of a second (a least-squares slope, so
    /// one uneven sample doesn't dominate).
    open func velocity(in view: UIView?) -> CGPoint {
        guard samples.count >= 2, let first = samples.first, let last = samples.last, last.time > first.time else { return .zero }
        let n = CGFloat(samples.count)
        let t0 = first.time
        var st: CGFloat = 0, stt: CGFloat = 0, sx: CGFloat = 0, sy: CGFloat = 0, stx: CGFloat = 0, sty: CGFloat = 0
        for s in samples {
            let t = CGFloat(s.time - t0)
            st += t; stt += t * t; sx += s.point.x; sy += s.point.y; stx += t * s.point.x; sty += t * s.point.y
        }
        let denom = n * stt - st * st
        var v: CGPoint
        if denom > 1e-12 {
            v = CGPoint(x: (n * stx - st * sx) / denom, y: (n * sty - st * sy) / denom)
        } else {
            let dt = CGFloat(last.time - first.time)
            v = CGPoint(x: (last.point.x - first.point.x) / dt, y: (last.point.y - first.point.y) / dt)
        }
        return vector(v, in: view)
    }

    open override func reset() {
        samples = []
        offset = .zero
        current = .zero
    }

    // MARK: @generated stubs begin UIPanGestureRecognizer
    // MARK: @generated stubs end
}

// MARK: - Long press

/// Press and hold: begins once `numberOfTouchesRequired` fingers have stayed within `allowableMovement`
/// for `minimumPressDuration` (after `numberOfTapsRequired` quick taps, for a tap-and-hold), then reports
/// `.changed` as they move and `.ended` when they lift, as on iOS.
@preconcurrency @MainActor open class UILongPressGestureRecognizer: UIGestureRecognizer {
    open var minimumPressDuration: TimeInterval = 0.5
    open var allowableMovement: CGFloat = 10
    open var numberOfTapsRequired = 0
    open var numberOfTouchesRequired = 1
    private var start = CGPoint.zero
    private var timer: DispatchWorkItem?
    /// Taps completed before the press.
    private var taps = 0
    private var tapTimeout: DispatchWorkItem?
    /// The most fingers down at once in the current touch sequence.
    private var maxTouches = 0

    private var liveTouches: [UITouch] { _touches.filter { $0.phase != .ended && $0.phase != .cancelled } }

    open override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        _lastTouches = _touches
        guard state == .possible else { return }
        tapTimeout?.cancel()
        let count = liveTouches.count
        maxTouches = max(maxTouches, count)
        if count > numberOfTouchesRequired {
            timer?.cancel()
            state = .failed
            return
        }
        start = location(in: nil)
        // The press starts once the taps before it are done and all its fingers are down.
        guard taps >= numberOfTapsRequired, count == numberOfTouchesRequired else { return }
        timer?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                // A recognizer disabled while the finger rested gets no touches, so it mustn't begin either.
                guard let self, self.isEnabled, self.state == .possible, self.liveTouches.count == self.numberOfTouchesRequired else { return }
                self.state = .began
                if self.state == .began { _TouchRouter.shared.cancelTouches(recognizedBy: self) }
                if self.state == .possible || self.state == .failed { self._timerFailed() }
            }
        }
        timer = work
        DispatchQueue.main.asyncAfter(deadline: .now() + minimumPressDuration, execute: work)
    }

    /// The press couldn't begin when its time came (a recognizer it waits for, or the delegate, said no).
    private func _timerFailed() {
        if state == .failed, _touches.allSatisfy({ $0.phase == .ended || $0.phase == .cancelled }) { _touchesFinished() }
    }

    open override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        let p = location(in: nil)
        if state == .possible {
            if hypot(p.x - start.x, p.y - start.y) > allowableMovement {
                timer?.cancel()
                state = .failed
            }
        } else if state == .began || state == .changed {
            state = .changed
        }
    }

    open override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        _lastTouches = _touches
        if state == .began || state == .changed {
            // The gesture ends when its fingers lift; with several, the first lift ends it.
            timer?.cancel()
            state = .ended
            return
        }
        guard state == .possible else { return }
        timer?.cancel()
        guard liveTouches.isEmpty else { return }
        // Fingers lifted before the press began: a tap toward `numberOfTapsRequired`, or a failure.
        if taps < numberOfTapsRequired, maxTouches == numberOfTouchesRequired {
            taps += 1
            maxTouches = 0
            let work = DispatchWorkItem { [weak self] in
                MainActor.assumeIsolated {
                    guard let self, self.state == .possible else { return }
                    self.state = .failed
                    self._touchesFinished()
                }
            }
            tapTimeout = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: work)
        } else {
            state = .failed
        }
    }

    override var _isAwaitingMoreTouches: Bool { taps > 0 && state == .possible }

    open override func reset() {
        timer?.cancel()
        timer = nil
        tapTimeout?.cancel()
        tapTimeout = nil
        taps = 0
        maxTouches = 0
    }

    // MARK: @generated stubs begin UILongPressGestureRecognizer
    // MARK: @generated stubs end
}

/// A weak reference to a recognizer's target.
struct _WeakTarget {
    weak var object: AnyObject?
    init(_ object: AnyObject) { self.object = object }
}

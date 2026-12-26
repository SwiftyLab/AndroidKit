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

// MARK: - UIDragInteraction

/// Lets the user lift items from a view with a press and drag them to a drop interaction elsewhere in the
/// app. A press of `liftDelay` lifts the delegate's items (`itemsForBeginning`); moving the finger begins the
/// session and the previews follow it; lifting the finger drops them on the drop interaction under it, or
/// sends them back. A tap on another draggable view while dragging adds its items (`itemsForAddingTo`).
@preconcurrency @MainActor open class UIDragInteraction: NSObject, UIInteraction {
    private weak var _delegate: (any UIDragInteractionDelegate)?
    private weak var _view: UIView?
    /// A delegate UIKit made for the interaction (a list's or a text view's), kept alive by it.
    var _retainedDelegate: AnyObject?

    public init(delegate: any UIDragInteractionDelegate) {
        _delegate = delegate
        super.init()
        _isEnabled = Self.isEnabledByDefault
    }

    public override convenience init() {
        self.init(_noDelegate: ())
    }

    init(_noDelegate: Void) {
        super.init()
        _isEnabled = Self.isEnabledByDefault
    }

    open var delegate: (any UIDragInteractionDelegate)? { _delegate }
    open var view: UIView? { _view }

    /// Android phones lift items for dragging by default, like an iPad (an iPhone's interactions start
    /// disabled): Android lets any app drag inside itself.
    open class var isEnabledByDefault: Bool { true }

    private var _isEnabled = true
    open var isEnabled: Bool {
        get { _isEnabled }
        set {
            _isEnabled = newValue
            _lift.isEnabled = newValue
            _pointerDrag.isEnabled = newValue && allowsPointerDragBeforeLiftDelay
            _addTap.isEnabled = newValue && !_DragSession.active.isEmpty
        }
    }

    /// Whether other gestures on the view (a scroll view's pan, a context menu's press) may go on while the
    /// items lift. Off by default: the lift cancels them.
    open var allowsSimultaneousRecognitionDuringLift = false
    /// A pointer (a mouse) drags at once rather than after the press. On by default, as on iOS.
    open var allowsPointerDragBeforeLiftDelay = true {
        didSet { _pointerDrag.isEnabled = isEnabled && allowsPointerDragBeforeLiftDelay }
    }
    open var liftBehavior: UIDragInteraction.LiftBehavior = .default

    /// How long a finger presses before the items lift.
    var _liftDelay: TimeInterval { _liftDelayOverride ?? (liftBehavior == .extended ? 0.65 : 0.5) }
    /// Text views lift sooner, before their own press-and-hold selects a word.
    var _liftDelayOverride: TimeInterval?

    // MARK: Gestures

    private let _gestureDelegate = _DragGestureDelegate()

    lazy var _lift: UILongPressGestureRecognizer = {
        let recognizer = UILongPressGestureRecognizer { [weak self] in self?._handleLift($0) }
        recognizer.minimumPressDuration = _liftDelay
        recognizer.name = "com.apple.UIKit.dragInitiation"
        recognizer.delegate = _gestureDelegate
        return recognizer
    }()

    /// A mouse (or other indirect pointer) that presses and moves lifts the items at once, without the
    /// press's delay. Fingers never reach it.
    lazy var _pointerDrag: UIPanGestureRecognizer = {
        let recognizer = UIPanGestureRecognizer { [weak self] in self?._handleLift($0) }
        recognizer.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.indirectPointer.rawValue)]
        recognizer.name = "com.apple.UIKit.pointerDragInitiation"
        recognizer.delegate = _gestureDelegate
        return recognizer
    }()

    /// The interactions in views, to switch their add-items taps on while a drag runs.
    static var _live: [_WeakDragInteraction] = []

    static func _sessionsChanged() {
        let dragging = !_DragSession.active.isEmpty
        _live = _live.filter { $0.value?.view != nil }
        for entry in _live { if let i = entry.value { i._addTap.isEnabled = i.isEnabled && dragging } }
    }

    /// A tap while another finger drags adds this view's items to that drag.
    lazy var _addTap: UITapGestureRecognizer = {
        let recognizer = UITapGestureRecognizer { [weak self] in
            if $0.state == .ended { self?._handleAddTap($0) }
        }
        recognizer.name = "com.apple.UIKit.dragAddItems"
        recognizer.delegate = _gestureDelegate
        recognizer.cancelsTouchesInView = false
        return recognizer
    }()

    open func willMove(to view: UIView?) {
        if let old = _view {
            old.removeGestureRecognizer(_lift)
            old.removeGestureRecognizer(_pointerDrag)
            old.removeGestureRecognizer(_addTap)
        }
    }

    open func didMove(to view: UIView?) {
        _view = view
        _gestureDelegate.interaction = self
        guard let view else { return }
        _lift.minimumPressDuration = _liftDelay
        _lift.isEnabled = isEnabled
        // The add-items tap only listens while a drag is under way (so the view doesn't count as tappable
        // otherwise, for accessibility).
        _addTap.isEnabled = isEnabled && !_DragSession.active.isEmpty
        UIDragInteraction._live = UIDragInteraction._live.filter { $0.value != nil && $0.value !== self } + [_WeakDragInteraction(value: self)]
        _pointerDrag.isEnabled = isEnabled && allowsPointerDragBeforeLiftDelay
        view.addGestureRecognizer(_lift)
        view.addGestureRecognizer(_pointerDrag)
        view.addGestureRecognizer(_addTap)
        // A mouse drag in a scroll view (a list) drags its items; the scroll view's pan waits for the
        // pointer drag to fail, which it does at once away from items. Fingers don't make it wait.
        (view as? UIScrollView)?.panGestureRecognizer.require(toFail: _pointerDrag)
    }

    // MARK: Lifting

    private(set) var _session: _DragSession?

    /// The press is about to lift: are there items here? Asks `itemsForBeginning` and keeps them.
    func _shouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
        if recognizer === _addTap {
            return _DragSession.active.contains { !$0.isEnded && $0.didBegin }
        }
        if let s = _session, _DragSession.active.contains(where: { $0 === s }) { return false }
        guard isEnabled, let view = _view, let window = view.window, let delegate = _delegate else { return false }
        var point = recognizer.location(in: nil)
        if let pan = recognizer as? UIPanGestureRecognizer {
            // A pointer drag asks for the items where the button went down.
            let t = pan.translation(in: nil)
            point = CGPoint(x: point.x - t.x, y: point.y - t.y)
        }
        let session = _DragSession(interaction: self, window: window, location: point)
        let items = delegate.dragInteraction(self, itemsForBeginning: session)
        guard !items.isEmpty else { return false }
        session.add(items, from: view)
        _session = session
        return true
    }

    private func _handleLift(_ recognizer: UIGestureRecognizer) {
        guard let session = _session else { return }
        let point = recognizer.location(in: nil)
        switch recognizer.state {
        case .began:
            _DragController.lift(session, at: point)
        case .changed:
            _DragController.move(session, to: point)
        case .ended:
            _DragController.end(session, at: point)
            _session = nil
        case .cancelled, .failed:
            _DragController.cancel(session)
            _session = nil
        default:
            break
        }
    }

    private func _handleAddTap(_ recognizer: UIGestureRecognizer) {
        guard let view = _view, let delegate = _delegate else { return }
        let sessions = _DragSession.active.filter { !$0.isEnded && $0.didBegin }
        guard !sessions.isEmpty else { return }
        let point = recognizer.location(in: view)
        let target: _DragSession?
        if sessions.count == 1 {
            target = sessions[0]
        } else {
            target = delegate.dragInteraction(self, sessionForAddingItems: sessions, withTouchAt: point) as? _DragSession ?? sessions.first
        }
        guard let session = target,
              let items = _OptionalRequirement.probe({ delegate.dragInteraction(self, itemsForAddingTo: session, withTouchAt: point) }),
              !items.isEmpty else { return }
        _DragController.add(items, to: session, from: self)
    }

    // MARK: @generated stubs begin UIDragInteraction
    // MARK: @generated stubs end
}

struct _WeakDragInteraction { weak var value: UIDragInteraction? }

/// Lets a lift begin only with items, and lets it run beside other gestures when the interaction allows.
final class _DragGestureDelegate: NSObject, UIGestureRecognizerDelegate {
    weak var interaction: UIDragInteraction?

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        interaction?._shouldBegin(gestureRecognizer) ?? false
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        guard let interaction else { return false }
        if gestureRecognizer === interaction._addTap { return true }
        // A context menu opens on the same press; dragging away from it closes the menu (see `_DragController`).
        if other.name == "com.apple.UIKit.contextMenuInteraction" { return true }
        return interaction.allowsSimultaneousRecognitionDuringLift
    }
}

// MARK: - The drag's life

/// Runs a drag: the lift, the move and the drop or cancel, with their delegate calls in iOS's order.
@MainActor enum _DragController {
    /// Durations, shortened by tests.
    static var liftDuration: TimeInterval = 0.2
    static var dropDuration: TimeInterval = 0.3

    // MARK: Lift

    static func lift(_ session: _DragSession, at point: CGPoint) {
        guard let interaction = session.interaction, let view = interaction.view, let window = session.window else { return }
        _DragSession.active.append(session)
        UIDragInteraction._sessionsChanged()
        session.overlay.install(in: window)
        for item in session.items { _addPreview(for: item, interaction: interaction, view: view, session: session, window: window) }
        session.overlay.setCount(session.items.count)
        let animator = _DragAnimator()
        interaction.delegate?.dragInteraction(interaction, willAnimateLiftWith: animator, session: session)
        UIView.animate(withDuration: liftDuration, delay: 0, options: [.allowUserInteraction, .beginFromCurrentState], animations: {
            for (_, v) in session.overlay.itemViews { v.setLifted(true) }
            animator.runAnimations()
        }, completion: { _ in
            MainActor.assumeIsolated { animator.runCompletions(.end) }
        })
        _Haptics.perform(.impact(style: UIImpactFeedbackGenerator.FeedbackStyle.medium.rawValue, intensity: 1))
    }

    private static func _addPreview(for item: UIDragItem, interaction: UIDragInteraction, view: UIView, session: _DragSession, window: UIWindow) {
        let preview: UITargetedDragPreview
        if let p = interaction.delegate?.dragInteraction(interaction, previewForLifting: item, session: session) {
            preview = p
        } else {
            preview = UITargetedDragPreview(view: view)
        }
        item._liftedPreview = preview
        session.overlay.addLifted(item, preview: preview, window: window)
    }

    // MARK: Move

    static func move(_ session: _DragSession, to point: CGPoint) {
        guard !session.isEnded, let interaction = session.interaction else { return }
        session.windowLocation = point
        if !session.didBegin {
            // The finger has to move off the lift point before the drag begins (a press that just rests
            // keeps a context menu open).
            guard hypot(point.x - session.liftLocation.x, point.y - session.liftLocation.y) > 8 else { return }
            begin(session, interaction: interaction)
        }
        session.overlay.follow(point)
        update(session)
        interaction.delegate?.dragInteraction(interaction, sessionDidMove: session)
        session.autoScroll { [weak session] in
            guard let session else { return }
            update(session)
        }
    }

    private static func begin(_ session: _DragSession, interaction: UIDragInteraction) {
        session.didBegin = true
        // A context menu the same press opened goes away as the drag starts, as on iOS.
        for menu in _MenuPresentation.active where !menu.isDismissing && menu.window === session.window { menu.dismiss(animated: true) }
        for menu in _EditMenuView.active where menu.window === session.window { menu.dismiss(animated: true) }
        interaction.delegate?.dragInteraction(interaction, sessionWillBegin: session)
        if let first = session.overlay.itemViews.first?.view {
            session.overlay.grabOffset = CGPoint(x: first.center.x - session.liftLocation.x, y: first.center.y - session.liftLocation.y)
        }
        // Items with a preview provider change to their own preview once they leave.
        for item in session.items { session._previewProviderChanged(item) }
        UIView.animate(withDuration: 0.2, delay: 0, options: [.allowUserInteraction, .beginFromCurrentState]) {
            session.overlay.follow(session.windowLocation)
            for (i, entry) in session.overlay.itemViews.enumerated() {
                // Several items shrink to a stack; a large one shrinks to fit.
                let size = entry.view.bounds.size
                let limit: CGFloat = session.items.count > 1 ? 140 : 0.8 * (session.window?.bounds.width ?? 400)
                let scale = min(1.04, limit / max(1, max(size.width, size.height)))
                let tilt: CGFloat = i == 0 ? 0 : (i % 2 == 0 ? 0.05 : -0.05)
                entry.view.transform = CGAffineTransform(scaleX: scale, y: scale).rotated(by: tilt)
            }
        }
    }

    /// Finds the drop interaction under the finger and asks it what it would do.
    static func update(_ session: _DragSession) {
        guard let window = session.window else { return }
        let target = _dropTarget(at: session.windowLocation, in: window, session: session)
        if target !== session.target {
            if let old = session.target { old.delegate?.dropInteraction(old, sessionDidExit: session.dropSession) }
            session.target = target
            session.proposal = nil
            if let target {
                if !session.entered.contains(where: { $0 === target }) { session.entered.append(target) }
                target.delegate?.dropInteraction(target, sessionDidEnter: session.dropSession)
            }
        }
        var operation: UIDropOperation = .cancel
        if let target, let d = target.delegate {
            let proposal = _OptionalRequirement.probe { d.dropInteraction(target, sessionDidUpdate: session.dropSession) } ?? UIDropProposal(operation: .cancel)
            session.proposal = proposal
            operation = _effective(proposal.operation, session: session)
        }
        session.overlay.setOperation(operation)
        session.springLoading.update(session: session)
    }

    /// A move the source doesn't allow is a copy.
    static func _effective(_ operation: UIDropOperation, session: _DragSession) -> UIDropOperation {
        operation == .move && !session.allowsMoveOperation ? .copy : operation
    }

    /// The innermost view under the point with a drop interaction that can handle the session.
    static func _dropTarget(at point: CGPoint, in window: UIWindow, session: _DragSession) -> UIDropInteraction? {
        var v = window.hitTest(point, with: nil)
        while let view = v {
            for case let drop as UIDropInteraction in view.interactions where drop._canHandle(session) { return drop }
            v = view.superview
        }
        return nil
    }

    // MARK: Adding

    static func add(_ items: [UIDragItem], to session: _DragSession, from interaction: UIDragInteraction) {
        guard let view = interaction.view, let window = session.window else { return }
        if let source = session.interaction, let d = source.delegate {
            d.dragInteraction(source, session: session, willAdd: items, for: interaction)
        }
        session.add(items, from: view)
        for item in items { _addPreview(for: item, interaction: interaction, view: view, session: session, window: window) }
        UIView.animate(withDuration: 0.25, delay: 0, options: [.allowUserInteraction]) {
            session.overlay.follow(session.windowLocation)
            for (_, v) in session.overlay.itemViews { v.layer.shadowOpacity = 0.25 }
        }
        update(session)
    }

    // MARK: End

    static func end(_ session: _DragSession, at point: CGPoint) {
        guard !session.isEnded else { return }
        session.windowLocation = point
        guard session.didBegin else {
            // Lifted and let go without moving: the items settle back and no drag happened.
            settleBack(session)
            return
        }
        update(session)
        let operation = session.target != nil ? _effective(session.proposal?.operation ?? .cancel, session: session) : .cancel
        if let target = session.target, operation == .copy || operation == .move {
            drop(session, on: target, operation: operation)
        } else {
            cancel(session)
        }
    }

    /// The finger lifted over a drop interaction that accepts the items.
    private static func drop(_ session: _DragSession, on target: UIDropInteraction, operation: UIDropOperation) {
        guard let source = session.interaction, let window = session.window else { return }
        source.delegate?.dragInteraction(source, session: session, willEndWith: operation)
        session.springLoading.reset()
        session.dropSession.progress.completedUnitCount = 0
        target._isPerforming = true
        target.delegate?.dropInteraction(target, performDrop: session.dropSession)
        target._isPerforming = false
        session.dropSession.progress.completedUnitCount = 1
        // Each preview goes where the destination says, or drops in place.
        let animator = _DragAnimator()
        var moves: [() -> Void] = []
        for item in session.items {
            guard let itemView = session.overlay.view(for: item) else { continue }
            let defaultPreview = _defaultDropPreview(for: item, view: itemView, window: window)
            let preview = target.delegate?.dropInteraction(target, previewForDropping: item, withDefault: defaultPreview)
            target.delegate?.dropInteraction(target, item: item, willAnimateDropWith: animator)
            if let targeted = preview {
                let landing = _DragItemView(preview: targeted, window: window)
                landing.alpha = 0
                landing.frame = itemView.frame
                session.overlay.addSubview(landing)
                let frame = _windowFrame(of: targeted, window: window)
                let transform = targeted.target.transform
                moves.append {
                    itemView.transform = .identity
                    itemView.frame = frame
                    itemView.alpha = 0
                    landing.transform = .identity
                    landing.frame = frame
                    landing.transform = transform
                    landing.alpha = 1
                    landing.layer.shadowOpacity = 0
                }
            } else {
                moves.append {
                    itemView.transform = CGAffineTransform(scaleX: 0.5, y: 0.5)
                    itemView.alpha = 0
                }
            }
        }
        UIView.animate(withDuration: dropDuration, delay: 0, options: [.allowUserInteraction], animations: {
            for m in moves { m() }
            animator.runAnimations()
        }, completion: { _ in
            MainActor.assumeIsolated {
                session.overlay.removeFromSuperview()
                animator.runCompletions(.end)
                target.delegate?.dropInteraction(target, concludeDrop: session.dropSession)
                finish(session, operation: operation)
            }
        })
        session.markEnded()
    }

    private static func _defaultDropPreview(for item: UIDragItem, view: _DragItemView, window: UIWindow) -> UITargetedDragPreview {
        let source = item._liftedPreview?.view ?? view
        let target = UIDragPreviewTarget(container: window, center: view.center)
        let parameters = (item._liftedPreview?.parameters as? UIDragPreviewParameters) ?? UIDragPreviewParameters()
        return UITargetedDragPreview(view: source, parameters: parameters, target: target)
    }

    static func _windowFrame(of preview: UITargetedPreview, window: UIWindow) -> CGRect {
        let center = preview.target.container.convert(preview.target.center, to: window)
        let size = preview.size
        return CGRect(x: center.x - size.width / 2, y: center.y - size.height / 2, width: size.width, height: size.height)
    }

    /// The drag ends without a drop: each preview flies back to where it lifted from.
    static func cancel(_ session: _DragSession) {
        guard !session.isEnded else { return }
        guard let source = session.interaction, let window = session.window, session.didBegin else {
            settleBack(session)
            return
        }
        source.delegate?.dragInteraction(source, session: session, willEndWith: .cancel)
        let animator = _DragAnimator()
        var moves: [() -> Void] = []
        for item in session.items {
            guard let itemView = session.overlay.view(for: item) else { continue }
            var frame = itemView.liftedFrame
            if let lifted = item._liftedPreview {
                let preview = source.delegate?.dragInteraction(source, previewForCancelling: item, withDefault: lifted) ?? lifted
                frame = _windowFrame(of: preview, window: window)
            }
            source.delegate?.dragInteraction(source, item: item, willAnimateCancelWith: animator)
            moves.append {
                itemView.transform = .identity
                itemView.frame = frame
                itemView.layer.shadowOpacity = 0
            }
        }
        if let target = session.target { target.delegate?.dropInteraction(target, sessionDidExit: session.dropSession) }
        session.target = nil
        UIView.animate(withDuration: dropDuration, delay: 0, options: [.allowUserInteraction], animations: {
            for m in moves { m() }
            animator.runAnimations()
        }, completion: { _ in
            MainActor.assumeIsolated {
                session.overlay.removeFromSuperview()
                animator.runCompletions(.start)
                finish(session, operation: .cancel)
            }
        })
        session.markEnded()
    }

    /// A lift that never became a drag: the previews settle back and only the cancel animation is told.
    private static func settleBack(_ session: _DragSession) {
        guard let source = session.interaction else {
            session.overlay.removeFromSuperview()
            session.markEnded()
            return
        }
        let animator = _DragAnimator()
        for item in session.items { source.delegate?.dragInteraction(source, item: item, willAnimateCancelWith: animator) }
        UIView.animate(withDuration: liftDuration, delay: 0, options: [.allowUserInteraction], animations: {
            for (_, v) in session.overlay.itemViews { v.setLifted(false) }
            animator.runAnimations()
        }, completion: { _ in
            MainActor.assumeIsolated {
                session.overlay.removeFromSuperview()
                animator.runCompletions(.start)
            }
        })
        session.markEnded()
    }

    private static func finish(_ session: _DragSession, operation: UIDropOperation) {
        for drop in session.entered { drop.delegate?.dropInteraction(drop, sessionDidEnd: session.dropSession) }
        session.entered = []
        guard let source = session.interaction else { return }
        source.delegate?.dragInteraction(source, session: session, didEndWith: operation)
        if operation == .copy || operation == .move {
            source.delegate?.dragInteraction(source, sessionDidTransferItems: session)
        }
    }
}

// MARK: - UIDropInteraction

/// Lets a view take items dragged onto it. Its delegate says whether it can handle a session, proposes an
/// operation as the drag moves over it, performs the drop and gives a preview for each item to land as.
@preconcurrency @MainActor open class UIDropInteraction: NSObject, UIInteraction {
    private weak var _delegate: (any UIDropInteractionDelegate)?
    private weak var _view: UIView?
    var _retainedDelegate: AnyObject?
    var _isPerforming = false

    public init(delegate: any UIDropInteractionDelegate) {
        _delegate = delegate
        super.init()
    }

    public override init() { super.init() }

    open var delegate: (any UIDropInteractionDelegate)? { _delegate }
    open var view: UIView? { _view }
    /// Several drags may hover at once; this one takes one at a time unless this is on.
    open var allowsSimultaneousDropSessions = false

    open func willMove(to view: UIView?) {}
    open func didMove(to view: UIView?) { _view = view }

    /// Whether the delegate takes this drag (asked once per session; no answer means yes).
    func _canHandle(_ session: _DragSession) -> Bool {
        guard let view = _view, view.window != nil, !view.isHidden, let d = _delegate else { return false }
        if !allowsSimultaneousDropSessions,
           _DragSession.active.contains(where: { $0 !== session && !$0.isEnded && $0.target === self }) { return false }
        let key = ObjectIdentifier(self)
        if let known = session.handles[key] { return known }
        let answer = _OptionalRequirement.probe { d.dropInteraction(self, canHandle: session.dropSession) } ?? true
        session.handles[key] = answer
        return answer
    }

    // MARK: @generated stubs begin UIDropInteraction
    // MARK: @generated stubs end
}

// MARK: - UISpringLoadedInteraction

/// Activates a view when a drag rests on it: after a moment it blinks, then the handler runs (opening a
/// folder, switching a tab). The behavior decides whether it may activate, the effect shows its state.
@preconcurrency @MainActor open class UISpringLoadedInteraction: NSObject, UIInteraction {
    let _handler: (UISpringLoadedInteraction, any UISpringLoadedInteractionContext) -> Void
    private let _behavior: any UISpringLoadedInteractionBehavior
    private let _effect: any UISpringLoadedInteractionEffect
    private weak var _view: UIView?
    /// Made for a view's `isSpringLoaded`, not added to its interactions.
    private var _implicit = false

    public init(interactionBehavior: (any UISpringLoadedInteractionBehavior)?, interactionEffect: (any UISpringLoadedInteractionEffect)?,
                activationHandler handler: @escaping (UISpringLoadedInteraction, any UISpringLoadedInteractionContext) -> Void) {
        _handler = handler
        _behavior = interactionBehavior ?? _UISpringLoadedDefaultBehavior()
        _effect = interactionEffect ?? _UISpringLoadedBlinkEffect()
        super.init()
    }

    public convenience init(activationHandler handler: @escaping (UISpringLoadedInteraction, any UISpringLoadedInteractionContext) -> Void) {
        self.init(interactionBehavior: nil, interactionEffect: nil, activationHandler: handler)
    }

    public override convenience init() {
        self.init(activationHandler: { _, _ in })
    }

    open var interactionBehavior: any UISpringLoadedInteractionBehavior { _behavior }
    open var interactionEffect: any UISpringLoadedInteractionEffect { _effect }
    open var view: UIView? { _view }

    open func willMove(to view: UIView?) {}
    open func didMove(to view: UIView?) { _view = view }

    func _attachImplicitly(to view: UIView) {
        _view = view
        _implicit = true
    }

    var _isEnabled: Bool {
        guard let view = _view, view.window != nil, !view.isHidden, view.isUserInteractionEnabled else { return false }
        if _implicit, let s = view as? any UISpringLoadedInteractionSupporting { return s.isSpringLoaded }
        return true
    }

    // MARK: @generated stubs begin UISpringLoadedInteraction
    // MARK: @generated stubs end
}

/// The default behavior: activates once per hover, whenever the drag rests.
final class _UISpringLoadedDefaultBehavior: NSObject, UISpringLoadedInteractionBehavior {
    func shouldAllow(_ interaction: UISpringLoadedInteraction, with context: any UISpringLoadedInteractionContext) -> Bool { true }
    func interactionDidFinish(_ interaction: UISpringLoadedInteraction) {}
}

/// The default effect: the target view (or the interaction's) highlights while possible and blinks as it
/// activates.
final class _UISpringLoadedBlinkEffect: NSObject, UISpringLoadedInteractionEffect {
    private var highlight: UIView?

    func interaction(_ interaction: UISpringLoadedInteraction, didChangeWith context: any UISpringLoadedInteractionContext) {
        guard let view = context.targetView ?? interaction.view else { return }
        switch context.state {
        case .possible:
            let h = highlight ?? UIView()
            h.isUserInteractionEnabled = false
            h.backgroundColor = UIColor.tintColor.withAlphaComponent(0.18)
            h.layer.cornerRadius = max(8, view.layer.cornerRadius)
            h.frame = view.bounds
            h.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            view.addSubview(h)
            highlight = h
        case .activating:
            guard let h = highlight else { return }
            // Two quick blinks.
            UIView.animateKeyframes(withDuration: 0.3, delay: 0, options: [], animations: {
                UIView.addKeyframe(withRelativeStartTime: 0, relativeDuration: 0.25) { h.alpha = 0 }
                UIView.addKeyframe(withRelativeStartTime: 0.25, relativeDuration: 0.25) { h.alpha = 1 }
                UIView.addKeyframe(withRelativeStartTime: 0.5, relativeDuration: 0.25) { h.alpha = 0 }
                UIView.addKeyframe(withRelativeStartTime: 0.75, relativeDuration: 0.25) { h.alpha = 1 }
            }, completion: { _ in
                MainActor.assumeIsolated { h.removeFromSuperview() }
            })
            highlight = nil
        case .inactive:
            highlight?.removeFromSuperview()
            highlight = nil
        default:
            break
        }
    }
}

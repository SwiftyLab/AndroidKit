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

// MARK: - Sessions

/// A drag in progress: what the source's `UIDragInteraction` and its delegate see. The drop side sees the
/// same drag through `_DropSession`. Drags stay inside the app (see docs/uikit/limits.md).
@MainActor final class _DragSession: NSObject, UIDragSession {
    /// The drags in progress (one per finger dragging).
    static var active: [_DragSession] = []

    weak var interaction: UIDragInteraction?
    private(set) var items: [UIDragItem] = []
    var localContext: Any?
    weak var window: UIWindow?
    /// The finger, in the window.
    var windowLocation = CGPoint.zero
    /// Where the finger was when the items lifted.
    var liftLocation = CGPoint.zero
    /// Whether the finger has moved since the lift, so the session has begun (`sessionWillBegin`).
    var didBegin = false
    private(set) var isEnded = false
    lazy var dropSession = _DropSession(drag: self)
    let overlay = _DragOverlayView()

    // Drop targets.
    weak var target: UIDropInteraction?
    var proposal: UIDropProposal?
    var entered: [UIDropInteraction] = []
    /// Each interaction's `canHandle` answer, asked once a session.
    var handles: [ObjectIdentifier: Bool] = [:]
    let springLoading = _SpringLoadTracker()
    private var autoScrollTimer: DispatchWorkItem?

    init(interaction: UIDragInteraction, window: UIWindow, location: CGPoint) {
        self.interaction = interaction
        self.window = window
        windowLocation = location
        liftLocation = location
        super.init()
    }

    // MARK: UIDragDropSession

    var allowsMoveOperation: Bool {
        guard let interaction, let d = interaction.delegate else { return true }
        return _OptionalRequirement.probe { d.dragInteraction(interaction, sessionAllowsMoveOperation: self) } ?? true
    }

    var isRestrictedToDraggingApplication: Bool {
        guard let interaction, let d = interaction.delegate else { return false }
        return _OptionalRequirement.probe { d.dragInteraction(interaction, sessionIsRestrictedToDraggingApplication: self) } ?? false
    }

    func location(in view: UIView) -> CGPoint {
        guard let window else { return windowLocation }
        return view.convert(windowLocation, from: window)
    }

    func canLoadObjects(ofClass aClass: any NSItemProviderReading.Type) -> Bool {
        items.contains { $0.itemProvider.canLoadObject(ofClass: aClass) }
    }

    func hasItemsConforming(toTypeIdentifiers typeIdentifiers: [String]) -> Bool {
        items.contains { item in typeIdentifiers.contains { item.itemProvider.hasItemConformingToTypeIdentifier($0) } }
    }

    // MARK: Items

    func add(_ newItems: [UIDragItem], from view: UIView?) {
        for item in newItems {
            item._session = self
            if item._sourceView == nil { item._sourceView = view }
        }
        items += newItems
        overlay.setCount(items.count)
    }

    func _previewProviderChanged(_ item: UIDragItem) {
        guard didBegin, let provider = item.previewProvider, let preview = provider() else { return }
        overlay.replacePreview(for: item, with: preview)
    }

    // MARK: Ending

    func markEnded() {
        isEnded = true
        autoScrollTimer?.cancel()
        autoScrollTimer = nil
        springLoading.reset()
        _DragSession.active.removeAll { $0 === self }
        UIDragInteraction._sessionsChanged()
        for item in items { item._session = nil }
    }

    // MARK: Auto-scrolling

    /// Scrolls the scroll view under the finger when the finger rests near one of its edges, then looks for
    /// drop targets again, since the content moved under it.
    func autoScroll(update: @escaping () -> Void) {
        autoScrollTimer?.cancel()
        guard let window, let hit = window.hitTest(windowLocation, with: nil) else { return }
        var v: UIView? = hit
        var scrolled = false
        while let view = v, !scrolled {
            if let scroll = view as? UIScrollView, scroll.isScrollEnabled {
                let p = scroll.convert(windowLocation, from: window)
                let visible = scroll.bounds.inset(by: scroll.adjustedContentInset)
                let edge: CGFloat = 44
                var delta = CGPoint.zero
                let maxY = scroll.contentSize.height + scroll.adjustedContentInset.bottom - scroll.bounds.height
                let maxX = scroll.contentSize.width + scroll.adjustedContentInset.right - scroll.bounds.width
                if maxY > -scroll.adjustedContentInset.top {
                    if p.y < visible.minY + edge { delta.y = -min(12, (visible.minY + edge - p.y) / 3 + 2) }
                    else if p.y > visible.maxY - edge { delta.y = min(12, (p.y - visible.maxY + edge) / 3 + 2) }
                }
                if maxX > -scroll.adjustedContentInset.left {
                    if p.x < visible.minX + edge { delta.x = -min(12, (visible.minX + edge - p.x) / 3 + 2) }
                    else if p.x > visible.maxX - edge { delta.x = min(12, (p.x - visible.maxX + edge) / 3 + 2) }
                }
                if delta != .zero {
                    var o = scroll.contentOffset
                    o.x = min(max(o.x + delta.x, -scroll.adjustedContentInset.left), max(-scroll.adjustedContentInset.left, maxX))
                    o.y = min(max(o.y + delta.y, -scroll.adjustedContentInset.top), max(-scroll.adjustedContentInset.top, maxY))
                    if o != scroll.contentOffset {
                        scroll.contentOffset = o
                        scrolled = true
                    }
                }
            }
            v = view.superview
        }
        guard scrolled else { return }
        update()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self, !self.isEnded else { return }
                self.autoScroll(update: update)
            }
        }
        autoScrollTimer = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0 / 60, execute: work)
    }
}

/// The drop side of a drag: what drop interactions and their delegates see.
@MainActor final class _DropSession: NSObject, UIDropSession {
    unowned let drag: _DragSession
    let progress = Progress(totalUnitCount: 1)
    var progressIndicatorStyle: UIDropSessionProgressIndicatorStyle = .default

    init(drag: _DragSession) {
        self.drag = drag
        super.init()
    }

    var items: [UIDragItem] { drag.items }
    var localDragSession: (any UIDragSession)? { drag }
    var allowsMoveOperation: Bool { drag.allowsMoveOperation }
    var isRestrictedToDraggingApplication: Bool { drag.isRestrictedToDraggingApplication }
    func location(in view: UIView) -> CGPoint { drag.location(in: view) }
    func canLoadObjects(ofClass aClass: any NSItemProviderReading.Type) -> Bool { drag.canLoadObjects(ofClass: aClass) }
    func hasItemsConforming(toTypeIdentifiers typeIdentifiers: [String]) -> Bool { drag.hasItemsConforming(toTypeIdentifiers: typeIdentifiers) }

    /// Loads an object of the class from each item that has one, then calls `completion` on the main queue
    /// with them, in the items' order, as on iOS.
    @discardableResult
    func loadObjects(ofClass aClass: any NSItemProviderReading.Type, completion: @escaping ([any NSItemProviderReading]) -> Void) -> Progress {
        let providers = items.map(\.itemProvider).filter { $0.canLoadObject(ofClass: aClass) }
        let progress = Progress(totalUnitCount: Int64(providers.count))
        var results = [(any NSItemProviderReading)?](repeating: nil, count: providers.count)
        let group = DispatchGroup()
        for (i, provider) in providers.enumerated() {
            group.enter()
            _ = provider.loadObject(ofClass: aClass) { object, _ in
                nonisolated(unsafe) let o = object
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        results[i] = o
                        progress.completedUnitCount += 1
                        group.leave()
                    }
                }
            }
        }
        group.notify(queue: .main) {
            MainActor.assumeIsolated { completion(results.compactMap { $0 }) }
        }
        return progress
    }
}

extension UIDragDropSession {
    /// Whether any item can load a `String`, `URL` or other Foundation value (through its class).
    public func canLoadObjects<T>(ofClass: T.Type) -> Bool where T: _ObjectiveCBridgeable, T._ObjectiveCType: NSItemProviderReading {
        canLoadObjects(ofClass: T._ObjectiveCType.self)
    }
}

extension UIDropSession {
    /// Loads a `String`, `URL` or other Foundation value from each item that has one.
    @discardableResult
    public func loadObjects<T>(ofClass: T.Type, completion: @escaping ([T]) -> Void) -> Progress
    where T: _ObjectiveCBridgeable, T._ObjectiveCType: NSItemProviderReading {
        loadObjects(ofClass: T._ObjectiveCType.self) { objects in
            completion(objects.compactMap { object in
                guard let o = object as? T._ObjectiveCType else { return nil }
                var result: T?
                T._forceBridgeFromObjectiveC(o, result: &result)
                return result
            })
        }
    }
}

// MARK: - The drag's previews

/// What follows the finger: each item's preview, stacked, with a badge for the count and the operation.
/// It sits over everything in the window and never takes touches.
final class _DragOverlayView: UIView {
    private(set) var itemViews: [(item: UIDragItem, view: _DragItemView)] = []
    private let badge = UILabel()
    /// The first item's center, less the finger, when the drag began.
    var grabOffset = CGPoint.zero
    private var count = 0
    private var operation: UIDropOperation = .cancel

    init() {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        badge.font = .boldSystemFont(ofSize: 14)
        badge.textAlignment = .center
        badge.textColor = .white
        badge.layer.cornerRadius = 12
        badge.clipsToBounds = true
        badge.isHidden = true
        addSubview(badge)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) isn't supported") }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { nil }

    func install(in window: UIWindow) {
        frame = window.bounds
        autoresizingMask = [.flexibleWidth, .flexibleHeight]
        window.addSubview(self)
    }

    /// Adds an item's lifted preview where it sits in the window.
    func addLifted(_ item: UIDragItem, preview: UITargetedDragPreview, window: UIWindow) {
        let view = _DragItemView(preview: preview, window: window)
        itemViews.append((item, view))
        insertSubview(view, belowSubview: badge)
        if itemViews.count > 1 { sendSubviewToBack(view) }
    }

    func replacePreview(for item: UIDragItem, with preview: UIDragPreview) {
        guard let entry = itemViews.first(where: { $0.item === item }) else { return }
        entry.view.setContent(preview.view, parameters: preview.parameters, live: preview.view.window != nil)
    }

    func view(for item: UIDragItem) -> _DragItemView? { itemViews.first { $0.item === item }?.view }

    /// Moves the stack under the finger: the first item keeps the offset it was grabbed at, the others
    /// fan out behind it.
    func follow(_ point: CGPoint) {
        for (i, entry) in itemViews.enumerated() {
            let offset = CGFloat(min(i, 3)) * 6
            entry.view.center = CGPoint(x: point.x + grabOffset.x + offset, y: point.y + grabOffset.y + offset)
        }
        if let first = itemViews.first?.view {
            let f = first.frame
            badge.center = CGPoint(x: f.maxX - 4, y: f.minY + 4)
        }
    }

    func setCount(_ count: Int) {
        self.count = count
        updateBadge()
    }

    func setOperation(_ operation: UIDropOperation) {
        guard operation != self.operation else { return }
        self.operation = operation
        updateBadge()
    }

    private func updateBadge() {
        var text = ""
        switch operation {
        case .copy: text = count > 1 ? "+\(count)" : "+"; badge.backgroundColor = .systemGreen
        case .forbidden: text = "⦸"; badge.backgroundColor = .systemGray
        default: text = count > 1 ? "\(count)" : ""; badge.backgroundColor = .systemBlue
        }
        badge.text = text
        badge.isHidden = text.isEmpty
        let width = max(24, CGFloat(text.count) * 9 + 12)
        badge.bounds = CGRect(x: 0, y: 0, width: width, height: 24)
        bringSubviewToFront(badge)
    }

    var badgeText: String? { badge.isHidden ? nil : badge.text }
    var badgeView: UIView { badge }
}

/// One item's preview while it's dragged: a live mirror of the view it lifted from (or the preview's own
/// view), clipped to the preview's visible path, with a shadow.
final class _DragItemView: UIView {
    private let clip = UIView()
    private(set) var content: UIView?
    /// Where the preview lifted from, in the window, to return to on a cancel.
    let liftedFrame: CGRect

    init(preview: UITargetedPreview, window: UIWindow) {
        let size = preview.size
        let center = preview.target.container.convert(preview.target.center, to: window)
        liftedFrame = CGRect(x: center.x - size.width / 2, y: center.y - size.height / 2, width: size.width, height: size.height)
        super.init(frame: liftedFrame)
        isUserInteractionEnabled = false
        clip.frame = bounds
        clip.clipsToBounds = true
        clip.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(clip)
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0
        layer.shadowRadius = 12
        layer.shadowOffset = CGSize(width: 0, height: 6)
        setContent(preview.view, parameters: preview.parameters, live: preview.view.window != nil)
        transform = preview.target.transform
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) isn't supported") }

    func setContent(_ view: UIView, parameters: UIPreviewParameters, live: Bool) {
        content?.removeFromSuperview()
        let shown: UIView = live ? _PortalView(source: view) : view
        let visible = parameters.visiblePath?.bounds
        let size = visible?.size ?? view.bounds.size
        if bounds.size != size {
            let c = center
            bounds = CGRect(origin: .zero, size: size)
            center = c
        }
        shown.frame = CGRect(x: -(visible?.minX ?? 0), y: -(visible?.minY ?? 0), width: view.bounds.width, height: view.bounds.height)
        clip.addSubview(shown)
        content = shown
        clip.backgroundColor = parameters.backgroundColor ?? (live ? nil : view.backgroundColor)
        let radius = Self.cornerRadius(of: parameters.visiblePath) ?? (live ? view.layer.cornerRadius : 10)
        clip.layer.cornerRadius = radius
        layer.cornerRadius = radius
        if let shadow = parameters.shadowPath { layer.shadowPath = shadow.cgPath }
    }

    /// The rounding of a rounded-rect path, judged from where its top edge starts.
    static func cornerRadius(of path: UIBezierPath?) -> CGFloat? {
        guard let path else { return nil }
        let b = path.bounds
        guard b.width > 0, b.height > 0 else { return nil }
        // Probe the top-left corner: a sharp corner contains a point right next to it.
        let inset: CGFloat = 0.5
        if path.contains(CGPoint(x: b.minX + inset, y: b.minY + inset)) { return 0 }
        var lo: CGFloat = 0, hi = min(b.width, b.height) / 2
        for _ in 0..<12 {
            let mid = (lo + hi) / 2
            let d = mid * (1 - 1 / sqrt(2)) + inset
            if path.contains(CGPoint(x: b.minX + d, y: b.minY + d)) { hi = mid } else { lo = mid }
        }
        return (lo + hi) / 2
    }

    /// Lifted: raised a little with a soft shadow.
    func setLifted(_ lifted: Bool) {
        layer.shadowOpacity = lifted ? 0.25 : 0
        transform = lifted ? CGAffineTransform(scaleX: 1.04, y: 1.04) : .identity
    }
}

// MARK: - Spring loading

/// Tracks where a drag hovers to activate spring-loaded views: a `UISpringLoadedInteraction`, or a button,
/// table or collection view with `isSpringLoaded`.
@MainActor final class _SpringLoadTracker {
    /// How long a drag rests on a spring-loaded view before it activates.
    static var activationDelay: TimeInterval = 0.75

    private(set) weak var interaction: UISpringLoadedInteraction?
    private var context: _SpringLoadContext?
    private var timer: DispatchWorkItem?
    private var anchor = CGPoint.zero
    private var activated = false

    func update(session: _DragSession) {
        guard let window = session.window else { return }
        let point = session.windowLocation
        let found = _SpringLoadTracker.interaction(at: point, in: window, session: session)
        if found !== interaction {
            reset()
            guard let found, let view = found.view else { return }
            interaction = found
            let context = _SpringLoadContext(view: view, session: session)
            self.context = context
            anchor = point
            activated = false
            context.state = .possible
            let allowed = found.interactionBehavior.shouldAllow(found, with: context)
            found.interactionEffect.interaction(found, didChangeWith: context)
            if allowed { schedule() }
        } else if let found, let context, !activated {
            // Moving on restarts the wait, as on iOS.
            guard hypot(point.x - anchor.x, point.y - anchor.y) > 20 else { return }
            anchor = point
            let oldTarget = context.targetView
            let allowed = found.interactionBehavior.shouldAllow(found, with: context)
            if context.targetView !== oldTarget { found.interactionEffect.interaction(found, didChangeWith: context) }
            if allowed { schedule() } else { timer?.cancel() }
        }
    }

    private func schedule() {
        timer?.cancel()
        let work = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.activate() } }
        timer = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.activationDelay, execute: work)
    }

    /// The behavior allows it: the view blinks, then the handler runs.
    func activate() {
        guard let interaction, let context, !activated else { return }
        guard interaction.interactionBehavior.shouldAllow(interaction, with: context) else { return }
        activated = true
        context.state = .activating
        interaction.interactionEffect.interaction(interaction, didChangeWith: context)
        context.state = .activated
        interaction.interactionEffect.interaction(interaction, didChangeWith: context)
        interaction._handler(interaction, context)
        interaction.interactionBehavior.interactionDidFinish(interaction)
        context.state = .inactive
        interaction.interactionEffect.interaction(interaction, didChangeWith: context)
    }

    func reset() {
        timer?.cancel()
        timer = nil
        if let interaction, let context, context.state != .inactive {
            context.state = .inactive
            interaction.interactionEffect.interaction(interaction, didChangeWith: context)
            interaction.interactionBehavior.interactionDidFinish(interaction)
        }
        interaction = nil
        context = nil
    }

    /// The innermost spring-loaded interaction under the point that's enabled.
    static func interaction(at point: CGPoint, in window: UIWindow, session: _DragSession) -> UISpringLoadedInteraction? {
        var v = window.hitTest(point, with: nil)
        while let view = v {
            if let s = view.interactions.compactMap({ $0 as? UISpringLoadedInteraction }).first(where: { $0._isEnabled }) { return s }
            if let s = _implicitSpringLoading(for: view) { return s }
            v = view.superview
        }
        return nil
    }

    /// Buttons, tables and collection views with `isSpringLoaded` get an interaction of their own.
    private static func _implicitSpringLoading(for view: UIView) -> UISpringLoadedInteraction? {
        if let button = view as? UIButton, button.isSpringLoaded, button.isEnabled {
            // Weak: the interaction is kept in a table of its own, which mustn't keep the button alive.
            return button._springLoadedInteraction { [weak button] _, _ in
                button?.sendActions(for: .touchUpInside)
                button?.sendActions(for: .primaryActionTriggered)
            }
        }
        if let table = view as? UITableView, table.isSpringLoaded { return table._listSpringLoadedInteraction() }
        if let collection = view as? UICollectionView, collection.isSpringLoaded { return collection._listSpringLoadedInteraction() }
        return nil
    }
}

/// What a spring-loaded interaction's handler, behavior and effect are told.
@MainActor final class _SpringLoadContext: NSObject, UISpringLoadedInteractionContext {
    weak var view: UIView?
    unowned let session: _DragSession
    var state: UISpringLoadedInteractionEffectState = .inactive
    var targetView: UIView?
    var targetItem: Any?

    init(view: UIView, session: _DragSession) {
        self.view = view
        self.session = session
        super.init()
    }

    func location(in view: UIView?) -> CGPoint {
        guard let view else { return session.windowLocation }
        return session.location(in: view)
    }
}

/// The interactions UIKit made for views' `isSpringLoaded`, kept with a weak reference to their view.
@MainActor private var _implicitSpringLoaded: [ObjectIdentifier: UISpringLoadedInteraction] = [:]

extension UIView {
    /// A spring-loaded interaction this view's `isSpringLoaded` uses, made once (not in `interactions`).
    func _springLoadedInteraction(behavior: (any UISpringLoadedInteractionBehavior)? = nil,
                                  _ handler: @escaping (UISpringLoadedInteraction, any UISpringLoadedInteractionContext) -> Void) -> UISpringLoadedInteraction {
        let key = ObjectIdentifier(self)
        if let existing = _implicitSpringLoaded[key], existing.view === self { return existing }
        _implicitSpringLoaded = _implicitSpringLoaded.filter { $0.value.view != nil }
        let interaction = UISpringLoadedInteraction(interactionBehavior: behavior, interactionEffect: nil, activationHandler: handler)
        interaction._attachImplicitly(to: self)
        _implicitSpringLoaded[key] = interaction
        return interaction
    }
}

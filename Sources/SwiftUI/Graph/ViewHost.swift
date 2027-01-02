// ViewHost: runs one view graph inside a UIKit view, batching updates and laying the graph out.
import UIKit

/// Owns a view graph's root node and the UIKit view it's shown in.
@MainActor final class ViewHost {
    weak var view: UIView?
    weak var viewController: UIViewController?
    private(set) var root: ViewNode?
    /// Above the graph's root: sets the host's own environment values and owns the root.
    private let anchor = RootNode()
    private var dirty: [ViewNode] = []
    private var updateScheduled = false
    private var cursors: [ObjectIdentifier: Int] = [:]
    private var appearing: [() -> Void] = []
    /// Called after each update pass, e.g. so a hosting controller can update its preferred size.
    var didUpdate: (() -> Void)?
    var environment = EnvironmentValues()
    private var rootView: (any View)?
    private(set) var isUpdating = false
    private var lastLayout: (CGRect, ProposedViewSize)?
    /// The buttons' keyboard shortcuts, by button node (see Controls/KeyboardShortcuts.swift).
    /// The animation `withAnimation` gave the changes waiting for the next update (nil inside: `withAnimation(nil)`).
    private var pendingAnimation: Animation??
    /// The animation of the next layout pass.
    private var layoutAnimation: Animation?
    /// The views an animated layout pass adds, which fade in.
    private var insertedViews: [UIView]?
    var keyCommandsByNode: [ObjectIdentifier: UIKeyCommand] = [:]
    var keyCommandOrder: [ObjectIdentifier] = []

    init() { anchor.host = self }

    /// Shows `view`, diffing it against what's shown.
    func setRootView(_ view: any View) {
        rootView = view
        update(view)
    }

    private func update(_ view: any View) {
        isUpdating = true
        defer { isUpdating = false }
        anchor.environment = environment
        root = anchor.reconcile(root, with: view, environment: environment)
        anchor.child = root
        root?.clearLayoutCache()
        lastLayout = nil
        self.view?.setNeedsLayout()
        self.view?.invalidateIntrinsicContentSize()
    }

    /// Updates the whole graph with new environment values (traits changed).
    func setEnvironment(_ environment: EnvironmentValues) {
        self.environment = environment
        if let rootView { update(rootView) }
    }

    /// Notes that something in the graph needs an update; `node`'s own state changed when it's given.
    func setNeedsUpdate(_ node: ViewNode? = nil) {
        if let node { dirty.append(node) }
        // A change made in `withAnimation` animates the update it causes.
        if let animation = _AnimationContext.current { pendingAnimation = animation }
        view?.setNeedsLayout()
        guard !updateScheduled else { return }
        updateScheduled = true
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated { self?.flushUpdates() }
        }
    }

    /// Updates the nodes whose state changed, outermost first; then the graph is laid out again.
    func flushUpdates() {
        updateScheduled = false
        guard !dirty.isEmpty, !isUpdating else { return }
        isUpdating = true
        // `withAnimation`'s animation, for the changes this update and the next layout make.
        if let pending = pendingAnimation {
            pendingAnimation = nil
            if let pending { layoutAnimation = pending }
        }
        var rounds = 0
        func rerender() {
            while !dirty.isEmpty, rounds < 32 {
                rounds += 1
                let nodes = dirty.sorted { $0.depth < $1.depth }
                dirty.removeAll()
                for node in nodes where node.needsUpdate && node.isMounted { node.rerender() }
            }
        }
        rerender()
        isUpdating = false
        root?.clearLayoutCache()
        lastLayout = nil
        view?.setNeedsLayout()
        view?.invalidateIntrinsicContentSize()
        didUpdate?()
    }

    /// The graph's size for `proposal`.
    func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize {
        flushUpdates()
        return root?.sizeThatFits(proposal) ?? .zero
    }

    /// Lays the graph out to fill `bounds` of the host view.
    func layout(in bounds: CGRect) {
        flushUpdates()
        guard root != nil, let view else { return }
        let proposal = ProposedViewSize(bounds.size)
        if let last = lastLayout, last.0 == bounds, last.1 == proposal, appearing.isEmpty { return }
        if let animation = layoutAnimation {
            // Views move and resize along the animation; the views this pass adds fade in where they go.
            layoutAnimation = nil
            insertedViews = []
            _UIKitAnimation.perform(animation) { placeLoop(bounds, proposal, view) }
            let inserted = insertedViews ?? []
            insertedViews = nil
            let set = Set(inserted.map(ObjectIdentifier.init))
            for added in inserted {
                added.layer.removeAllAnimations()
                guard added.superview.map({ !set.contains(ObjectIdentifier($0)) }) ?? false else { continue }
                let alpha = added.alpha
                added.alpha = 0
                _UIKitAnimation.perform(animation) { added.alpha = alpha }
            }
            return
        }
        placeLoop(bounds, proposal, view)
    }

    /// Places the graph, running `onAppear` callbacks and the updates they cause, a few times at most.
    private func placeLoop(_ bounds: CGRect, _ proposal: ProposedViewSize, _ view: UIView) {
        // `onAppear` and the like may change state; lay out again with it, a few times at most.
        for _ in 0..<4 {
            lastLayout = (bounds, proposal)
            cursors.removeAll(keepingCapacity: true)
            guard let root = self.root else { return }
            let size = root.sizeThatFits(proposal)
            // The root is centered in the host, as on iOS.
            let origin = CGPoint(x: bounds.minX + (bounds.width - size.width) / 2, y: bounds.minY + (bounds.height - size.height) / 2)
            root.place(in: CGRect(origin: origin, size: size), proposal: proposal, container: view)
            runAppearCallbacks()
            guard !dirty.isEmpty else { return }
            flushUpdates()
        }
    }

    /// Animates the next update and layout with `animation` (`animation(_:value:)` asks when its value changes).
    func animateNextLayout(_ animation: Animation) {
        layoutAnimation = animation
        view?.setNeedsLayout()
    }

    /// Adds `subview` to `container` after the views placed before it in this pass, keeping tree order.
    func attach(_ subview: UIView, to container: UIView) {
        let key = ObjectIdentifier(container)
        let index = cursors[key] ?? 0
        cursors[key] = index + 1
        let subviews = container.subviews
        if index < subviews.count, subviews[index] === subview { return }
        if subview.superview === container, let at = subviews.firstIndex(where: { $0 === subview }), at < index {
            // Already placed earlier in this pass by another node: leave it.
            cursors[key] = index
            return
        }
        if subview.superview == nil { insertedViews?.append(subview) }
        container.insertSubview(subview, at: min(index, subviews.count))
    }

    /// Starts a new placing pass inside `container`, for nodes that lay out their own content view.
    func resetCursor(for container: UIView) { cursors[ObjectIdentifier(container)] = 0 }

    /// Runs `action` after this layout pass: `onAppear`.
    func afterLayout(_ action: @escaping () -> Void) {
        appearing.append(action)
        view?.setNeedsLayout()
    }

    private func runAppearCallbacks() {
        while !appearing.isEmpty {
            let actions = appearing
            appearing.removeAll()
            for action in actions { action() }
        }
    }

    /// Forgets the sizes measured so far, for a UIKit view inside whose size changed without an update.
    func invalidateLayout() {
        root?.clearLayoutCache()
        lastLayout = nil
        view?.setNeedsLayout()
        view?.invalidateIntrinsicContentSize()
    }

    /// Removes the whole graph: `onDisappear` runs, tasks are cancelled, representables are dismantled. The root
    /// view is kept, so `remountIfNeeded()` can show it again, with new state.
    func tearDown() {
        let root = self.root
        self.root = nil
        anchor.child = nil
        dirty.removeAll()
        appearing.removeAll()
        lastLayout = nil
        root?.unmount()
    }

    /// Whether `tearDown()` removed the graph.
    var isTornDown: Bool { root == nil && rootView != nil }

    /// Builds the graph again after `tearDown()`.
    func remountIfNeeded() {
        guard isTornDown, let rootView else { return }
        update(rootView)
    }

    isolated deinit {
        tearDown()
    }
}

/// The node above a graph's root.
@MainActor final class RootNode: SingleChildNode {}

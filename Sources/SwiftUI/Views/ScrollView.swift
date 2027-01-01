// ScrollView and ScrollViewReader, on UIScrollView.
import UIKit

/// When scroll indicators show.
public struct ScrollIndicatorVisibility: Equatable, Sendable {
    let visible: Bool?
    public static let automatic = ScrollIndicatorVisibility(visible: nil)
    public static let visible = ScrollIndicatorVisibility(visible: true)
    public static let hidden = ScrollIndicatorVisibility(visible: false)
    public static let never = ScrollIndicatorVisibility(visible: false)
}

/// How a scroll view bounces.
public struct ScrollBounceBehavior: Sendable {
    let always: Bool
    public static let automatic = ScrollBounceBehavior(always: true)
    public static let always = ScrollBounceBehavior(always: true)
    public static let basedOnSize = ScrollBounceBehavior(always: false)
}

/// How the keyboard is dismissed by scrolling.
public struct ScrollDismissesKeyboardMode: Sendable {
    let mode: UIScrollView.KeyboardDismissMode
    public static let automatic = ScrollDismissesKeyboardMode(mode: .none)
    public static let immediately = ScrollDismissesKeyboardMode(mode: .onDrag)
    public static let interactively = ScrollDismissesKeyboardMode(mode: .interactive)
    public static let never = ScrollDismissesKeyboardMode(mode: .none)
}

enum _ScrollIndicatorsKey: EnvironmentKey { static var defaultValue: ScrollIndicatorVisibility { .automatic } }
enum _ScrollDisabledKey: EnvironmentKey { static var defaultValue: Bool { false } }
enum _ScrollBounceKey: EnvironmentKey { static var defaultValue: ScrollBounceBehavior { .automatic } }
enum _ScrollKeyboardKey: EnvironmentKey { static var defaultValue: ScrollDismissesKeyboardMode { .automatic } }
enum _ScrollPagingKey: EnvironmentKey { static var defaultValue: Bool { false } }
enum _ScrollAnchorsKey: EnvironmentKey { static var defaultValue: [ScrollAnchorRole: UnitPoint] { [:] } }

/// What a scroll view's default anchor is used for.
public struct ScrollAnchorRole: Hashable, Sendable {
    let raw: Int
    /// Where the scroll view starts: `.bottom` starts at the end of the content.
    public static var initialOffset: ScrollAnchorRole { ScrollAnchorRole(raw: 0) }
    /// The point that stays put when the content's size changes: `.bottom` keeps the end in place.
    public static var sizeChanges: ScrollAnchorRole { ScrollAnchorRole(raw: 1) }
    /// Where content smaller than the scroll view is placed.
    public static var alignment: ScrollAnchorRole { ScrollAnchorRole(raw: 2) }
}

extension EnvironmentValues {
    var scrollIndicators: ScrollIndicatorVisibility {
        get { self[_ScrollIndicatorsKey.self] }
        set { self[_ScrollIndicatorsKey.self] = newValue }
    }
    public var isScrollEnabled: Bool {
        get { !self[_ScrollDisabledKey.self] }
        set { self[_ScrollDisabledKey.self] = !newValue }
    }
    var scrollBounce: ScrollBounceBehavior {
        get { self[_ScrollBounceKey.self] }
        set { self[_ScrollBounceKey.self] = newValue }
    }
    var scrollDismissesKeyboard: ScrollDismissesKeyboardMode {
        get { self[_ScrollKeyboardKey.self] }
        set { self[_ScrollKeyboardKey.self] = newValue }
    }
    var scrollPaging: Bool {
        get { self[_ScrollPagingKey.self] }
        set { self[_ScrollPagingKey.self] = newValue }
    }
    var scrollAnchors: [ScrollAnchorRole: UnitPoint] {
        get { self[_ScrollAnchorsKey.self] }
        set { self[_ScrollAnchorsKey.self] = newValue }
    }
}

/// How a scroll view settles. AndroidKit pages for `.paging` and otherwise decelerates freely.
/// (The protocol and its contexts are in Graphics/Scrolling.swift.)
public struct PagingScrollTargetBehavior: ScrollTargetBehavior { public init() {} }
public struct ViewAlignedScrollTargetBehavior: ScrollTargetBehavior {
    var limitBehavior: LimitBehavior
    var _anchor: UnitPoint?
    public init(limitBehavior: LimitBehavior = .automatic) { self.limitBehavior = limitBehavior }
    public struct LimitBehavior: Sendable {
        enum Kind: Sendable { case automatic, always, never, alwaysByOne, alwaysByFew }
        let kind: Kind
        init(kind: Kind = .automatic) { self.kind = kind }
        public static var automatic: LimitBehavior { LimitBehavior(kind: .automatic) }
        public static var always: LimitBehavior { LimitBehavior(kind: .always) }
        public static var never: LimitBehavior { LimitBehavior(kind: .never) }
    }
}
extension ScrollTargetBehavior where Self == PagingScrollTargetBehavior { public static var paging: PagingScrollTargetBehavior { .init() } }
extension ScrollTargetBehavior where Self == ViewAlignedScrollTargetBehavior {
    public static var viewAligned: ViewAlignedScrollTargetBehavior { .init() }
    public static func viewAligned(limitBehavior: ViewAlignedScrollTargetBehavior.LimitBehavior) -> ViewAlignedScrollTargetBehavior {
        .init(limitBehavior: limitBehavior)
    }
}

extension View {
    public func scrollIndicators(_ visibility: ScrollIndicatorVisibility, axes: Axis.Set = [.vertical, .horizontal]) -> some View {
        environment(\.scrollIndicators, visibility)
    }
    public func scrollDisabled(_ disabled: Bool) -> some View { environment(\.isScrollEnabled, !disabled) }
    public func scrollBounceBehavior(_ behavior: ScrollBounceBehavior, axes: Axis.Set = [.vertical]) -> some View {
        environment(\.scrollBounce, behavior)
    }
    public func scrollDismissesKeyboard(_ mode: ScrollDismissesKeyboardMode) -> some View { environment(\.scrollDismissesKeyboard, mode) }
    public func scrollTargetBehavior(_ behavior: some ScrollTargetBehavior) -> some View {
        environment(\.scrollPaging, behavior is PagingScrollTargetBehavior)
            .environment(\.scrollTargetBehavior, behavior is PagingScrollTargetBehavior ? nil : AnyScrollTargetBehavior(behavior))
    }
    public func scrollTargetLayout(isEnabled: Bool = true) -> some View { self }
    /// The anchor of the scroll views inside, for each role: where they start, what stays put when their content
    /// changes size, and where content smaller than them is placed. Nil leaves the default.
    public func defaultScrollAnchor(_ anchor: UnitPoint?) -> some View {
        transformEnvironment(\.scrollAnchors) { anchors in
            for role in [ScrollAnchorRole.initialOffset, .sizeChanges, .alignment] { anchors[role] = anchor }
        }
    }
    /// The anchor of the scroll views inside, for one role.
    public func defaultScrollAnchor(_ anchor: UnitPoint?, for role: ScrollAnchorRole) -> some View {
        transformEnvironment(\.scrollAnchors) { $0[role] = anchor }
    }
    /// Lets the scroll views inside draw their content outside their bounds (a shadow, a row scaled up) rather
    /// than clipping it.
    public func scrollClipDisabled(_ disabled: Bool = true) -> some View { environment(\._scrollClipDisabled, disabled) }
    public func scrollContentBackground(_ visibility: Visibility) -> some View { environment(\.scrollContentBackgroundVisible, visibility != .hidden) }
    public func contentMargins(_ edges: Edge.Set = .all, _ insets: EdgeInsets, for placement: ContentMarginPlacement = .automatic) -> some View {
        environment(\.contentMargins, insets)
    }
    public func contentMargins(_ edges: Edge.Set = .all, _ length: CGFloat?, for placement: ContentMarginPlacement = .automatic) -> some View {
        environment(\.contentMargins, EdgeInsets(edges, length ?? 16))
    }
    public func contentMargins(_ length: CGFloat, for placement: ContentMarginPlacement = .automatic) -> some View {
        environment(\.contentMargins, EdgeInsets(.all, length))
    }
    /// Keeps the scroll position bound to the id of the view scrolled to. AndroidKit scrolls to the id when the
    /// binding changes, and doesn't update it as the user scrolls.
    public func scrollPosition<ID: Hashable>(id: Binding<ID?>, anchor: UnitPoint? = nil) -> some View {
        modifier(_ScrollPositionModifier(id: id.wrappedValue.map { AnyHashable($0) }, anchor: anchor))
    }
}

/// Visible, hidden, or the default.
public enum Visibility: Hashable, CaseIterable, Sendable {
    case automatic, visible, hidden
}

/// Where content margins apply.
public struct ContentMarginPlacement: Sendable {
    public static let automatic = ContentMarginPlacement()
    public static let scrollContent = ContentMarginPlacement()
    public static let scrollIndicators = ContentMarginPlacement()
}

enum _ScrollContentBackgroundKey: EnvironmentKey { static var defaultValue: Bool { true } }
enum _ScrollClipDisabledKey: EnvironmentKey { static var defaultValue: Bool { false } }

/// When the scroll views inside flash their indicators, from `scrollIndicatorsFlash`.
struct _ScrollIndicatorsFlash {
    var onAppear = false
    var trigger: _ScrollFlashTrigger?
}

/// A `scrollIndicatorsFlash(trigger:)` value, compared with the one before.
struct _ScrollFlashTrigger {
    let value: any Equatable
    init(_ value: any Equatable) { self.value = value }

    func equals(_ other: _ScrollFlashTrigger?) -> Bool {
        guard let other else { return false }
        func same<T: Equatable>(_ a: T) -> Bool { (other.value as? T) == a }
        return same(value)
    }
}

enum _ScrollIndicatorsFlashKey: EnvironmentKey { static var defaultValue: _ScrollIndicatorsFlash { _ScrollIndicatorsFlash() } }
enum _ContentMarginsKey: EnvironmentKey { static var defaultValue: EdgeInsets { EdgeInsets() } }

extension EnvironmentValues {
    var _scrollClipDisabled: Bool {
        get { self[_ScrollClipDisabledKey.self] }
        set { self[_ScrollClipDisabledKey.self] = newValue }
    }
    var _scrollIndicatorsFlash: _ScrollIndicatorsFlash {
        get { self[_ScrollIndicatorsFlashKey.self] }
        set { self[_ScrollIndicatorsFlashKey.self] = newValue }
    }
    var scrollContentBackgroundVisible: Bool {
        get { self[_ScrollContentBackgroundKey.self] }
        set { self[_ScrollContentBackgroundKey.self] = newValue }
    }
    var contentMargins: EdgeInsets {
        get { self[_ContentMarginsKey.self] }
        set { self[_ContentMarginsKey.self] = newValue }
    }
}

/// Scrollable content: laid out at its ideal size along the scrolling axes.
public struct ScrollView<Content: View>: View, _PrimitiveView {
    public var content: Content
    public var axes: Axis.Set
    public var showsIndicators: Bool

    @_disfavoredOverload
    public init(_ axes: Axis.Set = .vertical, showsIndicators: Bool = true, @ViewBuilder content: () -> Content) {
        self.axes = axes
        self.showsIndicators = showsIndicators
        self.content = content()
    }

    public typealias Body = Never
    func _makeNode() -> ViewNode { ScrollViewNode() }
}

protocol _ScrollViewProtocol {
    var anyContent: any View { get }
    var scrollAxes: Axis.Set { get }
    var indicators: Bool { get }
}

extension ScrollView: _ScrollViewProtocol {
    var anyContent: any View { content }
    var scrollAxes: Axis.Set { axes }
    var indicators: Bool { showsIndicators }
}

/// Set below the scroll view that shows `refreshable`'s control.
enum _RefreshClaimedKey: EnvironmentKey { static var defaultValue: Bool { false } }

@MainActor final class _ScrollHostView: UIScrollView {
    let contentHost = _SwiftUIContainerView()
    /// Called when the view scrolls, for `onScrollGeometryChange`.
    var scrollObservers: [ObjectIdentifier: @MainActor () -> Void] = [:]

    override var contentOffset: CGPoint {
        didSet { if contentOffset != oldValue { for observer in scrollObservers.values { observer() } } }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        // SwiftUI keeps the content out of the safe area itself: the scroll view is laid out inside it, unless
        // `ignoresSafeArea(_:edges:)` lets it extend under the bars, and then its content goes there too, as on
        // iOS. Insetting by the safe area as well would push the content down by the bars' height.
        contentInsetAdjustmentBehavior = .never
        addSubview(contentHost)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    // MARK: Swipe actions

    /// The list inside whose rows can be swiped.
    weak var swipeSource: (any _ListSwipeSource)?
    /// UIKit's swipe controller, made when a list with swipeable rows is first placed inside.
    private(set) var swipeController: _UISwipeActionsController?

    /// Makes the swipe controller, for a list with rows that can be swiped.
    func enableSwipes(for source: any _ListSwipeSource) {
        swipeSource = source
        if swipeController == nil { swipeController = _UISwipeActionsController(owner: self) }
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let hit = super.hitTest(point, with: event)
        guard let swipeController else { return hit }
        return swipeController.hitTest(point, hit: hit)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        // A touch outside an open row's actions closes them, and does nothing else, as in a table.
        if let swipeController, swipeController.isOpen, let touch = touches.first, !swipeController.contains(touch) {
            swipeController.close(animated: true)
            return
        }
        super.touchesBegan(touches, with: event)
    }
}

@MainActor final class ScrollViewNode: SingleChildNode {
    /// The name of the `.scrollView` coordinate space.
    nonisolated static var coordinateSpaceName: AnyHashable { AnyHashable("_scrollView") }
    let scrollView = _ScrollHostView()
    private var axes: Axis.Set = .vertical
    private var showsIndicators = true
    /// The scroll view's size, for `containerRelativeFrame`: from its last placement, or the size it's measured for.
    private(set) var containerSize: CGSize?
    /// Whether the initial-offset anchor has been applied, and the content size it was laid out for last.
    private var placedInitialOffset = false
    private var lastContentSize: CGSize?

    override func update(_ view: any View) {
        let scroll = view as! any _ScrollViewProtocol
        axes = scroll.scrollAxes
        showsIndicators = scroll.indicators
        // `refreshable` belongs to this scroll view: the scroll views inside don't pull to refresh too, though the
        // views inside still read the action.
        var inner = environment
        if inner.refresh != nil, !inner[_RefreshClaimedKey.self] { inner[_RefreshClaimedKey.self] = true }
        child = reconcile(child, with: scroll.anyContent, environment: inner)
        updateRefreshControl()
        let indicators = environment.scrollIndicators.visible ?? showsIndicators
        scrollView.showsVerticalScrollIndicator = indicators && axes.contains(.vertical)
        scrollView.showsHorizontalScrollIndicator = indicators && axes.contains(.horizontal)
        scrollView.isScrollEnabled = environment.isScrollEnabled
        scrollView.clipsToBounds = !environment._scrollClipDisabled
        updateIndicatorFlash()
        scrollView.alwaysBounceVertical = environment.scrollBounce.always && axes.contains(.vertical)
        scrollView.alwaysBounceHorizontal = environment.scrollBounce.always && axes.contains(.horizontal)
        scrollView.keyboardDismissMode = environment.scrollDismissesKeyboard.mode
        scrollView.isPagingEnabled = environment.scrollPaging
        if let behavior = environment.scrollTargetBehavior {
            targetDelegate.behavior = behavior
            targetDelegate.axes = axes
            targetDelegate.environment = environment
            let content = scrollView.contentHost
            targetDelegate.alignmentRects = { [weak content] in content.map(_ScrollTargetDelegate.alignmentRects(in:)) ?? [] }
            scrollView.delegate = targetDelegate
        } else if scrollView.delegate === targetDelegate {
            scrollView.delegate = nil
        }
    }

    private var flashedOnAppear = false
    private var flashTrigger: _ScrollFlashTrigger?

    /// Flashes the indicators on the first update (after layout) or when the trigger changes.
    private func updateIndicatorFlash() {
        let flash = environment._scrollIndicatorsFlash
        var wanted = false
        if flash.onAppear, !flashedOnAppear { flashedOnAppear = true; wanted = true }
        if let trigger = flash.trigger {
            if flashTrigger != nil, !trigger.equals(flashTrigger) { wanted = true }
            flashTrigger = trigger
        }
        guard wanted else { return }
        host?.afterLayout { [weak self] in self?.scrollView.flashScrollIndicators() }
    }

    /// Applies `scrollTargetBehavior(_:)` when a drag ends.
    private let targetDelegate = _ScrollTargetDelegate()

    /// The pull-to-refresh control `refreshable` gives a vertical scroll view, and the action it runs.
    private var refreshControl: UIRefreshControl?
    private var refreshAction: RefreshAction?

    private func updateRefreshControl() {
        guard let action = environment.refresh, axes.contains(.vertical), !environment[_RefreshClaimedKey.self] else {
            if let refreshControl, scrollView.refreshControl === refreshControl { scrollView.refreshControl = nil }
            refreshControl = nil
            refreshAction = nil
            return
        }
        refreshAction = action
        guard refreshControl == nil else { return }
        let control = UIRefreshControl()
        control.addAction(UIAction { [weak self, weak control] _ in
            guard let action = self?.refreshAction else { control?.endRefreshing(); return }
            // The spinner shows until the action's work is done, as on iOS.
            Task { @MainActor in
                await action()
                control?.endRefreshing()
            }
        }, for: .valueChanged)
        refreshControl = control
        scrollView.refreshControl = control
    }

    private func contentProposal(_ size: CGSize?) -> ProposedViewSize {
        ProposedViewSize(width: axes.contains(.horizontal) ? nil : size?.width,
                         height: axes.contains(.vertical) ? nil : size?.height)
    }

    override func measure(_ proposal: ProposedViewSize) -> CGSize {
        if containerSize == nil, let w = proposal.width, let h = proposal.height, w.isFinite, h.isFinite {
            containerSize = CGSize(width: w, height: h)
        }
        let content = child?.sizeThatFits(ProposedViewSize(width: axes.contains(.horizontal) ? nil : proposal.width,
                                                           height: axes.contains(.vertical) ? nil : proposal.height)) ?? .zero
        func length(_ proposed: CGFloat?, _ content: CGFloat) -> CGFloat {
            guard let proposed, proposed.isFinite else { return content }
            return proposed
        }
        return CGSize(width: length(proposal.width, content.width), height: length(proposal.height, content.height))
    }

    override func placeContent(in rect: CGRect, proposal: ProposedViewSize, container: UIView) {
        attach(scrollView, to: container, rect: rect)
        if containerSize != rect.size {
            containerSize = rect.size
            child?.clearLayoutCache()
        }
        guard let child else { return }
        let margins = environment.contentMargins
        let inner = CGSize(width: max(0, rect.width - margins.horizontal), height: max(0, rect.height - margins.vertical))
        let size = child.sizeThatFits(contentProposal(inner))
        let contentSize = CGSize(width: axes.contains(.horizontal) ? size.width + margins.horizontal : max(size.width + margins.horizontal, rect.width),
                                 height: axes.contains(.vertical) ? size.height + margins.vertical : max(size.height + margins.vertical, rect.height))
        let hostFrame = CGRect(origin: .zero, size: contentSize)
        if scrollView.contentHost.frame != hostFrame { scrollView.contentHost.frame = hostFrame }
        if scrollView.contentSize != contentSize { scrollView.contentSize = contentSize }
        // Content narrower than the scroll view is centered across it, unless an alignment anchor says otherwise.
        let anchors = environment.scrollAnchors
        let alignment = anchors[.alignment] ?? .center
        let origin = CGPoint(x: margins.leading + (contentSize.width - margins.horizontal - size.width) * alignment.x,
                             y: margins.top + (contentSize.height - margins.vertical - size.height) * alignment.y)
        child.place(in: CGRect(origin: origin, size: size), proposal: contentProposal(inner), container: scrollView.contentHost)
        let maxOffset = CGPoint(x: max(0, contentSize.width - rect.width), y: max(0, contentSize.height - rect.height))
        var offset = scrollView.contentOffset
        if !placedInitialOffset, rect.width > 0, rect.height > 0 {
            // Start at the initial anchor.
            placedInitialOffset = true
            if let anchor = anchors[.initialOffset] {
                offset = CGPoint(x: axes.contains(.horizontal) ? maxOffset.x * anchor.x : offset.x,
                                 y: axes.contains(.vertical) ? maxOffset.y * anchor.y : offset.y)
                scrollView.contentOffset = offset
            }
        } else if let anchor = anchors[.sizeChanges], let last = lastContentSize, last != contentSize {
            // Keep the anchor's point of the content where it was.
            offset.x += axes.contains(.horizontal) ? (contentSize.width - last.width) * anchor.x : 0
            offset.y += axes.contains(.vertical) ? (contentSize.height - last.height) * anchor.y : 0
            scrollView.contentOffset = offset
        }
        lastContentSize = contentSize
        // Keep the offset in range after the content shrank.
        let clamped = CGPoint(x: min(max(offset.x, 0), maxOffset.x), y: min(max(offset.y, 0), maxOffset.y))
        if clamped != offset { scrollView.contentOffset = clamped }
    }

    override func removeViews() { scrollView.removeFromSuperview() }
    override var layoutPriority: Double { 0 }
    override var spacerMinLength: CGFloat?? { nil }
    override func firstBaseline(size: CGSize) -> CGFloat? { nil }
    override func explicitAlignment(_ key: AlignmentKey, size: CGSize) -> CGFloat? { nil }
}

// MARK: Scrolling to ids

/// Scrolls the scroll views inside a `ScrollViewReader` to views with `.id(_:)`.
public struct ScrollViewProxy {
    weak var node: ViewNode?

    /// Scrolls the view with `id` into view, aligned to `anchor` when given.
    @preconcurrency @MainActor public func scrollTo<ID: Hashable>(_ id: ID, anchor: UnitPoint? = nil) {
        guard let node else { return }
        ScrollViewProxy.scroll(to: AnyHashable(id), anchor: anchor, in: node)
    }

    @MainActor static func scroll(to id: AnyHashable, anchor: UnitPoint?, in root: ViewNode) {
        guard let target = find(id, in: root), let frame = target.lastFrame, let container = frame.container else { return }
        var view: UIView? = container
        while let current = view, !(current is UIScrollView) { view = current.superview }
        guard let scrollView = view as? UIScrollView else { return }
        let rect = container.convert(frame.rect, to: scrollView)
        if let anchor {
            let bounds = scrollView.bounds
            var offset = CGPoint(x: rect.minX + anchor.x * rect.width - anchor.x * bounds.width,
                                 y: rect.minY + anchor.y * rect.height - anchor.y * bounds.height)
            offset.x = min(max(0, offset.x), max(0, scrollView.contentSize.width - bounds.width))
            offset.y = min(max(0, offset.y), max(0, scrollView.contentSize.height - bounds.height))
            scrollView.setContentOffset(offset, animated: false)
        } else {
            scrollView.scrollRectToVisible(rect, animated: false)
        }
    }

    @MainActor static func find(_ id: AnyHashable, in node: ViewNode) -> IdentifiedNode? {
        if let identified = node as? IdentifiedNode, identified.currentID == id { return identified }
        for child in node.children {
            if let found = find(id, in: child) { return found }
        }
        return nil
    }
}

/// Gives its content a proxy for scrolling to views by id.
public struct ScrollViewReader<Content: View>: View, _PrimitiveView {
    public var content: (ScrollViewProxy) -> Content

    public init(@ViewBuilder content: @escaping (ScrollViewProxy) -> Content) { self.content = content }

    public typealias Body = Never
    func _makeNode() -> ViewNode { ScrollViewReaderNode() }
}

protocol _ScrollViewReaderProtocol {
    @MainActor func makeContent(_ proxy: ScrollViewProxy) -> any View
}

extension ScrollViewReader: _ScrollViewReaderProtocol {
    func makeContent(_ proxy: ScrollViewProxy) -> any View { content(proxy) }
}

@MainActor final class ScrollViewReaderNode: TransparentNode {
    override func update(_ view: any View) {
        child = reconcile(child, with: (view as! any _ScrollViewReaderProtocol).makeContent(ScrollViewProxy(node: self)))
    }
}

struct _ScrollPositionModifier: ViewModifier, _PrimitiveModifier {
    let id: AnyHashable?
    let anchor: UnitPoint?
    typealias Body = Never
    func makeNode() -> ViewNode { ScrollPositionNode() }
}

@MainActor final class ScrollPositionNode: ModifierNode<_ScrollPositionModifier> {
    private var lastID: AnyHashable??

    override func didUpdateContent() {
        let id = modifier.id
        guard lastID == nil || lastID! != id else { return }
        lastID = .some(id)
        guard let id else { return }
        let anchor = modifier.anchor
        host?.afterLayout { [weak self] in
            guard let self else { return }
            ScrollViewProxy.scroll(to: id, anchor: anchor ?? .top, in: self)
        }
    }
}

/// Whether a scroll view is still, being dragged, or moving on its own.
public enum ScrollPhase: Hashable, Sendable {
    case idle, tracking, interacting, decelerating, animating
    public var isScrolling: Bool { self != .idle }
}

/// The context of a scroll phase change.
public struct ScrollPhaseChangeContext {
    public let geometry: ScrollGeometry
    public let velocity: CGVector?
}

extension View {
    /// Calls `action` when the scroll phase changes: AndroidKit doesn't report phases yet.
    public func onScrollPhaseChange(_ action: @escaping (ScrollPhase, ScrollPhase) -> Void) -> some View { self }
    public func onScrollPhaseChange(_ action: @escaping (ScrollPhase, ScrollPhase, ScrollPhaseChangeContext) -> Void) -> some View { self }
}

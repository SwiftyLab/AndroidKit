// Scrolling values: scroll targets and the behaviors that choose where a scroll view comes to rest, scroll
// positions, and the small option types scroll modifiers take.
//
// A scroll view with a target behavior asks it for the resting place each time a drag ends: the proposed target
// (where the deceleration would stop) goes in, and the behavior moves it.

import UIKit

// MARK: - Scroll targets

/// Where a scroll view should come to rest: the rectangle of content to show, and the point of it to align.
public struct ScrollTarget: Hashable, Sendable {
    /// The content to show, in the content's coordinates.
    public var rect: CGRect
    /// The point of `rect` to align with the same point of the scroll view; `nil` aligns the origins.
    public var anchor: UnitPoint?

    public func hash(into hasher: inout Hasher) {
        hasher.combine(rect.origin.x)
        hasher.combine(rect.origin.y)
        hasher.combine(rect.size.width)
        hasher.combine(rect.size.height)
        hasher.combine(anchor)
    }
}

/// What a scroll target behavior gets: the scroll view's geometry, the drag's velocity and the proposed target.
@dynamicMemberLookup
public struct ScrollTargetBehaviorContext {
    /// The target the scroll view proposed before the behavior.
    public let originalTarget: ScrollTarget
    /// The drag's velocity, in points per second.
    public let velocity: CGVector
    public let contentSize: CGSize
    public let containerSize: CGSize
    public let axes: Axis.Set
    let environment: EnvironmentValues
    /// The frames of the scroll view's laid-out views, in content coordinates, for view alignment.
    let alignmentRects: [CGRect]

    public subscript<T>(dynamicMember keyPath: KeyPath<EnvironmentValues, T>) -> T { environment[keyPath: keyPath] }
}

/// What a scroll target behavior gets when its properties are read.
public struct ScrollTargetBehaviorPropertiesContext {
    public let axes: Axis.Set
    public let environment: EnvironmentValues
}

/// How a behavior wants the scroll view to behave.
public struct ScrollTargetBehaviorProperties: Equatable, Sendable {
    /// Whether one drag may only move by a limited amount (a page, or a few views).
    public var limitsScrolls: Bool = false
    public init() {}
}

/// Chooses where a scroll view comes to rest.
public protocol ScrollTargetBehavior {
    typealias TargetContext = ScrollTargetBehaviorContext
    typealias PropertiesContext = ScrollTargetBehaviorPropertiesContext
    typealias Properties = ScrollTargetBehaviorProperties

    /// Moves the proposed resting place.
    func updateTarget(_ target: inout ScrollTarget, context: Self.TargetContext)

    func properties(context: Self.PropertiesContext) -> Self.Properties
}

extension ScrollTargetBehavior {
    public func properties(context: Self.PropertiesContext) -> Self.Properties { Properties() }
}

/// A scroll target behavior with its type hidden.
@frozen public struct AnyScrollTargetBehavior: ScrollTargetBehavior {
    public var base: any ScrollTargetBehavior

    public init(_ base: some ScrollTargetBehavior) {
        if let any = base as? AnyScrollTargetBehavior { self.base = any.base } else { self.base = base }
    }

    public func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        base.updateTarget(&target, context: context)
    }

    public func properties(context: PropertiesContext) -> Properties { base.properties(context: context) }
}

extension PagingScrollTargetBehavior {
    /// Rests on a multiple of the container's size: the next page in the drag's direction, or the nearest.
    public func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        let start = context.originalTarget.rect.origin
        var origin = target.rect.origin
        func page(_ proposed: CGFloat, velocity: CGFloat, size: CGFloat, content: CGFloat, current: CGFloat) -> CGFloat {
            guard size > 0 else { return proposed }
            let maximum = max(0, content - size)
            let index: CGFloat
            if velocity > 0 { index = (current / size).rounded(.down) + 1 } else if velocity < 0 {
                index = (current / size).rounded(.up) - 1
            } else { index = (proposed / size).rounded() }
            return min(max(index * size, 0), maximum)
        }
        if context.axes.contains(.horizontal) {
            origin.x = page(origin.x, velocity: context.velocity.dx, size: context.containerSize.width,
                            content: context.contentSize.width, current: context._currentOffset?.x ?? start.x)
        }
        if context.axes.contains(.vertical) {
            origin.y = page(origin.y, velocity: context.velocity.dy, size: context.containerSize.height,
                            content: context.contentSize.height, current: context._currentOffset?.y ?? start.y)
        }
        target.rect.origin = origin
        target.anchor = nil
    }

    public func properties(context: PropertiesContext) -> Properties {
        var properties = Properties()
        properties.limitsScrolls = true
        return properties
    }
}

extension ScrollTargetBehaviorContext {
    /// Where the content was when the finger lifted (the paging behavior pages from there).
    var _currentOffset: CGPoint? { environment[_ScrollCurrentOffsetKey.self] }
}

enum _ScrollCurrentOffsetKey: EnvironmentKey { static var defaultValue: CGPoint? { nil } }

extension ViewAlignedScrollTargetBehavior {
    public init(limitBehavior: LimitBehavior = .automatic, anchor: UnitPoint?) {
        self.init(limitBehavior: limitBehavior)
        _anchor = anchor
    }

    public init(anchor: UnitPoint?) { self.init(limitBehavior: .automatic, anchor: anchor) }

    /// Rests with a laid-out view's edge (or `anchor` point) aligned: the one nearest the proposed target, or, when
    /// the behavior limits scrolls, at most one (or a few) views from the start.
    public func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        guard !context.alignmentRects.isEmpty else { return }
        let horizontal = context.axes.contains(.horizontal) && !context.axes.contains(.vertical)
        let anchor = _anchor ?? .topLeading
        let container = context.containerSize
        func position(_ rect: CGRect) -> CGFloat {
            horizontal ? rect.minX + rect.width * anchor.x - container.width * anchor.x
                : rect.minY + rect.height * anchor.y - container.height * anchor.y
        }
        let maximum = horizontal ? max(0, context.contentSize.width - container.width)
            : max(0, context.contentSize.height - container.height)
        let candidates = Array(Set(context.alignmentRects.map { min(max(position($0), 0), maximum) })).sorted()
        let proposed = horizontal ? target.rect.minX : target.rect.minY
        let current = horizontal ? (context._currentOffset?.x ?? context.originalTarget.rect.minX)
            : (context._currentOffset?.y ?? context.originalTarget.rect.minY)
        var choice = candidates.min { abs($0 - proposed) < abs($1 - proposed) } ?? proposed
        let limit: Int?
        switch limitBehavior.kind {
        case .alwaysByOne: limit = 1
        case .alwaysByFew: limit = 3
        case .always, .automatic: limit = horizontal || limitBehavior.kind == .always ? 1 : nil
        case .never: limit = nil
        }
        if let limit, let here = candidates.min(by: { abs($0 - current) < abs($1 - current) }),
           let index = candidates.firstIndex(of: here), let chosen = candidates.firstIndex(of: choice) {
            let velocity = horizontal ? context.velocity.dx : context.velocity.dy
            var bounded = min(max(chosen, index - limit), index + limit)
            // A flick moves on by at least one view.
            if velocity > 0, bounded <= index { bounded = index + 1 }
            if velocity < 0, bounded >= index { bounded = index - 1 }
            choice = candidates[min(max(bounded, 0), candidates.count - 1)]
        }
        if horizontal { target.rect.origin.x = choice } else { target.rect.origin.y = choice }
        target.anchor = nil
    }

    public func properties(context: PropertiesContext) -> Properties {
        var properties = Properties()
        properties.limitsScrolls = limitBehavior.kind != .never
        return properties
    }
}

extension ViewAlignedScrollTargetBehavior.LimitBehavior {
    /// Moves by at most one view per drag.
    public static var alwaysByOne: ViewAlignedScrollTargetBehavior.LimitBehavior { .init(kind: .alwaysByOne) }
    /// Moves by a few views at most per drag.
    public static var alwaysByFew: ViewAlignedScrollTargetBehavior.LimitBehavior { .init(kind: .alwaysByFew) }
}

extension ScrollTargetBehavior where Self == ViewAlignedScrollTargetBehavior {
    public static func viewAligned(anchor: UnitPoint?) -> Self { ViewAlignedScrollTargetBehavior(anchor: anchor) }

    public static func viewAligned(limitBehavior: ViewAlignedScrollTargetBehavior.LimitBehavior, anchor: UnitPoint?) -> Self {
        ViewAlignedScrollTargetBehavior(limitBehavior: limitBehavior, anchor: anchor)
    }
}

enum _ScrollTargetBehaviorKey: EnvironmentKey { static var defaultValue: AnyScrollTargetBehavior? { nil } }

extension EnvironmentValues {
    /// The behavior `scrollTargetBehavior(_:)` set for the scroll views inside.
    var scrollTargetBehavior: AnyScrollTargetBehavior? {
        get { self[_ScrollTargetBehaviorKey.self] }
        set { self[_ScrollTargetBehaviorKey.self] = newValue }
    }
}

/// Asks a scroll target behavior where a scroll view should rest when a drag ends.
@MainActor final class _ScrollTargetDelegate: NSObject, UIScrollViewDelegate {
    var behavior: AnyScrollTargetBehavior?
    var axes: Axis.Set = .vertical
    var environment = EnvironmentValues()
    /// The views to align to, in the scroll view's content.
    var alignmentRects: () -> [CGRect] = { [] }

    func scrollViewWillEndDragging(_ scrollView: UIScrollView, withVelocity velocity: CGPoint,
                                   targetContentOffset: UnsafeMutablePointer<CGPoint>) {
        guard let behavior else { return }
        let proposed = ScrollTarget(rect: CGRect(origin: targetContentOffset.pointee, size: scrollView.bounds.size), anchor: nil)
        var environment = self.environment
        environment[_ScrollCurrentOffsetKey.self] = scrollView.contentOffset
        let context = ScrollTargetBehaviorContext(
            originalTarget: proposed, velocity: CGVector(dx: velocity.x * 1000, dy: velocity.y * 1000),
            contentSize: scrollView.contentSize, containerSize: scrollView.bounds.size, axes: axes,
            environment: environment, alignmentRects: alignmentRects())
        var target = proposed
        behavior.updateTarget(&target, context: context)
        var origin = target.rect.origin
        if let anchor = target.anchor {
            // Line up the anchor point of the target with the same point of the scroll view.
            origin.x += (target.rect.width - scrollView.bounds.width) * anchor.x
            origin.y += (target.rect.height - scrollView.bounds.height) * anchor.y
        }
        targetContentOffset.pointee = origin
    }

    /// The frames of the content's views at the level with the most of them, in content coordinates.
    static func alignmentRects(in content: UIView) -> [CGRect] {
        var level = content.subviews
        var best: [UIView] = level
        for _ in 0..<4 {
            level = level.flatMap(\.subviews)
            if level.count > best.count { best = level }
            if level.isEmpty { break }
        }
        return best.filter { !$0.isHidden && $0.bounds.width > 0 && $0.bounds.height > 0 }
            .map { $0.convert($0.bounds, to: content) }
    }
}

// MARK: - Scroll position

/// Where a scroll view is scrolled to: a view's id, an edge, or a point; and whether the user put it there.
public struct ScrollPosition: Equatable, Sendable {
    enum Storage: Equatable, Sendable {
        case none
        case view(AnyHashable, anchor: UnitPoint?)
        case edge(Edge)
        case point(x: CGFloat?, y: CGFloat?)

        static func == (lhs: Storage, rhs: Storage) -> Bool {
            switch (lhs, rhs) {
            case (.none, .none): return true
            case let (.view(a, x), .view(b, y)): return a == b && x == y
            case let (.edge(a), .edge(b)): return a == b
            case let (.point(ax, ay), .point(bx, by)): return ax == bx && ay == by
            default: return false
            }
        }
    }

    var storage: Storage
    /// Whether the last change came from the user scrolling, rather than code.
    public var isPositionedByUser: Bool = false

    public init(idType: (some Hashable & Sendable).Type = Never.self) { storage = .none }

    public init(id: some Hashable & Sendable, anchor: UnitPoint? = nil) { storage = .view(AnyHashable(id), anchor: anchor) }

    public init(idType: (some Hashable & Sendable).Type = Never.self, edge: Edge) { storage = .edge(edge) }

    public init(idType: (some Hashable & Sendable).Type = Never.self, point: CGPoint) {
        storage = .point(x: point.x, y: point.y)
    }

    public init(idType: (some Hashable & Sendable).Type = Never.self, x: CGFloat, y: CGFloat) { storage = .point(x: x, y: y) }

    public init(idType: (some Hashable & Sendable).Type = Never.self, x: CGFloat) { storage = .point(x: x, y: nil) }

    public init(idType: (some Hashable & Sendable).Type = Never.self, y: CGFloat) { storage = .point(x: nil, y: y) }

    public mutating func scrollTo(id: some Hashable & Sendable, anchor: UnitPoint? = nil) {
        storage = .view(AnyHashable(id), anchor: anchor)
        isPositionedByUser = false
    }

    public mutating func scrollTo(edge: Edge) {
        storage = .edge(edge)
        isPositionedByUser = false
    }

    public mutating func scrollTo(point: CGPoint) { scrollTo(x: point.x, y: point.y) }

    public mutating func scrollTo(x: CGFloat, y: CGFloat) {
        storage = .point(x: x, y: y)
        isPositionedByUser = false
    }

    public mutating func scrollTo(x: CGFloat) {
        storage = .point(x: x, y: nil)
        isPositionedByUser = false
    }

    public mutating func scrollTo(y: CGFloat) {
        storage = .point(x: nil, y: y)
        isPositionedByUser = false
    }

    /// The id of the view scrolled to, if the position is a view.
    public var viewID: (any Hashable & Sendable)? {
        if case .view(let id, _) = storage { return id }
        return nil
    }

    public func viewID<T: Hashable & Sendable>(type: T.Type) -> T? {
        if case .view(let id, _) = storage { return id.base as? T }
        return nil
    }

    /// The edge scrolled to, if the position is an edge.
    public var edge: Edge? {
        if case .edge(let edge) = storage { return edge }
        return nil
    }

    /// The point scrolled to, if the position is a point with both coordinates.
    public var point: CGPoint? {
        if case let .point(x?, y?) = storage { return CGPoint(x: x, y: y) }
        return nil
    }

    public var x: CGFloat? {
        if case .point(let x, _) = storage { return x }
        return nil
    }

    public var y: CGFloat? {
        if case .point(_, let y) = storage { return y }
        return nil
    }

    public static func == (lhs: ScrollPosition, rhs: ScrollPosition) -> Bool {
        lhs.storage == rhs.storage && lhs.isPositionedByUser == rhs.isPositionedByUser
    }
}

// MARK: - Small scroll options

/// Whether a scroll view keeps its visible content in place when content is added or resized.
public struct ScrollContentOffsetAdjustmentBehavior: Sendable {
    let adjusts: Bool
    public static var automatic: ScrollContentOffsetAdjustmentBehavior { .init(adjusts: true) }
    public static var disabled: ScrollContentOffsetAdjustmentBehavior { .init(adjusts: false) }
}

/// Whether a two-axis scroll view locks a drag to the axis it started along.
public struct ScrollGestureAxisLock: Hashable, Sendable {
    let raw: Int
    public static var automatic: ScrollGestureAxisLock { .init(raw: 0) }
    public static var directional: ScrollGestureAxisLock { .init(raw: 1) }
    public static var disabled: ScrollGestureAxisLock { .init(raw: 2) }
}

/// Whether an input scrolls a scroll view.
public struct ScrollInputBehavior: Equatable, Sendable {
    let raw: Int
    public static let automatic = ScrollInputBehavior(raw: 0)
    public static let enabled = ScrollInputBehavior(raw: 1)
    public static let disabled = ScrollInputBehavior(raw: 2)
}

/// A kind of input that scrolls (the crown and other device controls on other platforms).
public struct ScrollInputKind: Equatable, Sendable {
    let raw: Int
}

extension ScrollGeometry: CustomDebugStringConvertible {
    public var debugDescription: String {
        "ScrollGeometry(contentOffset: \(contentOffset), contentSize: \(contentSize), "
            + "contentInsets: \(contentInsets), containerSize: \(containerSize))"
    }
}

extension ScrollPhase: CustomDebugStringConvertible {
    public var debugDescription: String {
        switch self {
        case .idle: return "idle"
        case .tracking: return "tracking"
        case .interacting: return "interacting"
        case .decelerating: return "decelerating"
        case .animating: return "animating"
        }
    }
}

extension ScrollTransitionConfiguration {
    /// A transition that follows the scrolling, its progress shaped by `timingCurve`.
    public static func interactive(timingCurve: UnitCurve = .easeInOut) -> ScrollTransitionConfiguration {
        var configuration = ScrollTransitionConfiguration.interactive
        configuration.timingCurve = timingCurve
        return configuration
    }
}

extension ScrollView {
    nonisolated public init(_ axes: Axis.Set = .vertical, @ViewBuilder content: () -> Content) {
        self.init(axes, showsIndicators: true, content: content)
    }
}

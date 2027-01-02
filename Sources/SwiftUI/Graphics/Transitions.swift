// Transitions: how a view looks while it is inserted or removed.
//
// AndroidKit inserts and removes views at once, so a view is only ever shown at the `.identity` phase. The
// transitions below still describe the other phases faithfully, and `apply(content:phase:)` renders any phase, so
// code can drive a transition by hand (for example from a timer or a gesture).

import CoreGraphics

/// Where a view is in its insertion or removal.
@frozen public enum TransitionPhase: Hashable, Sendable {
    /// Before the view is inserted.
    case willAppear
    /// While the view is shown.
    case identity
    /// After the view is removed.
    case didDisappear

    /// Whether this is the shown phase.
    public var isIdentity: Bool { self == .identity }

    /// -1 before insertion, 0 while shown, 1 after removal.
    public var value: Double {
        switch self {
        case .willAppear: return -1
        case .identity: return 0
        case .didDisappear: return 1
        }
    }
}

/// Facts about a transition that affect how it is used.
public struct TransitionProperties: Sendable {
    /// Whether the transition moves the view (reduce-motion settings may swap it for a fade).
    public var hasMotion: Bool

    public init(hasMotion: Bool = true) { self.hasMotion = hasMotion }
}

/// Describes how a view looks in each `TransitionPhase`.
@MainActor @preconcurrency
public protocol Transition {
    associatedtype Body: View

    /// `content` as it looks in `phase`.
    @ViewBuilder @MainActor @preconcurrency
    func body(content: Self.Content, phase: TransitionPhase) -> Self.Body

    @MainActor @preconcurrency
    static var properties: TransitionProperties { get }
}

extension Transition {
    /// The view a transition modifies.
    public typealias Content = PlaceholderContentView<Self>

    @MainActor @preconcurrency
    public static var properties: TransitionProperties { TransitionProperties() }

    /// `content` as this transition shows it in `phase`.
    nonisolated public func apply<V: View>(content: V, phase: TransitionPhase) -> some View {
        _TransitionApplied(transition: self, content: content, phase: phase)
    }

    /// Both transitions, `self` applied first.
    @MainActor @preconcurrency
    public func combined<T: Transition>(with other: T) -> some Transition {
        _CombinedTransition(first: self, second: other)
    }

    /// This transition, run with `animation` on platforms that animate.
    @MainActor @preconcurrency
    public func animation(_ animation: Animation?) -> some Transition {
        _AnimatedTransition(base: self, animation: animation)
    }
}

/// Renders a transition for a phase, outside any transition machinery.
struct _TransitionApplied<T: Transition, V: View>: View {
    let transition: T
    let content: V
    let phase: TransitionPhase

    var body: some View {
        transition.body(content: PlaceholderContentView(erasing: content), phase: phase)
    }
}

struct _CombinedTransition<A: Transition, B: Transition>: Transition {
    let first: A
    let second: B

    func body(content: Content, phase: TransitionPhase) -> some View {
        second.apply(content: first.apply(content: content, phase: phase), phase: phase)
    }

    static var properties: TransitionProperties {
        TransitionProperties(hasMotion: A.properties.hasMotion || B.properties.hasMotion)
    }
}

struct _AnimatedTransition<Base: Transition>: Transition {
    let base: Base
    let animation: Animation?

    func body(content: Content, phase: TransitionPhase) -> some View { base.apply(content: content, phase: phase) }

    static var properties: TransitionProperties { Base.properties }
}

// MARK: - Concrete transitions

/// Leaves the view unchanged in every phase.
public struct IdentityTransition: Transition {
    nonisolated public init() {}

    nonisolated public func body(content: Content, phase: TransitionPhase) -> some View { content }

    nonisolated public static var properties: TransitionProperties { TransitionProperties(hasMotion: false) }
}

/// Fades the view in and out.
public struct OpacityTransition: Transition {
    nonisolated public init() {}

    nonisolated public func body(content: Content, phase: TransitionPhase) -> some View {
        content.opacity(phase.isIdentity ? 1 : 0)
    }

    nonisolated public static var properties: TransitionProperties { TransitionProperties(hasMotion: false) }
}

/// Scales the view from and to `scale` about `anchor`.
nonisolated public struct ScaleTransition: Transition {
    public var scale: Double
    public var anchor: UnitPoint

    nonisolated public init(_ scale: Double, anchor: UnitPoint = .center) {
        self.scale = scale
        self.anchor = anchor
    }

    nonisolated public func body(content: Content, phase: TransitionPhase) -> some View {
        let s = phase.isIdentity ? 1 : CGFloat(scale)
        return content.scaleEffect(CGSize(width: s, height: s), anchor: anchor)
    }
}

/// Moves the view in from, and out to, `edge`.
///
/// Without the container's size the view is moved by its own size along the edge's axis; it is also hidden, so it
/// never shows over a neighbour.
nonisolated public struct MoveTransition: Transition {
    public var edge: Edge

    nonisolated public init(edge: Edge) { self.edge = edge }

    nonisolated public func body(content: Content, phase: TransitionPhase) -> some View {
        content.modifier(_EdgeShiftModifier(edge: phase.isIdentity ? nil : edge))
    }
}

/// Moves the view in from `edge` and out the opposite edge.
nonisolated public struct PushTransition: Transition {
    public var edge: Edge

    nonisolated public init(edge: Edge) { self.edge = edge }

    nonisolated public func body(content: Content, phase: TransitionPhase) -> some View {
        let from: Edge?
        switch phase {
        case .willAppear: from = edge
        case .identity: from = nil
        case .didDisappear: from = edge.opposite
        }
        return content.modifier(_EdgeShiftModifier(edge: from))
    }
}

/// Moves the view in from the leading edge and out the trailing edge.
nonisolated public struct SlideTransition: Transition {
    nonisolated public init() {}

    nonisolated public func body(content: Content, phase: TransitionPhase) -> some View {
        let from: Edge?
        switch phase {
        case .willAppear: from = .leading
        case .identity: from = nil
        case .didDisappear: from = .trailing
        }
        return content.modifier(_EdgeShiftModifier(edge: from))
    }
}

/// Shifts the view by `offset` away from its place.
nonisolated public struct OffsetTransition: Transition {
    public var offset: CGSize

    nonisolated public init(_ offset: CGSize) { self.offset = offset }

    nonisolated public func body(content: Content, phase: TransitionPhase) -> some View {
        content.offset(phase.isIdentity ? .zero : offset)
    }
}

/// Fades and blurs the view, scaling it a little.
nonisolated public struct BlurReplaceTransition: Transition {
    /// Which way the view scales while it is replaced.
    public struct Configuration: Equatable, Sendable {
        let scalesUpOnRemoval: Bool
        /// Shrinks on the way in, grows on the way out.
        public static let downUp = Configuration(scalesUpOnRemoval: true)
        /// Grows on the way in and on the way out.
        public static let upUp = Configuration(scalesUpOnRemoval: false)
    }

    public var configuration: Configuration

    nonisolated public init(configuration: Configuration) { self.configuration = configuration }

    nonisolated public func body(content: Content, phase: TransitionPhase) -> some View {
        let scale: CGFloat
        switch phase {
        case .identity: scale = 1
        case .willAppear: scale = configuration.scalesUpOnRemoval ? 1.2 : 0.8
        case .didDisappear: scale = 1.2
        }
        return content
            .scaleEffect(CGSize(width: scale, height: scale))
            .blur(radius: phase.isIdentity ? 0 : 10)
            .opacity(phase.isIdentity ? 1 : 0)
    }
}

/// One transition for insertion, another for removal.
nonisolated public struct AsymmetricTransition<Insertion: Transition, Removal: Transition>: Transition {
    public var insertion: Insertion
    public var removal: Removal

    nonisolated public init(insertion: Insertion, removal: Removal) {
        self.insertion = insertion
        self.removal = removal
    }

    @MainActor public func body(content: Content, phase: TransitionPhase) -> some View {
        Group {
            switch phase {
            case .willAppear: insertion.apply(content: content, phase: phase)
            case .identity: content
            case .didDisappear: removal.apply(content: content, phase: phase)
            }
        }
    }

    @MainActor public static var properties: TransitionProperties {
        TransitionProperties(hasMotion: Insertion.properties.hasMotion || Removal.properties.hasMotion)
    }
}

/// Moves a view by its own size towards `edge` and hides it (`nil` leaves it alone).
struct _EdgeShiftModifier: ViewModifier {
    let edge: Edge?

    func body(content: Content) -> some View {
        if let edge {
            GeometryReader { proxy in
                content
                    .offset(_EdgeShiftModifier.shift(edge, size: proxy.size))
                    .opacity(0)
            }
        } else {
            content
        }
    }

    static func shift(_ edge: Edge, size: CGSize) -> CGSize {
        switch edge {
        case .top: return CGSize(width: 0, height: -size.height)
        case .bottom: return CGSize(width: 0, height: size.height)
        case .leading: return CGSize(width: -size.width, height: 0)
        case .trailing: return CGSize(width: size.width, height: 0)
        }
    }
}

extension Edge {
    var opposite: Edge {
        switch self {
        case .top: return .bottom
        case .bottom: return .top
        case .leading: return .trailing
        case .trailing: return .leading
        }
    }
}

// MARK: - Static members

extension Transition where Self == IdentityTransition {
    nonisolated public static var identity: IdentityTransition { IdentityTransition() }
}

extension Transition where Self == OpacityTransition {
    @MainActor @preconcurrency public static var opacity: OpacityTransition { OpacityTransition() }
}

extension Transition where Self == ScaleTransition {
    @MainActor @preconcurrency public static var scale: ScaleTransition { ScaleTransition(0) }
    @MainActor @preconcurrency public static func scale(_ scale: Double, anchor: UnitPoint = .center) -> Self {
        ScaleTransition(scale, anchor: anchor)
    }
}

extension Transition where Self == MoveTransition {
    @MainActor @preconcurrency public static func move(edge: Edge) -> Self { MoveTransition(edge: edge) }
}

extension Transition where Self == PushTransition {
    @MainActor @preconcurrency public static func push(from edge: Edge) -> Self { PushTransition(edge: edge) }
}

extension Transition where Self == SlideTransition {
    @MainActor @preconcurrency public static var slide: SlideTransition { SlideTransition() }
}

extension Transition where Self == OffsetTransition {
    @MainActor @preconcurrency public static func offset(_ offset: CGSize) -> Self { OffsetTransition(offset) }
    @MainActor @preconcurrency public static func offset(x: CGFloat = 0, y: CGFloat = 0) -> Self {
        OffsetTransition(CGSize(width: x, height: y))
    }
}

extension Transition where Self == BlurReplaceTransition {
    @MainActor @preconcurrency public static var blurReplace: BlurReplaceTransition {
        BlurReplaceTransition(configuration: .downUp)
    }
    @MainActor @preconcurrency public static func blurReplace(_ config: BlurReplaceTransition.Configuration = .downUp) -> Self {
        BlurReplaceTransition(configuration: config)
    }
}

// MARK: - AnyTransition

/// A modifier picked by phase: `active` away from the identity phase, `identity` at it.
struct _PhaseModifierTransition<E: ViewModifier>: Transition {
    let active: E
    let identity: E

    func body(content: Content, phase: TransitionPhase) -> some View {
        Group {
            if phase.isIdentity { content.modifier(identity) } else { content.modifier(active) }
        }
    }
}

extension AnyTransition {
    /// Wraps `transition`.
    public init<T: Transition>(_ transition: T) {
        self.init(_render: { content, phase in AnyView(transition.apply(content: content, phase: phase)) })
    }

    /// A transition that applies `active` before insertion and after removal, and `identity` while shown.
    public static func modifier<E: ViewModifier>(active: E, identity: E) -> AnyTransition {
        AnyTransition(_render: { content, phase in
            AnyView(_PhaseModifierTransition(active: active, identity: identity).apply(content: content, phase: phase))
        })
    }

    /// Shifts the view by `offset` away from its place.
    public static func offset(_ offset: CGSize) -> AnyTransition { AnyTransition(OffsetTransition(offset)) }
}

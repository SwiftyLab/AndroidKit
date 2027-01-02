// Navigation transitions, glass and symbol transitions, and the tab bar's placement and behavior values, with
// their modifiers. AndroidKit pushes and presents with its standard transitions and keeps the tab bar at the
// bottom, so these choose nothing on screen yet; docs/frameworks/swiftui.md says so.
import Symbols

// MARK: Navigation transitions

/// How a pushed or presented view comes in: AndroidKit uses its standard transition for each.
public protocol NavigationTransition {}

/// The system's transition for the presentation.
public struct AutomaticNavigationTransition: NavigationTransition, Sendable {}

/// A transition that zooms from a source view; AndroidKit shows the standard one instead.
public struct ZoomNavigationTransition: NavigationTransition, Sendable {
    nonisolated(unsafe) let sourceID: AnyHashable
    let namespace: Namespace.ID
}

/// A transition that fades between the two views; AndroidKit shows the standard one instead.
public struct CrossFadeNavigationTransition: NavigationTransition, Sendable {}

/// Any navigation transition.
public struct AnyNavigationTransition: NavigationTransition {
    let base: any NavigationTransition

    public init(_ transition: some NavigationTransition) { base = transition }
}

extension NavigationTransition where Self == AutomaticNavigationTransition {
    public static var automatic: AutomaticNavigationTransition { AutomaticNavigationTransition() }
}

extension NavigationTransition where Self == CrossFadeNavigationTransition {
    public static var crossFade: CrossFadeNavigationTransition { CrossFadeNavigationTransition() }
}

extension NavigationTransition where Self == ZoomNavigationTransition {
    public static func zoom(sourceID: some Hashable, in namespace: Namespace.ID) -> ZoomNavigationTransition {
        ZoomNavigationTransition(sourceID: AnyHashable(sourceID), namespace: namespace)
    }
}

/// How a transition's source view looks while it zooms.
public protocol MatchedTransitionSourceConfiguration: Sendable {}

/// The source configuration that changes nothing.
public struct EmptyMatchedTransitionSourceConfiguration: MatchedTransitionSourceConfiguration, Sendable {}

// MARK: Glass and symbol transitions

/// How a glass effect comes and goes. AndroidKit's glass shows and hides at once.
public struct GlassEffectTransition: Sendable {
    let kind: Int
    public static var identity: GlassEffectTransition { GlassEffectTransition(kind: 0) }
    public static var matchedGeometry: GlassEffectTransition { GlassEffectTransition(kind: 1) }
    public static var materialize: GlassEffectTransition { GlassEffectTransition(kind: 2) }
}

/// A transition that inserts and removes a symbol with a symbol effect. AndroidKit's symbols don't animate, so it
/// inserts and removes them as `.identity` does.
@preconcurrency @MainActor public struct SymbolEffectTransition: Transition {
    let effect: any SymbolEffect
    let options: SymbolEffectOptions

    @preconcurrency @MainActor public init<T>(effect: T, options: SymbolEffectOptions) where T: SymbolEffect, T: TransitionSymbolEffect {
        self.effect = effect
        self.options = options
    }

    @preconcurrency @MainActor public static var properties: TransitionProperties { TransitionProperties() }

    public func body(content: Content, phase: TransitionPhase) -> some View { content }
}

// MARK: Tab bars

/// Where a tab view's tabs are shown.
public struct TabBarPlacement: Hashable {
    let raw: Int
    public static var bottomBar: TabBarPlacement { TabBarPlacement(raw: 0) }
    public static var topBar: TabBarPlacement { TabBarPlacement(raw: 1) }
    public static var sidebar: TabBarPlacement { TabBarPlacement(raw: 2) }
    public static var ornament: TabBarPlacement { TabBarPlacement(raw: 3) }
    public static var pageIndicator: TabBarPlacement { TabBarPlacement(raw: 4) }
}

/// Whether the tab bar shrinks as content scrolls. AndroidKit's tab bar keeps its size.
public struct TabBarMinimizeBehavior: Hashable, Sendable {
    let raw: Int
    public static var automatic: TabBarMinimizeBehavior { TabBarMinimizeBehavior(raw: 0) }
    public static var never: TabBarMinimizeBehavior { TabBarMinimizeBehavior(raw: 1) }
    public static var onScrollDown: TabBarMinimizeBehavior { TabBarMinimizeBehavior(raw: 2) }
    public static var onScrollUp: TabBarMinimizeBehavior { TabBarMinimizeBehavior(raw: 3) }
}

struct _AdaptableTabBarPlacementKey: EnvironmentKey { static var defaultValue: AdaptableTabBarPlacement { .automatic } }
struct _TabBarMinimizeBehaviorKey: EnvironmentKey { static var defaultValue: TabBarMinimizeBehavior { .automatic } }

nonisolated extension View {
    /// The transition the view comes in with when it's pushed or presented. AndroidKit uses its standard one.
    public func navigationTransition(_ style: some NavigationTransition) -> some View { self }

    /// Marks the view as the source of a zoom transition with `id`. AndroidKit shows standard transitions.
    public func matchedTransitionSource(id: some Hashable, in namespace: Namespace.ID) -> some View { self }

    public func matchedTransitionSource(id: some Hashable, in namespace: Namespace.ID,
                                        configuration: (EmptyMatchedTransitionSourceConfiguration) -> some MatchedTransitionSourceConfiguration)
        -> some View { self }

    /// How the view's glass effect comes and goes. AndroidKit's glass shows and hides at once.
    @preconcurrency @MainActor public func glassEffectTransition(_ transition: GlassEffectTransition) -> some View { self }

    /// Whether the tab bar shrinks as content scrolls.
    public func tabBarMinimizeBehavior(_ behavior: TabBarMinimizeBehavior) -> some View {
        transformEnvironment(\.self) { $0[_TabBarMinimizeBehaviorKey.self] = behavior }
    }

    /// Whether a tab view shows a tab bar or a sidebar where it can show either; a phone shows a tab bar.
    public func defaultAdaptableTabBarPlacement(_ defaultPlacement: AdaptableTabBarPlacement = .automatic) -> some View {
        transformEnvironment(\.self) { $0[_AdaptableTabBarPlacementKey.self] = defaultPlacement }
    }

    public func defaultTabBarPlacement(_ defaultPlacement: AdaptableTabBarPlacement) -> some View {
        defaultAdaptableTabBarPlacement(defaultPlacement)
    }
}

extension Transition where Self == SymbolEffectTransition {
    /// The symbol transition the system picks; AndroidKit inserts and removes the symbol without animating it.
    @preconcurrency @MainActor public static var symbolEffect: SymbolEffectTransition {
        SymbolEffectTransition(effect: AutomaticSymbolEffect.automatic, options: .default)
    }

    @preconcurrency @MainActor public static func symbolEffect<T>(_ effect: T, options: SymbolEffectOptions = .default) -> SymbolEffectTransition
    where T: SymbolEffect, T: TransitionSymbolEffect {
        SymbolEffectTransition(effect: effect, options: options)
    }
}

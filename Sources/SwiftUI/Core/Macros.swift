// SwiftUI's macros: `@Entry` for environment values, `@Animatable`, and `#Preview` of views, which Android has no
// canvas for. The preview types (`Preview`, `PreviewTrait`, `PreviewLayout`) are DeveloperToolsSupport's, which UIKit
// re-exports.
import UIKit

/// Declares an environment value with its own key: `@Entry var accent: Color = .blue` in an extension of
/// `EnvironmentValues`.
@attached(accessor)
@attached(peer, names: prefixed(__Key_))
public macro Entry() = #externalMacro(module: "SwiftUIMacros", type: "EntryMacro")

/// Makes a type `Animatable`, with an `animatableData` made of its stored `var`s, nested in `AnimatablePair`s in
/// the order they're declared. Each must be `VectorArithmetic`; leave others out with `@AnimatableIgnored`.
/// Properties with other attributes (property wrappers) are left out too.
@attached(extension, conformances: Animatable)
@attached(member, names: named(animatableData))
public macro Animatable() = #externalMacro(module: "SwiftUIMacros", type: "AnimatableValuesMacro")

/// Leaves a stored property out of `@Animatable`'s data.
@attached(accessor, names: named(willSet))
public macro AnimatableIgnored() = #externalMacro(module: "SwiftUIMacros", type: "AnimatableIgnoredMacro")

/// A preview of a view for Xcode's canvas. Android has none, so it expands to nothing; its body is still
/// type-checked. The view and view-controller forms are UIKit's, and the widget forms WidgetKit's.
@freestanding(declaration)
public macro Preview(_ name: String? = nil, @ViewBuilder body: @escaping @MainActor () -> any View) =
    #externalMacro(module: "DeveloperToolsSupportMacros", type: "PreviewMacro")

@freestanding(declaration)
public macro Preview(_ name: String? = nil, traits: PreviewTrait<Preview.ViewTraits>, _ additionalTraits: PreviewTrait<Preview.ViewTraits>...,
                     @ViewBuilder body: @escaping @MainActor () -> any View) =
    #externalMacro(module: "DeveloperToolsSupportMacros", type: "PreviewMacro")

/// A preview for each of `arguments`.
@freestanding(declaration)
public macro Preview<T>(_ name: String? = nil, traits: PreviewTrait<Preview.ViewTraits>..., arguments: [T],
                        @ViewBuilder body: @escaping @MainActor (T) -> any View) =
    #externalMacro(module: "DeveloperToolsSupportMacros", type: "PreviewMacro")

/// Marks state declared in a preview's body.
@attached(peer)
public macro Previewable() = #externalMacro(module: "DeveloperToolsSupportMacros", type: "PreviewableMacro")

/// Changes what a preview shows, as `PreviewTrait.modifier(_:)` applies it. Android shows no previews.
@MainActor @preconcurrency
public protocol PreviewModifier {
    associatedtype Context = Void
    associatedtype Body: View
    typealias Content = PreviewModifierContent
    static func makeSharedContext() async throws -> Context
    @ViewBuilder func body(content: Content, context: Context) -> Body
}

extension PreviewModifier where Context == Void {
    public static func makeSharedContext() async throws {}
}

/// The content a `PreviewModifier` wraps.
public struct PreviewModifierContent: View {
    public var body: some View { EmptyView() }
}

extension PreviewTrait where T == Preview.ViewTraits {
    public static func modifier(_ modifier: some PreviewModifier) -> PreviewTrait<T> { .init() }
}

/// The older way to declare previews: Android has no canvas, so they're never shown.
@MainActor @preconcurrency
public protocol PreviewProvider {
    associatedtype Previews: View
    @ViewBuilder static var previews: Self.Previews { get }
}

extension View {
    public func previewLayout(_ value: PreviewLayout) -> some View { self }
    public func previewDisplayName(_ value: String?) -> some View { self }
    public func previewDevice(_ value: PreviewDevice?) -> some View { self }
    public func previewInterfaceOrientation(_ value: InterfaceOrientation) -> some View { self }
}

public struct PreviewDevice: RawRepresentable, ExpressibleByStringLiteral, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(stringLiteral: String) { rawValue = stringLiteral }
}

public struct InterfaceOrientation: Hashable, Sendable {
    let rawValue: Int
    public static let portrait = InterfaceOrientation(rawValue: 0)
    public static let portraitUpsideDown = InterfaceOrientation(rawValue: 1)
    public static let landscapeLeft = InterfaceOrientation(rawValue: 2)
    public static let landscapeRight = InterfaceOrientation(rawValue: 3)
}

// The types Xcode previews are made of. UIKit, SwiftUI and WidgetKit declare the `#Preview` macros over them (and
// re-export this module, as on iOS). Android has no canvas: the macros expand to nothing, so none of these is ever
// made by a preview, and they carry no state.
import Foundation

/// One preview, as `#Preview` or a `PreviewRegistry` describes it. Android never shows one.
@MainActor
public struct Preview: Sendable {
    /// Traits for previews of views and view controllers.
    public enum ViewTraits {}

    /// An empty preview, for `PreviewRegistry`'s default `preview`.
    nonisolated package init() {}
}

/// The values a `#Preview` with `arguments:` is made with, one preview each. Android never makes one.
public struct PreviewArguments<T> {}

@available(*, unavailable)
extension PreviewArguments: Sendable {}

/// A setting of a preview: its layout, orientation and so on. Nothing reads them on Android.
@MainActor
public struct PreviewTrait<T>: Sendable {
    /// Combines traits into one.
    public init(_ traits: PreviewTrait<T>...) {}
}

extension PreviewTrait where T == Preview.ViewTraits {
    /// The device's size.
    public static var defaultLayout: PreviewTrait<T> { .init() }
    /// The size the content fits in.
    public static var sizeThatFitsLayout: PreviewTrait<T> { .init() }
    /// A size of its own.
    public static func fixedLayout(width: CGFloat, height: CGFloat) -> PreviewTrait<T> { .init() }
    /// A size of its own, with depth (for visionOS).
    public static func fixedLayout(width: CGFloat, height: CGFloat, depth: CGFloat) -> PreviewTrait<T> { .init() }

    public static var portrait: PreviewTrait<T> { .init() }
    public static var landscapeLeft: PreviewTrait<T> { .init() }
    public static var landscapeRight: PreviewTrait<T> { .init() }
    public static var portraitUpsideDown: PreviewTrait<T> { .init() }

    /// The simplified interface of Assistive Access.
    public static var assistiveAccess: PreviewTrait<T> { .init() }
}

/// How a preview is laid out, as SwiftUI's `previewLayout(_:)` takes it.
public enum PreviewLayout: Sendable {
    case device
    case sizeThatFits
    case fixed(width: CGFloat, height: CGFloat)
    case fixed3D(width: CGFloat, height: CGFloat, depth: CGFloat)
}

/// What a `#Preview` expansion declares on iOS: a type Xcode finds a preview through. Android doesn't look for them.
public protocol PreviewRegistry {
    static var fileID: String { get }
    static var line: Int { get }
    static var column: Int { get }
    @MainActor static func makePreview() throws -> Preview
    /// The registry's preview, from before `makePreview()`. Nothing reads it.
    @available(*, deprecated, message: "Never called: implement makePreview() instead")
    static var preview: Preview { get }
}

extension PreviewRegistry {
    /// An empty preview: `makePreview()` is what a registry implements.
    public static var preview: Preview { Preview() }
}

/// Thrown by a `PreviewRegistry` that has no preview to make.
public struct PreviewUnavailable: Error {
    public init() {}
}

/// Builds a preview's body: one value, or the first of several.
@resultBuilder
public struct PreviewBodyBuilder<Content>: Sendable {
    public static func buildBlock(_ content: Content) -> Content { content }
    public static func buildBlock(_ contents: Content...) -> Content { contents[0] }
    public static func buildOptional(_ content: Content?) -> Content { content! }
    public static func buildEither(first content: Content) -> Content { content }
    public static func buildEither(second content: Content) -> Content { content }
    public static func buildLimitedAvailability(_ content: Content) -> Content { content }
}

/// Builds the body of a `#Preview` of a view or view controller. The macro expands to nothing on Android, so the
/// body is only type-checked, never run.
@resultBuilder
public struct PreviewMacroBodyBuilder<Content>: Sendable {
    public static func buildBlock(_ content: Content) -> Content { content }
    public static func buildBlock(_ contents: Content...) -> Content { contents[0] }
    public static func buildOptional(_ content: Content?) -> Content { content! }
    public static func buildEither(first content: Content) -> Content { content }
    public static func buildEither(second content: Content) -> Content { content }
    public static func buildLimitedAvailability(_ content: Content) -> Content { content }
}

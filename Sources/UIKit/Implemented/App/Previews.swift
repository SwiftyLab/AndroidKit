// `#Preview` of a view or a view controller, which iOS's UIKit declares. Android has no canvas, so a preview expands
// to nothing; its body is type-checked but never compiled into the app, so it never runs. SwiftUI adds the forms for
// its views, and WidgetKit those for widgets.
import DeveloperToolsSupport

/// A preview of a view for Xcode's canvas, optionally named and with traits such as `.sizeThatFitsLayout`.
@freestanding(declaration)
public macro Preview(_ name: String? = nil, traits: PreviewTrait<Preview.ViewTraits>...,
                     @PreviewMacroBodyBuilder<UIView> body: @escaping @MainActor () -> UIView) =
    #externalMacro(module: "DeveloperToolsSupportMacros", type: "PreviewMacro")

/// A preview of a view controller for Xcode's canvas.
@freestanding(declaration)
public macro Preview(_ name: String? = nil, traits: PreviewTrait<Preview.ViewTraits>...,
                     @PreviewMacroBodyBuilder<UIViewController> body: @escaping @MainActor () -> UIViewController) =
    #externalMacro(module: "DeveloperToolsSupportMacros", type: "PreviewMacro")

/// A preview of a view for each of `arguments`.
@freestanding(declaration)
public macro Preview<T>(_ name: String? = nil, traits: PreviewTrait<Preview.ViewTraits>..., arguments: [T],
                        @PreviewBodyBuilder<UIView> body: @escaping @MainActor (T) -> UIView) =
    #externalMacro(module: "DeveloperToolsSupportMacros", type: "PreviewMacro")

/// A preview of a view controller for each of `arguments`.
@freestanding(declaration)
public macro Preview<T>(_ name: String? = nil, traits: PreviewTrait<Preview.ViewTraits>..., arguments: [T],
                        @PreviewBodyBuilder<UIViewController> body: @escaping @MainActor (T) -> UIViewController) =
    #externalMacro(module: "DeveloperToolsSupportMacros", type: "PreviewMacro")

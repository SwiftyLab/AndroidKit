// What the styled controls and containers share: an erased style kept in the environment, one per kind of
// configuration, and the views a configuration hands its style.

/// A style with its type erased: makes the view for a configuration.
struct _AnyControlStyle<Configuration> {
    let makeBody: @MainActor (Configuration) -> any View
}

/// The environment slot of the style for one kind of configuration.
enum _ControlStyleKey<Configuration>: EnvironmentKey {
    static var defaultValue: _AnyControlStyle<Configuration>? { nil }
}

extension EnvironmentValues {
    /// The style views with this kind of configuration use, if one is set.
    func _controlStyle<Configuration>(for _: Configuration.Type) -> _AnyControlStyle<Configuration>? {
        self[_ControlStyleKey<Configuration>.self]
    }

    mutating func _setControlStyle<Configuration>(_ style: _AnyControlStyle<Configuration>?) {
        self[_ControlStyleKey<Configuration>.self] = style
    }
}

extension View {
    /// Sets the style views with this kind of configuration use inside. The public `…Style(_:)` modifiers call it.
    func _controlStyle<Configuration>(_ style: _AnyControlStyle<Configuration>) -> some View {
        modifier(_EnvironmentModifier { $0._setControlStyle(style) })
    }
}

/// The view `style` makes for `configuration`, or `fallback`'s when no style is set. The style's view gets the
/// environment with the style removed, so a style that shows the control again from its configuration gets the
/// default look and doesn't call itself.
struct _StyledBody<Configuration>: View {
    let configuration: Configuration
    let fallback: @MainActor (Configuration) -> any View
    @Environment(\.self) private var environment

    var body: some View {
        if let style = environment._controlStyle(for: Configuration.self) {
            AnyView(any: style.makeBody(configuration))
                .transformEnvironment(\.self) { $0._setControlStyle(Optional<_AnyControlStyle<Configuration>>.none) }
        } else {
            AnyView(any: fallback(configuration))
        }
    }
}

/// A part of a configuration: shows the view it was made from.
@MainActor protocol _ConfigurationPart: View, _PrimitiveView where Body == Never {
    var view: any View { get }
}

extension _ConfigurationPart {
    func _makeNode() -> ViewNode { _ConfigurationPartNode() }
}

/// Shows a configuration part's view, laid out as that view.
@MainActor final class _ConfigurationPartNode: TransparentNode {
    override func update(_ view: any View) {
        child = reconcile(child, with: (view as! any _ConfigurationPart).view)
    }
}

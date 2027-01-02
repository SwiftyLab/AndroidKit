// Widget bundles: several widgets offered by one extension. Android never shows them, so a bundle's `main()` makes
// each widget and returns, as `Widget.main()` does.

#if canImport(SwiftUI)
import SwiftUI

/// Several widgets an extension's `@main` type offers.
@preconcurrency @MainActor
public protocol WidgetBundle {
    associatedtype Body: Widget
    init()
    @WidgetBundleBuilder var body: Body { get }
}

extension WidgetBundle {
    /// The entry point of a widget extension with a bundle: makes the widgets and returns.
    public static func main() {
        for widget in _WidgetGroup.widgets(in: Self().body) { _ = widget }
    }
}

/// A configuration with nothing in it.
@frozen public struct EmptyWidgetConfiguration: WidgetConfiguration {
    public typealias Body = Never
    public init() {}
    public var body: Never { fatalError("EmptyWidgetConfiguration has no body") }
}

/// Marks widgets that are only offered on some systems.
public protocol _LimitedAvailabilityWidgetMarker {}

/// The widgets a bundle builder collected.
public struct _WidgetGroup: Widget, _LimitedAvailabilityWidgetMarker {
    let widgets: [any Widget]

    public init() { widgets = [] }
    init(_ widgets: [any Widget]) { self.widgets = widgets }

    public var body: EmptyWidgetConfiguration { EmptyWidgetConfiguration() }

    static func widgets(in widget: any Widget) -> [any Widget] {
        if let group = widget as? _WidgetGroup { return group.widgets.flatMap { widgets(in: $0) } }
        return [widget]
    }
}

@resultBuilder
public struct WidgetBundleBuilder {
    public static func buildExpression<Content: Widget>(_ content: Content) -> Content { content }
    public static func buildBlock() -> some Widget { _WidgetGroup() }
    public static func buildBlock<Content: Widget>(_ content: Content) -> some Widget { _WidgetGroup([content]) }
    public static func buildBlock<each C: Widget>(_ c: repeat each C) -> some Widget {
        var widgets: [any Widget] = []
        for widget in repeat each c { widgets.append(widget) }
        return _WidgetGroup(widgets)
    }
    public static func buildOptional(_ widget: (any Widget & _LimitedAvailabilityWidgetMarker)?) -> some Widget {
        _WidgetGroup(widget.map { [$0] } ?? [])
    }
    public static func buildLimitedAvailability(_ widget: some Widget) -> any Widget & _LimitedAvailabilityWidgetMarker {
        _WidgetGroup([widget])
    }
}

extension View {
    /// The background style a widget draws behind its content. On Android the view keeps its own background.
    public func containerBackground<S: ShapeStyle>(_ style: S, for container: ContainerBackgroundPlacement) -> some View { self }
}
#endif

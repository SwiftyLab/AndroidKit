// `#Preview` of a widget, with the timeline entries it shows or the provider that gives them. Android has no canvas
// (nor WidgetKit widgets), so a preview expands to nothing: its arguments are type-checked, and nothing in it runs.

/// Builds a widget preview's timeline from the entries listed in it.
@resultBuilder
public struct PreviewTimelineBuilder {
    /// An empty timeline, which a widget preview can't have: list at least one entry.
    @available(*, unavailable, message: "A widget preview's timeline needs at least one entry")
    public static func buildBlock() -> [any TimelineEntry] { [] }
    public static func buildExpression(_ entry: some TimelineEntry) -> [any TimelineEntry] { [entry] }
    public static func buildPartialBlock(first: [any TimelineEntry]) -> [any TimelineEntry] { first }
    public static func buildPartialBlock(accumulated: [any TimelineEntry], next: [any TimelineEntry]) -> [any TimelineEntry] {
        accumulated + next
    }
    public static func buildArray(_ components: [[any TimelineEntry]]) -> [any TimelineEntry] { components.flatMap { $0 } }
}

#if canImport(SwiftUI)
import SwiftUI

/// A preview of a widget in a family (`.systemSmall`, `.accessoryCircular`, …), showing the timeline's entries.
@freestanding(declaration)
public macro Preview<W: Widget>(
    _ name: String? = nil, as family: WidgetFamily, widget: @escaping () -> W,
    @PreviewTimelineBuilder timeline: @escaping @MainActor () async -> [any TimelineEntry]
) = #externalMacro(module: "DeveloperToolsSupportMacros", type: "PreviewMacro")

/// A preview of a widget in a family, showing the entries a timeline provider gives.
@freestanding(declaration)
public macro Preview<W: Widget, Provider: TimelineProvider>(
    _ name: String? = nil, as family: WidgetFamily, widget: @escaping () -> W,
    timelineProvider: @escaping () -> Provider
) = #externalMacro(module: "DeveloperToolsSupportMacros", type: "PreviewMacro")

/// A preview of an intent-configured widget in a family, with the intent it's configured with.
@freestanding(declaration)
public macro Preview<W: Widget, Provider: IntentTimelineProvider>(
    _ name: String? = nil, as family: WidgetFamily, using intent: Provider.Intent, widget: @escaping () -> W,
    timelineProvider: @escaping () -> Provider
) = #externalMacro(module: "DeveloperToolsSupportMacros", type: "PreviewMacro")
#endif

// Widgets the user configures with an App Intent (`WidgetConfigurationIntent`): the provider gets the intent the
// user set up with each request. As with `IntentTimelineProvider`, Android never asks a provider: the app can call
// one itself, with an intent it makes, to fill an Android app widget.
import AppIntents

#if canImport(SwiftUI)
import SwiftUI

/// Gives a widget configured with an App Intent its entries.
public protocol AppIntentTimelineProvider {
    associatedtype Entry: TimelineEntry
    associatedtype Intent: WidgetConfigurationIntent
    typealias Context = TimelineProviderContext

    /// Ready-made configurations offered where the user can't edit one.
    func recommendations() -> [AppIntentRecommendation<Intent>]
    func placeholder(in context: Context) -> Entry
    func snapshot(for configuration: Intent, in context: Context) async -> Entry
    func timeline(for configuration: Intent, in context: Context) async -> Timeline<Entry>
    func relevance() async -> WidgetRelevance<Intent>
}

extension AppIntentTimelineProvider {
    /// No recommendations.
    public func recommendations() -> [AppIntentRecommendation<Intent>] { [] }

    /// No relevance.
    public func relevance() async -> WidgetRelevance<Intent> { WidgetRelevance([]) }
}

/// A configuration of an App Intent widget, with the description shown for it.
public struct AppIntentRecommendation<Intent> where Intent: WidgetConfigurationIntent {
    let intent: Intent
    let description: Text

    public init(intent: Intent, description: Text) {
        self.intent = intent
        self.description = description
    }

    public init(intent: Intent, description: LocalizedStringKey) {
        self.init(intent: intent, description: Text(description))
    }

    @_disfavoredOverload public init(intent: Intent, description: LocalizedStringResource) {
        self.init(intent: intent, description: Text(description))
    }

    @_disfavoredOverload public init(intent: Intent, description: some StringProtocol) {
        self.init(intent: intent, description: Text(description))
    }
}

/// A widget the user configures with an App Intent. Kept by type only, as `StaticConfiguration` is: Android never
/// shows it.
@preconcurrency @MainActor
public struct AppIntentConfiguration<Intent, Content>: WidgetConfiguration where Intent: WidgetConfigurationIntent, Content: View {
    public typealias Body = Never
    let kind: String
    let content: Any

    public init<Provider>(
        kind: String, intent: Intent.Type = Intent.self, provider: Provider,
        @ViewBuilder content: @escaping (Provider.Entry) -> Content
    ) where Intent == Provider.Intent, Provider: AppIntentTimelineProvider {
        self.kind = kind
        self.content = content
    }

    public var body: Never { fatalError("AppIntentConfiguration has no body") }
}

extension AppIntentConfiguration: @unchecked Sendable {}

extension WidgetRelevanceAttribute where Configuration: WidgetConfigurationIntent {
    /// A configuration of the widget, in a relevance group.
    public init(configuration: Configuration, group: WidgetRelevanceGroup) {
        self.init(storing: configuration, group: group)
    }
}

extension WidgetInfo {
    /// The App Intent the user configured the widget with. Nil on Android: no widgets are installed through
    /// WidgetKit (see `WidgetCenter`).
    public func widgetConfigurationIntent<Intent>(of intentType: Intent.Type = Intent.self) -> Intent?
    where Intent: WidgetConfigurationIntent {
        nil
    }
}

extension ControlInfo {
    /// The App Intent the user configured the control with. Nil on Android, which installs no controls (see
    /// `ControlCenter`).
    public func configurationIntent<Intent>(of intentType: Intent.Type = Intent.self) -> Intent?
    where Intent: ControlConfigurationIntent {
        nil
    }
}

/// A preview of an App Intent widget in a family, with the intent it's configured with.
@freestanding(declaration)
public macro Preview<W: Widget, Provider: AppIntentTimelineProvider>(
    _ name: String? = nil, as family: WidgetFamily, using intent: Provider.Intent, widget: @escaping () -> W,
    timelineProvider: @escaping () -> Provider
) = #externalMacro(module: "DeveloperToolsSupportMacros", type: "PreviewMacro")

/// The previews `#Preview` makes of widgets. Android has no canvas: they're kept by type only.
extension Preview {
    public init(
        _ name: String? = nil, as family: WidgetFamily, widget: @escaping () -> some Widget,
        @PreviewTimelineBuilder timeline: @escaping @MainActor () async -> [any TimelineEntry]
    ) {
        self.init()
    }

    public init(
        _ name: String? = nil, as family: WidgetFamily, widget: @escaping () -> some Widget,
        timelineProvider: @escaping () -> some TimelineProvider
    ) {
        self.init()
    }

    public init<Provider>(
        _ name: String? = nil, as family: WidgetFamily, using intent: Provider.Intent, widget: @escaping () -> some Widget,
        timelineProvider: @escaping () -> Provider
    ) where Provider: IntentTimelineProvider {
        self.init()
    }

    public init<Provider>(
        _ name: String? = nil, as family: WidgetFamily, using intent: Provider.Intent, widget: @escaping () -> some Widget,
        timelineProvider: @escaping () -> Provider
    ) where Provider: AppIntentTimelineProvider {
        self.init()
    }
}
#endif

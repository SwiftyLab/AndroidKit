// Widgets the user configures with a SiriKit intent (`INIntent`): the provider gets the intent the user set up with
// each request. Android never asks a provider, as for `TimelineProvider`: the app can call one itself, with an intent
// it makes, to fill an Android app widget.
import Intents

#if canImport(SwiftUI)
import SwiftUI

/// Gives a widget configured with an intent its entries.
public protocol IntentTimelineProvider {
    associatedtype Entry: TimelineEntry
    associatedtype Intent: INIntent
    typealias Context = TimelineProviderContext

    /// Ready-made configurations offered where the user can't edit one.
    func recommendations() -> [IntentRecommendation<Intent>]
    func placeholder(in context: Context) -> Entry
    @preconcurrency func getSnapshot(for configuration: Intent, in context: Context, completion: @escaping @Sendable (Entry) -> Void)
    @preconcurrency func getTimeline(for configuration: Intent, in context: Context, completion: @escaping @Sendable (Timeline<Entry>) -> Void)
    func relevance() async -> WidgetRelevance<Intent>
}

extension IntentTimelineProvider {
    /// No recommendations.
    public func recommendations() -> [IntentRecommendation<Intent>] { [] }
}

extension IntentTimelineProvider {
    /// No relevance.
    public func relevance() async -> WidgetRelevance<Intent> { WidgetRelevance([]) }
}

/// A configuration of an intent widget, with the description shown for it.
public struct IntentRecommendation<T> where T: INIntent {
    let intent: T
    let description: Text

    public init(intent: T, description: Text) {
        self.intent = intent
        self.description = description
    }

    public init(intent: T, description: LocalizedStringKey) {
        self.init(intent: intent, description: Text(description))
    }

    @_disfavoredOverload public init(intent: T, description: LocalizedStringResource) {
        self.init(intent: intent, description: Text(description))
    }

    @_disfavoredOverload public init<S>(intent: T, description: S) where S: StringProtocol {
        self.init(intent: intent, description: Text(description))
    }
}

/// A widget the user configures with an intent. Kept by type only, as `StaticConfiguration` is: Android never shows
/// it.
@preconcurrency @MainActor
public struct IntentConfiguration<Intent, Content>: WidgetConfiguration where Intent: INIntent, Content: View {
    public typealias Body = Never
    let kind: String
    let content: Any

    public init<Provider>(
        kind: String, intent: Intent.Type, provider: Provider, @ViewBuilder content: @escaping (Provider.Entry) -> Content
    ) where Intent == Provider.Intent, Provider: IntentTimelineProvider {
        self.kind = kind
        self.content = content
    }

    public var body: Never { fatalError("IntentConfiguration has no body") }
}

extension IntentConfiguration: @unchecked Sendable {}
#endif

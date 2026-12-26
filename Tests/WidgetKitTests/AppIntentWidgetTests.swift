// Widgets configured with an App Intent, as apps declare them; the app calls the provider itself on Android.

import AppIntents
import Foundation
import Testing
import WidgetKit
@testable import SwiftUI

struct TownIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Town"
    var town = "Lisbon"
    init() {}
    init(town: String) { self.town = town }
}

struct TownEntry: TimelineEntry {
    let date: Date
    let town: String
}

struct TownProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> TownEntry { TownEntry(date: .now, town: "-") }
    func snapshot(for configuration: TownIntent, in context: Context) async -> TownEntry {
        TownEntry(date: .now, town: configuration.town)
    }
    func timeline(for configuration: TownIntent, in context: Context) async -> Timeline<TownEntry> {
        Timeline(entries: [TownEntry(date: .now, town: configuration.town)], policy: .never)
    }
}

struct TownProviderWithChoices: AppIntentTimelineProvider {
    func recommendations() -> [AppIntentRecommendation<TownIntent>] {
        [AppIntentRecommendation(intent: TownIntent(town: "Porto"), description: "Porto")]
    }
    func placeholder(in context: Context) -> TownEntry { TownEntry(date: .now, town: "-") }
    func snapshot(for configuration: TownIntent, in context: Context) async -> TownEntry { placeholder(in: context) }
    func timeline(for configuration: TownIntent, in context: Context) async -> Timeline<TownEntry> {
        Timeline(entries: [], policy: .atEnd)
    }
}

struct TownWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "town", intent: TownIntent.self, provider: TownProvider()) { entry in
            Text(entry.town)
        }
        .configurationDisplayName("Town")
        .supportedFamilies([.systemSmall])
    }
}

@MainActor @Suite struct AppIntentWidgetTests {
    @Test func providersAnswerForTheIntentTheyAreGiven() async throws {
        _ = TownWidget().body
        #expect(TownProvider().recommendations().isEmpty)
        #expect(TownProviderWithChoices().recommendations().count == 1)
        let timeline = await TownProvider().timeline(for: TownIntent(town: "Faro"), in: TimelineProviderContext())
        #expect(timeline.entries.map(\.town) == ["Faro"])
        _ = WidgetRelevanceAttribute(configuration: TownIntent(), group: .automatic)
    }
}

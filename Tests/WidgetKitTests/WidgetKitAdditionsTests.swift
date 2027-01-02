// lint-allow: description: WidgetKit's values describe themselves in the form iOS prints.
// Intent-configured widgets, relevance, controls, push handlers and the widget environment, as apps write them.

import Foundation
import Intents
import Testing
@testable import WidgetKit
@testable import SwiftUI

final class CityIntent: INIntent, @unchecked Sendable {
    var city = "Lisbon"
}

struct WeatherEntry: TimelineEntry {
    let date: Date
    let city: String
}

struct WeatherProvider: IntentTimelineProvider {
    func placeholder(in context: Context) -> WeatherEntry { WeatherEntry(date: .distantPast, city: "—") }

    func getSnapshot(for configuration: CityIntent, in context: Context, completion: @escaping @Sendable (WeatherEntry) -> Void) {
        completion(WeatherEntry(date: Date(timeIntervalSince1970: 0), city: configuration.city))
    }

    func getTimeline(for configuration: CityIntent, in context: Context, completion: @escaping @Sendable (Timeline<WeatherEntry>) -> Void) {
        let entries = (0..<3).map { WeatherEntry(date: Date(timeIntervalSince1970: Double($0) * 3600), city: configuration.city) }
        completion(Timeline(entries: entries, policy: .after(Date(timeIntervalSince1970: 3 * 3600))))
    }

    func recommendations() -> [IntentRecommendation<CityIntent>] {
        [IntentRecommendation(intent: CityIntent(), description: "Lisbon")]
    }

    func relevance() async -> WidgetRelevance<CityIntent> {
        WidgetRelevance([WidgetRelevanceAttribute(configuration: CityIntent(), group: .named("weather"))])
    }
}

struct WeatherWidget: Widget {
    var body: some WidgetConfiguration {
        IntentConfiguration(kind: "weather", intent: CityIntent.self, provider: WeatherProvider()) { entry in
            VStack {
                Text(entry.city).widgetAccentable()
                AccessoryWidgetBackground()
            }
            .widgetLabel("Weather")
            .widgetCurvesContent()
            .controlWidgetStatus("Sunny")
        }
        .supportedFamilies([.systemSmall, .accessoryCircular])
        .containerBackgroundRemovable()
        .promptsForUserConfiguration()
        .supportedMountingStyles([.elevated])
        .supplementalActivityFamilies([.small])
        .onBackgroundURLSessionEvents { _, done in done() }
    }
}

struct Toggle1Value: ControlValueProvider {
    var previewValue: Bool { false }
    func currentValue() async throws -> Bool { true }
}

struct PushHandler: WidgetPushHandler, ControlPushHandler {
    func pushTokenDidChange(_ pushInfo: WidgetPushInfo, widgets: [WidgetInfo]) {}
    func pushTokensDidChange(controls: [ControlInfo]) {}
}

#Preview(as: .systemSmall, using: CityIntent()) {
    WeatherWidget()
} timelineProvider: {
    WeatherProvider()
}

@Suite struct WidgetKitAdditionsTests {
    @Test func intentProviderGivesEntriesForTheIntent() async {
        let provider = WeatherProvider()
        let intent = CityIntent()
        intent.city = "Porto"
        let timeline = await withCheckedContinuation { continuation in
            provider.getTimeline(for: intent, in: TimelineProviderContext(family: .systemMedium)) { continuation.resume(returning: $0) }
        }
        #expect(timeline.entries.map(\.city) == ["Porto", "Porto", "Porto"])
        #expect(timeline.policy == .after(Date(timeIntervalSince1970: 3 * 3600)))
        #expect(provider.recommendations().count == 1)
        let relevance = await provider.relevance()
        #expect(relevance.attributes.first?.group.kind == .named("weather"))
    }

    @Test func providersHaveNoRelevanceByDefault() async {
        #expect(await SampleProvider().relevance().attributes.isEmpty)
        let attribute = WidgetRelevanceAttribute<Void>(group: .ungrouped)
        #expect(attribute.group.kind == .ungrouped)
        #expect(WidgetRelevanceGroup.automatic.kind == .automatic)
    }

    @Test @MainActor func intentWidgetsBuild() {
        WeatherWidget.main()
    }

    @Test func controlsAndPushHaveNothingInstalled() async throws {
        ControlCenter.shared.reloadAllControls()
        ControlCenter.shared.reloadControls(ofKind: "toggle")
        #expect(try await ControlCenter.shared.currentControls().isEmpty)
        #expect(await WidgetCenter.shared.currentPushInfo == nil)
        #expect(try await Toggle1Value().currentValue())
        let a = ControlInfo(kind: "lamp"), b = ControlInfo(kind: "lamp")
        #expect(a == b && a.id == "lamp" && Set([a, b]).count == 1)
        _ = PushHandler()
    }

    @Test func widgetInfoIsHashable() {
        let intent = CityIntent()
        let a = WidgetInfo(configuration: intent, family: .systemSmall, kind: "weather")
        let b = WidgetInfo(configuration: intent, family: .systemSmall, kind: "weather")
        let c = WidgetInfo(configuration: CityIntent(), family: .systemSmall, kind: "weather")
        #expect(a == b && a != c)
        #expect(Set([a, b, c]).count == 2)
        #expect(a.id == a)
        #expect(a.debugDescription == "WidgetInfo(kind: weather, family: systemSmall, configuration: CityIntent)")
    }

    @Test func valuesNameThemselves() throws {
        #expect(WidgetRenderingMode.vibrant.description == "vibrant")
        #expect(WidgetRenderingMode.fullColor != .accented)
        #expect(Set<WidgetLocation>([.homeScreen, .lockScreen, .homeScreen]).count == 2)
        #expect(WidgetAccentedRenderingMode.desaturated != .accented)
        #expect(LevelOfDetail.simplified != .default)
        #expect(ActivityFamily(rawValue: 0) == .small && ActivityFamily.medium.rawValue == 1 && ActivityFamily(rawValue: 7) == nil)
        #expect(ActivityFamily.medium.description == "medium")
        let data = try JSONEncoder().encode([ActivityFamily.small, .medium])
        #expect(try JSONDecoder().decode([ActivityFamily].self, from: data) == [.small, .medium])
        #expect(ActivityPreviewViewKind.DynamicIslandPreviewViewState.compact == .compact)
        #expect(WidgetCenter.UserInfoKey.activityID != WidgetCenter.UserInfoKey.kind)
        #expect(!NSUserActivityTypeLiveActivity.isEmpty)
        let relevance = TimelineEntryRelevance(score: 0.5, duration: 60)
        let encoded = try JSONEncoder().encode(relevance)
        #expect(try JSONDecoder().decode(TimelineEntryRelevance.self, from: encoded) == relevance)
        #expect(Set([relevance, TimelineEntryRelevance(score: 0.5, duration: 60)]).count == 1)
    }

    @Test func environmentHasAppDefaults() {
        var environment = EnvironmentValues()
        #expect(environment.widgetRenderingMode == .fullColor)
        #expect(!environment.showsWidgetLabel)
        #expect(environment.levelOfDetail == .default)
        #expect(environment.activityFamily == .medium)
        #expect(environment.supportedActivityFamilies == [.medium])
        #expect(!environment.isActivityFullscreen && !environment.isActivityUpdateReduced)
        #expect(!environment.isDynamicIslandLimitedInWidth)
        #expect(environment.widgetContentMargins == EdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 16))
        environment.widgetRenderingMode = .accented
        environment.levelOfDetail = .simplified
        environment.activityFamily = .small
        #expect(environment.widgetRenderingMode == .accented && environment.levelOfDetail == .simplified)
        #expect(environment.activityFamily == .small)
        let variants = TimelineProviderContext().environmentVariants
        #expect(variants.widgetRenderingMode == nil)
        #expect(variants[\.levelOfDetail] == nil)
    }
}

// lint-allow: description: a widget configuration's description is a Text, not a string.
import AppIntents
import Foundation
import Intents
import Testing
@testable import WidgetKit
@testable import SwiftUI

private struct DefaultCityProvider: IntentTimelineProvider {
    func placeholder(in context: Context) -> WeatherEntry { WeatherProvider().placeholder(in: context) }
    func getSnapshot(for configuration: CityIntent, in context: Context, completion: @escaping @Sendable (WeatherEntry) -> Void) {
        WeatherProvider().getSnapshot(for: configuration, in: context, completion: completion)
    }
    func getTimeline(for configuration: CityIntent, in context: Context, completion: @escaping @Sendable (Timeline<WeatherEntry>) -> Void) {
        WeatherProvider().getTimeline(for: configuration, in: context, completion: completion)
    }
}

private struct NewsBundle: WidgetBundle {
    var body: some Widget {
        HeadlineWidget()
        DateWidget()
    }
}

@MainActor @Suite struct WidgetJourneyTests {
    @Test func recommendationsFeedTheTimelineAndWidgetEnvironment() async {
        let city = CityIntent()
        let legacy = IntentRecommendation(intent: city, description: String("City"))
        let modern = AppIntentRecommendation(intent: TownIntent(town: city.city), description: String("Town"))
        let provider = TownProvider()
        let entry = await provider.snapshot(for: modern.intent, in: TimelineProviderContext(family: .systemSmall))
        #expect(entry.town == legacy.intent.city && entry.relevance == nil)
        #expect(DefaultCityProvider().recommendations().isEmpty)
        let weather = await DefaultCityProvider().relevance()
        let town = await provider.relevance()
        #expect(weather.attributes.isEmpty && town.attributes.isEmpty)
        WidgetCenter.shared.invalidateConfigurationRecommendations()
        WidgetCenter.shared.invalidateRelevance(ofKind: "town")

        var environment = EnvironmentValues()
        environment.widgetFamily = .systemSmall
        environment.showsWidgetLabel = false
        environment.supportedActivityFamilies = [.small, .medium]
        environment.isActivityUpdateReduced = true
        #expect(environment.widgetFamily == .systemSmall)
        #expect(!environment.showsWidgetLabel && environment.isActivityUpdateReduced)
        #expect(environment.supportedActivityFamilies.count == 2)
        #expect(Set([WidgetMountingStyle.elevated, .recessed, .elevated]).count == 2)
        #expect(Set([WidgetAccentedRenderingMode.accented, .fullColor, .accented]).count == 2)
    }

    @Test func bundleMaintainsOrderAndDecoratorsKeepTheOriginalView() {
        NewsBundle.main()
        let widgets = _WidgetGroup.widgets(in: NewsBundle().body)
        #expect(widgets.count == 2 && widgets.first is HeadlineWidget && widgets.last is DateWidget)
        let optional = WidgetBundleBuilder.buildLimitedAvailability(HeadlineWidget())
        let group = WidgetBundleBuilder.buildOptional(optional)
        #expect(_WidgetGroup.widgets(in: group).first is HeadlineWidget)
        #expect(_WidgetGroup.widgets(in: WidgetBundleBuilder.buildBlock()).isEmpty)
        #expect(_WidgetGroup.widgets(in: WidgetBundleBuilder.buildBlock(DateWidget())).count == 1)
        let resource: LocalizedStringResource = "City"
        let key: LocalizedStringKey = "City"
        let configuration = EmptyWidgetConfiguration()
            .configurationDisplayName(Text("City")).configurationDisplayName(resource).configurationDisplayName(String("City"))
            .description(Text("Weather")).description(resource).description(String("Weather"))
            .pushHandler(PushHandler.self)
            .onBackgroundURLSessionEvents(matching: "weather") { _, _ in Issue.record("Unexpected callback") }
        #expect(configuration is EmptyWidgetConfiguration)
        let label = Text("Town")
            .widgetURL(URL(string: "https://example.org/town")).widgetAccentable().widgetCurvesContent()
            .widgetLabel { Text("Town") }.widgetLabel(resource).widgetLabel(key).widgetLabel(String("Town"))
            .activityBackgroundTint(.blue).activitySystemActionForegroundColor(.white)
            .controlWidgetActionHint(Text("Update")).controlWidgetActionHint(key)
            .controlWidgetActionHint(resource).controlWidgetActionHint(String("Update"))
            .controlWidgetStatus(Text("Ready")).controlWidgetStatus(key)
            .controlWidgetStatus(resource).controlWidgetStatus(String("Ready"))
        #expect(label is Text)
        let view = label.containerBackground(Color.blue, for: .widget)
            .containerBackground(for: .widget) { AccessoryWidgetBackground().body }
        #expect(view is Text)
        #expect(Image(systemName: "star").widgetAccentedRenderingMode(.accented) is Image)
    }
}

private struct TownControlIntent: ControlConfigurationIntent {
    static let title: LocalizedStringResource = "Town control"
    init() {}
}

extension WidgetJourneyTests {
    @Test func localizedRecommendationsAreSeparateFromInstalledConfiguration() {
        let title: LocalizedStringResource = "Town"
        let city = CityIntent()
        let legacy = IntentRecommendation(intent: city, description: title)
        let modern = AppIntentRecommendation(intent: TownIntent(town: city.city), description: title)
        #expect(legacy.description == Text(title) && modern.description == legacy.description)
        let widget = WidgetInfo(configuration: legacy.intent, family: .systemSmall, kind: "weather")
        #expect(widget.configuration === city)
        #expect(widget.widgetConfigurationIntent(of: TownIntent.self) == nil)
        let control = ControlInfo(kind: "town")
        #expect(control.configurationIntent(of: TownControlIntent.self) == nil)
        let key: LocalizedStringKey = "Town"
        let configuration = EmptyWidgetConfiguration().configurationDisplayName(key)
        #expect(configuration is EmptyWidgetConfiguration)
    }

    @Test func activityPreviewsHaveDistinctStatesAndATranslucentBackground() throws {
        typealias State = ActivityPreviewViewKind.DynamicIslandPreviewViewState
        let states: Set<State> = [.compact, .expanded, .minimal, .compact]
        #expect(states.count == 3)
        let background = AccessoryWidgetBackground()
        let color = try #require(background.body as? Color)
        var environment = EnvironmentValues()
        for scheme in [ColorScheme.light, .dark] {
            environment.colorScheme = scheme
            var expected = Color.gray.resolve(in: environment)
            expected.opacity = 0.25
            #expect(color.resolve(in: environment) == expected)
        }
    }
}

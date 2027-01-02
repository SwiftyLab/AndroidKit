import Foundation
import SwiftUI
import Testing
import WidgetKit

@MainActor @Suite struct WidgetPreviewObserverJourneyTests {
    @Test func declaringPreviewVariantsLeavesWidgetAndProviderFactoriesLazy() async {
        var evaluated: [String] = []
        let city = CityIntent()
        city.city = "Seville"
        let town = TownIntent(town: "Bergen")
        let previews: [Preview] = [
            Preview("Headlines", as: .systemSmall, widget: {
                evaluated.append("headlines")
                return HeadlineWidget()
            }, timeline: {
                SampleEntry(date: .distantPast, headline: "Morning")
                SampleEntry(date: .distantFuture, headline: "Evening")
            }),
            Preview("News", as: .systemMedium, widget: { HeadlineWidget() }, timelineProvider: {
                evaluated.append("news")
                return SampleProvider()
            }),
            Preview("Weather", as: .systemSmall, using: city, widget: { WeatherWidget() }, timelineProvider: {
                evaluated.append("weather")
                return WeatherProvider()
            }),
            Preview("Town", as: .systemSmall, using: town, widget: { TownWidget() }, timelineProvider: {
                evaluated.append("town")
                return TownProvider()
            })
        ]
        #expect(previews.count == 4)
        #expect(evaluated.isEmpty)
        let entry = await TownProvider().snapshot(for: town, in: TimelineProviderContext(family: .systemSmall))
        #expect(entry.town == "Bergen")
    }
}

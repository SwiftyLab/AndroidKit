// Widget previews in a file that imports only WidgetKit (the widget is declared elsewhere): a timeline of entries,
// listed or built in a loop, or a timeline provider, in every widget family. They compile and never run.
import Testing
import WidgetKit

/// Counts preview timelines that were built. Previews expand to nothing, so it stays 0.
nonisolated(unsafe) private var widgetPreviewTimelinesBuilt = 0

private enum Samples {
    static var title: String { "Headline" }
    static func entry(_ offset: TimeInterval) -> SampleEntry {
        widgetPreviewTimelinesBuilt += 1
        return SampleEntry(date: Date(timeIntervalSince1970: offset), headline: "Soon")
    }
}

#Preview(as: .systemSmall) {
    HeadlineWidget()
} timeline: {
    Samples.entry(0)
}

#Preview(Samples.title, as: .systemMedium) {
    HeadlineWidget()
} timeline: {
    Samples.entry(0)
    // Several entries, one after another.
    Samples.entry(60)
    Samples.entry(120)
}

#Preview("Large", as: .systemLarge) {
    HeadlineWidget()
} timeline: {
    for offset in [0.0, 60, 120] {
        Samples.entry(offset)
    }
}

#Preview("Circular", as: .accessoryCircular) {
    HeadlineWidget()
} timeline: {
    SampleEntry(date: .distantPast, headline: nil)
}

#Preview(as: .accessoryRectangular) {
    HeadlineWidget()
} timeline: {
    // A loop that lists no entries: an empty `timeline: {}` is an error, as on iOS.
    for offset in [TimeInterval]() {
        Samples.entry(offset)
    }
}

#Preview("Provider", as: .accessoryInline) {
    HeadlineWidget()
} timelineProvider: {
    SampleProvider()
}

@Suite struct WidgetPreviewTests {
    @Test func previewTimelinesAreNeverBuilt() {
        #expect(widgetPreviewTimelinesBuilt == 0)
    }

    @Test func timelineBuilderCollectsEntries() {
        @PreviewTimelineBuilder func timeline() -> [any TimelineEntry] {
            SampleEntry(date: .distantPast, headline: nil)
            for offset in [1.0, 2] {
                SampleEntry(date: Date(timeIntervalSince1970: offset), headline: "Soon")
            }
        }
        #expect(timeline().map(\.date) == [.distantPast, Date(timeIntervalSince1970: 1), Date(timeIntervalSince1970: 2)])
    }
}

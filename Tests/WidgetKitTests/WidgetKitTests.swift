// lint-allow: description: WidgetFamily's description is its case name, as on iOS.
// WidgetKit on Android: timeline providers and entries as apps write them, and reloads that do nothing.

import Foundation
import Testing
import WidgetKit

struct SampleEntry: TimelineEntry {
    let date: Date
    let headline: String?

    var relevance: TimelineEntryRelevance? {
        guard headline != nil else { return nil }
        return .init(score: 1, duration: 3600)
    }
}

struct SampleProvider: TimelineProvider {
    func placeholder(in context: Self.Context) -> SampleEntry {
        SampleEntry(date: Date(timeIntervalSince1970: 0), headline: nil)
    }

    func getSnapshot(in context: Self.Context, completion: @escaping (SampleEntry) -> Void) {
        completion(SampleEntry(date: Date(timeIntervalSince1970: 0), headline: "Now"))
    }

    func getTimeline(in context: Self.Context, completion: @escaping (Timeline<SampleEntry>) -> Void) {
        let entries = [SampleEntry(date: Date(timeIntervalSince1970: 0), headline: "Soon")]
        completion(Timeline(entries: entries, policy: context.isPreview ? .never : .atEnd))
    }
}

extension WidgetFamily {
    var sizeName: String {
        switch self {
        case .systemSmall: "small"
        case .systemMedium: "medium"
        case .systemLarge: "large"
        case .systemExtraLarge, .systemExtraLargePortrait: "extraLarge"
        case .accessoryCorner, .accessoryCircular, .accessoryRectangular, .accessoryInline: "accessory"
        }
    }
}

@Suite struct WidgetKitTests {
    @Test func providerGivesItsTimeline() {
        let provider = SampleProvider()
        let context = TimelineProviderContext(family: .systemMedium)
        #expect(provider.placeholder(in: context).relevance == nil)
        nonisolated(unsafe) var timeline: Timeline<SampleEntry>?
        provider.getTimeline(in: context) { timeline = $0 }
        #expect(timeline?.entries.first?.headline == "Soon")
        #expect(timeline?.policy == .atEnd)
        #expect(timeline?.entries.first?.relevance == TimelineEntryRelevance(score: 1, duration: 3600))
        provider.getTimeline(in: TimelineProviderContext(isPreview: true)) { timeline = $0 }
        #expect(timeline?.policy == .never)
        #expect(TimelineReloadPolicy.after(Date(timeIntervalSince1970: 5)) != .after(Date(timeIntervalSince1970: 6)))
    }

    @Test func reloadsDoNothingAndNoWidgetsAreConfigured() async throws {
        WidgetCenter.shared.reloadAllTimelines()
        WidgetCenter.shared.reloadTimelines(ofKind: "Sample")
        #expect(try await WidgetCenter.shared.currentConfigurations().isEmpty)
        let result = await withCheckedContinuation { continuation in
            WidgetCenter.shared.getCurrentConfigurations { continuation.resume(returning: $0) }
        }
        #expect((try? result.get())?.isEmpty == true)
    }

    @Test func familiesNameThemselves() {
        #expect(WidgetFamily.systemSmall.sizeName == "small")
        #expect(WidgetFamily.accessoryInline.description == "accessoryInline")
        #expect(WidgetFamily(rawValue: 2) == .systemLarge)
    }
}

// Widgets declared with SwiftUI, as an extension's `@main` type does: they compile, and `main()` only makes them.

import Testing
import WidgetKit
@testable import SwiftUI

struct HeadlineView: View {
    let entry: SampleEntry
    @Environment(\.widgetFamily) var family

    var body: some View {
        VStack {
            Text(entry.headline ?? "Nothing new")
            if family == .systemSmall { Text("small") }
        }
        .widgetURL(URL(string: "https://example.com/headline"))
        .containerBackground(for: .widget) { Color.white }
    }
}

struct HeadlineWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "headline", provider: SampleProvider()) { entry in
            HeadlineView(entry: entry)
        }
        .configurationDisplayName("Headline")
        .description("The latest headline.")
        .supportedFamilies([.systemSmall, .systemMedium])
        .contentMarginsDisabled()
    }
}

/// A widget whose content closure makes main-actor views itself: it's main-actor isolated, as on iOS, so this has no
/// isolation warnings in Swift 6 mode.
struct DateWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "date", provider: SampleProvider()) { entry in
            Text("\(entry.date)")
        }
    }
}

/// The configuration's names take what iOS's take: a `Text`, a key, a resource or any string, and the locations a
/// widget is disfavored in.
struct NamedWidget: Widget {
    let name: Substring = "Named"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "named", provider: SampleProvider()) { entry in
            Text("\(entry.date)")
        }
        .configurationDisplayName(Text("Named"))
        .configurationDisplayName(name)
        .description(LocalizedStringKey("A widget with a name."))
        .disfavoredLocations([.homeScreen], for: [.systemSmall])
    }
}

@Suite struct WidgetDeclarationTests {
    @Test @MainActor func widgetsBuildTheirConfiguration() {
        HeadlineWidget.main()
        DateWidget.main()
        NamedWidget.main()
        #expect(EnvironmentValues().widgetFamily == .systemSmall)
        #expect(EnvironmentValues().showsWidgetContainerBackground)
    }
}

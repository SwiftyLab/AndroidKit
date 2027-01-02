// Widget previews next to SwiftUI's own `#Preview`s, in a file that imports both, as widget extensions do: the
// widget forms don't clash with SwiftUI's view forms.
import SwiftUI
import WidgetKit

private struct HeadlineRow: View {
    var body: some View { Text("Headline") }
}

#Preview("Row") {
    HeadlineRow()
}

#Preview(String(describing: HeadlineWidget.self), as: .systemSmall) {
    HeadlineWidget()
} timeline: {
    SampleEntry(date: .now, headline: "Now")
    SampleEntry(date: .distantFuture, headline: nil)
}

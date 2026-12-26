// Previews in a file that imports only SwiftUI: SwiftUI views (with several views or `@Previewable` state in the
// body), UIKit views and view controllers, traits and the older `PreviewProvider`. They compile and never run
// (PreviewTests checks). It doesn't import Testing: with a plain `import SwiftUI`, Swift Testing's cross-import
// overlay for Apple's CoreGraphics is looked for and not found.
import SwiftUI

/// Counts preview bodies that ran. Previews expand to nothing, so it stays 0.
nonisolated(unsafe) var swiftUIPreviewBodiesRun = 0

private struct Chip: View {
    var label: String
    var body: some View { Text(label) }
}

#Preview {
    Chip(label: "One")
}

#Preview("Two chips") {
    Chip(label: "One")
    Chip(label: "Two")
}

#Preview("Stateful") {
    @Previewable @State var count = 0
    Button("Count \(count)") { count += 1 }
}

#Preview("Laid out", traits: .sizeThatFitsLayout, .landscapeRight) {
    VStack {
        Chip(label: "One")
    }
}

#Preview("Fixed", traits: .fixedLayout(width: 200, height: 80)) {
    Chip(label: "Fixed")
}

#Preview("Per label", arguments: ["A", "B"]) { label in
    Chip(label: label)
}

#Preview("UIKit view") {
    swiftUIPreviewBodiesRun += 1
    let label = UILabel()
    label.text = "UIKit"
    return label
}

#Preview("UIKit controller") {
    UIHostingController(rootView: Chip(label: "Hosted"))
}

private struct Highlighted: PreviewModifier {
    func body(content: Content, context: Void) -> some View {
        content
    }
}

#Preview("Modified", traits: .modifier(Highlighted())) {
    Chip(label: "Modified")
}

private struct ChipPreviews: PreviewProvider {
    static var previews: some View {
        Chip(label: "Old style")
            .previewLayout(.sizeThatFits)
            .previewDisplayName("Old")
    }
}

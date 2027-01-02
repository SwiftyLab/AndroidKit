import SwiftUI

/// A menu style that puts a caption over the default menu button.
private struct CaptionedMenuStyle: MenuStyle {
    func makeBody(configuration: Configuration) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Custom style").font(.caption).foregroundStyle(.secondary)
            Menu(configuration)
        }
    }
}

/// A custom menu style, control groups shown as a menu and as navigation buttons, and SwiftUI's date formats.
@available(iOS 18.0, *)
struct SwiftUIControlsMenuStyleDemo: View {
    @State private var picked = "Nothing yet"
    @State private var start = Date()

    var body: some View {
        Form {
            Section("Menus") {
                Menu("Sort by") {
                    Button("Name") { picked = "Name" }
                    Button("Date") { picked = "Date" }
                }
                .menuStyle(CaptionedMenuStyle())
                ControlGroup {
                    Button("Cut") { picked = "Cut" }
                    Button("Copy") { picked = "Copy" }
                    Button("Paste") { picked = "Paste" }
                } label: {
                    Label("Edit", systemImage: "pencil")
                }
                .controlGroupStyle(.menu)
                ControlGroup {
                    Button("Back", systemImage: "chevron.left") { picked = "Back" }
                    Button("Forward", systemImage: "chevron.right") { picked = "Forward" }
                }
                .controlGroupStyle(.navigation)
                LabeledContent("Picked", value: picked)
            }
            Section("Date formats") {
                TimelineView(.periodic(from: start, by: 0.1)) { context in
                    VStack(alignment: .leading) {
                        Text(context.date, format: .stopwatch(startingAt: start))
                        Text(context.date, format: .timer(countingDownIn: start..<start.addingTimeInterval(300)))
                        Text(context.date, format: .offset(to: start, allowedFields: [.minute, .second], sign: .always()))
                    }
                    .monospacedDigit()
                }
                Button("Restart") { start = Date() }
            }
        }
    }
}

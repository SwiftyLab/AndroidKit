import Foundation
import Testing
@testable import SwiftUI
@testable import UIKit

/// Records what a list's row actions did, for views that can't capture the test's locals.
@MainActor private final class RowLog {
    var entries: [String] = []
}

private struct Inbox: View {
    let log: RowLog
    @State var notes = ["Groceries", "Plumber", "Dentist"]

    var body: some View {
        List {
            ForEach(notes, id: \.self) { note in
                Text(note).deleteDisabled(note == "Dentist")
            }
            .onDelete { offsets in
                log.entries.append("delete \(offsets.map { notes[$0] })")
                notes.remove(atOffsets: offsets)
            }
        }
    }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct ListSwipeActionJourneyTests {
    private func color(_ a: UIColor?, is b: UIColor) -> Bool {
        let light = UITraitCollection(userInterfaceStyle: .light)
        guard let a = a?.resolvedColor(with: light) else { return false }
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        _ = a.getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        _ = b.resolvedColor(with: light).getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return abs(r1 - r2) < 0.01 && abs(g1 - g2) < 0.01 && abs(b1 - b2) < 0.01 && abs(a1 - a2) < 0.01
    }

    /// Swipes the row showing `text` by `distance` points (negative: toward the leading edge, revealing trailing actions).
    private func swipe(_ hosted: Hosted<some View>, _ text: String, by distance: CGFloat) async {
        guard let row = hosted.frame(of: text) else { Issue.record("no \(text) row: \(hosted.texts)"); return }
        let start = distance < 0 ? hosted.window.bounds.maxX - 20 : 20
        await hosted.swipe(from: CGPoint(x: start, y: row.midY), to: CGPoint(x: start + distance, y: row.midY))
    }

    @Test func trailingSwipeRevealsTheButtonsAndTappingOneRunsIt() async throws {
        let log = RowLog()
        let hosted = Hosted(List {
            ForEach(["Invoice", "Receipt"], id: \.self) { name in
                Text(name).swipeActions {
                    Button("Archive") { log.entries.append("archive \(name)") }
                    Button("Trash", role: .destructive) { log.entries.append("trash \(name)") }
                }
            }
        })
        await hosted.settle()
        let resting = try #require(hosted.frame(of: "Receipt"))
        #expect(hosted.frame(of: "Archive") == nil)
        await swipe(hosted, "Receipt", by: -150)
        let moved = try #require(hosted.frame(of: "Receipt"))
        #expect(moved.minX < resting.minX)
        let archive = try #require(hosted.frame(of: "Archive"))
        let trash = try #require(hosted.frame(of: "Trash"))
        // The first button sits at the trailing edge, as on iOS, and both are on the swiped row.
        #expect(archive.midX > trash.midX)
        #expect(abs(archive.midY - resting.midY) < 1 && abs(trash.midY - resting.midY) < 1)
        #expect(color(hosted.label("Trash")?.superview?.backgroundColor, is: .systemRed))
        #expect(color(hosted.label("Archive")?.superview?.backgroundColor, is: .systemGray))
        await hosted.tap(text: "Archive")
        await hosted.finishTransitions()
        #expect(log.entries == ["archive Receipt"])
        #expect(hosted.frame(of: "Receipt")?.minX == resting.minX)
        #expect(hosted.frame(of: "Invoice") != nil)
    }

    @Test func leadingSwipeShowsTheLeadingEdgesButtonsInTheirTint() async throws {
        let log = RowLog()
        let shown = RowLog()
        let hosted = Hosted(List {
            Text("Report")
                .swipeActions(edge: .leading) {
                    Button("Pin") { log.entries.append("pin") }.tint(.orange)
                }
                .swipeActions(edge: .trailing, content: { Button("Mute") { log.entries.append("mute") } },
                              onPresentationChanged: { shown.entries.append($0 ? "shown" : "hidden") })
        })
        await hosted.settle()
        await swipe(hosted, "Report", by: 120)
        #expect(hosted.frame(of: "Pin") != nil && hosted.frame(of: "Mute") == nil)
        #expect(color(hosted.label("Pin")?.superview?.backgroundColor, is: UIColor(Color.orange)))
        #expect(shown.entries.isEmpty)
        // A touch elsewhere closes the row without running anything; the trailing swipe tells its observer.
        await hosted.tap(CGPoint(x: 200, y: 700))
        await hosted.finishTransitions()
        #expect(hosted.frame(of: "Pin") == nil)
        await swipe(hosted, "Report", by: -120)
        #expect(hosted.frame(of: "Mute") != nil)
        #expect(shown.entries == ["shown"])
        await hosted.tap(text: "Mute")
        await hosted.finishTransitions()
        #expect(log.entries == ["mute"])
        #expect(shown.entries == ["shown", "hidden"])
    }

    @Test func fullSwipeRunsTheFirstButtonUnlessTheRowDisallowsIt() async {
        let log = RowLog()
        let hosted = Hosted(List {
            Text("Draft").swipeActions {
                Button("Delete", role: .destructive) { log.entries.append("delete draft") }
                Button("Flag") { log.entries.append("flag draft") }
            }
            Text("Memo").swipeActions(allowsFullSwipe: false) {
                Button("Delete", role: .destructive) { log.entries.append("delete memo") }
            }
        })
        await hosted.settle()
        await swipe(hosted, "Draft", by: -360)
        #expect(log.entries == ["delete draft"])
        await hosted.finishTransitions()
        await swipe(hosted, "Memo", by: -360)
        #expect(log.entries == ["delete draft"])
        // The row springs back to show its button, which still works with a tap.
        await hosted.tap(text: "Delete")
        await hosted.finishTransitions()
        #expect(log.entries == ["delete draft", "delete memo"])
    }

    @Test func rowsOfOnDeleteSwipeToDeleteUnlessDeleteIsDisabled() async throws {
        let log = RowLog()
        let hosted = Hosted(Inbox(log: log))
        await hosted.settle()
        await swipe(hosted, "Dentist", by: -150)
        #expect(hosted.frame(of: "Delete") == nil)
        await swipe(hosted, "Plumber", by: -150)
        let delete = try #require(hosted.frame(of: "Delete"))
        #expect(color(hosted.label("Delete")?.superview?.backgroundColor, is: .systemRed))
        await hosted.tap(CGPoint(x: delete.midX, y: delete.midY))
        await hosted.finishTransitions()
        #expect(log.entries == ["delete [\"Plumber\"]"])
        #expect(hosted.texts.filter { ["Groceries", "Plumber", "Dentist"].contains($0) } == ["Groceries", "Dentist"])
    }

    @Test func disabledButtonsAndEditingListsHaveNoSwipeActions() async {
        let disabled = Hosted(List {
            Text("Locked").swipeActions { Button("Share") {}.disabled(true) }
        })
        await disabled.settle()
        await swipe(disabled, "Locked", by: -150)
        #expect(disabled.frame(of: "Share") == nil)
        let editing = Hosted(List {
            Text("Editing").swipeActions { Button("Share") {} }
        }.environment(\.editMode, .constant(.active)))
        await editing.settle()
        await swipe(editing, "Editing", by: -150)
        #expect(editing.frame(of: "Share") == nil)
    }
}
}

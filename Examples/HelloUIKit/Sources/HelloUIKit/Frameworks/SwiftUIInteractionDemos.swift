import SwiftUI
import UIKit

// MARK: - Swipe actions and context menus

/// A list whose rows swipe: Pin from the leading edge, Flag and Delete from the trailing one (a full swipe deletes),
/// the Delete of `onDelete` on the last section, a context menu on each row and pull to refresh.
struct SwipeActionsDemo: View {
    @State private var messages = ["Lunch on Friday?", "Your parcel is on its way", "Team photos", "Weekly summary"]
    @State private var pinned: Set<String> = []
    @State private var flagged: Set<String> = []
    @State private var drafts = ["Reply to landlord", "Holiday plans", "Locked draft"]
    @State private var refreshes = 0
    @State private var lastAction = "Swipe a row"

    var body: some View {
        List {
            Section("Inbox") {
                ForEach(messages, id: \.self) { message in
                    HStack {
                        if pinned.contains(message) { Image(systemName: "pin.fill") }
                        Text(message)
                        Spacer()
                        if flagged.contains(message) { Image(systemName: "flag.fill").foregroundStyle(.orange) }
                    }
                    .swipeActions(edge: .leading) {
                        Button(pinned.contains(message) ? "Unpin" : "Pin") { toggle(message, in: &pinned, "Pinned") }.tint(.blue)
                    }
                    .swipeActions(edge: .trailing) {
                        Button("Delete", role: .destructive) {
                            messages.removeAll { $0 == message }
                            lastAction = "Deleted \(message)"
                        }
                        Button("Flag") { toggle(message, in: &flagged, "Flagged") }.tint(.orange)
                    }
                    .contextMenu {
                        Button("Copy") { UIPasteboard.general.string = message; lastAction = "Copied \(message)" }
                        Button("Delete", role: .destructive) { messages.removeAll { $0 == message } }
                    }
                }
            }
            Section("Drafts") {
                ForEach(drafts, id: \.self) { draft in
                    Text(draft).deleteDisabled(draft == "Locked draft")
                }
                .onDelete { offsets in
                    lastAction = "Deleted \(offsets.map { drafts[$0] }.joined())"
                    drafts.remove(atOffsets: offsets)
                }
            }
            Section {
                Text(lastAction)
                Text("Refreshed \(refreshes) times")
            }
        }
        .refreshable {
            try? await Task.sleep(nanoseconds: 800_000_000)
            refreshes += 1
        }
        .navigationTitle("Swipe actions")
    }

    private func toggle(_ message: String, in set: inout Set<String>, _ verb: String) {
        if set.remove(message) == nil { set.insert(message) }
        lastAction = "\(verb) \(message)"
    }
}

// MARK: - Keyboard shortcuts

/// Buttons with shortcuts (Ctrl stands in for Command); holding Ctrl lists them.
struct KeyboardShortcutsDemo: View {
    @State private var log: [String] = []
    @State private var sendEnabled = false
    @State private var count = 0

    /// The demo in a hosting controller, whose key commands are the buttons' shortcuts.
    @MainActor static func controller() -> UIViewController {
        UIHostingController(rootView: KeyboardShortcutsDemo())
    }

    var body: some View {
        VStack(spacing: 16) {
            Text("Connect a hardware keyboard, or use the emulator's. Hold Ctrl to list the shortcuts.")
                .multilineTextAlignment(.center)
            Button("Save (Ctrl+S)") { log.append("Saved") }.keyboardShortcut("s")
            Button("New line (Ctrl+Shift+N)") { log.append("New line") }.keyboardShortcut("n", modifiers: [.command, .shift])
            Toggle("Enable Send", isOn: $sendEnabled)
            Button("Send (Ctrl+Return)") { log.append("Sent") }
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(!sendEnabled)
            HStack {
                Button("Cancel") { log.append("Cancelled") }.keyboardShortcut(.cancelAction)
                Button("Done") { log.append("Done") }.keyboardShortcut(.defaultAction)
            }
            Button("Hold to count: \(count)") { count += 1 }.buttonRepeatBehavior(.enabled)
            Text(log.suffix(4).joined(separator: ", ")).font(.caption)
        }
        .padding()
    }
}

// MARK: - Search selection

/// A search field whose selection the view reads and moves.
struct SearchSelectionDemo: View {
    @State private var query = "blue denim jacket"
    @State private var selection: TextSelection?

    private let items = ["Blue denim jacket", "Red scarf", "Denim shorts", "Blue cap"]

    var body: some View {
        List {
            Section("Selection") {
                Text(selectionDescription)
                Button("Select the first word") { selection = firstWord }
                Button("Caret at the end") { selection = TextSelection(insertionPoint: query.endIndex) }
            }
            Section("Results") {
                ForEach(items.filter { query.isEmpty || $0.localizedCaseInsensitiveContains(query) }, id: \.self) { Text($0) }
            }
        }
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always))
        .searchSelection($selection)
        .searchPresentationToolbarBehavior(.avoidHidingContent)
        .navigationTitle("Search selection")
    }

    private var selectionDescription: String {
        guard let selection else { return "Tap the search field and select some text" }
        guard case .selection(let range) = selection.indices, range.upperBound <= query.endIndex else { return "Several ranges" }
        let start = query.distance(from: query.startIndex, to: range.lowerBound)
        return range.isEmpty ? "Caret at \(start)" : "Selected \"\(query[range])\" from \(start)"
    }

    private var firstWord: TextSelection {
        let end = query.firstIndex(of: " ") ?? query.endIndex
        return TextSelection(range: query.startIndex..<end)
    }
}

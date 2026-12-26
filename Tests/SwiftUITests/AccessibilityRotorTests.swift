import Foundation
import Testing
import UIKitPlatform
@testable import SwiftUI
@testable import UIKit

private struct Warning: Identifiable {
    let id: Int
    let title: String
}

/// A rotor content type of the app's own, as iOS code writes them.
private struct WarningEntries: AccessibilityRotorContent {
    let warnings: [Warning]
    var body: some AccessibilityRotorContent {
        ForEach(warnings) { warning in
            AccessibilityRotorEntry(warning.title, id: warning.id)
        }
    }
}

extension SwiftUISharedStateTests {
    /// Rotors: TalkBack has none, so every rotor modifier leaves its view as it is and never asks for the entries.
    @MainActor @Suite struct AccessibilityRotorTests {
        private let warnings = [Warning(id: 1, title: "Low battery"), Warning(id: 2, title: "No signal"), Warning(id: 3, title: "Storage")]

        @Test func rotorsKeepTheContent() throws {
            var asked = 0
            let text = "Line one\nLine two"
            let warnings = warnings
            let view = VStack {
                ForEach(warnings) { Text($0.title).accessibilityRotorEntry(id: $0.id, in: Namespace.ID(raw: 1)) }
                Text(text)
                    .accessibilityRotor("Lines", textRanges: [text.startIndex..<text.index(text.startIndex, offsetBy: 8)])
            }
            .accessibilityRotor("Warnings") {
                let _ = { asked += 1 }()
                ForEach(warnings) { warning in
                    AccessibilityRotorEntry(warning.title, id: warning.id)
                }
            }
            .accessibilityRotor(.headings) { AccessibilityRotorEntry("Top", id: 0) }
            .accessibilityRotor(Text("Titles"), entries: warnings, entryLabel: \.title)
            .accessibilityRotor("By id", entries: warnings, entryID: \.id, entryLabel: \.title)
            .accessibilityRotor(String("Custom")) { WarningEntries(warnings: warnings) }

            let hosted = Hosted(view)
            #expect(hosted.texts == ["Low battery", "No signal", "Storage", "Line one\nLine two"])
            // TalkBack has no rotor to fill: the entries aren't asked for.
            #expect(asked == 0)
            #expect(Hosted(VStack { ForEach(warnings) { Text($0.title) }; Text(text) }).texts == hosted.texts)
        }

        @Test func builderTakesEntriesConditionsAndLoops() {
            let show = false
            let list = build {
                AccessibilityRotorEntry("First", id: "a")
                if show {
                    AccessibilityRotorEntry("Hidden", id: "b")
                }
                if !show {
                    AccessibilityRotorEntry("Shown", id: "c")
                } else {
                    AccessibilityRotorEntry("Other", id: "d")
                }
                ForEach(0..<3) { index in
                    AccessibilityRotorEntry("Item \(index)", id: "item\(index)")
                }
                Group {
                    AccessibilityRotorEntry(Text("Text label"), id: "e")
                    AccessibilityRotorEntry(textRange: "abc".startIndex..<"abc".endIndex)
                }
                for _ in 0..<2 {
                    AccessibilityRotorEntry("Looped", id: "f")
                }
                WarningEntries(warnings: warnings)
            }
            #expect(list.count == 1 + 0 + 1 + 3 + 2 + 2 + 3)
        }

        @Test func systemRotorsAreDistinctValues() {
            #expect(AccessibilitySystemRotor.headings != AccessibilitySystemRotor.headings(level: .h1))
            #expect(AccessibilitySystemRotor.headings(level: .h2) == .headings(level: .h2))
            #expect(AccessibilitySystemRotor.links(visited: true) != .links(visited: false))
            #expect(Set([AccessibilitySystemRotor.boldText, .italicText, .underlineText, .misspelledWords, .images, .textFields,
                         .tables, .lists, .landmarks, .links]).count == 10)
        }

        private func build(@AccessibilityRotorContentBuilder _ content: () -> _AccessibilityRotorList) -> _AccessibilityRotorList { content() }
    }
}

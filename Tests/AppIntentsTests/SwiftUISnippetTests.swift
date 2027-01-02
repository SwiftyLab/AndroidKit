// Snippet views written with SwiftUI: `@ViewBuilder` closures with several statements and `if`s, as on iOS.

import AppIntents
import Testing
@testable import SwiftUI

struct ShelfBadge: View {
    let count: Int
    var body: some View { Text("\(count) on the shelf") }
}

struct ShowShelfIntent: AppIntent {
    static let title: LocalizedStringResource = "Show the Shelf"

    @Parameter(title: "Count", default: 3)
    var count: Int?

    func perform() async throws -> some IntentResult & ShowsSnippetView {
        let count = count ?? 0
        try await requestConfirmation(dialog: "Show it?") {
            if count > 0 {
                ShelfBadge(count: count)
            } else {
                Text("Empty")
            }
        }
        return .result(dialog: "Here it is.") {
            Text("Shelf")
            ShelfBadge(count: count)
        }
    }

    func badgeOnly() -> some IntentResult & ShowsSnippetView {
        .result(view: ShelfBadge(count: 1))
    }

    func builtBadge() -> IntentResultContainer<Never, Never, _SnippetViewContainer, Never> {
        .result {
            if count == nil { Text("None") } else { ShelfBadge(count: 2) }
        }
    }
}

@Suite struct SwiftUISnippetTests {
    @Test func viewBuilderSnippetsKeepTheirView() {
        let intent = ShowShelfIntent()
        _ = intent.badgeOnly()
        #expect(intent.builtBadge().snippetView != nil)
    }

    @Test func confirmingWithAViewThrowsAsDeclined() async {
        await #expect(throws: AppIntentError.self) { _ = try await ShowShelfIntent().perform() }
    }
}

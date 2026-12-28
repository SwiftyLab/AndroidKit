import AppIntents
import Foundation
import Testing
@testable import UIKit
import UIKitPlatform

private struct ShelfAction: OpenIntent, URLRepresentableIntent {
    typealias PerformResult = Never
    static let title: LocalizedStringResource = "Show shelf"
    var target = RackEntity(id: "travel")
}

private struct SizeAction: OpenIntent, URLRepresentableIntent {
    typealias PerformResult = Never
    static let title: LocalizedStringResource = "Choose size"
    var target = SizeEnum.large
}

@MainActor @Suite(.sharedState) struct IntentHandoffJourneyTests {
    @Test func resolvedRoutesFailCleanlyBeforeTheApplicationStarts() async throws {
        let app = UIApplication._shared
        UIApplication._shared = nil
        defer { UIApplication._shared = app }
        let shelf = ShelfAction()
        let size = SizeAction()
        let selected = try #require(await size.urlRepresentation)
        #expect(selected.lastPathComponent == "large")
        #expect(await shelf.urlRepresentation?.lastPathComponent == "travel")
        let explicit = OpenURLIntent(selected)
        await #expect(throws: AppIntentError.Unrecoverable.notAllowed) { try await explicit.perform() }
        await #expect(throws: AppIntentError.Unrecoverable.notAllowed) { try await size.perform() }
        await #expect(throws: AppIntentError.Unrecoverable.notAllowed) { try await shelf.perform() }
    }
}

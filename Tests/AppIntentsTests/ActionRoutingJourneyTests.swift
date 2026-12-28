@testable import AppIntents
import Foundation
import Testing

private struct OpenRackURL: OpenIntent, URLRepresentableIntent {
    typealias PerformResult = Never
    static let title: LocalizedStringResource = "Open rack"
    var target = RackEntity(id: "s2")
}

private struct OpenSizeURL: OpenIntent, URLRepresentableIntent {
    typealias PerformResult = Never
    static let title: LocalizedStringResource = "Select size"
    var target = SizeEnum.small
}

@Suite struct ActionRoutingJourneyTests {
    @Test func typedOpenActionsResolveTheCurrentTargetBeforeHandOff() async throws {
        var shelf = OpenRackURL()
        let initial = await shelf.urlRepresentation
        #expect(initial?.absoluteString == "https://example.org/shelves/s2")
        shelf.target = RackEntity(id: "s 4/3")
        let updated = await shelf.urlRepresentation
        #expect(updated?.absoluteString == "https://example.org/shelves/s%204%2F3")
        #expect(shelf.target.urlRepresentationParameter == "s 4/3")
        var size = OpenSizeURL()
        size.target = .large
        let route = await size.urlRepresentation
        #expect(route?.absoluteString == "https://example.org/sizes/large")
        #expect(size.target.urlRepresentationParameter == "large")
        let action = OpenURLIntent()
        action.url = try #require(route)
        #expect(OpenURLIntent.parameterSummary.additionalParameterKeyPaths.isEmpty)
        #expect(!OpenURLIntent.urlRepresentation.template.isEmpty)
        #expect(action.url == route)
    }

    @Test func constantAndCaseSpecificRoutesDoNotRequireAParameter() async throws {
        let destination = "https://example.org/browse"
        let fixedIntent: IntentURLRepresentation<PlainIntent> = "https://example.org/browse"
        let fixedEntity: EntityURLRepresentation<RackEntity> = "https://example.org/browse"
        let fixedSize: EnumURLRepresentation<SizeEnum> = "https://example.org/browse"
        let plain = await fixedIntent.url(for: PlainIntent())
        let rack = await fixedEntity.url(for: RackEntity(id: "unused"))
        #expect(plain?.absoluteString == destination && rack == plain)
        #expect(fixedSize.url(for: .small) == plain)
        let routes = EnumURLRepresentation<SizeEnum>([
            .small: "https://example.org/compact",
            .large: "https://example.org/\(SizeEnum.large)"
        ])
        #expect(routes.url(for: .small)?.lastPathComponent == "compact")
        #expect(routes.url(for: .large)?.lastPathComponent == "large")
        let missing = OpenShelfIntent()
        let unset = await missing.urlRepresentation
        #expect(unset == nil)
        await #expect(throws: AppIntentError.Unrecoverable.notAllowed) { try await missing.perform() }
    }
}

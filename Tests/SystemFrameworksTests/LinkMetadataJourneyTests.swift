import Foundation
import LinkPresentation
import Testing

@Suite struct LinkMetadataJourneyTests {
    @Test func errorInformationSurvivesMetadataFailureBridging() {
        for code in [LPError.unknown, LPError.metadataFetchFailed, LPError.metadataFetchCancelled,
                     LPError.metadataFetchTimedOut, LPError.metadataFetchNotAllowed] {
            let initial = LPError(code, userInfo: ["reason": "No metadata"])
            let error = initial as NSError
            let restored = LPError(_nsError: error)
            #expect(error.domain == LPError.errorDomain && LPError.errorDomain == LPErrorDomain)
            #expect(restored.errorCode == code.rawValue && restored.code == code)
            #expect(restored.userInfo["reason"] as? String == "No metadata")
            #expect(initial.errorUserInfo["reason"] as? String == "No metadata")
            #expect(Set([initial, restored]).count == 1)
        }
    }

    @Test func copiedPreviewDescribesTheOriginalTitleAndDestination() throws {
        let provider = LPMetadataProvider()
        provider.timeout = 3
        provider.shouldFetchSubresources = false
        #expect(provider.timeout == 3 && !provider.shouldFetchSubresources)
        let preview = LPLinkMetadata()
        preview.url = URL(string: "https://example.org/gallery")
        preview.title = "Gallery"
        let restored = try #require(preview.copy() as? LPLinkMetadata)
        preview.title = "Changed"
        #expect(restored.title == "Gallery" && restored.url == URL(string: "https://example.org/gallery"))
    }
}

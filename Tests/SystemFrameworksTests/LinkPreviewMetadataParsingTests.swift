import Foundation
import Testing
@testable import LinkPresentation

@Suite struct LinkPreviewMetadataParsingTests {
    @Test func headMetadataResolvesAlternativeImageKeysAndIgnoresTheBody() {
        let page = """
        <base href="../media/">
        <meta http-equiv="Content-Type" content="text/html; charset=UTF-8">
        <title>Blue &#x26; Green</title>
        <meta itemprop="image" content="poster.png">
        <meta property="og:video:url" content="clip.mp4">
        <link rel="icon" type="image/svg+xml" href="small.svg">
        <link rel="apple-touch-icon" href="/large.png">
        <body><meta property="og:title" content="Ignored"></body>
        """
        let parsed = HTMLMetadata(html: page, baseURL: URL(string: "https://example.invalid/cards/first"))
        let expected = HTMLMetadata(title: "Blue & Green",
                                    imageURL: URL(string: "https://example.invalid/media/poster.png"),
                                    iconURL: URL(string: "https://example.invalid/large.png"),
                                    videoURL: URL(string: "https://example.invalid/media/clip.mp4"),
                                    charset: "UTF-8")
        #expect(parsed == expected)
        #expect(HTMLMetadata(html: "<!-- incomplete", baseURL: nil) == HTMLMetadata())
        let empty = LPLinkMetadata()
        #expect(empty.url == nil && empty.title == nil)
    }

    @Test func archivedProviderFailuresPreserveTheirCauseAndUnknownCodes() {
        let timeout = LPError(.metadataFetchTimedOut, userInfo: [NSLocalizedDescriptionKey: "Preview expired"])
        let archived = timeout._bridgeToObjectiveC()
        var restored: LPError?
        LPError._forceBridgeFromObjectiveC(archived, result: &restored)
        #expect(restored == timeout)
        #expect(restored?.userInfo[NSLocalizedDescriptionKey] as? String == "Preview expired")
        let future = NSError(domain: LPErrorDomain, code: 404)
        let decoded = LPError._unconditionallyBridgeFromObjectiveC(future)
        #expect(decoded.code == .unknown && decoded.errorCode == 404)
        #expect(LPError._unconditionallyBridgeFromObjectiveC(nil).code == .unknown)
        let unrelated = NSError(domain: NSCocoaErrorDomain, code: archived.code)
        #expect(LPError._unconditionallyBridgeFromObjectiveC(unrelated).code == .unknown)
    }
}

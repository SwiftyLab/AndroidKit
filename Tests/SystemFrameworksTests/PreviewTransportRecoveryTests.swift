import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import LinkPresentation
import Testing
import UIKitFoundationShims

@Suite struct PreviewTransportRecoveryTests {
    private final class NoHeaders: URLProtocol {
        override class func canInit(with request: URLRequest) -> Bool { true }
        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
        override func startLoading() {
            guard let url = request.url else { return }
            let body: Data
            switch url.path {
            case "/card":
                body = Data("<meta property='og:image' content='/art.png'><title> Caf".utf8) + Data([0xe9])
            case "/art.png":
                body = Data([0x89, 0x50, 0x4e, 0x47])
            default:
                body = Data()
            }
            let response = URLResponse(url: url, mimeType: nil, expectedContentLength: body.count, textEncodingName: nil)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            if !body.isEmpty { client?.urlProtocol(self, didLoad: body) }
            client?.urlProtocolDidFinishLoading(self)
        }
        override func stopLoading() {}
    }

    @Test func aTruncatedPageUsesLatinOneAndInfersArtworkFromItsPath() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [NoHeaders.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let request = URLRequest(url: try #require(URL(string: "https://preview.invalid/card")))
        let preview = try await LinkMetadata(fetching: request, timeout: .seconds(10), includeSubresources: true, session: session)
        #expect(preview.title == "Café")
        #expect(preview._mediaData(.image)?.typeIdentifier == "public.png")
        #expect(preview._mediaData(.icon) == nil)
    }

    @Test func unfinishedInertTagsCannotOverrideAnEarlierTitle() {
        for tag in ["script", "style", "noscript", "template"] {
            let page = "<title>Valid</title><\(tag)><meta property='og:title' content='Hidden'>"
            #expect(HTMLMetadata(html: page, baseURL: nil).title == "Valid")
        }
    }

    @Test func anAttachmentWithNoDeclaredTypeStillCarriesItsBytes() throws {
        let bytes = Data([4, 5, 6])
        let provider = LPMetadataProvider.FetchedMetadata.provider((bytes, ""))
        let identifier = LinkMetadata.type("")
        #expect(identifier == "public.image")
        #expect(provider.registeredTypeIdentifiers == [identifier])
        let result = LPLinkMetadata()
        result.url = URL(fileURLWithPath: "/cover")
        result.imageProvider = provider
        let metadata = try #require(LinkMetadata(result))
        #expect(metadata._mediaData(.image)?.data == bytes)
    }
}

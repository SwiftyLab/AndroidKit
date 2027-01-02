import Foundation
import FoundationNetworking
@testable import LinkPresentation
import Testing

@Suite struct LinkPreviewOriginTests {
    private final class UnlocatedResponse: URLResponse, @unchecked Sendable {
        override var url: URL? { nil }
    }

    private final class PageTransport: URLProtocol {
        override class func canInit(with request: URLRequest) -> Bool { request.url?.host == "origin.invalid" }
        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
        override func stopLoading() {}

        override func startLoading() {
            guard let url = request.url else {
                client?.urlProtocol(self, didFailWithError: URLError(.badURL))
                return
            }
            let html = Data("""
              <html><head><title>Trail report</title>
              <meta property="og:video" content="../clips/walk.mp4">
              </head></html>
              """.utf8)
            let response = UnlocatedResponse(url: url, mimeType: "text/html", expectedContentLength: html.count,
                                             textEncodingName: "utf-8")
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: html)
            client?.urlProtocolDidFinishLoading(self)
        }
    }

    @Test func relativeVideoUsesRequestedPageWhenTransportOmitsFinalLocation() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [PageTransport.self]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let url = try #require(URL(string: "https://origin.invalid/guide/news/page.html?format=full"))
        let metadata = try await LinkMetadata(fetching: URLRequest(url: url), timeout: .seconds(5),
                                              includeSubresources: false, session: session)
        #expect(metadata.originalURL == url)
        #expect(metadata.url == url)
        #expect(metadata.title == "Trail report")
        #expect(metadata.remoteVideo?.absoluteString == "https://origin.invalid/guide/clips/walk.mp4")
    }
}

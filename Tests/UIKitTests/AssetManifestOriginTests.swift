@testable import AVFoundation
import Foundation
import FoundationNetworking
import Testing

private final class OriginlessManifestResponse: URLResponse, @unchecked Sendable {
    override var url: URL? { nil }
}

private final class ManifestTransport: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { request.url?.scheme == "manifestfixture" }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        guard let url = request.url else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        let body = Data("""
        #EXTM3U
        #EXT-X-STREAM-INF:BANDWIDTH=96000
        low/index.m3u8
        #EXT-X-STREAM-INF:BANDWIDTH=720000
        ../high/index.m3u8
        """.utf8)
        let response = OriginlessManifestResponse(url: url, mimeType: "application/vnd.apple.mpegurl",
                                                   expectedContentLength: body.count, textEncodingName: "utf-8")
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }
}

extension SharedStateTests {
    @Suite struct AssetManifestOriginTests {
        @Test func sharedSessionUsesRequestedLocationToResolveRelativeVariantPaths() async throws {
            try #require(URLProtocol.registerClass(ManifestTransport.self))
            defer { URLProtocol.unregisterClass(ManifestTransport.self) }
            let url = try #require(URL(string: "manifestfixture://library/films/trailer/master.m3u8?edition=1"))
            let loaded = await _HLSPlaylist.loadMultivariant(url, headers: [:])
            let playlist = try #require(loaded)
            #expect(playlist.variants.map { $0.uri.absoluteString } == [
                "manifestfixture://library/films/trailer/low/index.m3u8",
                "manifestfixture://library/films/high/index.m3u8",
            ])
            #expect(playlist.variants.map(\.bandwidth) == [96_000, 720_000])
        }
    }
}

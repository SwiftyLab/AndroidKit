import Foundation
import FoundationNetworking
@testable import LinkPresentation
import Testing

@Suite struct PreviewPayloadContentBoundaryTests {
    private final class ResponseTask: URLSessionDataTask, @unchecked Sendable {
        let deliver: @Sendable () -> Void

        init(_ deliver: @escaping @Sendable () -> Void) {
            self.deliver = deliver
            super.init()
        }

        override func resume() { deliver() }
    }

    private final class LocalSession: URLSession, @unchecked Sendable {
        override func dataTask(with request: URLRequest,
                               completionHandler: @escaping @Sendable (Data?, URLResponse?, Error?) -> Void) -> URLSessionDataTask {
            ResponseTask {
                guard let url = request.url else {
                    completionHandler(nil, nil, URLError(.badURL))
                    return
                }
                let response = HTTPURLResponse(url: url, statusCode: 204, httpVersion: nil, headerFields: nil)
                completionHandler(nil, response, nil)
            }
        }
    }

    @Test func noContentResponseStillProducesAMetadataRecordWithItsSourceURL() async throws {
        let session = LocalSession(configuration: .ephemeral)
        defer { session.invalidateAndCancel() }
        let url = try #require(URL(string: "https://preview.invalid/empty"))
        let info = try await LinkMetadata(fetching: URLRequest(url: url), timeout: .seconds(5),
                                          includeSubresources: false, session: session)
        #expect(info.originalURL == url && info.url == url)
        #expect(info.title == nil && info.remoteVideo == nil)
        #expect(info._mediaData(.image) == nil)
    }

    @Test func invalidControlBytesCannotManufacturePreviewMetadata() {
        let bytes = Data([0xff, 0x80, 0x00, 0x9f, 0xfd])
        let page = HTMLMetadata.decode(bytes, textEncodingName: "utf-8")
        let parsed = HTMLMetadata(html: page, baseURL: nil)
        #expect(parsed == HTMLMetadata())
        #expect(!page.contains("\u{FFFD}"))
    }
}

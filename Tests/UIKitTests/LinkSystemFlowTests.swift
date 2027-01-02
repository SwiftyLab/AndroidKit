import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import LinkPresentation
import Testing

/// An offline preview lookup can miss a cached link without having a more specific error.
private final class EmptyPreviewCache: LPMetadataProvider, @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false

    override func cancel() {
        lock.withLock { cancelled = true }
        super.cancel()
    }

    override func startFetchingMetadata(
        for request: URLRequest,
        completionHandler: @escaping @Sendable (LPLinkMetadata?, (any Error)?) -> Void
    ) {
        let wasCancelled = lock.withLock { cancelled }
        completionHandler(nil, wasCancelled ? LPError(.metadataFetchCancelled) : nil)
    }
}

@Suite struct LinkSystemFlowTests {
    @Test func asyncPreviewOfMissingCacheEntryReportsUnknownError() async throws {
        let url = URL(fileURLWithPath: "/cache/missing")
        do {
            _ = try await EmptyPreviewCache().startFetchingMetadata(for: url)
            Issue.record("Missing metadata must not produce a preview")
        } catch let error as LPError {
            #expect(error.code == .unknown)
        }
    }

    @MainActor @Test func cancelledPreviewForwardsCancellationBeforeLookup() async throws {
        let request = URLRequest(url: URL(fileURLWithPath: "/cache/cancelled"))
        let provider = EmptyPreviewCache()
        // The child runs on this same actor, so cancellation precedes its first instruction.
        let lookup = Task { @MainActor in
            _ = try await provider.startFetchingMetadata(for: request)
        }
        lookup.cancel()
        do {
            try await lookup.value
            Issue.record("Cancelled metadata lookup unexpectedly succeeded")
        } catch let error as LPError {
            #expect(error.code == .metadataFetchCancelled)
        }
    }
}

private final class IconPreviewProtocol: URLProtocol {
    static let icon = Data([0x69, 0x63, 0x6e, 0x73, 0, 0, 0, 8])

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        guard let url = request.url else { return }
        let body: Data
        switch url.path {
        case "/info":
            body = Data("<title>Library</title><meta property='og:image' content='/cover.icns'>".utf8)
        case "/cover.icns":
            body = Self.icon
        default:
            body = Data()
        }
        let response = URLResponse(url: url, mimeType: nil, expectedContentLength: body.count, textEncodingName: nil)
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        if !body.isEmpty { client?.urlProtocol(self, didLoad: body) }
        client?.urlProtocolDidFinishLoading(self)
    }
}

extension LinkSystemFlowTests {
    @Test func imagesWithoutPreferredMIMETypeUseTheSameRepresentationForFilesAndPages() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".icns")
        try IconPreviewProtocol.icon.write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        let local = try await LPMetadataProvider().startFetchingMetadata(for: file)
        #expect(local.title == file.lastPathComponent)

        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [IconPreviewProtocol.self]
        let provider = LPMetadataProvider()
        provider.session = URLSession(configuration: configuration)
        defer { provider.session.invalidateAndCancel() }
        let url = try #require(URL(string: "https://library.invalid/info"))
        let page = try await provider.startFetchingMetadata(for: url)
        #expect(page.title == "Library" && page.iconProvider == nil)
        for metadata in [local, page] {
            let image = try #require(metadata.imageProvider)
            #expect(image.registeredTypeIdentifiers == ["public.png"])
            let bytes: Data? = await withCheckedContinuation { result in
                _ = image.loadDataRepresentation(forTypeIdentifier: "public.png") { data, _ in
                    result.resume(returning: data)
                }
            }
            #expect(bytes == IconPreviewProtocol.icon)
        }
    }
}

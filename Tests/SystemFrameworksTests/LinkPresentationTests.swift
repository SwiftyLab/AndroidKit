import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import LinkPresentation
import Testing
import UIKitFoundationShims

/// Serves canned responses by URL path to sessions made with `session()`.
final class PageProtocol: URLProtocol {
    struct Page { var status = 200; var mime: String; var body: Data; var delay: TimeInterval = 0 }
    private static let lock = NSLock()
    nonisolated(unsafe) private static var pages: [String: Page] = [:]

    static func serve(_ path: String, _ page: Page) { lock.withLock { pages[path] = page } }

    static func session() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [PageProtocol.self]
        return URLSession(configuration: configuration)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let url = request.url!
        let page = Self.lock.withLock { Self.pages[url.path] } ?? Page(status: 404, mime: "text/plain", body: Data())
        let respond = {
            // A stopped load must not call its client: the session has forgotten the task.
            self.state.lock()
            defer { self.state.unlock() }
            guard !self.stopped else { return }
            let response = HTTPURLResponse(url: url, statusCode: page.status, httpVersion: "HTTP/1.1",
                                           headerFields: ["Content-Type": page.mime])!
            self.client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            self.client?.urlProtocol(self, didLoad: page.body)
            self.client?.urlProtocolDidFinishLoading(self)
        }
        if page.delay > 0 {
            let work = Work(run: respond)
            DispatchQueue.global().asyncAfter(deadline: .now() + page.delay) { work.run() }
        } else {
            respond()
        }
    }

    override func stopLoading() {
        state.lock()
        stopped = true
        state.unlock()
    }

    private let state = NSRecursiveLock()
    private var stopped = false

    private struct Work: @unchecked Sendable { let run: () -> Void }
}

private let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 0])

@Suite struct LinkPresentationTests {
    @Test func readsOpenGraphTitleImageAndIcon() {
        let html = """
            <!DOCTYPE html><html><head>
            <meta charset="utf-8">
            <title>  Fallback   title </title>
            <!-- <meta property="og:title" content="Commented out"> -->
            <meta property="og:title" content="A &amp; B &#8211; caf&eacute;s">
            <meta property='og:image' content='/images/card.png'>
            <link rel="icon" type="image/svg+xml" href="/icon.svg">
            <link rel="apple-touch-icon" href="touch.png">
            <script>if (a < b) { document.write("<meta property='og:video' content='nope'>") }</script>
            </head><body><meta property="og:video" content="/also-not.mp4"></body></html>
            """
        let found = HTMLMetadata(html: html, baseURL: URL(string: "https://example.com/dir/page.html"))
        #expect(found.title == "A & B \u{2013} caf&eacute;s")
        #expect(found.imageURL?.absoluteString == "https://example.com/images/card.png")
        #expect(found.iconURL?.absoluteString == "https://example.com/dir/touch.png")
        #expect(found.videoURL == nil)
        #expect(found.charset == "utf-8")
    }

    @Test func titleTagWhenNoMetaTags() {
        let found = HTMLMetadata(html: "<html><head><TITLE>Plain\n page</TITLE></head></html>", baseURL: nil)
        #expect(found.title == "Plain page")
        #expect(found.iconURL == nil)
    }

    @Test func fetchesThePageAndItsSubresources() async throws {
        PageProtocol.serve("/lp/article", .init(mime: "text/html; charset=utf-8", body: Data("""
            <html><head><title>Article</title><meta name="twitter:image" content="/lp/card.png"></head></html>
            """.utf8)))
        PageProtocol.serve("/lp/card.png", .init(mime: "image/png", body: png))
        PageProtocol.serve("/favicon.ico", .init(mime: "image/x-icon", body: Data([0, 0, 1, 0])))
        let provider = LPMetadataProvider()
        provider.session = PageProtocol.session()
        let url = URL(string: "https://example.com/lp/article")!
        let metadata = try await provider.startFetchingMetadata(for: url)
        #expect(metadata.title == "Article")
        #expect(metadata.originalURL == url)
        #expect(metadata.url == url)
        let image = try #require(metadata.imageProvider)
        #expect(image.hasItemConformingToTypeIdentifier("public.png"))
        let data = await withCheckedContinuation { (done: CheckedContinuation<Data?, Never>) in
            _ = image.loadDataRepresentation(forTypeIdentifier: "public.png") { data, _ in done.resume(returning: data) }
        }
        #expect(data == png)
        #expect(metadata.iconProvider != nil)

        // A provider fetches once.
        await #expect(throws: LPError.self) { try await provider.startFetchingMetadata(for: url) }
    }

    @Test func withoutSubresourcesThereAreNoProviders() async throws {
        PageProtocol.serve("/lp/plain", .init(mime: "text/html", body: Data("<meta property=og:title content=Short>".utf8)))
        let provider = LPMetadataProvider()
        provider.session = PageProtocol.session()
        provider.shouldFetchSubresources = false
        let metadata = try await provider.startFetchingMetadata(for: URL(string: "https://example.com/lp/plain")!)
        #expect(metadata.title == "Short")
        #expect(metadata.iconProvider == nil && metadata.imageProvider == nil)
    }

    @Test func failuresAreLPErrors() async {
        PageProtocol.serve("/lp/missing", .init(status: 404, mime: "text/html", body: Data()))
        PageProtocol.serve("/lp/slow", .init(mime: "text/html", body: Data("<title>Slow</title>".utf8), delay: 2))
        func code(_ path: String, timeout: TimeInterval = 30, cancel: Bool = false) async -> LPError.Code? {
            let provider = LPMetadataProvider()
            provider.session = PageProtocol.session()
            provider.timeout = timeout
            return await withCheckedContinuation { (done: CheckedContinuation<LPError.Code?, Never>) in
                provider.startFetchingMetadata(for: URL(string: "https://example.com" + path)!) { _, error in
                    done.resume(returning: (error as? LPError)?.code)
                }
                if cancel { provider.cancel() }
            }
        }
        #expect(await code("/lp/missing") == .metadataFetchFailed)
        #expect(await code("/lp/slow", timeout: 0.2) == .metadataFetchTimedOut)
        #expect(await code("/lp/slow", cancel: true) == .metadataFetchCancelled)

        let provider = LPMetadataProvider()
        do {
            _ = try await provider.startFetchingMetadata(for: URL(string: "ftp://example.com/file")!)
            Issue.record("fetching an ftp URL didn't fail")
        } catch LPError.metadataFetchNotAllowed {
        } catch {
            Issue.record("Unexpected \(error)")
        }
    }

    @Test func metadataMadeByHand() {
        let metadata = LPLinkMetadata()
        metadata.title = "Shared"
        metadata.url = URL(string: "https://example.com")
        let copy = metadata.copy() as? LPLinkMetadata
        #expect(copy?.title == "Shared" && copy?.url == metadata.url)
        #expect((NSError(domain: LPErrorDomain, code: 4) as any Error) as? LPError == LPError(.metadataFetchTimedOut))
    }
}

@Suite struct LinkMetadataValueTests {
    @Test func fetchesAsAValue() async throws {
        PageProtocol.serve("/lpv/article", .init(mime: "text/html", body: Data("""
            <html><head><meta property="og:title" content="Value"><meta property="og:image" content="/lpv/card.png">
            <meta property="og:video" content="https://cdn.example.com/clip.mp4"></head></html>
            """.utf8)))
        PageProtocol.serve("/lpv/card.png", .init(mime: "image/png", body: png))
        let url = URL(string: "https://example.com/lpv/article")!
        let metadata = try await LinkMetadata(fetching: URLRequest(url: url), timeout: .seconds(10), includeSubresources: true,
                                              session: PageProtocol.session())
        #expect(metadata.title == "Value")
        #expect(metadata.url == url && metadata.originalURL == url)
        #expect(metadata.remoteVideo?.absoluteString == "https://cdn.example.com/clip.mp4")
        let image = try #require(metadata._mediaData(.image))
        #expect(image.data == png && image.typeIdentifier == "public.png")
        #expect(metadata._mediaData(.video) == nil)

        let plain = try await LinkMetadata(fetching: URLRequest(url: url), timeout: .seconds(10), includeSubresources: false,
                                           session: PageProtocol.session())
        #expect(plain._mediaData(.image) == nil)
    }

    @Test func fetchFailuresAreLPErrors() async {
        PageProtocol.serve("/lpv/slow", .init(mime: "text/html", body: Data("<title>Slow</title>".utf8), delay: 2))
        do {
            _ = try await LinkMetadata(fetching: URLRequest(url: URL(string: "https://example.com/lpv/slow")!), timeout: .milliseconds(200),
                                       includeSubresources: false, session: PageProtocol.session())
            Issue.record("a slow page didn't time out")
        } catch LPError.metadataFetchTimedOut {
        } catch {
            Issue.record("Unexpected \(error)")
        }
        await #expect(throws: LPError.self) { try await LinkMetadata(fetching: URL(string: "ftp://example.com/f")!) }
    }

    @Test func convertsFromLPLinkMetadata() throws {
        #expect(LinkMetadata(LPLinkMetadata()) == nil)
        let source = LPLinkMetadata()
        source.originalURL = URL(string: "https://example.com/short")
        source.url = URL(string: "https://example.com/long")
        source.title = "Converted"
        let icon = NSItemProvider()
        icon.registerDataRepresentation(forTypeIdentifier: "public.png", visibility: .all) { completion in
            completion(png, nil)
            return nil
        }
        source.iconProvider = icon
        let metadata = try #require(LinkMetadata(source))
        #expect(metadata.url.absoluteString == "https://example.com/long")
        #expect(metadata.originalURL.absoluteString == "https://example.com/short")
        #expect(metadata.title == "Converted")
        #expect(metadata._mediaData(.icon)?.data == png)
    }

    @Test func codableKeepsTheAttachments() throws {
        let source = LPLinkMetadata()
        source.url = URL(string: "https://example.com/item")
        let image = NSItemProvider()
        image.registerDataRepresentation(forTypeIdentifier: "public.png", visibility: .all) { completion in
            completion(png, nil)
            return nil
        }
        source.imageProvider = image
        var metadata = try #require(LinkMetadata(source))
        metadata.title = "Coded"
        metadata.remoteVideo = URL(string: "https://example.com/v.mp4")
        let decoded = try JSONDecoder().decode(LinkMetadata.self, from: JSONEncoder().encode(metadata))
        #expect(decoded.url == metadata.url && decoded.originalURL == metadata.url)
        #expect(decoded.title == "Coded" && decoded.remoteVideo == metadata.remoteVideo)
        #expect(decoded._mediaData(.image)?.data == png && decoded._mediaData(.image)?.typeIdentifier == "public.png")

        let bare = try JSONDecoder().decode(LinkMetadata.self, from: JSONEncoder().encode(LinkMetadata(url: URL(string: "https://example.com")!)))
        #expect(bare.title == nil && bare.url == bare.originalURL)
    }
}

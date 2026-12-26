import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import UIKitFoundationShims
import UniformTypeIdentifiers

/// Fetches a link's metadata: it loads the page over `URLSession`, reads the title, image, icon and video its
/// head declares (Open Graph, Twitter cards, `<title>`, `<link rel="icon">`, else `/favicon.ico`) and, with
/// `shouldFetchSubresources`, downloads the icon and image into item providers.
///
/// A provider fetches once: a second `startFetchingMetadata` fails with `LPError.unknown` (iOS raises an
/// exception). A `file:` URL is described by its name and, for images, its contents; nothing else is fetched.
open class LPMetadataProvider: NSObject, @unchecked Sendable {
    /// Seconds the whole fetch may take, subresources included, before it fails with `.metadataFetchTimedOut`.
    open var timeout: TimeInterval {
        get { lock.withLock { timeoutValue } }
        set { lock.withLock { timeoutValue = newValue } }
    }

    /// Whether to download the icon and image (otherwise the metadata has no providers for them).
    open var shouldFetchSubresources: Bool {
        get { lock.withLock { fetchSubresources } }
        set { lock.withLock { fetchSubresources = newValue } }
    }

    private let lock = NSLock()
    private var timeoutValue: TimeInterval = 30
    private var fetchSubresources = true
    private var started = false
    private var task: Task<Void, Never>?
    private var cancelRequested = false
    /// The session pages are fetched with; tests replace it.
    var session: URLSession = .shared

    public override init() { super.init() }

    /// Fetches the metadata, then calls `completionHandler` on another thread with it or with an `LPError`.
    open func startFetchingMetadata(for url: URL, completionHandler: @escaping @Sendable (LPLinkMetadata?, (any Error)?) -> Void) {
        startFetchingMetadata(for: URLRequest(url: url), completionHandler: completionHandler)
    }

    open func startFetchingMetadata(for request: URLRequest, completionHandler: @escaping @Sendable (LPLinkMetadata?, (any Error)?) -> Void) {
        let begin = lock.withLock { () -> Bool in
            guard !started else { return false }
            started = true
            return true
        }
        guard begin else {
            completionHandler(nil, LPError(.unknown, userInfo: [NSLocalizedDescriptionKey: "An LPMetadataProvider fetches once"]))
            return
        }
        let (timeout, subresources, session) = lock.withLock { (timeoutValue, fetchSubresources, self.session) }
        let fetch = Task {
            do {
                let found = try await Self.fetchDescription(request, timeout: timeout, subresources: subresources, session: session)
                completionHandler(found.make(), nil)
            } catch {
                completionHandler(nil, error)
            }
        }
        let cancelled = lock.withLock { () -> Bool in
            task = fetch
            return cancelRequested
        }
        if cancelled { fetch.cancel() }
    }

    open func startFetchingMetadata(for url: URL) async throws -> LPLinkMetadata {
        try await startFetchingMetadata(for: URLRequest(url: url))
    }

    open func startFetchingMetadata(for request: URLRequest) async throws -> LPLinkMetadata {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<LPLinkMetadata, any Error>) in
                startFetchingMetadata(for: request) { metadata, error in
                    if let metadata {
                        continuation.resume(returning: metadata)
                    } else {
                        continuation.resume(throwing: error ?? LPError(.unknown))
                    }
                }
            }
        } onCancel: {
            self.cancel()
        }
    }

    /// Stops the fetch; its completion handler gets `LPError.metadataFetchCancelled`.
    open func cancel() {
        lock.withLock { () -> Task<Void, Never>? in
            cancelRequested = true
            return task
        }?.cancel()
    }

    // MARK: Fetching

    /// The page's metadata as values, within `timeout` seconds; every failure is an `LPError`.
    static func fetchDescription(_ request: URLRequest, timeout: TimeInterval, subresources: Bool,
                                 session: URLSession) async throws -> FetchedMetadata {
        do {
            return try await withTimeout(timeout) { try await fetch(request, subresources: subresources, session: session) }
        } catch let error as LPError {
            throw error
        } catch is CancellationError {
            throw LPError(.metadataFetchCancelled)
        } catch let error as URLError where error.code == .cancelled {
            throw LPError(.metadataFetchCancelled)
        } catch let error as URLError where error.code == .timedOut {
            throw LPError(.metadataFetchTimedOut)
        } catch {
            throw LPError(.metadataFetchFailed, userInfo: [NSUnderlyingErrorKey: error as NSError])
        }
    }

    private static func withTimeout<T: Sendable>(_ seconds: TimeInterval, _ body: @escaping @Sendable () async throws -> T) async throws -> T {
        try await withThrowingTaskGroup(of: T?.self) { group in
            group.addTask { try await body() }
            group.addTask {
                try await Task.sleep(nanoseconds: UInt64(max(seconds, 0) * 1_000_000_000))
                return nil
            }
            defer { group.cancelAll() }
            guard let first = try await group.next(), let value = first else { throw LPError(.metadataFetchTimedOut) }
            return value
        }
    }

    /// The metadata of the page at `request`, built as a Sendable description.
    private static func fetch(_ request: URLRequest, subresources: Bool, session: URLSession) async throws -> FetchedMetadata {
        guard let url = request.url else { throw LPError(.metadataFetchFailed) }
        if url.isFileURL { return try fileMetadata(url) }
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
            throw LPError(.metadataFetchNotAllowed)
        }
        let (data, response) = try await load(request, session: session)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw LPError(.metadataFetchFailed, userInfo: [NSLocalizedDescriptionKey: "HTTP status \(http.statusCode)"])
        }
        let finalURL = response.url ?? url
        let metadata = FetchedMetadata(originalURL: url, url: finalURL)
        var result = metadata
        let mime = response.mimeType?.lowercased() ?? ""
        if mime.hasPrefix("image/") {
            result.title = finalURL.lastPathComponent
            result.image = (data, mime)
            return result
        }
        let html = HTMLMetadata.decode(data.prefix(1_000_000), textEncodingName: response.textEncodingName)
        let found = HTMLMetadata(html: html, baseURL: finalURL)
        result.title = found.title
        result.remoteVideoURL = found.videoURL
        guard subresources else { return result }

        let iconURL = found.iconURL ?? URL(string: "/favicon.ico", relativeTo: finalURL)?.absoluteURL
        async let icon = image(at: iconURL, session: session)
        async let image = image(at: found.imageURL, session: session)
        result.icon = await icon
        result.image = await image
        return result
    }

    /// An image's bytes and MIME type, or nil when it can't be loaded or isn't an image.
    private static func image(at url: URL?, session: URLSession) async -> (Data, String)? {
        guard let url else { return nil }
        guard let (data, response) = try? await load(URLRequest(url: url), session: session), !data.isEmpty else { return nil }
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) { return nil }
        let mime = response.mimeType?.lowercased() ?? ""
        if mime.hasPrefix("image/") { return (data, mime) }
        // Servers often send icons as octet streams: trust the extension.
        if let type = UTType(filenameExtension: url.pathExtension), type.conforms(to: .image) {
            return (data, type.preferredMIMEType ?? "image/png")
        }
        return nil
    }

    private static func load(_ request: URLRequest, session: URLSession) async throws -> (Data, URLResponse) {
        let state = LoadState()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<(Data, URLResponse), any Error>) in
                let task = session.dataTask(with: request) { data, response, error in
                    if let error {
                        continuation.resume(throwing: error)
                    } else if let response {
                        continuation.resume(returning: (data ?? Data(), response))
                    } else {
                        continuation.resume(throwing: URLError(.badServerResponse))
                    }
                }
                if state.start(task) { task.resume() } else { task.cancel(); task.resume() }
            }
        } onCancel: {
            state.cancel()
        }
    }

    private final class LoadState: @unchecked Sendable {
        private let lock = NSLock()
        private var task: URLSessionDataTask?
        private var cancelled = false
        /// Keeps the task; false when the load was already cancelled.
        func start(_ task: URLSessionDataTask) -> Bool {
            lock.withLock {
                self.task = task
                return !cancelled
            }
        }
        func cancel() {
            lock.withLock {
                cancelled = true
                return task
            }?.cancel()
        }
    }

    private static func fileMetadata(_ url: URL) throws -> FetchedMetadata {
        var result = FetchedMetadata(originalURL: url, url: url)
        result.title = url.lastPathComponent
        if let type = UTType(filenameExtension: url.pathExtension), type.conforms(to: .image),
           let data = try? Data(contentsOf: url) {
            result.image = (data, type.preferredMIMEType ?? "image/png")
        }
        return result
    }

    /// The metadata as values, which can cross tasks.
    struct FetchedMetadata: Sendable {
        var originalURL: URL
        var url: URL
        var title: String?
        var remoteVideoURL: URL?
        var icon: (Data, String)?
        var image: (Data, String)?

        init(originalURL: URL, url: URL) {
            self.originalURL = originalURL
            self.url = url
        }

        func make() -> LPLinkMetadata {
            let metadata = LPLinkMetadata()
            metadata.originalURL = originalURL
            metadata.url = url
            metadata.title = title
            metadata.remoteVideoURL = remoteVideoURL
            metadata.iconProvider = icon.map(Self.provider)
            metadata.imageProvider = image.map(Self.provider)
            return metadata
        }

        /// An item provider with the image's bytes, under the type its MIME type names.
        static func provider(_ image: (Data, String)) -> NSItemProvider {
            let (data, mime) = image
            let type = UTType(mimeType: mime)?.identifier ?? UTType.image.identifier
            let provider = NSItemProvider()
            provider.registerDataRepresentation(forTypeIdentifier: type, visibility: .all) { completion in
                completion(data, nil)
                return nil
            }
            return provider
        }
    }
}

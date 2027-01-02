// AsyncImage: an image loaded from a URL, with a placeholder while it loads.
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import UIKit

/// Where an async image is in loading.
public enum AsyncImagePhase: Sendable {
    case empty
    case success(Image)
    case failure(any Error)

    public var image: Image? {
        if case .success(let image) = self { return image }
        return nil
    }

    public var error: (any Error)? {
        if case .failure(let error) = self { return error }
        return nil
    }
}

/// Loads image data for `AsyncImage`. Tests and apps can replace `load` to serve images another way.
public enum _AsyncImageLoader {
    nonisolated(unsafe) public static var load: @Sendable (URL) async throws -> Data = { url in
        if url.isFileURL { return try Data(contentsOf: url) }
        let (data, response) = try await URLSession.shared.data(from: url)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) { throw URLError(.badServerResponse) }
        return data
    }

    /// Loads a request's image data. A plain request for a URL goes through `load`; others are sent as they are.
    nonisolated(unsafe) public static var loadRequest: @Sendable (URLRequest) async throws -> Data = { request in
        guard let url = request.url else { throw URLError(.badURL) }
        if url.isFileURL || request == URLRequest(url: url) { return try await _AsyncImageLoader.load(url) }
        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) { throw URLError(.badServerResponse) }
        return data
    }
}

/// What an `AsyncImage` with content and placeholder closures shows.
public typealias _AsyncImageConditionalContent<I: View, P: View> = _ConditionalContent<I, P>

struct _AsyncImageDecodingError: Error {}

/// A view that loads and shows an image from a URL.
public struct AsyncImage<Content: View>: View {
    let request: URLRequest?
    let scale: CGFloat
    let transaction: Transaction
    let content: (AsyncImagePhase) -> Content
    @State private var phase: AsyncImagePhase = .empty
    @State private var loadedRequest: URLRequest?

    /// The image, at its own size, and a gray placeholder while it loads or if it fails.
    public init(url: URL?, scale: CGFloat = 1) where Content == _AsyncImageDefault {
        self.init(url: url, scale: scale, transaction: Transaction()) { _AsyncImageDefault(phase: $0) }
    }

    public init<I: View, P: View>(url: URL?, scale: CGFloat = 1, @ViewBuilder content: @escaping (Image) -> I, @ViewBuilder placeholder: @escaping () -> P)
    where Content == _ConditionalContent<I, P> {
        self.init(url: url, scale: scale, transaction: Transaction()) { phase in
            if let image = phase.image { content(image) } else { placeholder() }
        }
    }

    public init(url: URL?, scale: CGFloat = 1, transaction: Transaction = Transaction(), @ViewBuilder content: @escaping (AsyncImagePhase) -> Content) {
        self.init(request: url.map { URLRequest(url: $0) }, scale: scale, transaction: transaction, content: content)
    }

    /// The image the request loads, at its own size, and a gray placeholder while it loads or if it fails.
    public init(request: URLRequest, scale: CGFloat = 1) where Content == _AsyncImageDefault {
        self.init(request: request, scale: scale, transaction: Transaction()) { _AsyncImageDefault(phase: $0) }
    }

    public init<I: View, P: View>(request: URLRequest?, scale: CGFloat = 1, @ViewBuilder content: @escaping (Image) -> I,
                                  @ViewBuilder placeholder: @escaping () -> P) where Content == _AsyncImageConditionalContent<I, P> {
        self.init(request: request, scale: scale, transaction: Transaction()) { phase in
            if let image = phase.image { content(image) } else { placeholder() }
        }
    }

    public init(request: URLRequest?, scale: CGFloat = 1, transaction: Transaction = Transaction(),
                @ViewBuilder content: @escaping (AsyncImagePhase) -> Content) {
        self.request = request
        self.scale = scale
        self.transaction = transaction
        self.content = content
    }

    public var body: some View {
        content(loadedRequest == request ? phase : .empty)
            .task(id: request) { await load() }
    }

    @MainActor private func load() async {
        guard let request else {
            phase = .empty
            loadedRequest = nil
            return
        }
        if loadedRequest != request { phase = .empty }
        do {
            let data = try await _AsyncImageLoader.loadRequest(request)
            try Task.checkCancellation()
            guard let image = UIImage(data: data, scale: scale) else { throw _AsyncImageDecodingError() }
            phase = .success(Image(uiImage: image))
        } catch is CancellationError {
            return
        } catch {
            phase = .failure(error)
        }
        loadedRequest = request
    }
}

/// What `AsyncImage(url:)` shows.
public struct _AsyncImageDefault: View {
    let phase: AsyncImagePhase
    public var body: some View {
        if let image = phase.image { image } else { Color(uiColor: .secondarySystemFill) }
    }
}

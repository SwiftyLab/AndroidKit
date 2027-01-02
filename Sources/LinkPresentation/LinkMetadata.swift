import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import UIKitFoundationShims
import UniformTypeIdentifiers

/// A link's preview details as a value: what `LPLinkMetadata` holds, with the icon, image and video kept as
/// attachments. It fetches a page as `LPMetadataProvider` does, converts from an `LPLinkMetadata`, and is `Codable`
/// (attachments included).
public struct LinkMetadata: Sendable {
    /// Which piece of media an attachment is.
    public struct Attachment: Sendable {
        let _key: String

        public static var image: LinkMetadata.Attachment { LinkMetadata.Attachment(_key: "image") }
        public static var icon: LinkMetadata.Attachment { LinkMetadata.Attachment(_key: "icon") }
        public static var video: LinkMetadata.Attachment { LinkMetadata.Attachment(_key: "video") }
    }

    /// The URL the metadata describes, after redirects.
    public var url: URL
    /// The URL that was asked for.
    public var originalURL: URL
    public var title: String?
    /// A video on the web to play in the preview.
    public var remoteVideo: URL?

    /// The attachments by key: bytes with their type, or an item provider read when they're needed.
    var _media: [String: _Media] = [:]

    enum _Media: Sendable {
        case data(Data, typeIdentifier: String)
        case provider(NSItemProvider)
    }

    /// Metadata with only the URL (as both `url` and `originalURL`).
    public init(url: URL) {
        self.url = url
        originalURL = url
    }

    /// The metadata an `LPLinkMetadata` holds; nil when it has neither a URL nor an original URL.
    public init?(_ metadata: sending LPLinkMetadata) {
        guard let url = metadata.url ?? metadata.originalURL else { return nil }
        self.url = url
        originalURL = metadata.originalURL ?? url
        title = metadata.title
        remoteVideo = metadata.remoteVideoURL
        if let provider = metadata.iconProvider { _media[Attachment.icon._key] = .provider(provider) }
        if let provider = metadata.imageProvider { _media[Attachment.image._key] = .provider(provider) }
        if let provider = metadata.videoProvider { _media[Attachment.video._key] = .provider(provider) }
    }

    /// Fetches the page's metadata as `LPMetadataProvider` does; throws an `LPError`.
    public init(fetching url: URL, timeout: Duration = .seconds(30), includeSubresources: Bool = true) async throws {
        try await self.init(fetching: URLRequest(url: url), timeout: timeout, includeSubresources: includeSubresources)
    }

    public init(fetching request: URLRequest, timeout: Duration = .seconds(30), includeSubresources: Bool = true) async throws {
        try await self.init(fetching: request, timeout: timeout, includeSubresources: includeSubresources, session: .shared)
    }

    init(fetching request: URLRequest, timeout: Duration, includeSubresources: Bool, session: URLSession) async throws {
        let parts = timeout.components
        let seconds = Double(parts.seconds) + Double(parts.attoseconds) / 1e18
        let found = try await LPMetadataProvider.fetchDescription(request, timeout: seconds, subresources: includeSubresources,
                                                                  session: session)
        url = found.url
        originalURL = found.originalURL
        title = found.title
        remoteVideo = found.remoteVideoURL
        if let icon = found.icon { _media[Attachment.icon._key] = .data(icon.0, typeIdentifier: Self.type(icon.1)) }
        if let image = found.image { _media[Attachment.image._key] = .data(image.0, typeIdentifier: Self.type(image.1)) }
    }

    static func type(_ mime: String) -> String { UTType(mimeType: mime)?.identifier ?? UTType.image.identifier }

    /// The attachment's bytes and type, read from its item provider if it has one.
    func _mediaData(_ attachment: Attachment) -> (data: Data, typeIdentifier: String)? {
        switch _media[attachment._key] {
        case .data(let data, let type)?: return (data, type)
        case .provider(let provider)?: return Self.read(provider)
        case nil: return nil
        }
    }

    /// Reads a provider's first representation, waiting for it: providers load on a queue of their own.
    private static func read(_ provider: NSItemProvider) -> (data: Data, typeIdentifier: String)? {
        guard let type = provider.registeredTypeIdentifiers.first else { return nil }
        let result = _ReadResult()
        let done = DispatchSemaphore(value: 0)
        _ = provider.loadDataRepresentation(forTypeIdentifier: type) { data, _ in
            result.data = data
            done.signal()
        }
        guard done.wait(timeout: .now() + 10) == .success, let data = result.data else { return nil }
        return (data, type)
    }

    private final class _ReadResult: @unchecked Sendable {
        var data: Data?
    }
}

extension LinkMetadata: Codable {
    private enum CodingKeys: String, CodingKey {
        case url, originalURL, title, remoteVideo, media
    }

    private struct MediaEntry: Codable {
        var attachment: String
        var typeIdentifier: String
        var data: Data
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(url, forKey: .url)
        try container.encode(originalURL, forKey: .originalURL)
        try container.encodeIfPresent(title, forKey: .title)
        try container.encodeIfPresent(remoteVideo, forKey: .remoteVideo)
        let media = _media.keys.sorted().compactMap { key -> MediaEntry? in
            _mediaData(Attachment(_key: key)).map { MediaEntry(attachment: key, typeIdentifier: $0.typeIdentifier, data: $0.data) }
        }
        if !media.isEmpty { try container.encode(media, forKey: .media) }
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        url = try container.decode(URL.self, forKey: .url)
        originalURL = try container.decode(URL.self, forKey: .originalURL)
        title = try container.decodeIfPresent(String.self, forKey: .title)
        remoteVideo = try container.decodeIfPresent(URL.self, forKey: .remoteVideo)
        for entry in try container.decodeIfPresent([MediaEntry].self, forKey: .media) ?? [] {
            _media[entry.attachment] = .data(entry.data, typeIdentifier: entry.typeIdentifier)
        }
    }
}

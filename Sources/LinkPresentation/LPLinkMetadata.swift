import Foundation
import UIKitFoundationShims

/// What a link shows in a preview: its title, icon, image and video. `LPMetadataProvider` fills one in from a
/// web page; a share sheet item can also make one by hand.
open class LPLinkMetadata: NSObject, NSCopying, @unchecked Sendable {
    /// The URL that was asked for.
    open var originalURL: URL?
    /// The URL the metadata describes, after redirects.
    open var url: URL?
    open var title: String?
    /// The site's icon, as image data.
    open var iconProvider: NSItemProvider?
    /// The page's representative image, as image data.
    open var imageProvider: NSItemProvider?
    /// A video to play in the preview, as video data.
    open var videoProvider: NSItemProvider?
    /// A video on the web to play in the preview.
    open var remoteVideoURL: URL?

    public override init() { super.init() }

    open func copy(with zone: NSZone? = nil) -> Any {
        let copy = LPLinkMetadata()
        copy.originalURL = originalURL
        copy.url = url
        copy.title = title
        copy.iconProvider = iconProvider
        copy.imageProvider = imageProvider
        copy.videoProvider = videoProvider
        copy.remoteVideoURL = remoteVideoURL
        return copy
    }

    open override var description: String {
        "<LPLinkMetadata url: \(url?.absoluteString ?? "nil"), title: \(title ?? "nil")>"
    }
}

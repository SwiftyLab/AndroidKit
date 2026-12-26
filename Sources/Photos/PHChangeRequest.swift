import Foundation
import UIKit
import UIKitPlatform
import UIKitFoundationShims
import CoreLocation
import UniformTypeIdentifiers

/// The requests a `performChanges` block makes, collected while it runs.
enum _PHChangeTransaction {
    enum Request {
        case createImage(UIImage, PHObjectPlaceholder)
        case createFile(URL, isVideo: Bool, PHObjectPlaceholder)
        case createData(Data, PHObjectPlaceholder)
        case unsupported(String)
    }

    /// The requests a block running on `thread` makes.
    private struct Recording {
        let thread: Thread
        var requests: [Request] = []
    }

    /// Held for a whole change block and its changes, so they're made one set at a time, as on iOS. Recursive, so
    /// a change block may wait for another set of changes.
    private static let serial = NSRecursiveLock()
    private static let lock = NSLock()
    nonisolated(unsafe) private static var current: Recording?

    /// Runs the block with the requests it makes recorded, then makes them, on the calling thread. Nil when every
    /// change was made.
    static func perform(_ block: () -> Void) -> (any Error)? {
        serial.lock(); defer { serial.unlock() }
        let outer = lock.withLock { () -> Recording? in
            let outer = current
            current = Recording(thread: Thread.current)
            return outer
        }
        block()
        let made = lock.withLock { () -> [Request] in
            let made = current?.requests ?? []
            current = outer
            return made
        }
        return commit(made)
    }

    /// Records a request; false outside a change block (or on another thread than the block's), where iOS raises
    /// an exception.
    @discardableResult static func add(_ request: Request) -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard current?.thread === Thread.current else { return false }
        current!.requests.append(request)
        return true
    }

    private static func scratchFile(_ name: String) -> URL {
        let dir = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true).appendingPathComponent("Photos-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent(name)
    }

    private static func mimeType(forExtension ext: String, isVideo: Bool) -> String {
        switch ext.lowercased() {
        case "jpg", "jpeg": return "image/jpeg"
        case "png": return "image/png"
        case "gif": return "image/gif"
        case "webp": return "image/webp"
        case "heic", "heif": return "image/heic"
        case "mp4", "m4v": return "video/mp4"
        case "mov": return "video/quicktime"
        case "3gp": return "video/3gpp"
        case "webm": return "video/webm"
        case "mkv": return "video/x-matroska"
        default: return isVideo ? "video/mp4" : "image/jpeg"
        }
    }

    /// Makes the changes, in order, on the calling thread, stopping at the first failure. Nil when all were made.
    static func commit(_ requests: [Request]) -> (any Error)? {
        if case .unsupported(let what)? = requests.first(where: { if case .unsupported = $0 { return true } else { return false } }) {
            return PHPhotosError.make(.changeNotSupported, "\(what) isn't supported on Android")
        }
        guard !requests.isEmpty else { return nil }
        guard let services = MediaPlatform.current else {
            return PHPhotosError.make(.accessRestricted, "Saving to the photo library isn't available")
        }
        for request in requests {
            let file: URL, mime: String, video: Bool, scratch: Bool
            switch request {
            case .createImage(let image, _):
                let opaque = image.cgImage.map { $0.alphaInfo == .none || $0.alphaInfo == .noneSkipFirst || $0.alphaInfo == .noneSkipLast } ?? true
                guard let data = (opaque ? image.jpegData(compressionQuality: 0.92) : nil) ?? image.pngData() else {
                    return PHPhotosError.make(.invalidResource, "Couldn't encode the image")
                }
                let jpeg = data.starts(with: [0xFF, 0xD8])
                file = scratchFile("IMG_\(Int(Date().timeIntervalSince1970 * 1000)).\(jpeg ? "jpg" : "png")")
                guard (try? data.write(to: file)) != nil else { return PHPhotosError.make(.notEnoughSpace, "Couldn't write the image") }
                mime = jpeg ? "image/jpeg" : "image/png"
                video = false
                scratch = true
            case .createData(let data, _):
                let isPNG = data.starts(with: [0x89, 0x50, 0x4E, 0x47])
                file = scratchFile("IMG_\(Int(Date().timeIntervalSince1970 * 1000)).\(isPNG ? "png" : "jpg")")
                guard (try? data.write(to: file)) != nil else { return PHPhotosError.make(.notEnoughSpace, "Couldn't write the image") }
                mime = isPNG ? "image/png" : "image/jpeg"
                video = false
                scratch = true
            case .createFile(let url, let isVideo, _):
                guard FileManager.default.isReadableFile(atPath: url.path) else {
                    return PHPhotosError.make(.missingResource, "No file at \(url.path)")
                }
                file = url
                mime = mimeType(forExtension: url.pathExtension, isVideo: isVideo)
                video = isVideo
                scratch = false
            case .unsupported:
                continue
            }
            let failure = services.saveToLibrary(path: file.path, mimeType: mime, isVideo: video)
            if scratch { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
            if let failure { return PHPhotosError.make(.internalError, failure) }
        }
        return nil
    }
}

/// The base of the requests a `performChanges` block makes.
open class PHChangeRequest: NSObject, @unchecked Sendable {
    override init() { super.init() }
}

/// A request, inside `performChanges`, to add a photo or video to the library. Only creation works on Android:
/// deleting assets and changing their properties fail the change block. On a creation request, the properties
/// other than the resources (the date, location, favorite, caption...) aren't saved.
open class PHAssetChangeRequest: PHChangeRequest, @unchecked Sendable {
    private let placeholder: PHObjectPlaceholder?

    /// For the class methods that make requests; use them instead.
    public required init(_placeholder placeholder: PHObjectPlaceholder?) {
        self.placeholder = placeholder
        super.init()
    }

    /// A request to change the asset's properties: not supported on Android.
    public convenience init(for asset: PHAsset) {
        self.init(_placeholder: nil)
        _PHChangeTransaction.add(.unsupported("Changing an asset"))
    }

    private static func newPlaceholder() -> PHObjectPlaceholder {
        PHObjectPlaceholder(localIdentifier: "androidkit-created/\(UUID().uuidString)")
    }

    /// Adds the image as a JPEG (PNG when it has transparency) under `Pictures/<app name>`.
    @discardableResult
    open class func creationRequestForAsset(from image: UIImage) -> Self {
        let placeholder = newPlaceholder()
        _PHChangeTransaction.add(.createImage(image, placeholder))
        return Self(_placeholder: placeholder)
    }

    @discardableResult
    open class func creationRequestForAssetFromImage(atFileURL fileURL: URL) -> Self? {
        let placeholder = newPlaceholder()
        _PHChangeTransaction.add(.createFile(fileURL, isVideo: false, placeholder))
        return Self(_placeholder: placeholder)
    }

    /// Adds the video under `Movies/<app name>`.
    @discardableResult
    open class func creationRequestForAssetFromVideo(atFileURL fileURL: URL) -> Self? {
        let placeholder = newPlaceholder()
        _PHChangeTransaction.add(.createFile(fileURL, isVideo: true, placeholder))
        return Self(_placeholder: placeholder)
    }

    /// Not supported on Android: deleting needs the user's consent through a system dialog. Takes the assets as
    /// iOS does: a `PHFetchResult<PHAsset>`, or an array `as NSArray`.
    open class func deleteAssets(_ assets: any NSFastEnumeration) {
        _PHChangeTransaction.add(.unsupported("Deleting assets"))
    }

    /// The created asset's stand-in. Its identifier isn't the new item's: MediaStore assigns that when saving.
    open var placeholderForCreatedAsset: PHObjectPlaceholder? { placeholder }

    /// Changing an existing asset fails the change block.
    private func changed() { if placeholder == nil { _PHChangeTransaction.add(.unsupported("Changing an asset")) } }

    open var creationDate: Date? { didSet { changed() } }
    open var isFavorite = false { didSet { changed() } }
    open var isHidden = false { didSet { changed() } }
    open var rating = PHAsset.Rating.unset { didSet { changed() } }
    open var caption: String? { didSet { changed() } }
    open var location: CLLocation? { didSet { changed() } }
    open var timeZone: TimeZone? { didSet { changed() } }

    open func addKeyword(_ keyword: String) { changed() }
    open func removeKeyword(_ keyword: String) { changed() }
    /// A change to an asset's properties, as the others: it fails the change block.
    open func setLivePhotoVideoPlaybackEnabled(_ enabled: Bool) { changed() }

    /// Android lets an app change only the photos it added itself, through a request the user confirms, which
    /// Photos doesn't make: setting an output fails the change block, on a creation request too.
    open var contentEditingOutput: PHContentEditingOutput? {
        didSet { _PHChangeTransaction.add(.unsupported("Saving an edit to an asset")) }
    }

    /// Fails the change block: there are no edits to revert on Android.
    open func revertAssetContentToOriginal() { _PHChangeTransaction.add(.unsupported("Reverting an asset")) }
    open func revertAssetContent(to choice: PHAsset.OriginalResourceChoice) { _PHChangeTransaction.add(.unsupported("Reverting an asset")) }
}

/// Options for a resource added with `PHAssetCreationRequest`.
open class PHAssetResourceCreationOptions: NSObject, @unchecked Sendable {
    open var originalFilename: String?
    open var uniformTypeIdentifier: String?
    open var shouldMoveFile = false
    /// The file's type; the MIME type it's saved with when given.
    open var contentType: UTType?
    public override init() { super.init() }
}

/// A creation request built from resources: one photo or one video per request on Android.
open class PHAssetCreationRequest: PHAssetChangeRequest, @unchecked Sendable {
    private var added = false
    /// Android keeps one file per item: the choice doesn't matter.
    open var originalResourceChoice = PHAsset.OriginalResourceChoice.compressed

    open class func forAsset() -> Self { Self(_placeholder: PHObjectPlaceholder(localIdentifier: "androidkit-created/\(UUID().uuidString)")) }

    open class func supportsAssetResourceTypes(_ types: [NSNumber]) -> Bool {
        types.allSatisfy { $0.intValue == PHAssetResourceType.photo.rawValue || $0.intValue == PHAssetResourceType.video.rawValue }
    }

    open func addResource(with type: PHAssetResourceType, fileURL: URL, options: PHAssetResourceCreationOptions?) {
        guard let placeholder = placeholderForCreatedAsset, !added, type == .photo || type == .video else {
            _PHChangeTransaction.add(.unsupported("Adding more than one photo or video resource"))
            return
        }
        added = true
        _PHChangeTransaction.add(.createFile(fileURL, isVideo: type == .video, placeholder))
    }

    open func addResource(with type: PHAssetResourceType, data: Data, options: PHAssetResourceCreationOptions?) {
        guard let placeholder = placeholderForCreatedAsset, !added, type == .photo else {
            _PHChangeTransaction.add(.unsupported("Adding this resource"))
            return
        }
        added = true
        _PHChangeTransaction.add(.createData(data, placeholder))
    }
}

import Foundation
import CoreLocation
import UIKit
import AVFoundation
import UIKitPlatform
import UniformTypeIdentifiers

/// What an app recorded about its edit, so it can pick the edit up again.
open class PHAdjustmentData: NSObject, @unchecked Sendable {
    open private(set) var formatIdentifier: String
    open private(set) var formatVersion: String
    open private(set) var data: Data

    public init(formatIdentifier: String, formatVersion: String, data: Data) {
        self.formatIdentifier = formatIdentifier
        self.formatVersion = formatVersion
        self.data = data
        super.init()
    }
}

public typealias PHContentEditingInputRequestID = Int
public let PHContentEditingInputResultIsInCloudKey = "PHContentEditingInputResultIsInCloudKey"
public let PHContentEditingInputCancelledKey = "PHContentEditingInputCancelledKey"
public let PHContentEditingInputErrorKey = "PHContentEditingInputErrorKey"

/// How to prepare an asset for editing. Android's media have no adjustments to hand back, so
/// `canHandleAdjustmentData` is never asked.
open class PHContentEditingInputRequestOptions: NSObject, @unchecked Sendable {
    open var canHandleAdjustmentData: (PHAdjustmentData) -> Bool = { _ in false }
    open var isNetworkAccessAllowed = false
    open var progressHandler: ((Double, UnsafeMutablePointer<ObjCBool>) -> Void)?
    open var skipsDisplaySizeImage = false
    open var originalResourceChoice = PHAsset.OriginalResourceChoice.compressed
    public override init() { super.init() }
}

/// An asset ready to edit: a photo's file copied to `fullSizeImageURL` with a screen-sized image, or a video as
/// an `AVAsset`.
open class PHContentEditingInput: NSObject, @unchecked Sendable {
    let asset: PHAsset
    private let fullSizeURL: URL?
    private let displayImage: UIImage?

    init(asset: PHAsset, fullSizeImageURL: URL?, displaySizeImage: UIImage?) {
        self.asset = asset
        fullSizeURL = fullSizeImageURL
        displayImage = displaySizeImage
        super.init()
    }

    open var mediaType: PHAssetMediaType { asset.mediaType }
    open var mediaSubtypes: PHAssetMediaSubtype { asset.mediaSubtypes }
    open var creationDate: Date? { asset.creationDate }
    open var location: CLLocation? { asset.location }
    open var contentType: UTType? { asset.contentType }
    @available(*, deprecated, renamed: "contentType")
    open var uniformTypeIdentifier: String? { contentType?.identifier }
    open var playbackStyle: PHAsset.PlaybackStyle { asset.playbackStyle }
    /// Android's media have none.
    open var adjustmentData: PHAdjustmentData? { nil }
    open var displaySizeImage: UIImage? { displayImage }
    /// A copy of the photo's file, made for this input.
    open var fullSizeImageURL: URL? { fullSizeURL }
    /// 1 (up): the file is copied as stored, and Android's decoders apply its Exif orientation when reading it.
    open var fullSizeImageOrientation: Int32 { 1 }
    /// The video, played from its `content://` URI.
    open var audiovisualAsset: AVAsset? {
        guard asset.mediaType == .video, let url = URL(string: asset.localIdentifier) else { return nil }
        return AVURLAsset(url: url)
    }

    @available(*, deprecated, renamed: "audiovisualAsset")
    open var avAsset: AVAsset? { audiovisualAsset }

    private let livePhotoLock = NSLock()
    private var madeLivePhoto: PHLivePhoto??
    /// For a motion photo, its Live Photo: the copied file's still, and its video copied out to a file of its own
    /// the first time it's asked for, on the calling thread. Nil for other assets.
    open var livePhoto: PHLivePhoto? {
        livePhotoLock.withLock {
            if let madeLivePhoto { return madeLivePhoto }
            var made: PHLivePhoto?
            if asset.mediaType == .image, let fullSizeURL, asset._motionPhoto != nil,
               case .success(let livePhoto) = PHLivePhoto.load(fileURLs: [fullSizeURL], targetSize: .zero, contentMode: .default) {
                made = livePhoto
            }
            madeLivePhoto = .some(made)
            return made
        }
    }
}

/// Where an edit's result goes. Android lets an app change only the photos it added itself, through a request the
/// user confirms, which Photos doesn't make: setting it on a `PHAssetChangeRequest` fails the change, so save the
/// rendered file as a new asset instead.
open class PHContentEditingOutput: NSObject, @unchecked Sendable {
    private let directory: URL
    private let input: PHContentEditingInput?
    open var adjustmentData: PHAdjustmentData?

    public init(contentEditingInput: PHContentEditingInput) {
        input = contentEditingInput
        directory = Self.makeDirectory()
        super.init()
    }

    public init(placeholderForCreatedAsset: PHObjectPlaceholder) {
        input = nil
        directory = Self.makeDirectory()
        super.init()
    }

    private static func makeDirectory() -> URL {
        let dir = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true).appendingPathComponent("PHEdit-\(UUID().uuidString)",
                                                                                                         isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// The type `renderedContentURL` is for: JPEG for a photo, QuickTime movie for a video.
    open var defaultRenderedContentType: UTType? { input?.mediaType == .video ? .quickTimeMovie : .jpeg }
    open var supportedRenderedContentTypes: [UTType] { input?.mediaType == .video ? [.quickTimeMovie, .mpeg4Movie] : [.jpeg, .heic, .png] }

    /// Where to write the edited file, in the default type.
    open var renderedContentURL: URL {
        directory.appendingPathComponent("Rendered." + (defaultRenderedContentType?.preferredFilenameExtension ?? "jpg"))
    }

    /// Where to write the edited file in one of `supportedRenderedContentTypes`.
    open func renderedContentURL(for type: UTType) throws -> URL {
        guard supportedRenderedContentTypes.contains(type), let ext = type.preferredFilenameExtension else {
            throw PHPhotosError.make(.invalidResource, "\(type.identifier) isn't a type the edit can be rendered as")
        }
        return directory.appendingPathComponent("Rendered." + ext)
    }
}

extension PHAsset {
    private static let editingLock = NSLock()
    nonisolated(unsafe) private static var nextEditingID: PHContentEditingInputRequestID = 1
    nonisolated(unsafe) private static var cancelledEditing: Set<PHContentEditingInputRequestID> = []

    /// Prepares the asset for editing, off the main thread; the completion runs on the main thread.
    @discardableResult
    public func requestContentEditingInput(with options: PHContentEditingInputRequestOptions?,
                                           completionHandler: @escaping (PHContentEditingInput?, [AnyHashable: Any]) -> Void)
        -> PHContentEditingInputRequestID {
        let id = Self.editingLock.withLock { () -> PHContentEditingInputRequestID in
            let id = Self.nextEditingID
            Self.nextEditingID += 1
            return id
        }
        nonisolated(unsafe) let handler = completionHandler
        let skipDisplay = options?.skipsDisplaySizeImage ?? false
        let asset = self
        DispatchQueue.global().async {
            var info: [AnyHashable: Any] = [PHContentEditingInputResultIsInCloudKey: false]
            var input: PHContentEditingInput?
            if asset.mediaType == .video {
                input = PHContentEditingInput(asset: asset, fullSizeImageURL: nil, displaySizeImage: nil)
            } else {
                let ext = asset.contentType.preferredFilenameExtension ?? "jpg"
                let path = (NSTemporaryDirectory() as NSString).appendingPathComponent("PHEditInput-\(UUID().uuidString).\(ext)")
                let services = MediaPlatform.current
                let copied = services?.copyOriginal(identifier: asset.localIdentifier, to: path) ?? false
                    || services?.loadImageNow(identifier: asset.localIdentifier, maxWidth: 0, maxHeight: 0, to: path) ?? false
                if copied {
                    var display: UIImage?
                    if !skipDisplay {
                        let small = path + ".display"
                        if services?.loadImageNow(identifier: asset.localIdentifier, maxWidth: 1024, maxHeight: 1024, to: small) == true {
                            display = FileManager.default.contents(atPath: small).flatMap { UIImage(data: $0) }
                            try? FileManager.default.removeItem(atPath: small)
                        }
                    }
                    input = PHContentEditingInput(asset: asset, fullSizeImageURL: URL(fileURLWithPath: path), displaySizeImage: display)
                } else {
                    info[PHContentEditingInputErrorKey] = PHPhotosError.make(.missingResource, "Couldn't read \(asset.localIdentifier)")
                }
            }
            let result = input
            nonisolated(unsafe) let details = info
            DispatchQueue.main.async {
                let cancelled = Self.editingLock.withLock { Self.cancelledEditing.remove(id) != nil }
                if cancelled {
                    handler(nil, [PHContentEditingInputCancelledKey: true])
                } else {
                    handler(result, details)
                }
            }
        }
        return id
    }

    /// The completion then gets nil and `PHContentEditingInputCancelledKey`, unless it was already called.
    public func cancelContentEditingInputRequest(_ requestID: PHContentEditingInputRequestID) {
        _ = Self.editingLock.withLock { Self.cancelledEditing.insert(requestID) }
    }
}

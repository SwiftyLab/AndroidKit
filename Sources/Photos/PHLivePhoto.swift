import Foundation
import CoreGraphics
import UIKit
import UIKitPlatform

// Live Photos from Android's motion photos (see MotionPhoto.swift): the still is the photo's file, the video the
// MP4 appended to it, copied out to a file of its own.

public typealias PHLivePhotoRequestID = Int32
public let PHLivePhotoRequestIDInvalid: PHLivePhotoRequestID = 0
public let PHLivePhotoInfoIsDegradedKey = "PHLivePhotoInfoIsDegradedKey"
public let PHLivePhotoInfoErrorKey = "PHLivePhotoInfoErrorKey"
public let PHLivePhotoInfoCancelledKey = "PHLivePhotoInfoCancelledKey"

/// A still photo with a few seconds of video around it: on Android, a motion photo, or a photo and a video file
/// given together.
open class PHLivePhoto: NSObject, NSCopying, NSSecureCoding, @unchecked Sendable {
    /// The still's file.
    let imageURL: URL
    /// The video's file.
    let videoURL: URL
    /// When the still was taken in the video, in seconds, if known.
    let photoTime: Double?
    /// The still, decoded at the size it was asked for, if it has been.
    let image: UIImage?
    /// Files made for this Live Photo, removed with it.
    private var ownedFiles: [URL]

    /// The still's size, in pixels.
    open private(set) var size: CGSize

    init(imageURL: URL, videoURL: URL, size: CGSize, photoTime: Double?, image: UIImage?, ownedFiles: [URL]) {
        self.imageURL = imageURL
        self.videoURL = videoURL
        self.size = size
        self.photoTime = photoTime
        self.image = image
        self.ownedFiles = ownedFiles
        super.init()
    }

    deinit {
        for url in ownedFiles { try? FileManager.default.removeItem(at: url) }
    }

    /// The video, for `PHLivePhotoView` to play.
    public var _videoURL: URL { videoURL }
    /// The still, for `PHLivePhotoView` to show.
    public var _stillImage: UIImage? { image ?? FileManager.default.contents(atPath: imageURL.path).flatMap { UIImage(data: $0) } }
    /// When the still was taken in the video, in seconds, if known.
    public var _photoTime: Double? { photoTime }

    // MARK: Requests

    private static let lock = NSLock()
    nonisolated(unsafe) private static var nextID: PHLivePhotoRequestID = 1
    nonisolated(unsafe) private static var cancelled: Set<PHLivePhotoRequestID> = []
    nonisolated(unsafe) private static var pending: Set<PHLivePhotoRequestID> = []
    private static let queue = DispatchQueue(label: "PHLivePhoto.load", attributes: .concurrent)

    static func makeID() -> PHLivePhotoRequestID {
        lock.withLock {
            let id = nextID
            nextID = nextID == .max ? 1 : nextID + 1
            pending.insert(id)
            return id
        }
    }

    /// Whether the request was cancelled; it's no longer pending either way.
    static func finish(_ id: PHLivePhotoRequestID) -> Bool {
        lock.withLock {
            pending.remove(id)
            return cancelled.remove(id) != nil
        }
    }

    /// Makes a Live Photo from its files: a photo and a video (as iOS takes them), or a single motion photo, whose
    /// video is copied out to a temporary file. The handler runs on the main queue: first with a degraded Live
    /// Photo showing `image` when there is one, then with the result, or nil and `PHLivePhotoInfoErrorKey`.
    @discardableResult
    open class func request(withResourceFileURLs fileURLs: [URL], placeholderImage image: UIImage?, targetSize: CGSize,
                            contentMode: PHImageContentMode,
                            resultHandler: @escaping (PHLivePhoto?, [AnyHashable: Any]) -> Void) -> PHLivePhotoRequestID {
        let id = makeID()
        nonisolated(unsafe) let handler = resultHandler
        nonisolated(unsafe) let placeholder = image
        queue.async {
            let result = load(fileURLs: fileURLs, targetSize: targetSize, contentMode: contentMode)
            nonisolated(unsafe) let made = result
            DispatchQueue.main.async {
                if finish(id) {
                    handler(nil, [PHLivePhotoInfoCancelledKey: true])
                    return
                }
                switch made {
                case .success(let livePhoto):
                    if let placeholder {
                        let degraded = PHLivePhoto(imageURL: livePhoto.imageURL, videoURL: livePhoto.videoURL, size: livePhoto.size,
                                                   photoTime: livePhoto.photoTime, image: placeholder, ownedFiles: [])
                        handler(degraded, [PHLivePhotoInfoIsDegradedKey: true])
                    }
                    handler(livePhoto, [PHLivePhotoInfoIsDegradedKey: false])
                case .failure(let error):
                    handler(nil, [PHLivePhotoInfoErrorKey: error])
                }
            }
        }
        return id
    }

    /// The handler then gets nil and `PHLivePhotoInfoCancelledKey`, unless it was already called.
    open class func cancelRequest(withRequestID requestID: PHLivePhotoRequestID) {
        lock.withLock { if pending.contains(requestID) { cancelled.insert(requestID) } }
    }

    static func scratchURL(_ ext: String) -> URL {
        URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("PHLivePhoto-\(UUID().uuidString).\(ext)")
    }

    /// The Live Photo of these files, on the calling thread.
    static func load(fileURLs: [URL], targetSize: CGSize, contentMode: PHImageContentMode) -> Result<PHLivePhoto, NSError> {
        let videoExtensions: Set<String> = ["mov", "mp4", "m4v", "3gp"]
        let videos = fileURLs.filter { videoExtensions.contains($0.pathExtension.lowercased()) || isVideoFile($0) }
        let photos = fileURLs.filter { url in !videos.contains(url) }
        guard let photo = photos.first else {
            return .failure(PHPhotosError.make(.invalidResource, "A Live Photo needs a photo file"))
        }
        var owned: [URL] = []
        let video: URL
        var photoTime: Double?
        if let given = videos.first {
            video = given
        } else {
            let head = (try? FileHandle(forReadingFrom: photo)).map { file -> Data in
                defer { try? file.close() }
                return file.readData(ofLength: _MotionPhoto.headLength)
            } ?? Data()
            guard let info = _MotionPhoto.info(head: head) else {
                return .failure(PHPhotosError.make(.invalidResource, "\(photo.lastPathComponent) has no video: it isn't a motion photo"))
            }
            let extracted = scratchURL("mp4")
            guard _MotionPhoto.extractVideo(fromFileAt: photo.path, to: extracted.path) else {
                return .failure(PHPhotosError.make(.invalidResource, "Couldn't find the video in \(photo.lastPathComponent)"))
            }
            owned.append(extracted)
            video = extracted
            photoTime = info.photoTime
        }
        guard let data = FileManager.default.contents(atPath: photo.path), let still = UIImage(data: data) else {
            for url in owned { try? FileManager.default.removeItem(at: url) }
            return .failure(PHPhotosError.make(.invalidResource, "Couldn't decode \(photo.lastPathComponent)"))
        }
        let pixels = CGSize(width: still.size.width * still.scale, height: still.size.height * still.scale)
        return .success(PHLivePhoto(imageURL: photo, videoURL: video, size: fitted(pixels, into: targetSize, contentMode: contentMode),
                                    photoTime: photoTime, image: still, ownedFiles: owned))
    }

    /// The size scaled down to fit or fill the target, as a request's result is; the size itself for no target.
    static func fitted(_ size: CGSize, into target: CGSize, contentMode: PHImageContentMode) -> CGSize {
        guard target.width > 0, target.height > 0, size.width > 0, size.height > 0 else { return size }
        let fit = min(target.width / size.width, target.height / size.height)
        let fill = max(target.width / size.width, target.height / size.height)
        let scale = min(1, contentMode == .aspectFill ? fill : fit)
        return CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
    }

    /// Whether the file starts as an MP4 or QuickTime movie does.
    static func isVideoFile(_ url: URL) -> Bool {
        guard let file = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? file.close() }
        let start = [UInt8](file.readData(ofLength: 12))
        // A photo in an ISO box file (HEIC, AVIF) starts with `ftyp` too: its brand says it's an image.
        guard _MotionPhoto.isMP4(start, at: 0), start.count >= 12 else { return false }
        let brand = String(decoding: start[8..<12], as: UTF8.self)
        return !["heic", "heix", "mif1", "msf1", "avif", "heim", "heis"].contains(brand)
    }

    // MARK: Copying and coding

    /// A Live Photo can't change: the copy is itself.
    open func copy(with zone: NSZone? = nil) -> Any { self }

    open class var supportsSecureCoding: Bool { true }

    /// Encodes where its files are. They stay where they are after this, for a decoded copy to use.
    open func encode(with coder: NSCoder) {
        coder.encode(imageURL.path, forKey: "imagePath")
        coder.encode(videoURL.path, forKey: "videoPath")
        coder.encode(Double(size.width), forKey: "width")
        coder.encode(Double(size.height), forKey: "height")
        if let photoTime { coder.encode(photoTime, forKey: "photoTime") }
        ownedFiles = []
    }

    public required convenience init?(coder: NSCoder) {
        guard let image = coder.decodeObject(forKey: "imagePath") as? String,
              let video = coder.decodeObject(forKey: "videoPath") as? String else { return nil }
        let time = coder.containsValue(forKey: "photoTime") ? coder.decodeDouble(forKey: "photoTime") : nil
        self.init(imageURL: URL(fileURLWithPath: image), videoURL: URL(fileURLWithPath: video),
                  size: CGSize(width: coder.decodeDouble(forKey: "width"), height: coder.decodeDouble(forKey: "height")),
                  photoTime: time, image: nil, ownedFiles: [])
    }

    open override var description: String {
        "<PHLivePhoto \(Int(size.width))x\(Int(size.height)) \(imageURL.lastPathComponent) \(videoURL.lastPathComponent)>"
    }
}

/// How to load a Live Photo. The files are on the device, so network access and progress don't matter, and each
/// request delivers one result.
open class PHLivePhotoRequestOptions: NSObject, NSCopying, @unchecked Sendable {
    open var version: PHImageRequestOptionsVersion = .current
    open var deliveryMode: PHImageRequestOptionsDeliveryMode = .opportunistic
    open var isNetworkAccessAllowed = false
    open var progressHandler: PHAssetImageProgressHandler?
    /// Android decodes to standard range: this doesn't change the still.
    open var preferHDR = false

    public override init() { super.init() }

    open func copy(with zone: NSZone? = nil) -> Any {
        let copy = PHLivePhotoRequestOptions()
        copy.version = version
        copy.deliveryMode = deliveryMode
        copy.isNetworkAccessAllowed = isNetworkAccessAllowed
        copy.progressHandler = progressHandler
        copy.preferHDR = preferHDR
        return copy
    }
}

// MARK: Motion photos in the library

/// Which library items are motion photos, read from the start of their files once per version of the item.
enum _MotionPhotoCache {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var known: [String: _MotionPhotoInfo?] = [:]

    private static func key(_ record: LibraryAsset) -> String { "\(record.identifier)#\(record.modificationDate ?? 0)#\(record.fileSize ?? -1)" }

    /// The item's motion photo metadata, or nil when it isn't one. Reads the file on the calling thread the first
    /// time.
    static func info(for record: LibraryAsset) -> _MotionPhotoInfo? {
        guard !record.isVideo, mayBeMotionPhoto(record.mimeType) else { return nil }
        let key = key(record)
        if let cached = lock.withLock({ known[key] }) { return cached }
        var found: _MotionPhotoInfo?
        if let services = MediaPlatform.current {
            let path = (NSTemporaryDirectory() as NSString).appendingPathComponent("PHMotionHead-\(UUID().uuidString)")
            if services.copyOriginalPrefix(identifier: record.identifier, maxLength: _MotionPhoto.headLength, to: path),
               let head = FileManager.default.contents(atPath: path) {
                found = _MotionPhoto.info(head: head)
            }
            try? FileManager.default.removeItem(atPath: path)
        }
        lock.withLock { known[key] = .some(found) }
        return found
    }

    /// Motion photos are JPEG or HEIC files.
    static func mayBeMotionPhoto(_ mimeType: String?) -> Bool {
        guard let mime = mimeType?.lowercased() else { return true }
        return mime == "image/jpeg" || mime == "image/jpg" || mime == "image/heic" || mime == "image/heif"
    }

    static func reset() { lock.withLock { known = [:] } }
}

extension PHAsset {
    /// The motion photo metadata of the asset's file, or nil when it isn't one.
    var _motionPhoto: _MotionPhotoInfo? { _MotionPhotoCache.info(for: record) }
}

extension PHImageManager {
    /// A Live Photo of a motion photo: the still decoded to fit `targetSize`, and the video copied out to a file.
    /// Other assets get nil and `PHLivePhotoInfoErrorKey`. The handler runs on the main queue.
    @discardableResult
    public func requestLivePhoto(for asset: PHAsset, targetSize: CGSize, contentMode: PHImageContentMode,
                                 options: PHLivePhotoRequestOptions?,
                                 resultHandler: @escaping (PHLivePhoto?, [AnyHashable: Any]?) -> Void) -> PHImageRequestID {
        let id = makeID()
        markPending(id)
        nonisolated(unsafe) let handler = resultHandler
        let record = asset.record
        let (w, h) = PHImageManager.box(for: asset, targetSize: targetSize, contentMode: contentMode, resizeMode: .fast)
        DispatchQueue.global().async {
            let result = PHImageManager.loadLivePhoto(record: record, maxWidth: w, maxHeight: h)
            nonisolated(unsafe) let made = result
            DispatchQueue.main.async { [weak self] in
                if self?.takeCancelled(id) == true {
                    handler(nil, [PHLivePhotoInfoCancelledKey: true, PHImageResultRequestIDKey: id])
                    return
                }
                switch made {
                case .success(let livePhoto):
                    handler(livePhoto, [PHLivePhotoInfoIsDegradedKey: false, PHImageResultRequestIDKey: id])
                case .failure(let error):
                    handler(nil, [PHLivePhotoInfoErrorKey: error, PHImageResultRequestIDKey: id])
                }
            }
        }
        return id
    }

    /// The Live Photo of a library item, on the calling thread.
    static func loadLivePhoto(record: LibraryAsset, maxWidth: Int, maxHeight: Int) -> Result<PHLivePhoto, NSError> {
        guard let info = _MotionPhotoCache.info(for: record) else {
            return .failure(PHPhotosError.make(.requestNotSupportedForAsset, "\(record.identifier) isn't a motion photo"))
        }
        guard let services = MediaPlatform.current else {
            return .failure(PHPhotosError.make(.accessRestricted, "The photo library isn't available"))
        }
        let original = PHLivePhoto.scratchURL("jpg"), video = PHLivePhoto.scratchURL("mp4")
        defer { try? FileManager.default.removeItem(at: original) }
        guard services.copyOriginal(identifier: record.identifier, to: original.path),
              let data = FileManager.default.contents(atPath: original.path),
              let range = _MotionPhoto.videoRange(in: data, info: info),
              FileManager.default.createFile(atPath: video.path, contents: data.subdata(in: range)) else {
            try? FileManager.default.removeItem(at: video)
            return .failure(PHPhotosError.make(.missingResource, "Couldn't read the video of \(record.identifier)"))
        }
        // The still, upright and at the size asked for, through the same decoder as requestImage.
        let still = PHLivePhoto.scratchURL("jpg")
        guard services.loadImageNow(identifier: record.identifier, maxWidth: maxWidth, maxHeight: maxHeight, to: still.path),
              let stillData = FileManager.default.contents(atPath: still.path), let image = UIImage(data: stillData) else {
            try? FileManager.default.removeItem(at: still)
            try? FileManager.default.removeItem(at: video)
            return .failure(PHPhotosError.make(.invalidResource, "Couldn't decode the photo of \(record.identifier)"))
        }
        let size = CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
        return .success(PHLivePhoto(imageURL: still, videoURL: video, size: size, photoTime: info.photoTime, image: image,
                                    ownedFiles: [still, video]))
    }
}

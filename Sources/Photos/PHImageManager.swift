import Foundation
import CoreGraphics
import UIKit
import AVFoundation
import UIKitPlatform

public enum PHImageRequestOptionsVersion: Int, Sendable {
    case current = 0, unadjusted = 1, original = 2
}

public enum PHImageRequestOptionsDeliveryMode: Int, Sendable {
    case opportunistic = 0, highQualityFormat = 1, fastFormat = 2
}

public enum PHImageRequestOptionsResizeMode: Int, Sendable {
    case none = 0, fast = 1, exact = 2
}

public typealias PHAssetImageProgressHandler = (Double, (any Error)?, UnsafeMutablePointer<ObjCBool>, [AnyHashable: Any]?) -> Void

/// How to load an image. Android has no degraded first pass or iCloud downloads: each request delivers one
/// image, and `isNetworkAccessAllowed` and `progressHandler` don't matter.
open class PHImageRequestOptions: NSObject, @unchecked Sendable {
    open var version: PHImageRequestOptionsVersion = .current
    open var deliveryMode: PHImageRequestOptionsDeliveryMode = .opportunistic
    open var resizeMode: PHImageRequestOptionsResizeMode = .fast
    open var normalizedCropRect: CGRect = .zero
    open var isNetworkAccessAllowed = false
    /// Delivers the result before the request returns, on the calling thread.
    open var isSynchronous = false
    open var progressHandler: PHAssetImageProgressHandler?
    open var allowSecondaryDegradedImage = false
    /// Android decodes to standard range: these don't change the image.
    open var preferHDR = false
    open var targetHDRHeadroom: CGFloat = 0
    public override init() { super.init() }
}

public enum PHVideoRequestOptionsVersion: Int, Sendable {
    case current = 0, original = 1
}

public enum PHVideoRequestOptionsDeliveryMode: Int, Sendable {
    case automatic = 0, highQualityFormat = 1, mediumQualityFormat = 2, fastFormat = 3
}

public typealias PHAssetVideoProgressHandler = (Double, (any Error)?, UnsafeMutablePointer<ObjCBool>, [AnyHashable : Any]?) -> Void

open class PHVideoRequestOptions: NSObject, @unchecked Sendable {
    open var isNetworkAccessAllowed = false
    open var version: PHVideoRequestOptionsVersion = .current
    open var deliveryMode: PHVideoRequestOptionsDeliveryMode = .automatic
    /// Videos are local files on Android: this is never called.
    open var progressHandler: PHAssetVideoProgressHandler?
    public override init() { super.init() }
}

/// Loads assets' images (decoded by Android's `ImageDecoder`, which applies their EXIF orientation) and videos.
open class PHImageManager: NSObject, @unchecked Sendable {
    private static let shared = PHImageManager()
    private let lock = NSLock()
    private var nextID: PHImageRequestID = 1
    /// Image requests not yet delivered, and those of them cancelled.
    private var pending: Set<PHImageRequestID> = []
    private var cancelled: Set<PHImageRequestID> = []
    private static let decodeQueue = DispatchQueue(label: "PHImageManager.decode", attributes: .concurrent)

    open class func `default`() -> PHImageManager { shared }

    public override init() { super.init() }

    /// The largest box, in pixels, the image needs: one that fits (`.aspectFit`) or fills (`.aspectFill`) the
    /// target size, never bigger than the asset. Zero for the full image.
    static func box(for asset: PHAsset, targetSize: CGSize, contentMode: PHImageContentMode, resizeMode: PHImageRequestOptionsResizeMode) -> (Int, Int) {
        guard targetSize.width > 0, targetSize.height > 0, resizeMode != .none else { return (0, 0) }
        let w = Double(asset.pixelWidth), h = Double(asset.pixelHeight)
        guard w > 0, h > 0 else {
            let side = Int(max(targetSize.width, targetSize.height).rounded(.up))
            return (side, side)
        }
        let fit = min(Double(targetSize.width) / w, Double(targetSize.height) / h)
        let fill = max(Double(targetSize.width) / w, Double(targetSize.height) / h)
        let scale = min(1, contentMode == .aspectFill ? fill : fit)
        if scale >= 1 { return (0, 0) }
        return (max(1, Int((w * scale).rounded())), max(1, Int((h * scale).rounded())))
    }

    func makeID() -> PHImageRequestID {
        lock.withLock {
            let id = nextID
            nextID = nextID == .max ? 1 : nextID + 1
            return id
        }
    }

    func takeCancelled(_ id: PHImageRequestID) -> Bool {
        lock.withLock {
            pending.remove(id)
            return cancelled.remove(id) != nil
        }
    }

    private static func scratchPath() -> String {
        (NSTemporaryDirectory() as NSString).appendingPathComponent("PHImage-\(UUID().uuidString)")
    }

    private static func decode(_ path: String) -> UIImage? {
        defer { try? FileManager.default.removeItem(atPath: path) }
        guard let data = FileManager.default.contents(atPath: path) else { return nil }
        return UIImage(data: data)
    }

    private static func failure(_ id: PHImageRequestID, _ code: PHPhotosError.Code, _ message: String) -> [AnyHashable: Any] {
        [PHImageResultRequestIDKey: id, PHImageResultIsDegradedKey: false, PHImageErrorKey: PHPhotosError.make(code, message)]
    }

    /// Calls the handler once: on the main thread later, or before returning with `isSynchronous`.
    @discardableResult
    open func requestImage(for asset: PHAsset, targetSize: CGSize, contentMode: PHImageContentMode, options: PHImageRequestOptions?,
                           resultHandler: @escaping (UIImage?, [AnyHashable: Any]?) -> Void) -> PHImageRequestID {
        let id = makeID()
        let (w, h) = Self.box(for: asset, targetSize: targetSize, contentMode: contentMode, resizeMode: options?.resizeMode ?? .fast)
        let identifier = asset.localIdentifier, path = Self.scratchPath()
        let success: [AnyHashable: Any] = [PHImageResultRequestIDKey: id, PHImageResultIsDegradedKey: false, PHImageResultIsInCloudKey: false]

        if options?.isSynchronous == true {
            let loaded = MediaPlatform.current?.loadImageNow(identifier: identifier, maxWidth: w, maxHeight: h, to: path) ?? false
            if loaded, let image = Self.decode(path) {
                resultHandler(image, success)
            } else {
                resultHandler(nil, Self.failure(id, loaded ? .invalidResource : .missingResource, "Couldn't load the image of \(identifier)"))
            }
            return id
        }

        _ = lock.withLock { pending.insert(id) }
        nonisolated(unsafe) let handler = resultHandler
        let finish: (UIImage?, [AnyHashable: Any]) -> Void = { [weak self] image, info in
            nonisolated(unsafe) let image = image, info = info
            DispatchQueue.main.async {
                if self?.takeCancelled(id) == true {
                    handler(nil, [PHImageResultRequestIDKey: id, PHImageCancelledKey: true])
                } else {
                    handler(image, info)
                }
            }
        }
        _onMain {
            guard let services = MediaPlatform.current else {
                finish(nil, Self.failure(id, .accessRestricted, "The photo library isn't available"))
                return
            }
            let started = services.loadImage(identifier: identifier, maxWidth: w, maxHeight: h, to: path) { ok in
                guard ok else {
                    finish(nil, Self.failure(id, .missingResource, "Couldn't load the image of \(identifier)"))
                    return
                }
                Self.decodeQueue.async {
                    let image = Self.decode(path)
                    finish(image, image == nil ? Self.failure(id, .invalidResource, "Couldn't decode the image of \(identifier)") : success)
                }
            }
            if !started { finish(nil, Self.failure(id, .accessRestricted, "The photo library isn't available")) }
        }
        return id
    }

    /// Notes a request that hasn't been delivered yet, so it can be cancelled.
    func markPending(_ id: PHImageRequestID) { _ = lock.withLock { pending.insert(id) } }

    /// The handler then gets nil and `PHImageCancelledKey` (`PHLivePhotoInfoCancelledKey` for a Live Photo),
    /// unless it was already called.
    open func cancelImageRequest(_ requestID: PHImageRequestID) {
        lock.withLock { if pending.contains(requestID) { cancelled.insert(requestID) } }
    }

    /// A player item for the video, played from its `content://` URI.
    @discardableResult
    open func requestPlayerItem(forVideo asset: PHAsset, options: PHVideoRequestOptions?,
                                resultHandler: @escaping (AVPlayerItem?, [AnyHashable: Any]?) -> Void) -> PHImageRequestID {
        let id = makeID()
        nonisolated(unsafe) let handler = resultHandler
        let identifier = asset.localIdentifier, isVideo = asset.mediaType == .video
        DispatchQueue.global().async {
            guard isVideo, let url = URL(string: identifier) else {
                handler(nil, Self.failure(id, .requestNotSupportedForAsset, "\(identifier) isn't a video"))
                return
            }
            handler(AVPlayerItem(url: url), [PHImageResultRequestIDKey: id])
        }
        return id
    }

    /// An asset for the video at its `content://` URI; there's never an audio mix.
    @discardableResult
    open func requestAVAsset(forVideo asset: PHAsset, options: PHVideoRequestOptions?,
                             resultHandler: @escaping (AVAsset?, AVAudioMix?, [AnyHashable: Any]?) -> Void) -> PHImageRequestID {
        let id = makeID()
        nonisolated(unsafe) let handler = resultHandler
        let identifier = asset.localIdentifier, isVideo = asset.mediaType == .video
        DispatchQueue.global().async {
            guard isVideo, let url = URL(string: identifier) else {
                handler(nil, nil, Self.failure(id, .requestNotSupportedForAsset, "\(identifier) isn't a video"))
                return
            }
            handler(AVURLAsset(url: url), nil, [PHImageResultRequestIDKey: id])
        }
        return id
    }

    /// An export session for the video, with the preset. The handler gets nil (and no error) when the session
    /// can't export with it, as `AVAssetExportSession(asset:presetName:)` is nil for presets that re-encode.
    @discardableResult
    open func requestExportSession(forVideo asset: PHAsset, options: PHVideoRequestOptions?, exportPreset: String,
                                   resultHandler: @escaping (AVAssetExportSession?, [AnyHashable: Any]?) -> Void) -> PHImageRequestID {
        let id = makeID()
        nonisolated(unsafe) let handler = resultHandler
        let identifier = asset.localIdentifier, isVideo = asset.mediaType == .video
        DispatchQueue.global().async {
            guard isVideo, let url = URL(string: identifier) else {
                handler(nil, Self.failure(id, .requestNotSupportedForAsset, "\(identifier) isn't a video"))
                return
            }
            handler(AVAssetExportSession(asset: AVURLAsset(url: url), presetName: exportPreset), [PHImageResultRequestIDKey: id])
        }
        return id
    }
}

/// Kept for the API: nothing is cached ahead, each request loads its image.
open class PHCachingImageManager: PHImageManager, @unchecked Sendable {
    open var allowsCachingHighQualityImages = true

    open func startCachingImages(for assets: [PHAsset], targetSize: CGSize, contentMode: PHImageContentMode, options: PHImageRequestOptions?) {}
    open func stopCachingImages(for assets: [PHAsset], targetSize: CGSize, contentMode: PHImageContentMode, options: PHImageRequestOptions?) {}
    open func stopCachingImagesForAllAssets() {}
}

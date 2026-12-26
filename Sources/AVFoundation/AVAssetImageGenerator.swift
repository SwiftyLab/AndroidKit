import Foundation
import CoreGraphics
import CoreMedia
import UIKitPlatform
import UIKit

public typealias AVAssetImageGeneratorCompletionHandler = @Sendable (CMTime, CGImage?, CMTime, AVAssetImageGenerator.Result, (any Error)?) -> Void

/// Makes still images of an asset's video at given times, through Android's `MediaMetadataRetriever`. The tolerances
/// choose how the frame is found: both zero decodes the exact frame; otherwise it's the nearest sync frame (before,
/// after or either, as the tolerances allow).
open class AVAssetImageGenerator: NSObject, @unchecked Sendable {
    /// Which part of the picture is kept.
    public struct ApertureMode: RawRepresentable, Hashable, Sendable {
        public var rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let cleanAperture = ApertureMode(rawValue: "CleanAperture")
        public static let productionAperture = ApertureMode(rawValue: "ProductionAperture")
        public static let encodedPixels = ApertureMode(rawValue: "EncodedPixels")
    }

    /// Whether HDR video gives HDR images.
    public struct DynamicRangePolicy: RawRepresentable, Hashable, Sendable {
        public var rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let forceSDR = DynamicRangePolicy(rawValue: "ForceSDR")
        public static let matchSource = DynamicRangePolicy(rawValue: "MatchSource")
    }

    public enum Result: Int, Sendable {
        case succeeded = 0, failed = 1, cancelled = 2
    }

    /// The images for a list of times, as they're made.
    public struct Images: AsyncSequence, AsyncIteratorProtocol, @unchecked Sendable {
        public typealias AsyncIterator = Images

        /// An image, or why there's none, for one requested time.
        @frozen public enum Element: @unchecked Sendable {
            case success(requestedTime: CMTime, image: CGImage, actualTime: CMTime)
            case failure(requestedTime: CMTime, error: any Error)

            public var requestedTime: CMTime {
                switch self {
                case .success(let time, _, _), .failure(let time, _): return time
                }
            }

            public var image: CGImage {
                get throws {
                    switch self {
                    case .success(_, let image, _): return image
                    case .failure(_, let error): throw error
                    }
                }
            }

            public var actualTime: CMTime {
                get throws {
                    switch self {
                    case .success(_, _, let time): return time
                    case .failure(_, let error): throw error
                    }
                }
            }
        }

        let generator: AVAssetImageGenerator
        var times: [CMTime]

        public func makeAsyncIterator() -> Images { self }

        public mutating func next() async -> Element? {
            guard !times.isEmpty else { return nil }
            let time = times.removeFirst()
            do {
                let (image, actual) = try await generator.image(at: time)
                return .success(requestedTime: time, image: image, actualTime: actual)
            } catch {
                return .failure(requestedTime: time, error: error)
            }
        }
    }

    public let asset: AVAsset
    /// Whether the image is turned as the video is shown. Android's frames come upright either way.
    open var appliesPreferredTrackTransform = false
    /// The largest image to make (zero: the video's size), keeping the aspect ratio.
    open var maximumSize: CGSize = .zero
    open var apertureMode: ApertureMode? = .cleanAperture
    open var dynamicRangePolicy: DynamicRangePolicy = .forceSDR
    open var requestedTimeToleranceBefore: CMTime = .positiveInfinity
    open var requestedTimeToleranceAfter: CMTime = .positiveInfinity
    /// Draws the frames: the render size, background and the video track's transform, opacity and crop at the
    /// time. The composition's tracks must be the asset's own (its first video track is the frame drawn); custom
    /// compositors and Core Image filter handlers aren't run, and generating with one fails.
    open var videoComposition: AVVideoComposition? {
        get { lock.withLock { _videoComposition } }
        set { lock.withLock { _videoComposition = newValue?.copy() as? AVVideoComposition } }
    }
    private var _videoComposition: AVVideoComposition?
    /// Nil: custom compositors don't run on Android.
    open var customVideoCompositor: (any AVVideoCompositing)? { nil }

    private let lock = NSLock()
    private var generation = 0

    public init(asset: AVAsset) {
        self.asset = asset
        super.init()
        if MediaPlatform.isMainQueue { _ = _AssetLoader.services() }
    }

    private var option: MediaFrameOption {
        let before = requestedTimeToleranceBefore, after = requestedTimeToleranceAfter
        if before == .zero && after == .zero { return .closest }
        if before == .zero { return .nextSync }
        if after == .zero { return .previousSync }
        return .closestSync
    }

    /// Makes the image on the calling thread.
    func _image(at time: CMTime) throws -> (CGImage, CMTime) {
        guard time.isNumeric else {
            throw AVError(.invalidSourceMedia, userInfo: [NSLocalizedDescriptionKey: "The time isn't a number"])
        }
        guard let url = asset._source else {
            throw AVError(.operationNotSupportedForAsset, userInfo: [NSLocalizedDescriptionKey: "Only URL assets have frames on Android"])
        }
        guard let services = _AssetLoader.services() else {
            throw AVError(.decoderNotFound, userInfo: [NSLocalizedDescriptionKey: "Android's MediaMetadataRetriever isn't reachable (no AssetBridge)"])
        }
        let path = FileManager.default.temporaryDirectory.appendingPathComponent("AVAssetImageGenerator-\(UUID().uuidString).png").path
        defer { try? FileManager.default.removeItem(atPath: path) }
        let composition = videoComposition
        if let composition, composition.customVideoCompositorClass != nil || composition._filterHandler != nil {
            throw AVError(.operationNotSupportedForAsset, userInfo: [
                NSLocalizedDescriptionKey: "Custom video compositors and Core Image filter handlers don't run on Android",
            ])
        }
        // A composition draws the frame at its full size, then the result is fitted.
        let width = composition == nil && maximumSize.width > 0 ? Int(maximumSize.width) : 0
        let height = composition == nil && maximumSize.height > 0 ? Int(maximumSize.height) : 0
        guard let actual = services.frame(url: url.absoluteString, headers: asset._headers, seconds: max(0, time.seconds), option: option,
                                          maxWidth: width > 0 && height > 0 ? width : 0, maxHeight: width > 0 && height > 0 ? height : 0, to: path),
              let image = UIImage(contentsOfFile: path)?.cgImage
        else {
            throw AVError(.decodeFailed, userInfo: [NSLocalizedDescriptionKey: "Cannot Decode", NSLocalizedFailureReasonErrorKey: "No frame at \(time.seconds)s"])
        }
        let actualTime = CMTime(seconds: actual, preferredTimescale: time.timescale > 0 ? time.timescale : 600)
        if let composition {
            let trackID = asset._infoNow()?.tracks.first { $0.mediaType == .video }?.trackID ?? 1
            guard let drawn = composition._render(at: actualTime, frames: [trackID: image]) else {
                throw AVError(.invalidVideoComposition, userInfo: [NSLocalizedDescriptionKey: "The video composition has no render size"])
            }
            return (_fit(drawn), actualTime)
        }
        return (_fit(image), actualTime)
    }

    /// Scales an image down into `maximumSize` (Android before 8.1 doesn't scale).
    private func _fit(_ image: CGImage) -> CGImage {
        guard maximumSize.width > 0 || maximumSize.height > 0 else { return image }
        let w = CGFloat(image.width), h = CGFloat(image.height)
        var scale: CGFloat = 1
        if maximumSize.width > 0 { scale = min(scale, maximumSize.width / w) }
        if maximumSize.height > 0 { scale = min(scale, maximumSize.height / h) }
        guard scale < 1 else { return image }
        let size = CGSize(width: max(1, (w * scale).rounded()), height: max(1, (h * scale).rounded()))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let scaled = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            UIImage(cgImage: image).draw(in: CGRect(origin: .zero, size: size))
        }
        return scaled.cgImage ?? image
    }

    @available(*, deprecated, message: "Use generateCGImageAsynchronously(for:completionHandler:) instead")
    open func copyCGImage(at requestedTime: CMTime, actualTime: UnsafeMutablePointer<CMTime>?) throws -> CGImage {
        let (image, actual) = try _image(at: requestedTime)
        actualTime?.pointee = actual
        return image
    }

    open func image(at time: CMTime) async throws -> (image: CGImage, actualTime: CMTime) {
        try await withCheckedThrowingContinuation { continuation in
            _AssetLoader.queue.async {
                do {
                    let (image, actual) = try self._image(at: time)
                    continuation.resume(returning: (image, actual))
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    open func generateCGImageAsynchronously(for requestedTime: CMTime, completionHandler handler: @escaping @Sendable (CGImage?, CMTime, (any Error)?) -> Void) {
        _AssetLoader.queue.async {
            do {
                let (image, actual) = try self._image(at: requestedTime)
                handler(image, actual, nil)
            } catch {
                handler(nil, .zero, error)
            }
        }
    }

    /// Makes the images in order on a background queue, calling the handler once per time.
    open func generateCGImagesAsynchronously(forTimes requestedTimes: [NSValue], completionHandler handler: @escaping AVAssetImageGeneratorCompletionHandler) {
        let started = lock.withLock { generation }
        let times = requestedTimes.map(\.timeValue)
        DispatchQueue.global(qos: .userInitiated).async {
            for time in times {
                if self.lock.withLock({ self.generation }) != started {
                    handler(time, nil, .zero, .cancelled, nil)
                    continue
                }
                do {
                    let (image, actual) = try self._image(at: time)
                    handler(time, image, actual, .succeeded, nil)
                } catch {
                    handler(time, nil, .zero, .failed, error)
                }
            }
        }
    }

    open func images(for times: [CMTime]) -> Images { Images(generator: self, times: times) }

    /// Cancels the images `generateCGImagesAsynchronously` hasn't made yet: their handlers get `.cancelled`.
    open func cancelAllCGImageGeneration() { lock.withLock { generation += 1 } }
}

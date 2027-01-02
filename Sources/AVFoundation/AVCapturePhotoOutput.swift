import Foundation
import CoreGraphics
import CoreMedia
import UIKit
import UIKitPlatform

// MARK: - Settings

/// What a photo capture asks for: here the flash and the JPEG it makes.
open class AVCapturePhotoSettings: NSObject, NSCopying, @unchecked Sendable {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var lastID: Int64 = 0

    private static func nextID() -> Int64 {
        lock.withLock {
            lastID += 1
            return lastID
        }
    }

    private let _uniqueID: Int64
    private let _format: [String: Any]?

    /// JPEG.
    public override init() {
        _uniqueID = Self.nextID()
        _format = nil
        super.init()
    }

    init(format: [String: Any]?, designated: Void) {
        _uniqueID = Self.nextID()
        _format = format
        super.init()
    }

    /// The photo is a JPEG whatever the format asks for.
    public convenience init(format: [String: Any]?) { self.init(format: format, designated: ()) }

    /// A copy with a new unique ID.
    public convenience init(from photoSettings: AVCapturePhotoSettings) {
        self.init(format: photoSettings._format, designated: ())
        _copySettings(from: photoSettings)
    }

    func _copySettings(from s: AVCapturePhotoSettings) {
        flashMode = s.flashMode
        isAutoRedEyeReductionEnabled = s.isAutoRedEyeReductionEnabled
        photoQualityPrioritization = s.photoQualityPrioritization
        metadata = s.metadata
        previewPhotoFormat = s.previewPhotoFormat
        embeddedThumbnailPhotoFormat = s.embeddedThumbnailPhotoFormat
        isShutterSoundSuppressionEnabled = s.isShutterSoundSuppressionEnabled
        isAutoStillImageStabilizationEnabled = s.isAutoStillImageStabilizationEnabled
        isHighResolutionPhotoEnabled = s.isHighResolutionPhotoEnabled
        maxPhotoDimensions = s.maxPhotoDimensions
        isDepthDataDeliveryEnabled = s.isDepthDataDeliveryEnabled
        isConstantColorEnabled = s.isConstantColorEnabled
        isConstantColorFallbackPhotoDeliveryEnabled = s.isConstantColorFallbackPhotoDeliveryEnabled
        isDualCameraDualPhotoDeliveryEnabled = s.isDualCameraDualPhotoDeliveryEnabled
    }

    open func copy(with zone: NSZone? = nil) -> Any {
        let c = AVCapturePhotoSettings(format: _format, designated: ())
        c._copySettings(from: self)
        return c
    }

    open var uniqueID: Int64 { _uniqueID }
    open var format: [String: Any]? { _format }
    open var flashMode: AVCaptureDevice.FlashMode = .off
    open var isAutoRedEyeReductionEnabled: Bool = true
    open var photoQualityPrioritization: AVCapturePhotoOutput.QualityPrioritization = .balanced
    /// Kept; not written into the JPEG here.
    open var metadata: [String: Any] = [:]
    open var previewPhotoFormat: [String: Any]?
    open var embeddedThumbnailPhotoFormat: [String: Any]?
    open var rawEmbeddedThumbnailPhotoFormat: [String: Any]?
    open var rawFileFormat: [String: Any]?
    /// Camera2 plays no shutter sound, so photos are always silent here.
    open var isShutterSoundSuppressionEnabled: Bool = false
    open var rawPhotoPixelFormatType: UInt32 { 0 }
    open var availablePreviewPhotoPixelFormatTypes: [UInt32] { [] }
    open var isAutoContentAwareDistortionCorrectionEnabled: Bool = false
    open var isAutoVirtualDeviceFusionEnabled: Bool = true
    open var isCameraCalibrationDataDeliveryEnabled: Bool = false
    open var isDepthDataFiltered: Bool = true
    open var embedsDepthDataInPhoto: Bool = true
    open var embedsPortraitEffectsMatteInPhoto: Bool = true
    open var embedsSemanticSegmentationMattesInPhoto: Bool = true
    open var virtualDeviceConstituentPhotoDeliveryEnabledDevices: [AVCaptureDevice] = []

    @available(*, deprecated, message: "Use photoQualityPrioritization instead")
    open var isAutoStillImageStabilizationEnabled: Bool = true
    @available(*, deprecated, message: "Use AVCapturePhotoOutput.maxPhotoDimensions instead")
    open var isHighResolutionPhotoEnabled: Bool = false
    @available(*, deprecated, message: "Use isAutoVirtualDeviceFusionEnabled instead")
    open var isAutoDualCameraFusionEnabled: Bool = true

    /// Kept with the settings; photos are taken at the output's `maxPhotoDimensions`.
    open var maxPhotoDimensions = CMVideoDimensions(width: 0, height: 0)
    /// Depth isn't delivered (`AVCapturePhotoOutput.isDepthDataDeliverySupported` is false).
    open var isDepthDataDeliveryEnabled: Bool = false
    /// Constant color isn't supported (`AVCapturePhotoOutput.isConstantColorSupported` is false).
    open var isConstantColorEnabled: Bool = false
    open var isConstantColorFallbackPhotoDeliveryEnabled: Bool = false
    @available(*, deprecated, message: "Use virtualDeviceConstituentPhotoDeliveryEnabledDevices instead")
    open var isDualCameraDualPhotoDeliveryEnabled: Bool = false
    /// The processed photo's file type given when the settings were made, else nil.
    open var processedFileType: AVFileType? { nil }
    /// RAW photos aren't taken here: nil.
    open var rawFileType: AVFileType? { nil }
    /// The embedded thumbnail can't be chosen here (Camera2 adds its own).
    open var availableEmbeddedThumbnailPhotoCodecTypes: [AVVideoCodecType] { [] }
    open var availableRawEmbeddedThumbnailPhotoCodecTypes: [AVVideoCodecType] { [] }
}

/// What a photo capture will do, decided when it starts.
open class AVCaptureResolvedPhotoSettings: NSObject, @unchecked Sendable {
    private let _uniqueID: Int64
    private let _flash: Bool
    private let _dimensions: CMVideoDimensions
    private let _expected: Int

    init(uniqueID: Int64, flash: Bool, dimensions: CMVideoDimensions = CMVideoDimensions(width: 0, height: 0), expectedPhotoCount: Int = 1) {
        _uniqueID = uniqueID
        _flash = flash
        _dimensions = dimensions
        _expected = expectedPhotoCount
        super.init()
    }

    /// The JPEG's size: the output's `maxPhotoDimensions`.
    open var photoDimensions: CMVideoDimensions { _dimensions }
    /// No separate preview or chosen thumbnail is made, and no RAW photo: 0 by 0.
    open var previewDimensions: CMVideoDimensions { CMVideoDimensions(width: 0, height: 0) }
    open var embeddedThumbnailDimensions: CMVideoDimensions { CMVideoDimensions(width: 0, height: 0) }
    open var rawPhotoDimensions: CMVideoDimensions { CMVideoDimensions(width: 0, height: 0) }
    open var rawEmbeddedThumbnailDimensions: CMVideoDimensions { CMVideoDimensions(width: 0, height: 0) }

    open var uniqueID: Int64 { _uniqueID }
    /// Whether the flash was asked to fire (auto counts as yes when the camera has a flash).
    open var isFlashEnabled: Bool { _flash }
    open var isRedEyeReductionEnabled: Bool { false }
    /// One photo, or one per bracketed setting.
    open var expectedPhotoCount: Int { _expected }
    open var photoProcessingTimeRange: CMTimeRange { CMTimeRange(start: .zero, duration: CMTime(value: 1, timescale: 10)) }
    open var isContentAwareDistortionCorrectionEnabled: Bool { false }
    open var isFastCapturePrioritizationEnabled: Bool { false }
    open var isVirtualDeviceFusionEnabled: Bool { false }

    @available(*, deprecated)
    open var isStillImageStabilizationEnabled: Bool { false }
    @available(*, deprecated)
    open var isDualCameraFusionEnabled: Bool { false }
}

// MARK: - Photos

/// A photo: the JPEG the camera wrote.
open class AVCapturePhoto: NSObject, @unchecked Sendable {
    private let _data: Data
    private let _settings: AVCaptureResolvedPhotoSettings
    private let _timestamp: CMTime
    private let _deviceType: AVCaptureDevice.DeviceType?
    private let _photoCount: Int
    private let _bracket: AVCaptureBracketedStillImageSettings?

    init(data: Data, settings: AVCaptureResolvedPhotoSettings, timestamp: CMTime, deviceType: AVCaptureDevice.DeviceType?,
         photoCount: Int = 1, bracket: AVCaptureBracketedStillImageSettings? = nil) {
        _data = data
        _settings = settings
        _timestamp = timestamp
        _deviceType = deviceType
        _photoCount = photoCount
        _bracket = bracket
        super.init()
    }

    /// The bracketed setting this photo was taken with, for a bracket capture.
    open var bracketSettings: AVCaptureBracketedStillImageSettings? { _bracket }
    /// Depth isn't delivered here (`AVCapturePhotoOutput.isDepthDataDeliverySupported` is false): nil.
    open var depthData: AVDepthData? { nil }
    /// Calibration isn't delivered here (`isCameraCalibrationDataDeliverySupported` is false): nil.
    open var cameraCalibrationData: AVCameraCalibrationData? { nil }

    /// The JPEG with the customizer's replacement metadata: its orientation (`"Orientation"`, 1 through 8) is written
    /// into the EXIF block; other replacement keys are left as the camera wrote them.
    open func fileDataRepresentation(with customizer: any AVCapturePhotoFileDataRepresentationCustomizer) -> Data? {
        guard let replacement = customizer.replacementMetadata(for: self),
              let orientation = (replacement["Orientation"] as? NSNumber)?.intValue ?? replacement["Orientation"] as? Int,
              (1...8).contains(orientation) else { return _data }
        return Self.settingExifOrientation(_data, to: orientation) ?? _data
    }

    open var timestamp: CMTime { _timestamp }
    open var isRawPhoto: Bool { false }
    open var resolvedSettings: AVCaptureResolvedPhotoSettings { _settings }
    /// 1, or the photo's place (from 1) in a bracket capture.
    open var photoCount: Int { _photoCount }
    open var sequenceCount: Int { 1 }
    open var sourceDeviceType: AVCaptureDevice.DeviceType? { _deviceType }
    open var lensStabilizationStatus: AVCaptureDevice.LensStabilizationStatus { .unsupported }
    open var embeddedThumbnailPhotoFormat: [String: Any]? { nil }
    open var isConstantColorFallbackPhoto: Bool { false }
    open var constantColorCenterWeightedMeanConfidenceLevel: Float { 0 }

    /// The image's EXIF orientation, from the JPEG, as `kCGImagePropertyOrientation` ("Orientation") reads it.
    open var metadata: [String: Any] {
        guard let orientation = Self.exifOrientation(_data) else { return [:] }
        return ["Orientation": orientation]
    }

    /// The JPEG's bytes.
    open func fileDataRepresentation() -> Data? { _data }

    @MainActor private func _image() -> UIImage? { UIImage(data: _data) }

    /// The decoded image (upright when the JPEG says how it's turned).
    open func cgImageRepresentation() -> CGImage? {
        if MediaPlatform.isMainQueue { return MainActor.assumeIsolated { _image()?.cgImage } }
        return DispatchQueue.main.sync { MainActor.assumeIsolated { _image()?.cgImage } }
    }

    /// The same image as `cgImageRepresentation()`: no separate preview is made.
    open func previewCGImageRepresentation() -> CGImage? { cgImageRepresentation() }

    /// A sample buffer holding a JPEG, described with its size, as iOS hands photos to the older delegate method.
    static func _jpegSampleBuffer(_ data: Data, timestamp: CMTime, fallback: CMVideoDimensions) -> CMSampleBuffer? {
        let size = jpegSize(data) ?? (Int(max(1, fallback.width)), Int(max(1, fallback.height)))
        guard let format = try? CMFormatDescription(videoCodecType: .init(string: "jpeg"), width: size.0, height: size.1),
              let block = try? CMBlockBuffer(length: data.count) else { return nil }
        _ = try? data.withUnsafeBytes { try block.replaceDataBytes(with: $0) }
        let timing = CMSampleTimingInfo(duration: .invalid, presentationTimeStamp: timestamp, decodeTimeStamp: .invalid)
        return try? CMSampleBuffer(dataBuffer: block, formatDescription: format, numSamples: 1, sampleTimings: [timing],
                                   sampleSizes: [data.count])
    }

    /// The width and height in a JPEG's start-of-frame segment.
    static func jpegSize(_ data: Data) -> (Int, Int)? {
        let b = [UInt8](data.prefix(1 << 20))
        guard b.count > 4, b[0] == 0xFF, b[1] == 0xD8 else { return nil }
        var i = 2
        while i + 9 < b.count, b[i] == 0xFF {
            let marker = b[i + 1]
            let length = Int(b[i + 2]) << 8 | Int(b[i + 3])
            if (0xC0...0xCF).contains(marker), marker != 0xC4, marker != 0xC8, marker != 0xCC {
                return (Int(b[i + 7]) << 8 | Int(b[i + 8]), Int(b[i + 5]) << 8 | Int(b[i + 6]))
            }
            if marker == 0xDA { break }
            i += 2 + length
        }
        return nil
    }

    /// The orientation tag (0x0112) of a JPEG's EXIF block.
    static func exifOrientation(_ data: Data) -> Int? {
        guard let (offset, little) = exifOrientationOffset(data) else { return nil }
        let b = [UInt8](data[data.startIndex + offset ..< data.startIndex + offset + 2])
        return little ? Int(b[0]) | Int(b[1]) << 8 : Int(b[0]) << 8 | Int(b[1])
    }

    /// The JPEG with its EXIF orientation tag's value replaced, nil when it has none.
    static func settingExifOrientation(_ data: Data, to orientation: Int) -> Data? {
        guard let (offset, little) = exifOrientationOffset(data) else { return nil }
        var out = data
        let hi = UInt8(orientation >> 8 & 0xFF), lo = UInt8(orientation & 0xFF)
        out[out.startIndex + offset] = little ? lo : hi
        out[out.startIndex + offset + 1] = little ? hi : lo
        return out
    }

    /// Where the orientation tag's value is in a JPEG, and whether the EXIF block is little-endian.
    private static func exifOrientationOffset(_ data: Data) -> (Int, Bool)? {
        let b = [UInt8](data.prefix(65536))
        guard b.count > 4, b[0] == 0xFF, b[1] == 0xD8 else { return nil }
        var i = 2
        while i + 4 < b.count, b[i] == 0xFF {
            let marker = b[i + 1]
            let length = Int(b[i + 2]) << 8 | Int(b[i + 3])
            if marker == 0xE1, i + 10 < b.count, b[i + 4] == 0x45, b[i + 5] == 0x78, b[i + 6] == 0x69, b[i + 7] == 0x66 {
                let t = i + 10
                guard t + 8 < b.count else { return nil }
                let little = b[t] == 0x49
                func u16(_ o: Int) -> Int { o + 1 < b.count ? (little ? Int(b[o]) | Int(b[o + 1]) << 8 : Int(b[o]) << 8 | Int(b[o + 1])) : 0 }
                func u32(_ o: Int) -> Int { u16(little ? o : o + 2) | u16(little ? o + 2 : o) << 16 }
                let ifd = t + u32(t + 4)
                let count = u16(ifd)
                for e in 0..<count {
                    let entry = ifd + 2 + e * 12
                    if u16(entry) == 0x0112, entry + 9 < b.count { return (entry + 8, little) }
                }
                return nil
            }
            if marker == 0xDA { break }
            i += 2 + length
        }
        return nil
    }
}

/// What a photo output tells its delegate about a capture. Every method has a default that does nothing.
public protocol AVCapturePhotoCaptureDelegate: NSObjectProtocol {
    func photoOutput(_ output: AVCapturePhotoOutput, willBeginCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings)
    func photoOutput(_ output: AVCapturePhotoOutput, willCapturePhotoFor resolvedSettings: AVCaptureResolvedPhotoSettings)
    func photoOutput(_ output: AVCapturePhotoOutput, didCapturePhotoFor resolvedSettings: AVCaptureResolvedPhotoSettings)
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: (any Error)?)
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings, error: (any Error)?)
    /// The photo as a sample buffer of its JPEG, called after `didFinishProcessingPhoto` with the `AVCapturePhoto`
    /// (deprecated on iOS).
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photoSampleBuffer: CMSampleBuffer?,
                     previewPhoto previewPhotoSampleBuffer: CMSampleBuffer?, resolvedSettings: AVCaptureResolvedPhotoSettings,
                     bracketSettings: AVCaptureBracketedStillImageSettings?, error: (any Error)?)
    /// Not called: RAW photos aren't taken here (deprecated on iOS).
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingRawPhoto rawSampleBuffer: CMSampleBuffer?,
                     previewPhoto previewPhotoSampleBuffer: CMSampleBuffer?, resolvedSettings: AVCaptureResolvedPhotoSettings,
                     bracketSettings: AVCaptureBracketedStillImageSettings?, error: (any Error)?)
    /// Not called: Live Photos aren't taken here (`isLivePhotoCaptureSupported` is false).
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishRecordingLivePhotoMovieForEventualFileAt outputFileURL: URL,
                     resolvedSettings: AVCaptureResolvedPhotoSettings)
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingLivePhotoToMovieFileAt outputFileURL: URL, duration: CMTime,
                     photoDisplayTime: CMTime, resolvedSettings: AVCaptureResolvedPhotoSettings, error: (any Error)?)
}

extension AVCapturePhotoCaptureDelegate {
    public func photoOutput(_ output: AVCapturePhotoOutput, willBeginCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings) {}
    public func photoOutput(_ output: AVCapturePhotoOutput, willCapturePhotoFor resolvedSettings: AVCaptureResolvedPhotoSettings) {}
    public func photoOutput(_ output: AVCapturePhotoOutput, didCapturePhotoFor resolvedSettings: AVCaptureResolvedPhotoSettings) {}
    public func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: (any Error)?) {}
    public func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings, error: (any Error)?) {}
    public func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photoSampleBuffer: CMSampleBuffer?,
                            previewPhoto previewPhotoSampleBuffer: CMSampleBuffer?, resolvedSettings: AVCaptureResolvedPhotoSettings,
                            bracketSettings: AVCaptureBracketedStillImageSettings?, error: (any Error)?) {}
    public func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingRawPhoto rawSampleBuffer: CMSampleBuffer?,
                            previewPhoto previewPhotoSampleBuffer: CMSampleBuffer?, resolvedSettings: AVCaptureResolvedPhotoSettings,
                            bracketSettings: AVCaptureBracketedStillImageSettings?, error: (any Error)?) {}
    public func photoOutput(_ output: AVCapturePhotoOutput, didFinishRecordingLivePhotoMovieForEventualFileAt outputFileURL: URL,
                            resolvedSettings: AVCaptureResolvedPhotoSettings) {}
    public func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingLivePhotoToMovieFileAt outputFileURL: URL, duration: CMTime,
                            photoDisplayTime: CMTime, resolvedSettings: AVCaptureResolvedPhotoSettings, error: (any Error)?) {}
}

// MARK: - Output

/// Takes JPEG photos from the session's camera (Camera2's still capture, written by an `ImageReader`). The delegate
/// is called on the main queue: will begin, then at the shutter will capture and did capture, then did finish
/// processing with the photo and did finish capture.
open class AVCapturePhotoOutput: AVCaptureOutput, @unchecked Sendable {
    public enum QualityPrioritization: Int, @unchecked Sendable {
        case speed = 1, balanced = 2, quality = 3
    }

    public enum CaptureReadiness: Int, @unchecked Sendable {
        case sessionNotRunning = 0, ready = 1, notReadyMomentarily = 2, notReadyWaitingForCapture = 3, notReadyWaitingForProcessing = 4
    }

    private var _inFlight = 0
    private var _prepared: [AVCapturePhotoSettings] = []
    /// The delegates of captures under way, kept alive as on iOS.
    private var _delegates: [Int64: any AVCapturePhotoCaptureDelegate] = [:]

    public override init() { super.init() }

    private var _device: AVCaptureDevice? { _session?._videoDevice }

    open var supportedFlashModes: [AVCaptureDevice.FlashMode] { _device?.hasFlash == true ? [.off, .on, .auto] : [.off] }
    open var isFlashScene: Bool { false }
    open var maxPhotoQualityPrioritization: AVCapturePhotoOutput.QualityPrioritization = .balanced
    /// Bracketed photos are taken one after another with the camera's exposure changed between them: 3 with a camera (1 before the output has one).
    open var maxBracketedCapturePhotoCount: Int { _device == nil ? 1 : 3 }
    open var isAutoRedEyeReductionSupported: Bool { false }
    open var isLivePhotoCaptureSupported: Bool { false }
    open var isDepthDataDeliverySupported: Bool { false }
    open var isPortraitEffectsMatteDeliverySupported: Bool { false }
    open var isCameraCalibrationDataDeliverySupported: Bool { false }
    open var isAppleProRAWSupported: Bool { false }
    open var isVirtualDeviceFusionSupported: Bool { false }
    open var isVirtualDeviceConstituentPhotoDeliverySupported: Bool { false }
    open var isContentAwareDistortionCorrectionSupported: Bool { false }
    open var isZeroShutterLagSupported: Bool { false }
    open var isResponsiveCaptureSupported: Bool { false }
    open var isAutoDeferredPhotoDeliverySupported: Bool { false }
    open var isConstantColorSupported: Bool { false }
    open var isCameraSensorOrientationCompensationSupported: Bool { false }
    open var isLensStabilizationDuringBracketedCaptureSupported: Bool { false }
    /// Camera2 makes no shutter sound, so there's none to suppress: true.
    open var isShutterSoundSuppressionSupported: Bool { true }
    open var isFastCapturePrioritizationSupported: Bool = false
    open var isFastCapturePrioritizationEnabled: Bool = false
    open var isZeroShutterLagEnabled: Bool = false
    open var isResponsiveCaptureEnabled: Bool = false
    open var isContentAwareDistortionCorrectionEnabled: Bool = false
    open var isVirtualDeviceConstituentPhotoDeliveryEnabled: Bool = false
    open var isCameraSensorOrientationCompensationEnabled: Bool = false
    open var preservesLivePhotoCaptureSuspendedOnSessionStop: Bool = false
    open var photoSettingsForSceneMonitoring: AVCapturePhotoSettings?
    open var availablePhotoPixelFormatTypes: [UInt32] { [] }
    open var availableRawPhotoPixelFormatTypes: [UInt32] { [] }
    /// Photos are JPEGs.
    open var availablePhotoCodecTypes: [AVVideoCodecType] { [.jpeg] }
    open var availablePhotoFileTypes: [AVFileType] { [.jpg] }
    /// RAW photos aren't taken here.
    open var availableRawPhotoCodecTypes: [AVVideoCodecType] { [] }
    open var availableRawPhotoFileTypes: [AVFileType] { [] }

    open func supportedPhotoCodecTypes(for fileType: AVFileType) -> [AVVideoCodecType] { fileType == .jpg ? [.jpeg] : [] }
    /// Photos aren't delivered uncompressed here.
    open func supportedPhotoPixelFormatTypes(for fileType: AVFileType) -> [OSType] { [] }
    open func supportedRawPhotoPixelFormatTypes(for fileType: AVFileType) -> [OSType] { [] }
    open func supportedRawPhotoCodecTypes(forRawPhotoPixelFormatType pixelFormatType: OSType, fileType: AVFileType) -> [AVVideoCodecType] { [] }

    private var _maxPhotoDimensions: CMVideoDimensions?

    /// The largest photo size: one of the active format's `supportedMaxPhotoDimensions` (the camera's JPEG sizes),
    /// the largest of the preview's shape until set. Setting it reopens a running camera.
    open var maxPhotoDimensions: CMVideoDimensions {
        get {
            if let set = _maxPhotoDimensions { return set }
            return _device?.activeFormat.supportedMaxPhotoDimensions.last ?? CMVideoDimensions(width: 0, height: 0)
        }
        set {
            _maxPhotoDimensions = newValue.width > 0 && newValue.height > 0 ? newValue : nil
            _session?._outputSettingsChanged()
        }
    }

    /// The JPEG size the session asks the camera for, nil for its default.
    var _maxPhotoSize: CameraSize? { _maxPhotoDimensions.map { CameraSize(width: Int($0.width), height: Int($0.height)) } }

    /// Depth isn't delivered here (`isDepthDataDeliverySupported` is false).
    open var isDepthDataDeliveryEnabled: Bool = false
    /// Constant color isn't supported here (`isConstantColorSupported` is false).
    open var isConstantColorEnabled: Bool = false
    @available(*, deprecated, message: "Use isVirtualDeviceConstituentPhotoDeliveryEnabled instead")
    open var isDualCameraDualPhotoDeliveryEnabled: Bool = false

    /// The JPEG in a sample buffer of photo data.
    @available(*, deprecated, message: "Use AVCapturePhoto.fileDataRepresentation() instead")
    open class func jpegPhotoDataRepresentation(forJPEGSampleBuffer JPEGSampleBuffer: CMSampleBuffer, previewPhotoSampleBuffer: CMSampleBuffer?) -> Data? {
        guard let block = JPEGSampleBuffer.dataBuffer, let data = try? block.dataBytes(), data.starts(with: [0xFF, 0xD8]) else { return nil }
        return data
    }

    /// RAW sample buffers aren't delivered here, so there's no DNG to make: nil.
    @available(*, deprecated, message: "Use AVCapturePhoto.fileDataRepresentation() instead")
    open class func dngPhotoDataRepresentation(forRawSampleBuffer rawSampleBuffer: CMSampleBuffer, previewPhotoSampleBuffer: CMSampleBuffer?) -> Data? { nil }

    @available(*, deprecated, message: "Use maxPhotoDimensions instead")
    open var isHighResolutionCaptureEnabled: Bool = false
    @available(*, deprecated, message: "Use maxPhotoQualityPrioritization instead")
    open var isStillImageStabilizationSupported: Bool { false }
    @available(*, deprecated, message: "Use isFlashScene instead")
    open var isStillImageStabilizationScene: Bool { false }
    @available(*, deprecated, message: "Use isVirtualDeviceFusionSupported instead")
    open var isDualCameraFusionSupported: Bool { false }
    @available(*, deprecated)
    open var isDualCameraDualPhotoDeliverySupported: Bool { false }

    open class func isBayerRAWPixelFormat(_ pixelFormat: UInt32) -> Bool {
        // 'rgg4', 'grb4', 'gbr4', 'bgg4' and their 14-bit forms.
        [0x7267_6734, 0x6772_6234, 0x6762_7234, 0x6267_6734, 0x7267_6831, 0x6772_6831, 0x6762_7231, 0x6267_6831].contains(pixelFormat)
    }

    open var captureReadiness: AVCapturePhotoOutput.CaptureReadiness {
        guard _session?._isStreaming == true else { return .sessionNotRunning }
        return _inFlight > 0 ? .notReadyWaitingForProcessing : .ready
    }

    open var preparedPhotoSettingsArray: [AVCapturePhotoSettings] { _prepared }

    /// Nothing needs preparing: the handler gets true.
    open func setPreparedPhotoSettingsArray(_ preparedPhotoSettingsArray: [AVCapturePhotoSettings],
                                            completionHandler: (@Sendable (Bool, (any Error)?) -> Void)? = nil) {
        _prepared = preparedPhotoSettingsArray
        if let completionHandler { DispatchQueue.main.async { completionHandler(true, nil) } }
    }

    open func setPreparedPhotoSettingsArray(_ preparedPhotoSettingsArray: [AVCapturePhotoSettings]) async throws {
        _prepared = preparedPhotoSettingsArray
    }

    /// Takes a photo with the settings. Settings may be used once each, as on iOS.
    open func capturePhoto(with settings: AVCapturePhotoSettings, delegate: any AVCapturePhotoCaptureDelegate) {
        nonisolated(unsafe) let delegate = delegate
        _onMain { self._capture(settings, delegate) }
    }

    private func _capture(_ settings: AVCapturePhotoSettings, _ delegate: any AVCapturePhotoCaptureDelegate) {
        let brackets = (settings as? AVCapturePhotoBracketSettings)?.bracketedSettings ?? []
        if !brackets.isEmpty {
            precondition(brackets.count <= maxBracketedCapturePhotoCount,
                         "AVFoundation: a bracket of \(brackets.count) is more than maxBracketedCapturePhotoCount (NSInvalidArgumentException)")
            if brackets.contains(where: { $0 is AVCaptureManualExposureBracketedStillImageSettings }) {
                precondition(_device?.isExposureModeSupported(.custom) == true,
                             "AVFoundation: manual exposure brackets need a camera with custom exposure (NSInvalidArgumentException)")
            }
        }
        let hasFlash = _device?.hasFlash == true
        let flash: Int = !hasFlash || !brackets.isEmpty ? 0 : settings.flashMode == .on ? 1 : settings.flashMode == .auto ? 2 : 0
        let resolved = AVCaptureResolvedPhotoSettings(uniqueID: settings.uniqueID, flash: flash != 0, dimensions: maxPhotoDimensions,
                                                      expectedPhotoCount: max(1, brackets.count))
        let deviceType = _device?.deviceType
        _delegates[settings.uniqueID] = delegate
        _inFlight += 1
        delegate.photoOutput(self, willBeginCaptureFor: resolved)
        let restore = brackets.isEmpty ? nil : _device?._exposureRestorer()
        let finish: (Error?) -> Void = { [weak self] error in
            guard let self else { return }
            restore?()
            self._inFlight = max(0, self._inFlight - 1)
            self._delegates[settings.uniqueID] = nil
            delegate.photoOutput(self, didFinishCaptureFor: resolved, error: error)
        }
        guard let session = _session else {
            finish(AVError(.unknown, userInfo: [NSLocalizedDescriptionKey: "The output isn't in a session"]))
            return
        }
        let shots: [AVCaptureBracketedStillImageSettings?] = brackets.isEmpty ? [nil] : brackets
        var shutter = false
        var firstError: Error?
        func shoot(_ index: Int) {
            guard index < shots.count else { return finish(firstError) }
            let bracket = shots[index]
            AVCaptureDevice._expose(_device, for: bracket) { [weak self] in
                guard let self else { return }
                let path = FileManager.default.temporaryDirectory.appendingPathComponent("AVCapturePhoto-\(UUID().uuidString).jpg").path
                session._capturePhoto(to: path, flash: flash) { [weak self] event in
                    guard let self else { return }
                    switch event {
                    case .shutter:
                        if !shutter {
                            shutter = true
                            delegate.photoOutput(self, willCapturePhotoFor: resolved)
                            delegate.photoOutput(self, didCapturePhotoFor: resolved)
                        }
                    case let .photoFinished(_, message):
                        if !shutter {
                            shutter = true
                            delegate.photoOutput(self, willCapturePhotoFor: resolved)
                            delegate.photoOutput(self, didCapturePhotoFor: resolved)
                        }
                        let data = message == nil ? FileManager.default.contents(atPath: path) : nil
                        try? FileManager.default.removeItem(atPath: path)
                        let error: Error? = data == nil
                            ? AVError(.unknown, userInfo: [NSLocalizedDescriptionKey: message ?? "The photo couldn't be read"]) : nil
                        if firstError == nil { firstError = error }
                        let photo = AVCapturePhoto(data: data ?? Data(), settings: resolved,
                                                   timestamp: CMTime(seconds: ProcessInfo.processInfo.systemUptime, preferredTimescale: 1_000_000_000),
                                                   deviceType: deviceType, photoCount: index + 1, bracket: bracket)
                        delegate.photoOutput(self, didFinishProcessingPhoto: photo, error: error)
                        let sampleBuffer = data.flatMap { AVCapturePhoto._jpegSampleBuffer($0, timestamp: photo.timestamp, fallback: resolved.photoDimensions) }
                        delegate.photoOutput(self, didFinishProcessingPhoto: sampleBuffer, previewPhoto: nil, resolvedSettings: resolved,
                                             bracketSettings: bracket, error: error)
                        shoot(index + 1)
                    default:
                        break
                    }
                }
            }
        }
        shoot(0)
    }
}

// MARK: - Brackets

/// One photo's exposure in a bracket capture.
open class AVCaptureBracketedStillImageSettings: NSObject, @unchecked Sendable {
    override init() { super.init() }
}

/// A bracketed photo taken with a custom exposure duration and ISO.
open class AVCaptureManualExposureBracketedStillImageSettings: AVCaptureBracketedStillImageSettings, @unchecked Sendable {
    private var _duration = AVCaptureDevice.currentExposureDuration
    private var _iso = AVCaptureDevice.currentISO

    open var exposureDuration: CMTime { _duration }
    open var iso: Float { _iso }

    /// `AVCaptureDevice.currentExposureDuration` and `currentISO` keep the camera's value.
    open class func manualExposureSettings(exposureDuration duration: CMTime, iso ISO: Float) -> Self {
        let settings = self.init()
        settings._duration = duration
        settings._iso = ISO
        return settings
    }

    public required override init() { super.init() }
}

/// A bracketed photo taken with the automatic exposure moved by a bias, in EV.
open class AVCaptureAutoExposureBracketedStillImageSettings: AVCaptureBracketedStillImageSettings, @unchecked Sendable {
    private var _bias = AVCaptureDevice.currentExposureTargetBias

    open var exposureTargetBias: Float { _bias }

    /// `AVCaptureDevice.currentExposureTargetBias` keeps the camera's bias.
    open class func autoExposureSettings(exposureTargetBias: Float) -> Self {
        let settings = self.init()
        settings._bias = exposureTargetBias
        return settings
    }

    public required override init() { super.init() }
}

/// Photo settings for a bracket: one JPEG per bracketed setting, taken one after another.
open class AVCapturePhotoBracketSettings: AVCapturePhotoSettings, @unchecked Sendable {
    private let _brackets: [AVCaptureBracketedStillImageSettings]

    private init(format: [String: Any]?, brackets: [AVCaptureBracketedStillImageSettings]) {
        _brackets = brackets
        super.init(format: format, designated: ())
    }

    /// RAW photos aren't taken here, so the RAW pixel format must be 0 (as iOS requires one it lists).
    public convenience init(rawPixelFormatType: OSType, processedFormat: [String: Any]?,
                            bracketedSettings: [AVCaptureBracketedStillImageSettings]) {
        precondition(rawPixelFormatType == 0,
                     "AVFoundation: RAW pixel format \(rawPixelFormatType) isn't in availableRawPhotoPixelFormatTypes (NSInvalidArgumentException)")
        precondition(!bracketedSettings.isEmpty, "AVFoundation: a photo bracket needs at least one setting (NSInvalidArgumentException)")
        self.init(format: processedFormat, brackets: bracketedSettings)
    }

    public convenience init(rawPixelFormatType: OSType, rawFileType: AVFileType?, processedFormat: [String: Any]?,
                            processedFileType: AVFileType?, bracketedSettings: [AVCaptureBracketedStillImageSettings]) {
        precondition(processedFileType == nil || processedFileType == .jpg,
                     "AVFoundation: photos are JPEGs here, not \(processedFileType?.rawValue ?? "") (NSInvalidArgumentException)")
        self.init(rawPixelFormatType: rawPixelFormatType, processedFormat: processedFormat, bracketedSettings: bracketedSettings)
    }

    open var bracketedSettings: [AVCaptureBracketedStillImageSettings] { _brackets }
    /// Lens stabilization during brackets isn't supported (`isLensStabilizationDuringBracketedCaptureSupported` is
    /// false), so it stays off.
    open var isLensStabilizationEnabled: Bool = false {
        willSet {
            precondition(!newValue, "AVFoundation: lens stabilization during brackets isn't supported (NSInvalidArgumentException)")
        }
    }

    open override func copy(with zone: NSZone? = nil) -> Any {
        let c = AVCapturePhotoBracketSettings(format: format, brackets: _brackets)
        c._copySettings(from: self)
        return c
    }
}

/// What a readiness coordinator tells its delegate.
public protocol AVCapturePhotoOutputReadinessCoordinatorDelegate: NSObjectProtocol {
    func readinessCoordinator(_ coordinator: AVCapturePhotoOutputReadinessCoordinator, captureReadinessDidChange captureReadiness: AVCapturePhotoOutput.CaptureReadiness)
}

extension AVCapturePhotoOutputReadinessCoordinatorDelegate {
    public func readinessCoordinator(_ coordinator: AVCapturePhotoOutputReadinessCoordinator, captureReadinessDidChange captureReadiness: AVCapturePhotoOutput.CaptureReadiness) {}
}

/// Tracks the captures an app starts, to tell it when another can be taken.
open class AVCapturePhotoOutputReadinessCoordinator: NSObject, @unchecked Sendable {
    private weak var output: AVCapturePhotoOutput?
    private var tracked: Set<Int64> = []
    open weak var delegate: (any AVCapturePhotoOutputReadinessCoordinatorDelegate)?

    public init(photoOutput: AVCapturePhotoOutput) {
        output = photoOutput
        super.init()
    }

    open var captureReadiness: AVCapturePhotoOutput.CaptureReadiness {
        guard let output else { return .sessionNotRunning }
        let readiness = output.captureReadiness
        return readiness == .ready && !tracked.isEmpty ? .notReadyWaitingForCapture : readiness
    }

    private func changed(_ body: () -> Void) {
        let before = captureReadiness
        body()
        let after = captureReadiness
        if before != after { delegate?.readinessCoordinator(self, captureReadinessDidChange: after) }
    }

    open func startTrackingCaptureRequest(using settings: AVCapturePhotoSettings) { changed { _ = tracked.insert(settings.uniqueID) } }

    open func stopTrackingCaptureRequest(using settingsUniqueID: Int64) { changed { _ = tracked.remove(settingsUniqueID) } }
}

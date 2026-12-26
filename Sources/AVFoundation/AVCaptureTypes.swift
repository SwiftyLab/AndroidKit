import Foundation
import CoreMedia

// Small capture types and constants.

/// Which way captured video is turned.
public enum AVCaptureVideoOrientation: Int, @unchecked Sendable {
    case portrait = 1
    case portraitUpsideDown = 2
    case landscapeRight = 3
    case landscapeLeft = 4

    /// The rotation iOS gives a connection for the orientation.
    var _rotationAngle: CGFloat {
        switch self {
        case .portrait: return 90
        case .portraitUpsideDown: return 270
        case .landscapeRight: return 0
        case .landscapeLeft: return 180
        }
    }

    init(_rotationAngle angle: CGFloat) {
        switch Int(angle.rounded()) % 360 {
        case 0: self = .landscapeRight
        case 180, -180: self = .landscapeLeft
        case 270, -90: self = .portraitUpsideDown
        default: self = .portrait
        }
    }
}

/// How captured video is stabilized.
public enum AVCaptureVideoStabilizationMode: Int, @unchecked Sendable {
    case off = 0
    case standard = 1
    case cinematic = 2
    case cinematicExtended = 3
    case previewOptimized = 4
    case cinematicExtendedEnhanced = 5
    case lowLatency = 6
    case auto = -1
}

/// The color space a camera captures in.
public enum AVCaptureColorSpace: Int, @unchecked Sendable {
    case sRGB = 0
    case P3_D65 = 1
    case HLG_BT2020 = 2
    case appleLog = 3
    case appleLog2 = 4
}

/// How many audio channels a microphone input records.
public enum AVCaptureMultichannelAudioMode: Int, @unchecked Sendable {
    case none = 0
    case stereo = 1
    case firstOrderAmbisonics = 2
}

/// Whether a camera lens looks smudged.
public enum AVCaptureCameraLensSmudgeDetectionStatus: Int, @unchecked Sendable {
    case disabled = 0
    case smudgeNotDetected = 1
    case smudged = 2
    case unknown = 3
}

/// Why a capture mode can't work well in a scene.
public struct AVCaptureSceneMonitoringStatus: RawRepresentable, Hashable, @unchecked Sendable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let notEnoughLight = AVCaptureSceneMonitoringStatus(rawValue: "AVCaptureSceneMonitoringStatusNotEnoughLight")
}

/// A hint the auto exposure takes into account.
public struct AVCaptureDeviceExposureSignal: RawRepresentable, Hashable, @unchecked Sendable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let document = AVCaptureDeviceExposureSignal(rawValue: "AVCaptureDeviceExposureSignalDocument")
    public static let flicker = AVCaptureDeviceExposureSignal(rawValue: "AVCaptureDeviceExposureSignalFlicker")
    public static let groupPhoto = AVCaptureDeviceExposureSignal(rawValue: "AVCaptureDeviceExposureSignalGroupPhoto")
    public static let starburst = AVCaptureDeviceExposureSignal(rawValue: "AVCaptureDeviceExposureSignalStarburst")
    public static let subjectMotion = AVCaptureDeviceExposureSignal(rawValue: "AVCaptureDeviceExposureSignalSubjectMotion")
}

/// Why spatial capture would be uncomfortable to watch.
public struct AVSpatialCaptureDiscomfortReason: RawRepresentable, Hashable, @unchecked Sendable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let notEnoughLight = AVSpatialCaptureDiscomfortReason(rawValue: "AVSpatialCaptureDiscomfortReasonNotEnoughLight")
    public static let subjectTooClose = AVSpatialCaptureDiscomfortReason(rawValue: "AVSpatialCaptureDiscomfortReasonSubjectTooClose")
}

/// Whether video keeps playing in the background; the same type as `AVPlayer.AudiovisualBackgroundPlaybackPolicy`.
public enum AVPlayerAudiovisualBackgroundPlaybackPolicy: Int, Sendable {
    case automatic = 1, pauses = 2, continuesIfPossible = 3
}

/// Whether an audio sample can be decoded on its own.
public struct AVSampleCursorAudioDependencyInfo: @unchecked Sendable {
    public var audioSampleIsIndependentlyDecodable: ObjCBool
    public var audioSamplePacketRefreshCount: Int
    public init() {
        audioSampleIsIndependentlyDecodable = false
        audioSamplePacketRefreshCount = 0
    }
    public init(audioSampleIsIndependentlyDecodable: ObjCBool, audioSamplePacketRefreshCount: Int) {
        self.audioSampleIsIndependentlyDecodable = audioSampleIsIndependentlyDecodable
        self.audioSamplePacketRefreshCount = audioSamplePacketRefreshCount
    }
}

/// The session's error, in a `runtimeErrorNotification`'s user info.
public let AVCaptureSessionErrorKey: String = "AVCaptureSessionErrorKey"
/// An `AVCaptureSession.InterruptionReason`'s raw value, in a `wasInterruptedNotification`'s user info.
public let AVCaptureSessionInterruptionReasonKey: String = "AVCaptureSessionInterruptionReasonKey"
public let AVCaptureSessionInterruptionSystemPressureStateKey: String = "AVCaptureSessionInterruptionSystemPressureStateKey"
public let AVVideoAppleProRAWBitDepthKey: String = "AppleProRAWBitDepthKey"
@available(*, deprecated)
public let AVAssetDownloadTaskPrefersLosslessAudioKey: String = "AVAssetDownloadTaskPrefersLosslessAudioKey"
@available(*, deprecated)
public let AVSampleBufferAudioRendererFlushTimeKey: String = "AVSampleBufferAudioRendererFlushTimeKey"

/// A range of frame rates a capture format supports.
open class AVFrameRateRange: NSObject, @unchecked Sendable {
    private let _min: Float64
    private let _max: Float64

    init(minFrameRate: Float64, maxFrameRate: Float64) {
        _min = min(minFrameRate, maxFrameRate)
        _max = max(minFrameRate, maxFrameRate)
        super.init()
    }

    open var minFrameRate: Float64 { _min }
    open var maxFrameRate: Float64 { _max }
    /// The frame duration at the highest rate.
    open var minFrameDuration: CMTime { Self._duration(_max) }
    /// The frame duration at the lowest rate.
    open var maxFrameDuration: CMTime { Self._duration(_min) }

    /// One frame at the rate: 1/30 for 30, 1000/29970 for 29.97.
    static func _duration(_ rate: Float64) -> CMTime {
        guard rate > 0, rate < 1_000_000 else { return .invalid }
        if rate == rate.rounded() { return CMTime(value: 1, timescale: CMTimeScale(rate)) }
        return CMTime(value: 1000, timescale: CMTimeScale((rate * 1000).rounded()))
    }

    open override var description: String { "<AVFrameRateRange \(_min) - \(_max)>" }
}

extension NSValue {
    /// A box of a capture size, as photo and format dimension lists hold them.
    public convenience init!(videoDimensions dimensions: CMVideoDimensions) {
        self.init(size: CGSize(width: Double(dimensions.width), height: Double(dimensions.height)))
    }

    @available(*, deprecated, renamed: "init(videoDimensions:)")
    public convenience init!(CMVideoDimensions dimensions: CMVideoDimensions) { self.init(videoDimensions: dimensions) }

    /// The size an `NSValue(videoDimensions:)` holds.
    public var videoDimensionsValue: CMVideoDimensions {
        let size = sizeValue
        return CMVideoDimensions(width: Int32(size.width), height: Int32(size.height))
    }
}

/// A synchronizer's collection is a sequence of its outputs' data, as on iOS.
extension AVCaptureSynchronizedDataCollection: Sequence {
    public typealias Element = AVCaptureSynchronizedData
}

extension AVCaptureSynchronizedDataCollection.Iterator: IteratorProtocol {
    public typealias Element = AVCaptureSynchronizedData
}

/// A metrics stream is an asynchronous sequence of its events, as on iOS.
extension AVMetrics: AsyncSequence {
    public typealias Element = MetricEvent
}

extension AVMetrics.AsyncIterator: AsyncIteratorProtocol {
    public typealias Element = MetricEvent
}

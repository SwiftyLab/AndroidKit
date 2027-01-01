import Foundation
import CoreMedia

/// Output settings for AVAssetWriter inputs, from a preset and what's known of the source. AndroidKit's values:
/// H.264 High or HEVC Main at about 0.1 bits per pixel per frame, a key frame every two seconds, and AAC at
/// 64 kbit/s per channel (at most two) at the source's sample rate.
open class AVOutputSettingsAssistant: NSObject {
    private let size: (width: Int, height: Int)
    private let hevc: Bool

    open var sourceAudioFormat: CMAudioFormatDescription?
    open var sourceVideoFormat: CMVideoFormatDescription?
    open var sourceVideoAverageFrameDuration: CMTime = .invalid
    open var sourceVideoMinFrameDuration: CMTime = .invalid

    private static let presets: [AVOutputSettingsPreset: (Int, Int, Bool)] = [
        .preset640x480: (640, 480, false), .preset960x540: (960, 540, false), .preset1280x720: (1280, 720, false),
        .preset1920x1080: (1920, 1080, false), .preset3840x2160: (3840, 2160, false),
        .hevc1920x1080: (1920, 1080, true), .hevc3840x2160: (3840, 2160, true), .hevc4320x2160: (4320, 2160, true),
        .hevc7680x4320: (7680, 4320, true),
    ]

    /// The presets with settings: H.264 and HEVC at their sizes (not HEVC with alpha or MV-HEVC, Apple's spatial video).
    open class func availableOutputSettingsPresets() -> [AVOutputSettingsPreset] {
        presets.keys.sorted { $0.rawValue < $1.rawValue }
    }

    public init?(preset presetIdentifier: AVOutputSettingsPreset) {
        guard let (width, height, hevc) = Self.presets[presetIdentifier] else { return nil }
        size = (width, height)
        self.hevc = hevc
        super.init()
    }

    open var outputFileType: AVFileType { .mp4 }

    open var videoSettings: [String: Any]? {
        var width = size.width, height = size.height
        if let source = sourceVideoFormat?.dimensions, source.width > 0, source.height > 0 {
            // Fit the source into the preset's size, keeping its shape, without enlarging it.
            let scale = min(1, Double(size.width) / Double(source.width), Double(size.height) / Double(source.height))
            width = max(2, Int((Double(source.width) * scale / 2).rounded()) * 2)
            height = max(2, Int((Double(source.height) * scale / 2).rounded()) * 2)
        }
        var rate = 30.0
        if sourceVideoAverageFrameDuration.isNumeric, sourceVideoAverageFrameDuration.seconds > 0 {
            rate = 1 / sourceVideoAverageFrameDuration.seconds
        } else if sourceVideoMinFrameDuration.isNumeric, sourceVideoMinFrameDuration.seconds > 0 {
            rate = 1 / sourceVideoMinFrameDuration.seconds
        }
        let bitRate = Int(Double(width * height) * min(rate, 60) * (hevc ? 0.07 : 0.1))
        var compression: [String: Any] = [
            AVVideoAverageBitRateKey: bitRate,
            AVVideoExpectedSourceFrameRateKey: Int(rate.rounded()),
            AVVideoMaxKeyFrameIntervalKey: Int((rate * 2).rounded()),
        ]
        if !hevc { compression[AVVideoProfileLevelKey] = AVVideoProfileLevelH264HighAutoLevel }
        return [
            AVVideoCodecKey: hevc ? AVVideoCodecType.hevc.rawValue : AVVideoCodecType.h264.rawValue,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: compression,
        ]
    }

    open var audioSettings: [String: Any]? {
        let source = sourceAudioFormat?.audioStreamBasicDescription
        let channels = min(2, max(1, Int(source?.mChannelsPerFrame ?? 2)))
        let rate = source.map { $0.mSampleRate > 0 ? min($0.mSampleRate, 48000) : 44100 } ?? 44100
        return [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: rate,
            AVNumberOfChannelsKey: channels,
            AVEncoderBitRateKey: 64000 * channels,
        ]
    }
}

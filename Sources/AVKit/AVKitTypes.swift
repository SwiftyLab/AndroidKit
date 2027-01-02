import Foundation
import UIKit
import AVFoundation

// AVKit's value types: its errors, the playback speeds the player offers, dynamic range and frame analysis
// settings, interstitial ranges and route selection.

/// The domain of `AVKitError`.
public let AVKitErrorDomain = "AVKitErrorDomain"

/// AVKit's errors. Android reports `pictureInPictureStartFailed` when an app asks for Picture in Picture.
public struct AVKitError: CustomNSError, Hashable, @unchecked Sendable {
    public enum Code: Int, Sendable, Equatable, Hashable {
        case unknown = -1000
        case pictureInPictureStartFailed = -1001
    }

    public let code: Code
    let _userInfo: [String: Any]

    public init(_ code: Code, userInfo: [String: Any] = [:]) {
        self.code = code
        _userInfo = userInfo
    }

    public var userInfo: [String: Any] { _userInfo }
    public var errorUserInfo: [String: Any] { _userInfo }
    public static var errorDomain: String { AVKitErrorDomain }
    public var errorCode: Int { code.rawValue }

    public static var unknown: AVKitError.Code { .unknown }
    public static var pictureInPictureStartFailed: AVKitError.Code { .pictureInPictureStartFailed }

    public static func == (lhs: AVKitError, rhs: AVKitError) -> Bool { lhs.code == rhs.code }
    public func hash(into hasher: inout Hasher) { hasher.combine(code) }
}

/// Whether AVKit's shared core (macOS and Mac Catalyst only) is there: never on iOS, nor here.
public var PLATFORM_SUPPORTS_AVKITCORE: Bool { false }

/// How much of a video's dynamic range the player may show. Kept: Android's video view shows what the decoder
/// gives it.
public enum AVDisplayDynamicRange: Int, @unchecked Sendable {
    case automatic = 0
    case standard = 1
    case constrainedHigh = 2
    case high = 3
}

/// What a player looks for in a paused frame (Live Text, subjects, Visual Look Up). Kept: Android's player
/// doesn't analyze frames.
public struct AVVideoFrameAnalysisType: OptionSet, Hashable, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static var `default`: AVVideoFrameAnalysisType { AVVideoFrameAnalysisType(rawValue: 1 << 0) }
    public static var text: AVVideoFrameAnalysisType { AVVideoFrameAnalysisType(rawValue: 1 << 1) }
    public static var subject: AVVideoFrameAnalysisType { AVVideoFrameAnalysisType(rawValue: 1 << 2) }
    public static var visualSearch: AVVideoFrameAnalysisType { AVVideoFrameAnalysisType(rawValue: 1 << 3) }
    public static var machineReadableCode: AVVideoFrameAnalysisType { AVVideoFrameAnalysisType(rawValue: 1 << 4) }
}

/// A playback rate with the name the player's speed menu shows for it.
open class AVPlaybackSpeed: NSObject, @unchecked Sendable {
    public let rate: Float
    public let localizedName: String

    public init(rate: Float, localizedName: String) {
        self.rate = rate
        self.localizedName = localizedName
        super.init()
    }

    /// The rate as a number with a multiplication sign: "1.5×".
    open var localizedNumericName: String {
        let formatter = NumberFormatter()
        formatter.locale = Locale.current
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 2
        let number = formatter.string(from: NSNumber(value: Double(rate))) ?? "\(rate)"
        return "\(number)\u{00D7}"
    }

    /// Half, normal, one and a quarter, one and a half and double speed.
    open class var systemDefaultSpeeds: [AVPlaybackSpeed] {
        ([0.5, 1, 1.25, 1.5, 2] as [Float]).map { rate in
            let speed = AVPlaybackSpeed(rate: rate, localizedName: "")
            return AVPlaybackSpeed(rate: rate, localizedName: rate == 1 ? "Normal" : speed.localizedNumericName)
        }
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? AVPlaybackSpeed else { return false }
        return rate == other.rate && localizedName == other.localizedName
    }

    open override var hash: Int { rate.hashValue ^ localizedName.hashValue }

    open override var description: String { "<AVPlaybackSpeed: rate: \(rate), name: \(localizedName)>" }
}

/// A part of a player item's timeline that's an interstitial (an ad break, say).
open class AVInterstitialTimeRange: NSObject, NSCopying, @unchecked Sendable {
    public let timeRange: CMTimeRange

    init(timeRange: CMTimeRange) {
        self.timeRange = timeRange
        super.init()
    }

    open func copy(with zone: NSZone? = nil) -> Any { self }

    open override func isEqual(_ object: Any?) -> Bool {
        (object as? AVInterstitialTimeRange)?.timeRange == timeRange
    }

    open override var hash: Int { timeRange.hashValue }
}

extension AVPlayerItem {
    /// The item's interstitials. iOS fills them in only on tvOS; here, as on iPhone, there are none.
    public var interstitialTimeRanges: [AVInterstitialTimeRange] { [] }
}

extension AVAudioSession {
    /// Where playback will go after `prepareRouteSelectionForPlayback`.
    public enum RouteSelection: Int, @unchecked Sendable {
        case none = 0
        case local = 1
        case external = 2
    }

    /// Asks where to play before playback starts. Android plays through its current output (the speaker or
    /// whatever headphones or Bluetooth device the system routes to), so the answer is always to play, locally.
    public func prepareRouteSelectionForPlayback(completionHandler: @escaping @Sendable (Bool, AVAudioSession.RouteSelection) -> Void) {
        DispatchQueue.main.async { completionHandler(true, .local) }
    }

    public func prepareRouteSelectionForPlayback() async -> (Bool, AVAudioSession.RouteSelection) {
        await withCheckedContinuation { continuation in
            prepareRouteSelectionForPlayback { play, route in continuation.resume(returning: (play, route)) }
        }
    }
}

/// The phase of a capture event (a press of a hardware capture button).
public enum AVCaptureEventPhase: UInt, @unchecked Sendable {
    case began = 0
    case ended = 1
    case cancelled = 2
}

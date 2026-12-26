import Foundation
import CoreGraphics
import CoreMedia
import UIKitFoundationShims

public let AVPlayerItemFailedToPlayToEndTimeErrorKey = "AVPlayerItemFailedToPlayToEndTimeErrorKey"

/// An asset's presentation state for a player: status, duration and size, which arrive once a player has
/// prepared it. It observes like iOS's (`observe(\.status)`), and posts the end and failure notifications.
open class AVPlayerItem: NSObject, NSCopying, @unchecked Sendable {
    public enum Status: Int, Sendable {
        case unknown = 0, readyToPlay = 1, failed = 2
    }

    public static let didPlayToEndTimeNotification = Notification.Name("AVPlayerItemDidPlayToEndTimeNotification")
    public static let failedToPlayToEndTimeNotification = Notification.Name("AVPlayerItemFailedToPlayToEndTimeNotification")
    public static let playbackStalledNotification = Notification.Name("AVPlayerItemPlaybackStalledNotification")
    public static let timeJumpedNotification = Notification.Name("AVPlayerItemTimeJumpedNotification")
    public static let newAccessLogEntryNotification = Notification.Name("AVPlayerItemNewAccessLogEntryNotification")
    public static let newErrorLogEntryNotification = Notification.Name("AVPlayerItemNewErrorLogEntryNotification")
    public static let mediaSelectionDidChangeNotification = Notification.Name("AVPlayerItemMediaSelectionDidChangeNotification")
    public static let recommendedTimeOffsetFromLiveDidChangeNotification = Notification.Name("AVPlayerItemRecommendedTimeOffsetFromLiveDidChangeNotification")

    public let asset: AVAsset
    let _observers = _KeyValueObservers<AVPlayerItem>()
    /// What the access and error logs record.
    let _log = _PlaybackLogRecorder()
    /// The options chosen in the asset's media selection groups.
    let _selectionStore = _AssetCache<AVMediaSelection>()

    public init(asset: AVAsset, automaticallyLoadedAssetKeys: [String]?) {
        self.asset = asset
        _automaticallyLoadedAssetKeys = automaticallyLoadedAssetKeys ?? []
        super.init()
    }

    /// An item that loads the asset's description (and so the properties) as it's made.
    public convenience init(asset: AVAsset, automaticallyLoadedAssetKeys: [AVPartialAsyncProperty<AVAsset>] = []) {
        self.init(asset: asset, automaticallyLoadedAssetKeys: automaticallyLoadedAssetKeys.map(\.key))
        if !automaticallyLoadedAssetKeys.isEmpty { asset._requestInfo { _ in } }
    }

    let _automaticallyLoadedAssetKeys: [String]
    /// The asset keys the item loads before it's ready.
    open var automaticallyLoadedAssetKeys: [String] { _automaticallyLoadedAssetKeys }
    /// The item this one was copied from.
    open private(set) weak var template: AVPlayerItem?

    /// A new item of the same asset with the same settings, which can go in another player.
    open func copy(with zone: NSZone? = nil) -> Any { _replica() }

    open override func copy() -> Any { _replica() }

    func _replica() -> AVPlayerItem {
        let copy = AVPlayerItem(asset: asset, automaticallyLoadedAssetKeys: _automaticallyLoadedAssetKeys)
        copy.template = self
        copy.preferredForwardBufferDuration = preferredForwardBufferDuration
        copy.preferredPeakBitRate = preferredPeakBitRate
        copy.preferredMaximumResolution = preferredMaximumResolution
        copy.forwardPlaybackEndTime = forwardPlaybackEndTime
        copy.reversePlaybackEndTime = reversePlaybackEndTime
        copy.audioTimePitchAlgorithm = audioTimePitchAlgorithm
        copy.audioMix = audioMix
        copy.videoApertureMode = videoApertureMode
        if let selection = _selectionStore.value { copy._selectionStore.value = AVMediaSelection(asset: asset, chosen: selection._chosen, automatic: selection._automatic) }
        return copy
    }

    public convenience init(asset: AVAsset) { self.init(asset: asset, automaticallyLoadedAssetKeys: nil as [String]?) }

    public convenience init(url URL: URL) { self.init(asset: AVURLAsset(url: URL)) }

    /// The player it's in (an item plays in one player at a time).
    weak var _player: AVPlayer?

    open private(set) var status: Status = .unknown
    open private(set) var error: (any Error)?
    /// Indefinite until the item is ready.
    open private(set) var duration: CMTime = .indefinite
    /// The video's size in pixels; zero until known.
    open private(set) var presentationSize: CGSize = .zero
    open private(set) var isPlaybackLikelyToKeepUp = false
    open private(set) var isPlaybackBufferEmpty = true
    open private(set) var isPlaybackBufferFull = false

    open var preferredForwardBufferDuration: TimeInterval = 0
    open var preferredPeakBitRate: Double = 0
    open var preferredMaximumResolution: CGSize = .zero
    open var canUseNetworkResourcesForLiveStreamingWhilePaused = false
    open var forwardPlaybackEndTime: CMTime = .invalid
    open var reversePlaybackEndTime: CMTime = .invalid
    /// Kept for the API: Android's player keeps the pitch when the rate changes, as `.spectral` does.
    open var audioTimePitchAlgorithm: AVAudioTimePitchAlgorithm = .spectral
    /// Kept for the API: Android's player plays the asset's own mix.
    open var audioMix: AVAudioMix?
    open var videoApertureMode: AVVideoApertureMode = .cleanAperture
    /// Hints for adaptive streams, kept for the API as `preferredPeakBitRate` is.
    open var preferredPeakBitRateForExpensiveNetworks: Double = 0
    open var preferredMaximumResolutionForExpensiveNetworks: CGSize = .zero
    open var startsOnFirstEligibleVariant = false
    open var automaticallyPreservesTimeOffsetFromLive = false
    open var configuredTimeOffsetFromLive: CMTime = .invalid
    /// Invalid: Android's player doesn't recommend a live offset.
    open var recommendedTimeOffsetFromLive: CMTime { .invalid }
    open var seekingWaitsForVideoCompositionRendering = false
    open var appliesPerFrameHDRDisplayMetadata = true
    /// Kept for the API: AndroidKit plays no interstitials.
    open var automaticallyHandlesInterstitialEvents = true
    @available(*, deprecated)
    open var isAudioSpatializationAllowed = true
    /// No interstitial events play here, so this is never an interstitial's item.
    open var interstitialEventIdentifier: String? { nil }
    open var canPlayFastReverse: Bool { false }
    open var canPlaySlowReverse: Bool { false }
    /// Kept for the API: Android's player has no seekable ranges to report beyond the whole item.
    open var seekableTimeRanges: [NSValue] { [] }
    open var loadedTimeRanges: [NSValue] { [] }
    open var canPlayFastForward: Bool { status == .readyToPlay }
    open var canPlaySlowForward: Bool { status == .readyToPlay }
    open var canPlayReverse: Bool { false }
    open var canStepForward: Bool { false }
    open var canStepBackward: Bool { false }
    /// The asset's tracks: none here.
    open var tracks: [AVPlayerItemTrack] { [] }

    /// Where the item's player is in it; zero when it isn't in a player.
    open func currentTime() -> CMTime { _player?.currentItem === self ? _player!.currentTime() : .zero }

    open func seek(to time: CMTime, completionHandler: (@Sendable (Bool) -> Void)? = nil) {
        guard let player = _player, player.currentItem === self else {
            if let completionHandler { DispatchQueue.main.async { completionHandler(false) } }
            return
        }
        player.seek(to: time, completionHandler: completionHandler ?? { _ in })
    }

    open func seek(to time: CMTime, toleranceBefore: CMTime, toleranceAfter: CMTime, completionHandler: (@Sendable (Bool) -> Void)? = nil) {
        guard let player = _player, player.currentItem === self else {
            if let completionHandler { DispatchQueue.main.async { completionHandler(false) } }
            return
        }
        player.seek(to: time, toleranceBefore: toleranceBefore, toleranceAfter: toleranceAfter, completionHandler: completionHandler ?? { _ in })
    }

    open func cancelPendingSeeks() { _player?._cancelPendingSeek() }

    open func seek(to time: CMTime) async -> Bool {
        await withCheckedContinuation { continuation in seek(to: time) { continuation.resume(returning: $0) } }
    }

    open func seek(to time: CMTime, toleranceBefore: CMTime, toleranceAfter: CMTime) async -> Bool {
        await withCheckedContinuation { continuation in
            seek(to: time, toleranceBefore: toleranceBefore, toleranceAfter: toleranceAfter) { continuation.resume(returning: $0) }
        }
    }

    @available(*, deprecated, message: "Use seek(to:completionHandler:) instead")
    open func seek(to time: CMTime) { seek(to: time, completionHandler: nil) }

    @available(*, deprecated, message: "Use seek(to:toleranceBefore:toleranceAfter:completionHandler:) instead")
    open func seek(to time: CMTime, toleranceBefore: CMTime, toleranceAfter: CMTime) {
        seek(to: time, toleranceBefore: toleranceBefore, toleranceAfter: toleranceAfter, completionHandler: nil)
    }

    /// False: a stream's dates (`EXT-X-PROGRAM-DATE-TIME`) aren't known to Android's player.
    open func seek(to date: Date, completionHandler: (@Sendable (Bool) -> Void)? = nil) -> Bool {
        if let completionHandler { DispatchQueue.main.async { completionHandler(false) } }
        return false
    }

    open func seek(to date: Date) async -> Bool { false }

    @available(*, deprecated, message: "Use seek(to:completionHandler:) instead")
    open func seek(to date: Date) -> Bool { false }

    /// Nil: a stream's dates aren't known to Android's player.
    open func currentDate() -> Date? { nil }

    /// Moves by a number of frames at the video's frame rate (30 when unknown).
    open func step(byCount stepCount: Int) {
        var rate = Double(asset._infoNow()?.tracks.first { $0.mediaType == .video }?.nominalFrameRate ?? 0)
        if rate <= 0 { rate = 30 }
        let target = CMTimeAdd(currentTime(), CMTime(seconds: Double(stepCount) / rate, preferredTimescale: 600))
        seek(to: CMTimeMaximum(target, .zero), toleranceBefore: .zero, toleranceAfter: .zero, completionHandler: nil)
    }

    public static let timeJumpedOriginatingParticipantKey = "AVPlayerItemTimeJumpedOriginatingParticipantKey"

    /// Observes one of the item's properties (`status`, `duration`, `presentationSize`, the buffering flags); the
    /// handler runs on the main thread, where the player reports changes.
    public func observe<Value>(_ keyPath: KeyPath<AVPlayerItem, Value>, options: NSKeyValueObservingOptions = [],
                               changeHandler: @escaping (AVPlayerItem, NSKeyValueObservedChange<Value>) -> Void) -> NSKeyValueObservation {
        _observers.observe(self, keyPath, options: options, changeHandler: changeHandler)
    }

    // MARK: Changes from the player

    private func change<Value>(_ keyPath: ReferenceWritableKeyPath<AVPlayerItem, Value>, _ value: Value, if differs: (Value, Value) -> Bool) {
        guard differs(self[keyPath: keyPath], value) else { return }
        _observers.willChange(self, keyPath)
        self[keyPath: keyPath] = value
        _observers.didChange(self, keyPath)
    }

    func _reset() {
        change(\.status, .unknown, if: !=)
        change(\.isPlaybackLikelyToKeepUp, false, if: !=)
        change(\.isPlaybackBufferEmpty, true, if: !=)
    }

    func _prepared(duration seconds: Double, width: Int, height: Int) {
        let time = seconds.isFinite && seconds > 0 ? CMTime(seconds: seconds, preferredTimescale: 1000) : CMTime.indefinite
        let size = CGSize(width: width, height: height)
        asset._learned(duration: time, naturalSize: size)
        change(\.duration, time, if: !=)
        change(\.presentationSize, size, if: !=)
        change(\.isPlaybackLikelyToKeepUp, true, if: !=)
        change(\.isPlaybackBufferEmpty, false, if: !=)
        change(\.status, .readyToPlay, if: !=)
    }

    func _sizeChanged(width: Int, height: Int) {
        change(\.presentationSize, CGSize(width: width, height: height), if: !=)
    }

    func _buffering(_ waiting: Bool) {
        change(\.isPlaybackLikelyToKeepUp, !waiting, if: !=)
        change(\.isPlaybackBufferEmpty, waiting, if: !=)
    }

    /// Fails the item; returns whether it had been playing (ready), when iOS also posts the failure notification.
    func _failed(_ failure: any Error) -> Bool {
        let wasReady = status == .readyToPlay
        _observers.willChange(self, \AVPlayerItem.error)
        error = failure
        _observers.didChange(self, \AVPlayerItem.error)
        change(\.status, .failed, if: !=)
        return wasReady
    }
}

/// One of an item's tracks. None are made here.
open class AVPlayerItemTrack: NSObject, @unchecked Sendable {
    open var isEnabled = true
    open var assetTrack: AVAssetTrack? { nil }
}

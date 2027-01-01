import Foundation
import CoreGraphics
import CoreMedia
import UIKitFoundationShims
import UIKitPlatform
import UIKit

/// Plays one item through Android's `MediaPlayer` (AndroidKit's `PlayerBridge`), shown by an `AVPlayerLayer`.
/// Its state follows iOS's: `rate` is what the app asked for and `timeControlStatus` what's happening, both
/// observable with `observe(_:options:changeHandler:)`. Use it on the main thread. Without the Java helper (or on
/// a host without a player) every item fails.
open class AVPlayer: NSObject, @unchecked Sendable {
    public enum Status: Int, Sendable {
        case unknown = 0, readyToPlay = 1, failed = 2
    }

    public enum TimeControlStatus: Int, Sendable {
        case paused = 0, waitingToPlayAtSpecifiedRate = 1, playing = 2
    }

    public enum ActionAtItemEnd: Int, Sendable {
        case advance = 0, pause = 1, none = 2
    }

    /// HDR formats; an empty set is none.
    public struct HDRMode: OptionSet, Hashable, Sendable {
        public var rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        public static let hlg = HDRMode(rawValue: 1)
        public static let hdr10 = HDRMode(rawValue: 2)
        public static let dolbyVision = HDRMode(rawValue: 4)
    }

    /// Whether video keeps playing when the app goes to the background.
    public typealias AudiovisualBackgroundPlaybackPolicy = AVPlayerAudiovisualBackgroundPlaybackPolicy

    public struct WaitingReason: RawRepresentable, Hashable, Sendable {
        public var rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let toMinimizeStalls = WaitingReason(rawValue: "AVPlayerWaitingToMinimizeStallsReason")
        public static let evaluatingBufferingRate = WaitingReason(rawValue: "AVPlayerWaitingWhileEvaluatingBufferingRateReason")
        public static let noItemToPlay = WaitingReason(rawValue: "AVPlayerWaitingWithNoItemToPlayReason")
        public static let interstitialEvent = WaitingReason(rawValue: "AVPlayerWaitingDuringInterstitialEventReason")
    }

    public static let rateDidChangeNotification = Notification.Name("AVPlayerRateDidChangeNotification")
    public static let eligibleForHDRPlaybackDidChangeNotification = Notification.Name("AVPlayerEligibleForHDRPlaybackDidChangeNotification")
    public static let rateDidChangeReasonKey = "AVPlayerRateDidChangeReasonKey"

    let _observers = _KeyValueObservers<AVPlayer>()
    /// The media selection criteria per characteristic.
    let _criteria = _AssetCache<[String: AVPlayerMediaSelectionCriteria?]>()

    public override init() {
        super.init()
        _observeBackground()
    }

    public convenience init(url URL: URL) { self.init(playerItem: AVPlayerItem(url: URL)) }

    public init(playerItem item: AVPlayerItem?) {
        super.init()
        _observeBackground()
        replaceCurrentItem(with: item)
    }

    deinit {
        if let token = _backgroundObserver { NotificationCenter.default.removeObserver(token) }
        let handle = _handle
        let timers = _timeObservers.map(\.timer)
        _onMain {
            for t in timers { t.cancel() }
            handle?.destroy()
        }
    }

    // MARK: State

    open private(set) var currentItem: AVPlayerItem?
    /// Ready once the platform has a player; failed without one.
    open private(set) var status: Status = .unknown
    open private(set) var error: (any Error)?
    open private(set) var timeControlStatus: TimeControlStatus = .paused
    open private(set) var reasonForWaitingToPlay: WaitingReason?

    /// What the app asked for: 0 paused, otherwise the speed to play at.
    open var rate: Float {
        get { _rate }
        set { _setRate(newValue) }
    }
    private var _rate: Float = 0
    /// The rate `play()` plays at.
    open var defaultRate: Float = 1

    open var volume: Float = 1 { didSet { _applyVolume() } }
    open var isMuted = false { didSet { _applyVolume() } }
    open var actionAtItemEnd: ActionAtItemEnd = .pause
    /// Kept for the API: Android's player starts as soon as it can.
    open var automaticallyWaitsToMinimizeStalling = true
    open var allowsExternalPlayback = true
    open var usesExternalPlaybackWhileExternalScreenIsActive = false
    open var isExternalPlaybackActive: Bool { false }
    open var preventsDisplaySleepDuringVideoPlayback = true
    open var appliesMediaSelectionCriteriaAutomatically = true
    /// Whether a player showing video pauses when the app goes to the background: it does unless this is
    /// `.continuesIfPossible`, which keeps Android's player going (sound only, while the process runs).
    open var audiovisualBackgroundPlaybackPolicy: AudiovisualBackgroundPlaybackPolicy = .automatic
    /// Kept for the API: Android's player has no network priority.
    open var networkResourcePriority: AVPlayer.NetworkResourcePriority = .default
    /// Kept for the API: there's no screen capture protection to lift.
    open var allowsCaptureOfClearKeyVideo = true
    @available(*, deprecated)
    open var isClosedCaptionDisplayEnabled = false
    /// Kept for the API: observation works through `observe(_:options:)` either way.
    open class var isObservationEnabled: Bool {
        get { _observationEnabled }
        set { _observationEnabled = newValue }
    }
    nonisolated(unsafe) static var _observationEnabled = false

    private var _backgroundObserver: (any NSObjectProtocol)?

    private func _observeBackground() {
        _backgroundObserver = NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil,
                                                                     queue: nil) { [weak self] _ in self?._enteredBackground() }
    }

    /// Video pauses in the background, as on iOS; audio-only items keep playing.
    func _enteredBackground() {
        guard audiovisualBackgroundPlaybackPolicy != .continuesIfPossible, rate != 0,
              let size = currentItem?.presentationSize, size.width > 0, size.height > 0 else { return }
        _onMain { [weak self] in self?.pause() }
    }
    open class var eligibleForHDRPlayback: Bool { false }
    /// None: HDR isn't reported on Android.
    open class var availableHDRModes: HDRMode { [] }

    /// Observes one of the player's properties (`timeControlStatus`, `rate`, `currentItem`, `status`, ...); the handler
    /// runs on the main thread.
    public func observe<Value>(_ keyPath: KeyPath<AVPlayer, Value>, options: NSKeyValueObservingOptions = [],
                               changeHandler: @escaping (AVPlayer, NSKeyValueObservedChange<Value>) -> Void) -> NSKeyValueObservation {
        _observers.observe(self, keyPath, options: options, changeHandler: changeHandler)
    }

    private func change<Value>(_ keyPath: ReferenceWritableKeyPath<AVPlayer, Value>, _ value: Value, if differs: (Value, Value) -> Bool) {
        guard differs(self[keyPath: keyPath], value) else { return }
        _observers.willChange(self, keyPath)
        self[keyPath: keyPath] = value
        _observers.didChange(self, keyPath)
    }

    // MARK: The platform's player

    private var _handle: (any MediaPlayerHandle)?
    private var _triedHandle = false
    /// The native player is playing (started and not paused or finished).
    private var _nativePlaying = false
    /// Played to the end, and not moved since.
    private var _atEnd = false
    private var _buffering = false

    private func handle() -> (any MediaPlayerHandle)? {
        if let _handle { return _handle }
        guard !_triedHandle else { return nil }
        _triedHandle = true
        guard let made = MediaPlatform.current?.makePlayer() else {
            change(\.status, .failed, if: !=)
            error = AVError(.contentIsUnavailable, userInfo: [NSLocalizedDescriptionKey: "No media player: AndroidKit's PlayerBridge isn't in the APK"])
            return nil
        }
        _handle = made
        made.onEvent = { [weak self] event in self?._event(event) }
        made.setVolume(isMuted ? 0 : volume)
        change(\.status, .readyToPlay, if: !=)
        _placeLayer()
        return made
    }

    private func _applyVolume() {
        let level = isMuted ? 0 : max(0, min(1, volume))
        _onMain { [weak self] in self?._handle?.setVolume(level) }
    }

    // MARK: Items

    open func replaceCurrentItem(with item: AVPlayerItem?) {
        guard item !== currentItem else { return }
        _cancelPendingSeek()
        if let old = currentItem, old._player === self {
            old._player = nil
            old._log.ended()
        }
        if let item, let other = item._player, other !== self { other.replaceCurrentItem(with: nil) }
        _nativePlaying = false
        _atEnd = false
        _buffering = false
        change(\.currentItem, item, if: { $0 !== $1 })
        if let item {
            item._player = self
            item._reset()
            _load(item)
        } else {
            _handle?.setSource(nil, headers: [:])
        }
        _update()
        _placeLayer()
    }

    private func _load(_ item: AVPlayerItem) {
        guard let url = item.asset._source else {
            _fail(item, AVError(.operationNotSupportedForAsset, userInfo: [NSLocalizedDescriptionKey: "Only URL assets play on Android"]))
            return
        }
        guard let handle = handle() else {
            let failure = error ?? AVError(.contentIsUnavailable)
            DispatchQueue.main.async { [weak self, weak item] in
                guard let self, let item, self.currentItem === item else { return }
                self._fail(item, failure)
            }
            return
        }
        let info = item.asset._infoNow()
        func rate(_ type: AVMediaType) -> Double {
            let total = info?.tracks.filter { $0.mediaType == type }.reduce(0) { $0 + Double($1.estimatedDataRate) } ?? 0
            return total > 0 ? total : -1
        }
        _ = item._log.loading(uri: url.absoluteString, isLocal: url.isFileURL, isStream: _HLSPlaylist.isPlaylistURL(url) && !url.isFileURL,
                              offset: 0, bitRates: (rate(.video), rate(.audio)))
        NotificationCenter.default.post(name: AVPlayerItem.newAccessLogEntryNotification, object: item)
        handle.setSource(url.absoluteString, headers: item.asset._headers)
    }

    /// Selects (or deselects) the player's `position`th track of a kind (`.timedText` stands for both kinds of
    /// subtitles).
    func _selectNativeTrack(kind: MediaPlayerTrack.Kind, position: Int, selected: Bool) {
        guard let handle = _handle else { return }
        let matching = handle.tracks().enumerated().filter {
            kind == .timedText ? [.timedText, .subtitle].contains($0.element.kind) : $0.element.kind == kind
        }
        guard position < matching.count else { return }
        _ = handle.selectTrack(matching[position].offset, selected: selected)
    }

    private func _fail(_ item: AVPlayerItem, _ failure: any Error) {
        let wasPlaying = item._failed(failure)
        _nativePlaying = false
        if wasPlaying {
            NotificationCenter.default.post(name: AVPlayerItem.failedToPlayToEndTimeNotification, object: item,
                                            userInfo: [AVPlayerItemFailedToPlayToEndTimeErrorKey: failure as NSError])
        }
        _update()
    }

    // MARK: Playing

    open func play() { _setRate(defaultRate > 0 ? defaultRate : 1) }

    open func pause() { _setRate(0) }

    open func playImmediately(atRate rate: Float) { _setRate(rate) }

    private func _setRate(_ newRate: Float) {
        let value = max(0, newRate)
        if value != _rate {
            _observers.willChange(self, \AVPlayer.rate)
            _rate = value
            _observers.didChange(self, \AVPlayer.rate)
            NotificationCenter.default.post(name: Self.rateDidChangeNotification, object: self)
        }
        if value > 0, currentItem != nil { _ = handle() }
        _handle?.setRate(value > 0 ? value : 1)
        _update()
        _fireTimeObservers()
    }

    /// Starts or stops the native player to match the rate, then reports the time control status.
    private func _update() {
        let ready = currentItem?.status == .readyToPlay
        let shouldPlay = _rate > 0 && ready && !_atEnd
        if let handle = _handle {
            if shouldPlay && !_nativePlaying {
                handle.play()
                _nativePlaying = true
            } else if !shouldPlay && _nativePlaying {
                handle.pause()
                _nativePlaying = false
            }
        }
        let status: TimeControlStatus
        var reason: WaitingReason?
        if _rate == 0 {
            status = .paused
        } else if currentItem == nil {
            status = .waitingToPlayAtSpecifiedRate
            reason = .noItemToPlay
        } else if currentItem?.status == .failed {
            status = .paused
        } else if !ready || _buffering {
            status = .waitingToPlayAtSpecifiedRate
            reason = ready ? .toMinimizeStalls : .evaluatingBufferingRate
        } else {
            status = .playing
        }
        change(\.reasonForWaitingToPlay, reason, if: !=)
        change(\.timeControlStatus, status, if: !=)
        currentItem?._log.playing(status == .playing)
    }

    // MARK: Events from the native player

    func _event(_ event: MediaPlayerEvent) {
        guard let item = currentItem else { return }
        switch event {
        case .prepared(let duration, let width, let height):
            item._prepared(duration: duration, width: width, height: height)
            item._log.prepared(isLive: !duration.isFinite)
            item._applyAutomaticSelection()
            _nativePlaying = false
            if let pending = _pendingSeek {
                _pendingSeek = nil
                _startSeek(pending)
            }
            _update()
            _layersChanged()
        case .videoSizeChanged(let width, let height):
            item._sizeChanged(width: width, height: height)
            _layersChanged()
        case .buffering(let waiting):
            if waiting, item.status == .readyToPlay {
                item._log.stalled()
                NotificationCenter.default.post(name: AVPlayerItem.playbackStalledNotification, object: item)
            }
            _buffering = waiting
            item._buffering(waiting)
            _update()
        case .seekCompleted(let id):
            // The player reports only the latest seek it was given; another id is from before this one started.
            if let seek = _seek, seek.id == id {
                _seek = nil
                item._log.sought()
                seek.completion?(true)
            }
            _update()
            _fireTimeObservers()
        case .completed:
            _nativePlaying = false
            _atEnd = true
            NotificationCenter.default.post(name: AVPlayerItem.didPlayToEndTimeNotification, object: item)
            // The observer may have moved or replaced the item.
            guard currentItem === item, _atEnd else { return }
            if _advanceAtEnd(item) { return }
            if actionAtItemEnd != .none { _setRate(0) }
            _update()
            _fireTimeObservers()
        case .failed(let what, let extra):
            let failure = NSError(domain: AVFoundationErrorDomain, code: AVError.Code.unknown.rawValue, userInfo: [
                NSLocalizedDescriptionKey: "The media couldn't be played",
                NSLocalizedFailureReasonErrorKey: "Android's MediaPlayer reported error \(what) (\(extra))",
                "AndroidMediaPlayerWhat": what, "AndroidMediaPlayerExtra": extra,
            ])
            _ = item._log.failed(uri: item.asset._source?.absoluteString, what: what, extra: extra,
                                 comment: "MediaPlayer error \(what) (\(extra))")
            NotificationCenter.default.post(name: AVPlayerItem.newErrorLogEntryNotification, object: item)
            _fail(item, failure)
        }
    }

    /// Whether a subclass moved on from the item that played to its end (`AVQueuePlayer` advances).
    func _advanceAtEnd(_ item: AVPlayerItem) -> Bool { false }

    // MARK: Time

    /// Where playback is: the target while a seek is under way, the end once played to it.
    open func currentTime() -> CMTime {
        guard let item = currentItem else { return .zero }
        if let seek = _seek { return seek.time }
        if let pending = _pendingSeek { return pending.time }
        guard item.status == .readyToPlay, let handle = _handle else { return .zero }
        if _atEnd, item.duration.isNumeric { return item.duration }
        return CMTime(seconds: max(0, handle.currentTime), preferredTimescale: 1000)
    }

    struct Seek {
        var time: CMTime
        var exact: Bool
        var completion: (@Sendable (Bool) -> Void)?
        /// Sent to the native player and back in its completion.
        var id = 0
    }

    private var _nextSeekID = 1

    /// Waiting for the item to be ready.
    private var _pendingSeek: Seek?
    /// Under way in the native player.
    private var _seek: Seek?

    open func seek(to time: CMTime) { seek(to: time, toleranceBefore: .positiveInfinity, toleranceAfter: .positiveInfinity, completion: nil) }

    open func seek(to time: CMTime, completionHandler: @escaping @Sendable (Bool) -> Void) {
        seek(to: time, toleranceBefore: .positiveInfinity, toleranceAfter: .positiveInfinity, completion: completionHandler)
    }

    open func seek(to time: CMTime, toleranceBefore: CMTime, toleranceAfter: CMTime) {
        seek(to: time, toleranceBefore: toleranceBefore, toleranceAfter: toleranceAfter, completion: nil)
    }

    open func seek(to time: CMTime, toleranceBefore: CMTime, toleranceAfter: CMTime, completionHandler: @escaping @Sendable (Bool) -> Void) {
        seek(to: time, toleranceBefore: toleranceBefore, toleranceAfter: toleranceAfter, completion: completionHandler)
    }

    open func seek(to date: Date) {}

    open func seek(to date: Date, completionHandler: @escaping @Sendable (Bool) -> Void) {
        DispatchQueue.main.async { completionHandler(false) }
    }

    open func seek(to time: CMTime) async -> Bool {
        await withCheckedContinuation { c in seek(to: time) { c.resume(returning: $0) } }
    }

    open func seek(to time: CMTime, toleranceBefore: CMTime, toleranceAfter: CMTime) async -> Bool {
        await withCheckedContinuation { c in seek(to: time, toleranceBefore: toleranceBefore, toleranceAfter: toleranceAfter) { c.resume(returning: $0) } }
    }

    private func seek(to time: CMTime, toleranceBefore: CMTime, toleranceAfter: CMTime, completion: (@Sendable (Bool) -> Void)?) {
        guard time.isNumeric, let item = currentItem, item.status != .failed else {
            if let completion { DispatchQueue.main.async { completion(false) } }
            return
        }
        // A new seek cancels the one before, as on iOS.
        _cancelPendingSeek()
        let exact = toleranceBefore == .zero && toleranceAfter == .zero
        let target = CMTimeMaximum(time, .zero)
        let seek = Seek(time: target, exact: exact, completion: completion)
        if item.status == .readyToPlay {
            _startSeek(seek)
        } else {
            _pendingSeek = seek
        }
    }

    private func _startSeek(_ seek: Seek) {
        guard let handle = _handle else {
            seek.completion?(false)
            return
        }
        var seek = seek
        seek.id = _nextSeekID
        _nextSeekID = _nextSeekID == Int(Int32.max) ? 1 : _nextSeekID + 1
        _seek = seek
        _atEnd = false
        handle.seek(to: seek.time.seconds, exact: seek.exact, id: seek.id)
        _update()
    }

    func _cancelPendingSeek() {
        let cancelled = [_pendingSeek, _seek].compactMap { $0?.completion }
        _pendingSeek = nil
        // A seek under way finishes in the native player; only its completion is reported now.
        if _seek != nil { _seek?.completion = nil }
        for completion in cancelled { completion(false) }
    }

    // MARK: Time observers

    final class TimeObserver: @unchecked Sendable {
        let timer: DispatchSourceTimer
        let queue: DispatchQueue
        let block: (CMTime) -> Void
        var lastFired: CMTime?
        /// Set by `removeTimeObserver`: a tick already queued doesn't call the block.
        var removed = false
        init(timer: DispatchSourceTimer, queue: DispatchQueue, block: @escaping (CMTime) -> Void) {
            self.timer = timer
            self.queue = queue
            self.block = block
        }
    }

    private var _timeObservers: [TimeObserver] = []

    /// Calls the block every `interval` of playback while playing, and when playback starts, stops or jumps.
    /// Pass the result to `removeTimeObserver(_:)`.
    open func addPeriodicTimeObserver(forInterval interval: CMTime, queue: DispatchQueue?, using block: @escaping @Sendable (CMTime) -> Void) -> Any {
        let seconds = interval.isNumeric && interval.seconds > 0 ? interval.seconds : 0.5
        let timer = DispatchSource.makeTimerSource(queue: .main)
        let observer = TimeObserver(timer: timer, queue: queue ?? .main, block: block)
        timer.schedule(deadline: .now() + seconds, repeating: seconds, leeway: .milliseconds(10))
        timer.setEventHandler { [weak self, weak observer] in
            guard let self, let observer, self.timeControlStatus == .playing else { return }
            self._fire(observer, self.currentTime())
        }
        timer.resume()
        _timeObservers.append(observer)
        return observer
    }

    open func removeTimeObserver(_ observer: Any) {
        if let boundary = observer as? _BoundaryTimeObserver {
            boundary.cancel()
            return
        }
        guard let o = observer as? TimeObserver else { return }
        o.removed = true
        o.timer.cancel()
        _timeObservers.removeAll { $0 === o }
    }

    private func _fire(_ observer: TimeObserver, _ time: CMTime) {
        guard !observer.removed else { return }
        observer.lastFired = time
        if observer.queue === DispatchQueue.main, MediaPlatform.isMainQueue {
            observer.block(time)
        } else {
            observer.queue.async { if !observer.removed { observer.block(time) } }
        }
    }

    /// Tells the periodic observers about a jump, start or stop.
    private func _fireTimeObservers() {
        guard currentItem != nil else { return }
        let now = currentTime()
        for o in _timeObservers {
            if let last = o.lastFired, last == now { continue }
            _fire(o, now)
        }
    }

    // MARK: Layers

    private struct WeakLayer { weak var layer: AVPlayerLayer? }
    private var _layers: [WeakLayer] = []

    /// The layer showing the video: the one most recently given this player.
    /// The layer the native view follows: the latest one on screen, as every layer of a player shows its video on
    /// iOS, or the latest of all when none is (a layer made for Picture in Picture needn't be in a window).
    var _displayLayer: AVPlayerLayer? {
        let layers = _layers.compactMap { $0.layer?.player === self ? $0.layer : nil }
        guard layers.count > 1, MediaPlatform.isMainQueue else { return layers.last }
        let shown = MainActor.assumeIsolated { layers.lastIndex { $0._isOnScreen } }
        return shown.map { layers[$0] } ?? layers.last
    }

    func _attach(_ layer: AVPlayerLayer) {
        _layers.removeAll { $0.layer == nil || $0.layer === layer }
        _layers.append(WeakLayer(layer: layer))
        if currentItem != nil { _ = handle() }
        _placeLayer()
    }

    func _detach(_ layer: AVPlayerLayer) {
        _layers.removeAll { $0.layer == nil || $0.layer === layer }
        _placeLayer()
    }

    /// The display layer places the native view; with none, it's hidden.
    func _placeLayer() {
        guard let handle = _handle else { return }
        if let layer = _displayLayer {
            layer._sync(force: true)
        } else {
            handle.setVisible(false)
        }
    }

    func _layersChanged() {
        for entry in _layers { entry.layer?._playerStateChanged() }
    }

    /// AVKit's Picture in Picture: while it's set, the video fills the window (the whole app is in the small window),
    /// shown by the display layer wherever that is.
    public var _fillsWindow = false {
        didSet { if oldValue != _fillsWindow { _placeLayer() } }
    }

    /// For the display layer: where the native view goes.
    func _setFrame(x: Int, y: Int, width: Int, height: Int, visible: Bool, scaling: VideoScaling) {
        guard let handle = _handle else { return }
        handle.setScaling(scaling)
        if visible { handle.setFrame(x: x, y: y, width: width, height: height) }
        handle.setVisible(visible && currentItem != nil)
    }
}

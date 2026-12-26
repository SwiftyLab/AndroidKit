import Foundation
import CoreMedia
import UIKitPlatform

/// A player of a queue of items: when one plays to its end, the next becomes current and plays (with
/// `actionAtItemEnd` `.advance`, the default here).
open class AVQueuePlayer: AVPlayer, @unchecked Sendable {
    /// The items after the current one.
    private var _upcoming: [AVPlayerItem] = []

    public override init() {
        super.init()
        actionAtItemEnd = .advance
    }

    public override init(playerItem item: AVPlayerItem?) {
        super.init(playerItem: item)
        actionAtItemEnd = .advance
    }

    public init(items: [AVPlayerItem]) {
        super.init(playerItem: items.first)
        _upcoming = Array(items.dropFirst())
        actionAtItemEnd = .advance
    }

    /// The current item, then the ones queued after it.
    open func items() -> [AVPlayerItem] { (currentItem.map { [$0] } ?? []) + _upcoming }

    /// Makes the next item current, or none when the queue is empty.
    open func advanceToNextItem() {
        let next = _upcoming.isEmpty ? nil : _upcoming.removeFirst()
        super.replaceCurrentItem(with: next)
    }

    /// Whether the item can go after `afterItem` (nil: at the end): it isn't queued here already, nor in another player.
    open func canInsert(_ item: AVPlayerItem, after afterItem: AVPlayerItem?) -> Bool {
        if items().contains(where: { $0 === item }) { return false }
        if let other = item._player, other !== self { return false }
        if let afterItem { return items().contains { $0 === afterItem } }
        return true
    }

    open func insert(_ item: AVPlayerItem, after afterItem: AVPlayerItem?) {
        guard canInsert(item, after: afterItem) else { return }
        guard currentItem != nil else {
            super.replaceCurrentItem(with: item)
            return
        }
        if let afterItem, afterItem !== currentItem, let index = _upcoming.firstIndex(where: { $0 === afterItem }) {
            _upcoming.insert(item, at: index + 1)
        } else if afterItem === currentItem {
            _upcoming.insert(item, at: 0)
        } else {
            _upcoming.append(item)
        }
    }

    open func remove(_ item: AVPlayerItem) {
        if item === currentItem {
            advanceToNextItem()
        } else {
            _upcoming.removeAll { $0 === item }
        }
    }

    open func removeAllItems() {
        _upcoming.removeAll()
        super.replaceCurrentItem(with: nil)
    }

    override func _advanceAtEnd(_ item: AVPlayerItem) -> Bool {
        guard actionAtItemEnd == .advance else { return false }
        if _upcoming.isEmpty {
            advanceToNextItem()
            return false
        }
        advanceToNextItem()
        return true
    }
}

/// Plays an item over and over in a queue player, by keeping copies of it queued and putting each back at the end
/// once it has played. With a time range, each copy starts at the range's start and moves on at its end.
open class AVPlayerLooper: NSObject, @unchecked Sendable {
    public enum Status: Int, Sendable {
        case unknown = 0, ready = 1, failed = 2, cancelled = 3
    }

    /// Where the looping items go relative to what's queued already.
    public enum ItemOrdering: Int, Sendable {
        case loopingItemsPrecedeExistingItems = 0
        case loopingItemsFollowExistingItems = 1
    }

    private weak var player: AVQueuePlayer?
    private let range: CMTimeRange
    private var replicas: [AVPlayerItem] = []
    private var looping = true
    private var endObserver: (any NSObjectProtocol)?
    private var itemObservation: NSKeyValueObservation?
    private var boundary: Any?

    open private(set) var status: Status = .unknown
    open private(set) var error: (any Error)?
    /// How many times an item has played to its end.
    open private(set) var loopCount = 0
    /// The copies of the template item the looper queues.
    open var loopingPlayerItems: [AVPlayerItem] { replicas }

    public init(player: AVQueuePlayer, templateItem itemToLoop: AVPlayerItem, timeRange loopRange: CMTimeRange,
                existingItemsOrdering itemOrdering: ItemOrdering) {
        self.player = player
        range = loopRange
        super.init()
        guard itemToLoop.asset._source != nil else {
            status = .failed
            error = AVError(.operationNotSupportedForAsset, userInfo: [NSLocalizedDescriptionKey: "Only URL assets loop on Android"])
            return
        }
        replicas = (0..<3).map { _ in itemToLoop._replica() }
        let existing = player.items()
        if itemOrdering == .loopingItemsPrecedeExistingItems {
            player.removeAllItems()
            for r in replicas { player.insert(r, after: nil) }
            for e in existing { player.insert(e, after: nil) }
        } else {
            for r in replicas { player.insert(r, after: nil) }
        }
        endObserver = NotificationCenter.default.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: nil, queue: nil) {
            [weak self] note in
            guard let self, let item = note.object as? AVPlayerItem, self.replicas.contains(where: { $0 === item }) else { return }
            self.finished(item)
        }
        itemObservation = player.observe(\.currentItem, options: [.initial, .new]) { [weak self] player, _ in
            self?.became(player.currentItem)
        }
        if range.isValid, !range.isIndefinite, range.end.isNumeric, range.end > .zero {
            boundary = player.addBoundaryTimeObserver(forTimes: [NSValue(time: range.end)], queue: .main) { [weak self] in
                guard let self, let player = self.player, let current = player.currentItem,
                      self.replicas.contains(where: { $0 === current }) else { return }
                self.finished(current)
                player.advanceToNextItem()
                if !self.looping { self._removeBoundary() }
            }
        }
        status = .ready
    }

    public convenience init(player: AVQueuePlayer, templateItem itemToLoop: AVPlayerItem, timeRange loopRange: CMTimeRange) {
        self.init(player: player, templateItem: itemToLoop, timeRange: loopRange, existingItemsOrdering: .loopingItemsPrecedeExistingItems)
    }

    public convenience init(player: AVQueuePlayer, templateItem itemToLoop: AVPlayerItem) {
        self.init(player: player, templateItem: itemToLoop, timeRange: CMTimeRange(start: .zero, duration: .positiveInfinity))
    }

    deinit {
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        if let boundary, let player { player.removeTimeObserver(boundary) }
    }

    /// Stops putting items back: what's playing finishes (at the end of the time range, if there is one), and the
    /// queued copies are removed.
    open func disableLooping() {
        looping = false
        if let player {
            for r in replicas where r !== player.currentItem { player.remove(r) }
            // The range's end stays watched until the copy playing now reaches it.
            if boundary != nil, !replicas.contains(where: { $0 === player.currentItem }) { _removeBoundary() }
        }
        if status == .ready { status = .cancelled }
    }

    private func _removeBoundary() {
        if let boundary { player?.removeTimeObserver(boundary) }
        boundary = nil
    }

    private func became(_ item: AVPlayerItem?) {
        guard let item, replicas.contains(where: { $0 === item }), range.start.isNumeric, range.start > .zero else { return }
        item.seek(to: range.start, toleranceBefore: .zero, toleranceAfter: .zero, completionHandler: nil)
    }

    private func finished(_ item: AVPlayerItem) {
        loopCount += 1
        guard looping else { return }
        // Put it back once the player has moved on from it.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.looping, let player = self.player, player.currentItem !== item else { return }
            player.insert(item, after: nil)
        }
    }
}

// MARK: Player additions

/// Calls a block when playback crosses one of a set of times, checking while the player plays.
final class _BoundaryTimeObserver: @unchecked Sendable {
    private var timer: DispatchSourceTimer?
    private var last: CMTime?

    init(player: AVPlayer, times: [CMTime], queue: DispatchQueue, block: @escaping @Sendable () -> Void) {
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + 0.05, repeating: 0.05, leeway: .milliseconds(10))
        timer.setEventHandler { [weak self, weak player] in
            guard let self, let player else { return }
            let now = player.currentTime()
            defer { self.last = now }
            guard player.timeControlStatus == .playing, let last = self.last, now > last else { return }
            if times.contains(where: { $0 > last && $0 <= now }) {
                if queue === DispatchQueue.main { block() } else { queue.async(execute: block) }
            }
        }
        timer.resume()
        self.timer = timer
    }

    func cancel() {
        timer?.cancel()
        timer = nil
    }

    deinit { timer?.cancel() }
}

extension AVPlayer {
    /// Why the rate changed, in `rateDidChangeNotification`'s `rateDidChangeReasonKey`.
    public struct RateDidChangeReason: RawRepresentable, Hashable, Sendable {
        public var rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let setRateCalled = RateDidChangeReason(rawValue: "AVPlayerRateDidChangeReasonSetRateCalled")
        public static let setRateFailed = RateDidChangeReason(rawValue: "AVPlayerRateDidChangeReasonSetRateFailed")
        public static let audioSessionInterrupted = RateDidChangeReason(rawValue: "AVPlayerRateDidChangeReasonAudioSessionInterrupted")
        public static let appBackgrounded = RateDidChangeReason(rawValue: "AVPlayerRateDidChangeReasonAppBackgrounded")
        public static let playheadReachedLiveEdge = RateDidChangeReason(rawValue: "AVPlayerRateDidChangeReasonPlayheadReachedLiveEdge")
        public static let reversePlaybackReachedStartOfSeekableRange =
            RateDidChangeReason(rawValue: "AVPlayerRateDidChangeReasonReversePlaybackReachedStartOfSeekableRange")
    }

    /// How much of the network the player should take among the app's players.
    public enum NetworkResourcePriority: Int, Sendable {
        case `default` = 0
        case low = 1
        case high = 2
    }

    public static let rateDidChangeOriginatingParticipantKey = "AVPlayerRateDidChangeOriginatingParticipantKey"

    /// Calls the block each time playback crosses one of the times (`NSValue(time:)`s). Pass the result to
    /// `removeTimeObserver(_:)`.
    public func addBoundaryTimeObserver(forTimes times: [NSValue], queue: DispatchQueue?, using block: @escaping @Sendable () -> Void) -> Any {
        _BoundaryTimeObserver(player: self, times: times.map(\.timeValue), queue: queue ?? .main, block: block)
    }

    /// Loads the current item ahead of playing: the handler gets whether it's ready (Android's player buffers as it
    /// prepares, so this waits for the item to be ready to play).
    public func preroll(atRate rate: Float, completionHandler: (@Sendable (Bool) -> Void)? = nil) {
        guard let item = currentItem, item.status != .failed else {
            if let completionHandler { DispatchQueue.main.async { completionHandler(false) } }
            return
        }
        if item.status == .readyToPlay {
            if let completionHandler { DispatchQueue.main.async { completionHandler(true) } }
            return
        }
        nonisolated(unsafe) var observation: NSKeyValueObservation?
        observation = item.observe(\.status, options: [.new]) { item, _ in
            guard item.status != .unknown else { return }
            completionHandler?(item.status == .readyToPlay)
            observation?.invalidate()
            observation = nil
        }
    }

    public func preroll(atRate rate: Float) async -> Bool {
        await withCheckedContinuation { continuation in preroll(atRate: rate) { continuation.resume(returning: $0) } }
    }

    /// Nothing to cancel: prerolling is preparing the item, which goes on.
    public func cancelPendingPrerolls() {}

    /// Plays at the rate from the item time; the host time is ignored, as Android's player has no shared clock.
    public func setRate(_ rate: Float, time itemTime: CMTime, atHostTime hostClockTime: CMTime) {
        if itemTime.isNumeric { seek(to: itemTime, toleranceBefore: .zero, toleranceAfter: .zero) }
        self.rate = rate
    }

    /// False: Android's player has no protected outputs to hide video from.
    public var isOutputObscuredDueToInsufficientExternalProtection: Bool { false }
    /// False: the player's audio isn't held back on Android.
    public var audioOutputSuppressedDueToNonMixableAudioRoute: Bool { false }
}

extension NSValue {
    /// A box of a time, for `addBoundaryTimeObserver(forTimes:queue:using:)` and time lists.
    public convenience init(time: CMTime) {
        self.init(rect: CGRect(x: Double(time.value), y: Double(time.timescale), width: Double(time.flags.rawValue), height: Double(time.epoch)))
    }

    /// The time an `NSValue(time:)` holds.
    public var timeValue: CMTime {
        let r = rectValue
        return CMTime(value: Int64(r.origin.x), timescale: Int32(r.origin.y), flags: CMTimeFlags(rawValue: UInt32(r.size.width)), epoch: Int64(r.size.height))
    }

    /// A box of a time range.
    public convenience init(timeRange: CMTimeRange) {
        // Each time as its value and timescale; a time that isn't numeric keeps its flags as a negative timescale.
        func scale(_ t: CMTime) -> Double { t.isNumeric ? Double(t.timescale) : -Double(t.flags.rawValue) - 1 }
        self.init(edgeInsets: NSEdgeInsets(top: Double(timeRange.start.value), left: scale(timeRange.start),
                                           bottom: Double(timeRange.duration.value), right: scale(timeRange.duration)))
    }

    /// The time range an `NSValue(timeRange:)` holds.
    public var timeRangeValue: CMTimeRange {
        let e = edgeInsetsValue
        func time(_ value: Double, _ scale: Double) -> CMTime {
            scale >= 0 ? CMTime(value: Int64(value), timescale: Int32(scale))
                : CMTime(value: Int64(value), timescale: 0, flags: CMTimeFlags(rawValue: UInt32(-scale - 1)), epoch: 0)
        }
        return CMTimeRange(start: time(e.top, e.left), duration: time(e.bottom, e.right))
    }

    @available(*, deprecated, renamed: "init(time:)")
    public convenience init(CMTime time: CMTime) { self.init(time: time) }

    @available(*, deprecated, renamed: "init(timeRange:)")
    public convenience init(CMTimeRange timeRange: CMTimeRange) { self.init(timeRange: timeRange) }
}

extension AVPlayer.WaitingReason {
    /// Waiting for the other participants of coordinated playback, which never happens on Android.
    public static let waitingForCoordinatedPlayback = AVPlayer.WaitingReason(rawValue: "AVPlayerWaitingForCoordinatedPlaybackReason")
}

extension NSCoder {
    /// Archives a time under the key (as its value, timescale, flags and epoch).
    public func encode(_ time: CMTime, forKey key: String) {
        encode(time.value, forKey: key + ".value")
        encode(time.timescale, forKey: key + ".timescale")
        encode(Int32(bitPattern: time.flags.rawValue), forKey: key + ".flags")
        encode(time.epoch, forKey: key + ".epoch")
    }

    /// The time `encode(_:forKey:)` archived under the key; invalid when there's none.
    public func decodeTime(forKey key: String) -> CMTime {
        guard containsValue(forKey: key + ".flags") else { return .invalid }
        return CMTime(value: decodeInt64(forKey: key + ".value"), timescale: decodeInt32(forKey: key + ".timescale"),
                      flags: CMTimeFlags(rawValue: UInt32(bitPattern: decodeInt32(forKey: key + ".flags"))), epoch: decodeInt64(forKey: key + ".epoch"))
    }

    /// Archives a time range under the key.
    public func encode(_ timeRange: CMTimeRange, forKey key: String) {
        encode(timeRange.start, forKey: key + ".start")
        encode(timeRange.duration, forKey: key + ".duration")
    }

    /// The time range `encode(_:forKey:)` archived under the key; invalid when there's none.
    public func decodeTimeRange(forKey key: String) -> CMTimeRange {
        CMTimeRange(start: decodeTime(forKey: key + ".start"), duration: decodeTime(forKey: key + ".duration"))
    }
}

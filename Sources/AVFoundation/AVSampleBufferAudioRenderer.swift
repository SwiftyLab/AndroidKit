// Plays linear PCM sample buffers in step with a synchronizer's timebase, through an AAudio output stream (on hosts,
// the silent clock thread `_AudioStream` uses there). The synchronizer's timebase runs on the host time clock; the
// renderer plays the samples whose timestamps the timebase reaches, so audio and anything else timed by the
// timebase stay together. Compressed audio isn't decoded here: enqueuing it fails the renderer.
import Foundation
import CoreMedia

/// Whether a queued renderer is rendering.
public enum AVQueuedSampleBufferRenderingStatus: Int, Sendable, Equatable, Hashable {
    case unknown = 0
    case rendering = 1
    case failed = 2
}

/// Plays audio sample buffers on the timeline of the synchronizer it's added to.
open class AVSampleBufferAudioRenderer: NSObject, AVQueuedSampleBufferRendering, @unchecked Sendable {
    struct Chunk {
        var start: Double
        var rate: Double
        var samples: [[Float]]
        var end: Double { start + Double(samples.first?.count ?? 0) / rate }
    }

    private let _lock = NSLock()
    private var _chunks: [Chunk] = []
    private var _status: AVQueuedSampleBufferRenderingStatus = .unknown
    private var _error: Error?
    private var _stream: _AudioStream?
    private var _streamRate: Double = 0
    private var _channels = 0
    private var _request: (queue: DispatchQueue, block: @Sendable () -> Void)?
    private var _requestScheduled = false
    private var _ownTimebase: CMTimebase?
    weak var _synchronizer: AVSampleBufferRenderSynchronizer?

    /// How far ahead the renderer wants samples queued.
    private static let wanted: Double = 1

    public override init() { super.init() }

    deinit { _stream?.stop() }

    open var volume: Float = 1
    open var isMuted: Bool = false
    /// Kept: a rate other than 1 changes the pitch with the speed here, as varispeed does.
    open var audioTimePitchAlgorithm: AVAudioTimePitchAlgorithm = .timeDomain
    open var allowedAudioSpatializationFormats: AVAudioSpatializationFormats = .monoStereoAndMultichannel

    open var status: AVQueuedSampleBufferRenderingStatus { _lock.withLock { _status } }
    open var error: (any Error)? { _lock.withLock { _error } }

    /// The synchronizer's timebase; a stopped one of its own until the renderer is added to a synchronizer.
    public var timebase: CMTimebase {
        if let s = _synchronizer { return s.timebase }
        return _lock.withLock {
            if let t = _ownTimebase { return t }
            let t = (try? CMTimebase(sourceClock: .hostTimeClock)) ?? AVSampleBufferRenderSynchronizer._makeTimebase()
            _ownTimebase = t
            return t
        }
    }

    // MARK: Queueing

    /// Queues linear PCM samples, played when the timebase reaches their timestamps.
    open func enqueue(_ sampleBuffer: CMSampleBuffer) {
        guard let chunk = Self._decode(sampleBuffer) else {
            _lock.withLock {
                _status = .failed
                _error = AVError(.decodeFailed, userInfo: [NSLocalizedDescriptionKey: "Only linear PCM audio can be rendered here"])
            }
            return
        }
        _lock.withLock {
            if _status == .unknown { _status = .rendering }
            guard _status == .rendering else { return }
            let at = _chunks.firstIndex { $0.start > chunk.start } ?? _chunks.count
            _chunks.insert(chunk, at: at)
        }
        _ensureStream(rate: chunk.rate, channels: chunk.samples.count)
    }

    /// The seconds of samples queued past the timebase's time.
    private func _queuedAhead(_ now: Double) -> Double {
        _chunks.reduce(0) { $0 + max(0, $1.end - max($1.start, now)) }
    }

    open var isReadyForMoreMediaData: Bool {
        let now = timebase.time.seconds
        return _lock.withLock { _status != .failed && _queuedAhead(now.isFinite ? now : 0) < Self.wanted }
    }

    open var hasSufficientMediaDataForReliablePlaybackStart: Bool {
        let now = timebase.time.seconds
        return _lock.withLock { _queuedAhead(now.isFinite ? now : 0) >= 0.1 }
    }

    /// Calls the block on the queue whenever the renderer can take more samples, until stopped.
    open func requestMediaDataWhenReady(on queue: DispatchQueue, using block: @escaping @Sendable () -> Void) {
        _lock.withLock {
            _request = (queue, block)
            _requestScheduled = false
        }
        _offerIfReady()
    }

    open func stopRequestingMediaData() { _lock.withLock { _request = nil } }

    /// Schedules the request block when the renderer wants samples and it isn't already scheduled.
    private func _offerIfReady() {
        guard isReadyForMoreMediaData else { return }
        let request = _lock.withLock { () -> (queue: DispatchQueue, block: @Sendable () -> Void)? in
            guard let r = _request, !_requestScheduled else { return nil }
            _requestScheduled = true
            return r
        }
        guard let request else { return }
        request.queue.async { [weak self] in
            guard let self else { return }
            self._lock.withLock { self._requestScheduled = false }
            guard self._lock.withLock({ self._request != nil }) else { return }
            request.block()
            // Ask again while the block keeps filling and there's room.
            if self.isReadyForMoreMediaData, self._lock.withLock({ self._status != .failed }) {
                DispatchQueue.global().asyncAfter(deadline: .now() + 0.02) { [weak self] in self?._offerIfReady() }
            }
        }
    }

    open func flush() {
        _lock.withLock {
            _chunks = []
            if _status == .failed {
                _status = .unknown
                _error = nil
            }
        }
        _offerIfReady()
    }

    /// Drops the samples at and after the time.
    open func flush(fromSourceTime time: CMTime, completionHandler: @escaping @Sendable (Bool) -> Void) {
        let t = time.seconds
        _lock.withLock {
            _chunks = _chunks.compactMap { c in
                if c.start >= t { return nil }
                guard c.end > t else { return c }
                var cut = c
                let keep = max(0, Int(((t - c.start) * c.rate).rounded(.down)))
                cut.samples = c.samples.map { Array($0.prefix(keep)) }
                return cut
            }
        }
        DispatchQueue.global().async { completionHandler(true) }
        _offerIfReady()
    }

    @discardableResult
    open func flush(fromSourceTime time: CMTime) async -> Bool {
        await withCheckedContinuation { c in flush(fromSourceTime: time) { c.resume(returning: $0) } }
    }

    // MARK: Playing

    private func _ensureStream(rate: Double, channels: Int) {
        let needed = _lock.withLock { _stream == nil || _streamRate != rate || _channels != max(channels, 1) }
        guard needed else { return }
        let stream = _AudioStream(input: false, sampleRate: rate, channels: max(channels, 1)) { [weak self] data, frames in
            self?._render(data, frames: frames)
        }
        let old = _lock.withLock { () -> _AudioStream? in
            defer {
                _stream = stream
                _streamRate = rate
                _channels = stream?.channels ?? max(channels, 1)
            }
            return _stream
        }
        old?.stop()
        stream?.start()
    }

    /// The stream's thread: the samples at the timebase's time, at its rate.
    private func _render(_ data: UnsafeMutablePointer<Float>, frames: Int) {
        let tb = timebase
        let rate = tb.rate
        let now = tb.time.seconds
        let gain = isMuted ? 0 : max(0, volume)
        var consumed = false
        _lock.withLock {
            let channels = _channels
            let outRate = _stream?.sampleRate ?? _streamRate
            guard rate != 0, now.isFinite, outRate > 0, channels > 0 else { return }
            var ci = _chunks.firstIndex { $0.end > now } ?? _chunks.count
            for f in 0..<frames {
                let t = now + Double(f) / outRate * rate
                while ci < _chunks.count, _chunks[ci].end <= t { ci += 1 }
                guard ci < _chunks.count, _chunks[ci].start <= t else { continue }
                let chunk = _chunks[ci]
                let x = (t - chunk.start) * chunk.rate
                let i0 = Int(x), frac = Float(x - Double(i0))
                let count = chunk.samples[0].count
                for c in 0..<channels {
                    let s = chunk.samples[min(c, chunk.samples.count - 1)]
                    let a = s[min(i0, count - 1)], b = s[min(i0 + 1, count - 1)]
                    data[f * channels + c] = (a + (b - a) * frac) * gain
                }
            }
            // Forget what the timebase has passed.
            let before = _chunks.count
            _chunks.removeAll { $0.end <= now }
            consumed = _chunks.count != before
        }
        if consumed || rate != 0 { _offerIfReady() }
    }

    /// The buffer's samples as Float channels, with its start time and rate; nil unless it's linear PCM.
    static func _decode(_ buffer: CMSampleBuffer) -> Chunk? {
        guard let format = buffer.formatDescription, let d = format.audioStreamBasicDescription, d.mFormatID == kAudioFormatLinearPCM,
              d.mSampleRate > 0, d.mChannelsPerFrame > 0, d.mBitsPerChannel > 0, let block = buffer.dataBuffer,
              let bytes = try? block.dataBytes() else { return nil }
        let channels = Int(d.mChannelsPerFrame)
        let float = d.mFormatFlags & kAudioFormatFlagIsFloat != 0
        let big = d.mFormatFlags & kAudioFormatFlagIsBigEndian != 0
        let nonInterleaved = d.mFormatFlags & kAudioFormatFlagIsNonInterleaved != 0
        let sampleBytes = Int(d.mBitsPerChannel) / 8
        guard sampleBytes > 0 else { return nil }
        let frames = Int(buffer.numSamples)
        var samples = Array(repeating: [Float](repeating: 0, count: frames), count: channels)
        bytes.withUnsafeBytes { raw in
            for c in 0..<channels {
                for f in 0..<frames {
                    let offset = nonInterleaved ? (c * frames + f) * sampleBytes : (f * channels + c) * sampleBytes
                    guard offset + sampleBytes <= raw.count else { continue }
                    let p = raw.baseAddress! + offset
                    var v: Float = 0
                    switch (float, sampleBytes) {
                    case (true, 4):
                        let bits = p.loadUnaligned(as: UInt32.self)
                        v = Float(bitPattern: big ? bits.byteSwapped : bits)
                    case (true, 8):
                        let bits = p.loadUnaligned(as: UInt64.self)
                        v = Float(Double(bitPattern: big ? bits.byteSwapped : bits))
                    case (false, 2):
                        let raw16 = p.loadUnaligned(as: Int16.self)
                        v = Float(big ? raw16.byteSwapped : raw16) / 32768
                    case (false, 3):
                        let b0 = Int32(p.load(fromByteOffset: big ? 2 : 0, as: UInt8.self))
                        let b1 = Int32(p.load(fromByteOffset: 1, as: UInt8.self))
                        let b2 = Int32(Int8(bitPattern: p.load(fromByteOffset: big ? 0 : 2, as: UInt8.self)))
                        v = Float(b2 << 16 | b1 << 8 | b0) / 8_388_608
                    case (false, 4):
                        let raw32 = p.loadUnaligned(as: Int32.self)
                        v = Float(Double(big ? raw32.byteSwapped : raw32) / 2_147_483_648)
                    case (false, 1):
                        v = (Float(p.load(as: UInt8.self)) - 128) / 128
                    default:
                        v = 0
                    }
                    samples[c][f] = v
                }
            }
        }
        let pts = buffer.presentationTimeStamp
        return Chunk(start: pts.isValid ? pts.seconds : 0, rate: d.mSampleRate, samples: samples)
    }
}

/// Times renderers together: they play their samples as its timebase (on the host time clock) reaches them.
open class AVSampleBufferRenderSynchronizer: NSObject, @unchecked Sendable {
    private let _lock = NSLock()
    private let _timebase: CMTimebase
    private var _renderers: [any AVQueuedSampleBufferRendering] = []
    private var _observers: [ObjectIdentifier: DispatchSourceTimer] = [:]
    private var _pendingRate: DispatchSourceTimer?

    /// Posted when the rate changes.
    open class var rateDidChangeNotification: NSNotification.Name {
        NSNotification.Name("AVSampleBufferRenderSynchronizerRateDidChangeNotification")
    }

    static func _makeTimebase() -> CMTimebase {
        // Making a timebase on the host clock doesn't fail.
        try! CMTimebase(sourceClock: .hostTimeClock)
    }

    public override init() {
        _timebase = Self._makeTimebase()
        super.init()
    }

    open var timebase: CMTimebase { _timebase }

    /// Waits for every renderer to have enough samples before a rate other than 0 starts the timebase.
    open var delaysRateChangeUntilHasSufficientMediaData: Bool = true

    open var renderers: [any AVQueuedSampleBufferRendering] { _lock.withLock { _renderers } }

    open func addRenderer(_ renderer: any AVQueuedSampleBufferRendering) {
        _lock.withLock {
            guard !_renderers.contains(where: { $0 === renderer }) else { return }
            _renderers.append(renderer)
        }
        (renderer as? AVSampleBufferAudioRenderer)?._synchronizer = self
    }

    /// Removes the renderer (at once: the time isn't waited for); the handler gets true.
    open func removeRenderer(_ renderer: any AVQueuedSampleBufferRendering, at time: CMTime, completionHandler: (@Sendable (Bool) -> Void)? = nil) {
        _lock.withLock { _renderers.removeAll { $0 === renderer } }
        if let audio = renderer as? AVSampleBufferAudioRenderer, audio._synchronizer === self { audio._synchronizer = nil }
        if let completionHandler { DispatchQueue.global().async { completionHandler(true) } }
    }

    @discardableResult
    open func removeRenderer(_ renderer: any AVQueuedSampleBufferRendering, at time: CMTime) async -> Bool {
        await withCheckedContinuation { c in removeRenderer(renderer, at: time) { c.resume(returning: $0) } }
    }

    // MARK: Time and rate

    open var rate: Float {
        get { Float(_timebase.rate) }
        set { setRate(newValue, time: .invalid) }
    }

    open func currentTime() -> CMTime { _timebase.time }

    /// Sets the rate, and the time when valid.
    open func setRate(_ rate: Float, time: CMTime) {
        _apply(rate) { [timebase = _timebase] in
            if time.isValid { try? timebase.setTime(time) }
            try? timebase.setRate(Double(rate))
        }
    }

    /// Sets the rate with the timebase at `time` when the host clock reads `hostTime`.
    open func setRate(_ rate: Float, time: CMTime, atHostTime hostTime: CMTime) {
        _apply(rate) { [timebase = _timebase] in
            try? timebase.setRateAndAnchorTime(rate: Double(rate), anchorTime: time, referenceTime: hostTime)
        }
    }

    private func _apply(_ rate: Float, _ change: @escaping @Sendable () -> Void) {
        _lock.withLock {
            _pendingRate?.cancel()
            _pendingRate = nil
        }
        let ready = { [weak self] () -> Bool in
            guard let self else { return true }
            return self.renderers.allSatisfy { $0.hasSufficientMediaDataForReliablePlaybackStart }
        }
        let post = { [weak self] in
            guard let self else { return }
            NotificationCenter.default.post(name: Self.rateDidChangeNotification, object: self)
        }
        guard rate != 0, delaysRateChangeUntilHasSufficientMediaData, !ready() else {
            change()
            post()
            return
        }
        // Wait (up to two seconds) for the renderers to fill.
        let timer = DispatchSource.makeTimerSource(queue: .global())
        let deadline = ProcessInfo.processInfo.systemUptime + 2
        timer.schedule(deadline: .now() + 0.01, repeating: 0.01)
        timer.setEventHandler { [weak self] in
            guard let self else { timer.cancel(); return }
            guard ready() || ProcessInfo.processInfo.systemUptime > deadline else { return }
            timer.cancel()
            self._lock.withLock { if (self._pendingRate as AnyObject?) === (timer as AnyObject) { self._pendingRate = nil } }
            change()
            post()
        }
        _lock.withLock { _pendingRate = timer }
        timer.resume()
    }

    // MARK: Observers

    private final class Observer: NSObject, @unchecked Sendable {}

    /// Calls the block every interval of the timeline's time while it moves, on the queue (main by default).
    open func addPeriodicTimeObserver(forInterval interval: CMTime, queue: DispatchQueue?,
                                      using block: @escaping @Sendable (CMTime) -> Void) -> Any {
        let token = Observer()
        let step = max(interval.seconds, 0.001)
        let timer = DispatchSource.makeTimerSource(queue: queue ?? .main)
        var last = -Double.infinity
        timer.schedule(deadline: .now(), repeating: min(step, 0.05))
        timer.setEventHandler { [weak self] in
            guard let self else { return }
            let now = self._timebase.time.seconds
            guard now.isFinite, abs(now - last) >= step || (self._timebase.rate == 0 && now != last) else { return }
            last = now
            block(self._timebase.time)
        }
        _lock.withLock { _observers[ObjectIdentifier(token)] = timer }
        timer.resume()
        return token
    }

    /// Calls the block when the timeline's time passes one of the times, on the queue (main by default).
    open func addBoundaryTimeObserver(forTimes times: [NSValue], queue: DispatchQueue?, using block: @escaping @Sendable () -> Void) -> Any {
        let token = Observer()
        let boundaries = times.map { $0.timeValue.seconds }.filter(\.isFinite).sorted()
        let timer = DispatchSource.makeTimerSource(queue: queue ?? .main)
        var last = _timebase.time.seconds
        timer.schedule(deadline: .now() + 0.01, repeating: 0.01)
        timer.setEventHandler { [weak self] in
            guard let self else { return }
            let now = self._timebase.time.seconds
            defer { last = now }
            guard now.isFinite, last.isFinite, now != last else { return }
            let low = min(last, now), high = max(last, now)
            if boundaries.contains(where: { $0 > low && $0 <= high }) { block() }
        }
        _lock.withLock { _observers[ObjectIdentifier(token)] = timer }
        timer.resume()
        return token
    }

    open func removeTimeObserver(_ observer: Any) {
        guard let token = observer as? Observer else { return }
        let timer = _lock.withLock { _observers.removeValue(forKey: ObjectIdentifier(token)) }
        timer?.cancel()
    }
}

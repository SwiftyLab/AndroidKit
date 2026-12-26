// AVFAudio's player node: buffers and file segments scheduled one after another (or looping, or interrupting what
// plays), rendered while the node plays. Completion handlers run on a background queue: when the data has been
// consumed or rendered, or, for `.dataPlayedBack`, after the output device's latency too.
import Foundation
#if canImport(Android)
import Android
#endif
import CoreMedia

public struct AVAudioPlayerNodeBufferOptions: OptionSet, @unchecked Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static var loops: AVAudioPlayerNodeBufferOptions { .init(rawValue: 1) }
    public static var interrupts: AVAudioPlayerNodeBufferOptions { .init(rawValue: 2) }
    public static var interruptsAtLoop: AVAudioPlayerNodeBufferOptions { .init(rawValue: 4) }
}

public enum AVAudioPlayerNodeCompletionCallbackType: Int, @unchecked Sendable {
    case dataConsumed = 0
    case dataRendered = 1
    case dataPlayedBack = 2
}

public typealias AVAudioPlayerNodeCompletionHandler = (AVAudioPlayerNodeCompletionCallbackType) -> Void

/// Plays scheduled buffers and file segments.
open class AVAudioPlayerNode: AVAudioNode, AVAudioMixing, @unchecked Sendable {
    private final class Segment {
        enum Source {
            case buffer(AVAudioPCMBuffer)
            case file(AVAudioFile, start: AVAudioFramePosition, count: AVAudioFramePosition)
        }
        let source: Source
        let options: AVAudioPlayerNodeBufferOptions
        let when: AVAudioTime?
        let callbackType: AVAudioPlayerNodeCompletionCallbackType
        let completion: AVAudioPlayerNodeCompletionHandler?
        var position: AVAudioFramePosition = 0
        var scratch: AVAudioPCMBuffer?
        /// A looping segment stops looping at its end once a later one interrupts at the loop.
        var endsAtLoop = false

        init(_ source: Source, options: AVAudioPlayerNodeBufferOptions, when: AVAudioTime?,
             callbackType: AVAudioPlayerNodeCompletionCallbackType, completion: AVAudioPlayerNodeCompletionHandler?) {
            self.source = source
            self.options = options
            self.when = when
            self.callbackType = callbackType
            self.completion = completion
        }

        var length: AVAudioFramePosition {
            switch source {
            case .buffer(let b): return AVAudioFramePosition(b.frameLength)
            case .file(_, _, let count): return count
            }
        }
    }

    private let lock = NSRecursiveLock()
    private var queue: [Segment] = []
    private var playing = false
    /// When `play(at:)` asked to start, in the node's sample time; nil once started.
    private var startAt: AVAudioFramePosition?
    /// Frames rendered since play started (the player's time).
    private var playerSampleTime: AVAudioFramePosition = 0
    /// The node sample time play started at.
    private var playStartNodeTime: AVAudioFramePosition = 0
    private static let completions = DispatchQueue(label: "AVAudioPlayerNode completions")

    public override init() { super.init() }

    open override var numberOfInputs: Int { 0 }

    open var isPlaying: Bool { lock.withLock { playing } }

    // MARK: Scheduling

    private func schedule(_ segment: Segment) {
        lock.withLock {
            if segment.options.contains(.interruptsAtLoop), let current = queue.first, current.options.contains(.loops) {
                // The current loop finishes its pass; what was queued behind it goes.
                let dropped = queue.dropFirst()
                queue = [current]
                current.endsAtLoop = true
                for s in dropped { complete(s, now: true) }
            } else if segment.options.contains(.interrupts) {
                let dropped = queue
                queue = []
                for s in dropped { complete(s, now: true) }
            }
            queue.append(segment)
        }
    }

    open func scheduleBuffer(_ buffer: AVAudioPCMBuffer, completionHandler: AVAudioNodeCompletionHandler? = nil) {
        scheduleBuffer(buffer, at: nil, options: [], completionHandler: completionHandler)
    }

    open func scheduleBuffer(_ buffer: AVAudioPCMBuffer, at when: AVAudioTime?, options: AVAudioPlayerNodeBufferOptions = [],
                             completionHandler: AVAudioNodeCompletionHandler? = nil) {
        schedule(Segment(.buffer(buffer), options: options, when: when, callbackType: .dataConsumed,
                         completion: completionHandler.map { handler in { _ in handler() } }))
    }

    open func scheduleBuffer(_ buffer: AVAudioPCMBuffer, completionCallbackType callbackType: AVAudioPlayerNodeCompletionCallbackType,
                             completionHandler: AVAudioPlayerNodeCompletionHandler? = nil) {
        scheduleBuffer(buffer, at: nil, options: [], completionCallbackType: callbackType, completionHandler: completionHandler)
    }

    open func scheduleBuffer(_ buffer: AVAudioPCMBuffer, at when: AVAudioTime?, options: AVAudioPlayerNodeBufferOptions = [],
                             completionCallbackType callbackType: AVAudioPlayerNodeCompletionCallbackType,
                             completionHandler: AVAudioPlayerNodeCompletionHandler? = nil) {
        schedule(Segment(.buffer(buffer), options: options, when: when, callbackType: callbackType, completion: completionHandler))
    }

    open func scheduleBuffer(_ buffer: AVAudioPCMBuffer, atTime when: AVAudioTime? = nil, options: AVAudioPlayerNodeBufferOptions = [],
                             completionCallbackType callbackType: AVAudioPlayerNodeCompletionCallbackType = .dataConsumed,
                             completionHandler: AVAudioPlayerNodeCompletionHandler? = nil) {
        scheduleBuffer(buffer, at: when, options: options, completionCallbackType: callbackType, completionHandler: completionHandler)
    }

    open func scheduleFile(_ file: AVAudioFile, at when: AVAudioTime?, completionHandler: AVAudioNodeCompletionHandler? = nil) {
        scheduleSegment(file, startingFrame: 0, frameCount: AVAudioFrameCount(clamping: file.length), at: when, completionHandler: completionHandler)
    }

    open func scheduleFile(_ file: AVAudioFile, at when: AVAudioTime?, completionCallbackType callbackType: AVAudioPlayerNodeCompletionCallbackType,
                           completionHandler: AVAudioPlayerNodeCompletionHandler? = nil) {
        scheduleSegment(file, startingFrame: 0, frameCount: AVAudioFrameCount(clamping: file.length), at: when,
                        completionCallbackType: callbackType, completionHandler: completionHandler)
    }

    open func scheduleSegment(_ file: AVAudioFile, startingFrame startFrame: AVAudioFramePosition, frameCount numberFrames: AVAudioFrameCount,
                              at when: AVAudioTime?, completionHandler: AVAudioNodeCompletionHandler? = nil) {
        let count = min(AVAudioFramePosition(numberFrames), max(file.length - startFrame, 0))
        schedule(Segment(.file(file, start: startFrame, count: count), options: [], when: when, callbackType: .dataConsumed,
                         completion: completionHandler.map { handler in { _ in handler() } }))
    }

    open func scheduleSegment(_ file: AVAudioFile, startingFrame startFrame: AVAudioFramePosition, frameCount numberFrames: AVAudioFrameCount,
                              at when: AVAudioTime?, completionCallbackType callbackType: AVAudioPlayerNodeCompletionCallbackType,
                              completionHandler: AVAudioPlayerNodeCompletionHandler? = nil) {
        let count = min(AVAudioFramePosition(numberFrames), max(file.length - startFrame, 0))
        schedule(Segment(.file(file, start: startFrame, count: count), options: [], when: when, callbackType: callbackType,
                         completion: completionHandler))
    }

    // MARK: Async scheduling

    open func scheduleBuffer(_ buffer: AVAudioPCMBuffer) async {
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in scheduleBuffer(buffer) { c.resume() } }
    }

    open func scheduleBuffer(_ buffer: AVAudioPCMBuffer, at when: AVAudioTime?, options: AVAudioPlayerNodeBufferOptions = []) async {
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in scheduleBuffer(buffer, at: when, options: options) { c.resume() } }
    }

    open func scheduleBuffer(_ buffer: AVAudioPCMBuffer, completionCallbackType callbackType: AVAudioPlayerNodeCompletionCallbackType) async
        -> AVAudioPlayerNodeCompletionCallbackType {
        await withCheckedContinuation { c in scheduleBuffer(buffer, completionCallbackType: callbackType) { c.resume(returning: $0) } }
    }

    open func scheduleBuffer(_ buffer: AVAudioPCMBuffer, at when: AVAudioTime?, options: AVAudioPlayerNodeBufferOptions = [],
                             completionCallbackType callbackType: AVAudioPlayerNodeCompletionCallbackType) async -> AVAudioPlayerNodeCompletionCallbackType {
        await withCheckedContinuation { c in
            scheduleBuffer(buffer, at: when, options: options, completionCallbackType: callbackType) { c.resume(returning: $0) }
        }
    }

    open func scheduleFile(_ file: AVAudioFile, at when: AVAudioTime?) async {
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in scheduleFile(file, at: when) { c.resume() } }
    }

    open func scheduleFile(_ file: AVAudioFile, at when: AVAudioTime?, completionCallbackType callbackType: AVAudioPlayerNodeCompletionCallbackType) async
        -> AVAudioPlayerNodeCompletionCallbackType {
        await withCheckedContinuation { c in scheduleFile(file, at: when, completionCallbackType: callbackType) { c.resume(returning: $0) } }
    }

    open func scheduleSegment(_ file: AVAudioFile, startingFrame startFrame: AVAudioFramePosition, frameCount numberFrames: AVAudioFrameCount,
                              at when: AVAudioTime?) async {
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            scheduleSegment(file, startingFrame: startFrame, frameCount: numberFrames, at: when) { c.resume() }
        }
    }

    open func scheduleSegment(_ file: AVAudioFile, startingFrame startFrame: AVAudioFramePosition, frameCount numberFrames: AVAudioFrameCount,
                              at when: AVAudioTime?, completionCallbackType callbackType: AVAudioPlayerNodeCompletionCallbackType) async
        -> AVAudioPlayerNodeCompletionCallbackType {
        await withCheckedContinuation { c in
            scheduleSegment(file, startingFrame: startFrame, frameCount: numberFrames, at: when, completionCallbackType: callbackType) {
                c.resume(returning: $0)
            }
        }
    }

    // MARK: Playing

    open func play() { play(at: nil) }

    /// Starts playing now, or at `when` (in the node's time: its sample time, or a host time).
    open func play(at when: AVAudioTime?) {
        lock.withLock {
            guard !playing else { return }
            playing = true
            let nodeNow = _lastRenderTime?.sampleTime ?? 0
            if let when, when.isSampleTimeValid {
                startAt = when.sampleTime
            } else if let when, when.isHostTimeValid {
                let seconds = (Double(when.hostTime) - Double(AVAudioTime.now)) / 1e9
                startAt = nodeNow + AVAudioFramePosition(max(seconds, 0) * _rate)
            } else {
                startAt = nil
                playStartNodeTime = nodeNow
            }
        }
    }

    open func playAudio() throws { play() }
    open func playAudio(at when: AVAudioTime?) throws { play(at: when) }

    open func pause() { lock.withLock { playing = false } }

    /// Stops and forgets the schedule; the handlers of what didn't play run now.
    open func stop() {
        let dropped: [Segment] = lock.withLock {
            playing = false
            startAt = nil
            playerSampleTime = 0
            let d = queue
            queue = []
            return d
        }
        for s in dropped { complete(s, now: true) }
    }

    open override func reset() {
        stop()
        super.reset()
    }

    open func prepare(withFrameCount frameCount: AVAudioFrameCount) {}

    override func _stopped() { stop() }

    /// The player's time (frames since it started playing) for a time of the node.
    open func playerTime(forNodeTime nodeTime: AVAudioTime) -> AVAudioTime? {
        lock.withLock {
            guard playing || playerSampleTime > 0, nodeTime.isSampleTimeValid else { return nil }
            return AVAudioTime(sampleTime: nodeTime.sampleTime - playStartNodeTime, atRate: _rate)
        }
    }

    open func nodeTime(forPlayerTime playerTime: AVAudioTime) -> AVAudioTime? {
        lock.withLock {
            guard playing || playerSampleTime > 0, playerTime.isSampleTimeValid else { return nil }
            return AVAudioTime(sampleTime: playerTime.sampleTime + playStartNodeTime, atRate: _rate)
        }
    }

    private func complete(_ segment: Segment, now: Bool) {
        guard let completion = segment.completion else { return }
        let type = segment.callbackType
        let delay = type == .dataPlayedBack && !now ? (_engine?._latency ?? 0) : 0
        Self.completions.asyncAfter(deadline: .now() + delay) { completion(type) }
    }

    override func _render(bus: Int, into out: AVAudioPCMBuffer, frames: Int, cycle: Int, sampleTime: Int64) {
        lock.lock()
        defer { lock.unlock() }
        guard playing else { return }
        var offset = 0
        if let start = startAt {
            let wait = Int(start - sampleTime)
            if wait >= frames { return }
            offset = max(wait, 0)
            startAt = nil
            playStartNodeTime = sampleTime + Int64(offset)
        }
        while offset < frames, let segment = queue.first {
            if let when = segment.when, when.isSampleTimeValid {
                // A segment with a time starts at that player time; until then, silence.
                let wait = Int(when.sampleTime - (playerSampleTime + Int64(offset)))
                if wait > 0 {
                    let n = min(wait, frames - offset)
                    offset += n
                    continue
                }
            }
            let remaining = Int(segment.length - segment.position)
            let n = min(remaining, frames - offset)
            if n > 0 { copy(segment, count: n, into: out, at: offset) }
            segment.position += AVAudioFramePosition(n)
            offset += n
            if segment.position >= segment.length {
                if segment.options.contains(.loops), segment.length > 0, !segment.endsAtLoop {
                    segment.position = 0
                    continue
                }
                queue.removeFirst()
                complete(segment, now: false)
            }
        }
        playerSampleTime += Int64(frames)
    }

    private func copy(_ segment: Segment, count: Int, into out: AVAudioPCMBuffer, at offset: Int) {
        switch segment.source {
        case .buffer(let b):
            out._copyFrames(from: b, at: Int(segment.position), to: offset, count: count)
        case .file(let file, let start, _):
            let format = file.processingFormat
            if segment.scratch == nil || Int(segment.scratch!.frameCapacity) < count {
                segment.scratch = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(max(count, 4096)))
            }
            guard let scratch = segment.scratch else { return }
            file.framePosition = start + segment.position
            guard (try? file.read(into: scratch, frameCount: AVAudioFrameCount(count))) != nil else { return }
            out._copyFrames(from: scratch, at: 0, to: offset, count: min(count, Int(scratch.frameLength)))
        }
    }

    public func destination(forMixer mixer: AVAudioNode, bus: AVAudioNodeBus) -> AVAudioMixingDestination? {
        _engine?._destination(for: self, mixer: mixer, bus: bus)
    }
    open var volume: Float { get { _mix.volume } set { _mix.volume = newValue } }
    open var pan: Float { get { _mix.pan } set { _mix.pan = max(-1, min(1, newValue)) } }
    open var renderingAlgorithm: AVAudio3DMixingRenderingAlgorithm { get { _mix.algorithm } set { _mix.algorithm = newValue } }
    open var sourceMode: AVAudio3DMixingSourceMode { get { _mix.sourceMode } set { _mix.sourceMode = newValue } }
    open var pointSourceInHeadMode: AVAudio3DMixingPointSourceInHeadMode { get { _mix.inHead } set { _mix.inHead = newValue } }
    open var rate: Float { get { _mix.rate } set { _mix.rate = newValue } }
    open var reverbBlend: Float { get { _mix.reverbBlend } set { _mix.reverbBlend = newValue } }
    open var obstruction: Float { get { _mix.obstruction } set { _mix.obstruction = newValue } }
    open var occlusion: Float { get { _mix.occlusion } set { _mix.occlusion = newValue } }
    open var position: AVAudio3DPoint { get { _mix.position } set { _mix.position = newValue } }
}

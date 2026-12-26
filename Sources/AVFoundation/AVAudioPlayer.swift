// AVFAudio's file player and recorder: a file (or data) played through its own output stream, read a buffer at a
// time on the device's thread and resampled to the device's rate; and the microphone recorded into a file through
// AVAudioFile (linear PCM files, or AAC through Android's encoder). Delegates are called on the main queue. A rate
// other than 1 changes the pitch as well, unlike iOS's time-stretching.
import Foundation
#if canImport(Android)
import Android
#endif
import CoreMedia

@MainActor
public protocol AVAudioPlayerDelegate: NSObjectProtocol {
    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool)
    func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: (any Error)?)
}

extension AVAudioPlayerDelegate {
    public func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {}
    public func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: (any Error)?) {}
}

/// The monotonic clock, in seconds, that `deviceCurrentTime` and `play(atTime:)` use.
func _deviceSeconds() -> TimeInterval { Double(DispatchTime.now().uptimeNanoseconds) / 1e9 }

/// Plays an audio file or data.
open class AVAudioPlayer: NSObject, @unchecked Sendable {
    public let url: URL?
    public let data: Data?
    private let file: AVAudioFile
    private var temporaryCopy: URL?
    private let lock = NSRecursiveLock()
    private var stream: _AudioStream?
    private var playing = false
    private var position: AVAudioFramePosition = 0
    private var loopsDone = 0
    private var resampler: _Resampler?
    private var resamplerRatio: Double = 0
    private var meters = _Meters()
    private var fade: (from: Float, to: Float, frames: Int, done: Int)?
    private var scratch: AVAudioPCMBuffer
    private var pendingStart: DispatchWorkItem?

    open weak var delegate: (any AVAudioPlayerDelegate)?
    open var numberOfLoops: Int = 0
    open var isMeteringEnabled = false
    open var enableRate = false
    private var _volume: Float = 1
    private var _pan: Float = 0
    private var _rate: Float = 1
    private var _channelAssignments: [AVAudioSessionChannelDescription]?
    /// Where the channels go, from `channelAssignments` (or set by the speech synthesizer).
    var _route: _ChannelRoute? {
        didSet { if oldValue != _route { reopenStream() } }
    }
    /// Called on the main queue when playing reaches the end, before the delegate.
    var _onFinish: (() -> Void)?

    public convenience init(contentsOf url: URL) throws { try self.init(contentsOf: url, fileTypeHint: nil) }
    public convenience init(contentsOfURL url: URL) throws { try self.init(contentsOf: url, fileTypeHint: nil) }
    public convenience init(contentsOfURL url: URL, fileTypeHint utiString: String?) throws { try self.init(contentsOf: url, fileTypeHint: utiString) }

    public init(contentsOf url: URL, fileTypeHint utiString: String?) throws {
        self.url = url
        data = nil
        file = try AVAudioFile(forReading: url)
        scratch = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 4096)!
        super.init()
    }

    public convenience init(data: Data) throws { try self.init(data: data, fileTypeHint: nil) }

    public init(data: Data, fileTypeHint utiString: String?) throws {
        let copy = _AudioCodec.temporaryURL(Self.fileExtension(data: data, hint: utiString))
        guard FileManager.default.createFile(atPath: copy.path, contents: data) else { throw _AudioFileError.error(_AudioFileError.permissions) }
        do {
            file = try AVAudioFile(forReading: copy)
        } catch {
            try? FileManager.default.removeItem(at: copy)
            throw error
        }
        url = nil
        self.data = data
        temporaryCopy = copy
        scratch = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 4096)!
        super.init()
    }

    deinit {
        stream?.stop()
        file.close()
        if let temporaryCopy { try? FileManager.default.removeItem(at: temporaryCopy) }
    }

    /// The extension that tells the decoder what the bytes are.
    static func fileExtension(data: Data, hint: String?) -> String {
        if let hint, let ext = [AVFileType.wav.rawValue: "wav", AVFileType.aiff.rawValue: "aiff", AVFileType.aifc.rawValue: "aifc",
                                AVFileType.caf.rawValue: "caf", AVFileType.mp3.rawValue: "mp3", AVFileType.m4a.rawValue: "m4a",
                                AVFileType.mp4.rawValue: "mp4", AVFileType.ac3.rawValue: "ac3"][hint] { return ext }
        let head = [UInt8](data.prefix(12))
        func tag(_ s: String, at offset: Int = 0) -> Bool { head.count >= offset + 4 && Array(head[offset..<(offset + 4)]) == Array(s.utf8) }
        if tag("RIFF") { return "wav" }
        if tag("FORM") { return "aiff" }
        if tag("caff") { return "caf" }
        if tag("fLaC") { return "flac" }
        if tag("OggS") { return "ogg" }
        if tag("ftyp", at: 4) { return "m4a" }
        if tag("ID3") || (head.count >= 2 && head[0] == 0xFF && head[1] & 0xE0 == 0xE0) { return head.count >= 2 && head[1] & 0x06 == 0 ? "aac" : "mp3" }
        return "dat"
    }

    open var format: AVAudioFormat { file.fileFormat }
    open var settings: [String: Any] { file.fileFormat.settings }
    open var numberOfChannels: Int { Int(file.fileFormat.channelCount) }
    open var duration: TimeInterval { Double(file.length) / file.processingFormat.sampleRate }
    open var isPlaying: Bool { lock.withLock { playing } }
    open var deviceCurrentTime: TimeInterval { _deviceSeconds() }

    open var currentTime: TimeInterval {
        get { lock.withLock { Double(position) / file.processingFormat.sampleRate } }
        set { lock.withLock { position = AVAudioFramePosition(max(0, min(newValue, duration)) * file.processingFormat.sampleRate) } }
    }

    open var volume: Float {
        get { lock.withLock { _volume } }
        set { lock.withLock { _volume = max(0, min(1, newValue)); fade = nil } }
    }

    open var pan: Float {
        get { lock.withLock { _pan } }
        set { lock.withLock { _pan = max(-1, min(1, newValue)) } }
    }

    /// 0.5 to 2, when `enableRate` was set before `prepareToPlay()`.
    open var rate: Float {
        get { lock.withLock { _rate } }
        set { lock.withLock { _rate = max(0.5, min(2, newValue)) } }
    }

    /// Ramps the volume over `duration` seconds.
    open func setVolume(_ volume: Float, fadeDuration duration: TimeInterval) {
        lock.withLock {
            let target = max(0, min(1, volume))
            let frames = Int(duration * (stream?.sampleRate ?? file.processingFormat.sampleRate))
            if frames <= 0 { _volume = target; fade = nil } else { fade = (_volume, target, frames, 0) }
        }
    }

    /// The output channels the file's channels play on, from the session's current route: the file's first channel on
    /// the first description's channel, and so on, on that port's device (descriptions of other ports are left out).
    /// Nil, or a count other than `numberOfChannels`, plays on the system's output as usual.
    open var channelAssignments: [AVAudioSessionChannelDescription]? {
        get { lock.withLock { _channelAssignments } }
        set {
            lock.withLock {
                _channelAssignments = newValue
                _route = newValue.flatMap { $0.count == numberOfChannels ? _ChannelRoute(assigning: $0) : nil }
            }
        }
    }

    /// Opens the output again for a new route, carrying on playing if it was.
    private func reopenStream() {
        lock.withLock {
            guard let old = stream else { return }
            let wasPlaying = playing
            old.stop()
            stream = nil
            if wasPlaying {
                playing = false
                _ = play()
            }
        }
    }

    @discardableResult
    open func prepareToPlay() -> Bool {
        lock.withLock {
            if stream != nil { return true }
            let channels = _route?.sources.count ?? min(max(numberOfChannels, 1), 2)
            stream = _AudioStream(input: false, sampleRate: file.processingFormat.sampleRate, channels: channels, deviceID: _route?.deviceID) { [weak self] data, frames in
                self?.render(data, frames: frames)
            }
            return stream != nil
        }
    }

    @discardableResult
    open func play() -> Bool {
        lock.withLock {
            guard prepareToPlay(), let stream else { return false }
            if position >= file.length { position = 0 }
            playing = stream.start()
            return playing
        }
    }

    /// Plays at a `deviceCurrentTime`.
    @discardableResult
    open func play(atTime time: TimeInterval) -> Bool {
        guard prepareToPlay() else { return false }
        let delay = time - deviceCurrentTime
        guard delay > 0 else { return play() }
        let item = DispatchWorkItem { [weak self] in _ = self?.play() }
        lock.withLock { pendingStart?.cancel(); pendingStart = item }
        DispatchQueue.global(qos: .userInteractive).asyncAfter(deadline: .now() + delay, execute: item)
        return true
    }

    open func pause() {
        lock.withLock {
            pendingStart?.cancel()
            playing = false
            stream?.pause()
        }
    }

    /// Stops; unlike `pause()`, it lets go of the output. The position stays where it is.
    open func stop() {
        lock.withLock {
            pendingStart?.cancel()
            playing = false
            stream?.stop()
            stream = nil
        }
    }

    open func updateMeters() {}
    open func averagePower(forChannel channelNumber: Int) -> Float { lock.withLock { meters.average(channelNumber) } }
    open func peakPower(forChannel channelNumber: Int) -> Float { lock.withLock { meters.peak(channelNumber) } }

    /// The device's callback.
    private func render(_ data: UnsafeMutablePointer<Float>, frames: Int) {
        lock.lock()
        guard playing, let stream else { lock.unlock(); return }
        let channels = stream.channels
        let fileRate = file.processingFormat.sampleRate
        let ratio = fileRate / stream.sampleRate * Double(enableRate ? _rate : 1)
        if abs(ratio - 1) > 1e-6, resampler == nil || resamplerRatio != ratio {
            resampler = _Resampler(from: fileRate * Double(enableRate ? _rate : 1), to: stream.sampleRate)
            resamplerRatio = ratio
        } else if abs(ratio - 1) <= 1e-6 {
            resampler = nil
        }
        var written = 0
        var finished = false
        while written < frames {
            let want = frames - written
            let sourceFrames = resampler?.sourceFrames(for: want) ?? want
            if Int(scratch.frameCapacity) < sourceFrames { scratch = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(sourceFrames))! }
            file.framePosition = position
            _ = try? file.read(into: scratch, frameCount: AVAudioFrameCount(sourceFrames))
            let got = Int(scratch.frameLength)
            if got < sourceFrames {
                // Pad with silence: the end, or a loop's start next round.
                for c in 0..<Int(scratch.format.channelCount) { (_PCM.floats(scratch, c) + got).initialize(repeating: 0, count: sourceFrames - got) }
                scratch.frameLength = AVAudioFrameCount(sourceFrames)
            }
            position += AVAudioFramePosition(got)
            let block = resampler?.resample(scratch, into: want) ?? scratch
            let n = resampler == nil ? min(got, want) : (got < sourceFrames ? Int(Double(got) / ratio) : want)
            mix(block, count: min(n, want), into: data + written * channels, channels: channels)
            written += max(n, 0)
            if got < sourceFrames {
                if numberOfLoops < 0 || loopsDone < numberOfLoops {
                    loopsDone += 1
                    position = 0
                    if got == 0 && n == 0 { continue }
                } else {
                    finished = true
                    break
                }
            }
        }
        if isMeteringEnabled { meters.update(data, frames: frames, channels: channels) }
        if finished {
            playing = false
            position = 0
            loopsDone = 0
            let s = stream
            lock.unlock()
            DispatchQueue.main.async { [weak self] in
                s.stop()
                guard let self else { return }
                self._onFinish?()
                MainActor.assumeIsolated { self.delegate?.audioPlayerDidFinishPlaying(self, successfully: true) }
            }
            return
        }
        lock.unlock()
    }

    private func mix(_ block: AVAudioPCMBuffer, count: Int, into out: UnsafeMutablePointer<Float>, channels: Int) {
        guard count > 0 else { return }
        let sc = Int(block.format.channelCount)
        let angle = (Double(_pan) + 1) * .pi / 4
        let gains: [Float] = channels == 2 && _pan != 0 ? [Float(cos(angle) * 2.squareRoot()), Float(sin(angle) * 2.squareRoot())] : [1, 1]
        for f in 0..<count {
            var v = _volume
            if var fade {
                fade.done += 1
                let t = Float(min(fade.done, fade.frames)) / Float(fade.frames)
                v = fade.from + (fade.to - fade.from) * t
                if fade.done >= fade.frames { _volume = fade.to; self.fade = nil } else { self.fade = fade; _volume = v }
            }
            if let route = _route {
                // The assigned channels, without panning.
                for c in 0..<channels {
                    guard c < route.sources.count, let source = route.sources[c] else { continue }
                    out[f * channels + c] = _PCM.floats(block, min(source, sc - 1))[f] * v
                }
                continue
            }
            for c in 0..<channels {
                let s = _PCM.floats(block, min(c, sc - 1))[f]
                out[f * channels + c] = s * v * (channels == 2 ? gains[c] : 1)
            }
        }
    }
}

// MARK: - Recorder

public protocol AVAudioRecorderDelegate: NSObjectProtocol, Sendable {
    func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool)
    func audioRecorderEncodeErrorDidOccur(_ recorder: AVAudioRecorder, error: (any Error)?)
}

extension AVAudioRecorderDelegate {
    public func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {}
    public func audioRecorderEncodeErrorDidOccur(_ recorder: AVAudioRecorder, error: (any Error)?) {}
}

/// Records the microphone into a file.
open class AVAudioRecorder: NSObject, @unchecked Sendable {
    public let url: URL
    public let settings: [String: Any]
    public let format: AVAudioFormat
    open weak var delegate: (any AVAudioRecorderDelegate)?
    open var isMeteringEnabled = false
    private let lock = NSRecursiveLock()
    private var file: AVAudioFile?
    private var stream: _AudioStream?
    private var recording = false
    private var frames: AVAudioFramePosition = 0
    private var limit: AVAudioFramePosition?
    private var meters = _Meters()
    private var pendingStart: DispatchWorkItem?
    private let writer = DispatchQueue(label: "AVAudioRecorder")

    public init(url: URL, settings: [String: Any]) throws {
        guard let format = AVAudioFormat(settings: settings) else { throw _AudioFileError.error(_AudioFileError.unsupportedDataFormat) }
        self.url = url
        self.settings = settings
        self.format = format
        super.init()
    }

    public convenience init(URL url: URL, settings: [String: Any]) throws { try self.init(url: url, settings: settings) }

    public convenience init(url: URL, format: AVAudioFormat) throws { try self.init(url: url, settings: format.settings) }
    public convenience init(URL url: URL, format: AVAudioFormat) throws { try self.init(url: url, settings: format.settings) }

    deinit {
        stream?.stop()
        file?.close()
    }

    open var isRecording: Bool { lock.withLock { recording } }
    open var currentTime: TimeInterval { lock.withLock { recording || frames > 0 ? Double(frames) / format.sampleRate : 0 } }
    open var deviceCurrentTime: TimeInterval { _deviceSeconds() }

    /// Creates the file and opens the microphone.
    @discardableResult
    open func prepareToRecord() -> Bool {
        lock.withLock {
            if file == nil {
                file = try? AVAudioFile(forWriting: url, settings: settings)
                guard file != nil else { return false }
            }
            if stream == nil {
                let channels = Int(format.channelCount)
                stream = _AudioStream(input: true, sampleRate: format.sampleRate, channels: channels) { [weak self] data, frames in
                    self?.captured(data, frames: frames)
                }
            }
            return stream != nil
        }
    }

    @discardableResult
    open func record() -> Bool {
        lock.withLock {
            guard prepareToRecord(), let stream else { return false }
            recording = stream.start()
            return recording
        }
    }

    @discardableResult
    open func record(forDuration duration: TimeInterval) -> Bool {
        lock.withLock { limit = frames + AVAudioFramePosition(duration * format.sampleRate) }
        return record()
    }

    @discardableResult
    open func record(atTime time: TimeInterval) -> Bool { record(atTime: time, forDuration: 0) }

    @discardableResult
    open func record(atTime time: TimeInterval, forDuration duration: TimeInterval) -> Bool {
        guard prepareToRecord() else { return false }
        let delay = time - deviceCurrentTime
        let start = { [weak self] in
            guard let self else { return }
            if duration > 0 { _ = self.record(forDuration: duration) } else { _ = self.record() }
        }
        guard delay > 0 else { start(); return isRecording }
        let item = DispatchWorkItem(block: start)
        lock.withLock { pendingStart?.cancel(); pendingStart = item }
        DispatchQueue.global(qos: .userInteractive).asyncAfter(deadline: .now() + delay, execute: item)
        return true
    }

    open func pause() {
        lock.withLock {
            pendingStart?.cancel()
            recording = false
            stream?.pause()
        }
    }

    /// Stops recording and finishes the file; the delegate hears about it.
    open func stop() { finish(successfully: true) }

    private func finish(successfully: Bool) {
        let (wasOpen, s): (Bool, _AudioStream?) = lock.withLock {
            pendingStart?.cancel()
            let had = file != nil
            recording = false
            let s = stream
            stream = nil
            limit = nil
            return (had, s)
        }
        s?.stop()
        writer.sync {}
        lock.withLock {
            file?.close()
            file = nil
            frames = 0
        }
        guard wasOpen else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.delegate?.audioRecorderDidFinishRecording(self, successfully: successfully)
        }
    }

    /// Deletes the file, when not recording.
    @discardableResult
    open func deleteRecording() -> Bool {
        lock.withLock {
            guard !recording else { return false }
            file?.close()
            file = nil
            return (try? FileManager.default.removeItem(at: url)) != nil
        }
    }

    open func updateMeters() {}
    open func averagePower(forChannel channelNumber: Int) -> Float { lock.withLock { meters.average(channelNumber) } }
    open func peakPower(forChannel channelNumber: Int) -> Float { lock.withLock { meters.peak(channelNumber) } }

    /// The microphone's callback: the frames go to the file on the writer queue.
    private func captured(_ data: UnsafeMutablePointer<Float>, frames count: Int) {
        lock.lock()
        guard recording, let file, let stream else { lock.unlock(); return }
        var n = count
        if let limit { n = Int(min(AVAudioFramePosition(n), max(limit - frames, 0))) }
        let channels = stream.channels
        if isMeteringEnabled { meters.update(data, frames: count, channels: channels) }
        let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(max(n, 1)))!
        let fileChannels = Int(file.processingFormat.channelCount)
        for c in 0..<fileChannels {
            let d = _PCM.floats(buffer, c), source = min(c, channels - 1)
            for f in 0..<n { d[f] = data[f * channels + source] }
        }
        buffer.frameLength = AVAudioFrameCount(n)
        frames += AVAudioFramePosition(n)
        let reachedLimit = limit.map { frames >= $0 } ?? false
        lock.unlock()
        writer.async { [weak self] in
            do {
                try file.write(from: buffer)
            } catch {
                guard let self else { return }
                DispatchQueue.main.async { self.delegate?.audioRecorderEncodeErrorDidOccur(self, error: error) }
            }
        }
        if reachedLimit { DispatchQueue.main.async { [weak self] in self?.finish(successfully: true) } }
    }
}

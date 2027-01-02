// The audio hardware the engine, players and recorder use: on Android an AAudio stream (Float32, interleaved, low
// latency, shared), whose callback runs on AAudio's high-priority thread; elsewhere (Linux hosts, tests) a clock
// thread that asks for output and delivers silent input at the real rate, as a device with no speaker or microphone
// attached would.
import Foundation
#if canImport(Android)
import Android
#endif
#if os(Android)
@_implementationOnly import CAndroidMedia
#endif

/// An output or input stream of interleaved Float32 frames.
final class _AudioStream: @unchecked Sendable {
    /// Fills `frames` frames of `channels` interleaved samples (output), or takes them (input).
    typealias Callback = (UnsafeMutablePointer<Float>, Int) -> Void

    let isInput: Bool
    /// Android's voice communication input preset (echo cancelling), for voice processing.
    private let voiceCommunication: Bool
    private(set) var sampleRate: Double
    private(set) var channels: Int
    private let callback: Callback
    private let lock = NSLock()
    private var running = false
    #if os(Android)
    private let context = _AudioCallbackContext()
    private var stream: OpaquePointer? { context.stream }
    #endif
    private var thread: Thread?
    private var scratch: UnsafeMutablePointer<Float>?

    /// The rate the device prefers when the caller has none: Android's usual output rate.
    static let defaultSampleRate: Double = 48000

    /// Opens a stream; nil when the device can't be opened (no permission to record, no audio device).
    /// The Android audio device it plays on or records from (`AudioDeviceInfo.getId()`); nil for the system's choice.
    private let deviceID: Int32?
    /// Off Android, the frames of each period of the stand-in device when set: a test's stand-in for a device whose
    /// bursts are shorter than ten milliseconds (a phone's low-latency input can call back every millisecond).
    private let periodFrames: Int?

    init?(input: Bool, sampleRate: Double?, channels: Int, voiceCommunication: Bool = false, deviceID: Int32? = nil,
          periodFrames: Int? = nil, callback: @escaping Callback) {
        isInput = input
        self.periodFrames = periodFrames
        self.voiceCommunication = voiceCommunication
        self.deviceID = deviceID
        self.sampleRate = sampleRate ?? Self.defaultSampleRate
        self.channels = max(channels, 1)
        self.callback = callback
        #if os(Android)
        guard open(sampleRate: sampleRate) else { return nil }
        #endif
    }

    deinit {
        #if os(Android)
        // The render callback may have held the last reference. Closing on that
        // thread cannot wait for the callback to finish. Keep its user data alive
        // until a different thread has finished closing the native stream.
        if stream != nil {
            DispatchQueue.global().async { [context, running] in
                withExtendedLifetime(context) {
                    if let stream = context.stream {
                        if running { AAudioStream_requestStop(stream) }
                        AAudioStream_close(stream)
                    }
                }
            }
        }
        #else
        stop()
        #endif
        scratch?.deallocate()
    }

    /// The device's output latency in seconds, as far as it says.
    var latency: TimeInterval {
        #if os(Android)
        guard let stream else { return 0 }
        let burst = Double(AAudioStream_getFramesPerBurst(stream))
        let buffer = Double(AAudioStream_getBufferSizeInFrames(stream))
        return (burst + buffer) / max(sampleRate, 1)
        #else
        return 0.01
        #endif
    }

    var isRunning: Bool { lock.withLock { running } }

    @discardableResult
    func start() -> Bool {
        // A call's audio starting puts back the communication mode Android may have ended.
        AVAudioSession.sharedInstance()._restoreCommunicationMode()
        lock.lock()
        defer { lock.unlock() }
        guard !running else { return true }
        #if os(Android)
        guard let stream, AAudioStream_requestStart(stream) == aaudio_result_t(AAUDIO_OK) else { return false }
        running = true
        return true
        #else
        running = true
        let t = Thread { [weak self] in self?.clock() }
        t.qualityOfService = .userInteractive
        t.name = isInput ? "AVAudio input" : "AVAudio output"
        thread = t
        t.start()
        return true
        #endif
    }

    func stop() {
        lock.lock()
        let was = running
        running = false
        lock.unlock()
        guard was else { return }
        #if os(Android)
        if let stream { AAudioStream_requestStop(stream) }
        #endif
    }

    func pause() {
        #if os(Android)
        lock.lock()
        let was = running
        running = false
        lock.unlock()
        if was, let stream { AAudioStream_requestPause(stream) }
        #else
        stop()
        #endif
    }

    /// Called on the device's thread.
    fileprivate func process(_ data: UnsafeMutablePointer<Float>, _ frames: Int) -> Bool {
        guard lock.withLock({ running }) else {
            if !isInput { data.initialize(repeating: 0, count: frames * channels) }
            return false
        }
        // Output starts silent; input is silenced while the app's input is muted.
        if !isInput || _AudioSessionPreferences.shared.isInputMuted { data.initialize(repeating: 0, count: frames * channels) }
        callback(data, frames)
        return true
    }

    #if os(Android)
    private func open(sampleRate: Double?) -> Bool {
        var builder: OpaquePointer?
        guard AAudio_createStreamBuilder(&builder) == aaudio_result_t(AAUDIO_OK), let builder else { return false }
        defer { AAudioStreamBuilder_delete(builder) }
        AAudioStreamBuilder_setDirection(builder, isInput ? aaudio_direction_t(AAUDIO_DIRECTION_INPUT) : aaudio_direction_t(AAUDIO_DIRECTION_OUTPUT))
        AAudioStreamBuilder_setFormat(builder, aaudio_format_t(AAUDIO_FORMAT_PCM_FLOAT))
        AAudioStreamBuilder_setChannelCount(builder, Int32(channels))
        if let deviceID {
            AAudioStreamBuilder_setDeviceId(builder, deviceID)
        } else if isInput, let device = _AudioSessionPreferences.shared.preferredInputDeviceID {
            AAudioStreamBuilder_setDeviceId(builder, device)
        }
        let preferredRate = isInput ? 0 : _AudioSessionPreferences.shared.preferredSampleRate
        if let rate = sampleRate ?? (preferredRate > 0 ? preferredRate : nil) { AAudioStreamBuilder_setSampleRate(builder, Int32(rate.rounded())) }
        AAudioStreamBuilder_setSharingMode(builder, aaudio_sharing_mode_t(AAUDIO_SHARING_MODE_SHARED))
        AAudioStreamBuilder_setPerformanceMode(builder, aaudio_performance_mode_t(AAUDIO_PERFORMANCE_MODE_LOW_LATENCY))
        if isInput { AAudioStreamBuilder_setInputPreset(builder, aaudio_input_preset_t(voiceCommunication ? AAUDIO_INPUT_PRESET_VOICE_COMMUNICATION : AAUDIO_INPUT_PRESET_GENERIC)) }
        context.owner = self
        AAudioStreamBuilder_setDataCallback(builder, _audioDataCallback, Unmanaged.passUnretained(context).toOpaque())
        var opened: OpaquePointer?
        guard AAudioStreamBuilder_openStream(builder, &opened) == aaudio_result_t(AAUDIO_OK), let opened else { return false }
        context.stream = opened
        self.sampleRate = Double(AAudioStream_getSampleRate(opened))
        channels = Int(AAudioStream_getChannelCount(opened))
        return true
    }
    #else
    /// Ten-millisecond periods at the stream's rate (or `periodFrames`), until stopped.
    private func clock() {
        let frames = max(periodFrames ?? Int(sampleRate / 100), 1)
        let buffer = UnsafeMutablePointer<Float>.allocate(capacity: frames * channels)
        defer { buffer.deallocate() }
        var next = DispatchTime.now().uptimeNanoseconds
        let period = UInt64(Double(frames) / sampleRate * 1e9)
        while lock.withLock({ running }) {
            buffer.initialize(repeating: 0, count: frames * channels)
            _ = process(buffer, frames)
            next += period
            let now = DispatchTime.now().uptimeNanoseconds
            if next > now { usleep(useconds_t((next - now) / 1000)) } else { next = now }
        }
    }
    #endif
}

#if os(Android)
private final class _AudioCallbackContext: @unchecked Sendable {
    weak var owner: _AudioStream?
    var stream: OpaquePointer?
}

private let _audioDataCallback: AAudioStream_dataCallback = { _, user, data, frames in
    guard let user, let stream = Unmanaged<_AudioCallbackContext>.fromOpaque(user).takeUnretainedValue().owner else {
        return aaudio_data_callback_result_t(AAUDIO_CALLBACK_RESULT_STOP)
    }
    _ = stream.process(data.assumingMemoryBound(to: Float.self), Int(frames))
    return aaudio_data_callback_result_t(AAUDIO_CALLBACK_RESULT_CONTINUE)
}
#endif

/// Which source channel each output channel plays, on which device: from `channelAssignments` (AVAudioPlayer) or
/// `outputChannels` (AVSpeechSynthesizer), whose channel descriptions come from the session's route.
struct _ChannelRoute: Equatable {
    /// The port's Android device ID, from the descriptions' `owningPortUID`.
    var deviceID: Int32?
    /// For each output channel, the source channel it plays, or nil for silence.
    var sources: [Int?]

    /// Plays source channel `i` on the channel `channels[i]` describes. Nil when there are none or their port isn't
    /// one of Android's devices; channels of other ports than the first's are left out.
    init?(assigning channels: [AVAudioSessionChannelDescription]) {
        guard let first = channels.first else { return nil }
        self.init(channels, port: first.owningPortUID) { index, _ in index }
    }

    /// Plays source channel 0 on every one of `channels`, as speech is replicated to each.
    init?(replicatingTo channels: [AVAudioSessionChannelDescription]) {
        guard let first = channels.first else { return nil }
        self.init(channels, port: first.owningPortUID) { _, _ in 0 }
    }

    private init?(_ channels: [AVAudioSessionChannelDescription], port: String, source: (Int, AVAudioSessionChannelDescription) -> Int) {
        var sources: [Int?] = []
        for (index, channel) in channels.enumerated() where channel.owningPortUID == port {
            let output = channel.channelNumber - 1
            guard (0..<8).contains(output) else { continue }
            if sources.count <= output { sources += Array(repeating: nil, count: output + 1 - sources.count) }
            sources[output] = source(index, channel)
        }
        guard !sources.isEmpty else { return nil }
        deviceID = Int32(port)
        self.sources = sources
    }
}

/// Peak and average power in decibels over the last buffer, for the players' and recorder's meters.
struct _Meters {
    private(set) var average: [Float] = []
    private(set) var peak: [Float] = []

    mutating func update(_ data: UnsafePointer<Float>, frames: Int, channels: Int) {
        if average.count != channels {
            average = Array(repeating: -160, count: channels)
            peak = Array(repeating: -160, count: channels)
        }
        guard frames > 0 else { return }
        for c in 0..<channels {
            var sum: Float = 0, top: Float = 0
            for f in 0..<frames {
                let v = abs(data[f * channels + c])
                sum += v * v
                top = max(top, v)
            }
            let rms = (sum / Float(frames)).squareRoot()
            average[c] = Self.decibels(rms)
            peak[c] = Self.decibels(top)
        }
    }

    static func decibels(_ v: Float) -> Float { v > 0 ? max(20 * log10(v), -160) : -160 }

    func average(_ c: Int) -> Float { c < average.count ? average[c] : -160 }
    func peak(_ c: Int) -> Float { c < peak.count ? peak[c] : -160 }
}

import Foundation
import CoreMedia

/// Hands the microphone's audio to a delegate as it's captured, while the session runs: linear PCM, 16-bit signed
/// integers, mono, at the microphone's rate (Android's usual 48 kHz), in buffers of about 10 milliseconds, as iOS
/// delivers it. The audio comes from an AAudio input stream, so the app needs the `RECORD_AUDIO` permission; the
/// timestamps are on the system's uptime clock, the session's synchronization clock.
open class AVCaptureAudioDataOutput: AVCaptureOutput, @unchecked Sendable {
    private let _lock = NSLock()
    private weak var _delegate: (any AVCaptureAudioDataOutputSampleBufferDelegate)?
    private var _queue: DispatchQueue?
    private var _stream: _AudioStream?
    private var _format: CMFormatDescription?
    private var _framesDelivered: Int64 = 0
    private var _startTime: Double = 0
    /// Captured samples not handed over yet: the input calls back once per burst (a millisecond on some phones), and
    /// they're handed over in buffers of ten milliseconds.
    private var _pending: [Int16] = []
    /// The frame, counted from the start, of the first pending sample.
    private var _pendingStart: Int64 = 0
    /// Off Android, the frames per callback of the stand-in microphone; nil for ten milliseconds' worth.
    var _devicePeriodFrames: Int?

    public override init() { super.init() }

    override var _acceptedMediaTypes: [AVMediaType] { [.audio] }

    open var sampleBufferDelegate: (any AVCaptureAudioDataOutputSampleBufferDelegate)? { _lock.withLock { _delegate } }
    open var sampleBufferCallbackQueue: DispatchQueue? { _lock.withLock { _queue } }

    /// The delegate gets the buffers on the queue (which must be serial); nil for both stops delivery.
    open func setSampleBufferDelegate(_ sampleBufferDelegate: (any AVCaptureAudioDataOutputSampleBufferDelegate)?,
                                      queue sampleBufferCallbackQueue: DispatchQueue?) {
        _lock.withLock {
            _delegate = sampleBufferDelegate
            _queue = sampleBufferDelegate == nil ? nil : sampleBufferCallbackQueue
        }
    }

    /// AAC at the microphone's rate and channel count for MPEG-4 and QuickTime files; linear PCM for WAVE and AIFF.
    open func recommendedAudioSettingsForAssetWriter(writingTo outputFileType: AVFileType) -> [String: Any]? {
        let rate = _lock.withLock { _stream?.sampleRate } ?? _AudioStream.defaultSampleRate
        switch outputFileType {
        case .mp4, .mov, .m4a, .m4v, .mobile3GPP:
            return [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: rate, AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 64000]
        case .wav, .aiff, .aifc, .caf:
            return [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: rate, AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 16,
                    AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: outputFileType == .aiff || outputFileType == .aifc, AVLinearPCMIsNonInterleaved: false]
        default:
            return nil
        }
    }

    /// Whether the session has the microphone and connects it here.
    private var _hasMicrophone: Bool {
        connections.contains { c in c.isEnabled && c.inputPorts.contains { p in p.mediaType == .audio && p.isEnabled } }
    }

    override func _sessionDidStart() {
        guard _lock.withLock({ _stream == nil }), _hasMicrophone else { return }
        let stream = _AudioStream(input: true, sampleRate: nil, channels: 1, periodFrames: _devicePeriodFrames) { [weak self] data, frames in
            self?._captured(data, frames: frames)
        }
        guard let stream else { return }
        let rate = stream.sampleRate
        let description = AudioStreamBasicDescription(
            mSampleRate: rate, mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked, mBytesPerPacket: 2, mFramesPerPacket: 1,
            mBytesPerFrame: 2, mChannelsPerFrame: 1, mBitsPerChannel: 16, mReserved: 0)
        let format = try? CMFormatDescription(audioStreamBasicDescription: description, layoutSize: 0, layout: nil, magicCookie: nil)
        _lock.withLock {
            _stream = stream
            _format = format
            _framesDelivered = 0
            _pending = []
            _pendingStart = 0
            _startTime = ProcessInfo.processInfo.systemUptime
        }
        stream.start()
    }

    override func _sessionDidStop() {
        let stream = _lock.withLock { () -> _AudioStream? in
            defer { _stream = nil }
            return _stream
        }
        stream?.stop()
        for c in connections { for channel in c.audioChannels { channel._reset() } }
    }

    /// The stream's thread: meters the audio, and hands it to the delegate in ten-millisecond buffers.
    private func _captured(_ data: UnsafeMutablePointer<Float>, frames: Int) {
        guard frames > 0 else { return }
        var meters = _Meters()
        meters.update(data, frames: frames, channels: 1)
        let connection = connections.first
        connection?.audioChannels.first?._update(average: meters.average(0), peak: meters.peak(0))
        var samples = [Int16](repeating: 0, count: frames)
        for i in 0..<frames { samples[i] = Int16(max(-1, min(1, data[i])) * 32767) }
        let (delegate, queue, format, start, rate, ready) = _lock.withLock { () -> (
            (any AVCaptureAudioDataOutputSampleBufferDelegate)?, DispatchQueue?, CMFormatDescription?, Double, Double,
            [(first: Int64, samples: ArraySlice<Int16>)]) in
            let rate = _stream?.sampleRate ?? _AudioStream.defaultSampleRate
            _framesDelivered += Int64(frames)
            _pending += samples
            let size = max(Int(rate / 100), 1)
            var ready: [(first: Int64, samples: ArraySlice<Int16>)] = []
            var used = 0
            while _pending.count - used >= size {
                ready.append((_pendingStart, _pending[used..<(used + size)]))
                used += size
                _pendingStart += Int64(size)
            }
            if used > 0 { _pending.removeFirst(used) }
            return (_delegate, _queue, _format, _startTime, rate, ready)
        }
        guard let delegate, let queue, let format, let connection else { return }
        nonisolated(unsafe) let unsafeDelegate = delegate
        for chunk in ready {
            let pts = CMTime(seconds: start + Double(chunk.first) / rate, preferredTimescale: CMTimeScale(rate))
            guard let block = try? CMBlockBuffer(length: chunk.samples.count * 2) else { return }
            _ = try? chunk.samples.withUnsafeBytes { try block.replaceDataBytes(with: $0) }
            guard let buffer = try? CMSampleBuffer(dataBuffer: block, formatDescription: format, numSamples: chunk.samples.count,
                                                   presentationTimeStamp: pts, packetDescriptions: []) else { return }
            queue.async { [weak self] in
                guard let self else { return }
                unsafeDelegate.captureOutput(self, didOutput: buffer, from: connection)
            }
        }
    }
}

// Converts linear PCM between sample formats, layouts, channel counts and sample rates, in Swift: channels are
// mapped (or downmixed), samples converted through Float (with TPDF dither into integers when asked), and rates
// changed by a windowed-sinc resampler. Encoding and decoding compressed formats (AAC and others) isn't done here,
// so a converter to or from one can't be made.
import Foundation
import CoreMedia

public enum AVAudioConverterPrimeMethod: Int, @unchecked Sendable {
    case pre = 0
    case normal = 1
    case none = 2
}

public struct AVAudioConverterPrimeInfo: Sendable {
    public var leadingFrames: AVAudioFrameCount
    public var trailingFrames: AVAudioFrameCount
    public init() {
        leadingFrames = 0
        trailingFrames = 0
    }
    public init(leadingFrames: AVAudioFrameCount, trailingFrames: AVAudioFrameCount) {
        self.leadingFrames = leadingFrames
        self.trailingFrames = trailingFrames
    }
}

public enum AVAudioConverterInputStatus: Int, @unchecked Sendable {
    case haveData = 0
    case noDataNow = 1
    case endOfStream = 2
}

public enum AVAudioConverterOutputStatus: Int, @unchecked Sendable {
    case haveData = 0
    case inputRanDry = 1
    case endOfStream = 2
    case error = 3
}

public typealias AVAudioConverterInputBlock = (AVAudioPacketCount, UnsafeMutablePointer<AVAudioConverterInputStatus>) -> AVAudioBuffer?

open class AVAudioConverter: NSObject, @unchecked Sendable {
    private let _from: AVAudioFormat
    private let _to: AVAudioFormat
    private let _lock = NSLock()
    /// Mapped input not yet resampled, one array per output channel.
    private var _pending: [[Float]]
    /// Where the next output frame falls in `_pending`, in input frames.
    private var _position: Double = 0
    /// Where the stream ended in `_pending`, once the block said so.
    private var _end: Double?

    /// Which input channel feeds each output channel (-1 for silence); empty for the default mapping.
    open var channelMap: [NSNumber] = []
    /// Mixes all input channels into fewer output channels instead of dropping the extra ones.
    open var downmix: Bool = false
    /// Adds triangular dither when converting to integer samples.
    open var dither: Bool = false
    /// From `AVAudioQuality`'s values (0 min through 127 max): the resampler's length.
    open var sampleRateConverterQuality: Int = AVAudioQuality.high.rawValue
    open var sampleRateConverterAlgorithm: String? = AVSampleRateConverterAlgorithm_Normal
    open var primeMethod: AVAudioConverterPrimeMethod = .normal
    open var primeInfo = AVAudioConverterPrimeInfo()
    /// Used by codecs only; linear PCM has none.
    open var magicCookie: Data?
    open var bitRate: Int = 0
    open var bitRateStrategy: String?

    public init?(from fromFormat: AVAudioFormat, to toFormat: AVAudioFormat) {
        guard Self._isPCM(fromFormat), Self._isPCM(toFormat), fromFormat.sampleRate > 0, toFormat.sampleRate > 0 else { return nil }
        _from = fromFormat
        _to = toFormat
        _pending = Array(repeating: [], count: Int(toFormat.channelCount))
        super.init()
    }

    public convenience init?(fromFormat: AVAudioFormat, toFormat: AVAudioFormat) { self.init(from: fromFormat, to: toFormat) }

    private static func _isPCM(_ f: AVAudioFormat) -> Bool {
        f.streamDescription.pointee.mFormatID == kAudioFormatLinearPCM && f.commonFormat != .otherFormat && f.channelCount > 0
    }

    open var inputFormat: AVAudioFormat { _from }
    open var outputFormat: AVAudioFormat { _to }

    /// The output's bytes per packet (a frame of linear PCM).
    open var maximumOutputPacketSize: Int { Int(_to.streamDescription.pointee.mBytesPerPacket) }
    /// Only encoders have bit rates and sample rates to offer: nil.
    open var availableEncodeBitRates: [NSNumber]? { nil }
    open var applicableEncodeBitRates: [NSNumber]? { nil }
    open var availableEncodeSampleRates: [NSNumber]? { nil }
    open var applicableEncodeSampleRates: [NSNumber]? { nil }
    open var availableEncodeChannelLayoutTags: [NSNumber]? { nil }

    /// Forgets buffered input, for converting a new stream.
    open func reset() {
        _lock.withLock {
            _pending = Array(repeating: [], count: Int(_to.channelCount))
            _position = 0
            _end = nil
        }
    }

    private var _sameRate: Bool { abs(_from.sampleRate - _to.sampleRate) < 1e-9 }

    /// Converts between formats of the same sample rate, frame for frame.
    open func convert(to outputBuffer: AVAudioPCMBuffer, from inputBuffer: AVAudioPCMBuffer) throws {
        guard _sameRate else {
            throw NSError(domain: NSOSStatusErrorDomain, code: -50,
                          userInfo: [NSLocalizedDescriptionKey: "Use convert(to:error:withInputFrom:) to change the sample rate"])
        }
        let frames = Int(min(inputBuffer.frameLength, outputBuffer.frameCapacity))
        let mapped = _map(inputBuffer, frames: frames)
        _write(mapped, from: 0, count: frames, into: outputBuffer)
        outputBuffer.frameLength = AVAudioFrameCount(frames)
    }

    /// Converts what the block supplies (asked for in input frames) until the output buffer is full, the block has
    /// nothing now, or the stream ended.
    open func convert(to outputBuffer: AVAudioBuffer, error outError: AutoreleasingUnsafeMutablePointer<NSError?>?,
                      withInputFrom inputBlock: AVAudioConverterInputBlock) -> AVAudioConverterOutputStatus {
        guard let out = outputBuffer as? AVAudioPCMBuffer else {
            outError?.pointee = NSError(domain: NSOSStatusErrorDomain, code: -50,
                                        userInfo: [NSLocalizedDescriptionKey: "The output must be a PCM buffer"])
            return .error
        }
        _lock.lock()
        defer { _lock.unlock() }
        let capacity = Int(out.frameCapacity)
        let ratio = _from.sampleRate / _to.sampleRate
        let same = _sameRate
        let taps = same ? 0 : _taps
        var produced = 0
        out.frameLength = 0
        while produced < capacity {
            let available = _pending.first?.count ?? 0
            // The output frames the buffered input allows: each needs `taps` frames after its position, and none
            // falls after the stream's end.
            var n = 0
            while produced + n < capacity {
                let p = _position + Double(n) * ratio
                if let end = _end, p >= end { break }
                if Int(p.rounded(.down)) + taps >= available { break }
                n += 1
            }
            if n > 0 {
                let chunk = _pending.map { same ? Array($0[Int(_position)..<(Int(_position) + n)])
                                                : _resample($0, start: _position, count: n, ratio: ratio, taps: taps) }
                _write(chunk, from: 0, count: n, into: out, at: produced)
                produced += n
                _position += Double(n) * ratio
                // Drop consumed input, keeping the filter's history.
                let drop = max(0, Int(_position.rounded(.down)) - taps)
                if drop > 0 {
                    for c in 0..<_pending.count { _pending[c].removeFirst(min(drop, _pending[c].count)) }
                    _position -= Double(drop)
                    _end = _end.map { $0 - Double(drop) }
                }
                continue
            }
            if _end != nil { break }
            var status = AVAudioConverterInputStatus.haveData
            let want = Int((Double(capacity - produced) * ratio).rounded(.up)) + taps + 1
            let supplied = inputBlock(AVAudioPacketCount(max(want, 1)), &status)
            if status == .haveData, let pcm = supplied as? AVAudioPCMBuffer, pcm.frameLength > 0 {
                let mapped = _map(pcm, frames: Int(pcm.frameLength))
                for c in 0..<_pending.count { _pending[c] += mapped[c] }
            } else if status == .endOfStream {
                _end = Double(_pending.first?.count ?? 0)
                // Silence after the end lets the filter reach the last frames.
                for c in 0..<_pending.count { _pending[c] += Array(repeating: 0, count: taps + 1) }
            } else {
                break
            }
        }
        out.frameLength = AVAudioFrameCount(produced)
        if produced > 0 { return .haveData }
        return _end != nil ? .endOfStream : .inputRanDry
    }

    /// The resampler's half-length in input frames, from the quality.
    private var _taps: Int {
        switch sampleRateConverterQuality {
        case ..<32: return 4
        case ..<64: return 8
        case ..<96: return 16
        default: return 24
        }
    }

    /// `count` output frames from `x`, the first at input position `start`: a Blackman-windowed sinc, low-passed
    /// at the lower of the two rates.
    private func _resample(_ x: [Float], start: Double, count: Int, ratio: Double, taps: Int) -> [Float] {
        var y = [Float](repeating: 0, count: count)
        let cutoff = min(1, 1 / ratio)
        let n = x.count
        for i in 0..<count {
            let p = start + Double(i) * ratio
            let center = Int(p.rounded(.down))
            var sum = 0.0, weight = 0.0
            for k in (center - taps + 1)...(center + taps) {
                let t = p - Double(k)
                let w = Self._window(t / Double(taps)) * Self._sinc(t * cutoff) * cutoff
                weight += w
                if k >= 0, k < n { sum += Double(x[k]) * w }
            }
            y[i] = Float(weight != 0 ? sum / weight : 0)
        }
        return y
    }

    private static func _sinc(_ x: Double) -> Double { abs(x) < 1e-9 ? 1 : sin(Double.pi * x) / (Double.pi * x) }

    /// Blackman over -1...1.
    private static func _window(_ x: Double) -> Double {
        guard abs(x) < 1 else { return 0 }
        let u = (x + 1) / 2
        return 0.42 - 0.5 * cos(2 * Double.pi * u) + 0.08 * cos(4 * Double.pi * u)
    }

    /// The input's frames as Float, one array per output channel.
    private func _map(_ input: AVAudioPCMBuffer, frames: Int) -> [[Float]] {
        let ic = Int(input.format.channelCount), oc = Int(_to.channelCount)
        func read(_ c: Int) -> [Float] {
            let (p, step) = _PCM.channel(input, c)
            let f = input.format.commonFormat
            return (0..<frames).map { _PCM.read(p + $0 * step, f) }
        }
        let channels = (0..<ic).map(read)
        if !channelMap.isEmpty {
            return (0..<oc).map { c in
                let source = c < channelMap.count ? channelMap[c].intValue : -1
                return source >= 0 && source < ic ? channels[source] : Array(repeating: 0, count: frames)
            }
        }
        if ic == oc { return channels }
        if ic == 1 { return Array(repeating: channels[0], count: oc) }
        if downmix {
            // Average every input channel into each output channel (stereo pairs stay apart for stereo output).
            if oc == 2 {
                let left = (0..<frames).map { f in stride(from: 0, to: ic, by: 2).map { channels[$0][f] }.reduce(0, +) / Float((ic + 1) / 2) }
                let right = (0..<frames).map { f in stride(from: 1, to: ic, by: 2).map { channels[$0][f] }.reduce(0, +) / Float(max(ic / 2, 1)) }
                return [left, right]
            }
            let mix = (0..<frames).map { f in channels.map { $0[f] }.reduce(0, +) / Float(ic) }
            return Array(repeating: mix, count: oc)
        }
        return (0..<oc).map { c in c < ic ? channels[c] : Array(repeating: 0, count: frames) }
    }

    /// Writes per-channel Float frames into the output in its format.
    private func _write(_ data: [[Float]], from: Int, count: Int, into out: AVAudioPCMBuffer, at offset: Int = 0) {
        let f = out.format.commonFormat
        let integer = f == .pcmFormatInt16 || f == .pcmFormatInt32
        let lsb: Float = f == .pcmFormatInt16 ? 1 / 32768 : 1 / 2_147_483_648
        for c in 0..<min(Int(out.format.channelCount), data.count) {
            let (p, step) = _PCM.channel(out, c)
            for i in 0..<count {
                var v = data[c][from + i]
                if dither && integer { v += (Float.random(in: -0.5...0.5) + Float.random(in: -0.5...0.5)) * lsb }
                _PCM.write(v, p + (offset + i) * step, f)
            }
        }
    }
}

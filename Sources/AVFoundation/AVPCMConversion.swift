import Foundation
import CoreMedia

// Linear PCM in any of Core Audio's packed layouts (integer or float, either byte order, interleaved or not) to and
// from float samples, with channel and sample rate conversion: what AVAssetReader's and AVAssetWriter's audio
// settings ask for.

enum _PCMCodec {
    /// The linear PCM format the settings ask for; unset values come from `source`.
    static func format(settings: [String: Any], source: AudioStreamBasicDescription?) -> AudioStreamBasicDescription {
        let rate = AVAudioFormat.number(settings[AVSampleRateKey]) ?? source.map { $0.mSampleRate } ?? 44100
        let channels = AVAudioFormat.number(settings[AVNumberOfChannelsKey]).map { UInt32($0) } ?? source.map { max($0.mChannelsPerFrame, 1) } ?? 2
        let isFloat = AVAudioFormat.flag(settings[AVLinearPCMIsFloatKey]) ?? false
        let bits = AVAudioFormat.number(settings[AVLinearPCMBitDepthKey]).map { UInt32($0) } ?? (isFloat ? 32 : 16)
        let bigEndian = AVAudioFormat.flag(settings[AVLinearPCMIsBigEndianKey]) ?? false
        let planar = AVAudioFormat.flag(settings[AVLinearPCMIsNonInterleaved]) ?? false
        return make(rate: rate, channels: channels, bits: bits, float: isFloat, bigEndian: bigEndian, planar: planar)
    }

    static func make(rate: Double, channels: UInt32, bits: UInt32, float: Bool, bigEndian: Bool = false, planar: Bool = false) -> AudioStreamBasicDescription {
        var flags: AudioFormatFlags = kAudioFormatFlagIsPacked
        flags |= float ? kAudioFormatFlagIsFloat : (bits > 8 ? kAudioFormatFlagIsSignedInteger : 0)
        if bigEndian && bits > 8 { flags |= kAudioFormatFlagIsBigEndian }
        if planar { flags |= kAudioFormatFlagIsNonInterleaved }
        let bytes = bits / 8
        let frame = planar ? bytes : bytes * channels
        return AudioStreamBasicDescription(mSampleRate: rate, mFormatID: kAudioFormatLinearPCM, mFormatFlags: flags, mBytesPerPacket: frame,
                                           mFramesPerPacket: 1, mBytesPerFrame: frame, mChannelsPerFrame: channels, mBitsPerChannel: bits, mReserved: 0)
    }

    /// Whether Swift can read and write the layout.
    static func isSupported(_ d: AudioStreamBasicDescription) -> Bool {
        guard d.mFormatID == kAudioFormatLinearPCM, d.mChannelsPerFrame > 0 else { return false }
        if d.mFormatFlags & kAudioFormatFlagIsFloat != 0 { return d.mBitsPerChannel == 32 || d.mBitsPerChannel == 64 }
        return [8, 16, 24, 32].contains(d.mBitsPerChannel)
    }

    /// Bytes of one frame, all channels together.
    static func frameBytes(_ d: AudioStreamBasicDescription) -> Int { Int(d.mBitsPerChannel / 8 * d.mChannelsPerFrame) }

    /// The samples of each channel, from `frames` frames of the layout.
    static func decode(_ data: Data, _ d: AudioStreamBasicDescription, frames: Int) -> [[Float]] {
        let channels = Int(d.mChannelsPerFrame)
        let bytes = Int(d.mBitsPerChannel / 8)
        let float = d.mFormatFlags & kAudioFormatFlagIsFloat != 0
        let big = d.mFormatFlags & kAudioFormatFlagIsBigEndian != 0
        let signed = d.mFormatFlags & kAudioFormatFlagIsSignedInteger != 0 || bytes > 1
        let planar = d.mFormatFlags & kAudioFormatFlagIsNonInterleaved != 0
        var out = [[Float]](repeating: [Float](repeating: 0, count: frames), count: channels)
        data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            guard raw.count >= frames * channels * bytes else { return }
            for c in 0..<channels {
                for f in 0..<frames {
                    let at = planar ? (c * frames + f) * bytes : (f * channels + c) * bytes
                    var v: UInt64 = 0
                    for i in 0..<bytes { v |= UInt64(raw[at + (big ? bytes - 1 - i : i)]) << (8 * UInt64(i)) }
                    let x: Float
                    if float {
                        x = bytes == 4 ? Float(bitPattern: UInt32(truncatingIfNeeded: v)) : Float(Double(bitPattern: v))
                    } else if bytes == 1 && !signed {
                        x = (Float(v) - 128) / 128
                    } else {
                        let shift = 64 - 8 * bytes
                        let s = Int64(bitPattern: v << UInt64(shift)) >> Int64(shift)
                        x = Float(Double(s) / Double(Int64(1) << Int64(8 * bytes - 1)))
                    }
                    out[c][f] = x
                }
            }
        }
        return out
    }

    /// The samples in the layout (channels past the input's repeat its last channel; extra input channels drop).
    static func encode(_ channelsIn: [[Float]], _ d: AudioStreamBasicDescription) -> Data {
        let channels = Int(d.mChannelsPerFrame)
        let frames = channelsIn.first?.count ?? 0
        let bytes = Int(d.mBitsPerChannel / 8)
        let float = d.mFormatFlags & kAudioFormatFlagIsFloat != 0
        let big = d.mFormatFlags & kAudioFormatFlagIsBigEndian != 0
        let unsigned8 = bytes == 1 && d.mFormatFlags & kAudioFormatFlagIsSignedInteger == 0
        let planar = d.mFormatFlags & kAudioFormatFlagIsNonInterleaved != 0
        var out = Data(count: frames * channels * bytes)
        guard !channelsIn.isEmpty else { return out }
        out.withUnsafeMutableBytes { (raw: UnsafeMutableRawBufferPointer) in
            for c in 0..<channels {
                let source = channelsIn[min(c, channelsIn.count - 1)]
                for f in 0..<frames {
                    let x = source[f]
                    var v: UInt64
                    if float {
                        v = bytes == 4 ? UInt64(x.bitPattern) : Double(x).bitPattern
                    } else if unsigned8 {
                        v = UInt64(max(0, min(255, (Double(x) * 128 + 128).rounded())))
                    } else {
                        let scale = Double(Int64(1) << Int64(8 * bytes - 1))
                        let s = Int64(max(-scale, min(scale - 1, (Double(x) * scale).rounded())))
                        v = UInt64(bitPattern: s)
                    }
                    let at = planar ? (c * frames + f) * bytes : (f * channels + c) * bytes
                    for i in 0..<bytes { raw[at + (big ? bytes - 1 - i : i)] = UInt8(truncatingIfNeeded: v >> (8 * UInt64(i))) }
                }
            }
        }
        return out
    }

    /// Mixes or spreads channels: mono to every channel, anything to mono by averaging, others by position.
    static func remap(_ input: [[Float]], to count: Int) -> [[Float]] {
        guard input.count != count, let first = input.first else { return input }
        if count == 1 {
            var mono = [Float](repeating: 0, count: first.count)
            for ch in input { for i in mono.indices { mono[i] += ch[i] } }
            let n = Float(input.count)
            return [mono.map { $0 / n }]
        }
        if input.count == 1 { return [[Float]](repeating: first, count: count) }
        return (0..<count).map { $0 < input.count ? input[$0] : [Float](repeating: 0, count: first.count) }
    }
}

/// Changes the sample rate of a stream of float samples by linear interpolation, keeping its place between calls.
final class _StreamResampler {
    let ratio: Double // output rate ÷ input rate
    private var position: Double = 0 // in input frames, relative to the start of `history`
    private var history: [[Float]] = []

    init(from input: Double, to output: Double) { ratio = output / input }

    var isIdentity: Bool { abs(ratio - 1) < 1e-9 }

    func process(_ input: [[Float]], final: Bool = false) -> [[Float]] {
        guard !isIdentity else { return input }
        if history.isEmpty { history = input.map { _ in [] } }
        for c in history.indices where c < input.count { history[c] += input[c] }
        let available = history.first?.count ?? 0
        let step = 1 / ratio
        var out = history.map { _ in [Float]() }
        while position + (final ? 0 : 1) < Double(available) {
            let i = Int(position)
            let t = Float(position - Double(i))
            for c in history.indices {
                let a = history[c][i], b = i + 1 < available ? history[c][i + 1] : a
                out[c].append(a + (b - a) * t)
            }
            position += step
        }
        let consumed = min(Int(position), available)
        if consumed > 0 {
            for c in history.indices { history[c].removeFirst(consumed) }
            position -= Double(consumed)
        }
        return out
    }
}

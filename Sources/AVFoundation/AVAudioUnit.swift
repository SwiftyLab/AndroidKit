// The engine's built-in audio units, written in Swift: an equalizer, reverb, delay and distortion, and the time
// effects (varispeed and time-pitch). They process in the engine's render cycle like its other nodes; their
// parameters may change while the engine runs. Android has no Audio Unit plug-ins, so units can't be instantiated
// from component descriptions or presets.
import Foundation

/// A node that processes audio.
open class AVAudioUnit: AVAudioNode, @unchecked Sendable {
    override init() { super.init() }

    /// The unit's name.
    open var name: String { "" }
    open var manufacturerName: String { "AndroidKit" }
    open var version: Int { 1 }
}

/// A unit that changes audio without changing its timing: the output has as many frames as the input.
open class AVAudioUnitEffect: AVAudioUnit, @unchecked Sendable {
    /// Passes the audio through unchanged.
    open var bypass: Bool = false

    override init() { super.init() }

    override func _render(bus: Int, into out: AVAudioPCMBuffer, frames: Int, cycle: Int, sampleTime: Int64) {
        if let source = _input(0, frames: frames, cycle: cycle, sampleTime: sampleTime) {
            _AudioUnitMath.copy(source, into: out, frames: frames)
        }
        guard !bypass, frames > 0 else { return }
        _process(out, frames: frames, rate: out.format.sampleRate)
    }

    /// Processes the standard buffer in place.
    func _process(_ buffer: AVAudioPCMBuffer, frames: Int, rate: Double) {}

    open override func reset() {
        super.reset()
        _resetState()
    }

    /// Clears delay lines and filter memory.
    func _resetState() {}
}

/// A unit that changes the audio's timing: it takes more or fewer input frames than it outputs.
open class AVAudioUnitTimeEffect: AVAudioUnit, @unchecked Sendable {
    /// Passes the audio through unchanged, frame for frame.
    open var bypass: Bool = false

    override init() { super.init() }

    override func _render(bus: Int, into out: AVAudioPCMBuffer, frames: Int, cycle: Int, sampleTime: Int64) {
        guard frames > 0 else { return }
        if bypass {
            if let source = _input(0, frames: frames, cycle: cycle, sampleTime: sampleTime) {
                _AudioUnitMath.copy(source, into: out, frames: frames)
            }
            return
        }
        _renderTimed(into: out, frames: frames) { needed in
            needed > 0 ? self._input(0, frames: needed, cycle: cycle, sampleTime: sampleTime) : nil
        }
    }

    /// Fills `frames` frames of `out`, pulling input once through `pull` with the frames it needs.
    func _renderTimed(into out: AVAudioPCMBuffer, frames: Int, pull: (Int) -> AVAudioPCMBuffer?) {}

    open override func reset() {
        super.reset()
        _resetState()
    }

    func _resetState() {}
}

enum _AudioUnitMath {
    /// Copies a standard buffer's frames into another's channels (a mono source fills every channel; extra source
    /// channels are dropped).
    static func copy(_ source: AVAudioPCMBuffer, into out: AVAudioPCMBuffer, frames: Int) {
        let sc = Int(source.format.channelCount), oc = Int(out.format.channelCount)
        let n = min(frames, Int(source.frameLength))
        guard sc > 0, n > 0 else { return }
        for c in 0..<oc {
            let s = _PCM.floats(source, min(c, sc - 1)), d = _PCM.floats(out, c)
            d.update(from: s, count: n)
        }
    }

    static func decibels(_ db: Float) -> Float { powf(10, db / 20) }
}

// MARK: - Equalizer

/// The shape of an equalizer band.
public enum AVAudioUnitEQFilterType: Int, @unchecked Sendable {
    case parametric = 0
    case lowPass = 1
    case highPass = 2
    case resonantLowPass = 3
    case resonantHighPass = 4
    case bandPass = 5
    case bandStop = 6
    case lowShelf = 7
    case highShelf = 8
    case resonantLowShelf = 9
    case resonantHighShelf = 10
}

/// One band of an equalizer: a second-order filter.
open class AVAudioUnitEQFilterParameters: NSObject, @unchecked Sendable {
    open var filterType: AVAudioUnitEQFilterType = .parametric
    /// The center or cutoff frequency in hertz (10 through half the sample rate).
    open var frequency: Float = 1000
    /// The width in octaves (0.05 through 5), for the parametric, band and resonant filters.
    open var bandwidth: Float = 0.5
    /// The boost or cut in decibels (-96 through 24), for the parametric and shelf filters.
    open var gain: Float = 0
    /// Bands start bypassed, as on iOS.
    open var bypass: Bool = true

    override init() { super.init() }

    /// The settings the coefficients were made from.
    fileprivate var _key: [Float] { [Float(filterType.rawValue), frequency, bandwidth, gain] }
}

/// Second-order filter coefficients (normalized, a0 = 1) and one memory per channel.
struct _Biquad {
    var b0: Float = 1, b1: Float = 0, b2: Float = 0, a1: Float = 0, a2: Float = 0
    var z1: [Float] = [], z2: [Float] = []

    /// The Audio EQ Cookbook's filters.
    static func coefficients(_ type: AVAudioUnitEQFilterType, frequency: Float, bandwidth: Float, gain: Float, rate: Double) -> _Biquad {
        let f = Double(min(max(frequency, 10), Float(rate / 2) * 0.999))
        let w0 = 2 * Double.pi * f / rate, cosw = cos(w0), sinw = sin(w0)
        let bw = Double(min(max(bandwidth, 0.05), 5))
        let A = pow(10, Double(gain) / 40)
        let alphaBW = sinw * sinh(log(2) / 2 * bw * w0 / sinw)
        let q = 1 / (2 * sinh(log(2) / 2 * bw))
        var b0 = 1.0, b1 = 0.0, b2 = 0.0, a0 = 1.0, a1 = 0.0, a2 = 0.0
        switch type {
        case .parametric:
            b0 = 1 + alphaBW * A; b1 = -2 * cosw; b2 = 1 - alphaBW * A
            a0 = 1 + alphaBW / A; a1 = -2 * cosw; a2 = 1 - alphaBW / A
        case .lowPass, .resonantLowPass:
            let alpha = sinw / (2 * (type == .lowPass ? 0.7071 : q))
            b0 = (1 - cosw) / 2; b1 = 1 - cosw; b2 = (1 - cosw) / 2
            a0 = 1 + alpha; a1 = -2 * cosw; a2 = 1 - alpha
        case .highPass, .resonantHighPass:
            let alpha = sinw / (2 * (type == .highPass ? 0.7071 : q))
            b0 = (1 + cosw) / 2; b1 = -(1 + cosw); b2 = (1 + cosw) / 2
            a0 = 1 + alpha; a1 = -2 * cosw; a2 = 1 - alpha
        case .bandPass:
            b0 = alphaBW; b1 = 0; b2 = -alphaBW
            a0 = 1 + alphaBW; a1 = -2 * cosw; a2 = 1 - alphaBW
        case .bandStop:
            b0 = 1; b1 = -2 * cosw; b2 = 1
            a0 = 1 + alphaBW; a1 = -2 * cosw; a2 = 1 - alphaBW
        case .lowShelf, .resonantLowShelf, .highShelf, .resonantHighShelf:
            let alpha = type == .lowShelf || type == .highShelf ? sinw / 2 * sqrt(2.0) : sinw / (2 * q)
            let s = 2 * sqrt(A) * alpha
            if type == .lowShelf || type == .resonantLowShelf {
                b0 = A * ((A + 1) - (A - 1) * cosw + s); b1 = 2 * A * ((A - 1) - (A + 1) * cosw); b2 = A * ((A + 1) - (A - 1) * cosw - s)
                a0 = (A + 1) + (A - 1) * cosw + s; a1 = -2 * ((A - 1) + (A + 1) * cosw); a2 = (A + 1) + (A - 1) * cosw - s
            } else {
                b0 = A * ((A + 1) + (A - 1) * cosw + s); b1 = -2 * A * ((A - 1) + (A + 1) * cosw); b2 = A * ((A + 1) + (A - 1) * cosw - s)
                a0 = (A + 1) - (A - 1) * cosw + s; a1 = 2 * ((A - 1) - (A + 1) * cosw); a2 = (A + 1) - (A - 1) * cosw - s
            }
        }
        return _Biquad(b0: Float(b0 / a0), b1: Float(b1 / a0), b2: Float(b2 / a0), a1: Float(a1 / a0), a2: Float(a2 / a0))
    }

    /// Filters channel `c` in place (transposed direct form II).
    mutating func run(_ d: UnsafeMutablePointer<Float>, frames: Int, channel c: Int) {
        if z1.count <= c {
            z1 += Array(repeating: 0, count: c + 1 - z1.count)
            z2 += Array(repeating: 0, count: c + 1 - z2.count)
        }
        var s1 = z1[c], s2 = z2[c]
        for i in 0..<frames {
            let x = d[i]
            let y = b0 * x + s1
            s1 = b1 * x - a1 * y + s2
            s2 = b2 * x - a2 * y
            d[i] = y
        }
        // Flush denormals and blown-up states.
        z1[c] = s1.isFinite && abs(s1) > 1e-20 ? s1 : 0
        z2[c] = s2.isFinite && abs(s2) > 1e-20 ? s2 : 0
    }
}

/// A multi-band equalizer: each band a second-order filter, then a global gain.
open class AVAudioUnitEQ: AVAudioUnitEffect, @unchecked Sendable {
    private let _bands: [AVAudioUnitEQFilterParameters]
    private var _filters: [(key: [Float], rate: Double, filter: _Biquad)?]

    /// The gain in decibels (-96 through 24) applied after the bands.
    open var globalGain: Float = 0

    /// An equalizer with 16 bands, as on iOS.
    public override convenience init() { self.init(numberOfBands: 16) }

    public init(numberOfBands: Int) {
        let count = max(numberOfBands, 0)
        _bands = (0..<count).map { i in
            let band = AVAudioUnitEQFilterParameters()
            band.frequency = Self._startingFrequency(band: i, of: count)
            return band
        }
        _filters = Array(repeating: nil, count: count)
        super.init()
    }

    /// The frequency a band starts at, as iOS spaces them: from 40 Hz up by a factor of 250^(1/15), the 16th band at
    /// 10 kHz; with more than 16 bands, those from the 9th on are spread over the same range by the band count.
    static func _startingFrequency(band i: Int, of count: Int) -> Float {
        let steps = count <= 16 || i < 8 ? 15.0 : Double(count - 1)
        return Float(40 * pow(250, Double(i) / steps))
    }

    open var bands: [AVAudioUnitEQFilterParameters] { _bands }
    open override var name: String { "Equalizer" }

    override func _process(_ buffer: AVAudioPCMBuffer, frames: Int, rate: Double) {
        let channels = Int(buffer.format.channelCount)
        for (i, band) in _bands.enumerated() where !band.bypass {
            let key = band._key
            var entry = _filters[i]
            if entry == nil || entry!.key != key || entry!.rate != rate {
                var made = _Biquad.coefficients(band.filterType, frequency: band.frequency, bandwidth: band.bandwidth, gain: band.gain, rate: rate)
                if let old = entry?.filter { made.z1 = old.z1; made.z2 = old.z2 }
                entry = (key, rate, made)
            }
            for c in 0..<channels { entry!.filter.run(_PCM.floats(buffer, c), frames: frames, channel: c) }
            _filters[i] = entry
        }
        let g = _AudioUnitMath.decibels(min(max(globalGain, -96), 24))
        if g != 1 {
            for c in 0..<channels {
                let d = _PCM.floats(buffer, c)
                for f in 0..<frames { d[f] *= g }
            }
        }
    }

    override func _resetState() { _filters = Array(repeating: nil, count: _bands.count) }
}

// MARK: - Reverb

/// A reverb's room.
public enum AVAudioUnitReverbPreset: Int, @unchecked Sendable {
    case smallRoom = 0
    case mediumRoom = 1
    case largeRoom = 2
    case mediumHall = 3
    case largeHall = 4
    case plate = 5
    case mediumChamber = 6
    case largeChamber = 7
    case cathedral = 8
    case largeRoom2 = 9
    case mediumHall2 = 10
    case mediumHall3 = 11
    case largeHall2 = 12
    case outdoorGeneral = 13

    /// The room's size and how much its walls absorb highs, both 0 through 1.
    var _room: (size: Float, damping: Float) {
        switch self {
        case .smallRoom: return (0.30, 0.60)
        case .mediumRoom: return (0.50, 0.50)
        case .largeRoom: return (0.70, 0.40)
        case .mediumHall: return (0.76, 0.35)
        case .largeHall: return (0.86, 0.30)
        case .plate: return (0.66, 0.12)
        case .mediumChamber: return (0.60, 0.45)
        case .largeChamber: return (0.74, 0.40)
        case .cathedral: return (0.96, 0.20)
        case .largeRoom2: return (0.72, 0.30)
        case .mediumHall2: return (0.78, 0.28)
        case .mediumHall3: return (0.80, 0.24)
        case .largeHall2: return (0.90, 0.25)
        case .outdoorGeneral: return (0.20, 0.80)
        }
    }
}

/// A Schroeder–Moorer reverberator: eight damped comb filters and four all-pass filters per channel.
final class _Reverberator {
    private struct Comb {
        var buffer: [Float]
        var index = 0
        var store: Float = 0
        init(_ n: Int) { buffer = Array(repeating: 0, count: max(n, 1)) }
        mutating func run(_ x: Float, feedback: Float, damp: Float) -> Float {
            let y = buffer[index]
            store = y * (1 - damp) + store * damp
            buffer[index] = x + store * feedback
            index += 1
            if index == buffer.count { index = 0 }
            return y
        }
    }

    private struct AllPass {
        var buffer: [Float]
        var index = 0
        init(_ n: Int) { buffer = Array(repeating: 0, count: max(n, 1)) }
        mutating func run(_ x: Float) -> Float {
            let b = buffer[index]
            buffer[index] = x + b * 0.5
            index += 1
            if index == buffer.count { index = 0 }
            return b - x
        }
    }

    private static let combLengths = [1116, 1188, 1277, 1356, 1422, 1491, 1557, 1617]
    private static let allPassLengths = [556, 441, 341, 225]
    private var combs: [[Comb]] = []
    private var allPasses: [[AllPass]] = []
    private(set) var rate: Double = 0

    func prepare(rate: Double, channels: Int) {
        guard rate != self.rate || combs.count != channels else { return }
        self.rate = rate
        let scale = rate / 44100
        combs = (0..<channels).map { c in Self.combLengths.map { Comb(Int((Double($0 + (c % 2) * 23) * scale).rounded())) } }
        allPasses = (0..<channels).map { c in Self.allPassLengths.map { AllPass(Int((Double($0 + (c % 2) * 23) * scale).rounded())) } }
    }

    func reset() { rate = 0 }

    /// Returns the reverberated sample of channel `c`.
    @inline(__always)
    func run(_ x: Float, channel c: Int, size: Float, damping: Float) -> Float {
        let input = x * 0.015
        let feedback = size * 0.28 + 0.7, damp = damping * 0.4
        var sum: Float = 0
        for i in 0..<combs[c].count { sum += combs[c][i].run(input, feedback: feedback, damp: damp) }
        for i in 0..<allPasses[c].count { sum = allPasses[c][i].run(sum) }
        return sum * 3
    }
}

/// A room reverb picked from presets.
open class AVAudioUnitReverb: AVAudioUnitEffect, @unchecked Sendable {
    private var _preset: AVAudioUnitReverbPreset = .mediumHall
    private let _reverb = _Reverberator()

    /// The share of reverberated sound, 0 (all dry) through 100 (all wet). It starts at 0.5, as iOS's does.
    open var wetDryMix: Float = 0.5

    public override init() { super.init() }

    open override var name: String { "Reverb" }

    open func loadFactoryPreset(_ preset: AVAudioUnitReverbPreset) { _preset = preset }

    override func _process(_ buffer: AVAudioPCMBuffer, frames: Int, rate: Double) {
        let channels = Int(buffer.format.channelCount)
        _reverb.prepare(rate: rate, channels: channels)
        let wet = min(max(wetDryMix, 0), 100) / 100
        let room = _preset._room
        for c in 0..<channels {
            let d = _PCM.floats(buffer, c)
            for i in 0..<frames {
                let x = d[i]
                d[i] = x * (1 - wet) + _reverb.run(x, channel: c, size: room.size, damping: room.damping) * wet
            }
        }
    }

    override func _resetState() { _reverb.reset() }
}

// MARK: - Delay

/// An echo: the audio delayed, fed back through a low-pass filter.
open class AVAudioUnitDelay: AVAudioUnitEffect, @unchecked Sendable {
    /// The delay in seconds, 0 through 2.
    open var delayTime: TimeInterval = 1
    /// How much of the delayed sound is fed back, in percent (-100 through 100).
    open var feedback: Float = 50
    /// The feedback's low-pass cutoff in hertz (10 through half the sample rate).
    open var lowPassCutoff: Float = 15000
    /// The share of delayed sound, 0 (all dry) through 100 (all wet).
    open var wetDryMix: Float = 50

    private var _lines: [[Float]] = []
    private var _filterState: [Float] = []
    private var _write = 0
    private var _unitRate: Double = 0

    public override init() { super.init() }

    open override var name: String { "Delay" }

    override func _process(_ buffer: AVAudioPCMBuffer, frames: Int, rate: Double) {
        let channels = Int(buffer.format.channelCount)
        if _unitRate != rate || _lines.count != channels {
            _unitRate = rate
            _lines = Array(repeating: Array(repeating: 0, count: Int(rate * 2) + 2), count: channels)
            _filterState = Array(repeating: 0, count: channels)
            _write = 0
        }
        let length = _lines.first?.count ?? 1
        let delay = min(max(Double(delayTime), 0), 2) * rate
        let whole = Int(delay), fraction = Float(delay - Double(whole))
        let fb = min(max(feedback, -100), 100) / 100
        let wet = min(max(wetDryMix, 0), 100) / 100
        let cutoff = Double(min(max(lowPassCutoff, 10), Float(rate / 2)))
        let k = Float(1 - exp(-2 * Double.pi * cutoff / rate))
        var start = _write
        for c in 0..<channels {
            let d = _PCM.floats(buffer, c)
            var w = start, lp = _filterState[c]
            _lines[c].withUnsafeMutableBufferPointer { line in
                for i in 0..<frames {
                    var r0 = w - whole, r1 = w - whole - 1
                    if r0 < 0 { r0 += length }
                    if r1 < 0 { r1 += length }
                    let delayed = whole == 0 && fraction == 0 ? d[i] : line[r0] + (line[r1] - line[r0]) * fraction
                    lp += (delayed - lp) * k
                    let x = d[i]
                    line[w] = x + lp * fb
                    d[i] = x * (1 - wet) + delayed * wet
                    w += 1
                    if w == length { w = 0 }
                }
            }
            _filterState[c] = lp.isFinite ? lp : 0
            if c == channels - 1 { start = w }
        }
        _write = start
    }

    override func _resetState() { _unitRate = 0 }
}

// MARK: - Distortion

/// A distortion's character.
public enum AVAudioUnitDistortionPreset: Int, @unchecked Sendable {
    case drumsBitBrush = 0
    case drumsBufferBeats = 1
    case drumsLoFi = 2
    case multiBrokenSpeaker = 3
    case multiCellphoneConcert = 4
    case multiDecimated1 = 5
    case multiDecimated2 = 6
    case multiDecimated3 = 7
    case multiDecimated4 = 8
    case multiDistortedFunk = 9
    case multiDistortedCubed = 10
    case multiDistortedSquared = 11
    case multiEcho1 = 12
    case multiEcho2 = 13
    case multiEchoTight1 = 14
    case multiEchoTight2 = 15
    case multiEverythingIsBroken = 16
    case speechAlienChatter = 17
    case speechCosmicInterference = 18
    case speechGoldenPi = 19
    case speechRadioTower = 20
    case speechWaves = 21

    /// How the preset shapes the sound.
    struct Character {
        /// Extra drive in decibels before the clipper.
        var drive: Float = 0
        /// 0 soft (tanh), 1 cubic, 2 square-law, 3 hard clip.
        var clip = 0
        /// The bit depth kept (0 for all).
        var bits = 0
        /// Keep one sample in this many (1 for all).
        var decimation = 1
        /// A ring modulator's frequency in hertz (0 for none).
        var ring: Float = 0
        /// An echo's delay in seconds and feedback (0 for none).
        var echo: Double = 0
        var echoFeedback: Float = 0
        /// A band-pass for small speakers: low and high cutoffs in hertz (0 for none).
        var low: Float = 0, high: Float = 0
    }

    var _character: Character {
        switch self {
        case .drumsBitBrush: return Character(drive: 6, bits: 6)
        case .drumsBufferBeats: return Character(drive: 3, decimation: 4, echo: 0.12, echoFeedback: 0.5)
        case .drumsLoFi: return Character(drive: 6, bits: 8, decimation: 3, high: 4000)
        case .multiBrokenSpeaker: return Character(drive: 18, clip: 3, low: 400, high: 3000)
        case .multiCellphoneConcert: return Character(drive: 12, clip: 3, low: 500, high: 3400)
        case .multiDecimated1: return Character(decimation: 2)
        case .multiDecimated2: return Character(decimation: 4)
        case .multiDecimated3: return Character(bits: 8, decimation: 6)
        case .multiDecimated4: return Character(bits: 6, decimation: 10)
        case .multiDistortedFunk: return Character(drive: 12, clip: 0, low: 150)
        case .multiDistortedCubed: return Character(drive: 10, clip: 1)
        case .multiDistortedSquared: return Character(drive: 10, clip: 2)
        case .multiEcho1: return Character(echo: 0.25, echoFeedback: 0.5)
        case .multiEcho2: return Character(echo: 0.4, echoFeedback: 0.6)
        case .multiEchoTight1: return Character(echo: 0.06, echoFeedback: 0.4)
        case .multiEchoTight2: return Character(echo: 0.09, echoFeedback: 0.55)
        case .multiEverythingIsBroken: return Character(drive: 20, clip: 3, bits: 5, decimation: 6, ring: 50)
        case .speechAlienChatter: return Character(drive: 3, ring: 180)
        case .speechCosmicInterference: return Character(drive: 6, ring: 30, echo: 0.15, echoFeedback: 0.4)
        case .speechGoldenPi: return Character(drive: 4, bits: 7, low: 300, high: 3000)
        case .speechRadioTower: return Character(drive: 10, clip: 3, low: 600, high: 2800)
        case .speechWaves: return Character(ring: 4, echo: 0.03, echoFeedback: 0.3)
        }
    }
}

/// A distortion picked from presets, with a gain before it.
open class AVAudioUnitDistortion: AVAudioUnitEffect, @unchecked Sendable {
    private var _preset: AVAudioUnitDistortionPreset = .drumsBitBrush

    /// The gain in decibels (-80 through 20) before the distortion. The starting values are iOS's.
    open var preGain: Float = -0.9
    /// The share of distorted sound, 0 (all dry) through 100 (all wet).
    open var wetDryMix: Float = 44.6

    private var _hold: [Float] = []
    private var _holdCount = 0
    private var _phase: Double = 0
    private var _echo: [[Float]] = []
    private var _echoIndex = 0
    private var _lowState: [Float] = []
    private var _highState: [Float] = []
    private var _unitRate: Double = 0

    public override init() { super.init() }

    open override var name: String { "Distortion" }

    open func loadFactoryPreset(_ preset: AVAudioUnitDistortionPreset) { _preset = preset }

    override func _process(_ buffer: AVAudioPCMBuffer, frames: Int, rate: Double) {
        let channels = Int(buffer.format.channelCount)
        let ch = _preset._character
        if _unitRate != rate || _hold.count != channels {
            _unitRate = rate
            _hold = Array(repeating: 0, count: channels)
            _lowState = Array(repeating: 0, count: channels)
            _highState = Array(repeating: 0, count: channels)
            _echo = Array(repeating: Array(repeating: 0, count: Int(rate * 0.5) + 1), count: channels)
            _echoIndex = 0
        }
        let gain = _AudioUnitMath.decibels(min(max(preGain, -80), 20) + ch.drive)
        let wet = min(max(wetDryMix, 0), 100) / 100
        let levels: Float = ch.bits > 0 ? Float(1 << (ch.bits - 1)) : 0
        let echoLength = _echo.first?.count ?? 1
        let echoDelay = min(Int(ch.echo * rate), echoLength - 1)
        let kLow = ch.low > 0 ? Float(1 - exp(-2 * Double.pi * Double(ch.low) / rate)) : 0
        let kHigh = ch.high > 0 ? Float(1 - exp(-2 * Double.pi * Double(ch.high) / rate)) : 0
        let ringStep = 2 * Double.pi * Double(ch.ring) / rate
        let holdStart = _holdCount, phaseStart = _phase, echoStart = _echoIndex
        for c in 0..<channels {
            let d = _PCM.floats(buffer, c)
            var holdCount = holdStart, phase = phaseStart, e = echoStart
            for i in 0..<frames {
                let dry = d[i]
                var x = dry * gain
                switch ch.clip {
                case 1: x = max(-1, min(1, x)); x = 1.5 * x - 0.5 * x * x * x
                case 2: x = max(-1, min(1, x)); x = x * (2 - abs(x))
                case 3: x = max(-1, min(1, x))
                default: x = Float(tanh(Double(x)))
                }
                if ch.decimation > 1 {
                    if holdCount == 0 { _hold[c] = x }
                    x = _hold[c]
                    holdCount = (holdCount + 1) % ch.decimation
                }
                if levels > 0 { x = (x * levels).rounded() / levels }
                if ch.ring > 0 {
                    x *= Float(sin(phase))
                    phase += ringStep
                }
                if kHigh > 0 {
                    _highState[c] += (x - _highState[c]) * kHigh
                    x = _highState[c]
                }
                if kLow > 0 {
                    _lowState[c] += (x - _lowState[c]) * kLow
                    x -= _lowState[c]
                }
                if echoDelay > 0 {
                    var r = e - echoDelay
                    if r < 0 { r += echoLength }
                    let delayed = _echo[c][r]
                    _echo[c][e] = x + delayed * ch.echoFeedback
                    x += delayed
                    e += 1
                    if e == echoLength { e = 0 }
                }
                d[i] = dry * (1 - wet) + x * wet
            }
            if c == channels - 1 {
                _holdCount = holdCount
                _phase = phase.truncatingRemainder(dividingBy: 2 * .pi)
                _echoIndex = e
            }
        }
    }

    override func _resetState() { _unitRate = 0 }
}

// MARK: - Time effects

/// Plays faster or slower, which raises or lowers the pitch with it, as a tape does.
open class AVAudioUnitVarispeed: AVAudioUnitTimeEffect, @unchecked Sendable {
    /// The speed, kept within 0.25 through 4 as the unit's parameter is.
    open var rate: Float = 1 { didSet { if !(0.25...4).contains(rate) { rate = min(max(rate.isNaN ? 1 : rate, 0.25), 4) } } }

    private var _position: Double = 0
    private var _last: [Float] = []

    public override init() { super.init() }

    open override var name: String { "Varispeed" }

    override func _renderTimed(into out: AVAudioPCMBuffer, frames: Int, pull: (Int) -> AVAudioPCMBuffer?) {
        let r = Double(min(max(rate, 0.25), 4))
        // Source frames cover positions position ..< position + frames * r; position counts from the last one.
        let end = _position + Double(frames) * r
        let needed = Int(end.rounded(.down))
        guard let source = pull(needed) else { return }
        let channels = Int(out.format.channelCount), sc = Int(source.format.channelCount), n = Int(source.frameLength)
        guard sc > 0 else { return }
        if _last.count != channels { _last = Array(repeating: 0, count: channels) }
        for c in 0..<channels {
            let s = _PCM.floats(source, min(c, sc - 1)), d = _PCM.floats(out, c)
            for i in 0..<frames {
                let x = _position + Double(i) * r
                let i0 = Int(x.rounded(.down)), t = Float(x - x.rounded(.down))
                // Index 0 is the last frame of the previous call, so source frame k is at index k + 1.
                let a = i0 == 0 ? _last[c] : (i0 - 1 < n ? s[i0 - 1] : (n > 0 ? s[n - 1] : 0))
                let b = i0 < n ? s[i0] : (n > 0 ? s[n - 1] : a)
                d[i] = a + (b - a) * t
            }
            if n > 0 { _last[c] = s[n - 1] }
        }
        _position = end - Double(needed)
    }

    override func _resetState() {
        _position = 0
        _last = []
    }
}

/// Changes speed and pitch independently: windowed grains of the audio, read faster or slower for the pitch, are
/// overlapped at half a grain, each placed where it lines up best with the one before (waveform-similarity
/// overlap-add), so tones stay continuous.
open class AVAudioUnitTimePitch: AVAudioUnitTimeEffect, @unchecked Sendable {
    /// The speed, 1/32 through 32, without changing the pitch.
    open var rate: Float = 1
    /// The pitch shift in cents, -2400 through 2400.
    open var pitch: Float = 0
    /// How many grains overlap on iOS, 3 through 32. Kept: grains here always overlap by half.
    open var overlap: Float = 8

    private var _input: [[Float]] = []
    private var _accumulator: [[Float]] = []
    private var _ready: [[Float]] = []
    /// Where the next grain should start in `_input`, following the speed.
    private var _analysis: Double = 0
    /// Where the last grain started in `_input`, nil before the first.
    private var _previous: Double?
    private var _unitRate: Double = 0

    public override init() { super.init() }

    open override var name: String { "TimePitch" }

    override func _renderTimed(into out: AVAudioPCMBuffer, frames: Int, pull: (Int) -> AVAudioPCMBuffer?) {
        let channels = Int(out.format.channelCount)
        let sampleRate = out.format.sampleRate
        if _unitRate != sampleRate || _input.count != channels { _setUp(channels: channels, rate: sampleRate) }
        let speed = Double(min(max(rate, 1.0 / 32), 32))
        let shift = pow(2, Double(min(max(pitch, -2400), 2400)) / 1200)
        let grain = _accumulator.first?.count ?? 2
        let hop = grain / 2
        let tolerance = grain / 4
        let window = _AudioUnitMath.hann(grain)
        // Pull once: enough input for the grains this call makes.
        let have = _ready.first?.count ?? 0
        let hops = max(0, (frames - have + hop - 1) / hop)
        let reach = hops == 0 ? 0
            : Int((_analysis + Double(hops - 1) * Double(hop) * speed + Double(tolerance) + Double(grain) * shift).rounded(.up)) + 2
        let needed = max(0, reach - (_input.first?.count ?? 0))
        if let source = needed > 0 ? pull(needed) : nil {
            let sc = Int(source.format.channelCount), n = min(Int(source.frameLength), needed)
            for c in 0..<channels where sc > 0 {
                _input[c] += UnsafeBufferPointer(start: _PCM.floats(source, min(c, sc - 1)), count: n)
            }
        }
        for _ in 0..<hops {
            let start = _bestStart(nominal: _analysis, hop: hop, tolerance: tolerance, shift: shift)
            for c in 0..<channels {
                let input = _input[c]
                for i in 0..<grain {
                    let x = start + Double(i) * shift
                    let i0 = Int(x), t = Float(x - Double(i0))
                    let a = i0 < input.count ? input[i0] : 0, b = i0 + 1 < input.count ? input[i0 + 1] : a
                    _accumulator[c][i] += (a + (b - a) * t) * window[i]
                }
                _ready[c] += _accumulator[c][0..<hop]
                _accumulator[c].removeFirst(hop)
                _accumulator[c] += Array(repeating: 0, count: hop)
            }
            _previous = start
            _analysis += Double(hop) * speed
        }
        // Drop input that neither the next grain's search nor the last grain's continuation reaches.
        let keep = min(_analysis - Double(tolerance), _previous ?? _analysis)
        let consumed = max(0, Int(keep.rounded(.down)))
        if consumed > 0 {
            for c in 0..<channels { _input[c].removeFirst(min(consumed, _input[c].count)) }
            _analysis -= Double(consumed)
            _previous = _previous.map { $0 - Double(consumed) }
        }
        for c in 0..<channels {
            let d = _PCM.floats(out, c)
            let n = min(frames, _ready[c].count)
            for i in 0..<n { d[i] = _ready[c][i] }
            for i in n..<frames { d[i] = 0 }
            _ready[c].removeFirst(n)
        }
    }

    /// The start near `nominal` whose audio best matches how the previous grain would have gone on.
    private func _bestStart(nominal: Double, hop: Int, tolerance: Int, shift: Double) -> Double {
        guard let previous = _previous, let input = _input.first else { return nominal }
        let natural = previous + Double(hop) * shift
        func sample(_ x: Double) -> Float {
            let i = Int(x)
            return i >= 0 && i < input.count ? input[i] : 0
        }
        var best = nominal, bestScore = -Float.infinity
        let step = 4
        var delta = -tolerance
        while delta <= tolerance {
            let candidate = nominal + Double(delta)
            if candidate >= 0 {
                var score: Float = 0
                var j = 0
                while j < hop {
                    score += sample(candidate + Double(j) * shift) * sample(natural + Double(j) * shift)
                    j += step
                }
                if score > bestScore {
                    bestScore = score
                    best = candidate
                }
            }
            delta += 2
        }
        return best
    }

    private func _setUp(channels: Int, rate: Double) {
        _unitRate = rate
        // About 46 ms grains.
        var grain = 2
        while Double(grain) < rate * 0.046 { grain <<= 1 }
        _input = Array(repeating: [], count: channels)
        _accumulator = Array(repeating: Array(repeating: 0, count: grain), count: channels)
        _ready = Array(repeating: [], count: channels)
        _analysis = 0
        _previous = nil
    }

    override func _resetState() { _unitRate = 0 }
}

extension _AudioUnitMath {
    nonisolated(unsafe) private static var hannCache: [Int: [Float]] = [:]
    private static let hannLock = NSLock()

    static func hann(_ n: Int) -> [Float] {
        hannLock.withLock {
            if let w = hannCache[n] { return w }
            let w = (0..<n).map { Float(0.5 - 0.5 * cos(2 * Double.pi * Double($0) / Double(n))) }
            hannCache[n] = w
            return w
        }
    }
}

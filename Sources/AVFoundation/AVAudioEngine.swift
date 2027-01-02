// AVFAudio's audio engine: a graph of nodes rendered in Swift, pulled a buffer at a time from the output node by the
// output device (AVAudioDevice.swift) or, in manual rendering mode, by the app. Nodes work in Float32 with a buffer
// per channel; a mixer input whose source runs at another rate is resampled (linear interpolation), mono sources are
// spread to both channels with their pan, and taps get copies of a bus's audio on a background queue. The input
// node records from the microphone. The 3D mixing properties are kept but not rendered: sources mix in stereo.
import Foundation
#if canImport(Android)
import Android
#endif
import CoreMedia

// MARK: - Mixing

public struct AVAudio3DPoint: Sendable {
    public var x: Float
    public var y: Float
    public var z: Float
    public init() { self.init(x: 0, y: 0, z: 0) }
    public init(x: Float, y: Float, z: Float) {
        self.x = x
        self.y = y
        self.z = z
    }
}

public typealias AVAudio3DVector = AVAudio3DPoint

public struct AVAudio3DVectorOrientation: Sendable {
    public var forward: AVAudio3DVector
    public var up: AVAudio3DVector
    public init() { self.init(forward: AVAudio3DVector(x: 0, y: 0, z: -1), up: AVAudio3DVector(x: 0, y: 1, z: 0)) }
    public init(forward: AVAudio3DVector, up: AVAudio3DVector) {
        self.forward = forward
        self.up = up
    }
}

public struct AVAudio3DAngularOrientation: Sendable {
    public var yaw: Float
    public var pitch: Float
    public var roll: Float
    public init() { self.init(yaw: 0, pitch: 0, roll: 0) }
    public init(yaw: Float, pitch: Float, roll: Float) {
        self.yaw = yaw
        self.pitch = pitch
        self.roll = roll
    }
}

public func AVAudioMake3DPoint(_ x: Float, _ y: Float, _ z: Float) -> AVAudio3DPoint { AVAudio3DPoint(x: x, y: y, z: z) }
public func AVAudioMake3DVector(_ x: Float, _ y: Float, _ z: Float) -> AVAudio3DVector { AVAudio3DVector(x: x, y: y, z: z) }
public func AVAudioMake3DVectorOrientation(_ forward: AVAudio3DVector, _ up: AVAudio3DVector) -> AVAudio3DVectorOrientation {
    AVAudio3DVectorOrientation(forward: forward, up: up)
}
public func AVAudioMake3DAngularOrientation(_ yaw: Float, _ pitch: Float, _ roll: Float) -> AVAudio3DAngularOrientation {
    AVAudio3DAngularOrientation(yaw: yaw, pitch: pitch, roll: roll)
}

public enum AVAudio3DMixingRenderingAlgorithm: Int, @unchecked Sendable {
    case equalPowerPanning = 0, sphericalHead = 1, HRTF = 2, soundField = 3, stereoPassThrough = 5, HRTFHQ = 6, auto = 7
}

public enum AVAudio3DMixingSourceMode: Int, @unchecked Sendable {
    case spatializeIfMono = 0, bypass = 1, pointSource = 2, ambienceBed = 3
}

public enum AVAudio3DMixingPointSourceInHeadMode: Int, @unchecked Sendable {
    case mono = 0, bypass = 1
}

public protocol AVAudioStereoMixing: NSObjectProtocol, Sendable {
    /// -1 (left) to 1 (right).
    var pan: Float { get set }
}

public protocol AVAudio3DMixing: NSObjectProtocol, Sendable {
    var renderingAlgorithm: AVAudio3DMixingRenderingAlgorithm { get set }
    var sourceMode: AVAudio3DMixingSourceMode { get set }
    var pointSourceInHeadMode: AVAudio3DMixingPointSourceInHeadMode { get set }
    var rate: Float { get set }
    var reverbBlend: Float { get set }
    var obstruction: Float { get set }
    var occlusion: Float { get set }
    var position: AVAudio3DPoint { get set }
}

public protocol AVAudioMixing: AVAudio3DMixing, AVAudioStereoMixing {
    func destination(forMixer mixer: AVAudioNode, bus: AVAudioNodeBus) -> AVAudioMixingDestination?
    var volume: Float { get set }
}

/// One mixer input a source node feeds, with its own mixing settings.
open class AVAudioMixingDestination: NSObject, AVAudioMixing, @unchecked Sendable {
    public let connectionPoint: AVAudioConnectionPoint
    let _settings = _MixSettings()

    init(connectionPoint: AVAudioConnectionPoint) {
        self.connectionPoint = connectionPoint
        super.init()
    }

    public func destination(forMixer mixer: AVAudioNode, bus: AVAudioNodeBus) -> AVAudioMixingDestination? { nil }
    public var volume: Float { get { _settings.volume } set { _settings.volume = newValue } }
    public var pan: Float { get { _settings.pan } set { _settings.pan = max(-1, min(1, newValue)) } }
    public var renderingAlgorithm: AVAudio3DMixingRenderingAlgorithm { get { _settings.algorithm } set { _settings.algorithm = newValue } }
    public var sourceMode: AVAudio3DMixingSourceMode { get { _settings.sourceMode } set { _settings.sourceMode = newValue } }
    public var pointSourceInHeadMode: AVAudio3DMixingPointSourceInHeadMode { get { _settings.inHead } set { _settings.inHead = newValue } }
    public var rate: Float { get { _settings.rate } set { _settings.rate = newValue } }
    public var reverbBlend: Float { get { _settings.reverbBlend } set { _settings.reverbBlend = newValue } }
    public var obstruction: Float { get { _settings.obstruction } set { _settings.obstruction = newValue } }
    public var occlusion: Float { get { _settings.occlusion } set { _settings.occlusion = newValue } }
    public var position: AVAudio3DPoint { get { _settings.position } set { _settings.position = newValue } }
}

final class _MixSettings: @unchecked Sendable {
    var volume: Float = 1
    var pan: Float = 0
    var algorithm: AVAudio3DMixingRenderingAlgorithm = .equalPowerPanning
    var sourceMode: AVAudio3DMixingSourceMode = .spatializeIfMono
    var inHead: AVAudio3DMixingPointSourceInHeadMode = .mono
    var rate: Float = 1
    var reverbBlend: Float = 0
    var obstruction: Float = 0
    var occlusion: Float = 0
    var position = AVAudio3DPoint()
}

/// A node and one of its buses.
open class AVAudioConnectionPoint: NSObject, @unchecked Sendable {
    public private(set) weak var node: AVAudioNode?
    public let bus: AVAudioNodeBus
    public init(node: AVAudioNode, bus: AVAudioNodeBus) {
        self.node = node
        self.bus = bus
        super.init()
    }
}

public typealias AVAudioNodeTapBlock = (AVAudioPCMBuffer, AVAudioTime) -> Void

// MARK: - Nodes

/// A node of an engine's graph: it renders audio on its output buses from what reaches its input buses.
open class AVAudioNode: NSObject, @unchecked Sendable {
    weak var _engine: AVAudioEngine?
    var _outputFormats: [AVAudioNodeBus: AVAudioFormat] = [:]
    var _inputFormats: [AVAudioNodeBus: AVAudioFormat] = [:]
    var _taps: [AVAudioNodeBus: _Tap] = [:]
    var _lastRenderTime: AVAudioTime?
    let _mix = _MixSettings()
    /// The last render cycle's output, so a node feeding several inputs renders once a cycle.
    private var _cache: (cycle: Int, bus: Int, buffer: AVAudioPCMBuffer)?

    override init() { super.init() }

    open var engine: AVAudioEngine? { _engine }
    open var numberOfInputs: Int { 1 }
    open var numberOfOutputs: Int { 1 }

    /// The format a node takes when nothing says otherwise: 44.1 kHz stereo, as on iOS.
    class var _defaultFormat: AVAudioFormat { AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 2)! }

    open func inputFormat(forBus bus: AVAudioNodeBus) -> AVAudioFormat {
        _engine?._lock.withLock { _inputFormats[bus] } ?? _inputFormats[bus] ?? Self._defaultFormat
    }

    open func outputFormat(forBus bus: AVAudioNodeBus) -> AVAudioFormat {
        _engine?._lock.withLock { _outputFormats[bus] } ?? _outputFormats[bus] ?? Self._defaultFormat
    }

    open func name(forInputBus bus: AVAudioNodeBus) -> String? { nil }
    open func name(forOutputBus bus: AVAudioNodeBus) -> String? { nil }

    /// Clears the node's state (a player's schedule, a mixer's resamplers).
    open func reset() { _cache = nil }

    open var lastRenderTime: AVAudioTime? { _engine?._lock.withLock { _lastRenderTime } }
    open var latency: TimeInterval { 0 }
    open var outputPresentationLatency: TimeInterval { _engine?._latency ?? 0 }

    /// Calls `tapBlock` with buffers of about `bufferSize` frames of what the bus outputs, on a background queue.
    open func installTap(onBus bus: AVAudioNodeBus, bufferSize: AVAudioFrameCount, format: AVAudioFormat?,
                         block tapBlock: @escaping AVAudioNodeTapBlock) {
        let lock = _engine?._lock ?? NSRecursiveLock()
        lock.withLock {
            precondition(_taps[bus] == nil, "a tap is already installed on bus \(bus)")
            _taps[bus] = _Tap(size: max(Int(bufferSize), 64), format: format, block: tapBlock)
        }
        _engine?._graphChanged()
    }

    open func installAudioTap(onBus bus: AVAudioNodeBus, bufferSize: AVAudioFrameCount, format: AVAudioFormat?,
                              tapProvider: @escaping @Sendable (AVAudioPCMBuffer, AVAudioTime) -> Void) {
        installTap(onBus: bus, bufferSize: bufferSize, format: format, block: tapProvider)
    }

    open func removeTap(onBus bus: AVAudioNodeBus) {
        let lock = _engine?._lock ?? NSRecursiveLock()
        lock.withLock { _taps[bus] = nil }
        _engine?._graphChanged()
    }

    // MARK: Rendering (called with the engine's lock held)

    /// The node's sample rate: its output's, else its input's.
    var _rate: Double { (_outputFormats[0] ?? _inputFormats[0] ?? Self._defaultFormat).sampleRate }

    /// Renders `frames` frames of output bus `bus` (standard format, the bus's channels) for render cycle `cycle`.
    func _pull(bus: Int, frames: Int, cycle: Int, sampleTime: Int64) -> AVAudioPCMBuffer {
        if let c = _cache, c.cycle == cycle, c.bus == bus, Int(c.buffer.frameLength) == frames { return c.buffer }
        let format = _outputFormats[bus] ?? Self._defaultFormat
        let out = _standard(format, frames)
        _render(bus: bus, into: out, frames: frames, cycle: cycle, sampleTime: sampleTime)
        out.frameLength = AVAudioFrameCount(frames)
        _lastRenderTime = AVAudioTime(hostTime: AVAudioTime.now, sampleTime: sampleTime, atRate: format.sampleRate)
        _cache = (cycle, bus, out)
        if let tap = _taps[bus] { tap.feed(out, sampleTime: sampleTime, rate: format.sampleRate) }
        return out
    }

    /// Fills `out` (already silent); subclasses render here.
    func _render(bus: Int, into out: AVAudioPCMBuffer, frames: Int, cycle: Int, sampleTime: Int64) {}

    /// Where an input bus's audio comes from, resampled to this node's rate.
    func _input(_ bus: Int, frames: Int, cycle: Int, sampleTime: Int64) -> AVAudioPCMBuffer? {
        _engine?._source(of: self, bus: bus, frames: frames, cycle: cycle, sampleTime: sampleTime)
    }

    func _started() {}
    func _stopped() {}
}

/// A standard (Float32, deinterleaved) buffer with `format`'s rate and channels.
func _standard(_ format: AVAudioFormat, _ frames: Int) -> AVAudioPCMBuffer {
    let f = format.isStandard ? format : AVAudioFormat(standardFormatWithSampleRate: format.sampleRate, channels: max(format.channelCount, 1))!
    return AVAudioPCMBuffer(pcmFormat: f, frameCapacity: AVAudioFrameCount(max(frames, 1)))!
}

/// A tap: frames gathered until there are `size`, then a copy handed to the block on the tap queue.
final class _Tap: @unchecked Sendable {
    let size: Int
    let format: AVAudioFormat?
    let block: AVAudioNodeTapBlock
    private var pending: AVAudioPCMBuffer?
    private var pendingStart: Int64 = 0
    private static let queue = DispatchQueue(label: "AVAudioNode taps")

    init(size: Int, format: AVAudioFormat?, block: @escaping AVAudioNodeTapBlock) {
        self.size = size
        self.format = format
        self.block = block
    }

    func feed(_ buffer: AVAudioPCMBuffer, sampleTime: Int64, rate: Double) {
        let frames = Int(buffer.frameLength)
        var offset = 0
        while offset < frames {
            if pending == nil {
                let f = format.flatMap { $0.channelCount == buffer.format.channelCount && $0.sampleRate == rate ? $0 : nil } ?? buffer.format
                pending = AVAudioPCMBuffer(pcmFormat: f, frameCapacity: AVAudioFrameCount(size))
                pendingStart = sampleTime + Int64(offset)
            }
            guard let p = pending else { return }
            let n = min(size - Int(p.frameLength), frames - offset)
            p._copyFrames(from: buffer, at: offset, to: Int(p.frameLength), count: n)
            p.frameLength += AVAudioFrameCount(n)
            offset += n
            if Int(p.frameLength) == size {
                let time = AVAudioTime(hostTime: AVAudioTime.now, sampleTime: pendingStart, atRate: rate)
                let block = self.block
                pending = nil
                Self.queue.async { block(p, time) }
            }
        }
    }
}

/// A linear-interpolation resampler between a source rate and a destination rate, which keeps its place between calls.
final class _Resampler {
    let ratio: Double   // source frames per destination frame
    private var position: Double = 0
    private var last: [Float] = []

    init(from source: Double, to destination: Double) { ratio = source / destination }

    /// The source frames the next `frames` destination frames need.
    func sourceFrames(for frames: Int) -> Int { Int((position + Double(frames) * ratio).rounded(.down)) - Int(position.rounded(.down)) + 1 }

    func resample(_ source: AVAudioPCMBuffer, into frames: Int) -> AVAudioPCMBuffer {
        let channels = Int(source.format.channelCount)
        let out = _standard(AVAudioFormat(standardFormatWithSampleRate: source.format.sampleRate / ratio, channels: AVAudioChannelCount(channels))!, frames)
        if last.count != channels { last = Array(repeating: 0, count: channels) }
        let n = Int(source.frameLength)
        let base = position.rounded(.down)
        for c in 0..<channels {
            let s = _PCM.floats(source, c), d = _PCM.floats(out, c)
            for i in 0..<frames {
                let x = position - base + Double(i) * ratio   // in source frames, -1 meaning the previous call's last frame
                let i0 = Int(x.rounded(.down)) - 1, t = Float(x - x.rounded(.down))
                let a = i0 < 0 ? last[c] : (i0 < n ? s[i0] : (n > 0 ? s[n - 1] : 0))
                let b = i0 + 1 < 0 ? last[c] : (i0 + 1 < n ? s[i0 + 1] : (n > 0 ? s[n - 1] : 0))
                d[i] = a + (b - a) * t
            }
            if n > 0 { last[c] = s[n - 1] }
        }
        out.frameLength = AVAudioFrameCount(frames)
        position = position - base + Double(frames) * ratio - Double(n)
        position = max(position, 0)
        return out
    }
}

/// Mixes its inputs into one output.
open class AVAudioMixerNode: AVAudioNode, AVAudioMixing, @unchecked Sendable {
    open var outputVolume: Float = 1

    public override init() { super.init() }

    open override var numberOfInputs: Int { 64 }

    open var nextAvailableInputBus: AVAudioNodeBus { _engine?._nextFreeInput(of: self) ?? 0 }

    override func _render(bus: Int, into out: AVAudioPCMBuffer, frames: Int, cycle: Int, sampleTime: Int64) {
        guard let engine = _engine else { return }
        let channels = Int(out.format.channelCount)
        for input in engine._inputBuses(of: self) {
            guard let source = _input(input, frames: frames, cycle: cycle, sampleTime: sampleTime) else { continue }
            let settings = engine._mixSettings(into: self, bus: input)
            _MixMath.add(source, into: out, frames: frames, channels: channels, volume: settings.volume, pan: settings.pan)
        }
        if outputVolume != 1 {
            for c in 0..<channels {
                let d = _PCM.floats(out, c)
                for i in 0..<frames { d[i] *= outputVolume }
            }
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

enum _MixMath {
    /// Adds `source` into `out` with a volume and, for mono into stereo (and stereo into stereo), an equal-power pan.
    static func add(_ source: AVAudioPCMBuffer, into out: AVAudioPCMBuffer, frames: Int, channels: Int, volume: Float, pan: Float) {
        let sc = Int(source.format.channelCount)
        let n = min(frames, Int(source.frameLength))
        guard n > 0, volume != 0 else { return }
        let angle = (Double(pan) + 1) * .pi / 4
        let gains: [Float] = channels == 2 && pan != 0 ? [Float(cos(angle)) * Float(2).squareRoot(), Float(sin(angle)) * Float(2).squareRoot()] : [1, 1]
        for c in 0..<channels {
            let d = _PCM.floats(out, c)
            let g = volume * (channels == 2 ? gains[c] : 1)
            if sc == 1 || c < sc {
                let s = _PCM.floats(source, sc == 1 ? 0 : c)
                for i in 0..<n { d[i] += s[i] * g }
            } else if channels == 1 {
                break
            }
        }
        if channels == 1, sc > 1 {
            // Down-mix: the other channels' average joins channel 0.
            let d = _PCM.floats(out, 0)
            for c in 1..<sc {
                let s = _PCM.floats(source, c)
                for i in 0..<n { d[i] += s[i] * volume }
            }
            let scale = 1 / Float(sc)
            for i in 0..<n { d[i] *= scale }
        }
    }
}

/// The engine's connection to the audio hardware.
open class AVAudioIONode: AVAudioNode, @unchecked Sendable {
    var _voiceProcessing = false
    open var presentationLatency: TimeInterval { _engine?._latency ?? 0 }
    open var isVoiceProcessingEnabled: Bool { _voiceProcessing }

    /// Android's voice communication input (echo cancelling and gain control, where the device has them).
    open func setVoiceProcessingEnabled(_ enabled: Bool) throws {
        _voiceProcessing = enabled
        _engine?._graphChanged()
    }
}

public typealias AVAudioIONodeInputBlock = (AVAudioFrameCount) -> UnsafePointer<AudioBufferList>?

/// The microphone: its output is what the input device records.
open class AVAudioInputNode: AVAudioIONode, AVAudioMixing, @unchecked Sendable {
    open var isVoiceProcessingBypassed = false
    open var isVoiceProcessingAGCEnabled = true
    open var isVoiceProcessingInputMuted = false
    var _manualInput: (format: AVAudioFormat, block: AVAudioIONodeInputBlock)?
    /// Recorded frames not rendered yet (realtime, when the input feeds the graph).
    var _ring: [[Float]] = []

    override init() { super.init() }

    open override var numberOfInputs: Int { 0 }

    /// The input device's format: mono at the device rate.
    static var hardwareFormat: AVAudioFormat { AVAudioFormat(standardFormatWithSampleRate: _AudioStream.defaultSampleRate, channels: 1)! }

    open override func outputFormat(forBus bus: AVAudioNodeBus) -> AVAudioFormat {
        _engine?._lock.withLock { _outputFormats[bus] } ?? Self.hardwareFormat
    }

    open override func inputFormat(forBus bus: AVAudioNodeBus) -> AVAudioFormat { outputFormat(forBus: bus) }

    /// In manual rendering mode, where the input comes from: `block` is asked for frames in `format`.
    open func setManualRenderingInputPCMFormat(_ format: AVAudioFormat, inputBlock block: @escaping AVAudioIONodeInputBlock) -> Bool {
        guard let engine = _engine, engine.isInManualRenderingMode else { return false }
        engine._lock.withLock {
            _manualInput = (format, block)
            _outputFormats[0] = AVAudioFormat(standardFormatWithSampleRate: format.sampleRate, channels: format.channelCount)
        }
        return true
    }

    override func _render(bus: Int, into out: AVAudioPCMBuffer, frames: Int, cycle: Int, sampleTime: Int64) {
        if let manual = _manualInput {
            guard let list = manual.block(AVAudioFrameCount(frames)),
                  let wrapped = AVAudioPCMBuffer(pcmFormat: manual.format, bufferListNoCopy: list) else { return }
            out._copyFrames(from: wrapped, at: 0, to: 0, count: min(frames, Int(wrapped.frameLength)))
            return
        }
        guard !isVoiceProcessingInputMuted else { return }
        let channels = Int(out.format.channelCount)
        for c in 0..<min(channels, _ring.count) {
            let n = min(frames, _ring[c].count)
            let d = _PCM.floats(out, c)
            _ring[c].withUnsafeBufferPointer { s in for i in 0..<n { d[i] = s[i] } }
            _ring[c].removeFirst(n)
        }
    }

    /// Recorded interleaved frames, on the input device's thread.
    func _captured(_ data: UnsafeMutablePointer<Float>, frames: Int, channels: Int, feedsGraph: Bool, sampleTime: Int64) {
        let format = _outputFormats[0] ?? Self.hardwareFormat
        let outChannels = Int(format.channelCount)
        if feedsGraph {
            if _ring.count != outChannels { _ring = Array(repeating: [], count: outChannels) }
            for c in 0..<outChannels {
                let source = min(c, channels - 1)
                for f in 0..<frames { _ring[c].append(isVoiceProcessingInputMuted ? 0 : data[f * channels + source]) }
                // Keep at most half a second, so a stalled output doesn't let latency grow.
                let limit = Int(format.sampleRate / 2)
                if _ring[c].count > limit { _ring[c].removeFirst(_ring[c].count - limit) }
            }
        } else if let tap = _taps[0] {
            let buffer = _standard(format, frames)
            for c in 0..<outChannels {
                let d = _PCM.floats(buffer, c), source = min(c, channels - 1)
                for f in 0..<frames { d[f] = isVoiceProcessingInputMuted ? 0 : data[f * channels + source] }
            }
            buffer.frameLength = AVAudioFrameCount(frames)
            _lastRenderTime = AVAudioTime(hostTime: AVAudioTime.now, sampleTime: sampleTime, atRate: format.sampleRate)
            tap.feed(buffer, sampleTime: sampleTime, rate: format.sampleRate)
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

/// The speaker: its input is what the output device plays.
open class AVAudioOutputNode: AVAudioIONode, @unchecked Sendable {
    override init() { super.init() }

    open override var numberOfOutputs: Int { 0 }

    open override func outputFormat(forBus bus: AVAudioNodeBus) -> AVAudioFormat { _engine?._hardwareFormat ?? Self._defaultFormat }

    override func _render(bus: Int, into out: AVAudioPCMBuffer, frames: Int, cycle: Int, sampleTime: Int64) {
        guard let source = _input(0, frames: frames, cycle: cycle, sampleTime: sampleTime) else { return }
        _MixMath.add(source, into: out, frames: frames, channels: Int(out.format.channelCount), volume: 1, pan: 0)
    }
}

public typealias AVAudioSourceNodeRenderBlock = (UnsafeMutablePointer<ObjCBool>, UnsafePointer<AudioTimeStamp>, AVAudioFrameCount,
                                                 UnsafeMutablePointer<AudioBufferList>) -> OSStatus

/// A node whose output the app renders in a block.
open class AVAudioSourceNode: AVAudioNode, AVAudioMixing, @unchecked Sendable {
    private let block: AVAudioSourceNodeRenderBlock
    private let format: AVAudioFormat?

    public init(renderBlock block: @escaping AVAudioSourceNodeRenderBlock) {
        self.block = block
        format = nil
        super.init()
    }

    public init(format: AVAudioFormat, renderBlock block: @escaping AVAudioSourceNodeRenderBlock) {
        self.block = block
        self.format = format
        super.init()
        _outputFormats[0] = AVAudioFormat(standardFormatWithSampleRate: format.sampleRate, channels: format.channelCount)
    }

    open override var numberOfInputs: Int { 0 }

    override func _render(bus: Int, into out: AVAudioPCMBuffer, frames: Int, cycle: Int, sampleTime: Int64) {
        var silence: ObjCBool = false
        var stamp = AudioTimeStamp(mSampleTime: Float64(sampleTime), mHostTime: AVAudioTime.now, mRateScalar: 1, mWordClockTime: 0,
                                   mSMPTETime: SMPTETime(), mFlags: [.sampleTimeValid, .hostTimeValid], mReserved: 0)
        if let format, !format.isStandard {
            // The block renders in its own format; convert after.
            guard let own = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames)) else { return }
            own.frameLength = AVAudioFrameCount(frames)
            _ = block(&silence, &stamp, AVAudioFrameCount(frames), own.mutableAudioBufferList)
            if !silence.boolValue { out._copyFrames(from: own, at: 0, to: 0, count: frames) }
            return
        }
        out.frameLength = AVAudioFrameCount(frames)
        _ = block(&silence, &stamp, AVAudioFrameCount(frames), out.mutableAudioBufferList)
        if silence.boolValue {
            for c in 0..<Int(out.format.channelCount) { _PCM.floats(out, c).initialize(repeating: 0, count: frames) }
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

public typealias AVAudioSinkNodeReceiverBlock = (UnsafePointer<AudioTimeStamp>, AVAudioFrameCount, UnsafePointer<AudioBufferList>) -> OSStatus

/// A node that hands what reaches its input to a block, and outputs nothing.
open class AVAudioSinkNode: AVAudioNode, @unchecked Sendable {
    private let block: AVAudioSinkNodeReceiverBlock

    public init(receiverBlock block: @escaping AVAudioSinkNodeReceiverBlock) {
        self.block = block
        super.init()
    }

    open override var numberOfOutputs: Int { 0 }

    /// Pulled by the engine every cycle, as nothing pulls it.
    func _consume(frames: Int, cycle: Int, sampleTime: Int64) {
        guard let source = _input(0, frames: frames, cycle: cycle, sampleTime: sampleTime) else { return }
        var stamp = AudioTimeStamp(mSampleTime: Float64(sampleTime), mHostTime: AVAudioTime.now, mRateScalar: 1, mWordClockTime: 0,
                                   mSMPTETime: SMPTETime(), mFlags: [.sampleTimeValid, .hostTimeValid], mReserved: 0)
        _ = block(&stamp, AVAudioFrameCount(frames), source.audioBufferList)
    }
}

// MARK: - The engine

public enum AVAudioEngineManualRenderingMode: Int, @unchecked Sendable {
    case offline = 0
    case realtime = 1
}

public enum AVAudioEngineManualRenderingStatus: Int, @unchecked Sendable {
    case error = -1
    case success = 0
    case insufficientDataFromInputNode = 1
    case cannotDoInCurrentContext = 2
}

public enum AVAudioEngineManualRenderingError: Int, Error, @unchecked Sendable {
    case invalidMode = -80800
    case initialized = -80801
    case notRunning = -80802
}

public typealias AVAudioEngineManualRenderingBlock = (AVAudioFrameCount, UnsafeMutablePointer<AudioBufferList>,
                                                      UnsafeMutablePointer<OSStatus>?) -> AVAudioEngineManualRenderingStatus

/// A graph of audio nodes, rendered to the output device, or by the app in manual rendering mode.
open class AVAudioEngine: NSObject, @unchecked Sendable {
    let _lock = NSRecursiveLock()
    private var nodes: [ObjectIdentifier: AVAudioNode] = [:]
    /// Each input point's source.
    private var connections: [_Point: _Point] = [:]
    private var resamplers: [_Point: _Resampler] = [:]
    private var destinations: [_Point: AVAudioMixingDestination] = [:]
    private var _mainMixer: AVAudioMixerNode?
    private var _input: AVAudioInputNode?
    private let _output = AVAudioOutputNode()
    private var outputStream: _AudioStream?
    private var inputStream: _AudioStream?
    private var running = false
    private var cycle = 0
    private var sampleTime: Int64 = 0
    private var inputSampleTime: Int64 = 0
    private var manual: (mode: AVAudioEngineManualRenderingMode, format: AVAudioFormat, maximumFrames: AVAudioFrameCount)?
    private var configurationObserver: Any?

    /// Posted when the output device's format changes; never here, as the stream is reopened in place.
    public static let configurationChangeNotification = Notification.Name("AVAudioEngineConfigurationChangeNotification")

    struct _Point: Hashable {
        let node: ObjectIdentifier
        let bus: Int
    }

    public override init() {
        super.init()
        attach(_output)
    }

    deinit {
        outputStream?.stop()
        inputStream?.stop()
    }

    /// What the output plays at: the manual rendering format, else the device's (48 kHz stereo).
    var _hardwareFormat: AVAudioFormat {
        if let manual { return AVAudioFormat(standardFormatWithSampleRate: manual.format.sampleRate, channels: manual.format.channelCount)! }
        return AVAudioFormat(standardFormatWithSampleRate: outputStream?.sampleRate ?? _AudioStream.defaultSampleRate,
                             channels: AVAudioChannelCount(outputStream?.channels ?? 2))!
    }

    var _latency: TimeInterval { outputStream?.latency ?? 0 }

    open var outputNode: AVAudioOutputNode { _output }

    open var inputNode: AVAudioInputNode {
        _lock.withLock {
            if let _input { return _input }
            let node = AVAudioInputNode()
            attach(node)
            node._outputFormats[0] = AVAudioInputNode.hardwareFormat
            _input = node
            return node
        }
    }

    /// The mixer connected to the output node, made (and connected) on first use.
    open var mainMixerNode: AVAudioMixerNode {
        _lock.withLock {
            if let _mainMixer { return _mainMixer }
            let mixer = AVAudioMixerNode()
            attach(mixer)
            connect(mixer, to: _output, format: _hardwareFormat)
            _mainMixer = mixer
            return mixer
        }
    }

    open var attachedNodes: Set<AVAudioNode> { _lock.withLock { Set(nodes.values) } }
    open var isRunning: Bool { _lock.withLock { running } }
    open var isAutoShutdownEnabled = false

    open func attach(_ node: AVAudioNode) {
        _lock.withLock {
            precondition(node._engine == nil || node._engine === self, "the node is attached to another engine")
            node._engine = self
            nodes[ObjectIdentifier(node)] = node
        }
    }

    open func detach(_ node: AVAudioNode) {
        _lock.withLock {
            disconnectNodeInput(node)
            disconnectNodeOutput(node)
            nodes[ObjectIdentifier(node)] = nil
            node._engine = nil
        }
        _graphChanged()
    }

    open func connect(_ node1: AVAudioNode, to node2: AVAudioNode, format: AVAudioFormat?) {
        let bus = node2 is AVAudioMixerNode ? _nextFreeInput(of: node2) : 0
        connect(node1, to: node2, fromBus: 0, toBus: bus, format: format)
    }

    open func connect(_ node1: AVAudioNode, to node2: AVAudioNode, fromBus bus1: AVAudioNodeBus, toBus bus2: AVAudioNodeBus, format: AVAudioFormat?) {
        _lock.withLock {
            precondition(nodes[ObjectIdentifier(node1)] != nil && nodes[ObjectIdentifier(node2)] != nil, "attach both nodes before connecting them")
            let f = format ?? _naturalFormat(of: node1, bus: bus1)
            let standard = AVAudioFormat(standardFormatWithSampleRate: f.sampleRate, channels: max(f.channelCount, 1))!
            let from = _Point(node: ObjectIdentifier(node1), bus: bus1), to = _Point(node: ObjectIdentifier(node2), bus: bus2)
            connections[to] = from
            resamplers[to] = nil
            node1._outputFormats[bus1] = standard
            node2._inputFormats[bus2] = standard
            // A mixer (and a node with one bus each way) outputs at the rate it's given unless its output is connected.
            if node2 is AVAudioMixerNode, !(connections.values.contains { $0.node == ObjectIdentifier(node2) }) {
                node2._outputFormats[0] = node2._outputFormats[0] ?? standard
            }
        }
        _graphChanged()
    }

    open func connect(_ sourceNode: AVAudioNode, to destNodes: [AVAudioConnectionPoint], fromBus sourceBus: AVAudioNodeBus, format: AVAudioFormat?) {
        _lock.withLock {
            for point in outputConnectionPoints(for: sourceNode, outputBus: sourceBus) {
                if let node = point.node { connections[_Point(node: ObjectIdentifier(node), bus: point.bus)] = nil }
            }
            for point in destNodes { if let node = point.node { connect(sourceNode, to: node, fromBus: sourceBus, toBus: point.bus, format: format) } }
        }
    }

    open func connectNode(_ node1: AVAudioNode, to node2: AVAudioNode, format: AVAudioFormat?) throws { connect(node1, to: node2, format: format) }
    open func connectNode(_ node1: AVAudioNode, to node2: AVAudioNode, fromBus bus1: AVAudioNodeBus, toBus bus2: AVAudioNodeBus,
                          format: AVAudioFormat?) throws {
        connect(node1, to: node2, fromBus: bus1, toBus: bus2, format: format)
    }
    open func connectNode(_ sourceNode: AVAudioNode, to destNodes: [AVAudioConnectionPoint], fromBus sourceBus: AVAudioNodeBus,
                          format: AVAudioFormat?) throws {
        connect(sourceNode, to: destNodes, fromBus: sourceBus, format: format)
    }

    open func disconnectNodeInput(_ node: AVAudioNode) {
        _lock.withLock {
            for key in connections.keys where key.node == ObjectIdentifier(node) { connections[key] = nil; resamplers[key] = nil }
        }
        _graphChanged()
    }

    open func disconnectNodeInput(_ node: AVAudioNode, bus: AVAudioNodeBus) {
        _lock.withLock {
            let key = _Point(node: ObjectIdentifier(node), bus: bus)
            connections[key] = nil
            resamplers[key] = nil
        }
        _graphChanged()
    }

    open func disconnectNodeOutput(_ node: AVAudioNode) {
        _lock.withLock {
            for (key, value) in connections where value.node == ObjectIdentifier(node) { connections[key] = nil; resamplers[key] = nil }
        }
        _graphChanged()
    }

    open func disconnectNodeOutput(_ node: AVAudioNode, bus: AVAudioNodeBus) {
        _lock.withLock {
            for (key, value) in connections where value == _Point(node: ObjectIdentifier(node), bus: bus) { connections[key] = nil; resamplers[key] = nil }
        }
        _graphChanged()
    }

    open func inputConnectionPoint(for node: AVAudioNode, inputBus bus: AVAudioNodeBus) -> AVAudioConnectionPoint? {
        _lock.withLock {
            guard let from = connections[_Point(node: ObjectIdentifier(node), bus: bus)], let source = nodes[from.node] else { return nil }
            return AVAudioConnectionPoint(node: source, bus: from.bus)
        }
    }

    open func outputConnectionPoints(for node: AVAudioNode, outputBus bus: AVAudioNodeBus) -> [AVAudioConnectionPoint] {
        _lock.withLock {
            connections.filter { $0.value == _Point(node: ObjectIdentifier(node), bus: bus) }
                .sorted { ($0.key.node.hashValue, $0.key.bus) < ($1.key.node.hashValue, $1.key.bus) }
                .compactMap { key, _ in nodes[key.node].map { AVAudioConnectionPoint(node: $0, bus: key.bus) } }
        }
    }

    // MARK: Running

    open func prepare() {}

    /// Opens the output device (and the input device when the input node is used) and starts rendering.
    open func start() throws {
        try _lock.withLock {
            guard !running else { return }
            if let manual {
                _ = manual
                running = true
                for node in nodes.values { node._started() }
                return
            }
            _ = mainMixerNode
            if outputStream == nil {
                guard let stream = _AudioStream(input: false, sampleRate: nil, channels: 2, callback: { [weak self] data, frames in
                    self?._renderDevice(data, frames: frames)
                }) else { throw NSError(domain: NSOSStatusErrorDomain, code: -10851) }   // kAudioUnitErr_InvalidPropertyValue
                outputStream = stream
                let format = _hardwareFormat
                _output._outputFormats[0] = format
                if let mixer = _mainMixer, connections[_Point(node: ObjectIdentifier(_output), bus: 0)]?.node == ObjectIdentifier(mixer) {
                    mixer._outputFormats[0] = format
                    _output._inputFormats[0] = format
                }
            }
            if let input = _input, _inputInUse(input) {
                if inputStream == nil {
                    guard let stream = _AudioStream(input: true, sampleRate: nil, channels: 1, voiceCommunication: input._voiceProcessing, callback: { [weak self, weak input] data, frames in
                        guard let self, let input else { return }
                        self._lock.withLock {
                            input._captured(data, frames: frames, channels: 1, feedsGraph: self._feedsOutput(input), sampleTime: self.inputSampleTime)
                            self.inputSampleTime += Int64(frames)
                        }
                    }) else { throw NSError(domain: NSOSStatusErrorDomain, code: -10851) }   // no microphone, or no permission
                    inputStream = stream
                    input._outputFormats[0] = AVAudioFormat(standardFormatWithSampleRate: stream.sampleRate, channels: 1)
                }
                inputStream?.start()
            }
            guard outputStream?.start() == true else { throw NSError(domain: NSOSStatusErrorDomain, code: -10851) }
            running = true
            for node in nodes.values { node._started() }
        }
    }

    open func pause() {
        _lock.withLock {
            outputStream?.pause()
            inputStream?.pause()
            running = false
        }
    }

    open func stop() {
        let stopped: [AVAudioNode] = _lock.withLock {
            outputStream?.stop()
            inputStream?.stop()
            outputStream = nil
            inputStream = nil
            let was = running
            running = false
            return was ? Array(nodes.values) : []
        }
        for node in stopped { node._stopped() }
    }

    open func reset() {
        _lock.withLock {
            for node in nodes.values { node.reset() }
            resamplers = [:]
            sampleTime = 0
        }
    }

    /// Restarts the device streams after the graph changed what they need.
    func _graphChanged() {
        _lock.withLock {
            guard running, manual == nil, let input = _input else { return }
            if _inputInUse(input), inputStream == nil { running = false; try? start() }
        }
    }

    private func _inputInUse(_ input: AVAudioInputNode) -> Bool {
        input._taps[0] != nil || connections.values.contains { $0.node == ObjectIdentifier(input) }
    }

    /// Whether the input node's audio reaches the output node.
    func _feedsOutput(_ node: AVAudioNode) -> Bool {
        var frontier = [ObjectIdentifier(node)], seen: Set<ObjectIdentifier> = []
        while let n = frontier.popLast() {
            if n == ObjectIdentifier(_output) { return true }
            guard seen.insert(n).inserted else { continue }
            for (to, from) in connections where from.node == n { frontier.append(to.node) }
        }
        return false
    }

    /// The output device's callback: renders the output node into its interleaved buffer.
    private func _renderDevice(_ data: UnsafeMutablePointer<Float>, frames: Int) {
        _lock.withLock {
            guard running else { return }
            let channels = outputStream?.channels ?? 2
            let rendered = _renderCycle(frames: frames)
            let rc = Int(rendered.format.channelCount)
            for c in 0..<channels {
                let s = _PCM.floats(rendered, min(c, rc - 1))
                for f in 0..<frames { data[f * channels + c] = s[f] }
            }
        }
    }

    /// One render cycle: the output node, and the nodes nothing pulls (sinks, and tapped nodes off the output's path).
    private func _renderCycle(frames: Int) -> AVAudioPCMBuffer {
        cycle += 1
        let out = _output._pull(bus: 0, frames: frames, cycle: cycle, sampleTime: sampleTime)
        for node in nodes.values where node !== _output {
            if let sink = node as? AVAudioSinkNode {
                sink._consume(frames: frames, cycle: cycle, sampleTime: sampleTime)
            } else if !node._taps.isEmpty, !(node is AVAudioInputNode && manual == nil), !_feedsOutput(node) {
                let rate = node._rate, scaled = Int((Double(frames) * rate / _output._rate).rounded())
                for bus in node._taps.keys { _ = node._pull(bus: bus, frames: scaled, cycle: cycle, sampleTime: sampleTime) }
            }
        }
        sampleTime += Int64(frames)
        return out
    }

    // MARK: Graph queries (with the lock held)

    func _source(of node: AVAudioNode, bus: Int, frames: Int, cycle: Int, sampleTime: Int64) -> AVAudioPCMBuffer? {
        let key = _Point(node: ObjectIdentifier(node), bus: bus)
        guard let from = connections[key], let source = nodes[from.node] else { return nil }
        let sourceRate = (source._outputFormats[from.bus] ?? AVAudioNode._defaultFormat).sampleRate
        let rate = node._outputFormats[0]?.sampleRate ?? node._rate
        guard abs(sourceRate - rate) > 0.5 else { return source._pull(bus: from.bus, frames: frames, cycle: cycle, sampleTime: sampleTime) }
        let resampler = resamplers[key] ?? _Resampler(from: sourceRate, to: rate)
        resamplers[key] = resampler
        let needed = resampler.sourceFrames(for: frames)
        let pulled = source._pull(bus: from.bus, frames: needed, cycle: cycle, sampleTime: Int64(Double(sampleTime) * resampler.ratio))
        return resampler.resample(pulled, into: frames)
    }

    func _inputBuses(of node: AVAudioNode) -> [Int] {
        connections.keys.filter { $0.node == ObjectIdentifier(node) }.map(\.bus).sorted()
    }

    func _nextFreeInput(of node: AVAudioNode) -> Int {
        _lock.withLock {
            let used = Set(_inputBuses(of: node))
            var bus = 0
            while used.contains(bus) { bus += 1 }
            return bus
        }
    }

    func _mixSettings(into mixer: AVAudioNode, bus: Int) -> (volume: Float, pan: Float) {
        let key = _Point(node: ObjectIdentifier(mixer), bus: bus)
        guard let from = connections[key], let source = nodes[from.node] else { return (1, 0) }
        if let d = destinations[key] { return (d.volume * source._mix.volume, max(-1, min(1, d.pan + source._mix.pan))) }
        return (source._mix.volume, source._mix.pan)
    }

    func _destination(for source: AVAudioNode, mixer: AVAudioNode, bus: Int) -> AVAudioMixingDestination? {
        _lock.withLock {
            let key = _Point(node: ObjectIdentifier(mixer), bus: bus)
            guard connections[key]?.node == ObjectIdentifier(source) else { return nil }
            if let d = destinations[key] { return d }
            let d = AVAudioMixingDestination(connectionPoint: AVAudioConnectionPoint(node: mixer, bus: bus))
            destinations[key] = d
            return d
        }
    }

    private func _naturalFormat(of node: AVAudioNode, bus: Int) -> AVAudioFormat {
        if let f = node._outputFormats[bus] { return f }
        if node is AVAudioInputNode { return node.outputFormat(forBus: bus) }
        if node is AVAudioMixerNode { return node._outputFormats[0] ?? _hardwareFormat }
        // Effects output what they're given.
        if node is AVAudioUnitEffect || node is AVAudioUnitTimeEffect, let f = node._inputFormats[0] { return f }
        return AVAudioNode._defaultFormat
    }

    // MARK: Manual rendering

    open var isInManualRenderingMode: Bool { _lock.withLock { manual != nil } }
    open var manualRenderingMode: AVAudioEngineManualRenderingMode { _lock.withLock { manual?.mode ?? .offline } }
    open var manualRenderingFormat: AVAudioFormat { _lock.withLock { manual?.format ?? _hardwareFormat } }
    open var manualRenderingMaximumFrameCount: AVAudioFrameCount { _lock.withLock { manual?.maximumFrames ?? 0 } }
    open var manualRenderingSampleTime: AVAudioFramePosition { _lock.withLock { sampleTime } }

    /// Renders on the app's call instead of the device's: `renderOffline` (or the block) pulls the output node.
    open func enableManualRenderingMode(_ mode: AVAudioEngineManualRenderingMode, format pcmFormat: AVAudioFormat,
                                        maximumFrameCount: AVAudioFrameCount) throws {
        try _lock.withLock {
            guard !running else { throw AVAudioEngineManualRenderingError.initialized }
            guard pcmFormat.commonFormat != .otherFormat, maximumFrameCount > 0 else { throw AVAudioEngineManualRenderingError.invalidMode }
            manual = (mode, pcmFormat, maximumFrameCount)
            let format = _hardwareFormat
            _output._outputFormats[0] = format
            if let mixer = _mainMixer {
                mixer._outputFormats[0] = format
                _output._inputFormats[0] = format
                resamplers = [:]
            }
        }
    }

    open func disableManualRenderingMode() {
        _lock.withLock {
            manual = nil
            running = false
            if let mixer = _mainMixer { mixer._outputFormats[0] = _hardwareFormat }
        }
    }

    /// Renders `numberOfFrames` frames into `buffer` (in the manual rendering format).
    open func renderOffline(_ numberOfFrames: AVAudioFrameCount, to buffer: AVAudioPCMBuffer) throws -> AVAudioEngineManualRenderingStatus {
        try _lock.withLock {
            guard let manual else { throw AVAudioEngineManualRenderingError.invalidMode }
            guard running else { throw AVAudioEngineManualRenderingError.notRunning }
            let frames = Int(min(numberOfFrames, buffer.frameCapacity, manual.maximumFrames))
            let rendered = _renderCycle(frames: frames)
            buffer.frameLength = 0
            buffer._copyFrames(from: rendered, at: 0, to: 0, count: frames)
            buffer.frameLength = AVAudioFrameCount(frames)
            return .success
        }
    }

    open var manualRenderingBlock: AVAudioEngineManualRenderingBlock {
        { [weak self] frames, list, status in
            guard let self, let manual = self._lock.withLock({ self.manual }),
                  let buffer = AVAudioPCMBuffer(pcmFormat: manual.format, bufferListNoCopy: list) else {
                status?.pointee = -50
                return .error
            }
            do {
                let result = try self.renderOffline(frames, to: buffer)
                status?.pointee = 0
                return result
            } catch {
                status?.pointee = OSStatus((error as? AVAudioEngineManualRenderingError)?.rawValue ?? -50)
                return .error
            }
        }
    }
}

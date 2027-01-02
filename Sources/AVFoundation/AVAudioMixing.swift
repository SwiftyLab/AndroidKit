import Foundation
import CoreMedia

/// How audio is stretched when it plays at another rate.
public struct AVAudioTimePitchAlgorithm: RawRepresentable, Hashable, @unchecked Sendable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ rawValue: String) { self.rawValue = rawValue }
    public static let timeDomain = AVAudioTimePitchAlgorithm(rawValue: "TimeDomain")
    public static let spectral = AVAudioTimePitchAlgorithm(rawValue: "Spectral")
    public static let varispeed = AVAudioTimePitchAlgorithm(rawValue: "Varispeed")
    @available(*, deprecated, message: "Use timeDomain instead")
    public static let lowQualityZeroLatency = AVAudioTimePitchAlgorithm(rawValue: "LowQualityZeroLatency")
}

/// The channel layouts audio may be spatialized for.
public struct AVAudioSpatializationFormats: OptionSet, Hashable, @unchecked Sendable {
    public var rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static var monoAndStereo: AVAudioSpatializationFormats { AVAudioSpatializationFormats(rawValue: 0x3) }
    public static var multichannel: AVAudioSpatializationFormats { AVAudioSpatializationFormats(rawValue: 0x4) }
    public static var monoStereoAndMultichannel: AVAudioSpatializationFormats { AVAudioSpatializationFormats(rawValue: 0x7) }
}

extension AVAudioMix {
    func _copy(as type: AVAudioMix.Type) -> AVAudioMix {
        let mix = type == AVMutableAudioMix.self ? AVMutableAudioMix() : AVAudioMix()
        mix._inputParameters = _inputParameters.map { ($0.copy() as? AVAudioMixInputParameters) ?? $0 }
        return mix
    }
}

/// An audio mix whose input parameters can be changed.
open class AVMutableAudioMix: AVAudioMix, @unchecked Sendable {
    public override init() { super.init() }

    public convenience init(inputParameters: [AVAudioMixInputParameters]) {
        self.init()
        self.inputParameters = inputParameters
    }

    open override var inputParameters: [AVAudioMixInputParameters] {
        get { _inputParameters }
        set { _inputParameters = newValue.map { ($0.copy() as? AVAudioMixInputParameters) ?? $0 } }
    }
}

/// A track's volume over time in an audio mix: volumes set at times and linear ramps between two volumes.
open class AVAudioMixInputParameters: NSObject, NSCopying, NSMutableCopying, @unchecked Sendable {
    /// A volume from a time on, or a ramp over a time range.
    struct Ramp {
        var start: Float
        var end: Float
        var range: CMTimeRange
    }

    var _trackID: Int32 = 0
    var _algorithm: AVAudioTimePitchAlgorithm?
    var _ramps: [Ramp] = []

    public override init() { super.init() }

    open var trackID: CMPersistentTrackID { _trackID }
    open var audioTimePitchAlgorithm: AVAudioTimePitchAlgorithm? { _algorithm }

    /// The ramp in effect at the time, if any: false before the first. A volume set at a time is a ramp from that
    /// time to the next one, of unchanging volume.
    open func getVolumeRamp(for time: CMTime, startVolume: UnsafeMutablePointer<Float>?, endVolume: UnsafeMutablePointer<Float>?,
                            timeRange: UnsafeMutablePointer<CMTimeRange>?) -> Bool {
        let sorted = _ramps.sorted { $0.range.start < $1.range.start }
        guard let ramp = sorted.last(where: { $0.range.start <= time }) else { return false }
        startVolume?.pointee = ramp.start
        endVolume?.pointee = ramp.end
        timeRange?.pointee = ramp.range
        return true
    }

    /// The volume at the time: the ramp's, interpolated, or 1 before any.
    func _volume(at time: CMTime) -> Float {
        var start: Float = 1, end: Float = 1, range = CMTimeRange.invalid
        guard getVolumeRamp(for: time, startVolume: &start, endVolume: &end, timeRange: &range) else { return 1 }
        guard range.duration.isNumeric, range.duration.seconds > 0 else { return start }
        let t = min(1, max(0, (time - range.start).seconds / range.duration.seconds))
        return start + (end - start) * Float(t)
    }

    func _copy(mutable: Bool) -> AVAudioMixInputParameters {
        let p = mutable ? AVMutableAudioMixInputParameters() : AVAudioMixInputParameters()
        p._trackID = _trackID
        p._algorithm = _algorithm
        p._ramps = _ramps
        return p
    }

    open func copy(with zone: NSZone? = nil) -> Any { _copy(mutable: false) }
    open func mutableCopy(with zone: NSZone? = nil) -> Any { _copy(mutable: true) }
}

/// Input parameters whose track, algorithm and volumes can be changed.
open class AVMutableAudioMixInputParameters: AVAudioMixInputParameters, @unchecked Sendable {
    public override init() { super.init() }

    public convenience init(track: AVAssetTrack?) {
        self.init()
        _trackID = track?.trackID ?? 0
    }

    open override var trackID: CMPersistentTrackID { get { _trackID } set { _trackID = newValue } }
    open override var audioTimePitchAlgorithm: AVAudioTimePitchAlgorithm? { get { _algorithm } set { _algorithm = newValue } }

    /// The volume from the time until the next volume or ramp.
    open func setVolume(_ volume: Float, at time: CMTime) {
        _ramps.removeAll { $0.range.start == time }
        _ramps.append(Ramp(start: volume, end: volume, range: CMTimeRange(start: time, duration: .positiveInfinity)))
        _trimRamps()
    }

    open func setVolumeRamp(fromStartVolume startVolume: Float, toEndVolume endVolume: Float, timeRange: CMTimeRange) {
        _ramps.removeAll { $0.range.start == timeRange.start }
        _ramps.append(Ramp(start: startVolume, end: endVolume, range: timeRange))
        // The end volume holds after the ramp until something else is set.
        if timeRange.end.isNumeric, !_ramps.contains(where: { $0.range.start == timeRange.end }) {
            _ramps.append(Ramp(start: endVolume, end: endVolume, range: CMTimeRange(start: timeRange.end, duration: .positiveInfinity)))
        }
        _trimRamps()
    }

    /// Ends each open-ended volume where the next one starts.
    private func _trimRamps() {
        _ramps.sort { $0.range.start < $1.range.start }
        for i in _ramps.indices where _ramps[i].range.duration.isPositiveInfinity && i + 1 < _ramps.count {
            _ramps[i].range = CMTimeRange(start: _ramps[i].range.start, end: _ramps[i + 1].range.start)
        }
    }
}

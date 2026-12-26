// AVFAudio's formats (iOS's AVFoundation re-exports AVFAudio): sample formats, channel layouts, stream descriptions
// and the settings dictionaries files, recorders and converters take. Pure Swift.
import Foundation
#if canImport(Android)
import Android
#endif
import CoreMedia

public typealias AVAudioFramePosition = Int64
public typealias AVAudioFrameCount = UInt32
public typealias AVAudioPacketCount = UInt32
public typealias AVAudioChannelCount = UInt32
public typealias AVAudioNodeBus = Int
public typealias AVAudioNodeCompletionHandler = () -> Void

// MARK: Settings keys

public let AVFormatIDKey = "AVFormatIDKey"
public let AVSampleRateKey = "AVSampleRateKey"
public let AVNumberOfChannelsKey = "AVNumberOfChannelsKey"
public let AVChannelLayoutKey = "AVChannelLayoutKey"
public let AVAudioFileTypeKey = "AVAudioFileTypeKey"
public let AVLinearPCMBitDepthKey = "AVLinearPCMBitDepthKey"
public let AVLinearPCMIsBigEndianKey = "AVLinearPCMIsBigEndianKey"
public let AVLinearPCMIsFloatKey = "AVLinearPCMIsFloatKey"
public let AVLinearPCMIsNonInterleaved = "AVLinearPCMIsNonInterleaved"
public let AVEncoderAudioQualityKey = "AVEncoderQualityKey"
public let AVEncoderAudioQualityForVBRKey = "AVEncoderQualityForVBRKey"
public let AVEncoderBitRateKey = "AVEncoderBitRateKey"
public let AVEncoderBitRatePerChannelKey = "AVEncoderBitRatePerChannelKey"
public let AVEncoderBitRateStrategyKey = "AVEncoderBitRateStrategyKey"
public let AVEncoderBitDepthHintKey = "AVEncoderBitDepthHintKey"
public let AVSampleRateConverterAlgorithmKey = "AVSampleRateConverterAlgorithmKey"
public let AVSampleRateConverterAudioQualityKey = "AVSampleRateConverterQualityKey"
public let AVSampleRateConverterAlgorithm_Normal = "AVSampleRateConverterAlgorithm_Normal"
public let AVSampleRateConverterAlgorithm_Mastering = "AVSampleRateConverterAlgorithm_Mastering"
public let AVSampleRateConverterAlgorithm_MinimumPhase = "AVSampleRateConverterAlgorithm_MinimumPhase"
public let AVAudioBitRateStrategy_Constant = "AVAudioBitRateStrategy_Constant"
public let AVAudioBitRateStrategy_LongTermAverage = "AVAudioBitRateStrategy_LongTermAverage"
public let AVAudioBitRateStrategy_VariableConstrained = "AVAudioBitRateStrategy_VariableConstrained"
public let AVAudioBitRateStrategy_Variable = "AVAudioBitRateStrategy_Variable"

/// An encoder's quality setting (`AVEncoderAudioQualityKey`).
public enum AVAudioQuality: Int, @unchecked Sendable {
    case min = 0
    case low = 0x20
    case medium = 0x40
    case high = 0x60
    case max = 0x7F
}

/// The sample formats the audio classes work in.
public enum AVAudioCommonFormat: UInt, @unchecked Sendable {
    case otherFormat = 0
    case pcmFormatFloat32 = 1
    case pcmFormatFloat64 = 2
    case pcmFormatInt16 = 3
    case pcmFormatInt32 = 4

    var bytesPerSample: Int {
        switch self {
        case .pcmFormatInt16: return 2
        case .pcmFormatFloat32, .pcmFormatInt32: return 4
        case .pcmFormatFloat64: return 8
        case .otherFormat: return 0
        }
    }
}

// MARK: - Channel layouts

/// A channel layout: a standard layout's tag, or a full `AudioChannelLayout`.
open class AVAudioChannelLayout: NSObject, @unchecked Sendable {
    private let storage: UnsafeMutableRawPointer
    private let byteCount: Int

    /// A standard layout; nil for the tags that need descriptions or a bitmap.
    public convenience init?(layoutTag: AudioChannelLayoutTag) {
        guard layoutTag != kAudioChannelLayoutTag_UseChannelDescriptions, layoutTag != kAudioChannelLayoutTag_UseChannelBitmap else {
            return nil
        }
        var layout = AudioChannelLayout()
        layout.mChannelLayoutTag = layoutTag
        self.init(layout: &layout)
    }

    public init(layout: UnsafePointer<AudioChannelLayout>) {
        byteCount = _AudioLayoutBytes.count(layout)
        storage = .allocate(byteCount: byteCount, alignment: MemoryLayout<AudioChannelLayout>.alignment)
        storage.copyMemory(from: layout, byteCount: byteCount)
        super.init()
    }

    deinit { storage.deallocate() }

    open var layout: UnsafePointer<AudioChannelLayout> { UnsafePointer(storage.assumingMemoryBound(to: AudioChannelLayout.self)) }
    open var layoutTag: AudioChannelLayoutTag { layout.pointee.mChannelLayoutTag }

    open var channelCount: AVAudioChannelCount {
        let l = layout.pointee
        switch l.mChannelLayoutTag {
        case kAudioChannelLayoutTag_UseChannelDescriptions: return l.mNumberChannelDescriptions
        case kAudioChannelLayoutTag_UseChannelBitmap: return UInt32(l.mChannelBitmap.rawValue.nonzeroBitCount)
        default: return AudioChannelLayoutTag_GetNumberOfChannels(l.mChannelLayoutTag)
        }
    }

    var bytes: UnsafeRawBufferPointer { UnsafeRawBufferPointer(start: storage, count: byteCount) }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? AVAudioChannelLayout else { return false }
        return Array(bytes) == Array(other.bytes)
    }

    open override var hash: Int { Int(layoutTag) }
}

enum _AudioLayoutBytes {
    static func count(_ layout: UnsafePointer<AudioChannelLayout>) -> Int {
        let extra = max(Int(layout.pointee.mNumberChannelDescriptions) - 1, 0)
        return MemoryLayout<AudioChannelLayout>.size + extra * MemoryLayout<AudioChannelDescription>.stride
    }
}

// MARK: - Formats

/// A stream format: linear PCM in one of the common sample formats, or an encoded format the codecs know.
open class AVAudioFormat: NSObject, @unchecked Sendable {
    private let asbd: UnsafeMutablePointer<AudioStreamBasicDescription>
    public let commonFormat: AVAudioCommonFormat
    public let channelLayout: AVAudioChannelLayout?
    private let lock = NSLock()
    private var _magicCookie: Data?
    private var _formatDescription: CMAudioFormatDescription?

    private init(asbd value: AudioStreamBasicDescription, layout: AVAudioChannelLayout?) {
        asbd = .allocate(capacity: 1)
        asbd.initialize(to: value)
        commonFormat = Self.commonFormat(of: value)
        channelLayout = layout ?? Self.defaultLayout(channels: value.mChannelsPerFrame)
        super.init()
    }

    deinit { asbd.deallocate() }

    static func defaultLayout(channels: UInt32) -> AVAudioChannelLayout? {
        switch channels {
        case 1: return AVAudioChannelLayout(layoutTag: kAudioChannelLayoutTag_Mono)
        case 2: return AVAudioChannelLayout(layoutTag: kAudioChannelLayoutTag_Stereo)
        default: return nil
        }
    }

    static func commonFormat(of d: AudioStreamBasicDescription) -> AVAudioCommonFormat {
        guard d.mFormatID == kAudioFormatLinearPCM, d.mFormatFlags & kAudioFormatFlagIsBigEndian == 0 else { return .otherFormat }
        let float = d.mFormatFlags & kAudioFormatFlagIsFloat != 0
        let bytesPerSample = d.mFormatFlags & kAudioFormatFlagIsNonInterleaved != 0 || d.mChannelsPerFrame == 0
            ? Int(d.mBytesPerFrame) : Int(d.mBytesPerFrame) / Int(d.mChannelsPerFrame)
        guard Int(d.mBitsPerChannel) == bytesPerSample * 8 else { return .otherFormat }
        switch (float, d.mBitsPerChannel) {
        case (true, 32): return .pcmFormatFloat32
        case (true, 64): return .pcmFormatFloat64
        case (false, 16): return d.mFormatFlags & kAudioFormatFlagIsSignedInteger != 0 ? .pcmFormatInt16 : .otherFormat
        case (false, 32): return d.mFormatFlags & kAudioFormatFlagIsSignedInteger != 0 ? .pcmFormatInt32 : .otherFormat
        default: return .otherFormat
        }
    }

    /// The stream description of linear PCM in a common format.
    static func pcmDescription(_ format: AVAudioCommonFormat, sampleRate: Double, channels: UInt32, interleaved: Bool) -> AudioStreamBasicDescription {
        let bytes = UInt32(format.bytesPerSample)
        var flags: AudioFormatFlags = kAudioFormatFlagIsPacked
        flags |= format == .pcmFormatFloat32 || format == .pcmFormatFloat64 ? kAudioFormatFlagIsFloat : kAudioFormatFlagIsSignedInteger
        if !interleaved { flags |= kAudioFormatFlagIsNonInterleaved }
        let frame = interleaved ? bytes * channels : bytes
        return AudioStreamBasicDescription(mSampleRate: sampleRate, mFormatID: kAudioFormatLinearPCM, mFormatFlags: flags,
                                           mBytesPerPacket: frame, mFramesPerPacket: 1, mBytesPerFrame: frame,
                                           mChannelsPerFrame: channels, mBitsPerChannel: bytes * 8, mReserved: 0)
    }

    public convenience init?(commonFormat format: AVAudioCommonFormat, sampleRate: Double, channels: AVAudioChannelCount, interleaved: Bool) {
        guard format != .otherFormat, sampleRate > 0, channels > 0 else { return nil }
        self.init(asbd: Self.pcmDescription(format, sampleRate: sampleRate, channels: channels, interleaved: interleaved), layout: nil)
    }

    public convenience init(commonFormat format: AVAudioCommonFormat, sampleRate: Double, interleaved: Bool, channelLayout layout: AVAudioChannelLayout) {
        self.init(asbd: Self.pcmDescription(format == .otherFormat ? .pcmFormatFloat32 : format, sampleRate: sampleRate,
                                            channels: max(layout.channelCount, 1), interleaved: interleaved), layout: layout)
    }

    /// Float32, one buffer per channel: the format the engine's nodes work in.
    public convenience init?(standardFormatWithSampleRate sampleRate: Double, channels: AVAudioChannelCount) {
        self.init(commonFormat: .pcmFormatFloat32, sampleRate: sampleRate, channels: channels, interleaved: false)
    }

    public convenience init(standardFormatWithSampleRate sampleRate: Double, channelLayout layout: AVAudioChannelLayout) {
        self.init(commonFormat: .pcmFormatFloat32, sampleRate: sampleRate, interleaved: false, channelLayout: layout)
    }

    public convenience init?(streamDescription asbd: UnsafePointer<AudioStreamBasicDescription>) {
        self.init(streamDescription: asbd, channelLayout: nil)
    }

    public convenience init?(streamDescription asbd: UnsafePointer<AudioStreamBasicDescription>, channelLayout layout: AVAudioChannelLayout?) {
        let d = asbd.pointee
        guard d.mFormatID != 0, d.mSampleRate >= 0, d.mChannelsPerFrame > 0 || layout != nil else { return nil }
        if let layout, d.mChannelsPerFrame != 0, layout.channelCount != d.mChannelsPerFrame { return nil }
        self.init(asbd: d, layout: layout)
    }

    public convenience init?(formatDescription: CMAudioFormatDescription) {
        guard let d = formatDescription.audioStreamBasicDescription else { return nil }
        var layout: AVAudioChannelLayout?
        if let l = CMAudioFormatDescriptionGetChannelLayout(formatDescription, sizeOut: nil) { layout = AVAudioChannelLayout(layout: l) }
        self.init(asbd: d, layout: layout)
        _magicCookie = formatDescription.magicCookie
    }

    /// A format from an audio format description; one that isn't audio gives an empty linear PCM format.
    @available(*, deprecated, renamed: "init(formatDescription:)")
    public convenience init(cmAudioFormatDescription formatDescription: CMAudioFormatDescription) {
        if let d = formatDescription.audioStreamBasicDescription {
            var layout: AVAudioChannelLayout?
            if let l = CMAudioFormatDescriptionGetChannelLayout(formatDescription, sizeOut: nil) { layout = AVAudioChannelLayout(layout: l) }
            self.init(asbd: d, layout: layout)
            _magicCookie = formatDescription.magicCookie
        } else {
            self.init(asbd: AudioStreamBasicDescription(mSampleRate: 0, mFormatID: kAudioFormatLinearPCM, mFormatFlags: 0, mBytesPerPacket: 0,
                                                        mFramesPerPacket: 1, mBytesPerFrame: 0, mChannelsPerFrame: 0,
                                                        mBitsPerChannel: 0, mReserved: 0), layout: nil)
        }
    }

    @available(*, deprecated, renamed: "init(formatDescription:)")
    public convenience init(CMAudioFormatDescription formatDescription: CMAudioFormatDescription) {
        self.init(cmAudioFormatDescription: formatDescription)
    }

    /// A format from a settings dictionary (`AVFormatIDKey`, `AVSampleRateKey`, `AVNumberOfChannelsKey` and the
    /// linear PCM keys).
    public convenience init?(settings: [String: Any]) {
        guard let d = Self.description(settings: settings) else { return nil }
        var layout: AVAudioChannelLayout?
        if let data = settings[AVChannelLayoutKey] as? Data, data.count >= MemoryLayout<AudioChannelLayout>.size {
            layout = data.withUnsafeBytes { AVAudioChannelLayout(layout: $0.baseAddress!.assumingMemoryBound(to: AudioChannelLayout.self)) }
        }
        self.init(asbd: d, layout: layout)
    }

    static func number(_ value: Any?) -> Double? {
        switch value {
        case let n as NSNumber: return n.doubleValue
        case let i as Int: return Double(i)
        case let u as UInt32: return Double(u)
        case let i as Int32: return Double(i)
        case let d as Double: return d
        case let f as Float: return Double(f)
        default: return nil
        }
    }

    static func flag(_ value: Any?) -> Bool? {
        if let b = value as? Bool { return b }
        return number(value).map { $0 != 0 }
    }

    static func description(settings: [String: Any]) -> AudioStreamBasicDescription? {
        let formatID = number(settings[AVFormatIDKey]).map { AudioFormatID($0) } ?? kAudioFormatLinearPCM
        guard let rate = number(settings[AVSampleRateKey]) ?? (formatID == kAudioFormatLinearPCM ? nil : 44100), rate > 0,
              let channels = number(settings[AVNumberOfChannelsKey]).map({ UInt32($0) }), channels > 0 else { return nil }
        if formatID == kAudioFormatLinearPCM {
            let bits = UInt32(number(settings[AVLinearPCMBitDepthKey]) ?? 16)
            let isFloat = flag(settings[AVLinearPCMIsFloatKey]) ?? false
            let bigEndian = flag(settings[AVLinearPCMIsBigEndianKey]) ?? false
            let nonInterleaved = flag(settings[AVLinearPCMIsNonInterleaved]) ?? false
            guard [8, 16, 24, 32, 64].contains(bits), !isFloat || bits >= 32 else { return nil }
            var flags: AudioFormatFlags = kAudioFormatFlagIsPacked
            flags |= isFloat ? kAudioFormatFlagIsFloat : (bits > 8 ? kAudioFormatFlagIsSignedInteger : 0)
            if bigEndian { flags |= kAudioFormatFlagIsBigEndian }
            if nonInterleaved { flags |= kAudioFormatFlagIsNonInterleaved }
            let bytes = bits / 8
            let frame = nonInterleaved ? bytes : bytes * channels
            return AudioStreamBasicDescription(mSampleRate: rate, mFormatID: formatID, mFormatFlags: flags, mBytesPerPacket: frame,
                                               mFramesPerPacket: 1, mBytesPerFrame: frame, mChannelsPerFrame: channels,
                                               mBitsPerChannel: bits, mReserved: 0)
        }
        return AudioStreamBasicDescription(mSampleRate: rate, mFormatID: formatID, mFormatFlags: 0, mBytesPerPacket: 0,
                                           mFramesPerPacket: _framesPerPacket(formatID), mBytesPerFrame: 0,
                                           mChannelsPerFrame: channels, mBitsPerChannel: 0, mReserved: 0)
    }

    /// The frames in a packet of an encoded format.
    static func _framesPerPacket(_ formatID: AudioFormatID) -> UInt32 {
        switch formatID {
        case kAudioFormatMPEG4AAC, kAudioFormatMPEG4AAC_LD: return 1024
        case kAudioFormatMPEG4AAC_HE, kAudioFormatMPEG4AAC_HE_V2: return 2048
        case kAudioFormatMPEG4AAC_ELD, kAudioFormatMPEG4AAC_ELD_SBR, kAudioFormatMPEG4AAC_ELD_V2: return 512
        case kAudioFormatMPEGLayer3: return 1152
        case kAudioFormatAppleLossless: return 4096
        case kAudioFormatOpus: return 960
        case kAudioFormatFLAC: return 4096
        case kAudioFormatAMR, kAudioFormatAMR_WB: return 160
        case kAudioFormatULaw, kAudioFormatALaw: return 1
        default: return 0
        }
    }

    open var streamDescription: UnsafePointer<AudioStreamBasicDescription> { UnsafePointer(asbd) }
    open var sampleRate: Double { asbd.pointee.mSampleRate }
    open var channelCount: AVAudioChannelCount { asbd.pointee.mChannelsPerFrame }
    open var isInterleaved: Bool { asbd.pointee.mFormatFlags & kAudioFormatFlagIsNonInterleaved == 0 || channelCount <= 1 }
    /// Float32 with a buffer per channel.
    open var isStandard: Bool { commonFormat == .pcmFormatFloat32 && asbd.pointee.mFormatFlags & kAudioFormatFlagIsNonInterleaved != 0 }

    open var magicCookie: Data? {
        get { lock.withLock { _magicCookie } }
        set { lock.withLock { _magicCookie = newValue; _formatDescription = nil } }
    }

    open var formatDescription: CMAudioFormatDescription {
        lock.withLock {
            if let d = _formatDescription { return d }
            let layoutBytes = channelLayout.map { Data($0.bytes) }
            let made: CMAudioFormatDescription
            if let layoutBytes {
                made = layoutBytes.withUnsafeBytes { raw in
                    (try? CMFormatDescription(audioStreamBasicDescription: asbd.pointee, layoutSize: raw.count,
                                              layout: raw.baseAddress!.assumingMemoryBound(to: AudioChannelLayout.self),
                                              magicCookie: _magicCookie))!
                }
            } else {
                made = (try? CMFormatDescription(audioStreamBasicDescription: asbd.pointee, layoutSize: 0, layout: nil, magicCookie: _magicCookie))!
            }
            _formatDescription = made
            return made
        }
    }

    open var settings: [String: Any] {
        let d = asbd.pointee
        var s: [String: Any] = [AVFormatIDKey: NSNumber(value: d.mFormatID), AVSampleRateKey: NSNumber(value: d.mSampleRate),
                                AVNumberOfChannelsKey: NSNumber(value: d.mChannelsPerFrame)]
        if d.mFormatID == kAudioFormatLinearPCM {
            s[AVLinearPCMBitDepthKey] = NSNumber(value: d.mBitsPerChannel)
            s[AVLinearPCMIsFloatKey] = NSNumber(value: d.mFormatFlags & kAudioFormatFlagIsFloat != 0)
            s[AVLinearPCMIsBigEndianKey] = NSNumber(value: d.mFormatFlags & kAudioFormatFlagIsBigEndian != 0)
            s[AVLinearPCMIsNonInterleaved] = NSNumber(value: d.mFormatFlags & kAudioFormatFlagIsNonInterleaved != 0)
        }
        if let layout = channelLayout, d.mChannelsPerFrame > 2 { s[AVChannelLayoutKey] = Data(layout.bytes) }
        return s
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? AVAudioFormat else { return false }
        if other === self { return true }
        let a = asbd.pointee, b = other.asbd.pointee
        guard a == b else { return false }
        if a.mChannelsPerFrame > 2 { return channelLayout == other.channelLayout }
        return true
    }

    open override var hash: Int { Int(asbd.pointee.mSampleRate) ^ Int(asbd.pointee.mChannelsPerFrame) << 20 ^ Int(commonFormat.rawValue) }

    open override var description: String {
        let d = asbd.pointee
        let kind: String
        switch commonFormat {
        case .pcmFormatFloat32: kind = "Float32"
        case .pcmFormatFloat64: kind = "Float64"
        case .pcmFormatInt16: kind = "Int16"
        case .pcmFormatInt32: kind = "Int32"
        case .otherFormat: kind = d.mFormatID == kAudioFormatLinearPCM ? "\(d.mBitsPerChannel)-bit PCM" : "'\(_fourCC(d.mFormatID))'"
        }
        return "<AVAudioFormat: \(d.mChannelsPerFrame) ch, \(Int(d.mSampleRate)) Hz, \(kind)\(isInterleaved ? ", interleaved" : ", deinterleaved")>"
    }
}

func _fourCC(_ code: UInt32) -> String {
    let bytes = [24, 16, 8, 0].map { UInt8((code >> UInt32($0)) & 0xFF) }
    return String(decoding: bytes, as: UTF8.self)
}

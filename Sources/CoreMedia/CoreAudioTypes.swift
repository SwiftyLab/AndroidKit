// The Core Audio types CoreMedia and AVFoundation's audio classes share (iOS's CoreAudioTypes module, which
// CoreMedia re-exports): stream and packet descriptions, buffer lists, channel layouts and time stamps, laid out as
// the C structures are, so code that walks a buffer list with pointers works the same. Pure Swift.
import Foundation
#if canImport(Android)
import Android
#endif

public typealias AudioFormatID = UInt32
public typealias AudioFormatFlags = UInt32
public typealias AudioChannelLabel = UInt32
public typealias AudioChannelLayoutTag = UInt32
@available(*, deprecated, message: "Use Float32 samples")
public typealias AudioSampleType = Int16
@available(*, deprecated, message: "Use Float32 samples")
public typealias AudioUnitSampleType = Int32

/// The format of a stream of audio: linear PCM or an encoded format, with its rate, packet and frame sizes.
public struct AudioStreamBasicDescription: Equatable, Sendable {
    public var mSampleRate: Float64
    public var mFormatID: AudioFormatID
    public var mFormatFlags: AudioFormatFlags
    public var mBytesPerPacket: UInt32
    public var mFramesPerPacket: UInt32
    public var mBytesPerFrame: UInt32
    public var mChannelsPerFrame: UInt32
    public var mBitsPerChannel: UInt32
    public var mReserved: UInt32

    public init() {
        self.init(mSampleRate: 0, mFormatID: 0, mFormatFlags: 0, mBytesPerPacket: 0, mFramesPerPacket: 0, mBytesPerFrame: 0,
                  mChannelsPerFrame: 0, mBitsPerChannel: 0, mReserved: 0)
    }

    public init(mSampleRate: Float64, mFormatID: AudioFormatID, mFormatFlags: AudioFormatFlags, mBytesPerPacket: UInt32,
                mFramesPerPacket: UInt32, mBytesPerFrame: UInt32, mChannelsPerFrame: UInt32, mBitsPerChannel: UInt32,
                mReserved: UInt32) {
        self.mSampleRate = mSampleRate
        self.mFormatID = mFormatID
        self.mFormatFlags = mFormatFlags
        self.mBytesPerPacket = mBytesPerPacket
        self.mFramesPerPacket = mFramesPerPacket
        self.mBytesPerFrame = mBytesPerFrame
        self.mChannelsPerFrame = mChannelsPerFrame
        self.mBitsPerChannel = mBitsPerChannel
        self.mReserved = mReserved
    }
}

/// Where one packet of variable-size encoded audio is in a buffer.
public struct AudioStreamPacketDescription: Equatable, Sendable {
    public var mStartOffset: Int64
    public var mVariableFramesInPacket: UInt32
    public var mDataByteSize: UInt32

    public init() { self.init(mStartOffset: 0, mVariableFramesInPacket: 0, mDataByteSize: 0) }

    public init(mStartOffset: Int64, mVariableFramesInPacket: UInt32, mDataByteSize: UInt32) {
        self.mStartOffset = mStartOffset
        self.mVariableFramesInPacket = mVariableFramesInPacket
        self.mDataByteSize = mDataByteSize
    }
}

/// Whether a packet can be decoded on its own, and how many before it a decoder needs.
public struct AudioStreamPacketDependencyDescription: Equatable, Sendable {
    public var mIsIndependentlyDecodable: UInt32
    public var mPreRollCount: UInt32
    public var mFlags: UInt32
    public var mReserved: UInt32

    public init() { self.init(mIsIndependentlyDecodable: 0, mPreRollCount: 0, mFlags: 0, mReserved: 0) }

    public init(mIsIndependentlyDecodable: UInt32, mPreRollCount: UInt32, mFlags: UInt32, mReserved: UInt32) {
        self.mIsIndependentlyDecodable = mIsIndependentlyDecodable
        self.mPreRollCount = mPreRollCount
        self.mFlags = mFlags
        self.mReserved = mReserved
    }
}

/// One buffer of audio: its channels (interleaved) and bytes.
public struct AudioBuffer: @unchecked Sendable {
    public var mNumberChannels: UInt32
    public var mDataByteSize: UInt32
    public var mData: UnsafeMutableRawPointer?

    public init() { self.init(mNumberChannels: 0, mDataByteSize: 0, mData: nil) }

    public init(mNumberChannels: UInt32, mDataByteSize: UInt32, mData: UnsafeMutableRawPointer?) {
        self.mNumberChannels = mNumberChannels
        self.mDataByteSize = mDataByteSize
        self.mData = mData
    }
}

extension AudioBuffer {
    /// A buffer over typed memory, with its byte size.
    public init<Element>(_ typedBuffer: UnsafeMutableBufferPointer<Element>, numberOfChannels: Int) {
        self.init(mNumberChannels: UInt32(numberOfChannels), mDataByteSize: UInt32(typedBuffer.count * MemoryLayout<Element>.stride),
                  mData: UnsafeMutableRawPointer(typedBuffer.baseAddress))
    }
}

/// A count of buffers followed by that many `AudioBuffer`s: `mBuffers` is the first, and the others follow it in
/// memory, as in C. Make lists of more than one buffer with `AudioBufferList.allocate(maximumBuffers:)`.
public struct AudioBufferList: @unchecked Sendable {
    public var mNumberBuffers: UInt32
    public var mBuffers: AudioBuffer

    public init() { self.init(mNumberBuffers: 0, mBuffers: AudioBuffer()) }

    public init(mNumberBuffers: UInt32, mBuffers: AudioBuffer) {
        self.mNumberBuffers = mNumberBuffers
        self.mBuffers = mBuffers
    }
}

extension AudioBufferList {
    /// The bytes a list of this many buffers takes.
    public static func sizeInBytes(maximumBuffers: Int) -> Int {
        precondition(maximumBuffers >= 1, "AudioBufferList should contain at least one AudioBuffer")
        return MemoryLayout<AudioBufferList>.size + (maximumBuffers - 1) * MemoryLayout<AudioBuffer>.stride
    }

    /// Allocates a list with room for this many buffers (free it with `free` or the pointer's `unsafeMutablePointer`).
    public static func allocate(maximumBuffers: Int) -> UnsafeMutableAudioBufferListPointer {
        let size = sizeInBytes(maximumBuffers: maximumBuffers)
        let raw = calloc(size, 1)!
        let list = raw.bindMemory(to: AudioBufferList.self, capacity: 1)
        list.pointee.mNumberBuffers = UInt32(maximumBuffers)
        return UnsafeMutableAudioBufferListPointer(list)
    }
}

/// The buffers of an `AudioBufferList` as a collection, reading and writing the list's memory.
public struct UnsafeMutableAudioBufferListPointer: MutableCollection, RandomAccessCollection, @unchecked Sendable {
    public var unsafeMutablePointer: UnsafeMutablePointer<AudioBufferList>
    public var unsafePointer: UnsafePointer<AudioBufferList> { UnsafePointer(unsafeMutablePointer) }

    public init(_ p: UnsafeMutablePointer<AudioBufferList>) { unsafeMutablePointer = p }

    public init?(_ p: UnsafeMutablePointer<AudioBufferList>?) {
        guard let p else { return nil }
        unsafeMutablePointer = p
    }

    /// The number of buffers (`mNumberBuffers`).
    public var count: Int {
        get { Int(unsafeMutablePointer.pointee.mNumberBuffers) }
        nonmutating set { unsafeMutablePointer.pointee.mNumberBuffers = UInt32(newValue) }
    }

    private var _first: UnsafeMutablePointer<AudioBuffer> {
        let offset = MemoryLayout<AudioBufferList>.offset(of: \AudioBufferList.mBuffers)!
        return (UnsafeMutableRawPointer(unsafeMutablePointer) + offset).assumingMemoryBound(to: AudioBuffer.self)
    }

    public var startIndex: Int { 0 }
    public var endIndex: Int { count }

    public subscript(index: Int) -> AudioBuffer {
        get {
            precondition(index >= 0 && index < count, "subscript index out of range")
            return (_first + index).pointee
        }
        nonmutating set {
            precondition(index >= 0 && index < count, "subscript index out of range")
            (_first + index).pointee = newValue
        }
    }
}

public struct AudioChannelBitmap: OptionSet, Sendable {
    public let rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }
    public static var bit_Left: AudioChannelBitmap { .init(rawValue: 1 << 0) }
    public static var bit_Right: AudioChannelBitmap { .init(rawValue: 1 << 1) }
    public static var bit_Center: AudioChannelBitmap { .init(rawValue: 1 << 2) }
    public static var bit_LFEScreen: AudioChannelBitmap { .init(rawValue: 1 << 3) }
    public static var bit_LeftSurround: AudioChannelBitmap { .init(rawValue: 1 << 4) }
    public static var bit_RightSurround: AudioChannelBitmap { .init(rawValue: 1 << 5) }
    public static var bit_LeftCenter: AudioChannelBitmap { .init(rawValue: 1 << 6) }
    public static var bit_RightCenter: AudioChannelBitmap { .init(rawValue: 1 << 7) }
    public static var bit_CenterSurround: AudioChannelBitmap { .init(rawValue: 1 << 8) }
    public static var bit_LeftSurroundDirect: AudioChannelBitmap { .init(rawValue: 1 << 9) }
    public static var bit_RightSurroundDirect: AudioChannelBitmap { .init(rawValue: 1 << 10) }
    public static var bit_TopCenterSurround: AudioChannelBitmap { .init(rawValue: 1 << 11) }
    public static var bit_VerticalHeightLeft: AudioChannelBitmap { .init(rawValue: 1 << 12) }
    public static var bit_VerticalHeightCenter: AudioChannelBitmap { .init(rawValue: 1 << 13) }
    public static var bit_VerticalHeightRight: AudioChannelBitmap { .init(rawValue: 1 << 14) }
    public static var bit_TopBackLeft: AudioChannelBitmap { .init(rawValue: 1 << 15) }
    public static var bit_TopBackCenter: AudioChannelBitmap { .init(rawValue: 1 << 16) }
    public static var bit_TopBackRight: AudioChannelBitmap { .init(rawValue: 1 << 17) }
    public static var bit_LeftTopFront: AudioChannelBitmap { .bit_VerticalHeightLeft }
    public static var bit_CenterTopFront: AudioChannelBitmap { .bit_VerticalHeightCenter }
    public static var bit_RightTopFront: AudioChannelBitmap { .bit_VerticalHeightRight }
    public static var bit_LeftTopMiddle: AudioChannelBitmap { .init(rawValue: 1 << 21) }
    public static var bit_CenterTopMiddle: AudioChannelBitmap { .bit_TopCenterSurround }
    public static var bit_RightTopMiddle: AudioChannelBitmap { .init(rawValue: 1 << 23) }
    public static var bit_LeftTopRear: AudioChannelBitmap { .init(rawValue: 1 << 24) }
    public static var bit_CenterTopRear: AudioChannelBitmap { .init(rawValue: 1 << 25) }
    public static var bit_RightTopRear: AudioChannelBitmap { .init(rawValue: 1 << 26) }
}

public struct AudioChannelFlags: OptionSet, Sendable {
    public let rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }
    public static var rectangularCoordinates: AudioChannelFlags { .init(rawValue: 1) }
    public static var sphericalCoordinates: AudioChannelFlags { .init(rawValue: 2) }
    public static var meters: AudioChannelFlags { .init(rawValue: 4) }
}

public enum AudioChannelCoordinateIndex: UInt32, Sendable {
    case coordinates_LeftRight = 0
    case coordinates_BackFront = 1
    case coordinates_DownUp = 2
    public static var coordinates_Azimuth: AudioChannelCoordinateIndex { .coordinates_LeftRight }
    public static var coordinates_Elevation: AudioChannelCoordinateIndex { .coordinates_BackFront }
    public static var coordinates_Distance: AudioChannelCoordinateIndex { .coordinates_DownUp }
}

/// What one channel carries, and where its speaker is.
public struct AudioChannelDescription: Sendable {
    public var mChannelLabel: AudioChannelLabel
    public var mChannelFlags: AudioChannelFlags
    public var mCoordinates: (Float32, Float32, Float32)

    public init() { self.init(mChannelLabel: 0, mChannelFlags: [], mCoordinates: (0, 0, 0)) }

    public init(mChannelLabel: AudioChannelLabel, mChannelFlags: AudioChannelFlags, mCoordinates: (Float32, Float32, Float32)) {
        self.mChannelLabel = mChannelLabel
        self.mChannelFlags = mChannelFlags
        self.mCoordinates = mCoordinates
    }
}

/// A channel layout: a tag naming a standard one, a bitmap of speakers, or descriptions (the first is
/// `mChannelDescriptions`; the others follow it in memory, as in C).
public struct AudioChannelLayout: Sendable {
    public var mChannelLayoutTag: AudioChannelLayoutTag
    public var mChannelBitmap: AudioChannelBitmap
    public var mNumberChannelDescriptions: UInt32
    public var mChannelDescriptions: AudioChannelDescription

    public init() { self.init(mChannelLayoutTag: 0, mChannelBitmap: [], mNumberChannelDescriptions: 0, mChannelDescriptions: AudioChannelDescription()) }

    public init(mChannelLayoutTag: AudioChannelLayoutTag, mChannelBitmap: AudioChannelBitmap, mNumberChannelDescriptions: UInt32,
                mChannelDescriptions: AudioChannelDescription) {
        self.mChannelLayoutTag = mChannelLayoutTag
        self.mChannelBitmap = mChannelBitmap
        self.mNumberChannelDescriptions = mNumberChannelDescriptions
        self.mChannelDescriptions = mChannelDescriptions
    }
}

/// The number of channels a layout tag names (its low 16 bits).
public func AudioChannelLayoutTag_GetNumberOfChannels(_ inLayoutTag: AudioChannelLayoutTag) -> UInt32 { inLayoutTag & 0xFFFF }

public enum SMPTETimeType: UInt32, Sendable {
    case type24 = 0, type25 = 1, type30Drop = 2, type30 = 3, type2997 = 4, type2997Drop = 5, type60 = 6, type5994 = 7
    case type60Drop = 8, type5994Drop = 9, type50 = 10, type2398 = 11
}

public struct SMPTETimeFlags: OptionSet, Sendable {
    public let rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }
    public static var valid: SMPTETimeFlags { .init(rawValue: 1) }
    public static var running: SMPTETimeFlags { .init(rawValue: 2) }
}

public struct SMPTETime: Sendable {
    public var mSubframes: Int16
    public var mSubframeDivisor: Int16
    public var mCounter: UInt32
    public var mType: SMPTETimeType
    public var mFlags: SMPTETimeFlags
    public var mHours: Int16
    public var mMinutes: Int16
    public var mSeconds: Int16
    public var mFrames: Int16

    public init() {
        self.init(mSubframes: 0, mSubframeDivisor: 0, mCounter: 0, mType: .type24, mFlags: [], mHours: 0, mMinutes: 0, mSeconds: 0, mFrames: 0)
    }

    public init(mSubframes: Int16, mSubframeDivisor: Int16, mCounter: UInt32, mType: SMPTETimeType, mFlags: SMPTETimeFlags,
                mHours: Int16, mMinutes: Int16, mSeconds: Int16, mFrames: Int16) {
        self.mSubframes = mSubframes
        self.mSubframeDivisor = mSubframeDivisor
        self.mCounter = mCounter
        self.mType = mType
        self.mFlags = mFlags
        self.mHours = mHours
        self.mMinutes = mMinutes
        self.mSeconds = mSeconds
        self.mFrames = mFrames
    }
}

public struct AudioTimeStampFlags: OptionSet, Sendable {
    public let rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }
    public static var sampleTimeValid: AudioTimeStampFlags { .init(rawValue: 1) }
    public static var hostTimeValid: AudioTimeStampFlags { .init(rawValue: 2) }
    public static var rateScalarValid: AudioTimeStampFlags { .init(rawValue: 4) }
    public static var wordClockTimeValid: AudioTimeStampFlags { .init(rawValue: 8) }
    public static var smpteTimeValid: AudioTimeStampFlags { .init(rawValue: 16) }
    public static var sampleHostTimeValid: AudioTimeStampFlags { [.sampleTimeValid, .hostTimeValid] }
}

/// A time in several clocks: the sample time, the host time and the rate between them.
public struct AudioTimeStamp: Sendable {
    public var mSampleTime: Float64
    public var mHostTime: UInt64
    public var mRateScalar: Float64
    public var mWordClockTime: UInt64
    public var mSMPTETime: SMPTETime
    public var mFlags: AudioTimeStampFlags
    public var mReserved: UInt32

    public init() {
        self.init(mSampleTime: 0, mHostTime: 0, mRateScalar: 0, mWordClockTime: 0, mSMPTETime: SMPTETime(), mFlags: [], mReserved: 0)
    }

    public init(mSampleTime: Float64, mHostTime: UInt64, mRateScalar: Float64, mWordClockTime: UInt64, mSMPTETime: SMPTETime,
                mFlags: AudioTimeStampFlags, mReserved: UInt32) {
        self.mSampleTime = mSampleTime
        self.mHostTime = mHostTime
        self.mRateScalar = mRateScalar
        self.mWordClockTime = mWordClockTime
        self.mSMPTETime = mSMPTETime
        self.mFlags = mFlags
        self.mReserved = mReserved
    }
}

public struct AudioValueRange: Equatable, Sendable {
    public var mMinimum: Float64
    public var mMaximum: Float64
    public init() { self.init(mMinimum: 0, mMaximum: 0) }
    public init(mMinimum: Float64, mMaximum: Float64) {
        self.mMinimum = mMinimum
        self.mMaximum = mMaximum
    }
}

public struct AudioValueTranslation: @unchecked Sendable {
    public var mInputData: UnsafeMutableRawPointer
    public var mInputDataSize: UInt32
    public var mOutputData: UnsafeMutableRawPointer
    public var mOutputDataSize: UInt32
    public init(mInputData: UnsafeMutableRawPointer, mInputDataSize: UInt32, mOutputData: UnsafeMutableRawPointer, mOutputDataSize: UInt32) {
        self.mInputData = mInputData
        self.mInputDataSize = mInputDataSize
        self.mOutputData = mOutputData
        self.mOutputDataSize = mOutputDataSize
    }
}

public struct AudioClassDescription: Equatable, Sendable {
    public var mType: OSType
    public var mSubType: OSType
    public var mManufacturer: OSType
    public init() { self.init(mType: 0, mSubType: 0, mManufacturer: 0) }
    public init(mType: OSType, mSubType: OSType, mManufacturer: OSType) {
        self.mType = mType
        self.mSubType = mSubType
        self.mManufacturer = mManufacturer
    }
}

public struct AudioFormatListItem: Equatable, Sendable {
    public var mASBD: AudioStreamBasicDescription
    public var mChannelLayoutTag: AudioChannelLayoutTag
    public init() { self.init(mASBD: AudioStreamBasicDescription(), mChannelLayoutTag: 0) }
    public init(mASBD: AudioStreamBasicDescription, mChannelLayoutTag: AudioChannelLayoutTag) {
        self.mASBD = mASBD
        self.mChannelLayoutTag = mChannelLayoutTag
    }
}

public enum MPEG4ObjectID: Int, Sendable {
    case aac_Main = 1, AAC_LC = 2, AAC_SSR = 3, AAC_LTP = 4, AAC_SBR = 5, aac_Scalable = 6, twinVQ = 7, CELP = 8, HVXC = 9
}

// MARK: Constants

public let kAppleLosslessFormatFlag_16BitSourceData: AudioFormatFlags = 1
public let kAppleLosslessFormatFlag_20BitSourceData: AudioFormatFlags = 2
public let kAppleLosslessFormatFlag_24BitSourceData: AudioFormatFlags = 3
public let kAppleLosslessFormatFlag_32BitSourceData: AudioFormatFlags = 4
public let kAudioChannelLabel_Ambisonic_W: AudioChannelLabel = 200
public let kAudioChannelLabel_Ambisonic_X: AudioChannelLabel = 201
public let kAudioChannelLabel_Ambisonic_Y: AudioChannelLabel = 202
public let kAudioChannelLabel_Ambisonic_Z: AudioChannelLabel = 203
public let kAudioChannelLabel_BeginReserved: AudioChannelLabel = 4026531840
public let kAudioChannelLabel_BinauralLeft: AudioChannelLabel = 208
public let kAudioChannelLabel_BinauralRight: AudioChannelLabel = 209
public let kAudioChannelLabel_Center: AudioChannelLabel = 3
public let kAudioChannelLabel_CenterBottom: AudioChannelLabel = 59
public let kAudioChannelLabel_CenterSurround: AudioChannelLabel = 9
public let kAudioChannelLabel_CenterSurroundDirect: AudioChannelLabel = 44
public let kAudioChannelLabel_CenterTopFront: AudioChannelLabel = 14
public let kAudioChannelLabel_CenterTopMiddle: AudioChannelLabel = 12
public let kAudioChannelLabel_CenterTopRear: AudioChannelLabel = 53
public let kAudioChannelLabel_ClickTrack: AudioChannelLabel = 304
public let kAudioChannelLabel_DialogCentricMix: AudioChannelLabel = 43
public let kAudioChannelLabel_Discrete: AudioChannelLabel = 400
public let kAudioChannelLabel_Discrete_0: AudioChannelLabel = 65536
public let kAudioChannelLabel_Discrete_1: AudioChannelLabel = 65537
public let kAudioChannelLabel_Discrete_10: AudioChannelLabel = 65546
public let kAudioChannelLabel_Discrete_11: AudioChannelLabel = 65547
public let kAudioChannelLabel_Discrete_12: AudioChannelLabel = 65548
public let kAudioChannelLabel_Discrete_13: AudioChannelLabel = 65549
public let kAudioChannelLabel_Discrete_14: AudioChannelLabel = 65550
public let kAudioChannelLabel_Discrete_15: AudioChannelLabel = 65551
public let kAudioChannelLabel_Discrete_2: AudioChannelLabel = 65538
public let kAudioChannelLabel_Discrete_3: AudioChannelLabel = 65539
public let kAudioChannelLabel_Discrete_4: AudioChannelLabel = 65540
public let kAudioChannelLabel_Discrete_5: AudioChannelLabel = 65541
public let kAudioChannelLabel_Discrete_6: AudioChannelLabel = 65542
public let kAudioChannelLabel_Discrete_65535: AudioChannelLabel = 131071
public let kAudioChannelLabel_Discrete_7: AudioChannelLabel = 65543
public let kAudioChannelLabel_Discrete_8: AudioChannelLabel = 65544
public let kAudioChannelLabel_Discrete_9: AudioChannelLabel = 65545
public let kAudioChannelLabel_EndReserved: AudioChannelLabel = 4294967294
public let kAudioChannelLabel_ForeignLanguage: AudioChannelLabel = 305
public let kAudioChannelLabel_HOA_ACN: AudioChannelLabel = 500
public let kAudioChannelLabel_HOA_ACN_0: AudioChannelLabel = 131072
public let kAudioChannelLabel_HOA_ACN_1: AudioChannelLabel = 131073
public let kAudioChannelLabel_HOA_ACN_10: AudioChannelLabel = 131082
public let kAudioChannelLabel_HOA_ACN_11: AudioChannelLabel = 131083
public let kAudioChannelLabel_HOA_ACN_12: AudioChannelLabel = 131084
public let kAudioChannelLabel_HOA_ACN_13: AudioChannelLabel = 131085
public let kAudioChannelLabel_HOA_ACN_14: AudioChannelLabel = 131086
public let kAudioChannelLabel_HOA_ACN_15: AudioChannelLabel = 131087
public let kAudioChannelLabel_HOA_ACN_2: AudioChannelLabel = 131074
public let kAudioChannelLabel_HOA_ACN_3: AudioChannelLabel = 131075
public let kAudioChannelLabel_HOA_ACN_4: AudioChannelLabel = 131076
public let kAudioChannelLabel_HOA_ACN_5: AudioChannelLabel = 131077
public let kAudioChannelLabel_HOA_ACN_6: AudioChannelLabel = 131078
public let kAudioChannelLabel_HOA_ACN_65024: AudioChannelLabel = 196096
public let kAudioChannelLabel_HOA_ACN_7: AudioChannelLabel = 131079
public let kAudioChannelLabel_HOA_ACN_8: AudioChannelLabel = 131080
public let kAudioChannelLabel_HOA_ACN_9: AudioChannelLabel = 131081
public let kAudioChannelLabel_HOA_N3D: AudioChannelLabel = 196608
public let kAudioChannelLabel_HOA_SN3D: AudioChannelLabel = 131072
public let kAudioChannelLabel_Haptic: AudioChannelLabel = 45
public let kAudioChannelLabel_HeadphonesLeft: AudioChannelLabel = 301
public let kAudioChannelLabel_HeadphonesRight: AudioChannelLabel = 302
public let kAudioChannelLabel_HearingImpaired: AudioChannelLabel = 40
public let kAudioChannelLabel_LFE2: AudioChannelLabel = 37
public let kAudioChannelLabel_LFE3: AudioChannelLabel = 62
public let kAudioChannelLabel_LFEScreen: AudioChannelLabel = 4
public let kAudioChannelLabel_Left: AudioChannelLabel = 1
public let kAudioChannelLabel_LeftBackSurround: AudioChannelLabel = 63
public let kAudioChannelLabel_LeftBottom: AudioChannelLabel = 57
public let kAudioChannelLabel_LeftCenter: AudioChannelLabel = 7
public let kAudioChannelLabel_LeftEdgeOfScreen: AudioChannelLabel = 65
public let kAudioChannelLabel_LeftSideSurround: AudioChannelLabel = 55
public let kAudioChannelLabel_LeftSurround: AudioChannelLabel = 5
public let kAudioChannelLabel_LeftSurroundDirect: AudioChannelLabel = 10
public let kAudioChannelLabel_LeftTopFront: AudioChannelLabel = 13
public let kAudioChannelLabel_LeftTopMiddle: AudioChannelLabel = 49
public let kAudioChannelLabel_LeftTopRear: AudioChannelLabel = 52
public let kAudioChannelLabel_LeftTopSurround: AudioChannelLabel = 60
public let kAudioChannelLabel_LeftTotal: AudioChannelLabel = 38
public let kAudioChannelLabel_LeftWide: AudioChannelLabel = 35
public let kAudioChannelLabel_MS_Mid: AudioChannelLabel = 204
public let kAudioChannelLabel_MS_Side: AudioChannelLabel = 205
public let kAudioChannelLabel_Mono: AudioChannelLabel = 42
public let kAudioChannelLabel_Narration: AudioChannelLabel = 41
public let kAudioChannelLabel_Object: AudioChannelLabel = 262144
public let kAudioChannelLabel_RearSurroundLeft: AudioChannelLabel = 33
public let kAudioChannelLabel_RearSurroundRight: AudioChannelLabel = 34
public let kAudioChannelLabel_Right: AudioChannelLabel = 2
public let kAudioChannelLabel_RightBackSurround: AudioChannelLabel = 64
public let kAudioChannelLabel_RightBottom: AudioChannelLabel = 58
public let kAudioChannelLabel_RightCenter: AudioChannelLabel = 8
public let kAudioChannelLabel_RightEdgeOfScreen: AudioChannelLabel = 66
public let kAudioChannelLabel_RightSideSurround: AudioChannelLabel = 56
public let kAudioChannelLabel_RightSurround: AudioChannelLabel = 6
public let kAudioChannelLabel_RightSurroundDirect: AudioChannelLabel = 11
public let kAudioChannelLabel_RightTopFront: AudioChannelLabel = 15
public let kAudioChannelLabel_RightTopMiddle: AudioChannelLabel = 51
public let kAudioChannelLabel_RightTopRear: AudioChannelLabel = 54
public let kAudioChannelLabel_RightTopSurround: AudioChannelLabel = 61
public let kAudioChannelLabel_RightTotal: AudioChannelLabel = 39
public let kAudioChannelLabel_RightWide: AudioChannelLabel = 36
public let kAudioChannelLabel_TopBackCenter: AudioChannelLabel = 17
public let kAudioChannelLabel_TopBackLeft: AudioChannelLabel = 16
public let kAudioChannelLabel_TopBackRight: AudioChannelLabel = 18
public let kAudioChannelLabel_TopCenterSurround: AudioChannelLabel = 12
public let kAudioChannelLabel_Unknown: AudioChannelLabel = 4294967295
public let kAudioChannelLabel_Unused: AudioChannelLabel = 0
public let kAudioChannelLabel_UseCoordinates: AudioChannelLabel = 100
public let kAudioChannelLabel_VerticalHeightCenter: AudioChannelLabel = 14
public let kAudioChannelLabel_VerticalHeightLeft: AudioChannelLabel = 13
public let kAudioChannelLabel_VerticalHeightRight: AudioChannelLabel = 15
public let kAudioChannelLabel_XY_X: AudioChannelLabel = 206
public let kAudioChannelLabel_XY_Y: AudioChannelLabel = 207
public let kAudioChannelLayoutTag_AAC_3_0: AudioChannelLayoutTag = 7471107
public let kAudioChannelLayoutTag_AAC_4_0: AudioChannelLayoutTag = 7602180
public let kAudioChannelLayoutTag_AAC_5_0: AudioChannelLayoutTag = 7864325
public let kAudioChannelLayoutTag_AAC_5_1: AudioChannelLayoutTag = 8126470
public let kAudioChannelLayoutTag_AAC_6_0: AudioChannelLayoutTag = 9240582
public let kAudioChannelLayoutTag_AAC_6_1: AudioChannelLayoutTag = 9306119
public let kAudioChannelLayoutTag_AAC_7_0: AudioChannelLayoutTag = 9371655
public let kAudioChannelLayoutTag_AAC_7_1: AudioChannelLayoutTag = 8323080
public let kAudioChannelLayoutTag_AAC_7_1_B: AudioChannelLayoutTag = 11993096
public let kAudioChannelLayoutTag_AAC_7_1_C: AudioChannelLayoutTag = 12058632
public let kAudioChannelLayoutTag_AAC_Octagonal: AudioChannelLayoutTag = 9437192
public let kAudioChannelLayoutTag_AAC_Quadraphonic: AudioChannelLayoutTag = 7077892
public let kAudioChannelLayoutTag_AC3_1_0_1: AudioChannelLayoutTag = 9764866
public let kAudioChannelLayoutTag_AC3_2_1_1: AudioChannelLayoutTag = 10027012
public let kAudioChannelLayoutTag_AC3_3_0: AudioChannelLayoutTag = 9830403
public let kAudioChannelLayoutTag_AC3_3_0_1: AudioChannelLayoutTag = 9961476
public let kAudioChannelLayoutTag_AC3_3_1: AudioChannelLayoutTag = 9895940
public let kAudioChannelLayoutTag_AC3_3_1_1: AudioChannelLayoutTag = 10092549
public let kAudioChannelLayoutTag_Ambisonic_B_Format: AudioChannelLayoutTag = 7012356
public let kAudioChannelLayoutTag_Atmos_5_1_2: AudioChannelLayoutTag = 12713992
public let kAudioChannelLayoutTag_Atmos_5_1_4: AudioChannelLayoutTag = 12779530
public let kAudioChannelLayoutTag_Atmos_7_1_2: AudioChannelLayoutTag = 12845066
public let kAudioChannelLayoutTag_Atmos_7_1_4: AudioChannelLayoutTag = 12582924
public let kAudioChannelLayoutTag_Atmos_9_1_6: AudioChannelLayoutTag = 12648464
public let kAudioChannelLayoutTag_AudioUnit_4: AudioChannelLayoutTag = 7077892
public let kAudioChannelLayoutTag_AudioUnit_5: AudioChannelLayoutTag = 7143429
public let kAudioChannelLayoutTag_AudioUnit_5_0: AudioChannelLayoutTag = 7733253
public let kAudioChannelLayoutTag_AudioUnit_5_1: AudioChannelLayoutTag = 7929862
public let kAudioChannelLayoutTag_AudioUnit_6: AudioChannelLayoutTag = 7208966
public let kAudioChannelLayoutTag_AudioUnit_6_0: AudioChannelLayoutTag = 9109510
public let kAudioChannelLayoutTag_AudioUnit_6_1: AudioChannelLayoutTag = 8192007
public let kAudioChannelLayoutTag_AudioUnit_7_0: AudioChannelLayoutTag = 9175047
public let kAudioChannelLayoutTag_AudioUnit_7_0_Front: AudioChannelLayoutTag = 9699335
public let kAudioChannelLayoutTag_AudioUnit_7_1: AudioChannelLayoutTag = 8388616
public let kAudioChannelLayoutTag_AudioUnit_7_1_Front: AudioChannelLayoutTag = 8257544
public let kAudioChannelLayoutTag_AudioUnit_8: AudioChannelLayoutTag = 7274504
public let kAudioChannelLayoutTag_BeginReserved: AudioChannelLayoutTag = 4026531840
public let kAudioChannelLayoutTag_Binaural: AudioChannelLayoutTag = 6946818
public let kAudioChannelLayoutTag_CICP_1: AudioChannelLayoutTag = 6553601
public let kAudioChannelLayoutTag_CICP_10: AudioChannelLayoutTag = 8650756
public let kAudioChannelLayoutTag_CICP_11: AudioChannelLayoutTag = 8192007
public let kAudioChannelLayoutTag_CICP_12: AudioChannelLayoutTag = 8388616
public let kAudioChannelLayoutTag_CICP_13: AudioChannelLayoutTag = 13369368
public let kAudioChannelLayoutTag_CICP_14: AudioChannelLayoutTag = 13434888
public let kAudioChannelLayoutTag_CICP_15: AudioChannelLayoutTag = 13500428
public let kAudioChannelLayoutTag_CICP_16: AudioChannelLayoutTag = 13565962
public let kAudioChannelLayoutTag_CICP_17: AudioChannelLayoutTag = 13631500
public let kAudioChannelLayoutTag_CICP_18: AudioChannelLayoutTag = 13697038
public let kAudioChannelLayoutTag_CICP_19: AudioChannelLayoutTag = 13762572
public let kAudioChannelLayoutTag_CICP_2: AudioChannelLayoutTag = 6619138
public let kAudioChannelLayoutTag_CICP_20: AudioChannelLayoutTag = 13828110
public let kAudioChannelLayoutTag_CICP_3: AudioChannelLayoutTag = 7405571
public let kAudioChannelLayoutTag_CICP_4: AudioChannelLayoutTag = 7536644
public let kAudioChannelLayoutTag_CICP_5: AudioChannelLayoutTag = 7667717
public let kAudioChannelLayoutTag_CICP_6: AudioChannelLayoutTag = 7929862
public let kAudioChannelLayoutTag_CICP_7: AudioChannelLayoutTag = 8323080
public let kAudioChannelLayoutTag_CICP_9: AudioChannelLayoutTag = 8585219
public let kAudioChannelLayoutTag_Cube: AudioChannelLayoutTag = 7340040
public let kAudioChannelLayoutTag_DTS_3_1: AudioChannelLayoutTag = 11010052
public let kAudioChannelLayoutTag_DTS_4_1: AudioChannelLayoutTag = 11075589
public let kAudioChannelLayoutTag_DTS_6_0_A: AudioChannelLayoutTag = 11141126
public let kAudioChannelLayoutTag_DTS_6_0_B: AudioChannelLayoutTag = 11206662
public let kAudioChannelLayoutTag_DTS_6_0_C: AudioChannelLayoutTag = 11272198
public let kAudioChannelLayoutTag_DTS_6_1_A: AudioChannelLayoutTag = 11337735
public let kAudioChannelLayoutTag_DTS_6_1_B: AudioChannelLayoutTag = 11403271
public let kAudioChannelLayoutTag_DTS_6_1_C: AudioChannelLayoutTag = 11468807
public let kAudioChannelLayoutTag_DTS_6_1_D: AudioChannelLayoutTag = 11927559
public let kAudioChannelLayoutTag_DTS_7_0: AudioChannelLayoutTag = 11534343
public let kAudioChannelLayoutTag_DTS_7_1: AudioChannelLayoutTag = 11599880
public let kAudioChannelLayoutTag_DTS_8_0_A: AudioChannelLayoutTag = 11665416
public let kAudioChannelLayoutTag_DTS_8_0_B: AudioChannelLayoutTag = 11730952
public let kAudioChannelLayoutTag_DTS_8_1_A: AudioChannelLayoutTag = 11796489
public let kAudioChannelLayoutTag_DTS_8_1_B: AudioChannelLayoutTag = 11862025
public let kAudioChannelLayoutTag_DVD_0: AudioChannelLayoutTag = 6553601
public let kAudioChannelLayoutTag_DVD_1: AudioChannelLayoutTag = 6619138
public let kAudioChannelLayoutTag_DVD_10: AudioChannelLayoutTag = 8912900
public let kAudioChannelLayoutTag_DVD_11: AudioChannelLayoutTag = 8978437
public let kAudioChannelLayoutTag_DVD_12: AudioChannelLayoutTag = 7929862
public let kAudioChannelLayoutTag_DVD_13: AudioChannelLayoutTag = 7536644
public let kAudioChannelLayoutTag_DVD_14: AudioChannelLayoutTag = 7667717
public let kAudioChannelLayoutTag_DVD_15: AudioChannelLayoutTag = 8912900
public let kAudioChannelLayoutTag_DVD_16: AudioChannelLayoutTag = 8978437
public let kAudioChannelLayoutTag_DVD_17: AudioChannelLayoutTag = 7929862
public let kAudioChannelLayoutTag_DVD_18: AudioChannelLayoutTag = 9043973
public let kAudioChannelLayoutTag_DVD_19: AudioChannelLayoutTag = 7733253
public let kAudioChannelLayoutTag_DVD_2: AudioChannelLayoutTag = 8585219
public let kAudioChannelLayoutTag_DVD_20: AudioChannelLayoutTag = 7995398
public let kAudioChannelLayoutTag_DVD_3: AudioChannelLayoutTag = 8650756
public let kAudioChannelLayoutTag_DVD_4: AudioChannelLayoutTag = 8716291
public let kAudioChannelLayoutTag_DVD_5: AudioChannelLayoutTag = 8781828
public let kAudioChannelLayoutTag_DVD_6: AudioChannelLayoutTag = 8847365
public let kAudioChannelLayoutTag_DVD_7: AudioChannelLayoutTag = 7405571
public let kAudioChannelLayoutTag_DVD_8: AudioChannelLayoutTag = 7536644
public let kAudioChannelLayoutTag_DVD_9: AudioChannelLayoutTag = 7667717
public let kAudioChannelLayoutTag_DiscreteInOrder: AudioChannelLayoutTag = 9633792
public let kAudioChannelLayoutTag_EAC3_6_1_A: AudioChannelLayoutTag = 10289159
public let kAudioChannelLayoutTag_EAC3_6_1_B: AudioChannelLayoutTag = 10354695
public let kAudioChannelLayoutTag_EAC3_6_1_C: AudioChannelLayoutTag = 10420231
public let kAudioChannelLayoutTag_EAC3_7_1_A: AudioChannelLayoutTag = 10485768
public let kAudioChannelLayoutTag_EAC3_7_1_B: AudioChannelLayoutTag = 10551304
public let kAudioChannelLayoutTag_EAC3_7_1_C: AudioChannelLayoutTag = 10616840
public let kAudioChannelLayoutTag_EAC3_7_1_D: AudioChannelLayoutTag = 10682376
public let kAudioChannelLayoutTag_EAC3_7_1_E: AudioChannelLayoutTag = 10747912
public let kAudioChannelLayoutTag_EAC3_7_1_F: AudioChannelLayoutTag = 10813448
public let kAudioChannelLayoutTag_EAC3_7_1_G: AudioChannelLayoutTag = 10878984
public let kAudioChannelLayoutTag_EAC3_7_1_H: AudioChannelLayoutTag = 10944520
public let kAudioChannelLayoutTag_EAC_6_0_A: AudioChannelLayoutTag = 10158086
public let kAudioChannelLayoutTag_EAC_7_0_A: AudioChannelLayoutTag = 10223623
public let kAudioChannelLayoutTag_Emagic_Default_7_1: AudioChannelLayoutTag = 8454152
public let kAudioChannelLayoutTag_EndReserved: AudioChannelLayoutTag = 4294901759
public let kAudioChannelLayoutTag_HOA_ACN_N3D: AudioChannelLayoutTag = 12517376
public let kAudioChannelLayoutTag_HOA_ACN_SN3D: AudioChannelLayoutTag = 12451840
public let kAudioChannelLayoutTag_Hexagonal: AudioChannelLayoutTag = 7208966
public let kAudioChannelLayoutTag_ITU_1_0: AudioChannelLayoutTag = 6553601
public let kAudioChannelLayoutTag_ITU_2_0: AudioChannelLayoutTag = 6619138
public let kAudioChannelLayoutTag_ITU_2_1: AudioChannelLayoutTag = 8585219
public let kAudioChannelLayoutTag_ITU_2_2: AudioChannelLayoutTag = 8650756
public let kAudioChannelLayoutTag_ITU_3_0: AudioChannelLayoutTag = 7405571
public let kAudioChannelLayoutTag_ITU_3_1: AudioChannelLayoutTag = 7536644
public let kAudioChannelLayoutTag_ITU_3_2: AudioChannelLayoutTag = 7667717
public let kAudioChannelLayoutTag_ITU_3_2_1: AudioChannelLayoutTag = 7929862
public let kAudioChannelLayoutTag_ITU_3_4_1: AudioChannelLayoutTag = 8388616
public let kAudioChannelLayoutTag_Logic_4_0_A: AudioChannelLayoutTag = 7536644
public let kAudioChannelLayoutTag_Logic_4_0_B: AudioChannelLayoutTag = 7602180
public let kAudioChannelLayoutTag_Logic_4_0_C: AudioChannelLayoutTag = 12910596
public let kAudioChannelLayoutTag_Logic_5_0_A: AudioChannelLayoutTag = 7667717
public let kAudioChannelLayoutTag_Logic_5_0_B: AudioChannelLayoutTag = 7733253
public let kAudioChannelLayoutTag_Logic_5_0_C: AudioChannelLayoutTag = 7798789
public let kAudioChannelLayoutTag_Logic_5_0_D: AudioChannelLayoutTag = 7864325
public let kAudioChannelLayoutTag_Logic_5_1_A: AudioChannelLayoutTag = 7929862
public let kAudioChannelLayoutTag_Logic_5_1_B: AudioChannelLayoutTag = 7995398
public let kAudioChannelLayoutTag_Logic_5_1_C: AudioChannelLayoutTag = 8060934
public let kAudioChannelLayoutTag_Logic_5_1_D: AudioChannelLayoutTag = 8126470
public let kAudioChannelLayoutTag_Logic_6_0_A: AudioChannelLayoutTag = 9240582
public let kAudioChannelLayoutTag_Logic_6_0_B: AudioChannelLayoutTag = 12976134
public let kAudioChannelLayoutTag_Logic_6_0_C: AudioChannelLayoutTag = 9109510
public let kAudioChannelLayoutTag_Logic_6_1_A: AudioChannelLayoutTag = 9306119
public let kAudioChannelLayoutTag_Logic_6_1_B: AudioChannelLayoutTag = 13041671
public let kAudioChannelLayoutTag_Logic_6_1_C: AudioChannelLayoutTag = 8192007
public let kAudioChannelLayoutTag_Logic_6_1_D: AudioChannelLayoutTag = 13107207
public let kAudioChannelLayoutTag_Logic_7_1_A: AudioChannelLayoutTag = 8388616
public let kAudioChannelLayoutTag_Logic_7_1_B: AudioChannelLayoutTag = 13172744
public let kAudioChannelLayoutTag_Logic_7_1_C: AudioChannelLayoutTag = 8388616
public let kAudioChannelLayoutTag_Logic_7_1_SDDS_A: AudioChannelLayoutTag = 8257544
public let kAudioChannelLayoutTag_Logic_7_1_SDDS_B: AudioChannelLayoutTag = 8323080
public let kAudioChannelLayoutTag_Logic_7_1_SDDS_C: AudioChannelLayoutTag = 8454152
public let kAudioChannelLayoutTag_Logic_Atmos_5_1_2: AudioChannelLayoutTag = 12713992
public let kAudioChannelLayoutTag_Logic_Atmos_5_1_4: AudioChannelLayoutTag = 12779530
public let kAudioChannelLayoutTag_Logic_Atmos_7_1_2: AudioChannelLayoutTag = 12845066
public let kAudioChannelLayoutTag_Logic_Atmos_7_1_4_A: AudioChannelLayoutTag = 12582924
public let kAudioChannelLayoutTag_Logic_Atmos_7_1_4_B: AudioChannelLayoutTag = 13238284
public let kAudioChannelLayoutTag_Logic_Atmos_7_1_6: AudioChannelLayoutTag = 13303822
public let kAudioChannelLayoutTag_Logic_Mono: AudioChannelLayoutTag = 6553601
public let kAudioChannelLayoutTag_Logic_Quadraphonic: AudioChannelLayoutTag = 7077892
public let kAudioChannelLayoutTag_Logic_Stereo: AudioChannelLayoutTag = 6619138
public let kAudioChannelLayoutTag_MPEG_1_0: AudioChannelLayoutTag = 6553601
public let kAudioChannelLayoutTag_MPEG_2_0: AudioChannelLayoutTag = 6619138
public let kAudioChannelLayoutTag_MPEG_3_0_A: AudioChannelLayoutTag = 7405571
public let kAudioChannelLayoutTag_MPEG_3_0_B: AudioChannelLayoutTag = 7471107
public let kAudioChannelLayoutTag_MPEG_4_0_A: AudioChannelLayoutTag = 7536644
public let kAudioChannelLayoutTag_MPEG_4_0_B: AudioChannelLayoutTag = 7602180
public let kAudioChannelLayoutTag_MPEG_5_0_A: AudioChannelLayoutTag = 7667717
public let kAudioChannelLayoutTag_MPEG_5_0_B: AudioChannelLayoutTag = 7733253
public let kAudioChannelLayoutTag_MPEG_5_0_C: AudioChannelLayoutTag = 7798789
public let kAudioChannelLayoutTag_MPEG_5_0_D: AudioChannelLayoutTag = 7864325
public let kAudioChannelLayoutTag_MPEG_5_0_E: AudioChannelLayoutTag = 14155781
public let kAudioChannelLayoutTag_MPEG_5_1_A: AudioChannelLayoutTag = 7929862
public let kAudioChannelLayoutTag_MPEG_5_1_B: AudioChannelLayoutTag = 7995398
public let kAudioChannelLayoutTag_MPEG_5_1_C: AudioChannelLayoutTag = 8060934
public let kAudioChannelLayoutTag_MPEG_5_1_D: AudioChannelLayoutTag = 8126470
public let kAudioChannelLayoutTag_MPEG_5_1_E: AudioChannelLayoutTag = 14221318
public let kAudioChannelLayoutTag_MPEG_6_1_A: AudioChannelLayoutTag = 8192007
public let kAudioChannelLayoutTag_MPEG_6_1_B: AudioChannelLayoutTag = 14286855
public let kAudioChannelLayoutTag_MPEG_7_1_A: AudioChannelLayoutTag = 8257544
public let kAudioChannelLayoutTag_MPEG_7_1_B: AudioChannelLayoutTag = 8323080
public let kAudioChannelLayoutTag_MPEG_7_1_C: AudioChannelLayoutTag = 8388616
public let kAudioChannelLayoutTag_MPEG_7_1_D: AudioChannelLayoutTag = 14352392
public let kAudioChannelLayoutTag_MatrixStereo: AudioChannelLayoutTag = 6750210
public let kAudioChannelLayoutTag_MidSide: AudioChannelLayoutTag = 6815746
public let kAudioChannelLayoutTag_Mono: AudioChannelLayoutTag = 6553601
public let kAudioChannelLayoutTag_Octagonal: AudioChannelLayoutTag = 7274504
public let kAudioChannelLayoutTag_Ogg_3_0: AudioChannelLayoutTag = 9830403
public let kAudioChannelLayoutTag_Ogg_4_0: AudioChannelLayoutTag = 12124164
public let kAudioChannelLayoutTag_Ogg_5_0: AudioChannelLayoutTag = 13893637
public let kAudioChannelLayoutTag_Ogg_5_1: AudioChannelLayoutTag = 13959174
public let kAudioChannelLayoutTag_Ogg_6_1: AudioChannelLayoutTag = 14024711
public let kAudioChannelLayoutTag_Ogg_7_1: AudioChannelLayoutTag = 14090248
public let kAudioChannelLayoutTag_Pentagonal: AudioChannelLayoutTag = 7143429
public let kAudioChannelLayoutTag_Quadraphonic: AudioChannelLayoutTag = 7077892
public let kAudioChannelLayoutTag_SMPTE_DTV: AudioChannelLayoutTag = 8519688
public let kAudioChannelLayoutTag_Stereo: AudioChannelLayoutTag = 6619138
public let kAudioChannelLayoutTag_StereoHeadphones: AudioChannelLayoutTag = 6684674
public let kAudioChannelLayoutTag_TMH_10_2_full: AudioChannelLayoutTag = 9568277
public let kAudioChannelLayoutTag_TMH_10_2_std: AudioChannelLayoutTag = 9502736
public let kAudioChannelLayoutTag_Unknown: AudioChannelLayoutTag = 4294901760
public let kAudioChannelLayoutTag_UseChannelBitmap: AudioChannelLayoutTag = 65536
public let kAudioChannelLayoutTag_UseChannelDescriptions: AudioChannelLayoutTag = 0
public let kAudioChannelLayoutTag_WAVE_2_1: AudioChannelLayoutTag = 8716291
public let kAudioChannelLayoutTag_WAVE_3_0: AudioChannelLayoutTag = 7405571
public let kAudioChannelLayoutTag_WAVE_4_0_A: AudioChannelLayoutTag = 8650756
public let kAudioChannelLayoutTag_WAVE_4_0_B: AudioChannelLayoutTag = 12124164
public let kAudioChannelLayoutTag_WAVE_5_0_A: AudioChannelLayoutTag = 7667717
public let kAudioChannelLayoutTag_WAVE_5_0_B: AudioChannelLayoutTag = 12189701
public let kAudioChannelLayoutTag_WAVE_5_1_A: AudioChannelLayoutTag = 7929862
public let kAudioChannelLayoutTag_WAVE_5_1_B: AudioChannelLayoutTag = 12255238
public let kAudioChannelLayoutTag_WAVE_6_1: AudioChannelLayoutTag = 12320775
public let kAudioChannelLayoutTag_WAVE_7_1: AudioChannelLayoutTag = 12386312
public let kAudioChannelLayoutTag_XY: AudioChannelLayoutTag = 6881282
public let kAudioFormat60958AC3: AudioFormatID = 1667326771
public let kAudioFormatAC3: AudioFormatID = 1633889587
public let kAudioFormatAES3: AudioFormatID = 1634038579
public let kAudioFormatALaw: AudioFormatID = 1634492791
public let kAudioFormatAMR: AudioFormatID = 1935764850
public let kAudioFormatAMR_WB: AudioFormatID = 1935767394
public let kAudioFormatAPAC: AudioFormatID = 1634754915
public let kAudioFormatAppleIMA4: AudioFormatID = 1768775988
public let kAudioFormatAppleLossless: AudioFormatID = 1634492771
public let kAudioFormatAudible: AudioFormatID = 1096107074
public let kAudioFormatDVIIntelIMA: AudioFormatID = 1836253201
public let kAudioFormatEnhancedAC3: AudioFormatID = 1700998451
public let kAudioFormatFLAC: AudioFormatID = 1718378851
public let kAudioFormatFlagIsAlignedHigh: AudioFormatFlags = 16
public let kAudioFormatFlagIsBigEndian: AudioFormatFlags = 2
public let kAudioFormatFlagIsFloat: AudioFormatFlags = 1
public let kAudioFormatFlagIsNonInterleaved: AudioFormatFlags = 32
public let kAudioFormatFlagIsNonMixable: AudioFormatFlags = 64
public let kAudioFormatFlagIsPacked: AudioFormatFlags = 8
public let kAudioFormatFlagIsSignedInteger: AudioFormatFlags = 4
public let kAudioFormatFlagsAreAllClear: AudioFormatFlags = 2147483648
public let kAudioFormatFlagsNativeEndian: AudioFormatFlags = 0
public let kAudioFormatFlagsNativeFloatPacked: AudioFormatFlags = 9
public let kAudioFormatLinearPCM: AudioFormatID = 1819304813
public let kAudioFormatMACE3: AudioFormatID = 1296122675
public let kAudioFormatMACE6: AudioFormatID = 1296122678
public let kAudioFormatMIDIStream: AudioFormatID = 1835623529
public let kAudioFormatMPEG4AAC: AudioFormatID = 1633772320
public let kAudioFormatMPEG4AAC_ELD: AudioFormatID = 1633772389
public let kAudioFormatMPEG4AAC_ELD_SBR: AudioFormatID = 1633772390
public let kAudioFormatMPEG4AAC_ELD_V2: AudioFormatID = 1633772391
public let kAudioFormatMPEG4AAC_HE: AudioFormatID = 1633772392
public let kAudioFormatMPEG4AAC_HE_V2: AudioFormatID = 1633772400
public let kAudioFormatMPEG4AAC_LD: AudioFormatID = 1633772396
public let kAudioFormatMPEG4AAC_Spatial: AudioFormatID = 1633772403
public let kAudioFormatMPEG4CELP: AudioFormatID = 1667591280
public let kAudioFormatMPEG4HVXC: AudioFormatID = 1752594531
public let kAudioFormatMPEG4TwinVQ: AudioFormatID = 1953986161
public let kAudioFormatMPEGD_USAC: AudioFormatID = 1970495843
public let kAudioFormatMPEGLayer1: AudioFormatID = 778924081
public let kAudioFormatMPEGLayer2: AudioFormatID = 778924082
public let kAudioFormatMPEGLayer3: AudioFormatID = 778924083
public let kAudioFormatMicrosoftGSM: AudioFormatID = 1836253233
public let kAudioFormatOpus: AudioFormatID = 1869641075
public let kAudioFormatParameterValueStream: AudioFormatID = 1634760307
public let kAudioFormatQDesign: AudioFormatID = 1363430723
public let kAudioFormatQDesign2: AudioFormatID = 1363430706
public let kAudioFormatQUALCOMM: AudioFormatID = 1365470320
public let kAudioFormatTimeCode: AudioFormatID = 1953066341
public let kAudioFormatULaw: AudioFormatID = 1970037111
public let kAudioFormatiLBC: AudioFormatID = 1768710755
public let kAudioStreamAnyRate: Float64 = 0.0
public let kAudio_BadFilePathError: OSStatus = 561017960
public let kAudio_FileNotFoundError: OSStatus = -43
public let kAudio_FilePermissionError: OSStatus = -54
public let kAudio_MemFullError: OSStatus = -108
public let kAudio_NoError: OSStatus = 0
public let kAudio_ParamError: OSStatus = -50
public let kAudio_TooManyFilesOpenError: OSStatus = -42
public let kAudio_UnimplementedError: OSStatus = -4
public let kLinearPCMFormatFlagIsAlignedHigh: AudioFormatFlags = 16
public let kLinearPCMFormatFlagIsBigEndian: AudioFormatFlags = 2
public let kLinearPCMFormatFlagIsFloat: AudioFormatFlags = 1
public let kLinearPCMFormatFlagIsNonInterleaved: AudioFormatFlags = 32
public let kLinearPCMFormatFlagIsNonMixable: AudioFormatFlags = 64
public let kLinearPCMFormatFlagIsPacked: AudioFormatFlags = 8
public let kLinearPCMFormatFlagIsSignedInteger: AudioFormatFlags = 4
public let kLinearPCMFormatFlagsAreAllClear: AudioFormatFlags = 2147483648
public let kLinearPCMFormatFlagsSampleFractionMask: AudioFormatFlags = 8064
public let kLinearPCMFormatFlagsSampleFractionShift: AudioFormatFlags = 7

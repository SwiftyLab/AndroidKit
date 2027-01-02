// CMSampleBuffer's typed sample properties: each sample's attachments as a value type over the attachment
// dictionary (the same `kCMSampleAttachmentKey_*` keys `sampleAttachments` uses), and collections of sizes, timings
// and attachments for many samples. Pure Swift.

import Foundation
#if canImport(Android)
import Android
#endif

extension CMSampleBuffer {
    /// Temporal level information for an HEVC sample (`kCMSampleAttachmentKey_HEVCTemporalLevelInfo`).
    public struct HEVCTemporalInfo: Equatable, Sendable {
        public var temporalLayerID: Int
        public var profileSpace: Int
        public var tierFlag: Int
        public var profileIndex: Int
        public var profileCompatibilityFlags: Data?
        public var constraintIndicatorFlags: Data?
        public var levelIndex: Int

        public init(temporalLayerID: Int, profileSpace: Int, tierFlag: Int, profileIndex: Int, profileCompatibilityFlags: Data?,
                    constraintIndicatorFlags: Data?, levelIndex: Int) {
            self.temporalLayerID = temporalLayerID
            self.profileSpace = profileSpace
            self.tierFlag = tierFlag
            self.profileIndex = profileIndex
            self.profileCompatibilityFlags = profileCompatibilityFlags
            self.constraintIndicatorFlags = constraintIndicatorFlags
            self.levelIndex = levelIndex
        }

        init?(_ dictionary: [String: any Sendable]) {
            func int(_ key: String) -> Int? { _int(dictionary[key]) }
            guard let layer = int(kCMHEVCTemporalLevelInfoKey_TemporalLevel) else { return nil }
            self.init(temporalLayerID: layer, profileSpace: int(kCMHEVCTemporalLevelInfoKey_ProfileSpace) ?? 0,
                      tierFlag: int(kCMHEVCTemporalLevelInfoKey_TierFlag) ?? 0, profileIndex: int(kCMHEVCTemporalLevelInfoKey_ProfileIndex) ?? 0,
                      profileCompatibilityFlags: dictionary[kCMHEVCTemporalLevelInfoKey_ProfileCompatibilityFlags] as? Data,
                      constraintIndicatorFlags: dictionary[kCMHEVCTemporalLevelInfoKey_ConstraintIndicatorFlags] as? Data,
                      levelIndex: int(kCMHEVCTemporalLevelInfoKey_LevelIndex) ?? 0)
        }

        var dictionary: [String: any Sendable] {
            var d: [String: any Sendable] = [
                kCMHEVCTemporalLevelInfoKey_TemporalLevel: temporalLayerID, kCMHEVCTemporalLevelInfoKey_ProfileSpace: profileSpace,
                kCMHEVCTemporalLevelInfoKey_TierFlag: tierFlag, kCMHEVCTemporalLevelInfoKey_ProfileIndex: profileIndex,
                kCMHEVCTemporalLevelInfoKey_LevelIndex: levelIndex,
            ]
            if let profileCompatibilityFlags { d[kCMHEVCTemporalLevelInfoKey_ProfileCompatibilityFlags] = profileCompatibilityFlags }
            if let constraintIndicatorFlags { d[kCMHEVCTemporalLevelInfoKey_ConstraintIndicatorFlags] = constraintIndicatorFlags }
            return d
        }
    }

    /// One sample's attachments: typed accessors over the attachment dictionary.
    public struct SampleAttachments: Sendable, Equatable {
        public private(set) var dictionaryRepresentation: [String: any Sendable]

        public init(_ dictionaryRepresentation: [String: any Sendable] = [:]) {
            self.dictionaryRepresentation = dictionaryRepresentation
        }

        public subscript(rawAttachment key: String) -> (any Sendable)? {
            get { dictionaryRepresentation[key] }
            set { dictionaryRepresentation[key] = newValue }
        }

        private func bool(_ key: String) -> Bool? { _bool(dictionaryRepresentation[key]) }
        private mutating func setBool(_ key: String, _ value: Bool?) { dictionaryRepresentation[key] = value }
        /// A flag that is false when absent: setting false removes it.
        private mutating func setFlag(_ key: String, _ value: Bool) { dictionaryRepresentation[key] = value ? true : nil }

        public var isNotSync: Bool {
            get { bool(kCMSampleAttachmentKey_NotSync) ?? false }
            set { setFlag(kCMSampleAttachmentKey_NotSync, newValue) }
        }
        public var isPartialSync: Bool {
            get { bool(kCMSampleAttachmentKey_PartialSync) ?? false }
            set { setFlag(kCMSampleAttachmentKey_PartialSync, newValue) }
        }
        public var hasRedundantCoding: Bool? {
            get { bool(kCMSampleAttachmentKey_HasRedundantCoding) }
            set { setBool(kCMSampleAttachmentKey_HasRedundantCoding, newValue) }
        }
        public var isDependedOnByOthers: Bool? {
            get { bool(kCMSampleAttachmentKey_IsDependedOnByOthers) }
            set { setBool(kCMSampleAttachmentKey_IsDependedOnByOthers, newValue) }
        }
        public var dependsOnOthers: Bool? {
            get { bool(kCMSampleAttachmentKey_DependsOnOthers) }
            set { setBool(kCMSampleAttachmentKey_DependsOnOthers, newValue) }
        }
        public var earlierDisplayTimesAllowed: Bool? {
            get { bool(kCMSampleAttachmentKey_EarlierDisplayTimesAllowed) }
            set { setBool(kCMSampleAttachmentKey_EarlierDisplayTimesAllowed, newValue) }
        }
        public var displayImmediately: Bool {
            get { bool(kCMSampleAttachmentKey_DisplayImmediately) ?? false }
            set { setFlag(kCMSampleAttachmentKey_DisplayImmediately, newValue) }
        }
        public var doNotDisplay: Bool {
            get { bool(kCMSampleAttachmentKey_DoNotDisplay) ?? false }
            set { setFlag(kCMSampleAttachmentKey_DoNotDisplay, newValue) }
        }
        public var hevcTemporalSubLayerAccess: Bool {
            get { bool(kCMSampleAttachmentKey_HEVCTemporalSubLayerAccess) ?? false }
            set { setFlag(kCMSampleAttachmentKey_HEVCTemporalSubLayerAccess, newValue) }
        }
        public var hevcStepwiseTemporalSubLayerAccess: Bool {
            get { bool(kCMSampleAttachmentKey_HEVCStepwiseTemporalSubLayerAccess) ?? false }
            set { setFlag(kCMSampleAttachmentKey_HEVCStepwiseTemporalSubLayerAccess, newValue) }
        }
        public var hevcSyncSampleNALUnitType: Int? {
            get { _int(dictionaryRepresentation[kCMSampleAttachmentKey_HEVCSyncSampleNALUnitType]) }
            set { dictionaryRepresentation[kCMSampleAttachmentKey_HEVCSyncSampleNALUnitType] = newValue }
        }
        public var audioIndependentSampleDecoderRefreshCount: Int? {
            get { _int(dictionaryRepresentation[kCMSampleAttachmentKey_AudioIndependentSampleDecoderRefreshCount]) }
            set { dictionaryRepresentation[kCMSampleAttachmentKey_AudioIndependentSampleDecoderRefreshCount] = newValue }
        }
        public var hevcTemporalInfo: HEVCTemporalInfo? {
            get { (dictionaryRepresentation[kCMSampleAttachmentKey_HEVCTemporalLevelInfo] as? [String: any Sendable]).flatMap(HEVCTemporalInfo.init) }
            set { dictionaryRepresentation[kCMSampleAttachmentKey_HEVCTemporalLevelInfo] = newValue?.dictionary }
        }
        public var cryptorSubsampleAuxiliaryData: Data? {
            get { dictionaryRepresentation[kCMSampleAttachmentKey_CryptorSubsampleAuxiliaryData] as? Data }
            set { dictionaryRepresentation[kCMSampleAttachmentKey_CryptorSubsampleAuxiliaryData] = newValue }
        }
        public var hdr10PlusPerFrameData: Data? {
            get { dictionaryRepresentation[kCMSampleAttachmentKey_HDR10PlusPerFrameData] as? Data }
            set { dictionaryRepresentation[kCMSampleAttachmentKey_HDR10PlusPerFrameData] = newValue }
        }

        public static func == (a: SampleAttachments, b: SampleAttachments) -> Bool {
            _equalAttachments(a.dictionaryRepresentation, b.dictionaryRepresentation)
        }
    }

    /// One sample's size, timing and attachments.
    public struct SampleProperties: Sendable, Equatable {
        public var size: Int?
        public var timing: CMSampleTimingInfo
        public var attachments: SampleAttachments

        public init(size: Int? = nil, timing: CMSampleTimingInfo, attachments: SampleAttachments = .init()) {
            self.size = size
            self.timing = timing
            self.attachments = attachments
        }
    }

    /// Sample sizes: one for every sample, or one each.
    public enum SizePerSample: Sendable, Equatable, ExpressibleByArrayLiteral {
        case distinct([Int])
        case uniform(Int)

        public typealias ArrayLiteralElement = Int

        public init(arrayLiteral elements: Int...) { self = .distinct(elements) }

        func size(at index: Int) -> Int? {
            switch self {
            case .uniform(let size): return size
            case .distinct(let sizes): return sizes.count == 1 ? sizes[0] : index < sizes.count ? sizes[index] : nil
            }
        }
    }

    /// Sample timings: one each, or the first sample's, which the others follow at its duration.
    public enum TimingPerSample: Sendable, Equatable, ExpressibleByArrayLiteral {
        case distinct([CMSampleTimingInfo])
        case sequential(startingAt: CMSampleTimingInfo)

        public typealias ArrayLiteralElement = CMSampleTimingInfo

        public init(arrayLiteral elements: CMSampleTimingInfo...) { self = .distinct(elements) }

        public static func sequential(presentationTimeOfFirstSample: CMTime, uniformDuration: CMTime,
                                      decodeTimeOfFirstSample: CMTime = .invalid) -> TimingPerSample {
            .sequential(startingAt: CMSampleTimingInfo(duration: uniformDuration, presentationTimeStamp: presentationTimeOfFirstSample,
                                                       decodeTimeStamp: decodeTimeOfFirstSample))
        }

        func timing(at index: Int) -> CMSampleTimingInfo {
            switch self {
            case .distinct(let timings):
                return timings.count == 1 ? timings[0] : index < timings.count ? timings[index] : .invalid
            case .sequential(let first):
                let offset = CMTimeMultiply(first.duration, multiplier: Int32(clamping: index))
                return CMSampleTimingInfo(duration: first.duration,
                                          presentationTimeStamp: first.presentationTimeStamp.isValid ? CMTimeAdd(first.presentationTimeStamp, offset) : .invalid,
                                          decodeTimeStamp: first.decodeTimeStamp.isValid ? CMTimeAdd(first.decodeTimeStamp, offset) : .invalid)
            }
        }
    }

    /// The properties of a run of samples, stored compactly (a uniform size, sequential timing) where they can be.
    public struct SamplePropertiesCollection: Sendable, Equatable, RandomAccessCollection, MutableCollection, ExpressibleByArrayLiteral {
        public typealias Element = SampleProperties
        public typealias Index = Int
        public typealias Indices = Range<Int>
        public typealias SubSequence = Slice<SamplePropertiesCollection>
        public typealias Iterator = IndexingIterator<CMSampleBuffer.SamplePropertiesCollection>
        public typealias ArrayLiteralElement = CMSampleBuffer.SamplePropertiesCollection.Element

        private var sampleCount: Int
        public var sizes: SizePerSample?
        public var timings: TimingPerSample?
        public var attachments: [SampleAttachments]?

        public init() { self.init(sampleCount: 0, sizes: nil, timings: nil) }

        public init(sampleCount: Int, sizes: SizePerSample?, timings: TimingPerSample?, attachments: [SampleAttachments]? = nil) {
            self.sampleCount = Swift.max(0, sampleCount)
            self.sizes = sizes
            self.timings = timings
            self.attachments = attachments
        }

        public init(_ elements: some Collection<SampleProperties>) {
            let all = Array(elements)
            let sizes = all.compactMap(\.size)
            self.init(sampleCount: all.count, sizes: sizes.count == all.count && !all.isEmpty ? .distinct(sizes) : nil,
                      timings: all.isEmpty ? nil : .distinct(all.map(\.timing)),
                      attachments: all.contains { !$0.attachments.dictionaryRepresentation.isEmpty } ? all.map(\.attachments) : nil)
        }

        public init(arrayLiteral elements: SampleProperties...) { self.init(elements) }

        public var startIndex: Int { 0 }
        public var endIndex: Int { sampleCount }
        public var count: Int { sampleCount }

        public subscript(position: Int) -> SampleProperties {
            get {
                precondition(position >= 0 && position < sampleCount, "Index out of range")
                return SampleProperties(size: sizes?.size(at: position), timing: timings?.timing(at: position) ?? .invalid,
                                        attachments: attachments.flatMap { position < $0.count ? $0[position] : nil } ?? .init())
            }
            set {
                precondition(position >= 0 && position < sampleCount, "Index out of range")
                // Spell out every sample's values, then change this one's.
                if newValue.size != nil || sizes != nil {
                    var all = (0..<sampleCount).map { sizes?.size(at: $0) ?? 0 }
                    all[position] = newValue.size ?? 0
                    sizes = .distinct(all)
                }
                var times = (0..<sampleCount).map { timings?.timing(at: $0) ?? .invalid }
                times[position] = newValue.timing
                timings = .distinct(times)
                var marks = (0..<sampleCount).map { i in attachments.flatMap { i < $0.count ? $0[i] : nil } ?? .init() }
                marks[position] = newValue.attachments
                attachments = marks
            }
        }

        public static func == (lhs: SamplePropertiesCollection, rhs: SamplePropertiesCollection) -> Bool {
            lhs.count == rhs.count && zip(lhs, rhs).allSatisfy { $0 == $1 }
        }
    }
}

func _int(_ value: Any?) -> Int? {
    switch value {
    case let v as Int: return v
    case let v as Int32: return Int(v)
    case let v as Int64: return Int(v)
    case let v as UInt32: return Int(v)
    case let v as NSNumber: return v.intValue
    default: return nil
    }
}

func _bool(_ value: Any?) -> Bool? {
    switch value {
    case let v as Bool: return v
    case let v as NSNumber: return v.boolValue
    default: return nil
    }
}

/// Whether two attachment dictionaries hold the same values (numbers, strings, data and nested dictionaries).
func _equalAttachments(_ a: [String: any Sendable], _ b: [String: any Sendable]) -> Bool {
    guard a.count == b.count else { return false }
    return a.allSatisfy { key, value in
        guard let other = b[key] else { return false }
        return _equalValues(value, other)
    }
}

private func _equalValues(_ a: Any, _ b: Any) -> Bool {
    switch (a, b) {
    case let (x as [String: any Sendable], y as [String: any Sendable]): return _equalAttachments(x, y)
    case let (x as Bool, y as Bool): return x == y
    case let (x as String, y as String): return x == y
    case let (x as Data, y as Data): return x == y
    case let (x as Double, y as Double): return x == y
    default:
        if let x = _int(a), let y = _int(b) { return x == y }
        if let x = a as? NSObject, let y = b as? NSObject { return x.isEqual(y) }
        return String(reflecting: a) == String(reflecting: b)
    }
}

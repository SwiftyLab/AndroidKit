// Ready sample buffers: Swift's value type over a sample buffer whose data is ready, typed by what the samples are
// (bytes in a block buffer, references to bytes in a file, a marker without data, or a tagged buffer group), with
// copy-on-write changes. Also tagged buffers and the sample buffers that hold a group of them, sample data
// references and custom notification payloads. Pure Swift.
import Foundation

extension CMSampleBuffer {
    /// What a ready sample buffer's samples can be.
    public protocol Content: Sendable {}

    /// Content that has a format description.
    public protocol ContentWithFormatDescription: CMSampleBuffer.Content {}

    /// Content made of several samples, each with a size, timing and attachments.
    public protocol MultiSampleContent: CMSampleBuffer.Content {}

    public enum ContentType: Equatable, Sendable, Hashable {
        case dataBuffer
        case markerOnly
        case pixelBuffer
        case sampleReference
        case taggedBuffers

        public static func == (a: ContentType, b: ContentType) -> Bool {
            switch (a, b) {
            case (.dataBuffer, .dataBuffer), (.markerOnly, .markerOnly), (.pixelBuffer, .pixelBuffer),
                 (.sampleReference, .sampleReference), (.taggedBuffers, .taggedBuffers): return true
            default: return false
            }
        }

        public func hash(into hasher: inout Hasher) {
            switch self {
            case .dataBuffer: hasher.combine(0)
            case .markerOnly: hasher.combine(1)
            case .pixelBuffer: hasher.combine(2)
            case .sampleReference: hasher.combine(3)
            case .taggedBuffers: hasher.combine(4)
            }
        }
    }

    /// Any of the kinds of content, as found at run time.
    public enum DynamicContent: @unchecked Sendable, CMSampleBuffer.MultiSampleContent {
        case dataBuffer(CMReadOnlyDataBlockBuffer)
        case markerOnly
        case sampleReference(CMSampleDataReference)
        case taggedBuffers([CMTaggedDynamicBuffer])
    }

    /// What the samples are.
    public var contentType: CMSampleBuffer.ContentType {
        if _taggedBuffers != nil { return .taggedBuffers }
        if dataBuffer != nil { return .dataBuffer }
        if _attachmentStore.get(kCMSampleBufferAttachmentKey_SampleReferenceURL) != nil { return .sampleReference }
        return _numSamples == 0 ? .markerOnly : .dataBuffer
    }

    /// The buffers of a tagged buffer group, or nil when the buffer doesn't hold one.
    public var taggedBuffers: [CMTaggedBuffer]? { _taggedBuffers }

    /// Another reference to the buffer: a copy that shares its data buffer, attachments and readiness.
    public convenience init(referencing object: CMSampleBuffer) {
        self.init(_from: object)
    }

    public typealias T = CMSampleBuffer

    /// A copy of a buffer with some of its parts replaced.
    convenience init(_from b: CMSampleBuffer, dataBuffer: CMBlockBuffer?? = nil, formatDescription: CMFormatDescription?? = nil,
                     numSamples: Int? = nil, timings: [CMSampleTimingInfo]? = nil, sizes: [Int]? = nil,
                     sampleAttachments: [NSMutableDictionary]?? = nil, taggedBuffers: [CMTaggedBuffer]?? = nil) {
        self.init(dataBuffer: dataBuffer ?? b.dataBuffer, dataReady: b.dataReadiness == .ready,
                  formatDescription: formatDescription ?? b._formatDescription, numSamples: numSamples ?? b._numSamples,
                  timings: timings ?? b._timings, sizes: sizes ?? b._sizes, makeDataReady: nil)
        _readiness = b.dataReadiness
        _packetDescriptions = numSamples == nil || numSamples == b._numSamples ? b._packetDescriptions : nil
        _outputPresentationTimeStamp = b.lock.withLock { b._outputPresentationTimeStamp }
        _taggedBuffers = taggedBuffers ?? b._taggedBuffers
        if let sampleAttachments { _sampleAttachments = sampleAttachments } else if numSamples == nil || numSamples == b._numSamples {
            _sampleAttachments = b._perSample(create: false)?.map { $0.mutableCopy() as! NSMutableDictionary }
        }
        for (k, v) in b._attachmentStore.all() { _attachmentStore.set(k, v) }
    }

    /// The per-sample attachments of typed sample attachments, or nil when none of them has any.
    static func _perSampleDictionaries(_ attachments: [SampleAttachments]?, count: Int) -> [NSMutableDictionary]? {
        guard let attachments, attachments.contains(where: { !$0.dictionaryRepresentation.isEmpty }) else { return nil }
        return (0..<count).map { i in
            let d = NSMutableDictionary()
            if i < attachments.count { for (k, v) in attachments[i].dictionaryRepresentation { d[NSString(string: k)] = _plistObject(v) } }
            return d
        }
    }

    func _typedSampleAttachments(_ index: Int) -> SampleAttachments {
        guard let all = _perSample(create: false), index < all.count else { return SampleAttachments() }
        var d: [String: any Sendable] = [:]
        for (k, v) in all[index] {
            guard let key = (k as? String) ?? (k as? NSString).map({ String(describing: $0) }) else { continue }
            d[key] = _sendable(v)
        }
        return SampleAttachments(d)
    }

    /// The timings and sizes a sample properties collection stands for, as a sample buffer keeps them.
    static func _entries(_ properties: SamplePropertiesCollection) -> (timings: [CMSampleTimingInfo], sizes: [Int]) {
        let timings: [CMSampleTimingInfo]
        switch properties.timings {
        case .sequential(let first)?: timings = [first]
        case .distinct(let all)?: timings = all
        case nil: timings = []
        }
        let sizes: [Int]
        switch properties.sizes {
        case .uniform(let size)?: sizes = [size]
        case .distinct(let all)?: sizes = all
        case nil: sizes = []
        }
        return (timings, sizes)
    }

    var _sampleProperties: SamplePropertiesCollection {
        let timings: TimingPerSample? = _timings.isEmpty ? nil
            : _timings.count == 1 && _numSamples > 1 ? .sequential(startingAt: _timings[0]) : .distinct(_timings)
        let sizes: SizePerSample? = _sizes.isEmpty ? nil : _sizes.count == 1 && _numSamples > 1 ? .uniform(_sizes[0]) : .distinct(_sizes)
        let attachments = _perSample(create: false).map { all in (0..<all.count).map(_typedSampleAttachments) }
        return SamplePropertiesCollection(sampleCount: _numSamples, sizes: sizes, timings: timings, attachments: attachments)
    }

    /// The sample reference's attachments, or nil when the buffer has none.
    var _sampleReference: CMSampleDataReference? {
        guard let url = _attachmentStore.get(kCMSampleBufferAttachmentKey_SampleReferenceURL)?.value else { return nil }
        let location: URL?
        switch url {
        case let u as URL: location = u
        case let u as NSURL: location = u as URL
        case let s as String: location = URL(string: s)
        case let s as NSString: location = URL(string: String(describing: s))
        default: location = nil
        }
        guard let location else { return nil }
        let offset = _int(_attachmentStore.get(kCMSampleBufferAttachmentKey_SampleReferenceByteOffset)?.value) ?? 0
        return CMSampleDataReference(containerLocation: location, byteOffset: offset)
    }

    func _clearSampleReference() {
        _attachmentStore.set(kCMSampleBufferAttachmentKey_SampleReferenceURL, nil)
        _attachmentStore.set(kCMSampleBufferAttachmentKey_SampleReferenceByteOffset, nil)
    }

    func _setSampleReference(_ reference: CMSampleDataReference) {
        _attachmentStore.set(kCMSampleBufferAttachmentKey_SampleReferenceURL, (reference.containerLocation as NSURL, kCMAttachmentMode_ShouldPropagate))
        _attachmentStore.set(kCMSampleBufferAttachmentKey_SampleReferenceByteOffset,
                             (NSNumber(value: reference.byteOffset), kCMAttachmentMode_ShouldPropagate))
    }
}

/// A plist value as a Sendable one.
func _sendable(_ value: Any) -> any Sendable {
    switch value {
    case let v as NSNumber: return v
    case let v as NSString: return String(describing: v)
    case let v as NSData: return Data(referencing: v)
    case let v as NSArray: return v.map(_sendable)
    case let v as NSDictionary:
        var d: [String: any Sendable] = [:]
        for (k, x) in v { d[String(describing: k)] = _sendable(x) }
        return d
    case let v as any Sendable: return v
    default: return String(describing: value)
    }
}

extension Never: CMSampleBuffer.Content {}

extension Array: CMSampleBuffer.Content where Element == CMTaggedDynamicBuffer {}

/// Where in a file a run of samples is, for buffers that refer to their data rather than hold it.
public struct CMSampleDataReference: Sendable, Hashable, CMSampleBuffer.MultiSampleContent, CMSampleBuffer.ContentWithFormatDescription {
    public var containerLocation: URL
    public var byteOffset: Int

    public init(containerLocation: URL, byteOffset: Int) {
        self.containerLocation = containerLocation
        self.byteOffset = byteOffset
    }

    public static func == (a: CMSampleDataReference, b: CMSampleDataReference) -> Bool {
        a.containerLocation == b.containerLocation && a.byteOffset == b.byteOffset
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(containerLocation)
        hasher.combine(byteOffset)
    }
}

// MARK: - Ready sample buffers

/// A sample buffer whose data is ready, typed by its content. Changing one changes a copy of the buffer when the
/// buffer is shared.
public struct CMReadySampleBuffer<Content>: @unchecked Sendable where Content: CMSampleBuffer.Content {
    var _buffer: CMSampleBuffer

    init(_buffer: CMSampleBuffer) {
        self._buffer = _buffer
    }

    /// Makes the buffer this value's own before it changes, and swaps in a changed copy.
    mutating func _change(_ body: (CMSampleBuffer) -> CMSampleBuffer) {
        _buffer = body(_buffer)
    }

    mutating func _changeInPlace(_ body: (CMSampleBuffer) -> Void) {
        if !isKnownUniquelyReferenced(&_buffer) { _buffer = CMSampleBuffer(_from: _buffer) }
        body(_buffer)
    }

    static func _ready(_ buffer: CMSampleBuffer, _ type: CMSampleBuffer.ContentType, _ name: StaticString) -> CMSampleBuffer {
        precondition(buffer.dataReadiness == .ready, "CMReadySampleBuffer.\(name): the buffer's data isn't ready")
        precondition(buffer.contentType == type, "CMReadySampleBuffer.\(name): the buffer holds other content")
        return buffer
    }

    public var contentType: CMSampleBuffer.ContentType { _buffer.contentType }
    public var formatDescription: CMFormatDescription? { _buffer.formatDescription }
    public var presentationTimeStamp: CMTime { _buffer.presentationTimeStamp }
    public var decodeTimeStamp: CMTime { _buffer.decodeTimeStamp }
    public var duration: CMTime { _buffer.duration }
    public var outputDecodeTimeStamp: CMTime { _buffer.outputDecodeTimeStamp }
    public var outputDuration: CMTime { _buffer.outputDuration }

    public var outputPresentationTimeStamp: CMTime {
        get { _buffer.outputPresentationTimeStamp }
        set { _changeInPlace { try? $0.setOutputPresentationTimeStamp(newValue) } }
    }

    /// Calls `body` with the sample buffer, which it must not change.
    public func withUnsafeSampleBuffer<R>(_ body: (CMSampleBuffer) throws -> sending R) rethrows -> sending R where R: ~Copyable {
        try body(_buffer)
    }
}

extension CMReadySampleBuffer where Content: CMSampleBuffer.ContentWithFormatDescription {
    public var formatDescription: CMFormatDescription {
        get { _buffer.formatDescription! }
        set { _change { CMSampleBuffer(_from: $0, formatDescription: .some(newValue)) } }
    }
}

extension CMReadySampleBuffer where Content: CMSampleBuffer.MultiSampleContent {
    public var sampleCount: Int { _buffer.numSamples }
    public var totalSampleSize: Int { _buffer.totalSampleSize }

    /// The samples' timings once trimmed and shifted to the output presentation time.
    public var outputSampleTimings: CMSampleBuffer.TimingPerSample? {
        guard let timings = try? _buffer.outputSampleTimingInfos(), !timings.isEmpty else { return nil }
        return timings.count == 1 && _buffer.numSamples > 1 ? .sequential(startingAt: timings[0]) : .distinct(timings)
    }

    public var sampleProperties: CMSampleBuffer.SamplePropertiesCollection {
        get { _buffer._sampleProperties }
        set {
            let entries = CMSampleBuffer._entries(newValue)
            _change {
                CMSampleBuffer(_from: $0, numSamples: newValue.count, timings: entries.timings, sizes: entries.sizes,
                               sampleAttachments: .some(CMSampleBuffer._perSampleDictionaries(newValue.attachments, count: newValue.count)))
            }
        }
    }

    /// A buffer for each sample.
    public func splitSamples() -> [CMReadySampleBuffer<Content>] {
        guard let parts = try? _buffer.singleSampleBuffers() else { return [self] }
        return parts.map { CMReadySampleBuffer(_buffer: $0) }
    }
}

extension CMReadySampleBuffer where Content == CMReadOnlyDataBlockBuffer {
    public init(dataBuffer content: Content, formatDescription: CMFormatDescription, sampleProperties: CMSampleBuffer.SamplePropertiesCollection) {
        let entries = CMSampleBuffer._entries(sampleProperties)
        let data = content.withUnsafeBlockBuffer { $0 }
        let status = CMSampleBuffer._validate(dataBuffer: data, dataReady: true, numSamples: sampleProperties.count,
                                              timings: entries.timings, sizes: entries.sizes)
        precondition(status == _noErr, "CMReadySampleBuffer: the sample properties don't fit the data (\(status))")
        let b = CMSampleBuffer(dataBuffer: data, dataReady: true, formatDescription: formatDescription, numSamples: sampleProperties.count,
                               timings: entries.timings, sizes: entries.sizes, makeDataReady: nil)
        b._sampleAttachments = CMSampleBuffer._perSampleDictionaries(sampleProperties.attachments, count: sampleProperties.count)
        self.init(_buffer: b)
    }

    /// Linear PCM: `sampleCount` frames.
    public init(audioDataBuffer content: Content, formatDescription: CMAudioFormatDescription, sampleCount: Int, presentationTimeStamp: CMTime) {
        do {
            self.init(_buffer: try CMSampleBuffer(dataBuffer: content.withUnsafeBlockBuffer { $0 }, formatDescription: formatDescription,
                                                  numSamples: sampleCount, presentationTimeStamp: presentationTimeStamp,
                                                  packetDescriptions: []))
        } catch {
            preconditionFailure("CMReadySampleBuffer: can't make an audio buffer of this format (\(error))")
        }
    }

    /// Encoded audio: one sample per packet.
    public init(compressedAudioDataBuffer content: Content, formatDescription: CMAudioFormatDescription, presentationTimeStamp: CMTime,
                packetDescriptions: [AudioStreamPacketDescription]) {
        do {
            self.init(_buffer: try CMSampleBuffer(dataBuffer: content.withUnsafeBlockBuffer { $0 }, formatDescription: formatDescription,
                                                  numSamples: packetDescriptions.count, presentationTimeStamp: presentationTimeStamp,
                                                  packetDescriptions: packetDescriptions))
        } catch {
            preconditionFailure("CMReadySampleBuffer: can't make an audio buffer of this format (\(error))")
        }
    }

    /// Wraps a ready sample buffer of bytes, which nothing may change afterwards.
    public init(unsafeWithDataBuffer unsafeBuffer: sending CMSampleBuffer) {
        self.init(_buffer: Self._ready(unsafeBuffer, .dataBuffer, "init(unsafeWithDataBuffer:)"))
    }

    public init?(_ other: CMReadySampleBuffer<CMSampleBuffer.DynamicContent>) {
        guard other.contentType == .dataBuffer else { return nil }
        self.init(_buffer: other._buffer)
    }

    public var content: CMReadOnlyDataBlockBuffer {
        get { CMReadOnlyDataBlockBuffer(_buffer: _buffer.dataBuffer ?? CMBlockBuffer()) }
        set {
            let data = newValue.withUnsafeBlockBuffer { $0 }
            _change { CMSampleBuffer(_from: $0, dataBuffer: .some(data)) }
        }
    }

    public var audioStreamPacketDescriptions: [AudioStreamPacketDescription]? { _buffer._packetDescriptions }

    public func copyPCMData(fromRange range: Range<Int>, into bufferList: UnsafeMutablePointer<AudioBufferList>) throws {
        try _buffer.copyPCMData(fromRange: range, into: bufferList)
    }
}

extension CMReadySampleBuffer where Content == CMSampleDataReference {
    public init(sampleDataReference content: Content, formatDescription: CMFormatDescription,
                sampleProperties: CMSampleBuffer.SamplePropertiesCollection) {
        let entries = CMSampleBuffer._entries(sampleProperties)
        let b = CMSampleBuffer(dataBuffer: nil, dataReady: true, formatDescription: formatDescription, numSamples: sampleProperties.count,
                               timings: entries.timings, sizes: entries.sizes, makeDataReady: nil)
        b._sampleAttachments = CMSampleBuffer._perSampleDictionaries(sampleProperties.attachments, count: sampleProperties.count)
        b._setSampleReference(content)
        self.init(_buffer: b)
    }

    public init(unsafeSampleDataReferenceBuffer unsafeBuffer: sending CMSampleBuffer) {
        self.init(_buffer: Self._ready(unsafeBuffer, .sampleReference, "init(unsafeSampleDataReferenceBuffer:)"))
    }

    public var content: CMSampleDataReference {
        get { _buffer._sampleReference! }
        set { _changeInPlace { $0._setSampleReference(newValue) } }
    }
}

extension CMReadySampleBuffer where Content == Never {
    /// A marker without data, at a time and for a duration.
    public init(markerAt markerTime: CMTime, duration: CMTime = .invalid) {
        self.init(_buffer: CMSampleBuffer(dataBuffer: nil, dataReady: true, formatDescription: nil, numSamples: 0,
                                          timings: [CMSampleTimingInfo(duration: duration, presentationTimeStamp: markerTime,
                                                                       decodeTimeStamp: .invalid)],
                                          sizes: [], makeDataReady: nil))
    }

    public init(unsafeMarkerOnlySampleBuffer unsafeBuffer: sending CMSampleBuffer) {
        self.init(_buffer: Self._ready(unsafeBuffer, .markerOnly, "init(unsafeMarkerOnlySampleBuffer:)"))
    }

    public init?(_ other: CMReadySampleBuffer<CMSampleBuffer.DynamicContent>) {
        guard other.contentType == .markerOnly else { return nil }
        self.init(_buffer: other._buffer)
    }

    public var markerTimeStamp: CMTime {
        get { _buffer.presentationTimeStamp }
        set { _retime(presentationTimeStamp: newValue, duration: duration) }
    }

    public var duration: CMTime {
        get { _buffer.duration }
        set { _retime(presentationTimeStamp: markerTimeStamp, duration: newValue) }
    }

    mutating func _retime(presentationTimeStamp: CMTime, duration: CMTime) {
        _change {
            CMSampleBuffer(_from: $0, timings: [CMSampleTimingInfo(duration: duration, presentationTimeStamp: presentationTimeStamp,
                                                                   decodeTimeStamp: .invalid)])
        }
    }
}

extension CMReadySampleBuffer where Content == [CMTaggedDynamicBuffer] {
    /// A tagged buffer group, described by `formatDescription` or, without one, by a description made from the
    /// buffers' tags and formats.
    public init(taggedBuffers content: Content, formatDescription: CMTaggedBufferGroupFormatDescription? = nil,
                presentationTimeStamp: CMTime, duration: CMTime = .invalid) {
        let buffers = content.map { $0.withUnsafeTaggedBuffer { $0 } }
        let b = CMSampleBuffer(dataBuffer: nil, dataReady: true,
                               formatDescription: formatDescription ?? CMFormatDescription(_taggedBufferGroup: buffers), numSamples: 1,
                               timings: [CMSampleTimingInfo(duration: duration, presentationTimeStamp: presentationTimeStamp,
                                                            decodeTimeStamp: .invalid)],
                               sizes: [], makeDataReady: nil)
        b._taggedBuffers = buffers
        self.init(_buffer: b)
    }

    public init(unsafeWithTaggedBuffers unsafeBuffer: sending CMSampleBuffer) {
        self.init(_buffer: Self._ready(unsafeBuffer, .taggedBuffers, "init(unsafeWithTaggedBuffers:)"))
    }

    public init?(_ other: CMReadySampleBuffer<CMSampleBuffer.DynamicContent>) {
        guard other.contentType == .taggedBuffers else { return nil }
        self.init(_buffer: other._buffer)
    }

    public var content: [CMTaggedDynamicBuffer] {
        get { (_buffer._taggedBuffers ?? []).map { CMTaggedDynamicBuffer(unsafeBuffer: $0) } }
        set {
            let buffers = newValue.map { $0.withUnsafeTaggedBuffer { $0 } }
            _change { CMSampleBuffer(_from: $0, taggedBuffers: .some(buffers)) }
        }
    }

    public var presentationTimeStamp: CMTime {
        get { _buffer.presentationTimeStamp }
        set { _retime(presentationTimeStamp: newValue, duration: duration) }
    }

    public var duration: CMTime {
        get { _buffer.duration }
        set { _retime(presentationTimeStamp: presentationTimeStamp, duration: newValue) }
    }

    public var sampleAttachments: CMSampleBuffer.SampleAttachments {
        get { _buffer._typedSampleAttachments(0) }
        set { _change { CMSampleBuffer(_from: $0, sampleAttachments: .some(CMSampleBuffer._perSampleDictionaries([newValue], count: 1))) } }
    }

    mutating func _retime(presentationTimeStamp: CMTime, duration: CMTime) {
        _change {
            CMSampleBuffer(_from: $0, timings: [CMSampleTimingInfo(duration: duration, presentationTimeStamp: presentationTimeStamp,
                                                                   decodeTimeStamp: .invalid)])
        }
    }
}

extension CMReadySampleBuffer where Content == CMSampleBuffer.DynamicContent {
    public init(_ other: CMReadySampleBuffer<some CMSampleBuffer.Content>) {
        self.init(_buffer: other._buffer)
    }

    /// Wraps a ready sample buffer of any content, which nothing may change afterwards.
    public init(unsafeBuffer: sending CMSampleBuffer) {
        precondition(unsafeBuffer.dataReadiness == .ready, "CMReadySampleBuffer.init(unsafeBuffer:): the buffer's data isn't ready")
        self.init(_buffer: unsafeBuffer)
    }

    public var content: CMSampleBuffer.DynamicContent {
        get {
            switch _buffer.contentType {
            case .dataBuffer: return .dataBuffer(CMReadOnlyDataBlockBuffer(_buffer: _buffer.dataBuffer ?? CMBlockBuffer()))
            case .sampleReference: return .sampleReference(_buffer._sampleReference!)
            case .taggedBuffers: return .taggedBuffers((_buffer._taggedBuffers ?? []).map { CMTaggedDynamicBuffer(unsafeBuffer: $0) })
            case .markerOnly, .pixelBuffer: return .markerOnly
            }
        }
        set {
            switch newValue {
            case .dataBuffer(let data):
                let block = data.withUnsafeBlockBuffer { $0 }
                _change { CMSampleBuffer(_from: $0, dataBuffer: .some(block), taggedBuffers: .some(nil)) }
                _buffer._clearSampleReference()
            case .sampleReference(let reference):
                _change { CMSampleBuffer(_from: $0, dataBuffer: .some(nil), taggedBuffers: .some(nil)) }
                _buffer._setSampleReference(reference)
            case .taggedBuffers(let tagged):
                let buffers = tagged.map { $0.withUnsafeTaggedBuffer { $0 } }
                _change { CMSampleBuffer(_from: $0, dataBuffer: .some(nil), taggedBuffers: .some(buffers)) }
                _buffer._clearSampleReference()
            case .markerOnly:
                _change { CMSampleBuffer(_from: $0, dataBuffer: .some(nil), numSamples: 0, sizes: [], taggedBuffers: .some(nil)) }
                _buffer._clearSampleReference()
            }
        }
    }
}

// MARK: - Tagged buffers

/// A buffer and the tags that label it in a group.
public struct CMTaggedBuffer: CustomStringConvertible {
    public enum Buffer {
        case sampleBuffer(CMSampleBuffer)
    }

    public let tags: [CMTag]
    public let buffer: CMTaggedBuffer.Buffer

    public init(tags: [CMTag], buffer: CMTaggedBuffer.Buffer) {
        self.tags = tags
        self.buffer = buffer
    }

    public init(tags: [CMTag], sampleBuffer: CMSampleBuffer) {
        self.init(tags: tags, buffer: .sampleBuffer(sampleBuffer))
    }

    public var description: String { "tags: \(tags), buffer: \(buffer)" }

    var _sampleBuffer: CMSampleBuffer {
        switch buffer {
        case .sampleBuffer(let b): return b
        }
    }
}

/// A tagged buffer whose content is a ready sample buffer.
public struct CMTaggedDynamicBuffer: Sendable {
    public enum Content: @unchecked Sendable {
        case dataSampleBuffer(CMReadySampleBuffer<CMReadOnlyDataBlockBuffer>)
    }

    public var tags: [CMTag]
    public var content: CMTaggedDynamicBuffer.Content

    public init(tags: [CMTag], content: CMTaggedDynamicBuffer.Content) {
        self.tags = tags
        self.content = content
    }

    public init(tags: [CMTag], content: CMReadySampleBuffer<CMReadOnlyDataBlockBuffer>) {
        self.init(tags: tags, content: .dataSampleBuffer(content))
    }

    /// Wraps a tagged buffer whose sample buffer is ready, which nothing may change afterwards.
    public init(unsafeBuffer: sending CMTaggedBuffer) {
        self.init(tags: unsafeBuffer.tags, content: .dataSampleBuffer(CMReadySampleBuffer(unsafeWithDataBuffer: unsafeBuffer._sampleBuffer)))
    }

    public func withUnsafeTaggedBuffer<R>(_ body: (CMTaggedBuffer) throws -> sending R) rethrows -> sending R {
        switch content {
        case .dataSampleBuffer(let b): return try body(CMTaggedBuffer(tags: tags, sampleBuffer: b._buffer))
        }
    }
}

extension Array where Element == CMTaggedDynamicBuffer {
    public func withUnsafeTaggedBuffers<R>(_ body: ([CMTaggedBuffer]) throws -> sending R) rethrows -> sending R where R: ~Copyable {
        try body(map { $0.withUnsafeTaggedBuffer { $0 } })
    }
}

/// One buffer of a tagged buffer group's description: its tags, and its sample buffer's format.
struct _TaggedGroupEntry: Equatable, @unchecked Sendable {
    var tags: [CMTag]
    var format: CMFormatDescription?

    /// The same tags, in any order, and the same format.
    func matches(_ other: _TaggedGroupEntry) -> Bool {
        tags.count == other.tags.count && tags.allSatisfy { other.tags.contains($0) } && other.tags.allSatisfy { tags.contains($0) }
            && format == other.format
    }

    static func == (a: _TaggedGroupEntry, b: _TaggedGroupEntry) -> Bool { a.matches(b) }
}

func _sameGroup(_ a: [_TaggedGroupEntry], _ b: [_TaggedGroupEntry]) -> Bool {
    guard a.count == b.count else { return false }
    var unused = b
    for entry in a {
        guard let i = unused.firstIndex(where: entry.matches) else { return false }
        unused.remove(at: i)
    }
    return true
}

extension CMFormatDescription {
    /// The description of a tagged buffer group with these buffers.
    convenience init(_taggedBufferGroup buffers: [CMTaggedBuffer]) {
        self.init(mediaType: kCMMediaType_TaggedBufferGroup, mediaSubType: kCMMediaType_TaggedBufferGroup, extensions: nil,
                  taggedGroup: buffers.map { _TaggedGroupEntry(tags: $0.tags, format: $0._sampleBuffer.formatDescription) })
    }

    /// Whether the buffers are the group this description describes: as many, with the same tags and formats, in any
    /// order.
    public func matchesTaggedBufferGroup(_ taggedBuffers: [CMTaggedBuffer]) -> Bool {
        guard let group = _taggedGroup else { return false }
        return _sameGroup(group, taggedBuffers.map { _TaggedGroupEntry(tags: $0.tags, format: $0._sampleBuffer.formatDescription) })
    }
}

// MARK: - Custom notifications

/// The payload of a custom notification a sample buffer carries to whatever consumes it.
public struct CMCustomNotificationInfo: Sendable, ExpressibleByDictionaryLiteral {
    public typealias Key = String
    public typealias Value = any Sendable

    public var userInfo: [String: any Sendable]

    public init(userInfo: [String: any Sendable]) {
        self.userInfo = userInfo
    }

    public init(dictionaryLiteral elements: (String, any Sendable)...) {
        var d: [String: any Sendable] = [:]
        for (k, v) in elements { d[k] = v }
        userInfo = d
    }
}

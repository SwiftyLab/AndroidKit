// Sample buffers: media samples (their bytes in a block buffer, or a marker without any), their format
// description, timing and sizes, per-buffer and per-sample attachments, and whether their data is ready. Pure
// Swift; data readiness is announced through NotificationCenter as on iOS.
import Foundation

public typealias CMSampleBufferInvalidateCallback = (CMSampleBuffer, UInt64) -> Void
public typealias CMSampleBufferInvalidateHandler = (CMSampleBuffer) -> Void
public typealias CMSampleBufferMakeDataReadyCallback = (CMSampleBuffer, UnsafeMutableRawPointer?) -> OSStatus
public typealias CMSampleBufferMakeDataReadyHandler = (CMSampleBuffer) -> OSStatus

/// Samples of one stream, with their timing, sizes and format.
public final class CMSampleBuffer: Hashable, _AttachmentBearing, CMAttachmentBearerProtocol {
    let lock = NSRecursiveLock()
    var _dataBuffer: CMBlockBuffer?
    let _formatDescription: CMFormatDescription?
    let _numSamples: Int
    let _timings: [CMSampleTimingInfo]
    let _sizes: [Int]
    var _readiness: DataReadiness
    var _makeDataReady: ((CMSampleBuffer) -> OSStatus)?
    var _invalidate: ((CMSampleBuffer) -> Void)?
    var _isValid = true
    var _outputPresentationTimeStamp: CMTime?
    var _sampleAttachments: [NSMutableDictionary]?
    var _trackingObserver: _ObserverPair?
    let _attachmentStore = _AttachmentStore()
    /// Encoded audio's packets (CMAudioFormatDescription.swift), and a copy `…GetAudioStreamPacketDescriptionsPtr`
    /// hands out, made on first use.
    var _packetDescriptions: [AudioStreamPacketDescription]?
    /// A tagged buffer group's buffers (CMReadySampleBuffer.swift).
    var _taggedBuffers: [CMTaggedBuffer]?
    private var _packetPointer: UnsafeMutableBufferPointer<AudioStreamPacketDescription>?

    func _packetDescriptionsPointer() -> UnsafePointer<AudioStreamPacketDescription>? {
        lock.withLock {
            guard let packets = _packetDescriptions, !packets.isEmpty else { return nil }
            if _packetPointer == nil {
                let p = UnsafeMutableBufferPointer<AudioStreamPacketDescription>.allocate(capacity: packets.count)
                _ = p.initialize(from: packets)
                _packetPointer = p
            }
            return _packetPointer?.baseAddress.map { UnsafePointer($0) }
        }
    }

    deinit { _packetPointer?.deallocate() }

    init(dataBuffer: CMBlockBuffer?, dataReady: Bool, formatDescription: CMFormatDescription?, numSamples: Int,
         timings: [CMSampleTimingInfo], sizes: [Int], makeDataReady: ((CMSampleBuffer) -> OSStatus)?) {
        _dataBuffer = dataBuffer
        _formatDescription = formatDescription
        _numSamples = numSamples
        _timings = timings
        _sizes = sizes
        _readiness = dataReady ? .ready : .notReady
        _makeDataReady = makeDataReady
    }

    /// Checks the arguments of the creating functions as iOS does.
    static func _validate(dataBuffer: CMBlockBuffer?, dataReady: Bool, numSamples: Int, timings: [CMSampleTimingInfo],
                          sizes: [Int]) -> OSStatus {
        guard numSamples >= 0 else { return kCMSampleBufferError_InvalidEntryCount }
        guard timings.count <= 1 || timings.count == numSamples else { return kCMSampleBufferError_InvalidEntryCount }
        guard sizes.count <= 1 || sizes.count == numSamples else { return kCMSampleBufferError_InvalidEntryCount }
        if numSamples > 0, dataBuffer == nil, dataReady, !sizes.isEmpty, sizes.contains(where: { $0 > 0 }) {
            return kCMSampleBufferError_RequiredParameterMissing
        }
        return _noErr
    }

    public static func == (left: CMSampleBuffer, right: CMSampleBuffer) -> Bool { left === right }
    public func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }

    public static var typeID: CFTypeID { 81 }

    // MARK: Making

    /// A buffer of samples whose data is ready.
    public convenience init(dataBuffer: CMBlockBuffer?, formatDescription: CMFormatDescription?, numSamples: CMItemCount,
                            sampleTimings: [CMSampleTimingInfo], sampleSizes: [Int]) throws {
        try _check(Self._validate(dataBuffer: dataBuffer, dataReady: true, numSamples: numSamples, timings: sampleTimings,
                                  sizes: sampleSizes))
        self.init(dataBuffer: dataBuffer, dataReady: true, formatDescription: formatDescription, numSamples: numSamples,
                  timings: sampleTimings, sizes: sampleSizes, makeDataReady: nil)
    }

    /// A buffer of samples whose data `makeDataReadyHandler` makes ready when it's asked for.
    public convenience init(dataBuffer: CMBlockBuffer?, dataReady: Bool = false, formatDescription: CMFormatDescription?,
                            numSamples: CMItemCount, sampleTimings: [CMSampleTimingInfo], sampleSizes: [Int],
                            makeDataReadyHandler: @escaping CMSampleBufferMakeDataReadyHandler) throws {
        try _check(Self._validate(dataBuffer: dataBuffer, dataReady: dataReady, numSamples: numSamples, timings: sampleTimings,
                                  sizes: sampleSizes))
        self.init(dataBuffer: dataBuffer, dataReady: dataReady, formatDescription: formatDescription, numSamples: numSamples,
                  timings: sampleTimings, sizes: sampleSizes, makeDataReady: makeDataReadyHandler)
    }

    /// A copy that shares the data buffer.
    public convenience init(copying sampleBuffer: CMSampleBuffer) throws {
        try self.init(copying: sampleBuffer, withNewTiming: sampleBuffer._timings)
    }

    /// A copy with other timings.
    public convenience init(copying sampleBuffer: CMSampleBuffer, withNewTiming sampleTimings: [CMSampleTimingInfo]) throws {
        guard sampleTimings.count <= 1 || sampleTimings.count == sampleBuffer._numSamples else {
            throw CMSampleBuffer.Error.invalidEntryCount
        }
        self.init(dataBuffer: sampleBuffer._dataBuffer, dataReady: sampleBuffer.dataReadiness == .ready,
                  formatDescription: sampleBuffer._formatDescription, numSamples: sampleBuffer._numSamples,
                  timings: sampleTimings, sizes: sampleBuffer._sizes, makeDataReady: nil)
        _readiness = sampleBuffer.dataReadiness
        _packetDescriptions = sampleBuffer._packetDescriptions
        _taggedBuffers = sampleBuffer._taggedBuffers
        _sampleAttachments = sampleBuffer._sampleAttachments?.map { $0.mutableCopy() as! NSMutableDictionary }
        for (k, v) in sampleBuffer._attachmentStore.all() { _attachmentStore.set(k, v) }
    }

    /// A buffer of some of the samples, with their part of the data.
    public convenience init(copying sampleBuffer: CMSampleBuffer, forRange range: Range<Int>) throws {
        let b = try sampleBuffer._copy(range: range)
        self.init(dataBuffer: b._dataBuffer, dataReady: b._readiness == .ready, formatDescription: b._formatDescription,
                  numSamples: b._numSamples, timings: b._timings, sizes: b._sizes, makeDataReady: nil)
        _packetDescriptions = b._packetDescriptions
        _sampleAttachments = b._sampleAttachments
        for (k, v) in b._attachmentStore.all() { _attachmentStore.set(k, v) }
    }

    func _copy(range: Range<Int>) throws -> CMSampleBuffer {
        guard range.lowerBound >= 0, range.upperBound <= _numSamples, !range.isEmpty else { throw Error.sampleIndexOutOfRange }
        if _numSamples > 1, _sizes.isEmpty, _dataBuffer != nil { throw Error.cannotSubdivide }
        let timings: [CMSampleTimingInfo] = _timings.count <= 1
            ? _timings.isEmpty ? [] : [try sampleTimingInfo(at: range.lowerBound)].map { t in
                CMSampleTimingInfo(duration: _timings[0].duration, presentationTimeStamp: t.presentationTimeStamp,
                                   decodeTimeStamp: t.decodeTimeStamp)
            }
            : Array(_timings[range])
        let sizes: [Int] = _sizes.count <= 1 ? _sizes : Array(_sizes[range])
        var data: CMBlockBuffer?
        if let source = _dataBuffer {
            let offset = (0..<range.lowerBound).reduce(0) { $0 + sampleSize(at: $1) }
            let length = range.reduce(0) { $0 + sampleSize(at: $1) }
            let b = CMBlockBuffer()
            b.pieces = source._pieces(offset..<(offset + length))
            data = b
        }
        let copy = CMSampleBuffer(dataBuffer: data, dataReady: dataReadiness == .ready, formatDescription: _formatDescription,
                                  numSamples: range.count, timings: timings, sizes: sizes, makeDataReady: nil)
        copy._sampleAttachments = _sampleAttachments.map { a in range.map { a[$0].mutableCopy() as! NSMutableDictionary } }
        if let packets = _packetDescriptions, packets.count == _numSamples {
            let base = packets[range.lowerBound].mStartOffset
            copy._packetDescriptions = packets[range].map {
                AudioStreamPacketDescription(mStartOffset: $0.mStartOffset - base, mVariableFramesInPacket: $0.mVariableFramesInPacket,
                                             mDataByteSize: $0.mDataByteSize)
            }
        }
        _propagate(from: _attachmentStore, to: copy._attachmentStore)
        return copy
    }

    // MARK: Data

    public var dataBuffer: CMBlockBuffer? { lock.withLock { _dataBuffer } }

    /// Gives a buffer made without one its data buffer.
    public func setDataBuffer(_ dataBuffer: CMBlockBuffer) throws {
        try lock.withLock {
            guard _dataBuffer == nil else { throw Error.alreadyHasDataBuffer }
            _dataBuffer = dataBuffer
        }
    }

    public enum DataReadiness: Hashable, Sendable {
        case notReady
        case ready
        case failed(OSStatus)
    }

    public var dataReadiness: CMSampleBuffer.DataReadiness { lock.withLock { _readiness } }

    /// Marks the data ready (posting `dataBecameReady`), failed (posting `dataFailed`) or not ready.
    public func setDataReadiness(_ newValue: CMSampleBuffer.DataReadiness) throws {
        let changed: Bool = lock.withLock {
            guard _isValid else { return false }
            let was = _readiness
            _readiness = newValue
            return was != newValue
        }
        guard lock.withLock({ _isValid }) else { throw Error.invalidated }
        guard changed else { return }
        switch newValue {
        case .ready: NotificationCenter.default.post(name: CMSampleBuffer.dataBecameReady, object: self)
        case .failed(let status):
            NotificationCenter.default.post(name: CMSampleBuffer.dataFailed, object: self,
                                            userInfo: [CMSampleBuffer.NotificationKey.status.rawValue: NSNumber(value: status)])
        case .notReady: break
        }
    }

    /// Asks the buffer's handler to make the data ready, if it isn't.
    public func makeDataReady() throws {
        switch dataReadiness {
        case .ready: return
        case .failed(let status): throw _error(status)
        case .notReady:
            guard let make = lock.withLock({ _makeDataReady }) else { throw Error.bufferNotReady }
            let status = make(self)
            if status == _noErr { try setDataReadiness(.ready) } else { throw _error(status) }
        }
    }

    /// Becomes ready when the other buffer does, or fails when it does.
    public func trackDataReadiness(_ sampleBufferToTrack: CMSampleBuffer) throws {
        let current = sampleBufferToTrack.dataReadiness
        if current != .notReady {
            try setDataReadiness(current)
            return
        }
        let center = NotificationCenter.default
        var observers: [NSObjectProtocol] = []
        let update: @Sendable (Notification) -> Void = { [weak self] _ in
            guard let self else { return }
            let state = sampleBufferToTrack.dataReadiness
            if state != .notReady { try? self.setDataReadiness(state) }
        }
        observers.append(center.addObserver(forName: CMSampleBuffer.dataBecameReady, object: sampleBufferToTrack, queue: nil, using: update))
        observers.append(center.addObserver(forName: CMSampleBuffer.dataFailed, object: sampleBufferToTrack, queue: nil, using: update))
        lock.withLock { _trackingObserver = _ObserverPair(observers) }
    }

    // MARK: Validity

    public var isValid: Bool { lock.withLock { _isValid } }

    /// Makes the buffer invalid, calling its invalidate handler once.
    public func invalidate() throws {
        let handler: ((CMSampleBuffer) -> Void)? = lock.withLock {
            guard _isValid else { return nil }
            _isValid = false
            defer { _invalidate = nil }
            return _invalidate
        }
        handler?(self)
    }

    public func setInvalidateHandler(_ body: @escaping (CMSampleBuffer) throws -> Void) throws {
        try lock.withLock {
            guard _isValid else { throw Error.invalidated }
            _invalidate = { try? body($0) }
        }
    }

    // MARK: Timing

    public var numSamples: Int { _numSamples }

    /// Every sample's timing, from the single entry the buffer may have been made with.
    var _expandedTimings: [CMSampleTimingInfo] {
        guard _timings.count == 1, _numSamples > 1 else { return _timings }
        let t = _timings[0]
        return (0..<_numSamples).map { i in
            let offset = CMTimeMultiply(t.duration, multiplier: Int32(truncatingIfNeeded: i))
            return CMSampleTimingInfo(duration: t.duration,
                                      presentationTimeStamp: t.presentationTimeStamp.isValid ? t.presentationTimeStamp + offset : .invalid,
                                      decodeTimeStamp: t.decodeTimeStamp.isValid ? t.decodeTimeStamp + offset : .invalid)
        }
    }

    /// The samples' total duration.
    public var duration: CMTime {
        guard !_timings.isEmpty else { return .invalid }
        if _timings.count == 1 { return CMTimeMultiply(_timings[0].duration, multiplier: Int32(truncatingIfNeeded: max(_numSamples, 1))) }
        return _timings.dropFirst().reduce(_timings[0].duration) { $0 + $1.duration }
    }

    /// The earliest presentation time of the samples.
    public var presentationTimeStamp: CMTime {
        let all = _expandedTimings.map(\.presentationTimeStamp).filter(\.isValid)
        return all.min() ?? .invalid
    }

    /// The earliest decode time of the samples.
    public var decodeTimeStamp: CMTime {
        let all = _expandedTimings.map(\.decodeTimeStamp).filter(\.isValid)
        return all.min() ?? .invalid
    }

    /// The duration once trimmed by the trim attachments and scaled by the speed multiplier.
    public var outputDuration: CMTime {
        var d = duration
        guard d.isNumeric else { return d }
        if let trim = _attachmentTime(kCMSampleBufferAttachmentKey_TrimDurationAtStart) { d = d - trim }
        if let trim = _attachmentTime(kCMSampleBufferAttachmentKey_TrimDurationAtEnd) { d = d - trim }
        if let speed = _attachmentNumber(kCMSampleBufferAttachmentKey_SpeedMultiplier), speed > 0 {
            d = CMTimeMultiplyByFloat64(d, multiplier: 1 / speed)
        }
        return d
    }

    /// The presentation time once the start trim is taken off, unless one was set.
    public var outputPresentationTimeStamp: CMTime {
        if let t = lock.withLock({ _outputPresentationTimeStamp }) { return t }
        let pts = presentationTimeStamp
        guard pts.isNumeric, let trim = _attachmentTime(kCMSampleBufferAttachmentKey_TrimDurationAtStart) else { return pts }
        return pts + trim
    }

    public func setOutputPresentationTimeStamp(_ pts: CMTime) throws {
        lock.withLock { _outputPresentationTimeStamp = pts }
    }

    public var outputDecodeTimeStamp: CMTime {
        let dts = decodeTimeStamp
        guard dts.isNumeric else { return dts }
        return dts + (outputPresentationTimeStamp - presentationTimeStamp)
    }

    private func _attachmentTime(_ key: String) -> CMTime? {
        guard let v = _attachmentStore.get(key)?.value else { return nil }
        if let t = v as? CMTime { return t }
        if let d = v as? CFDictionary { let t = CMTimeMakeFromDictionary(d); return t.isValid ? t : nil }
        if let d = v as? NSDictionary {
            let t = CMTimeMakeFromDictionary(d as? [AnyHashable: Any])
            return t.isValid ? t : nil
        }
        return nil
    }

    private func _attachmentNumber(_ key: String) -> Double? { _number(_attachmentStore.get(key)?.value) }

    /// The timing entries the buffer was made with.
    public func sampleTimingInfos() throws -> [CMSampleTimingInfo] {
        guard !_timings.isEmpty else { throw Error.bufferHasNoSampleTimingInfo }
        return _timings
    }

    /// The entries with the output times.
    public func outputSampleTimingInfos() throws -> [CMSampleTimingInfo] {
        let shift = outputPresentationTimeStamp - presentationTimeStamp
        return try sampleTimingInfos().map { t in
            CMSampleTimingInfo(duration: t.duration,
                               presentationTimeStamp: t.presentationTimeStamp.isValid ? t.presentationTimeStamp + shift : .invalid,
                               decodeTimeStamp: t.decodeTimeStamp.isValid ? t.decodeTimeStamp + shift : .invalid)
        }
    }

    /// One sample's timing.
    public func sampleTimingInfo(at sampleIndex: CMItemIndex) throws -> CMSampleTimingInfo {
        guard !_timings.isEmpty else { throw Error.bufferHasNoSampleTimingInfo }
        guard sampleIndex >= 0, sampleIndex < max(_numSamples, 1) else { throw Error.sampleIndexOutOfRange }
        return _expandedTimings[min(sampleIndex, _expandedTimings.count - 1)]
    }

    // MARK: Sizes

    /// The size entries the buffer was made with.
    public func sampleSizes() throws -> [Int] {
        guard !_sizes.isEmpty else { throw Error.bufferHasNoSampleSizes }
        return _sizes
    }

    /// One sample's size in bytes, zero when the buffer has no sizes or the index is out of range.
    public func sampleSize(at sampleIndex: Int) -> Int {
        guard sampleIndex >= 0, sampleIndex < _numSamples, !_sizes.isEmpty else { return 0 }
        return _sizes.count == 1 ? _sizes[0] : _sizes[sampleIndex]
    }

    public var totalSampleSize: Int {
        _sizes.count == 1 ? _sizes[0] * _numSamples : _sizes.reduce(0, +)
    }

    public var formatDescription: CMFormatDescription? { _formatDescription }

    // MARK: Attachments

    public var attachments: CMAttachmentBearerAttachments {
        get { CMAttachmentBearerAttachments(store: _attachmentStore) }
        set {
            _attachmentStore.removeAll()
            for (k, v) in newValue.store.all() { _attachmentStore.set(k, v) }
        }
    }

    public func propagateAttachments<T>(to destination: T) where T: CMAttachmentBearerProtocol {
        _propagate(from: _attachmentStore, to: destination.attachments.store)
    }

    /// The per-sample attachment dictionaries, made (empty) the first time.
    func _perSample(create: Bool) -> [NSMutableDictionary]? {
        lock.withLock {
            if _sampleAttachments == nil, create { _sampleAttachments = (0..<_numSamples).map { _ in NSMutableDictionary() } }
            return _sampleAttachments
        }
    }

    /// One sample's attachments. Changing them changes the buffer's.
    public struct PerSampleAttachmentsDictionary: Sequence, @unchecked Sendable {
        let dictionary: NSMutableDictionary

        public struct Key: RawRepresentable, Hashable, @unchecked Sendable {
            public typealias RawValue = CFString
            public var rawValue: CFString
            public init(rawValue: CFString) { self.rawValue = rawValue }
        }

        public typealias Element = (key: CMSampleBuffer.PerSampleAttachmentsDictionary.Key, value: Any)

        public struct Iterator: IteratorProtocol, @unchecked Sendable {
            public typealias Element = (key: CMSampleBuffer.PerSampleAttachmentsDictionary.Key, value: Any)
            var entries: [(key: Key, value: Any)]
            public mutating func next() -> (key: CMSampleBuffer.PerSampleAttachmentsDictionary.Key, value: Any)? {
                entries.isEmpty ? nil : entries.removeFirst()
            }
        }

        public func makeIterator() -> CMSampleBuffer.PerSampleAttachmentsDictionary.Iterator {
            Iterator(entries: dictionary.compactMap { k, v in
                guard let s = (k as? String) ?? (k as? NSString).map({ String(describing: $0) }) else { return nil }
                return (Key(rawValue: s), v)
            })
        }

        public subscript(key: CMSampleBuffer.PerSampleAttachmentsDictionary.Key) -> Any? {
            get { dictionary[NSString(string: key.rawValue)] }
            nonmutating set { dictionary[NSString(string: key.rawValue)] = newValue.map(_plistObject) }
        }
    }

    public struct SampleAttachmentsArray: Collection, @unchecked Sendable {
        let buffer: CMSampleBuffer
        public typealias Element = CMSampleBuffer.PerSampleAttachmentsDictionary
        public typealias Index = Int
        public typealias Indices = DefaultIndices<CMSampleBuffer.SampleAttachmentsArray>
        public typealias Iterator = IndexingIterator<CMSampleBuffer.SampleAttachmentsArray>
        public typealias SubSequence = Slice<CMSampleBuffer.SampleAttachmentsArray>
        public var startIndex: Int { 0 }
        public var endIndex: Int { buffer._numSamples }
        public func index(after i: Int) -> Int { i + 1 }
        public subscript(sample: Int) -> CMSampleBuffer.PerSampleAttachmentsDictionary {
            PerSampleAttachmentsDictionary(dictionary: buffer._perSample(create: true)![sample])
        }
    }

    /// Each sample's attachments.
    public var sampleAttachments: CMSampleBuffer.SampleAttachmentsArray { SampleAttachmentsArray(buffer: self) }

    // MARK: Single samples

    public struct SingleSampleBuffers: Sequence, @unchecked Sendable {
        public typealias Element = CMSampleBuffer
        let buffer: CMSampleBuffer

        public struct Iterator: IteratorProtocol, @unchecked Sendable {
            public typealias Element = CMSampleBuffer
            let buffer: CMSampleBuffer
            var index = 0
            public mutating func next() -> CMSampleBuffer? {
                guard index < buffer._numSamples else { return nil }
                defer { index += 1 }
                return try? buffer._copy(range: index..<(index + 1))
            }
        }

        public func makeIterator() -> CMSampleBuffer.SingleSampleBuffers.Iterator { Iterator(buffer: buffer) }
    }

    /// A buffer for each sample.
    public func singleSampleBuffers() throws -> CMSampleBuffer.SingleSampleBuffers {
        if _numSamples > 1, _sizes.isEmpty, _dataBuffer != nil { throw Error.cannotSubdivide }
        return SingleSampleBuffers(buffer: self)
    }

    // MARK: Keys and notifications

    public struct AttachmentKey: RawRepresentable, Hashable, @unchecked Sendable {
        public typealias RawValue = CFString
        public var rawValue: CFString
        public init(rawValue: CFString) { self.rawValue = rawValue }
    }

    public struct NotificationKey: RawRepresentable, Hashable, @unchecked Sendable {
        public typealias RawValue = CFString
        public var rawValue: CFString
        public init(rawValue: CFString) { self.rawValue = rawValue }
    }

    /// Posted, with the buffer as object, when its data becomes ready.
    public static let dataBecameReady = NSNotification.Name(kCMSampleBufferNotification_DataBecameReady)
    /// Posted when making its data ready fails, with the status under `NotificationKey.status`.
    public static let dataFailed = NSNotification.Name(kCMSampleBufferNotification_DataFailed)

    public struct Error: Sendable {}

    public struct Flags: OptionSet, Sendable {
        public let rawValue: UInt32
        public init(rawValue: UInt32) { self.rawValue = rawValue }
    }
}

/// Two notification observers removed together.
final class _ObserverPair: NSObject, @unchecked Sendable {
    let observers: [NSObjectProtocol]
    init(_ observers: [NSObjectProtocol]) { self.observers = observers }
    deinit { for o in observers { NotificationCenter.default.removeObserver(o) } }
}

// MARK: - Functions

public func CMSampleBufferGetTypeID() -> CFTypeID { CMSampleBuffer.typeID }

private func _timings(_ count: CMItemCount, _ array: UnsafePointer<CMSampleTimingInfo>?) -> [CMSampleTimingInfo] {
    guard count > 0, let array else { return [] }
    return Array(UnsafeBufferPointer(start: array, count: count))
}

private func _sizes(_ count: CMItemCount, _ array: UnsafePointer<Int>?) -> [Int] {
    guard count > 0, let array else { return [] }
    return Array(UnsafeBufferPointer(start: array, count: count))
}

private func _status(_ body: () throws -> Void) -> OSStatus {
    do {
        try body()
        return _noErr
    } catch let e as NSError {
        return OSStatus(truncatingIfNeeded: e.code)
    }
}

private func _create(dataBuffer: CMBlockBuffer?, dataReady: Bool, makeDataReady: ((CMSampleBuffer) -> OSStatus)?,
                     formatDescription: CMFormatDescription?, numSamples: CMItemCount, timings: [CMSampleTimingInfo], sizes: [Int],
                     out: UnsafeMutablePointer<CMSampleBuffer?>) -> OSStatus {
    let status = CMSampleBuffer._validate(dataBuffer: dataBuffer, dataReady: dataReady, numSamples: numSamples, timings: timings,
                                          sizes: sizes)
    guard status == _noErr else { return status }
    out.pointee = CMSampleBuffer(dataBuffer: dataBuffer, dataReady: dataReady, formatDescription: formatDescription,
                                 numSamples: numSamples, timings: timings, sizes: sizes, makeDataReady: makeDataReady)
    return _noErr
}

public func CMSampleBufferCreate(allocator: CFAllocator?, dataBuffer: CMBlockBuffer?, dataReady: Bool,
                                 makeDataReadyCallback: CMSampleBufferMakeDataReadyCallback?,
                                 refcon makeDataReadyRefcon: UnsafeMutableRawPointer?, formatDescription: CMFormatDescription?,
                                 sampleCount numSamples: CMItemCount, sampleTimingEntryCount numSampleTimingEntries: CMItemCount,
                                 sampleTimingArray: UnsafePointer<CMSampleTimingInfo>?, sampleSizeEntryCount numSampleSizeEntries: CMItemCount,
                                 sampleSizeArray: UnsafePointer<Int>?, sampleBufferOut: UnsafeMutablePointer<CMSampleBuffer?>) -> OSStatus {
    let refcon = makeDataReadyRefcon
    return _create(dataBuffer: dataBuffer, dataReady: dataReady, makeDataReady: makeDataReadyCallback.map { cb in { cb($0, refcon) } },
                   formatDescription: formatDescription, numSamples: numSamples,
                   timings: _timings(numSampleTimingEntries, sampleTimingArray), sizes: _sizes(numSampleSizeEntries, sampleSizeArray),
                   out: sampleBufferOut)
}

public func CMSampleBufferCreateWithMakeDataReadyHandler(_ allocator: CFAllocator?, _ dataBuffer: CMBlockBuffer?, _ dataReady: Bool,
                                                         _ formatDescription: CMFormatDescription?, _ numSamples: CMItemCount,
                                                         _ numSampleTimingEntries: CMItemCount,
                                                         _ sampleTimingArray: UnsafePointer<CMSampleTimingInfo>?,
                                                         _ numSampleSizeEntries: CMItemCount, _ sampleSizeArray: UnsafePointer<Int>?,
                                                         _ sampleBufferOut: UnsafeMutablePointer<CMSampleBuffer?>,
                                                         _ makeDataReadyHandler: CMSampleBufferMakeDataReadyHandler?) -> OSStatus {
    _create(dataBuffer: dataBuffer, dataReady: dataReady, makeDataReady: makeDataReadyHandler, formatDescription: formatDescription,
            numSamples: numSamples, timings: _timings(numSampleTimingEntries, sampleTimingArray),
            sizes: _sizes(numSampleSizeEntries, sampleSizeArray), out: sampleBufferOut)
}

public func CMSampleBufferCreateReady(allocator: CFAllocator?, dataBuffer: CMBlockBuffer?, formatDescription: CMFormatDescription?,
                                      sampleCount numSamples: CMItemCount, sampleTimingEntryCount numSampleTimingEntries: CMItemCount,
                                      sampleTimingArray: UnsafePointer<CMSampleTimingInfo>?,
                                      sampleSizeEntryCount numSampleSizeEntries: CMItemCount, sampleSizeArray: UnsafePointer<Int>?,
                                      sampleBufferOut: UnsafeMutablePointer<CMSampleBuffer?>) -> OSStatus {
    _create(dataBuffer: dataBuffer, dataReady: true, makeDataReady: nil, formatDescription: formatDescription, numSamples: numSamples,
            timings: _timings(numSampleTimingEntries, sampleTimingArray), sizes: _sizes(numSampleSizeEntries, sampleSizeArray),
            out: sampleBufferOut)
}

public func CMSampleBufferCreateCopy(allocator: CFAllocator?, sampleBuffer sbuf: CMSampleBuffer,
                                     sampleBufferOut: UnsafeMutablePointer<CMSampleBuffer?>) -> OSStatus {
    _status { sampleBufferOut.pointee = try CMSampleBuffer(copying: sbuf) }
}

public func CMSampleBufferCreateCopyWithNewTiming(allocator: CFAllocator?, sampleBuffer originalSBuf: CMSampleBuffer,
                                                  sampleTimingEntryCount numSampleTimingEntries: CMItemCount,
                                                  sampleTimingArray: UnsafePointer<CMSampleTimingInfo>?,
                                                  sampleBufferOut: UnsafeMutablePointer<CMSampleBuffer?>) -> OSStatus {
    _status {
        sampleBufferOut.pointee = try CMSampleBuffer(copying: originalSBuf,
                                                     withNewTiming: _timings(numSampleTimingEntries, sampleTimingArray))
    }
}

public func CMSampleBufferCopySampleBufferForRange(allocator: CFAllocator?, sampleBuffer sbuf: CMSampleBuffer, sampleRange: CFRange,
                                                   sampleBufferOut: UnsafeMutablePointer<CMSampleBuffer?>) -> OSStatus {
    _status { sampleBufferOut.pointee = try sbuf._copy(range: sampleRange.location..<(sampleRange.location + sampleRange.length)) }
}

public func CMSampleBufferCallForEachSample(_ sbuf: CMSampleBuffer,
                                            callback: (CMSampleBuffer, CMItemCount, UnsafeMutableRawPointer?) -> OSStatus,
                                            refcon: UnsafeMutableRawPointer?) -> OSStatus {
    CMSampleBufferCallBlockForEachSample(sbuf) { callback($0, $1, refcon) }
}

/// Calls `handler` with a buffer of each sample and its index, stopping at the first error it returns.
public func CMSampleBufferCallBlockForEachSample(_ sbuf: CMSampleBuffer, _ handler: (CMSampleBuffer, CMItemCount) -> OSStatus) -> OSStatus {
    if sbuf._numSamples > 1, sbuf._sizes.isEmpty, sbuf._dataBuffer != nil { return kCMSampleBufferError_CannotSubdivide }
    for i in 0..<sbuf._numSamples {
        guard let one = try? sbuf._copy(range: i..<(i + 1)) else { return kCMSampleBufferError_CannotSubdivide }
        let status = handler(one, i)
        if status != _noErr { return status }
    }
    return _noErr
}

public func CMSampleBufferDataIsReady(_ sbuf: CMSampleBuffer) -> Bool { sbuf.dataReadiness == .ready }

public func CMSampleBufferGetDataBuffer(_ sbuf: CMSampleBuffer) -> CMBlockBuffer? { sbuf.dataBuffer }

public func CMSampleBufferSetDataBuffer(_ sbuf: CMSampleBuffer, newValue dataBuffer: CMBlockBuffer) -> OSStatus {
    _status { try sbuf.setDataBuffer(dataBuffer) }
}

public func CMSampleBufferGetDecodeTimeStamp(_ sbuf: CMSampleBuffer) -> CMTime { sbuf.decodeTimeStamp }
public func CMSampleBufferGetDuration(_ sbuf: CMSampleBuffer) -> CMTime { sbuf.duration }
public func CMSampleBufferGetFormatDescription(_ sbuf: CMSampleBuffer) -> CMFormatDescription? { sbuf.formatDescription }
public func CMSampleBufferGetNumSamples(_ sbuf: CMSampleBuffer) -> CMItemCount { sbuf.numSamples }
public func CMSampleBufferGetOutputDecodeTimeStamp(_ sbuf: CMSampleBuffer) -> CMTime { sbuf.outputDecodeTimeStamp }
public func CMSampleBufferGetOutputDuration(_ sbuf: CMSampleBuffer) -> CMTime { sbuf.outputDuration }
public func CMSampleBufferGetOutputPresentationTimeStamp(_ sbuf: CMSampleBuffer) -> CMTime { sbuf.outputPresentationTimeStamp }
public func CMSampleBufferGetPresentationTimeStamp(_ sbuf: CMSampleBuffer) -> CMTime { sbuf.presentationTimeStamp }
public func CMSampleBufferGetSampleSize(_ sbuf: CMSampleBuffer, at sampleIndex: CMItemIndex) -> Int { sbuf.sampleSize(at: sampleIndex) }
public func CMSampleBufferGetTotalSampleSize(_ sbuf: CMSampleBuffer) -> Int { sbuf.totalSampleSize }
public func CMSampleBufferIsValid(_ sbuf: CMSampleBuffer) -> Bool { sbuf.isValid }

public func CMSampleBufferSetOutputPresentationTimeStamp(_ sbuf: CMSampleBuffer, newValue outputPresentationTimeStamp: CMTime) -> OSStatus {
    _status { try sbuf.setOutputPresentationTimeStamp(outputPresentationTimeStamp) }
}

private func _fill<T>(_ entries: [T], count: CMItemCount, out: UnsafeMutablePointer<T>?, needed: UnsafeMutablePointer<CMItemCount>?) -> OSStatus {
    needed?.pointee = entries.count
    guard let out else { return _noErr }
    guard count >= entries.count else { return kCMSampleBufferError_ArrayTooSmall }
    for (i, e) in entries.enumerated() { out[i] = e }
    return _noErr
}

public func CMSampleBufferGetSampleTimingInfoArray(_ sbuf: CMSampleBuffer, entryCount numSampleTimingEntries: CMItemCount,
                                                   arrayToFill timingArrayOut: UnsafeMutablePointer<CMSampleTimingInfo>?,
                                                   entriesNeededOut timingArrayEntriesNeededOut: UnsafeMutablePointer<CMItemCount>?) -> OSStatus {
    guard let timings = try? sbuf.sampleTimingInfos() else {
        timingArrayEntriesNeededOut?.pointee = 0
        return kCMSampleBufferError_BufferHasNoSampleTimingInfo
    }
    return _fill(timings, count: numSampleTimingEntries, out: timingArrayOut, needed: timingArrayEntriesNeededOut)
}

public func CMSampleBufferGetOutputSampleTimingInfoArray(_ sbuf: CMSampleBuffer, entryCount timingArrayEntries: CMItemCount,
                                                         arrayToFill timingArrayOut: UnsafeMutablePointer<CMSampleTimingInfo>?,
                                                         entriesNeededOut timingArrayEntriesNeededOut: UnsafeMutablePointer<CMItemCount>?) -> OSStatus {
    guard let timings = try? sbuf.outputSampleTimingInfos() else {
        timingArrayEntriesNeededOut?.pointee = 0
        return kCMSampleBufferError_BufferHasNoSampleTimingInfo
    }
    return _fill(timings, count: timingArrayEntries, out: timingArrayOut, needed: timingArrayEntriesNeededOut)
}

public func CMSampleBufferGetSampleTimingInfo(_ sbuf: CMSampleBuffer, at sampleIndex: CMItemIndex,
                                              timingInfoOut: UnsafeMutablePointer<CMSampleTimingInfo>) -> OSStatus {
    _status { timingInfoOut.pointee = try sbuf.sampleTimingInfo(at: sampleIndex) }
}

public func CMSampleBufferGetSampleSizeArray(_ sbuf: CMSampleBuffer, entryCount sizeArrayEntries: CMItemCount,
                                             arrayToFill sizeArrayOut: UnsafeMutablePointer<Int>?,
                                             entriesNeededOut sizeArrayEntriesNeededOut: UnsafeMutablePointer<CMItemCount>?) -> OSStatus {
    guard let sizes = try? sbuf.sampleSizes() else {
        sizeArrayEntriesNeededOut?.pointee = 0
        return kCMSampleBufferError_BufferHasNoSampleSizes
    }
    return _fill(sizes, count: sizeArrayEntries, out: sizeArrayOut, needed: sizeArrayEntriesNeededOut)
}

/// The per-sample attachment dictionaries (`NSMutableDictionary`s, which may be changed in place).
public func CMSampleBufferGetSampleAttachmentsArray(_ sbuf: CMSampleBuffer, createIfNecessary: Bool) -> CFArray? {
    sbuf._perSample(create: createIfNecessary)
}

public func CMSampleBufferHasDataFailed(_ sbuf: CMSampleBuffer, statusOut: UnsafeMutablePointer<OSStatus>?) -> Bool {
    if case .failed(let status) = sbuf.dataReadiness {
        statusOut?.pointee = status
        return true
    }
    statusOut?.pointee = _noErr
    return false
}

public func CMSampleBufferInvalidate(_ sbuf: CMSampleBuffer) -> OSStatus { _status { try sbuf.invalidate() } }

public func CMSampleBufferMakeDataReady(_ sbuf: CMSampleBuffer) -> OSStatus { _status { try sbuf.makeDataReady() } }

public func CMSampleBufferSetDataFailed(_ sbuf: CMSampleBuffer, status: OSStatus) -> OSStatus {
    _status { try sbuf.setDataReadiness(.failed(status)) }
}

public func CMSampleBufferSetDataReady(_ sbuf: CMSampleBuffer) -> OSStatus { _status { try sbuf.setDataReadiness(.ready) } }

public func CMSampleBufferSetInvalidateCallback(_ sbuf: CMSampleBuffer, callback invalidateCallback: @escaping CMSampleBufferInvalidateCallback,
                                                refcon invalidateRefCon: UInt64) -> OSStatus {
    _status { try sbuf.setInvalidateHandler { invalidateCallback($0, invalidateRefCon) } }
}

public func CMSampleBufferSetInvalidateHandler(_ sbuf: CMSampleBuffer,
                                               invalidateHandler: @escaping CMSampleBufferInvalidateHandler) -> OSStatus {
    _status { try sbuf.setInvalidateHandler(invalidateHandler) }
}

public func CMSampleBufferTrackDataReadiness(_ sbuf: CMSampleBuffer, sampleBufferToTrack: CMSampleBuffer) -> OSStatus {
    _status { try sbuf.trackDataReadiness(sampleBufferToTrack) }
}

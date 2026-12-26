// Audio format descriptions (a stream description, a channel layout and a magic cookie) and the audio parts of
// sample buffers: packet descriptions for encoded audio, and linear PCM samples as audio buffer lists. Pure Swift.
import Foundation
#if canImport(Android)
import Android
#endif

/// The audio parts of a format description, in memory that lives as long as the description, as the `Get…`
/// functions hand out pointers into it.
final class _AudioParts: Equatable, @unchecked Sendable {
    let streamDescriptionPointer: UnsafeMutablePointer<AudioStreamBasicDescription>
    /// The layout as the C structure's bytes (its descriptions follow it), or nil.
    let layoutBytes: [UInt8]?
    private let layoutPointer: UnsafeMutableRawPointer?
    let magicCookie: Data?
    private let cookiePointer: UnsafeMutableRawPointer?
    private let formatListPointer: UnsafeMutablePointer<AudioFormatListItem>

    var streamDescription: AudioStreamBasicDescription { streamDescriptionPointer.pointee }

    init(streamDescription: AudioStreamBasicDescription, layout: UnsafeRawBufferPointer?, magicCookie: Data?) {
        streamDescriptionPointer = .allocate(capacity: 1)
        streamDescriptionPointer.initialize(to: streamDescription)
        if let layout, layout.count > 0 {
            layoutBytes = Array(layout)
            let p = UnsafeMutableRawPointer.allocate(byteCount: max(layout.count, MemoryLayout<AudioChannelLayout>.size),
                                                     alignment: MemoryLayout<AudioChannelLayout>.alignment)
            p.initializeMemory(as: UInt8.self, repeating: 0, count: max(layout.count, MemoryLayout<AudioChannelLayout>.size))
            p.copyMemory(from: layout.baseAddress!, byteCount: layout.count)
            layoutPointer = p
        } else {
            layoutBytes = nil
            layoutPointer = nil
        }
        if let magicCookie, !magicCookie.isEmpty {
            self.magicCookie = magicCookie
            let p = UnsafeMutableRawPointer.allocate(byteCount: magicCookie.count, alignment: 16)
            magicCookie.withUnsafeBytes { p.copyMemory(from: $0.baseAddress!, byteCount: $0.count) }
            cookiePointer = p
        } else {
            self.magicCookie = nil
            cookiePointer = nil
        }
        formatListPointer = .allocate(capacity: 1)
        let tag = layoutPointer?.assumingMemoryBound(to: AudioChannelLayout.self).pointee.mChannelLayoutTag ?? 0
        formatListPointer.initialize(to: AudioFormatListItem(mASBD: streamDescription, mChannelLayoutTag: tag))
    }

    deinit {
        streamDescriptionPointer.deallocate()
        layoutPointer?.deallocate()
        cookiePointer?.deallocate()
        formatListPointer.deallocate()
    }

    static func == (a: _AudioParts, b: _AudioParts) -> Bool {
        a.streamDescription == b.streamDescription && a.layoutBytes == b.layoutBytes && a.magicCookie == b.magicCookie
    }

    var layout: UnsafePointer<AudioChannelLayout>? {
        layoutPointer.map { UnsafePointer($0.assumingMemoryBound(to: AudioChannelLayout.self)) }
    }

    var cookie: UnsafeRawPointer? { cookiePointer.map(UnsafeRawPointer.init) }
    var formatList: UnsafePointer<AudioFormatListItem> { UnsafePointer(formatListPointer) }

    /// Whether the stream is linear PCM.
    var isPCM: Bool { streamDescription.mFormatID == kAudioFormatLinearPCM }
    var isNonInterleaved: Bool { streamDescription.mFormatFlags & kAudioFormatFlagIsNonInterleaved != 0 }
}

/// The bytes of a channel layout with `count` descriptions after the first, as the C structure has them.
func _layoutByteCount(_ layout: UnsafePointer<AudioChannelLayout>) -> Int {
    let extra = max(Int(layout.pointee.mNumberChannelDescriptions) - 1, 0)
    return MemoryLayout<AudioChannelLayout>.size + extra * MemoryLayout<AudioChannelDescription>.stride
}

extension CMFormatDescription {
    /// An audio description.
    public convenience init(audioStreamBasicDescription: AudioStreamBasicDescription, layoutSize: Int,
                            layout: UnsafePointer<AudioChannelLayout>?, magicCookie: Data?,
                            extensions: CMFormatDescription.Extensions? = nil) throws {
        guard audioStreamBasicDescription.mFormatID != 0 else { throw _error(kCMFormatDescriptionError_InvalidParameter) }
        let layoutBuffer = layout.map { UnsafeRawBufferPointer(start: $0, count: layoutSize > 0 ? layoutSize : _layoutByteCount($0)) }
        var ext: [String: Any]?
        if let extensions {
            var d: [String: Any] = [:]
            for (k, v) in extensions._storage { d[k] = v }
            ext = d
        }
        self.init(mediaType: kCMMediaType_Audio, mediaSubType: audioStreamBasicDescription.mFormatID, extensions: ext,
                  audio: _AudioParts(streamDescription: audioStreamBasicDescription, layout: layoutBuffer, magicCookie: magicCookie))
    }

    /// The stream description of an audio description, else nil.
    public var audioStreamBasicDescription: AudioStreamBasicDescription? { _audio?.streamDescription }

    /// The codec's configuration bytes (an AAC `esds` decoder configuration, for one), if the description has them.
    public var magicCookie: Data? { _audio?.magicCookie }

    public func withMagicCookie<R>(_ body: (UnsafeRawBufferPointer?) throws -> R) rethrows -> R {
        guard let parts = _audio, let cookie = parts.cookie, let data = parts.magicCookie else { return try body(nil) }
        return try body(UnsafeRawBufferPointer(start: cookie, count: data.count))
    }

    /// The formats the stream can be decoded as: here, the stream's own.
    public var audioFormatList: [AudioFormatListItem] { _audio.map { [$0.formatList.pointee] } ?? [] }
    public var richestDecodableFormat: AudioFormatListItem? { audioFormatList.first }
    public var mostCompatibleFormat: AudioFormatListItem? { audioFormatList.first }
}

public func CMAudioFormatDescriptionCreate(allocator: CFAllocator?, asbd: UnsafePointer<AudioStreamBasicDescription>, layoutSize: Int,
                                           layout: UnsafePointer<AudioChannelLayout>?, magicCookieSize: Int, magicCookie: UnsafeRawPointer?,
                                           extensions: CFDictionary?,
                                           formatDescriptionOut: UnsafeMutablePointer<CMAudioFormatDescription?>) -> OSStatus {
    let description = asbd.pointee
    guard description.mFormatID != 0, (magicCookieSize == 0) == (magicCookie == nil),
          layout == nil || layoutSize >= MemoryLayout<AudioChannelLayout>.size else {
        return kCMFormatDescriptionError_InvalidParameter
    }
    let cookie = magicCookie.map { Data(bytes: $0, count: magicCookieSize) }
    let parts = _AudioParts(streamDescription: description, layout: layout.map { UnsafeRawBufferPointer(start: $0, count: layoutSize) },
                            magicCookie: cookie)
    formatDescriptionOut.pointee = CMFormatDescription(mediaType: kCMMediaType_Audio, mediaSubType: description.mFormatID,
                                                       extensions: _stringKeyed(extensions), audio: parts)
    return _noErr
}

/// A linear PCM description that can hold the audio of all the descriptions: native-endian packed 32-bit float,
/// interleaved, at the highest sample rate and with the most channels among them.
public func CMAudioFormatDescriptionCreateSummary(allocator: CFAllocator?, formatDescriptionArray: CFArray, flags: UInt32,
                                                  formatDescriptionOut: UnsafeMutablePointer<CMAudioFormatDescription?>) -> OSStatus {
    let descriptions = formatDescriptionArray.compactMap { ($0 as? CMFormatDescription)?._audio?.streamDescription }
    guard !descriptions.isEmpty, descriptions.count == formatDescriptionArray.count else {
        return kCMFormatDescriptionError_InvalidParameter
    }
    let rate = descriptions.map(\.mSampleRate).max() ?? 0
    let channels = descriptions.map(\.mChannelsPerFrame).max() ?? 0
    var summary = AudioStreamBasicDescription(mSampleRate: rate, mFormatID: kAudioFormatLinearPCM,
                                              mFormatFlags: kAudioFormatFlagsNativeFloatPacked, mBytesPerPacket: 4 * channels,
                                              mFramesPerPacket: 1, mBytesPerFrame: 4 * channels, mChannelsPerFrame: channels,
                                              mBitsPerChannel: 32, mReserved: 0)
    return CMAudioFormatDescriptionCreate(allocator: allocator, asbd: &summary, layoutSize: 0, layout: nil, magicCookieSize: 0,
                                          magicCookie: nil, extensions: nil, formatDescriptionOut: formatDescriptionOut)
}

public func CMAudioFormatDescriptionGetStreamBasicDescription(_ desc: CMAudioFormatDescription) -> UnsafePointer<AudioStreamBasicDescription>? {
    desc._audio.map { UnsafePointer($0.streamDescriptionPointer) }
}

public func CMAudioFormatDescriptionGetChannelLayout(_ desc: CMAudioFormatDescription,
                                                     sizeOut: UnsafeMutablePointer<Int>?) -> UnsafePointer<AudioChannelLayout>? {
    sizeOut?.pointee = desc._audio?.layoutBytes?.count ?? 0
    return desc._audio?.layout
}

@discardableResult
public func CMAudioFormatDescriptionGetMagicCookie(_ desc: CMAudioFormatDescription, sizeOut: UnsafeMutablePointer<Int>?) -> UnsafeRawPointer? {
    sizeOut?.pointee = desc._audio?.magicCookie?.count ?? 0
    return desc._audio?.cookie
}

public func CMAudioFormatDescriptionGetFormatList(_ desc: CMAudioFormatDescription,
                                                  sizeOut: UnsafeMutablePointer<Int>?) -> UnsafePointer<AudioFormatListItem>? {
    sizeOut?.pointee = desc._audio == nil ? 0 : MemoryLayout<AudioFormatListItem>.stride
    return desc._audio?.formatList
}

public func CMAudioFormatDescriptionGetMostCompatibleFormat(_ desc: CMAudioFormatDescription) -> UnsafePointer<AudioFormatListItem>? {
    desc._audio?.formatList
}

public func CMAudioFormatDescriptionGetRichestDecodableFormat(_ desc: CMAudioFormatDescription) -> UnsafePointer<AudioFormatListItem>? {
    desc._audio?.formatList
}

// MARK: - Audio sample buffers

extension CMSampleBuffer {
    /// Timings and sizes of audio samples: one entry for linear PCM (each sample a frame), else one per packet.
    static func _audioLayout(format: CMFormatDescription, numSamples: Int, presentationTimeStamp: CMTime,
                             packetDescriptions: [AudioStreamPacketDescription]?) throws -> (timings: [CMSampleTimingInfo], sizes: [Int]) {
        guard let asbd = format.audioStreamBasicDescription, asbd.mSampleRate > 0 else {
            throw _error(kCMSampleBufferError_InvalidMediaFormat)
        }
        let timescale = Int32(clamping: Int(asbd.mSampleRate.rounded()))
        if let packets = packetDescriptions, !packets.isEmpty {
            guard packets.count == numSamples else { throw _error(kCMSampleBufferError_InvalidEntryCount) }
            var timings: [CMSampleTimingInfo] = []
            var pts = presentationTimeStamp
            for p in packets {
                let frames = p.mVariableFramesInPacket != 0 ? p.mVariableFramesInPacket : asbd.mFramesPerPacket
                let duration = CMTime(value: CMTimeValue(frames), timescale: timescale)
                timings.append(CMSampleTimingInfo(duration: duration, presentationTimeStamp: pts, decodeTimeStamp: .invalid))
                pts = CMTimeAdd(pts, duration)
            }
            return (timings, packets.map { Int($0.mDataByteSize) })
        }
        guard asbd.mFormatID == kAudioFormatLinearPCM || asbd.mBytesPerPacket > 0 else {
            throw _error(kCMSampleBufferError_RequiredParameterMissing)
        }
        let frames = max(asbd.mFramesPerPacket, 1)
        let duration = CMTime(value: CMTimeValue(frames), timescale: timescale)
        let size = Int(asbd.mFormatID == kAudioFormatLinearPCM ? asbd.mBytesPerFrame : asbd.mBytesPerPacket)
        let perSample = asbd.mFormatFlags & kAudioFormatFlagIsNonInterleaved != 0 ? size * Int(asbd.mChannelsPerFrame) : size
        return ([CMSampleTimingInfo(duration: duration, presentationTimeStamp: presentationTimeStamp, decodeTimeStamp: .invalid)], [perSample])
    }

    /// An audio buffer: `numSamples` frames of linear PCM, or packets described by `packetDescriptions`.
    public convenience init(dataBuffer: CMBlockBuffer?, formatDescription: CMFormatDescription, numSamples: CMItemCount,
                            presentationTimeStamp: CMTime, packetDescriptions: [AudioStreamPacketDescription]) throws {
        let layout = try Self._audioLayout(format: formatDescription, numSamples: numSamples, presentationTimeStamp: presentationTimeStamp,
                                           packetDescriptions: packetDescriptions)
        self.init(dataBuffer: dataBuffer, dataReady: true, formatDescription: formatDescription, numSamples: numSamples,
                  timings: layout.timings, sizes: layout.sizes, makeDataReady: nil)
        if !packetDescriptions.isEmpty { _packetDescriptions = packetDescriptions }
    }

    public convenience init(dataBuffer: CMBlockBuffer?, dataReady: Bool = false, formatDescription: CMFormatDescription,
                            numSamples: CMItemCount, presentationTimeStamp: CMTime, packetDescriptions: [AudioStreamPacketDescription],
                            makeDataReadyHandler: @escaping CMSampleBufferMakeDataReadyHandler) throws {
        let layout = try Self._audioLayout(format: formatDescription, numSamples: numSamples, presentationTimeStamp: presentationTimeStamp,
                                           packetDescriptions: packetDescriptions)
        self.init(dataBuffer: dataBuffer, dataReady: dataReady, formatDescription: formatDescription, numSamples: numSamples,
                  timings: layout.timings, sizes: layout.sizes, makeDataReady: makeDataReadyHandler)
        if !packetDescriptions.isEmpty { _packetDescriptions = packetDescriptions }
    }

    /// The packet descriptions of encoded audio; empty for linear PCM.
    public func audioStreamPacketDescriptions() throws -> [AudioStreamPacketDescription] { _packetDescriptions ?? [] }

    public func withUnsafeAudioStreamPacketDescriptions<R>(_ body: (UnsafeBufferPointer<AudioStreamPacketDescription>) throws -> R) throws -> R {
        let packets = _packetDescriptions ?? []
        return try packets.withUnsafeBufferPointer { try body($0) }
    }

    /// The layout of linear PCM: bytes per frame in each buffer, and the number of buffers.
    func _pcmLayout() throws -> (bytesPerFrame: Int, buffers: Int, channelsPerBuffer: Int) {
        guard let parts = _formatDescription?._audio, parts.isPCM else { throw _error(kCMSampleBufferError_InvalidMediaFormat) }
        let asbd = parts.streamDescription
        let channels = Int(asbd.mChannelsPerFrame)
        if parts.isNonInterleaved { return (Int(asbd.mBytesPerFrame), max(channels, 1), 1) }
        return (Int(asbd.mBytesPerFrame), 1, channels)
    }

    /// Copies frames `range` of linear PCM into the buffers of `bufferList`, setting their byte sizes.
    public func copyPCMData(fromRange range: Range<Int>, into bufferList: UnsafeMutablePointer<AudioBufferList>) throws {
        let (bytesPerFrame, count, _) = try _pcmLayout()
        guard range.lowerBound >= 0, range.upperBound <= _numSamples else { throw _error(kCMSampleBufferError_SampleIndexOutOfRange) }
        guard let data = dataBuffer else { throw _error(kCMSampleBufferError_RequiredParameterMissing) }
        let list = UnsafeMutableAudioBufferListPointer(bufferList)
        guard list.count == count else { throw _error(kCMSampleBufferError_InvalidEntryCount) }
        let plane = _numSamples * bytesPerFrame
        let length = range.count * bytesPerFrame
        for i in 0..<count {
            var buffer = list[i]
            guard let destination = buffer.mData, Int(buffer.mDataByteSize) >= length else {
                throw _error(kCMSampleBufferError_ArrayTooSmall)
            }
            let status = CMBlockBufferCopyDataBytes(data, atOffset: i * plane + range.lowerBound * bytesPerFrame, dataLength: length,
                                                    destination: destination)
            try _check(status)
            buffer.mDataByteSize = UInt32(length)
            list[i] = buffer
        }
    }

    /// Calls `body` with the linear PCM as a buffer list pointing into a contiguous block buffer.
    public func withAudioBufferList<R>(blockBufferMemoryAllocator: CFAllocator? = kCFAllocatorDefault, flags: CMSampleBuffer.Flags = [],
                                       body: (UnsafeMutableAudioBufferListPointer, CMBlockBuffer) throws -> R) throws -> R {
        let (bytesPerFrame, count, channels) = try _pcmLayout()
        guard let data = dataBuffer else { throw _error(kCMSampleBufferError_RequiredParameterMissing) }
        let contiguous = data.isContiguous ? data : try data.makeContiguous()
        let list = AudioBufferList.allocate(maximumBuffers: count)
        defer { free(list.unsafeMutablePointer) }
        var base: UnsafeMutablePointer<Int8>?
        try _check(CMBlockBufferGetDataPointer(contiguous, atOffset: 0, lengthAtOffsetOut: nil, totalLengthOut: nil, dataPointerOut: &base))
        let plane = _numSamples * bytesPerFrame
        for i in 0..<count {
            list[i] = AudioBuffer(mNumberChannels: UInt32(channels), mDataByteSize: UInt32(plane),
                                  mData: base.map { UnsafeMutableRawPointer($0) + i * plane })
        }
        return try body(list, contiguous)
    }

    /// Gives a buffer made without data the bytes of `bufferList`'s buffers, one after another.
    public func setDataBuffer(fromAudioBufferList bufferList: UnsafePointer<AudioBufferList>,
                              blockBufferMemoryAllocator: CFAllocator? = kCFAllocatorDefault, flags: CMSampleBuffer.Flags = []) throws {
        let (bytesPerFrame, count, _) = try _pcmLayout()
        let list = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: bufferList))
        guard list.count == count else { throw _error(kCMSampleBufferError_InvalidEntryCount) }
        let plane = _numSamples * bytesPerFrame
        let block = CMBlockBuffer()
        try block.append(length: plane * count)
        try block.assureBlockMemory()
        for i in 0..<count {
            let b = list[i]
            guard let source = b.mData, Int(b.mDataByteSize) >= plane else { throw _error(kCMSampleBufferError_ArrayTooSmall) }
            try _check(CMBlockBufferReplaceDataBytes(with: source, blockBuffer: block, offsetIntoDestination: i * plane, dataLength: plane))
        }
        try setDataBuffer(block)
    }
}

public func CMAudioSampleBufferCreateWithPacketDescriptions(allocator: CFAllocator?, dataBuffer: CMBlockBuffer?, dataReady: Bool,
                                                            makeDataReadyCallback: CMSampleBufferMakeDataReadyCallback?,
                                                            refcon makeDataReadyRefcon: UnsafeMutableRawPointer?,
                                                            formatDescription: CMFormatDescription, sampleCount numSamples: CMItemCount,
                                                            presentationTimeStamp: CMTime,
                                                            packetDescriptions: UnsafePointer<AudioStreamPacketDescription>?,
                                                            sampleBufferOut: UnsafeMutablePointer<CMSampleBuffer?>) -> OSStatus {
    let refcon = makeDataReadyRefcon
    return _makeAudio(dataBuffer: dataBuffer, dataReady: dataReady, makeDataReady: makeDataReadyCallback.map { cb in { cb($0, refcon) } },
                      format: formatDescription, numSamples: numSamples, pts: presentationTimeStamp,
                      packets: packetDescriptions, out: sampleBufferOut)
}

public func CMAudioSampleBufferCreateWithPacketDescriptionsAndMakeDataReadyHandler(
    _ allocator: CFAllocator?, _ dataBuffer: CMBlockBuffer?, _ dataReady: Bool, _ formatDescription: CMFormatDescription,
    _ numSamples: CMItemCount, _ presentationTimeStamp: CMTime, _ packetDescriptions: UnsafePointer<AudioStreamPacketDescription>?,
    _ sampleBufferOut: UnsafeMutablePointer<CMSampleBuffer?>, _ makeDataReadyHandler: CMSampleBufferMakeDataReadyHandler?
) -> OSStatus {
    _makeAudio(dataBuffer: dataBuffer, dataReady: dataReady, makeDataReady: makeDataReadyHandler, format: formatDescription,
               numSamples: numSamples, pts: presentationTimeStamp, packets: packetDescriptions, out: sampleBufferOut)
}

public func CMAudioSampleBufferCreateReadyWithPacketDescriptions(allocator: CFAllocator?, dataBuffer: CMBlockBuffer,
                                                                 formatDescription: CMFormatDescription, sampleCount numSamples: CMItemCount,
                                                                 presentationTimeStamp: CMTime,
                                                                 packetDescriptions: UnsafePointer<AudioStreamPacketDescription>?,
                                                                 sampleBufferOut: UnsafeMutablePointer<CMSampleBuffer?>) -> OSStatus {
    _makeAudio(dataBuffer: dataBuffer, dataReady: true, makeDataReady: nil, format: formatDescription, numSamples: numSamples,
               pts: presentationTimeStamp, packets: packetDescriptions, out: sampleBufferOut)
}

private func _makeAudio(dataBuffer: CMBlockBuffer?, dataReady: Bool, makeDataReady: ((CMSampleBuffer) -> OSStatus)?,
                        format: CMFormatDescription, numSamples: CMItemCount, pts: CMTime,
                        packets: UnsafePointer<AudioStreamPacketDescription>?, out: UnsafeMutablePointer<CMSampleBuffer?>) -> OSStatus {
    guard numSamples > 0 else { return kCMSampleBufferError_InvalidEntryCount }
    let list = packets.map { Array(UnsafeBufferPointer(start: $0, count: numSamples)) }
    do {
        let layout = try CMSampleBuffer._audioLayout(format: format, numSamples: numSamples, presentationTimeStamp: pts, packetDescriptions: list)
        let buffer = CMSampleBuffer(dataBuffer: dataBuffer, dataReady: dataReady, formatDescription: format, numSamples: numSamples,
                                    timings: layout.timings, sizes: layout.sizes, makeDataReady: makeDataReady)
        buffer._packetDescriptions = list
        out.pointee = buffer
        return _noErr
    } catch let e as NSError {
        return OSStatus(truncatingIfNeeded: e.code)
    }
}

public func CMSampleBufferGetAudioStreamPacketDescriptions(_ sbuf: CMSampleBuffer, allocatedSize packetDescriptionsSize: Int,
                                                           packetDescriptionsOut: UnsafeMutablePointer<AudioStreamPacketDescription>?,
                                                           packetDescriptionsSizeNeededOut: UnsafeMutablePointer<Int>?) -> OSStatus {
    let packets = sbuf._packetDescriptions ?? []
    let needed = packets.count * MemoryLayout<AudioStreamPacketDescription>.stride
    packetDescriptionsSizeNeededOut?.pointee = needed
    guard let packetDescriptionsOut else { return _noErr }
    guard packetDescriptionsSize >= needed else { return kCMSampleBufferError_ArrayTooSmall }
    for (i, p) in packets.enumerated() { packetDescriptionsOut[i] = p }
    return _noErr
}

public func CMSampleBufferGetAudioStreamPacketDescriptionsPtr(
    _ sbuf: CMSampleBuffer, packetDescriptionsPointerOut: UnsafeMutablePointer<UnsafePointer<AudioStreamPacketDescription>?>?,
    sizeOut packetDescriptionsSizeOut: UnsafeMutablePointer<Int>?
) -> OSStatus {
    let pointer = sbuf._packetDescriptionsPointer()
    packetDescriptionsPointerOut?.pointee = pointer
    packetDescriptionsSizeOut?.pointee = (sbuf._packetDescriptions?.count ?? 0) * MemoryLayout<AudioStreamPacketDescription>.stride
    return _noErr
}

public func CMSampleBufferCopyPCMDataIntoAudioBufferList(_ sbuf: CMSampleBuffer, at frameOffset: Int32, frameCount numFrames: Int32,
                                                         into bufferList: UnsafeMutablePointer<AudioBufferList>) -> OSStatus {
    do {
        try sbuf.copyPCMData(fromRange: Int(frameOffset)..<(Int(frameOffset) + Int(numFrames)), into: bufferList)
        return _noErr
    } catch let e as NSError {
        return OSStatus(truncatingIfNeeded: e.code)
    }
}

public func CMSampleBufferGetAudioBufferListWithRetainedBlockBuffer(
    _ sbuf: CMSampleBuffer, bufferListSizeNeededOut: UnsafeMutablePointer<Int>?, bufferListOut: UnsafeMutablePointer<AudioBufferList>?,
    bufferListSize: Int, blockBufferAllocator blockBufferStructureAllocator: CFAllocator?,
    blockBufferMemoryAllocator blockBufferBlockAllocator: CFAllocator?, flags: UInt32, blockBufferOut: UnsafeMutablePointer<CMBlockBuffer?>?
) -> OSStatus {
    do {
        let (bytesPerFrame, count, channels) = try sbuf._pcmLayout()
        let needed = AudioBufferList.sizeInBytes(maximumBuffers: count)
        bufferListSizeNeededOut?.pointee = needed
        guard let bufferListOut else { return _noErr }
        guard bufferListSize >= needed else { return kCMSampleBufferError_ArrayTooSmall }
        guard let data = sbuf.dataBuffer else { return kCMSampleBufferError_RequiredParameterMissing }
        let contiguous = data.isContiguous ? data : try data.makeContiguous()
        var base: UnsafeMutablePointer<Int8>?
        try _check(CMBlockBufferGetDataPointer(contiguous, atOffset: 0, lengthAtOffsetOut: nil, totalLengthOut: nil, dataPointerOut: &base))
        let list = UnsafeMutableAudioBufferListPointer(bufferListOut)
        list.count = count
        let plane = sbuf.numSamples * bytesPerFrame
        for i in 0..<count {
            list[i] = AudioBuffer(mNumberChannels: UInt32(channels), mDataByteSize: UInt32(plane),
                                  mData: base.map { UnsafeMutableRawPointer($0) + i * plane })
        }
        blockBufferOut?.pointee = contiguous
        return _noErr
    } catch let e as NSError {
        return OSStatus(truncatingIfNeeded: e.code)
    }
}

public func CMSampleBufferSetDataBufferFromAudioBufferList(_ sbuf: CMSampleBuffer, blockBufferAllocator blockBufferStructureAllocator: CFAllocator?,
                                                           blockBufferMemoryAllocator blockBufferBlockAllocator: CFAllocator?, flags: UInt32,
                                                           bufferList: UnsafePointer<AudioBufferList>) -> OSStatus {
    do {
        try sbuf.setDataBuffer(fromAudioBufferList: bufferList)
        return _noErr
    } catch let e as NSError {
        return OSStatus(truncatingIfNeeded: e.code)
    }
}

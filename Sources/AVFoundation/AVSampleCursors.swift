import Foundation
import CoreMedia

// Sample cursors walk a track's samples as its file stores them (the sample tables of an MP4 or QuickTime file, or
// the sound data of a WAVE, AIFF or CAF file, where a cursor's sample is a stored run of frames). Times are media
// times. AVSampleBufferGenerator reads the samples a cursor points at.

public struct AVSampleCursorSyncInfo: Sendable {
    public var sampleIsFullSync: ObjCBool
    public var sampleIsPartialSync: ObjCBool
    public var sampleIsDroppable: ObjCBool
    public init() { self.init(sampleIsFullSync: false, sampleIsPartialSync: false, sampleIsDroppable: false) }
    public init(sampleIsFullSync: ObjCBool, sampleIsPartialSync: ObjCBool, sampleIsDroppable: ObjCBool) {
        self.sampleIsFullSync = sampleIsFullSync
        self.sampleIsPartialSync = sampleIsPartialSync
        self.sampleIsDroppable = sampleIsDroppable
    }
}

public struct AVSampleCursorDependencyInfo: Sendable {
    public var sampleIndicatesWhetherItHasDependentSamples: ObjCBool
    public var sampleHasDependentSamples: ObjCBool
    public var sampleIndicatesWhetherItDependsOnOthers: ObjCBool
    public var sampleDependsOnOthers: ObjCBool
    public var sampleIndicatesWhetherItHasRedundantCoding: ObjCBool
    public var sampleHasRedundantCoding: ObjCBool
    public init() {
        self.init(sampleIndicatesWhetherItHasDependentSamples: false, sampleHasDependentSamples: false, sampleIndicatesWhetherItDependsOnOthers: false,
                  sampleDependsOnOthers: false, sampleIndicatesWhetherItHasRedundantCoding: false, sampleHasRedundantCoding: false)
    }
    public init(sampleIndicatesWhetherItHasDependentSamples: ObjCBool, sampleHasDependentSamples: ObjCBool, sampleIndicatesWhetherItDependsOnOthers: ObjCBool,
                sampleDependsOnOthers: ObjCBool, sampleIndicatesWhetherItHasRedundantCoding: ObjCBool, sampleHasRedundantCoding: ObjCBool) {
        self.sampleIndicatesWhetherItHasDependentSamples = sampleIndicatesWhetherItHasDependentSamples
        self.sampleHasDependentSamples = sampleHasDependentSamples
        self.sampleIndicatesWhetherItDependsOnOthers = sampleIndicatesWhetherItDependsOnOthers
        self.sampleDependsOnOthers = sampleDependsOnOthers
        self.sampleIndicatesWhetherItHasRedundantCoding = sampleIndicatesWhetherItHasRedundantCoding
        self.sampleHasRedundantCoding = sampleHasRedundantCoding
    }
}

public struct AVSampleCursorChunkInfo: Sendable {
    public var chunkSampleCount: Int64 = 0
    public var chunkHasUniformSampleSizes: ObjCBool
    public var chunkHasUniformSampleDurations: ObjCBool
    public var chunkHasUniformFormatDescriptions: ObjCBool
    public init() { self.init(chunkSampleCount: 0, chunkHasUniformSampleSizes: false, chunkHasUniformSampleDurations: false, chunkHasUniformFormatDescriptions: false) }
    public init(chunkSampleCount: Int64, chunkHasUniformSampleSizes: ObjCBool, chunkHasUniformSampleDurations: ObjCBool, chunkHasUniformFormatDescriptions: ObjCBool) {
        self.chunkSampleCount = chunkSampleCount
        self.chunkHasUniformSampleSizes = chunkHasUniformSampleSizes
        self.chunkHasUniformSampleDurations = chunkHasUniformSampleDurations
        self.chunkHasUniformFormatDescriptions = chunkHasUniformFormatDescriptions
    }
}

/// A position in a track's samples.
open class AVSampleCursor: NSObject, @unchecked Sendable, NSCopying {
    let table: _SampleTable
    var index: Int

    init(table: _SampleTable, index: Int) {
        self.table = table
        self.index = index
        super.init()
    }

    private var sample: _SampleTable.Sample { table.samples[index] }
    private func mediaTime(_ value: Int64) -> CMTime { CMTime(value: value, timescale: table.timescale) }

    open var presentationTimeStamp: CMTime { mediaTime(sample.presentationTime) }
    open var decodeTimeStamp: CMTime { mediaTime(sample.decodeTime) }
    open var currentSampleDuration: CMTime { mediaTime(sample.duration) }

    open func copyCurrentSampleFormatDescription() -> CMFormatDescription { table.formats[sample.format] }

    open func comparePositionInDecodeOrder(withPositionOf cursor: AVSampleCursor) -> ComparisonResult {
        index < cursor.index ? .orderedAscending : index > cursor.index ? .orderedDescending : .orderedSame
    }

    /// Whether a sample before this one in decode order shows after the other cursor's sample.
    open func maySamplesWithEarlierDecodeTimeStampsHavePresentationTimeStamps(laterThan cursor: AVSampleCursor) -> Bool {
        let limit = cursor.sample.presentationTime
        return table.samples[..<index].contains { $0.presentationTime > limit }
    }

    /// Whether a sample after this one in decode order shows before the other cursor's sample.
    open func maySamplesWithLaterDecodeTimeStampsHavePresentationTimeStamps(earlierThan cursor: AVSampleCursor) -> Bool {
        let limit = cursor.sample.presentationTime
        return table.samples[(index + 1)...].contains { $0.presentationTime < limit }
    }

    @discardableResult
    open func stepInDecodeOrder(byCount stepCount: Int64) -> Int64 {
        let target = max(0, min(Int64(table.samples.count - 1), Int64(index) + stepCount))
        let moved = target - Int64(index)
        index = Int(target)
        return moved
    }

    @discardableResult
    open func stepInPresentationOrder(byCount stepCount: Int64) -> Int64 {
        let rank = Int64(table.presentationRank[index])
        let target = max(0, min(Int64(table.samples.count - 1), rank + stepCount))
        index = table.presentationOrder[Int(target)]
        return target - rank
    }

    /// Moves to the sample whose decode time covers the time; returns how far it moved.
    @discardableResult
    open func step(byDecodeTime deltaDecodeTime: CMTime, wasPinned outWasPinned: UnsafeMutablePointer<ObjCBool>?) -> CMTime {
        let start = decodeTimeStamp
        let target = CMTimeConvertScale(start + deltaDecodeTime, timescale: table.timescale, method: .roundTowardNegativeInfinity).value
        let samples = table.samples
        var pinned = false
        if target < samples[0].decodeTime {
            index = 0; pinned = true
        } else if let last = samples.last, target >= last.decodeTime + last.duration {
            index = samples.count - 1; pinned = true
        } else {
            var lo = 0, hi = samples.count - 1, found = 0
            while lo <= hi {
                let mid = (lo + hi) / 2
                if samples[mid].decodeTime <= target { found = mid; lo = mid + 1 } else { hi = mid - 1 }
            }
            index = found
        }
        outWasPinned?.pointee = ObjCBool(pinned)
        return decodeTimeStamp - start
    }

    /// Moves to the sample whose presentation covers the time; returns how far it moved.
    @discardableResult
    open func step(byPresentationTime deltaPresentationTime: CMTime, wasPinned outWasPinned: UnsafeMutablePointer<ObjCBool>?) -> CMTime {
        let start = presentationTimeStamp
        let target = CMTimeConvertScale(start + deltaPresentationTime, timescale: table.timescale, method: .roundTowardNegativeInfinity).value
        let order = table.presentationOrder
        let samples = table.samples
        var pinned = false
        let first = samples[order[0]], last = samples[order[order.count - 1]]
        if target < first.presentationTime {
            index = order[0]; pinned = true
        } else if target >= last.presentationTime + last.duration {
            index = order[order.count - 1]; pinned = true
        } else {
            var lo = 0, hi = order.count - 1, found = order[0]
            while lo <= hi {
                let mid = (lo + hi) / 2
                if samples[order[mid]].presentationTime <= target { found = order[mid]; lo = mid + 1 } else { hi = mid - 1 }
            }
            index = found
        }
        outWasPinned?.pointee = ObjCBool(pinned)
        return presentationTimeStamp - start
    }

    open var currentSampleSyncInfo: AVSampleCursorSyncInfo {
        let dependedOn = sample.dependency >> 2 & 3
        return AVSampleCursorSyncInfo(sampleIsFullSync: ObjCBool(sample.isSync), sampleIsPartialSync: false, sampleIsDroppable: ObjCBool(dependedOn == 2))
    }

    open var currentSampleDependencyInfo: AVSampleCursorDependencyInfo {
        let dependsOn = sample.dependency >> 4 & 3, dependedOn = sample.dependency >> 2 & 3, redundant = sample.dependency & 3
        return AVSampleCursorDependencyInfo(sampleIndicatesWhetherItHasDependentSamples: ObjCBool(dependedOn != 0),
                                            sampleHasDependentSamples: ObjCBool(dependedOn == 1),
                                            sampleIndicatesWhetherItDependsOnOthers: ObjCBool(dependsOn != 0 || sample.isSync),
                                            sampleDependsOnOthers: ObjCBool(dependsOn == 1 || (dependsOn == 0 && !sample.isSync)),
                                            sampleIndicatesWhetherItHasRedundantCoding: ObjCBool(redundant != 0),
                                            sampleHasRedundantCoding: ObjCBool(redundant == 1))
    }

    /// The sample's dependency attachments, as a sample buffer of it would carry them.
    open var currentSampleDependencyAttachments: [AnyHashable: Any]? {
        guard table.mediaType == .video else { return nil }
        var out: [AnyHashable: Any] = [:]
        if !sample.isSync { out[kCMSampleAttachmentKey_NotSync as String] = true }
        let dependsOn = sample.dependency >> 4 & 3, dependedOn = sample.dependency >> 2 & 3
        if dependsOn != 0 { out[kCMSampleAttachmentKey_DependsOnOthers as String] = dependsOn == 1 }
        if dependedOn != 0 { out[kCMSampleAttachmentKey_IsDependedOnByOthers as String] = dependedOn == 1 }
        return out
    }

    /// Audio packets: AAC needs the packet before it to decode cleanly after a seek; linear PCM needs none.
    open var currentSampleAudioDependencyInfo: AVSampleCursorAudioDependencyInfo {
        guard table.mediaType == .audio else { return AVSampleCursorAudioDependencyInfo() }
        let refresh = table.isPCM ? 0 : 1
        return AVSampleCursorAudioDependencyInfo(audioSampleIsIndependentlyDecodable: ObjCBool(refresh == 0), audioSamplePacketRefreshCount: refresh)
    }

    open var samplesRequiredForDecoderRefresh: Int {
        table.mediaType == .audio && !table.isPCM ? 1 : 0
    }

    open var currentChunkStorageURL: URL? { table.url }

    private var chunkRange: Range<Int> {
        let s = sample
        let first = index - s.indexInChunk
        var end = index + 1
        while end < table.samples.count, table.samples[end].chunk == s.chunk { end += 1 }
        return first..<end
    }

    open var currentChunkStorageRange: AVSampleCursorStorageRange {
        let range = chunkRange
        let first = table.samples[range.lowerBound], last = table.samples[range.upperBound - 1]
        return AVSampleCursorStorageRange(offset: first.offset, length: last.offset + Int64(last.size) - first.offset)
    }

    open var currentChunkInfo: AVSampleCursorChunkInfo {
        let samples = table.samples[chunkRange]
        let first = samples.first!
        return AVSampleCursorChunkInfo(chunkSampleCount: Int64(samples.count),
                                       chunkHasUniformSampleSizes: ObjCBool(samples.allSatisfy { $0.size == first.size }),
                                       chunkHasUniformSampleDurations: ObjCBool(samples.allSatisfy { $0.duration == first.duration }),
                                       chunkHasUniformFormatDescriptions: ObjCBool(samples.allSatisfy { $0.format == first.format }))
    }

    open var currentSampleIndexInChunk: Int64 { Int64(sample.indexInChunk) }

    open var currentSampleStorageRange: AVSampleCursorStorageRange {
        AVSampleCursorStorageRange(offset: sample.offset, length: Int64(sample.size))
    }

    open func copy(with zone: NSZone? = nil) -> Any { AVSampleCursor(table: table, index: index) }
}

extension AVAssetTrack {
    /// A cursor at the last sample presented at or before the media time (the first, before the track's start).
    public func makeSampleCursor(presentationTimeStamp: CMTime) -> AVSampleCursor? {
        guard let table = _sampleTable(), !table.samples.isEmpty else { return nil }
        let v = CMTimeConvertScale(presentationTimeStamp, timescale: table.timescale, method: .roundTowardNegativeInfinity).value
        let order = table.presentationOrder
        var lo = 0, hi = order.count - 1, found = order[0]
        while lo <= hi {
            let mid = (lo + hi) / 2
            if table.samples[order[mid]].presentationTime <= v { found = order[mid]; lo = mid + 1 } else { hi = mid - 1 }
        }
        return AVSampleCursor(table: table, index: found)
    }

    public func makeSampleCursorAtFirstSampleInDecodeOrder() -> AVSampleCursor? {
        guard let table = _sampleTable(), !table.samples.isEmpty else { return nil }
        return AVSampleCursor(table: table, index: 0)
    }

    public func makeSampleCursorAtLastSampleInDecodeOrder() -> AVSampleCursor? {
        guard let table = _sampleTable(), !table.samples.isEmpty else { return nil }
        return AVSampleCursor(table: table, index: table.samples.count - 1)
    }
}

// MARK: - Sample buffer generation

/// What to read: samples from a cursor, in a direction, up to a count or a limit.
open class AVSampleBufferRequest: NSObject {
    public let startCursor: AVSampleCursor
    open var direction: Direction = .none
    open var limitCursor: AVSampleCursor?
    open var preferredMinSampleCount = 0
    open var maxSampleCount = 0
    /// When the data is read: AndroidKit reads it while it makes the buffer, whatever the mode.
    open var mode: Mode = .immediate
    open var overrideTime: CMTime = .invalid

    public init(start startCursor: AVSampleCursor) {
        self.startCursor = startCursor
        super.init()
    }
}

/// Buffers made together, whose data is read together.
open class AVSampleBufferGeneratorBatch: NSObject, @unchecked Sendable {
    let lock = NSLock()
    var buffers: [CMSampleBuffer] = []
    var cancelled = false

    /// The buffers' data is read when they're made, so it's ready already.
    open func makeDataReady() async throws {
        if lock.withLock({ cancelled }) { throw CancellationError() }
    }

    open func makeDataReady(completionHandler: @escaping @Sendable ((any Error)?) -> Void) {
        completionHandler(lock.withLock { cancelled } ? CancellationError() : nil)
    }

    open func cancel() { lock.withLock { cancelled = true } }
}

/// Makes sample buffers of the samples that requests point at.
open class AVSampleBufferGenerator: NSObject, @unchecked Sendable {
    let asset: AVAsset
    let timebase: CMTimebase?

    public init(asset: AVAsset, timebase: CMTimebase?) {
        self.asset = asset
        self.timebase = timebase
        super.init()
    }

    open func makeBatch() -> AVSampleBufferGeneratorBatch { AVSampleBufferGeneratorBatch() }

    open func makeSampleBuffer(for request: AVSampleBufferRequest) throws -> sending CMSampleBuffer {
        try _make(request)
    }

    open func makeSampleBuffer(for request: AVSampleBufferRequest, addTo batch: AVSampleBufferGeneratorBatch) throws -> CMSampleBuffer {
        let buffer = try _make(request)
        batch.lock.withLock { batch.buffers.append(buffer) }
        return buffer
    }

    /// Buffers from a generator have their data already.
    open class func notifyOfDataReady(for sbuf: CMSampleBuffer) async throws {}

    open class func notifyOfDataReady(for sbuf: CMSampleBuffer, completionHandler: @escaping @Sendable (Bool, (any Error)?) -> Void) {
        completionHandler(true, nil)
    }

    private func _make(_ request: AVSampleBufferRequest) throws -> CMSampleBuffer {
        let cursor = request.startCursor
        let table = cursor.table
        // The samples: from the start cursor in the direction, in one chunk and format, up to the count or the limit.
        var indices = [cursor.index]
        let step = request.direction == .reverse ? -1 : 1
        let wanted = request.direction == .none ? 1 : max(request.maxSampleCount, request.preferredMinSampleCount, 1)
        let limit = request.limitCursor?.index
        let first = table.samples[cursor.index]
        while indices.count < (request.maxSampleCount > 0 ? min(wanted, request.maxSampleCount) : wanted) {
            let next = indices[indices.count - 1] + step
            guard next >= 0, next < table.samples.count, next != limit else { break }
            let s = table.samples[next]
            guard s.chunk == first.chunk, s.format == first.format else { break }
            indices.append(next)
        }
        if step < 0 { indices.reverse() }
        let format = table.formats[first.format]
        var data = Data()
        var timings: [CMSampleTimingInfo] = []
        var sizes: [Int] = []
        var frames = 0
        for i in indices {
            let s = table.samples[i]
            data += try table.data(of: i)
            frames += s.frames
            sizes.append(s.size)
            let pts = CMTime(value: s.presentationTime, timescale: table.timescale)
            timings.append(CMSampleTimingInfo(duration: CMTime(value: s.duration, timescale: table.timescale), presentationTimeStamp: pts,
                                              decodeTimeStamp: s.compositionOffset != 0 ? CMTime(value: s.decodeTime, timescale: table.timescale) : .invalid))
        }
        if request.overrideTime.isValid {
            let shift = request.overrideTime - timings[0].presentationTimeStamp
            timings = timings.map {
                CMSampleTimingInfo(duration: $0.duration, presentationTimeStamp: $0.presentationTimeStamp + shift,
                                   decodeTimeStamp: $0.decodeTimeStamp.isValid ? $0.decodeTimeStamp + shift : .invalid)
            }
        }
        let buffer: CMSampleBuffer
        if table.isPCM {
            buffer = try CMSampleBuffer(dataBuffer: _blockBuffer(data), formatDescription: format, numSamples: frames,
                                        presentationTimeStamp: timings[0].presentationTimeStamp, packetDescriptions: [])
        } else if table.mediaType == .audio {
            var offset: Int64 = 0
            let packets = sizes.map { size -> AudioStreamPacketDescription in
                defer { offset += Int64(size) }
                return AudioStreamPacketDescription(mStartOffset: offset, mVariableFramesInPacket: 0, mDataByteSize: UInt32(size))
            }
            buffer = try CMSampleBuffer(dataBuffer: _blockBuffer(data), formatDescription: format, numSamples: packets.count,
                                        presentationTimeStamp: timings[0].presentationTimeStamp, packetDescriptions: packets)
        } else {
            buffer = try CMSampleBuffer(dataBuffer: _blockBuffer(data), formatDescription: format, numSamples: indices.count,
                                        sampleTimings: timings, sampleSizes: sizes)
            for (n, i) in indices.enumerated() where n < buffer.sampleAttachments.count {
                let s = table.samples[i]
                let a = buffer.sampleAttachments[n]
                if !s.isSync { a[.notSync] = true }
                let dependsOn = s.dependency >> 4 & 3, dependedOn = s.dependency >> 2 & 3
                if dependsOn != 0 { a[.dependsOnOthers] = dependsOn == 1 }
                if dependedOn != 0 { a[.isDependedOnByOthers] = dependedOn == 1 }
            }
        }
        return buffer
    }
}

// MARK: - Compatible tracks

extension AVURLAsset {
    /// The asset's track that segments of the composition track can come from: the same media type and, when both
    /// know their formats, the same media subtype.
    public func compatibleTrack(for compositionTrack: AVCompositionTrack) -> AVAssetTrack? {
        let wanted = Set(compositionTrack.formatDescriptions.compactMap { ($0 as? CMFormatDescription)?.mediaSubType.rawValue })
        let candidates = _tracks().filter { $0.mediaType == compositionTrack.mediaType }
        if wanted.isEmpty { return candidates.first }
        return candidates.first { track in
            let formats = track.formatDescriptions.compactMap { ($0 as? CMFormatDescription)?.mediaSubType.rawValue }
            return formats.isEmpty || formats.contains(where: wanted.contains)
        }
    }

    public func findCompatibleTrack(for compositionTrack: AVCompositionTrack) async throws -> AVAssetTrack? {
        _ = try await load(.tracks)
        return compatibleTrack(for: compositionTrack)
    }

    public func findCompatibleTrack(for compositionTrack: AVCompositionTrack, completionHandler: @escaping @Sendable (AVAssetTrack?, (any Error)?) -> Void) {
        nonisolated(unsafe) let track = compositionTrack
        Task {
            do { completionHandler(try await findCompatibleTrack(for: track), nil) } catch { completionHandler(nil, error) }
        }
    }
}

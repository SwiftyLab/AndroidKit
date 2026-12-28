// lint-allow: description: a media type's description is its four-character code, as on iOS.
import Testing
import Foundation
import CoreMedia

/// A counter that notification observers can change.
final class Box: @unchecked Sendable { var count = 0 }

@Suite struct CMTimeFunctionTests {
    let one = CMTime(value: 1, timescale: 1)

    @Test func clampFoldAndMap() {
        let range = CMTimeRange(start: CMTime(value: 2, timescale: 1), duration: CMTime(value: 4, timescale: 1))
        #expect(CMTimeClampToRange(.zero, range: range) == CMTime(value: 2, timescale: 1))
        #expect(CMTimeClampToRange(CMTime(value: 9, timescale: 1), range: range) == CMTime(value: 6, timescale: 1))
        #expect(CMTimeClampToRange(CMTime(value: 3, timescale: 1), range: range) == CMTime(value: 3, timescale: 1))
        #expect(CMTimeFoldIntoRange(CMTime(value: 7, timescale: 1), foldRange: range) == CMTime(value: 3, timescale: 1))
        #expect(CMTimeFoldIntoRange(CMTime(value: 1, timescale: 1), foldRange: range) == CMTime(value: 5, timescale: 1))
        let target = CMTimeRange(start: CMTime(value: 10, timescale: 1), duration: CMTime(value: 8, timescale: 1))
        #expect(CMTimeMapTimeFromRangeToRange(CMTime(value: 3, timescale: 1), fromRange: range, toRange: target)
            == CMTime(value: 12, timescale: 1))
        #expect(CMTimeMapDurationFromRangeToRange(CMTime(value: 1, timescale: 2), fromRange: range, toRange: target) == one)
        #expect(CMTIME_IS_POSITIVEINFINITY(.positiveInfinity) && !CMTIME_IS_NEGATIVEINFINITY(.positiveInfinity))
        #expect(CMTIMERANGE_IS_VALID(range) && CMTIMERANGE_IS_EMPTY(.zero) && CMTIMERANGE_IS_INVALID(.invalid))
        #expect(CMTime(value: 1, timescale: 2) <= CMTime(value: 2, timescale: 4))
        #expect(CMTime(value: 3, timescale: 2) > one && one >= one && one != .zero)
    }

    @Test func dictionariesRoundTrip() {
        let time = CMTime(value: 1001, timescale: 30000)
        let dict = CMTimeCopyAsDictionary(time, allocator: kCFAllocatorDefault)
        #expect((dict?[kCMTimeValueKey] as? NSNumber)?.int64Value == 1001)
        #expect(CMTimeMakeFromDictionary(dict).timescale == 30000)
        #expect(!CMTimeMakeFromDictionary(nil).isValid)
        let range = CMTimeRange(start: one, duration: CMTime(value: 5, timescale: 10))
        #expect(CMTimeRangeMakeFromDictionary(CMTimeRangeCopyAsDictionary(range, allocator: nil)!) == range)
        let mapping = CMTimeMapping(source: range, target: CMTimeRange(start: .zero, duration: range.duration))
        let back = CMTimeMappingMakeFromDictionary(CMTimeMappingCopyAsDictionary(mapping, allocator: nil)!)
        #expect(back.source == mapping.source && back.target == mapping.target)
        #expect(!CMTimeMappingMakeEmpty(target: range).source.isValid)
        #expect(!CMTimeMapping.invalid.target.isValid)
    }

    @Test func descriptions() {
        #expect(CMTimeCopyDescription(allocator: nil, time: CMTime(value: 3, timescale: 2)) == "{3/2 = 1.500}")
        #expect(CMTimeCopyDescription(allocator: nil, time: .invalid) == "{INVALID}")
        #expect(CMTimeRangeCopyDescription(allocator: nil, range: .zero)?.contains("{0/1 = 0.000}") == true)
    }
}

@Suite struct CMFormatDescriptionTests {
    @Test func fourCharacterCodes() throws {
        #expect(CMFormatDescription.MediaType.video.rawValue == kCMMediaType_Video)
        #expect(CMFormatDescription.MediaType.video.description == "vide")
        #expect(CMFormatDescription.MediaSubType(string: "avc1") == .h264)
        #expect(kCMVideoCodecType_H264 == 0x61766331)
        #expect(CMFormatDescription.MediaSubType.hevc.rawValue == kCMVideoCodecType_HEVC)
    }

    @Test func videoDescriptions() throws {
        var ext = CMFormatDescription.Extensions()
        ext[.pixelAspectRatio] = .pixelAspectRatio(horizontalSpacing: 4, verticalSpacing: 3)
        ext[.colorPrimaries] = .colorPrimaries(.itu_R_709_2)
        let desc = try CMFormatDescription(videoCodecType: .h264, width: 640, height: 480, extensions: ext)
        #expect(desc.mediaType == .video)
        #expect(desc.mediaSubType == .h264)
        #expect(desc.dimensions == CMVideoDimensions(width: 640, height: 480))
        #expect(desc.presentationDimensions(usePixelAspectRatio: true, useCleanAperture: false) == CGSize(width: 853.3333333333334, height: 480))
        #expect(desc.extensions[.colorPrimaries] == .colorPrimaries(.itu_R_709_2))
        #expect(CMFormatDescriptionGetExtension(desc, extensionKey: kCMFormatDescriptionExtension_ColorPrimaries) != nil)

        var out: CMVideoFormatDescription?
        #expect(CMVideoFormatDescriptionCreate(allocator: nil, codecType: kCMVideoCodecType_H264, width: 640, height: 480,
                                               extensions: ext._storageDictionary, formatDescriptionOut: &out) == 0)
        #expect(out == desc)
        #expect(CMFormatDescriptionEqual(out, otherFormatDescription: desc))
        let plain = try CMFormatDescription(videoCodecType: .h264, width: 640, height: 480)
        #expect(plain != desc)
        #expect(plain.equalTo(desc, extensionKeysToIgnore: [.pixelAspectRatio, .colorPrimaries]))
        #expect(CMVideoFormatDescriptionGetDimensions(plain).width == 640)
    }

    @Test func cleanAperture() throws {
        var ext = CMFormatDescription.Extensions()
        ext[.cleanAperture] = .cleanAperture(width: 600, height: 400, horizontalOffet: 0, verticalOffset: 0)
        let desc = try CMFormatDescription(videoCodecType: .jpeg, width: 640, height: 480, extensions: ext)
        #expect(desc.cleanAperture(originIsAtTopLeft: true) == CGRect(x: 20, y: 40, width: 600, height: 400))
        #expect(desc.presentationDimensions() == CGSize(width: 600, height: 400))
    }

    /// An H.264 baseline sequence parameter set for 1920×1080 (1088 coded, 8 rows cropped).
    static func sps1080() -> Data {
        var bits = ""
        func ue(_ v: Int) {
            let s = String(v + 1, radix: 2)
            bits += String(repeating: "0", count: s.count - 1) + s
        }
        bits += "01000010" + "11000000" + "00101000" // profile 66, constraints, level 40
        ue(0); ue(0); ue(2); ue(1); bits += "0" // id, log2_max_frame_num, poc type 2, refs, gaps
        ue(119); ue(67) // 120 macroblocks wide, 68 high
        bits += "1" + "1" + "1" // frame_mbs_only, direct_8x8, cropping
        ue(0); ue(0); ue(0); ue(4) // crop 4 × 2 rows from the bottom
        bits += "0" + "1" // no VUI, stop bit
        while bits.count % 8 != 0 { bits += "0" }
        var bytes: [UInt8] = [0x67]
        var i = bits.startIndex
        while i < bits.endIndex {
            let j = bits.index(i, offsetBy: 8)
            bytes.append(UInt8(bits[i..<j], radix: 2)!)
            i = j
        }
        return Data(bytes)
    }

    @Test func h264ParameterSets() throws {
        let sps = Self.sps1080(), pps = Data([0x68, 0xce, 0x38, 0x80])
        let desc = try CMFormatDescription(h264ParameterSets: [sps, pps])
        #expect(desc.dimensions == CMVideoDimensions(width: 1920, height: 1080))
        #expect(desc.nalUnitHeaderLength == 4)
        #expect(Array(desc.parameterSets) == [sps, pps])

        var count = 0, size = 0
        var length: Int32 = 0
        var pointer: UnsafePointer<UInt8>?
        #expect(CMVideoFormatDescriptionGetH264ParameterSetAtIndex(desc, parameterSetIndex: 1, parameterSetPointerOut: &pointer,
                                                                   parameterSetSizeOut: &size, parameterSetCountOut: &count,
                                                                   nalUnitHeaderLengthOut: &length) == 0)
        #expect(count == 2 && size == 4 && length == 4 && pointer?.pointee == 0x68)
        #expect(throws: (any Error).self) { try CMFormatDescription(h264ParameterSets: [pps]) }
    }

    @Test func timeCodeAndText() throws {
        let tc = try CMFormatDescription(timeCodeFormatType: .timeCode32, frameDuration: CMTime(value: 1001, timescale: 30000),
                                         frameQuanta: 30, flags: .dropFrame)
        #expect(tc.mediaType == .timeCode && tc.frameQuanta == 30 && tc.timeCodeFlags == .dropFrame)
        #expect(CMTimeCodeFormatDescriptionGetFrameDuration(tc) == CMTime(value: 1001, timescale: 30000))

        var ext = CMFormatDescription.Extensions()
        ext[.displayFlags] = .textDisplayFlags([.scrollIn, .writeTextVertically])
        ext[.textJustification] = .textJustification(.centered)
        ext[.fontTable] = .fontTable([1: "Sans"])
        let text = try CMFormatDescription(mediaType: .text, mediaSubType: .qt, extensions: ext)
        #expect(try text.displayFlags().rawValue == kCMTextDisplayFlag_scrollIn | kCMTextDisplayFlag_writeTextVertically)
        #expect(try text.justification().horizontal == .centered)
        #expect(try text.fontName(localFontID: 1) == "Sans")
    }
}

extension CMFormatDescription.Extensions {
    /// The extensions as a dictionary, as the C functions take them.
    var _storageDictionary: CFDictionary {
        var d: [AnyHashable: Any] = [:]
        for (k, v) in self { d[k] = v }
        return d
    }
}

@Suite struct CMBlockBufferTests {
    @Test func appendCopyAndReplace() throws {
        let buffer = try CMBlockBuffer()
        #expect(buffer.isEmpty)
        try buffer.append(length: 4, flags: .assureMemoryNow)
        try buffer.fillDataBytes(with: 7)
        let bytes: [UInt8] = [1, 2, 3]
        try buffer.append(length: 3)
        try bytes.withUnsafeBytes { try buffer[4...].replaceDataBytes(with: $0) }
        #expect(buffer.dataLength == 7)
        #expect(try buffer.dataBytes() == Data([7, 7, 7, 7, 1, 2, 3]))
        #expect(!buffer.isContiguous)
        #expect(buffer[0..<4].isContiguous)
        #expect(try buffer[2..<5].dataBytes() == Data([7, 7, 1]))
        let contiguous = try buffer.makeContiguous()
        #expect(contiguous.isContiguous)
        #expect(try contiguous.dataBytes() == buffer.dataBytes())
        #expect(CMBlockBufferGetDataLength(buffer) == 7)
        #expect(!CMBlockBufferIsRangeContiguous(buffer, atOffset: 2, length: 4))
    }

    @Test func referencesShareMemory() throws {
        let base = try CMBlockBuffer(length: 8, flags: .assureMemoryNow)
        let ref = try CMBlockBuffer(bufferReference: base[2..<6])
        try [UInt8](repeating: 9, count: 4).withUnsafeBytes { try ref.replaceDataBytes(with: $0) }
        #expect(try base.dataBytes() == Data([0, 0, 9, 9, 9, 9, 0, 0]))

        var made: CMBlockBuffer?
        #expect(CMBlockBufferCreateWithBufferReference(allocator: nil, referenceBuffer: base, offsetToData: 6, dataLength: 2,
                                                       flags: 0, blockBufferOut: &made) == kCMBlockBufferNoErr)
        var out = [UInt8](repeating: 1, count: 2)
        #expect(CMBlockBufferCopyDataBytes(made!, atOffset: 0, dataLength: 2, destination: &out) == 0)
        #expect(out == [0, 0])
        #expect(CMBlockBufferCopyDataBytes(made!, atOffset: 1, dataLength: 2, destination: &out) == kCMBlockBufferBadOffsetParameterErr)
    }

    @Test func memoryBlocksAreFreed() throws {
        final class Counter: @unchecked Sendable { var freed = 0 }
        let counter = Counter()
        do {
            let memory = UnsafeMutableRawBufferPointer.allocate(byteCount: 16, alignment: 1)
            let b = try CMBlockBuffer(buffer: memory, deallocator: { p, _ in p.deallocate(); counter.freed += 1 })
            var length = 0
            var pointer: UnsafeMutablePointer<CChar>?
            #expect(CMBlockBufferGetDataPointer(b, atOffset: 4, lengthAtOffsetOut: &length, totalLengthOut: nil, dataPointerOut: &pointer) == 0)
            #expect(length == 12 && UnsafeMutableRawPointer(pointer!) == memory.baseAddress! + 4)
        }
        #expect(counter.freed == 1)
    }
}

@Suite struct CMSampleBufferTests {
    func makeBuffer(samples: Int = 3) throws -> CMSampleBuffer {
        let data = try CMBlockBuffer(length: 6 * samples, flags: .assureMemoryNow)
        try Data((0..<(6 * samples)).map(UInt8.init)).withUnsafeBytes { try data.replaceDataBytes(with: $0) }
        let format = try CMFormatDescription(mediaType: .muxed, mediaSubType: .mpeg2Transport)
        let timing = CMSampleTimingInfo(duration: CMTime(value: 1, timescale: 30), presentationTimeStamp: CMTime(value: 10, timescale: 30),
                                        decodeTimeStamp: .invalid)
        return try CMSampleBuffer(dataBuffer: data, formatDescription: format, numSamples: samples, sampleTimings: [timing], sampleSizes: [6])
    }

    @Test func timingAndSizes() throws {
        let sb = try makeBuffer()
        #expect(sb.numSamples == 3)
        #expect(sb.duration == CMTime(value: 3, timescale: 30))
        #expect(sb.presentationTimeStamp == CMTime(value: 10, timescale: 30))
        #expect(!sb.decodeTimeStamp.isValid)
        #expect(try sb.sampleTimingInfo(at: 2).presentationTimeStamp == CMTime(value: 12, timescale: 30))
        #expect(sb.sampleSize(at: 1) == 6 && sb.totalSampleSize == 18)
        #expect(sb.formatDescription?.mediaType == .muxed)
        #expect(sb.dataReadiness == .ready && sb.isValid)
        #expect(CMSampleBufferGetNumSamples(sb) == 3)

        var timings = [CMSampleTimingInfo](repeating: .invalid, count: 1)
        var needed = 0
        #expect(CMSampleBufferGetSampleTimingInfoArray(sb, entryCount: 1, arrayToFill: &timings, entriesNeededOut: &needed) == 0)
        #expect(needed == 1 && timings[0].duration == CMTime(value: 1, timescale: 30))

        try sb.setOutputPresentationTimeStamp(.zero)
        #expect(sb.outputPresentationTimeStamp == .zero)
    }

    @Test func splittingIntoSamples() throws {
        let sb = try makeBuffer()
        let middle = try CMSampleBuffer(copying: sb, forRange: 1..<2)
        #expect(middle.numSamples == 1)
        #expect(middle.presentationTimeStamp == CMTime(value: 11, timescale: 30))
        #expect(try middle.dataBuffer?.dataBytes() == Data([6, 7, 8, 9, 10, 11]))
        let singles = Array(try sb.singleSampleBuffers())
        #expect(singles.count == 3)
        #expect(singles.map(\.presentationTimeStamp) == [10, 11, 12].map { CMTime(value: $0, timescale: 30) })
        var indices: [Int] = []
        #expect(CMSampleBufferCallBlockForEachSample(sb) { _, i in indices.append(i); return 0 } == 0)
        #expect(indices == [0, 1, 2])
    }

    @Test func dataReadinessAndInvalidation() throws {
        var made = 0
        let sb = try CMSampleBuffer(dataBuffer: nil, formatDescription: nil, numSamples: 1, sampleTimings: [], sampleSizes: []) { _ in
            made += 1
            return 0
        }
        #expect(sb.dataReadiness == .notReady)
        let follower = try CMSampleBuffer(dataBuffer: nil, formatDescription: nil, numSamples: 1, sampleTimings: [], sampleSizes: []) { _ in -1 }
        try follower.trackDataReadiness(sb)
        let posted = Box()
        let observer = NotificationCenter.default.addObserver(forName: CMSampleBuffer.dataBecameReady, object: sb, queue: nil) { _ in
            posted.count += 1
        }
        defer { NotificationCenter.default.removeObserver(observer) }
        try sb.makeDataReady()
        #expect(made == 1 && sb.dataReadiness == .ready && posted.count == 1)
        #expect(follower.dataReadiness == .ready)

        var invalidated = 0
        try sb.setInvalidateHandler { _ in invalidated += 1 }
        try sb.invalidate()
        try sb.invalidate()
        #expect(!sb.isValid && invalidated == 1)
        #expect(throws: (any Error).self) { try sb.setDataReadiness(.ready) }
    }

    @Test func attachments() throws {
        let sb = try makeBuffer()
        sb.attachments[.resetDecoderBeforeDecoding] = .shouldPropagate(true)
        sb.attachments["note"] = .shouldNotPropagate("local")
        #expect(sb.attachments.propagated.count == 1 && sb.attachments.nonPropagated.count == 1)
        let other = try makeBuffer(samples: 1)
        sb.propagateAttachments(to: other)
        #expect(other.attachments[.resetDecoderBeforeDecoding]?.mode == .shouldPropagate)
        #expect(other.attachments["note"] == nil)
        var mode: CMAttachmentMode = 99
        #expect(CMGetAttachment(sb, key: "note", attachmentModeOut: &mode) != nil && mode == kCMAttachmentMode_ShouldNotPropagate)
        CMRemoveAllAttachments(sb)
        #expect(CMCopyDictionaryOfAttachments(allocator: nil, target: sb, attachmentMode: kCMAttachmentMode_ShouldPropagate) == nil)

        sb.sampleAttachments[0][.notSync] = true
        #expect(sb.sampleAttachments[0][.notSync] as? NSNumber == NSNumber(value: true))
        #expect(sb.sampleAttachments[1][.notSync] == nil)
    }
}

@Suite struct CMQueueTests {
    func sample(_ pts: Int64) throws -> CMSampleBuffer {
        let t = CMSampleTimingInfo(duration: CMTime(value: 1, timescale: 10), presentationTimeStamp: CMTime(value: pts, timescale: 10),
                                   decodeTimeStamp: .invalid)
        return try CMSampleBuffer(dataBuffer: nil, formatDescription: nil, numSamples: 1, sampleTimings: [t], sampleSizes: [])
    }

    @Test func sortedQueueAndTriggers() throws {
        let queue = try CMBufferQueue(capacity: 0, handlers: .outputPTSSortedSampleBuffers)
        var fired = 0
        let token = try queue.installTrigger(condition: .whenDurationBecomesGreaterThanOrEqualTo(CMTime(value: 3, timescale: 10))) { _ in
            fired += 1
        }
        for pts: Int64 in [5, 1, 3] { try queue.enqueue(try sample(pts)) }
        #expect(fired == 1 && queue.testTrigger(token))
        #expect(queue.bufferCount == 3)
        #expect(queue.duration == CMTime(value: 3, timescale: 10))
        #expect(queue.minPresentationTimeStamp == CMTime(value: 1, timescale: 10))
        #expect(queue.endPresentationTimeStamp == CMTime(value: 6, timescale: 10))
        #expect((queue.dequeue() as? CMSampleBuffer)?.presentationTimeStamp == CMTime(value: 1, timescale: 10))
        #expect(!queue.testTrigger(token))
        try queue.markEndOfData()
        #expect(throws: (any Error).self) { try queue.enqueue(try sample(9)) }
        _ = queue.dequeue(); _ = queue.dequeue()
        #expect(queue.isAtEndOfData)
        try queue.reset()
        #expect(!queue.containsEndOfData && queue.isEmpty)
        try queue.removeTrigger(token)
    }

    @Test func cFunctionsAndCapacity() throws {
        var q: CMBufferQueue?
        #expect(CMBufferQueueCreate(allocator: nil, capacity: 1, callbacks: CMBufferQueueGetCallbacksForUnsortedSampleBuffers(),
                                    queueOut: &q) == 0)
        #expect(CMBufferQueueEnqueue(q!, buffer: try sample(1)) == 0)
        #expect(CMBufferQueueEnqueue(q!, buffer: try sample(2)) == kCMBufferQueueError_QueueIsFull)
        #expect(CMBufferQueueGetBufferCount(q!) == 1)
    }

    @Test func simpleQueue() throws {
        let q = try CMSimpleQueue(capacity: 2)
        let a = UnsafeRawPointer(bitPattern: 0x10)!, b = UnsafeRawPointer(bitPattern: 0x20)!
        try q.enqueue(a)
        try q.enqueue(b)
        #expect(throws: (any Error).self) { try q.enqueue(a) }
        #expect(q.fullness == 1 && q.head == a)
        #expect(q.dequeue() == a && q.count == 1)
        try q.reset()
        #expect(q.dequeue() == nil)
    }
}

@Suite struct CMSyncTests {
    @Test func timebaseRunsAtItsRate() async throws {
        let clock = CMClock.hostTimeClock
        let tb = try CMTimebase(sourceClock: clock)
        #expect(tb.time == .zero && tb.rate == 0)
        try tb.setTime(CMTime(value: 10, timescale: 1))
        // At twice the host clock's rate: between twice the sleep and twice the host time that really passed.
        let start = clock.time.seconds
        try tb.setRate(2)
        #expect(tb.effectiveRate == 2)
        try await Task.sleep(nanoseconds: 100_000_000)
        let elapsed = tb.time.seconds - 10
        let host = clock.time.seconds - start
        #expect(elapsed >= 0.2 - 1e-6 && elapsed <= 2 * host + 1e-6)

        let child = try CMTimebase(sourceTimebase: tb)
        try child.setRate(0.5)
        #expect(child.effectiveRate == 1)
        #expect(child.ultimateSourceClock == clock)
        #expect(abs(tb.rate(relativeTo: clock) - 2) < 1e-9)

        try tb.setRate(0)
        let frozen = tb.time
        try await Task.sleep(nanoseconds: 20_000_000)
        #expect(tb.time == frozen)
    }

    @Test func convertingTimes() throws {
        let tb = try CMTimebase(sourceClock: .hostTimeClock)
        let host = CMClock.hostTimeClock.time
        try tb.setRateAndAnchorTime(rate: 1, anchorTime: CMTime(value: 100, timescale: 1), referenceTime: host)
        let back = tb.convertTime(CMTime(value: 105, timescale: 1), to: CMClock.hostTimeClock)
        #expect(abs((back - host).seconds - 5) < 1e-6)
        #expect(abs(CMSyncConvertTime(host, from: CMClock.hostTimeClock, to: tb).seconds - 100) < 1e-6)
        #expect(CMClockConvertHostTimeToSystemUnits(CMTime(value: 1, timescale: 1)) == 1_000_000_000)
    }

    @Test func notifications() throws {
        let tb = try CMTimebase(sourceClock: .hostTimeClock)
        let rateChanges = Box(), jumps = Box()
        let a = NotificationCenter.default.addObserver(forName: CMTimebase.effectiveRateChanged, object: tb, queue: nil) { _ in rateChanges.count += 1 }
        let b = NotificationCenter.default.addObserver(forName: CMTimebase.timeJumped, object: tb, queue: nil) { _ in jumps.count += 1 }
        defer { NotificationCenter.default.removeObserver(a); NotificationCenter.default.removeObserver(b) }
        try tb.setRate(1)
        try tb.setRate(1)
        try tb.setTime(.zero)
        #expect(rateChanges.count == 1 && jumps.count == 1)
    }
}

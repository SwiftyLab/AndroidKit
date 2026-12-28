import CoreMedia
import Foundation
import Testing

private func seconds(_ n: Int64) -> CMTime { CMTime(value: n, timescale: 1) }

@Suite struct SampleInteropJourneyTests {
    private func ready() throws -> CMSampleBuffer {
        let bytes = try CMBlockBuffer(length: 6, flags: .assureMemoryNow)
        try Data([1, 2, 3, 4, 5, 6]).withUnsafeBytes { try bytes.replaceDataBytes(with: $0) }
        let format = try CMFormatDescription(mediaType: .metadata, mediaSubType: .init(rawValue: kCMMetadataFormatType_Boxed))
        var timing = CMSampleTimingInfo(duration: seconds(2), presentationTimeStamp: seconds(10), decodeTimeStamp: seconds(9))
        var sample: CMSampleBuffer?
        let status = CMSampleBufferCreateReady(allocator: nil, dataBuffer: bytes, formatDescription: format, sampleCount: 3,
            sampleTimingEntryCount: 1, sampleTimingArray: &timing, sampleSizeEntryCount: 3, sampleSizeArray: [2, 1, 3],
            sampleBufferOut: &sample)
        try #require(status == noErr)
        return try #require(sample)
    }

    @Test func trimAndSpeedAffectTheOutputWithoutRewritingStoredTimestamps() throws {
        let buffer = try ready()
        #expect(CMSampleBufferGetTypeID() == CMSampleBuffer.typeID)
        #expect(CMSampleBufferGetFormatDescription(buffer)?.mediaType == .metadata)
        #expect(CMSampleBufferGetTotalSampleSize(buffer) == 6 && CMSampleBufferGetNumSamples(buffer) == 3)
        #expect(CMSampleBufferGetSampleSize(buffer, at: 2) == 3)
        let trim = try #require(CMTimeCopyAsDictionary(seconds(1), allocator: nil))
        buffer.attachments[.trimDurationAtStart] = .shouldPropagate(seconds(1))
        buffer.attachments[.trimDurationAtEnd] = .shouldPropagate(trim)
        buffer.attachments[.speedMultiplier] = .shouldNotPropagate(2.0)
        #expect(buffer.attachments[.speedMultiplier]?.mode == .shouldNotPropagate)
        #expect(CMSampleBufferGetPresentationTimeStamp(buffer) == seconds(10))
        #expect(CMSampleBufferGetDecodeTimeStamp(buffer) == seconds(9))
        #expect(CMSampleBufferGetDuration(buffer) == seconds(6))
        #expect(CMSampleBufferGetOutputDuration(buffer) == seconds(2))
        #expect(CMSampleBufferGetOutputPresentationTimeStamp(buffer) == seconds(11))
        #expect(CMSampleBufferGetOutputDecodeTimeStamp(buffer) == seconds(10))
        #expect(CMSampleBufferSetOutputPresentationTimeStamp(buffer, newValue: seconds(20)) == noErr)

        var timing = CMSampleTimingInfo()
        var needed = 0
        #expect(CMSampleBufferGetSampleTimingInfo(buffer, at: 2, timingInfoOut: &timing) == noErr)
        #expect(timing.presentationTimeStamp == seconds(14))
        #expect(CMSampleBufferGetSampleTimingInfoArray(buffer, entryCount: 1, arrayToFill: &timing,
                                                       entriesNeededOut: &needed) == noErr)
        #expect(needed == 1 && timing.presentationTimeStamp == seconds(10))
        #expect(CMSampleBufferGetOutputSampleTimingInfoArray(buffer, entryCount: 1, arrayToFill: &timing,
                                                             entriesNeededOut: &needed) == noErr)
        #expect(timing.presentationTimeStamp == seconds(20) && timing.decodeTimeStamp == seconds(19))
        #expect(CMSampleBufferGetSampleSizeArray(buffer, entryCount: 0, arrayToFill: nil, entriesNeededOut: &needed) == noErr)
        #expect(needed == 3)
        var sizes = [Int](repeating: 0, count: needed)
        #expect(CMSampleBufferGetSampleSizeArray(buffer, entryCount: 1, arrayToFill: &sizes,
                                                 entriesNeededOut: nil) == kCMSampleBufferError_ArrayTooSmall)
        #expect(CMSampleBufferGetSampleSizeArray(buffer, entryCount: 3, arrayToFill: &sizes, entriesNeededOut: nil) == noErr)
        #expect(sizes == [2, 1, 3])

        var retimed: CMSampleBuffer?
        #expect(CMSampleBufferCreateCopyWithNewTiming(allocator: nil, sampleBuffer: buffer, sampleTimingEntryCount: 1,
                                                      sampleTimingArray: &timing, sampleBufferOut: &retimed) == noErr)
        #expect(retimed?.presentationTimeStamp == seconds(20))
        #expect(buffer.presentationTimeStamp == seconds(10))
    }

    @Test func partialCopiesPropagateOnlySharedMetadataAndKeepPerSampleFlags() throws {
        let source = try ready()
        CMSetAttachments(source, attachments: ["scene": "dawn", "take": 3], attachmentMode: kCMAttachmentMode_ShouldPropagate)
        source.attachments.merge(["note": "local"], mode: .shouldNotPropagate)
        #expect(CMSampleBufferGetSampleAttachmentsArray(source, createIfNecessary: false) == nil)
        let key = CMSampleBuffer.PerSampleAttachmentsDictionary.Key(rawValue: "lane")
        source.sampleAttachments[1][key] = 7
        #expect(CMSampleBufferGetSampleAttachmentsArray(source, createIfNecessary: true)?.count == 3)
        #expect(source.sampleAttachments.map { $0.map(\.key.rawValue) } == [[], ["lane"], []])
        var result: CMSampleBuffer?
        let status = CMSampleBufferCopySampleBufferForRange(allocator: nil, sampleBuffer: source,
            sampleRange: CFRange(location: 1, length: 2), sampleBufferOut: &result)
        try #require(status == noErr)
        let partial = try #require(result)
        #expect(try partial.dataBuffer?.dataBytes() == Data([3, 4, 5, 6]))
        #expect(partial.attachments["scene"]?.value as? String == "dawn")
        #expect(partial.attachments.nonPropagated.isEmpty)
        #expect(partial.sampleAttachments[0][key] as? Int == 7)
        partial.sampleAttachments[0][key] = nil
        #expect(source.sampleAttachments[1][key] as? Int == 7)
        let shared = CMCopyDictionaryOfAttachments(allocator: nil, target: partial, attachmentMode: kCMAttachmentMode_ShouldPropagate)
        #expect(shared?["take"] as? Int == 3)
        CMRemoveAttachment(partial, key: "take")
        #expect(partial.attachments.propagated.count == 1)
        CMRemoveAllAttachments(partial)
        #expect(partial.attachments.propagated.isEmpty)
        CMPropagateAttachments(source, destination: partial)
        #expect(partial.attachments.propagated.count == 2 && partial.attachments.nonPropagated.isEmpty)
        partial.attachments = source.attachments
        #expect(partial.attachments.nonPropagated["note"] as? String == "local")
        partial.attachments.removeAll()
        #expect(source.attachments.nonPropagated.count == 1)

        var full: CMSampleBuffer?
        #expect(CMSampleBufferCreateCopy(allocator: nil, sampleBuffer: source, sampleBufferOut: &full) == noErr)
        let duplicate = try #require(full)
        #expect(Set([source, duplicate, source]).count == 2)
        #expect(CMSampleBufferGetDataBuffer(duplicate) === source.dataBuffer)
        var visits: [Int] = []
        let stop = CMSampleBufferCallForEachSample(duplicate, callback: { sample, index, _ in
            visits.append(sample.totalSampleSize)
            return index == 1 ? -42 : noErr
        }, refcon: nil)
        #expect(stop == -42 && visits == [2, 1])
    }

    @Test func lazyCreationDeliversDataOnceAndInvalidationStopsFurtherChanges() throws {
        let block = try CMBlockBuffer(length: 4, flags: .assureMemoryNow)
        var calls = 0
        var size = 4
        var created: CMSampleBuffer?
        let status = CMSampleBufferCreate(allocator: nil, dataBuffer: nil, dataReady: false, makeDataReadyCallback: { sample, _ in
            calls += 1
            return CMSampleBufferSetDataBuffer(sample, newValue: block)
        }, refcon: nil, formatDescription: nil, sampleCount: 1, sampleTimingEntryCount: 0, sampleTimingArray: nil,
        sampleSizeEntryCount: 1, sampleSizeArray: &size, sampleBufferOut: &created)
        try #require(status == noErr)
        let sample = try #require(created)
        #expect(!CMSampleBufferDataIsReady(sample))
        #expect(CMSampleBufferMakeDataReady(sample) == noErr)
        #expect(CMSampleBufferMakeDataReady(sample) == noErr)
        #expect(calls == 1 && CMSampleBufferDataIsReady(sample))
        #expect(CMSampleBufferGetDataBuffer(sample) === block)
        #expect(CMSampleBufferSetDataBuffer(sample, newValue: block) == kCMSampleBufferError_AlreadyHasDataBuffer)
        var invalidations: [UInt64] = []
        #expect(CMSampleBufferSetInvalidateCallback(sample, callback: { _, token in invalidations.append(token) }, refcon: 71) == noErr)
        #expect(CMSampleBufferInvalidate(sample) == noErr && !CMSampleBufferIsValid(sample))
        #expect(CMSampleBufferInvalidate(sample) == noErr && invalidations == [71])
        #expect(CMSampleBufferSetDataReady(sample) == kCMSampleBufferError_Invalidated)
    }

    @Test func trackedFailuresAndMissingSampleTablesReportTheOriginalStatus() throws {
        var made: CMSampleBuffer?
        let status = CMSampleBufferCreateWithMakeDataReadyHandler(nil, nil, false, nil, 0, 0, nil, 0, nil, &made) { _ in -57 }
        try #require(status == noErr)
        let source = try #require(made)
        let follower = try ready()
        #expect(CMSampleBufferMakeDataReady(source) == -57)
        #expect(CMSampleBufferSetDataFailed(source, status: -57) == noErr)
        #expect(CMSampleBufferTrackDataReadiness(follower, sampleBufferToTrack: source) == noErr)
        var reason: OSStatus = 0
        #expect(CMSampleBufferHasDataFailed(follower, statusOut: &reason) && reason == -57)
        #expect(CMSampleBufferSetDataReady(follower) == noErr)
        #expect(!CMSampleBufferHasDataFailed(follower, statusOut: &reason) && reason == noErr)
        var count = 5
        #expect(CMSampleBufferGetSampleTimingInfoArray(source, entryCount: 0, arrayToFill: nil,
            entriesNeededOut: &count) == kCMSampleBufferError_BufferHasNoSampleTimingInfo)
        #expect(count == 0)
        #expect(CMSampleBufferGetOutputSampleTimingInfoArray(source, entryCount: 0, arrayToFill: nil,
            entriesNeededOut: &count) == kCMSampleBufferError_BufferHasNoSampleTimingInfo)
        #expect(CMSampleBufferGetSampleSizeArray(source, entryCount: 0, arrayToFill: nil,
            entriesNeededOut: &count) == kCMSampleBufferError_BufferHasNoSampleSizes)
        var observed = false
        #expect(CMSampleBufferSetInvalidateHandler(source) { _ in observed = true } == noErr)
        #expect(CMSampleBufferInvalidate(source) == noErr && observed)
    }
}

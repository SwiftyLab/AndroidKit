import CoreMedia
import Foundation
import Testing

private func tick(_ n: Int64) -> CMTime { CMTime(value: n, timescale: 25) }

@Suite struct MediaQueueJourneyTests {
    private func sample(_ pts: Int64) throws -> CMSampleBuffer {
        let time = CMSampleTimingInfo(duration: tick(1), presentationTimeStamp: tick(pts), decodeTimeStamp: tick(pts - 1))
        return try CMSampleBuffer(dataBuffer: CMBlockBuffer(length: 4), formatDescription: nil, numSamples: 1,
                                  sampleTimings: [time], sampleSizes: [4])
    }

    @Test func builtInHandlersExposeSampleTimingAndRejectForeignBuffers() throws {
        let early = try sample(3)
        let late = try sample(6)
        let foreign = NSObject()
        let fifo = CMBufferQueue.Handlers.unsortedSampleBuffers
        let sorted = CMBufferQueue.Handlers.outputPTSSortedSampleBuffers
        #expect(fifo.compare == nil)
        for handlers in [fifo, sorted] {
            let decode = try #require(handlers.getDecodeTimeStamp)
            let presentation = try #require(handlers.getPresentationTimeStamp)
            let size = try #require(handlers.getSize)
            let ready = try #require(handlers.isDataReady)
            #expect(decode(early) == tick(2) && presentation(early) == tick(3))
            #expect(handlers.getDuration(early) == tick(1) && size(early) == 4)
            #expect(ready(early))
            #expect(!decode(foreign).isValid && !presentation(foreign).isValid)
            #expect(!handlers.getDuration(foreign).isValid && size(foreign) == 0)
            #expect(!ready(foreign))
        }
        let compare = try #require(sorted.compare)
        #expect(compare(early, late) == .compareLessThan)
        #expect(compare(late, early) == .compareGreaterThan)
        #expect(compare(foreign, foreign) == .compareEqualTo)
    }

    @Test func aSortedQueueHoldsTheHeadUntilItsDataArrivesThenDrainsToEnd() throws {
        var result: CMBufferQueue?
        let status = CMBufferQueueCreate(allocator: nil, capacity: 4,
            callbacks: CMBufferQueueGetCallbacksForSampleBuffersSortedByOutputPTS(), queueOut: &result)
        try #require(status == noErr)
        let queue = try #require(result)
        #expect(CMBufferQueueGetTypeID() == CMBufferQueue.typeID)
        let early = try sample(2)
        let late = try sample(5)
        try early.setDataReadiness(.notReady)
        var threshold: CMBufferQueueTriggerToken?
        var countChanges = 0
        let installed = CMBufferQueueInstallTriggerWithIntegerThreshold(queue, callback: { _, _ in countChanges += 1 },
            refcon: nil, condition: kCMBufferQueueTrigger_WhenBufferCountBecomesGreaterThan, threshold: 1, triggerTokenOut: &threshold)
        try #require(installed == noErr)
        let token = try #require(threshold)
        #expect(CMBufferQueueEnqueue(queue, buffer: late) == noErr)
        #expect(!CMBufferQueueTestTrigger(queue, triggerToken: token))
        #expect(CMBufferQueueEnqueue(queue, buffer: early) == noErr)
        #expect(countChanges == 1 && CMBufferQueueTestTrigger(queue, triggerToken: token))
        #expect(CMBufferQueueGetFirstDecodeTimeStamp(queue) == tick(1))
        #expect(CMBufferQueueGetMinDecodeTimeStamp(queue) == tick(1))
        #expect(CMBufferQueueGetFirstPresentationTimeStamp(queue) == tick(2))
        #expect(CMBufferQueueGetMinPresentationTimeStamp(queue) == tick(2))
        #expect(CMBufferQueueGetMaxPresentationTimeStamp(queue) == tick(5))
        #expect(CMBufferQueueGetEndPresentationTimeStamp(queue) == tick(6))
        #expect(CMBufferQueueGetTotalSize(queue) == 8 && CMBufferQueueGetDuration(queue) == tick(2))
        #expect(CMBufferQueueCopyHead(queue) === early)
        #expect(CMBufferQueueDequeueIfDataReady(queue) == nil)
        #expect(CMBufferQueueMarkEndOfData(queue) == noErr)
        #expect(CMBufferQueueContainsEndOfData(queue) && !CMBufferQueueIsAtEndOfData(queue))
        #expect(CMBufferQueueEnqueue(queue, buffer: late) == kCMBufferQueueError_EnqueueAfterEndOfData)
        #expect(CMSampleBufferSetDataReady(early) == noErr)
        #expect(CMBufferQueueDequeueIfDataReady(queue) === early)
        #expect(!CMBufferQueueTestTrigger(queue, triggerToken: token))
        #expect(CMBufferQueueDequeue(queue) === late)
        #expect(CMBufferQueueIsAtEndOfData(queue) && CMBufferQueueIsEmpty(queue))
        #expect(CMBufferQueueRemoveTrigger(queue, triggerToken: token) == noErr)
        #expect(CMBufferQueueRemoveTrigger(queue, triggerToken: token) == kCMBufferQueueError_InvalidTriggerToken)
        #expect(CMBufferQueueReset(queue) == noErr && !queue.containsEndOfData)
    }

    @Test func validationAndResetCallbacksVisitOnlyAcceptedSamples() throws {
        var result: CMBufferQueue?
        var handlers = CMBufferQueue.Handlers.outputPTSSortedSampleBuffers
        let status = withUnsafePointer(to: &handlers) {
            CMBufferQueueCreateWithHandlers(nil, 0, OpaquePointer($0), &result)
        }
        try #require(status == noErr)
        let queue = try #require(result)
        let rejected = try sample(3)
        let first = try sample(1)
        let second = try sample(2)
        let validation = CMBufferQueueSetValidationCallback(queue, callback: { _, buffer, _ in
            buffer === rejected ? -91 : noErr
        }, refcon: nil)
        #expect(validation == noErr)
        #expect(CMBufferQueueEnqueue(queue, buffer: rejected) == -91)
        #expect(queue.isEmpty)
        #expect(CMBufferQueueSetValidationHandler(queue) { _, item in item is CMSampleBuffer ? noErr : -92 } == noErr)
        var resets = 0
        var changes = 0
        var crossings = 0
        let reset = CMBufferQueueInstallTrigger(queue, callback: { _, _ in resets += 1 }, refcon: nil,
            condition: kCMBufferQueueTrigger_WhenReset, time: .invalid, triggerTokenOut: nil)
        #expect(reset == noErr)
        let min = CMBufferQueueInstallTriggerHandler(queue, kCMBufferQueueTrigger_WhenMinPresentationTimeStampChanges,
            .invalid, nil) { _ in changes += 1 }
        #expect(min == noErr)
        let count = CMBufferQueueInstallTriggerHandlerWithIntegerThreshold(queue,
            kCMBufferQueueTrigger_WhenBufferCountBecomesLessThan, 2, nil) { _ in crossings += 1 }
        #expect(count == noErr)
        let duration = try queue.installTrigger(condition: .whenDurationBecomesGreaterThanOrEqualTo(tick(2)))
        try queue.enqueue(second)
        try queue.enqueue(first)
        #expect(changes == 2 && queue.testTrigger(duration))
        var visited: [CMTime] = []
        let stopped = CMBufferQueueCallForEachBuffer(queue, callback: { item, _ in
            if let sample = item as? CMSampleBuffer { visited.append(sample.presentationTimeStamp) }
            return -97
        }, refcon: nil)
        #expect(stopped == -97 && visited == [tick(1)])
        visited.removeAll()
        let cleared = CMBufferQueueResetWithCallback(queue, callback: { item, _ in
            if let sample = item as? CMSampleBuffer { visited.append(sample.presentationTimeStamp) }
        }, refcon: nil)
        #expect(cleared == noErr && visited == [tick(1), tick(2)])
        #expect(queue.isEmpty && !queue.testTrigger(duration))
        #expect(resets == 1 && crossings == 1 && changes == 3)
    }

    @Test func aBoundedPointerQueueKeepsFIFOOrderAndReleasesCapacityOnReset() throws {
        var result: CMSimpleQueue?
        #expect(CMSimpleQueueCreate(allocator: nil, capacity: 2, queueOut: &result) == noErr)
        let queue = try #require(result)
        #expect(CMSimpleQueueGetTypeID() == CMSimpleQueue.typeID)
        #expect(CMSimpleQueueGetCapacity(queue) == 2)
        let payload: [UInt8] = [2, 4, 6]
        try payload.withUnsafeBytes { bytes in
            let base = try #require(bytes.baseAddress)
            #expect(CMSimpleQueueEnqueue(queue, element: base) == noErr)
            #expect(CMSimpleQueueEnqueue(queue, element: base + 1) == noErr)
            #expect(CMSimpleQueueEnqueue(queue, element: base + 2) == kCMSimpleQueueError_QueueIsFull)
            #expect(CMSimpleQueueGetCount(queue) == 2 && CMSimpleQueueGetHead(queue) == base)
            #expect(CMSimpleQueueDequeue(queue) == base && CMSimpleQueueGetHead(queue) == base + 1)
            #expect(CMSimpleQueueReset(queue) == noErr && CMSimpleQueueGetCount(queue) == 0)
            #expect(CMSimpleQueueEnqueue(queue, element: base + 2) == noErr)
            #expect(CMSimpleQueueDequeue(queue) == base + 2 && CMSimpleQueueDequeue(queue) == nil)
        }
    }
}

import Foundation
import CoreMedia
import Testing

private final class PendingFrame: NSObject {
    var ready = false
}

@Suite struct SparseSampleDefaultsTests {
    @Test func delayedHeadTriggersOnceAndEndOfDataWaitsForConsumption() throws {
        let name = "PendingFrame.ready"
        let handlers = CMBufferQueue.Handlers { builder in
            builder.getDuration { _ in CMTime(value: 1, timescale: 24) }
            builder.isDataReady { ($0 as? PendingFrame)?.ready == true }
            builder.dataBecameReadyNotification = name
        }
        let queue = try CMBufferQueue(capacity: 2, handlers: handlers)
        var transitions: [String] = []
        let ready = try queue.installTrigger(condition: .whenDataBecomesReady) { _ in transitions.append("ready") }
        let end = try queue.installTrigger(condition: .whenEndOfDataReached) { _ in transitions.append("end") }
        var combined: CMBufferQueueTriggerToken?
        let installed = CMBufferQueueInstallTrigger(queue, callback: nil, refcon: nil,
            condition: kCMBufferQueueTrigger_WhenDurationBecomesGreaterThanOrEqualToAndBufferCountBecomesGreaterThan,
            time: CMTime(value: 2, timescale: 24), triggerTokenOut: &combined)
        try #require(installed == noErr)
        let threshold = try #require(combined)
        let first = PendingFrame()
        let next = PendingFrame()
        next.ready = true
        try queue.enqueue(first)
        #expect(!queue.testTrigger(threshold))
        try queue.enqueue(next)
        #expect(queue.testTrigger(threshold) && !queue.testTrigger(ready))
        try queue.markEndOfData()
        let snapshot = Array(queue.buffers)
        try #require(snapshot.count == 2)
        #expect(snapshot[0] === first && snapshot[1] === next)
        #expect(queue.dequeueIfDataReady() == nil && transitions.isEmpty)
        first.ready = true
        for _ in 0..<2 { NotificationCenter.default.post(name: Notification.Name(name), object: first) }
        #expect(transitions == ["ready"])
        #expect(queue.dequeueIfDataReady() === first)
        #expect(!queue.testTrigger(threshold) && !queue.testTrigger(end))
        #expect(queue.dequeueIfDataReady() === next)
        #expect(transitions == ["ready", "end"] && queue.testTrigger(end))
        try queue.removeTrigger(end)
        #expect(!queue.testTrigger(end))
    }

    @Test func queuesWithoutSampleTimingDoNotInventTimestampsOrSizes() throws {
        let item = NSObject()
        let queue = try CMBufferQueue(capacity: 2, handlers: .init { _ in })
        try queue.enqueue(item)
        #expect(!queue.duration.isValid)
        #expect(!queue.minDecodeTimeStamp.isValid && !queue.firstDecodeTimeStamp.isValid)
        #expect(!queue.firstPresentationTimeStamp.isValid && !queue.maxPresentationTimeStamp.isValid)
        #expect(queue.dequeueIfDataReady() === item)

        var callbacks = CMBufferQueueGetCallbacksForSampleBuffersSortedByOutputPTS().pointee
        let notification = NSString(string: "SampleBecameReady")
        callbacks.dataBecameReadyNotification = Unmanaged.passUnretained(notification)
        var result: CMBufferQueue?
        let status = withExtendedLifetime(notification) {
            CMBufferQueueCreate(allocator: nil, capacity: 2, callbacks: &callbacks, queueOut: &result)
        }
        try #require(status == noErr)
        let sorted = try #require(result)
        #expect(!sorted.endPresentationTimeStamp.isValid)
        try sorted.enqueue(item)
        try sorted.enqueue(NSObject())
        #expect(!sorted.firstPresentationTimeStamp.isValid && !sorted.firstDecodeTimeStamp.isValid)
        #expect(!sorted.duration.isValid && sorted.totalSize == 0)
        #expect(sorted.dequeueIfDataReady() == nil && sorted.dequeue() === item)
    }

    @Test func underspecifiedTextTrackUsesOriginAndOpaqueBlackDefaults() throws {
        let details: [String: Any] = [kCMTextFormatDescriptionExtension_DefaultTextBox: [String: Int]()]
        var description: CMFormatDescription?
        try #require(CMFormatDescriptionCreate(allocator: nil, mediaType: kCMMediaType_Text,
            mediaSubType: kCMTextFormatType_3GText, extensions: details as CFDictionary, formatDescriptionOut: &description) == noErr)
        let text = try #require(description)
        let alignment = try text.justification()
        #expect(alignment.horizontal.rawValue == 0 && alignment.vertical.rawValue == 0)
        #expect(try text.displayFlags().rawValue == 0)
        let style = try text.defaultStyle()
        #expect(!style.bold && !style.italic && !style.underline)
        #expect(style.localFontID == 0 && style.fontSize == 0 && style.colorComponents == [0, 0, 0, 1])
        #expect(try text.defaultTextBox(originIsAtTopLeft: true, heightOfTextTrack: 64) == .zero)
        #expect(try text.defaultTextBox(originIsAtTopLeft: false, heightOfTextTrack: 64).origin.y == 64)
        #expect(text.dimensions.width == 0 && text.dimensions.height == 0)
        #expect(!text.frameDuration.isValid && text.frameQuanta == 0 && text.timeCodeFlags.isEmpty)
        #expect(CMTimeCodeFormatDescriptionGetTimeCodeFlags(text) == 0)
    }

    @Test func sparseHEVCPropertiesExpandOnlyWhenEdited() throws {
        var samples = CMSampleBuffer.SamplePropertiesCollection(sampleCount: 3, sizes: nil, timings: nil)
        let flags = samples[1].attachments
        #expect(!flags.isPartialSync && !flags.doNotDisplay)
        #expect(!flags.hevcTemporalSubLayerAccess && !flags.hevcStepwiseTemporalSubLayerAccess)
        #expect(samples[0].size == nil && !samples[0].timing.presentationTimeStamp.isValid)
        let raw: [String: any Sendable] = [kCMHEVCTemporalLevelInfoKey_TemporalLevel: 2]
        var headers = flags
        headers[rawAttachment: kCMSampleAttachmentKey_HEVCTemporalLevelInfo] = raw
        let layer = try #require(headers.hevcTemporalInfo)
        #expect(layer.temporalLayerID == 2 && layer.profileSpace == 0)
        #expect(layer.tierFlag == 0 && layer.profileIndex == 0 && layer.levelIndex == 0)
        samples[1] = .init(size: 4, timing: .invalid, attachments: headers)
        #expect(samples.map(\.size) == [0, 4, 0])
        #expect(samples[0].attachments == flags && samples[2].attachments == flags)
        samples[1].size = nil
        #expect(samples[1].size == 0 && samples[1].attachments.hevcTemporalInfo == layer)
    }

    @Test func metadataRegistryRejectsConflictingDefinitionsAndHandlesUnknownTypes() throws {
        let unknown = "org.example.media.unregistered"
        #expect(CMMetadataDataTypeRegistryGetDataTypeDescription(unknown).isEmpty)
        #expect(CMMetadataDataTypeRegistryGetConformingDataTypes(unknown).count == 0)
        #expect(CMMetadataDataTypeRegistryGetBaseDataTypeForConformingDataType(unknown).isEmpty)
        let type = kCMMetadataDataType_QuickTimeMetadataUUID
        let description = CMMetadataDataTypeRegistryGetDataTypeDescription(type)
        let parents = CMMetadataDataTypeRegistryGetConformingDataTypes(type)
        #expect(CMMetadataDataTypeRegistryRegisterDataType(type, description: description, conformingDataTypes: parents) == noErr)
        #expect(CMMetadataDataTypeRegistryRegisterDataType(type, description: "changed", conformingDataTypes: parents)
            == kCMMetadataDataTypeRegistryError_DataTypeAlreadyRegistered)
        var code: CFTypeRef?
        try #require(CMMetadataCreateKeyFromIdentifier(allocator: nil, identifier: "udta/titl", keyOut: &code) == noErr)
        #expect((code as? NSNumber)?.uint32Value == 0x7469746c)
    }
}

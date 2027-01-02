import CoreMedia
import Foundation
import Testing

@Suite struct PacketQueueMediaPathTests {
    private func fixedPacketFormat(bytes: UInt32) throws -> CMFormatDescription {
        let stream = AudioStreamBasicDescription(mSampleRate: 48000, mFormatID: kAudioFormatMPEG4AAC,
            mFormatFlags: 0, mBytesPerPacket: bytes, mFramesPerPacket: 1024, mBytesPerFrame: 0,
            mChannelsPerFrame: 2, mBitsPerChannel: 0, mReserved: 0)
        return try CMFormatDescription(audioStreamBasicDescription: stream, layoutSize: 0, layout: nil, magicCookie: nil)
    }

    @Test func constantSizedEncodedPacketsDoNotNeedAPacketTable() throws {
        let format = try fixedPacketFormat(bytes: 12)
        let bytes = try CMBlockBuffer(length: 36, flags: .assureMemoryNow)
        let sample = try CMSampleBuffer(dataBuffer: bytes, formatDescription: format,
                                        numSamples: 3, presentationTimeStamp: .zero, packetDescriptions: [])
        #expect(sample.duration == CMTime(value: 3072, timescale: 48000))
        #expect(try sample.audioStreamPacketDescriptions().isEmpty)
        let count = try sample.withUnsafeAudioStreamPacketDescriptions { $0.count }
        #expect(count == 0)
        var size = -1
        #expect(CMSampleBufferGetAudioStreamPacketDescriptions(sample, allocatedSize: 0,
            packetDescriptionsOut: nil, packetDescriptionsSizeNeededOut: &size) == noErr)
        #expect(size == 0)
        var pointer: UnsafePointer<AudioStreamPacketDescription>?
        size = -1
        #expect(CMSampleBufferGetAudioStreamPacketDescriptionsPtr(sample,
            packetDescriptionsPointerOut: &pointer, sizeOut: &size) == noErr)
        #expect(pointer == nil && size == 0)
        let variable = try fixedPacketFormat(bytes: 0)
        #expect(throws: (any Error).self) {
            try CMSampleBuffer(dataBuffer: bytes, formatDescription: variable,
                               numSamples: 3, presentationTimeStamp: .zero, packetDescriptions: [])
        }
    }

    @Test func bufferSequenceRetainsItsOrderAcrossQueueReset() throws {
        let format = try fixedPacketFormat(bytes: 8)
        func packet(_ time: Int64) throws -> CMSampleBuffer {
            let bytes = try CMBlockBuffer(length: 8, flags: .assureMemoryNow)
            return try CMSampleBuffer(dataBuffer: bytes, formatDescription: format, numSamples: 1,
                                      presentationTimeStamp: CMTime(value: time, timescale: 48000), packetDescriptions: [])
        }
        var result: CMBufferQueue?
        let status = CMBufferQueueCreate(allocator: nil, capacity: 3,
            callbacks: CMBufferQueueGetCallbacksForSampleBuffersSortedByOutputPTS(), queueOut: &result)
        try #require(status == noErr)
        let queue = try #require(result)
        let first = try packet(0)
        let second = try packet(1024)
        try queue.enqueue(second)
        try queue.enqueue(first)
        let snapshot = queue.buffers
        try queue.reset()
        #expect(Array(queue.buffers).isEmpty)
        var iterator = snapshot.makeIterator()
        #expect(iterator.next() === first)
        #expect(iterator.next() === second)
        #expect(iterator.next() == nil)
    }

    @Test func emptyBlockReportsZeroLengthsAndNoAccessibleAddress() throws {
        var created: CMBlockBuffer?
        let status = CMBlockBufferCreateEmpty(allocator: nil, capacity: 1, flags: 0, blockBufferOut: &created)
        try #require(status == noErr)
        let block = try #require(created)
        var length = -1
        var total = -1
        var pointer: UnsafeMutablePointer<CChar>?
        let read = CMBlockBufferGetDataPointer(block, atOffset: 0, lengthAtOffsetOut: &length,
                                               totalLengthOut: &total, dataPointerOut: &pointer)
        #expect(read == kCMBlockBufferEmptyBBufErr && pointer == nil)
        #expect(length == 0 && total == 0)
    }
}

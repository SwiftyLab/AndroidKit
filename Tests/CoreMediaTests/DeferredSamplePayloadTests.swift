#if canImport(Glibc)
import Glibc
#elseif canImport(Android)
import Android
#endif
@testable import CoreMedia
import Foundation
import Testing

@Suite struct DeferredSamplePayloadTests {
    @Test func packetCallbackOwnsContiguousBytesUntilTheLastReferenceIsReleased() throws {
        let allocation = try #require(malloc(6))
        Data([99, 1, 2, 3, 4, 98]).copyBytes(to: allocation.assumingMemoryBound(to: UInt8.self), count: 6)
        var storage: CMBlockBuffer?
        let created = CMBlockBufferCreateWithMemoryBlock(allocator: nil, memoryBlock: allocation, blockLength: 6,
            blockAllocator: nil, customBlockSource: nil, offsetToData: 1, dataLength: 4, flags: 0, blockBufferOut: &storage)
        try #require(created == noErr)
        let block = try #require(storage)
        let bytes = try block[1..<3].withContiguousStorage { Data($0) }
        #expect(bytes == Data([2, 3]))
        let stream = AudioStreamBasicDescription(mSampleRate: 48000, mFormatID: kAudioFormatMPEG4AAC, mFormatFlags: 0,
            mBytesPerPacket: 0, mFramesPerPacket: 1024, mBytesPerFrame: 0, mChannelsPerFrame: 2, mBitsPerChannel: 0, mReserved: 0)
        let format = try CMFormatDescription(audioStreamBasicDescription: stream, layoutSize: 0, layout: nil, magicCookie: nil)
        var packet = AudioStreamPacketDescription(mStartOffset: 0, mVariableFramesInPacket: 0, mDataByteSize: 4)
        var sample: CMSampleBuffer?
        var calls = 0
        let status = CMAudioSampleBufferCreateWithPacketDescriptions(allocator: nil, dataBuffer: block, dataReady: false,
            makeDataReadyCallback: { buffer, _ in
                calls += 1
                return CMSampleBufferGetDataBuffer(buffer) === block ? noErr : -1
            }, refcon: nil, formatDescription: format, sampleCount: 1, presentationTimeStamp: .zero,
            packetDescriptions: &packet, sampleBufferOut: &sample)
        try #require(status == noErr)
        let ready = try #require(sample)
        #expect(!CMSampleBufferDataIsReady(ready))
        #expect(CMSampleBufferMakeDataReady(ready) == noErr)
        #expect(CMSampleBufferMakeDataReady(ready) == noErr)
        #expect(calls == 1 && CMSampleBufferDataIsReady(ready))
        #expect(try block.dataBytes() == Data([1, 2, 3, 4]))
    }

    @Test func readySamplesCannotReferToMissingNonemptyPayloads() {
        var result: CMSampleBuffer?
        let sizes = [0, 1]
        let status = CMSampleBufferCreate(allocator: nil, dataBuffer: nil, dataReady: true, makeDataReadyCallback: nil,
            refcon: nil, formatDescription: nil, sampleCount: 2, sampleTimingEntryCount: 0, sampleTimingArray: nil,
            sampleSizeEntryCount: sizes.count, sampleSizeArray: sizes, sampleBufferOut: &result)
        #expect(status == kCMSampleBufferError_RequiredParameterMissing)
        #expect(result == nil)
    }

    @Test func scheduledChildTimersFollowTheirParentRate() throws {
        let source = try CMTimebase(sourceClock: .hostTimeClock)
        let previous = try CMTimebase(sourceTimebase: source)
        let child = try CMTimebase(sourceTimebase: source)
        try previous.setRate(1)
        try child.setRate(1)
        let timer = Timer(timeInterval: 60, repeats: false) { _ in }
        defer { timer.invalidate() }
        try child.addTimer(timer, on: .current)
        defer { try? child.removeTimer(timer) }
        try child.setTimerNextFireTime(timer, fireTime: CMTime(value: 60, timescale: 1))
        let suspended = timer.fireDate
        try source.setRate(1)
        #expect(timer.fireDate < suspended)
        let playing = timer.fireDate
        try source.setRate(2)
        #expect(timer.fireDate < playing)
        try source.setRate(0)
        #expect(timer.fireDate == suspended)
    }

    @Test func metadataKeepsLanguageAndBaseTypeThroughSerialization() throws {
        let id = "mdta/example.marker"
        let keys = [[kCMMetadataFormatDescriptionMetadataSpecificationKey_Identifier: id,
                     kCMMetadataFormatDescriptionMetadataSpecificationKey_DataType: kCMMetadataDataType_QuickTimeMetadataUUID,
                     kCMMetadataFormatDescriptionMetadataSpecificationKey_ExtendedLanguageTag: "fr-CA"]] as CFArray
        var output: CMMetadataFormatDescription?
        let status = CMMetadataFormatDescriptionCreateWithMetadataSpecifications(allocator: nil, metadataType: kCMMetadataFormatType_Boxed,
            metadataSpecifications: keys, formatDescriptionOut: &output)
        try #require(status == noErr)
        let desc = try #require(output)
        let key = try #require(desc.keyWithLocalID(1))
        #expect(key[kCMMetadataFormatDescriptionKey_LanguageTag] as? String == "fr-CA")
        var serialized: CMBlockBuffer?
        let write = CMMetadataFormatDescriptionCopyAsBigEndianMetadataDescriptionBlockBuffer(allocator: nil,
            metadataFormatDescription: desc, flavor: CMMetadataDescriptionFlavor("QuickTimeMovie"), blockBufferOut: &serialized)
        try #require(write == noErr)
        let bytes = try #require(serialized).dataBytes()
        #expect(bytes.range(of: Data("fr-CA".utf8)) != nil)
    }
}

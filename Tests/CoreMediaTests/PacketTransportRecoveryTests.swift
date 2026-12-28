import CoreMedia
import Foundation
import Testing

@Suite struct PacketTransportRecoveryTests {
    @Test func retimingRejectsIncompleteTablesAndLeavesTheInputUntouched() throws {
        func timing(_ tick: Int64) -> CMSampleTimingInfo {
            CMSampleTimingInfo(duration: CMTime(value: 1, timescale: 25),
                               presentationTimeStamp: CMTime(value: tick, timescale: 25),
                               decodeTimeStamp: .invalid)
        }
        let initial = [timing(1), timing(2), timing(3)]
        let short = [timing(11), timing(12)]
        #expect(throws: (any Error).self) {
            try CMSampleBuffer(dataBuffer: nil, formatDescription: nil, numSamples: 3, sampleTimings: short, sampleSizes: [])
        }
        let samples = try CMSampleBuffer(dataBuffer: nil, formatDescription: nil, numSamples: 3, sampleTimings: initial, sampleSizes: [])
        #expect(throws: (any Error).self) { try CMSampleBuffer(copying: samples, withNewTiming: short) }
        let copy = try CMSampleBuffer(copying: samples, withNewTiming: short + [timing(13)])
        for i in 0..<3 {
            let before = try samples.sampleTimingInfo(at: i)
            let after = try copy.sampleTimingInfo(at: i)
            #expect(after.presentationTimeStamp - before.presentationTimeStamp == CMTime(value: 10, timescale: 25))
            #expect(after.duration == before.duration)
        }
    }

    @Test func zeroPaddingTerminatesSoundExtensionsButAnAtomWithNoSizeIsInvalid() throws {
        let stream = AudioStreamBasicDescription(mSampleRate: 44100, mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked, mBytesPerPacket: 4,
            mFramesPerPacket: 1, mBytesPerFrame: 4, mChannelsPerFrame: 2, mBitsPerChannel: 16, mReserved: 0)
        let format = try CMFormatDescription(audioStreamBasicDescription: stream, layoutSize: 0, layout: nil, magicCookie: nil)
        var block: CMBlockBuffer?
        try #require(CMAudioFormatDescriptionCopyAsBigEndianSoundDescriptionBlockBuffer(allocator: nil,
            audioFormatDescription: format, flavor: nil, blockBufferOut: &block) == noErr)
        let original = try #require(block)
        var bytes = Array(try original.dataBytes())
        bytes.append(contentsOf: [UInt8](repeating: 0, count: 8))
        let count = UInt32(bytes.count).bigEndian
        bytes.replaceSubrange(0..<4, with: withUnsafeBytes(of: count) { Array($0) })
        func parse(_ input: [UInt8]) -> CMFormatDescription? {
            var output: CMFormatDescription?
            let status = input.withUnsafeBufferPointer {
                CMAudioFormatDescriptionCreateFromBigEndianSoundDescriptionData(allocator: nil,
                    bigEndianSoundDescriptionData: $0.baseAddress!, size: $0.count, flavor: nil, formatDescriptionOut: &output)
            }
            return status == noErr ? output : nil
        }
        let decoded = try #require(parse(bytes))
        #expect(CMAudioFormatDescriptionGetStreamBasicDescription(decoded)?.pointee.mChannelsPerFrame == 2)
        bytes[bytes.count - 1] = 1
        #expect(parse(bytes) == nil)
    }

    @Test func aHostTimebaseMayDriftFromTheAudioClockButAnAliasOfTheOutputCannot() throws {
        var created: CMClock?
        try #require(CMAudioClockCreate(allocator: nil, clockOut: &created) == noErr)
        let output = try #require(created)
        let same = CMClock(referencing: output)
        let host = CMClock.hostTimeClock
        let timeline = try CMTimebase(sourceClock: host)
        #expect(!CMClockMightDrift(output, otherClock: same))
        #expect(CMClockMightDrift(host, otherClock: output))
        #expect(timeline.mightDrift(relativeTo: output))
        #expect(!timeline.mightDrift(relativeTo: host))
    }
}

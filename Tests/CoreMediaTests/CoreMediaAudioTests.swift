import Testing
import Foundation
import CoreMedia

// Core Audio's types and CoreMedia's audio format descriptions and audio sample buffers.

private func pcm16(rate: Double = 8000, channels: UInt32 = 2, nonInterleaved: Bool = false) -> AudioStreamBasicDescription {
    let bytes: UInt32 = nonInterleaved ? 2 : 2 * channels
    var flags = kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked
    if nonInterleaved { flags |= kAudioFormatFlagIsNonInterleaved }
    return AudioStreamBasicDescription(mSampleRate: rate, mFormatID: kAudioFormatLinearPCM, mFormatFlags: flags, mBytesPerPacket: bytes,
                                       mFramesPerPacket: 1, mBytesPerFrame: bytes, mChannelsPerFrame: channels, mBitsPerChannel: 16,
                                       mReserved: 0)
}

@Suite struct CoreAudioTypesTests {
    @Test func constants() {
        #expect(kAudioFormatLinearPCM == 0x6C70636D)
        #expect(kAudioFormatMPEG4AAC == 0x61616320)
        #expect(kAudioFormatFlagIsFloat == 1 && kAudioFormatFlagIsNonInterleaved == 32)
        #expect(AudioChannelLayoutTag_GetNumberOfChannels(kAudioChannelLayoutTag_Stereo) == 2)
        #expect(AudioChannelLayoutTag_GetNumberOfChannels(kAudioChannelLayoutTag_MPEG_5_1_A) == 6)
    }

    @Test func bufferListAllocation() {
        let list = AudioBufferList.allocate(maximumBuffers: 3)
        defer { free(list.unsafeMutablePointer) }
        #expect(list.count == 3)
        list[2] = AudioBuffer(mNumberChannels: 1, mDataByteSize: 16, mData: nil)
        #expect(list[2].mDataByteSize == 16)
        #expect(AudioBufferList.sizeInBytes(maximumBuffers: 3) >= MemoryLayout<AudioBufferList>.size + 2 * MemoryLayout<AudioBuffer>.stride)
    }
}

@Suite struct CMAudioFormatDescriptionTests {
    @Test func createAndRead() throws {
        var asbd = pcm16()
        var description: CMAudioFormatDescription?
        let cookie: [UInt8] = [1, 2, 3]
        #expect(CMAudioFormatDescriptionCreate(allocator: nil, asbd: &asbd, layoutSize: 0, layout: nil, magicCookieSize: 3,
                                               magicCookie: cookie, extensions: nil, formatDescriptionOut: &description) == noErr)
        let made = try #require(description)
        #expect(CMFormatDescriptionGetMediaType(made) == kCMMediaType_Audio)
        #expect(CMAudioFormatDescriptionGetStreamBasicDescription(made)?.pointee == asbd)
        var size = 0
        let bytes = CMAudioFormatDescriptionGetMagicCookie(made, sizeOut: &size)
        #expect(size == 3 && bytes?.load(fromByteOffset: 2, as: UInt8.self) == 3)
        #expect(made.magicCookie == Data(cookie))
        #expect(CMAudioFormatDescriptionGetMostCompatibleFormat(made)?.pointee.mASBD == asbd)
    }

    @Test func equality() throws {
        let a = try CMFormatDescription(audioStreamBasicDescription: pcm16(), layoutSize: 0, layout: nil, magicCookie: nil)
        let b = try CMFormatDescription(audioStreamBasicDescription: pcm16(), layoutSize: 0, layout: nil, magicCookie: nil)
        let c = try CMFormatDescription(audioStreamBasicDescription: pcm16(rate: 16000), layoutSize: 0, layout: nil, magicCookie: nil)
        #expect(CMAudioFormatDescriptionEqual(a, otherFormatDescription: b, equalityMask: kCMAudioFormatDescriptionMask_All, equalityMaskOut: nil))
        #expect(!CMAudioFormatDescriptionEqual(a, otherFormatDescription: c, equalityMask: kCMAudioFormatDescriptionMask_All, equalityMaskOut: nil))
    }

    @Test func rejectsMissingFormat() {
        #expect(throws: (any Error).self) {
            try CMFormatDescription(audioStreamBasicDescription: AudioStreamBasicDescription(), layoutSize: 0, layout: nil, magicCookie: nil)
        }
    }
}

@Suite struct CMAudioSampleBufferTests {
    /// 4 interleaved stereo frames: (1, -1), (2, -2), ...
    private func stereo() throws -> CMSampleBuffer {
        let format = try CMFormatDescription(audioStreamBasicDescription: pcm16(), layoutSize: 0, layout: nil, magicCookie: nil)
        let samples: [Int16] = [1, -1, 2, -2, 3, -3, 4, -4]
        let block = try CMBlockBuffer(length: 16, flags: .assureMemoryNow)
        try samples.withUnsafeBytes { try block.replaceDataBytes(with: $0) }
        return try CMSampleBuffer(dataBuffer: block, formatDescription: format, numSamples: 4, presentationTimeStamp: .zero,
                                  packetDescriptions: [])
    }

    @Test func pcmTimingAndCopy() throws {
        let buffer = try stereo()
        #expect(buffer.numSamples == 4)
        #expect(buffer.duration == CMTime(value: 4, timescale: 8000))
        let list = AudioBufferList.allocate(maximumBuffers: 1)
        defer { free(list.unsafeMutablePointer) }
        var storage = [Int16](repeating: 0, count: 4)
        try storage.withUnsafeMutableBytes { raw in
            list[0] = AudioBuffer(mNumberChannels: 2, mDataByteSize: UInt32(raw.count), mData: raw.baseAddress)
            #expect(CMSampleBufferCopyPCMDataIntoAudioBufferList(buffer, at: 1, frameCount: 2, into: list.unsafeMutablePointer) == noErr)
            #expect(list[0].mDataByteSize == 8)
            _ = try #require(raw.baseAddress)
        }
        #expect(storage == [2, -2, 3, -3])
    }

    @Test func audioBufferListShowsTheData() throws {
        let buffer = try stereo()
        let first: Int16 = try buffer.withAudioBufferList { list, _ in
            #expect(list.count == 1)
            #expect(list[0].mDataByteSize == 16)
            return list[0].mData!.load(fromByteOffset: 2, as: Int16.self)
        }
        #expect(first == -1)
    }

    @Test func packetDescriptions() throws {
        let aac = AudioStreamBasicDescription(mSampleRate: 44100, mFormatID: kAudioFormatMPEG4AAC, mFormatFlags: 0, mBytesPerPacket: 0,
                                              mFramesPerPacket: 1024, mBytesPerFrame: 0, mChannelsPerFrame: 2, mBitsPerChannel: 0,
                                              mReserved: 0)
        let format = try CMFormatDescription(audioStreamBasicDescription: aac, layoutSize: 0, layout: nil, magicCookie: nil)
        let packets = [AudioStreamPacketDescription(mStartOffset: 0, mVariableFramesInPacket: 0, mDataByteSize: 10),
                       AudioStreamPacketDescription(mStartOffset: 10, mVariableFramesInPacket: 0, mDataByteSize: 6)]
        let block = try CMBlockBuffer(length: 16, flags: .assureMemoryNow)
        let buffer = try CMSampleBuffer(dataBuffer: block, formatDescription: format, numSamples: 2, presentationTimeStamp: .zero,
                                        packetDescriptions: packets)
        #expect(try buffer.audioStreamPacketDescriptions().map(\.mDataByteSize) == [10, 6])
        #expect(buffer.duration == CMTime(value: 2048, timescale: 44100))
        var size = 0
        #expect(CMSampleBufferGetAudioStreamPacketDescriptions(buffer, allocatedSize: 0, packetDescriptionsOut: nil,
                                                               packetDescriptionsSizeNeededOut: &size) == noErr)
        #expect(size == 2 * MemoryLayout<AudioStreamPacketDescription>.stride)
    }
}

@Suite struct CMSamplePropertiesTests {
    @Test func attachments() {
        var attachments = CMSampleBuffer.SampleAttachments()
        #expect(!attachments.isNotSync && attachments.dependsOnOthers == nil)
        attachments.isNotSync = true
        attachments.dependsOnOthers = false
        attachments.hevcTemporalInfo = .init(temporalLayerID: 2, profileSpace: 0, tierFlag: 1, profileIndex: 1,
                                             profileCompatibilityFlags: Data([1]), constraintIndicatorFlags: nil, levelIndex: 93)
        #expect(attachments.dictionaryRepresentation[kCMSampleAttachmentKey_NotSync] as? Bool == true)
        #expect(attachments.dependsOnOthers == false)
        #expect(attachments.hevcTemporalInfo?.levelIndex == 93)
        attachments.isNotSync = false
        #expect(attachments[rawAttachment: kCMSampleAttachmentKey_NotSync] == nil)
        let same = CMSampleBuffer.SampleAttachments(attachments.dictionaryRepresentation)
        #expect(same == attachments)
        #expect(same != CMSampleBuffer.SampleAttachments())
    }

    @Test func collections() {
        let timing = CMSampleBuffer.TimingPerSample.sequential(presentationTimeOfFirstSample: CMTime(value: 10, timescale: 30),
                                                                uniformDuration: CMTime(value: 1, timescale: 30))
        var samples = CMSampleBuffer.SamplePropertiesCollection(sampleCount: 3, sizes: .uniform(100), timings: timing)
        #expect(samples.count == 3)
        #expect(samples[2].size == 100)
        #expect(samples[2].timing.presentationTimeStamp == CMTime(value: 12, timescale: 30))
        #expect(!samples[2].timing.decodeTimeStamp.isValid)
        var sync = CMSampleBuffer.SampleAttachments()
        sync.isNotSync = true
        samples[1] = CMSampleBuffer.SampleProperties(size: 50, timing: samples[1].timing, attachments: sync)
        #expect(samples.sizes == .distinct([100, 50, 100]))
        #expect(samples[1].attachments.isNotSync && !samples[0].attachments.isNotSync)
        let rebuilt = CMSampleBuffer.SamplePropertiesCollection(Array(samples))
        #expect(rebuilt == samples)
        let literal: CMSampleBuffer.SizePerSample = [1, 2]
        #expect(literal == .distinct([1, 2]))
        #expect(CMSampleBuffer.SamplePropertiesCollection().isEmpty)
    }
}

import CoreMedia
import Foundation
import Testing

@Suite struct AudioFormatBridgeJourneyTests {
    private let aac = AudioStreamBasicDescription(mSampleRate: 48000, mFormatID: kAudioFormatMPEG4AAC, mFormatFlags: 0,
        mBytesPerPacket: 0, mFramesPerPacket: 1024, mBytesPerFrame: 0, mChannelsPerFrame: 2, mBitsPerChannel: 0, mReserved: 0)

    @Test func cookieAndFormatListDescribeTheSameCompressedTrack() throws {
        let cookie = Data([0x11, 0x90])
        let format = try CMFormatDescription(audioStreamBasicDescription: aac, layoutSize: 0, layout: nil, magicCookie: cookie)
        let plain = try CMFormatDescription(audioStreamBasicDescription: aac, layoutSize: 0, layout: nil, magicCookie: nil)
        let saved = format.withMagicCookie { $0.map { Data($0) } }
        #expect(saved == cookie)
        #expect(plain.withMagicCookie { $0 == nil })
        let mask = CMFormatDescription.EqualityMask(rawValue: CMFormatDescription.EqualityMask.all.rawValue)
        let compared = format.equalTo(plain, equalityMask: mask)
        #expect(!compared.0 && compared.equalityMask != mask)
        #expect(format.equalTo(format, equalityMask: mask).0)
        var size = 0
        let list = try #require(CMAudioFormatDescriptionGetFormatList(format, sizeOut: &size))
        #expect(size == MemoryLayout<AudioFormatListItem>.stride)
        #expect(list.pointee.mASBD == aac)
        #expect(format.audioFormatList == [list.pointee])
        #expect(format.richestDecodableFormat == CMAudioFormatDescriptionGetRichestDecodableFormat(format)?.pointee)
        #expect(format.mostCompatibleFormat == format.richestDecodableFormat && format.mostCompatibleFormat != AudioFormatListItem())
    }

    @Test func eagerAndDeferredPacketBuffersHaveMatchingTiming() throws {
        let format = try CMFormatDescription(audioStreamBasicDescription: aac, layoutSize: 0, layout: nil, magicCookie: nil)
        var first = AudioStreamPacketDescription()
        first.mDataByteSize = 3
        let second = AudioStreamPacketDescription(mStartOffset: 3, mVariableFramesInPacket: 512, mDataByteSize: 2)
        let packets = [first, second]
        let block = try CMBlockBuffer(length: 5, flags: .assureMemoryNow)
        try Data([4, 5, 6, 7, 8]).withUnsafeBytes { try block.replaceDataBytes(with: $0) }
        var ready: CMSampleBuffer?, deferred: CMSampleBuffer?, callback: CMSampleBuffer?
        let eager = CMAudioSampleBufferCreateReadyWithPacketDescriptions(allocator: nil, dataBuffer: block, formatDescription: format,
            sampleCount: 2, presentationTimeStamp: .zero, packetDescriptions: packets, sampleBufferOut: &ready)
        let lazy = CMAudioSampleBufferCreateWithPacketDescriptionsAndMakeDataReadyHandler(nil, block, false, format, 2, .zero,
            packets, &deferred) { _ in noErr }
        let standard = CMAudioSampleBufferCreateWithPacketDescriptions(allocator: nil, dataBuffer: block, dataReady: true,
            makeDataReadyCallback: nil, refcon: nil, formatDescription: format, sampleCount: 2, presentationTimeStamp: .zero,
            packetDescriptions: packets, sampleBufferOut: &callback)
        try #require(eager == noErr && lazy == noErr && standard == noErr)
        let swift = try CMSampleBuffer(dataBuffer: block, dataReady: false, formatDescription: format, numSamples: 2,
            presentationTimeStamp: .zero, packetDescriptions: packets) { _ in noErr }
        for candidate in [ready, deferred, callback, swift] {
            let sample = try #require(candidate)
            try sample.makeDataReady()
            #expect(sample.dataReadiness == .ready)
            #expect(sample.duration == CMTime(value: 1536, timescale: 48000))
            let offsets = try sample.withUnsafeAudioStreamPacketDescriptions { $0.map(\.mStartOffset) }
            #expect(offsets == [0, 3])
            #expect(try sample.audioStreamPacketDescriptions().map(\.mDataByteSize) == [3, 2])
        }
    }

    @Test func pcmCopyRetainsTheOutputListWhenTheSourceStorageChanges() throws {
        let asbd = AudioStreamBasicDescription(mSampleRate: 8000, mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked, mBytesPerPacket: 2, mFramesPerPacket: 1,
            mBytesPerFrame: 2, mChannelsPerFrame: 1, mBitsPerChannel: 16, mReserved: 0)
        let format = try CMFormatDescription(audioStreamBasicDescription: asbd, layoutSize: 0, layout: nil, magicCookie: nil)
        let sample = try CMSampleBuffer(dataBuffer: nil, dataReady: false, formatDescription: format,
            numSamples: 2, presentationTimeStamp: .zero, packetDescriptions: []) { _ in noErr }
        var input: [UInt8] = [4, 0, 9, 0]
        try input.withUnsafeMutableBytes { raw in
            var list = AudioBufferList(mNumberBuffers: 1, mBuffers: AudioBuffer(mNumberChannels: 1,
                mDataByteSize: UInt32(raw.count), mData: raw.baseAddress))
            let result = CMSampleBufferSetDataBufferFromAudioBufferList(sample, blockBufferAllocator: nil,
                blockBufferMemoryAllocator: nil, flags: 0, bufferList: &list)
            try #require(result == noErr)
        }
        input[0] = 1
        try sample.makeDataReady()
        var needed = 0, output = AudioBufferList()
        var retained: CMBlockBuffer?
        let query = CMSampleBufferGetAudioBufferListWithRetainedBlockBuffer(sample, bufferListSizeNeededOut: &needed,
            bufferListOut: nil, bufferListSize: 0, blockBufferAllocator: nil, blockBufferMemoryAllocator: nil, flags: 0, blockBufferOut: nil)
        try #require(query == noErr && needed == AudioBufferList.sizeInBytes(maximumBuffers: 1))
        let result = CMSampleBufferGetAudioBufferListWithRetainedBlockBuffer(sample, bufferListSizeNeededOut: nil,
            bufferListOut: &output, bufferListSize: needed, blockBufferAllocator: nil, blockBufferMemoryAllocator: nil,
            flags: 0, blockBufferOut: &retained)
        try #require(result == noErr && output.mNumberBuffers == 1)
        let storage = try #require(retained)
        #expect(try storage.dataBytes() == Data([4, 0, 9, 0]))
        try withUnsafeMutablePointer(to: &output) { p in
            let list = try #require(UnsafeMutableAudioBufferListPointer(Optional(p)))
            #expect(list[0].mDataByteSize == 4 && list[0].mNumberChannels == 1)
            list.count = 0
            #expect(list.isEmpty)
            list.count = 1
            list[0] = AudioBuffer()
            #expect(list[0].mData == nil)
        }
    }

    @Test func heightChannelsAliasFrontAndMiddleSurroundPositions() {
        let base: [AudioChannelBitmap] = [.bit_Left, .bit_Right, .bit_Center, .bit_LFEScreen, .bit_LeftSurround,
            .bit_RightSurround, .bit_LeftCenter, .bit_RightCenter, .bit_CenterSurround, .bit_LeftSurroundDirect,
            .bit_RightSurroundDirect, .bit_TopCenterSurround, .bit_VerticalHeightLeft, .bit_VerticalHeightCenter,
            .bit_VerticalHeightRight, .bit_TopBackLeft, .bit_TopBackCenter, .bit_TopBackRight]
        for (index, channel) in base.enumerated() { #expect(channel.rawValue == UInt32(1) << index) }
        let front: AudioChannelBitmap = [.bit_LeftTopFront, .bit_CenterTopFront, .bit_RightTopFront]
        let middle: AudioChannelBitmap = [.bit_LeftTopMiddle, .bit_CenterTopMiddle, .bit_RightTopMiddle]
        let rear: AudioChannelBitmap = [.bit_LeftTopRear, .bit_CenterTopRear, .bit_RightTopRear]
        #expect(front == [.bit_VerticalHeightLeft, .bit_VerticalHeightCenter, .bit_VerticalHeightRight])
        #expect(middle.contains(.bit_TopCenterSurround))
        #expect(front.union(middle).union(rear).rawValue.nonzeroBitCount == 9)
        let speaker = AudioChannelDescription(mChannelLabel: kAudioChannelLabel_UseCoordinates,
            mChannelFlags: [.sphericalCoordinates, .meters], mCoordinates: (30, 15, 2))
        #expect(!speaker.mChannelFlags.contains(.rectangularCoordinates))
        #expect(AudioChannelCoordinateIndex.coordinates_Azimuth == .coordinates_LeftRight)
        #expect(AudioChannelCoordinateIndex.coordinates_Elevation == .coordinates_BackFront)
        #expect(AudioChannelCoordinateIndex.coordinates_Distance == .coordinates_DownUp)
    }

    @Test func timestampAndDecoderPropertiesCarryExplicitValidity() {
        var stamp = AudioTimeStamp()
        #expect(stamp.mFlags.isEmpty && stamp.mSMPTETime.mFlags.isEmpty)
        stamp.mSMPTETime.mFlags = [.valid, .running]
        stamp.mFlags = [.sampleHostTimeValid, .rateScalarValid, .wordClockTimeValid, .smpteTimeValid]
        #expect(stamp.mFlags.contains([.sampleTimeValid, .hostTimeValid]) && stamp.mFlags.rawValue == 31)
        #expect(stamp.mSMPTETime.mFlags.rawValue == 3)
        let dependency = AudioStreamPacketDependencyDescription(mIsIndependentlyDecodable: 1, mPreRollCount: 0, mFlags: 0, mReserved: 0)
        #expect(dependency.mIsIndependentlyDecodable != AudioStreamPacketDependencyDescription().mIsIndependentlyDecodable)
        let codec = AudioClassDescription(mType: 1, mSubType: aac.mFormatID, mManufacturer: 2)
        #expect(codec != AudioClassDescription() && codec.mSubType == kAudioFormatMPEG4AAC)
        let limits = AudioValueRange(mMinimum: 44100, mMaximum: 96000)
        #expect((limits.mMinimum...limits.mMaximum).contains(aac.mSampleRate))
        var source = aac.mSampleRate, output = AudioValueRange()
        withUnsafeMutableBytes(of: &source) { input in
            withUnsafeMutableBytes(of: &output) { destination in
                let conversion = AudioValueTranslation(mInputData: input.baseAddress!, mInputDataSize: UInt32(input.count),
                    mOutputData: destination.baseAddress!, mOutputDataSize: UInt32(destination.count))
                #expect(conversion.mInputDataSize == MemoryLayout<Double>.size && conversion.mOutputDataSize == MemoryLayout<AudioValueRange>.size)
                let rate = conversion.mInputData.load(as: Double.self)
                conversion.mOutputData.storeBytes(of: AudioValueRange(mMinimum: rate, mMaximum: rate), as: AudioValueRange.self)
            }
        }
        #expect(output.mMinimum == aac.mSampleRate && output.mMaximum == output.mMinimum)
    }
}

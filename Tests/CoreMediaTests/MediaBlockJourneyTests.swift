import CoreMedia
import Dispatch
import Foundation
import Testing

@Suite struct MediaBlockJourneyTests {
    @Test func segmentedPacketIsEditableByRegionAndFreezesWithoutFlattening() throws {
        var packet = CMMutableDataBlockBuffer(subBlockCapacity: 3)
        let initiallyEmpty = packet.isEmpty
        #expect(initiallyEmpty)
        packet.extend(by: 2)
        packet.replaceAll(repeating: 0xA0)
        var body = CMMutableDataBlockBuffer(count: 5)
        body.replaceAll(with: Data([0, 1, 2, 3, 4]))
        packet.append(referenceOf: consume body, range: 1..<4, optimizeDepth: false)
        packet += CMMutableDataBlockBuffer(count: 2)
        packet.replaceSubrange(5..<7, repeating: 9)
        let indices = packet.indices
        let contiguous = packet.isContiguous
        let bodyIsContiguous = packet.isRangeContiguous(2..<5)
        #expect(indices == 0..<7 && !contiguous && bodyIsContiguous)
        let whole = packet.withContiguousStorageIfAvailable { $0.count }
        let middle = packet.withContiguousStorageIfAvailable(in: 2..<5) { Array($0) }
        #expect(whole == nil && middle == [1, 2, 3])
        let length = packet.withContiguousMutableStorageIfAvailable(in: 2..<5) { storage in
            storage[1] = 0xFF
            return storage.count
        }
        #expect(length == 3)
        let edited = packet[3]
        #expect(edited == 0xFF)
        let starts = packet.withUnsafeMutableBlockRegions { regions in
            for var region in regions {
                let last = region.index(before: region.endIndex)
                #expect(region.regions.count == 1)
                #expect(region.index(after: last) == region.endIndex)
                #expect(region.withUnsafeBytes { $0.count } == region.count)
                region[last] = region[last] &+ 1
                region.withUnsafeMutableBytes { $0[0] = UInt8(region.startIndex) }
            }
            return regions.map(\.startIndex)
        }
        #expect(starts == [0, 2, 5])
        let all = packet.withUnsafeBlockRegions { $0.flatMap { Array($0) } }
        #expect(all == [0, 0xA1, 2, 0xFF, 4, 5, 10])
        var copied = [UInt8](repeating: 0, count: 4)
        copied.withUnsafeMutableBytes { packet.copyBytes(to: $0, from: 1..<5) }
        #expect(copied == [0xA1, 2, 0xFF, 4])

        let frozen = CMReadOnlyDataBlockBuffer(consume packet)
        #expect(!frozen.isContiguous && !frozen.isEmpty)
        #expect(frozen.indices == 0..<7 && frozen.index(before: frozen.endIndex) == 6)
        let sliced = frozen[1..<6]
        #expect(sliced.regions.map(\.startIndex) == [1, 2, 5])
        for region in sliced.regions {
            #expect(region.regions.count == 1)
            let bytes = region.withContiguousStorageIfAvailable { Array($0) }
            #expect(bytes == Array(region))
            #expect(region[region.index(before: region.endIndex)] == bytes?.last)
        }
        let segment = sliced[2..<5]
        let typed = segment.withContiguousStorageIfAvailable { (p: UnsafeBufferPointer<UInt8>) in Array(p) }
        let raw = segment.withContiguousStorageIfAvailable { (p: UnsafeRawBufferPointer) in Array(p) }
        #expect(typed == [2, 0xFF, 4] && typed == raw)
        let contiguousCopy = try sliced.withUnsafeBlockBuffer { try $0.makeContiguous().dataBytes() }
        #expect(contiguousCopy == Data(copied + [5]))
    }

    @Test func dispatchDataAndOwnedRegionsAppendToASlice() throws {
        let payload = Data([0, 1, 2, 3]).withUnsafeBytes { DispatchData(bytes: $0) }
        let header = CMReadOnlyDataBlockBuffer(payload)
        var output = header[1..<3]
        output += CMReadOnlyDataBlockBuffer(subBlockCapacity: 1)
        var middle = CMMutableDataBlockBuffer(count: 2)
        Data([3, 4]).withUnsafeBytes { middle.replaceAll(with: $0) }
        output += consume middle
        var last = CMMutableDataBlockBuffer(unsafeBlockBuffer: try CMBlockBuffer(length: 2, flags: .assureMemoryNow))
        Data([5, 6]).withUnsafeBytes { last.replaceSubrange(0..<2, with: $0) }
        let finished = output + (consume last)
        #expect(finished.indices == 1..<7)
        #expect(Array(finished) == [1, 2, 3, 4, 5, 6])
        #expect(Array(header) == [0, 1, 2, 3])
        let block = try CMBlockBuffer(length: finished.count, flags: .assureMemoryNow)
        try Data(finished).withUnsafeBytes { try block.replaceDataBytes(with: $0) }
        let wrapped = CMReadOnlyDataBlockBuffer(unsafeBlockBuffer: block)
        #expect(wrapped.isContiguous && Array(wrapped) == Array(finished))
    }

    @Test func poolFlushKeepsActiveSamplesAlive() {
        for age in [0.0, 60.0] {
            let pool = CMMutableDataBlockBuffer.MemoryPool(ageOutDuration: age)
            func fill(_ value: UInt8) -> Data {
                var storage = pool.makeBlockBuffer(count: 32)
                storage.replaceAll(repeating: value)
                return storage.withUnsafeBlockBuffer { (try? $0.dataBytes()) ?? Data() }
            }
            #expect(fill(7) == Data(repeating: 7, count: 32))
            #expect(fill(8) == Data(repeating: 8, count: 32))
            var active = pool.makeBlockBuffer(count: 32)
            active.replaceAll(repeating: 9)
            let frozen = CMReadOnlyDataBlockBuffer(consume active)
            pool.flush()
            #expect(Array(frozen) == [UInt8](repeating: 9, count: 32))
        }
    }

    @Test func pcmFramesMoveBetweenAReadyBufferAndPooledAudioLists() throws {
        let asbd = AudioStreamBasicDescription(mSampleRate: 8000, mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked, mBytesPerPacket: 2,
            mFramesPerPacket: 1, mBytesPerFrame: 2, mChannelsPerFrame: 1, mBitsPerChannel: 16, mReserved: 0)
        let format = try CMFormatDescription(audioStreamBasicDescription: asbd, layoutSize: 0, layout: nil, magicCookie: nil)
        let input = CMReadOnlyDataBlockBuffer(Data([1, 0, 2, 0, 3, 0, 4, 0]))
        let frames = CMReadySampleBuffer(audioDataBuffer: input, formatDescription: format,
                                         sampleCount: 4, presentationTimeStamp: .zero)
        #expect(frames.duration == CMTime(value: 4, timescale: 8000))
        let list = AudioBufferList.allocate(maximumBuffers: 1)
        defer { free(list.unsafeMutablePointer) }
        let pool = CMMutableDataBlockBuffer.MemoryPool()
        var storage = [UInt8](repeating: 0, count: 4)
        let retained = try storage.withUnsafeMutableBytes { raw -> CMReadOnlyDataBlockBuffer in
            list[0] = AudioBuffer(mNumberChannels: 1, mDataByteSize: UInt32(raw.count), mData: raw.baseAddress)
            try frames.copyPCMData(fromRange: 1..<3, into: list.unsafeMutablePointer)
            let copy = pool.makeBlockBuffer(copying: list.unsafeMutablePointer)
            return CMReadOnlyDataBlockBuffer(consume copy)
        }
        #expect(storage == [2, 0, 3, 0])
        storage[0] = 255
        #expect(Array(retained) == [2, 0, 3, 0])
    }

    @Test func splittingCompressedAudioRebasesPacketOffsets() throws {
        let asbd = AudioStreamBasicDescription(mSampleRate: 48000, mFormatID: kAudioFormatMPEG4AAC, mFormatFlags: 0,
            mBytesPerPacket: 0, mFramesPerPacket: 1024, mBytesPerFrame: 0, mChannelsPerFrame: 2,
            mBitsPerChannel: 0, mReserved: 0)
        let format = try CMFormatDescription(audioStreamBasicDescription: asbd, layoutSize: 0, layout: nil, magicCookie: nil)
        let packets = [
            AudioStreamPacketDescription(mStartOffset: 0, mVariableFramesInPacket: 0, mDataByteSize: 3),
            AudioStreamPacketDescription(mStartOffset: 3, mVariableFramesInPacket: 0, mDataByteSize: 2),
        ]
        let samples = CMReadySampleBuffer(compressedAudioDataBuffer: .init(Data([10, 11, 12, 20, 21])),
            formatDescription: format, presentationTimeStamp: .zero, packetDescriptions: packets)
        #expect(samples.duration == CMTime(value: 2048, timescale: 48000))
        #expect(samples.audioStreamPacketDescriptions?.map(\.mStartOffset) == [0, 3])
        try samples.withUnsafeSampleBuffer { buffer in
            var pointer: UnsafePointer<AudioStreamPacketDescription>?
            var size = 0
            let result = CMSampleBufferGetAudioStreamPacketDescriptionsPtr(buffer, packetDescriptionsPointerOut: &pointer,
                                                                            sizeOut: &size)
            #expect(result == noErr && size == MemoryLayout<AudioStreamPacketDescription>.stride * packets.count)
            let entries = try #require(pointer)
            #expect(entries[1].mStartOffset == 3 && entries[1].mDataByteSize == 2)
        }
        let parts = samples.splitSamples()
        try #require(parts.count == 2)
        #expect(parts[1].audioStreamPacketDescriptions?.first?.mStartOffset == 0)
        #expect(Array(parts[1].content) == [20, 21])
    }
}

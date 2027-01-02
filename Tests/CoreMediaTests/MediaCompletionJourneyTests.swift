import CoreMedia
import Foundation
import Testing

@Suite struct MediaCompletionJourneyTests {
    @Test func fragmentedPayloadUsesScratchSpaceOnlyAcrossBlockBoundaries() throws {
        let pool = CMMemoryPoolCreate(options: nil)
        let other = CMMemoryPoolCreate(options: nil)
        #expect(pool != other && Set([pool, pool, other]).count == 2)
        #expect(CMMemoryPoolGetTypeID() != CMBlockBufferGetTypeID())
        #expect(CMBlockBufferGetTypeID() == CMBlockBuffer.typeID)
        let allocator = CMMemoryPoolGetAllocator(pool)
        var out: CMBlockBuffer?
        try #require(CMBlockBufferCreateEmpty(allocator: allocator, capacity: 2, flags: 0, blockBufferOut: &out) == noErr)
        let buffer = try #require(out)
        #expect(CMBlockBufferIsEmpty(buffer))
        var source = CMBlockBufferCustomBlockSource(version: 0, AllocateBlock: { _, size in malloc(size) },
                                                   FreeBlock: { _, memory, _ in free(memory) }, refCon: nil)
        try #require(CMBlockBufferAppendMemoryBlock(buffer, memoryBlock: nil, length: 8, blockAllocator: nil,
            customBlockSource: &source, offsetToData: 2, dataLength: 4, flags: 0) == noErr)
        var defaults = CMBlockBufferCustomBlockSource()
        try #require(CMBlockBufferCreateWithMemoryBlock(allocator: allocator, memoryBlock: nil, blockLength: 4,
            blockAllocator: nil, customBlockSource: &defaults, offsetToData: 0, dataLength: 4, flags: 0, blockBufferOut: &out) == noErr)
        let tail = try #require(out)
        try buffer.append(bufferReference: tail)
        try #require(CMBlockBufferAssureBlockMemory(buffer) == noErr)
        #expect(!CMBlockBufferIsEmpty(buffer) && !buffer.isContiguous)
        #expect(CMBlockBufferFillDataBytes(with: 7, blockBuffer: buffer, offsetIntoDestination: 0, dataLength: 8) == noErr)
        #expect(CMBlockBufferFillDataBytes(with: 4, blockBuffer: tail, offsetIntoDestination: 0, dataLength: 4) == noErr)
        var scratch = [UInt8](repeating: 0, count: 4)
        try scratch.withUnsafeMutableBytes { raw in
            let memory = try #require(raw.baseAddress)
            var read: UnsafeMutablePointer<CChar>?
            try #require(CMBlockBufferAccessDataBytes(buffer, atOffset: 0, length: 4, temporaryBlock: memory,
                returnedPointerOut: &read) == noErr)
            #expect(read?.pointee == 7 && read != memory.assumingMemoryBound(to: CChar.self))
            try #require(CMBlockBufferAccessDataBytes(buffer, atOffset: 2, length: 4, temporaryBlock: memory,
                returnedPointerOut: &read) == noErr)
            #expect(read == memory.assumingMemoryBound(to: CChar.self))
        }
        #expect(scratch == [7, 7, 4, 4])
        try #require(CMBlockBufferCreateContiguous(allocator: allocator, sourceBuffer: buffer, blockAllocator: nil,
            customBlockSource: &source, offsetToData: 2, dataLength: 4, flags: 0, blockBufferOut: &out) == noErr)
        let contiguous = try #require(out)
        CMMemoryPoolFlush(pool)
        CMMemoryPoolInvalidate(pool)
        try tail.withUnsafeMutableBytes(atOffset: 0) { $0[0] = 9 }
        #expect(try contiguous.dataBytes() == Data(scratch))
        #expect(try buffer[2...5].dataBytes() == Data([7, 7, 9, 4]))
    }

    @Test func ownedSlicesAndCustomAllocationsProduceAnIndependentContiguousCopy() throws {
        func storage(_ bytes: [UInt8]) throws -> UnsafeMutableRawBufferPointer {
            let base = try #require(malloc(bytes.count))
            let buffer = UnsafeMutableRawBufferPointer(start: base, count: bytes.count)
            buffer.copyBytes(from: bytes)
            return buffer
        }
        let packet = try CMBlockBuffer(buffer: storage([1, 2]))
        let slice = try CMBlockBuffer(buffer: storage([0, 3, 4, 0])[1..<3])
        try packet.append(bufferReference: slice)
        try packet.append(buffer: storage([5, 6]))
        try packet.append(buffer: storage([0, 7, 8])[1...])
        let release: CMBlockBuffer.CustomBlockDeallocator = { pointer, _ in free(pointer) }
        let allocate: CMBlockBuffer.CustomBlockAllocator = { size in malloc(size) }
        let suffix = try CMBlockBuffer(buffer: storage([9, 10, 0])[0..<2], deallocator: release)
        try suffix.append(buffer: storage([0, 11, 12])[1..<3], deallocator: release)
        try packet.append(bufferReference: suffix)
        let trailer = try CMBlockBuffer(length: 5, allocator: allocate, deallocator: release, range: 1..<3)
        try trailer.append(length: 2, allocator: allocate, deallocator: release)
        try trailer.assureBlockMemory()
        try Data([13, 14, 15, 16]).withUnsafeBytes { try trailer.replaceDataBytes(with: $0) }
        try packet.append(bufferReference: trailer)
        #expect(try packet[..<3].dataBytes() == Data([1, 2, 3]))
        #expect(try packet[...3].dataBytes() == Data([1, 2, 3, 4]))
        #expect(try packet[12...].dataBytes() == Data([13, 14, 15, 16]))
        let copy = try packet[...].makeContiguous(allocator: allocate, deallocator: release)
        let alias = CMBlockBuffer(referencing: packet)
        #expect(Set([packet, alias, copy]).count == 2)
        try alias.withUnsafeMutableBytes(atOffset: 3) { bytes in
            #expect(bytes.count == 1)
            bytes[0] = 0
        }
        #expect(try slice.dataBytes() == Data([3, 0]))
        #expect(try copy.dataBytes() == Data(UInt8(1)...UInt8(16)))
    }

    @Test func sharedMetadataIsPropagatedBeforeQueueValidation() throws {
        let source = try CMBlockBuffer(length: 2)
        let output = try CMBlockBuffer(length: 2)
        let scratch = try CMBlockBuffer(length: 2)
        CMSetAttachment(source, key: "track", value: "left" as NSString, attachmentMode: kCMAttachmentMode_ShouldPropagate)
        source.attachments["temporary"] = .shouldNotPropagate(42)
        scratch.attachments = source.attachments
        #expect(scratch.attachments["temporary"]?.value as? Int == 42)
        scratch.propagateAttachments(to: output)
        #expect(output.attachments["temporary"] == nil)
        #expect(output.attachments["track"]?.value as? String == "left")
        let queue = try CMBufferQueue(capacity: 2, handlers: .outputPTSSortedSampleBuffers)
        let handles = try CMSimpleQueue(capacity: 2)
        #expect(Set([queue, CMBufferQueue(referencing: queue)]).count == 1)
        #expect(Set([handles, CMSimpleQueue(referencing: handles)]).count == 1)
        queue.setValidationHandler { _, payload in
            guard let sample = payload as? CMSampleBuffer,
                  sample.dataBuffer?.attachments["track"]?.value as? String == "left" else {
                throw NSError(domain: "MediaCompletion", code: -42)
            }
        }
        func frame(_ data: CMBlockBuffer) throws -> CMSampleBuffer {
            let timing = CMSampleTimingInfo(duration: CMTime(value: 1, timescale: 24), presentationTimeStamp: .zero, decodeTimeStamp: .invalid)
            return try CMSampleBuffer(dataBuffer: data, formatDescription: nil, numSamples: 1, sampleTimings: [timing], sampleSizes: [2])
        }
        let rejected = try frame(CMBlockBuffer(length: 2))
        #expect(CMBufferQueueEnqueue(queue, buffer: rejected) == -42)
        #expect(CMBufferQueueGetHead(queue) == nil)
        let accepted = try frame(output)
        let reference = CMSampleBuffer(referencing: accepted)
        #expect(reference !== accepted && reference.dataBuffer === output)
        #expect(reference.numSamples == 1 && reference.presentationTimeStamp == .zero)
        try queue.enqueue(accepted)
        #expect(CMBufferQueueGetHead(queue) === accepted)
    }

    @Test func typedReadySamplesRestoreReferencesMarkersAndTaggedTracks() throws {
        // Transfer only the fresh wrapper. The borrowed buffer stays with its original owner.
        func copyForTransfer(_ source: CMSampleBuffer) throws -> sending CMSampleBuffer {
            nonisolated(unsafe) let copy = try CMSampleBuffer(copying: source)
            return copy
        }

        typealias DataSample = CMReadySampleBuffer<CMReadOnlyDataBlockBuffer>
        typealias Dynamic = CMReadySampleBuffer<CMSampleBuffer.DynamicContent>
        typealias Marker = CMReadySampleBuffer<Never>
        typealias Group = CMReadySampleBuffer<[CMTaggedDynamicBuffer]>
        typealias Reference = CMReadySampleBuffer<CMSampleDataReference>
        let duration = CMTime(value: 1, timescale: 24)
        let format = try CMFormatDescription(metadataFormatType: .boxed)
        let properties = CMSampleBuffer.SamplePropertiesCollection(sampleCount: 1, sizes: .uniform(4),
            timings: .sequential(presentationTimeOfFirstSample: .zero, uniformDuration: duration))
        var block = CMMutableDataBlockBuffer(count: 4)
        let extent = block.startIndex..<block.endIndex
        #expect(extent == 0..<4)
        block.replaceSubrange(extent, repeating: 17)
        let data = DataSample(dataBuffer: CMReadOnlyDataBlockBuffer(consume block), formatDescription: format, sampleProperties: properties)
        let dynamic = try data.withUnsafeSampleBuffer { Dynamic(unsafeBuffer: try copyForTransfer($0)) }
        let restored = try #require(DataSample(dynamic))
        #expect(Array(restored.content) == [17, 17, 17, 17])
        let location = CMSampleDataReference(containerLocation: URL(fileURLWithPath: "/tmp/clip.mov"), byteOffset: 32)
        let pointer = Reference(sampleDataReference: location, formatDescription: format, sampleProperties: properties)
        let decoded = try pointer.withUnsafeSampleBuffer { Reference(unsafeSampleDataReferenceBuffer: try copyForTransfer($0)) }
        #expect(decoded.content == location && decoded.sampleCount == 1)
        let marker = Marker(markerAt: duration, duration: duration)
        let end = try marker.withUnsafeSampleBuffer { Marker(unsafeMarkerOnlySampleBuffer: try copyForTransfer($0)) }
        #expect(end.markerTimeStamp == duration)
        let markerCount = end.withUnsafeSampleBuffer { $0.numSamples }
        #expect(markerCount == 0)
        let item = CMTaggedDynamicBuffer(tags: [CMTag.trackID(9)], content: restored)
        let group = Group(taggedBuffers: [item], presentationTimeStamp: .zero, duration: duration)
        let unpacked = try group.withUnsafeSampleBuffer { raw in
            #expect(raw.taggedBuffers?.first?.tags.firstValue(matchingCategory: .trackID) == 9)
            return Group(unsafeWithTaggedBuffers: try copyForTransfer(raw))
        }
        #expect(unpacked.content.map(\.tags) == [item.tags])
    }

    @Test func stereoCalibrationIsSerializedInEyeOrder() throws {
        typealias Value = CMFormatDescription.Extensions.Value
        typealias Lenses = Value.CameraCalibrationDataLensCollection
        func lens(_ id: Int, _ role: String) -> CFDictionary {
            [kCMFormatDescriptionCameraCalibration_LensAlgorithmKind: "ParametricLens",
             kCMFormatDescriptionCameraCalibration_LensIdentifier: id,
             kCMFormatDescriptionCameraCalibration_LensDomain: "Color",
             kCMFormatDescriptionCameraCalibration_LensRole: role,
             kCMFormatDescriptionCameraCalibration_LensDistortions: [0, 0, 0, 0],
             kCMFormatDescriptionCameraCalibration_LensFrameAdjustmentsPolynomialX: [1, 0, 0],
             kCMFormatDescriptionCameraCalibration_LensFrameAdjustmentsPolynomialY: [0, 1, 0],
             kCMFormatDescriptionCameraCalibration_RadialAngleLimit: 1.25,
             kCMFormatDescriptionCameraCalibration_IntrinsicMatrix: Data(count: 48),
             kCMFormatDescriptionCameraCalibration_IntrinsicMatrixProjectionOffset: 0.5,
             kCMFormatDescriptionCameraCalibration_IntrinsicMatrixReferenceDimensions: ["Width": 800, "Height": 600],
             kCMFormatDescriptionCameraCalibration_ExtrinsicOriginSource: "StereoCameraSystemBaseline",
             kCMFormatDescriptionCameraCalibration_ExtrinsicOrientationQuaternion: [0.0, 0.0, 0.0]] as [CFString: Any]
        }
        let stereo = try #require(Lenses(rawValue: [lens(2, "Right"), lens(1, "Left")] as CFArray))
        let value = Value.cameraCalibrationDataLensCollection(stereo)
        let entries = try #require(value.propertyListRepresentation as? CFArray)
        #expect(entries.count == stereo.rawValue.count)
        let restored = try #require(Lenses(rawValue: entries))
        guard case let .stereo(left, right) = restored else {
            Issue.record("Two calibrated eyes should form a stereo pair")
            return
        }
        #expect(left.identifier == 1 && right.identifier == 2)
        #expect(left.intrinsicMatrixReferenceDimensions == right.intrinsicMatrixReferenceDimensions)
    }
}

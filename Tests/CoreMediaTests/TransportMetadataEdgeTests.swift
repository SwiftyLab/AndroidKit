import CoreMedia
import Foundation
import Testing

@Suite struct TransportMetadataEdgeTests {
    @Test func sparseBoxedKeyKeepsItsLocalIDAndGetsZeroNamespacesOnDisk() throws {
        let entries: CFArray = [
            [kCMMetadataFormatDescriptionKey_LocalID: 9, kCMMetadataFormatDescriptionKey_DataType: Data([0, 0, 0, 1])] as CFDictionary,
            [kCMMetadataFormatDescriptionKey_Value: Data([1])] as CFDictionary,
        ]
        var output: CMMetadataFormatDescription?
        try #require(CMMetadataFormatDescriptionCreateWithKeys(allocator: nil, metadataType: kCMMetadataFormatType_Boxed,
            keys: entries, formatDescriptionOut: &output) == noErr)
        let sparse = try #require(output)
        #expect(sparse.keyWithLocalID(1) == nil)
        var serialized: CMBlockBuffer?
        try #require(CMMetadataFormatDescriptionCopyAsBigEndianMetadataDescriptionBlockBuffer(
            allocator: nil, metadataFormatDescription: sparse, flavor: nil, blockBufferOut: &serialized) == noErr)
        let bytes = try #require(serialized)
        try #require(CMMetadataFormatDescriptionCreateFromBigEndianMetadataDescriptionBlockBuffer(
            allocator: nil, bigEndianMetadataDescriptionBlockBuffer: bytes, flavor: nil, formatDescriptionOut: &output) == noErr)
        let restored = try #require(output)
        let key = try #require(restored.keyWithLocalID(9))
        #expect(key[kCMMetadataFormatDescriptionKey_Namespace] as? Int == 0)
        #expect(key[kCMMetadataFormatDescriptionKey_DataTypeNamespace] as? Int == 0)
        #expect(key[kCMMetadataFormatDescriptionKey_Value] as? Data == Data())
        #expect(key[kCMMetadataFormatDescriptionKey_DataType] as? Data == Data([0, 0, 0, 1]))
        #expect(restored.keyWithLocalID(1) == nil)
    }

    @Test func incompleteDescriptionsAreRejectedBeforeLocalIDsAreAssigned() {
        let identifier = kCMMetadataFormatDescriptionMetadataSpecificationKey_Identifier
        let dataType = kCMMetadataFormatDescriptionMetadataSpecificationKey_DataType
        let bad: [CFDictionary] = [
            [identifier: "mdta/label"],
            [identifier: "mdta/label", dataType: 1],
            [identifier: "mdta/label", dataType: "org.example.unknown"],
            [identifier: 8, dataType: kCMMetadataBaseDataType_UTF8],
        ]
        for fields in bad {
            var out: CMMetadataFormatDescription?
            let result = CMMetadataFormatDescriptionCreateWithMetadataSpecifications(allocator: nil,
                metadataType: kCMMetadataFormatType_Boxed, metadataSpecifications: [fields], formatDescriptionOut: &out)
            #expect(result == kCMFormatDescriptionError_InvalidParameter)
            #expect(out == nil)
        }

        typealias Lenses = CMFormatDescription.Extensions.Value.CameraCalibrationDataLensCollection
        let incomplete: CFDictionary = [
            kCMFormatDescriptionCameraCalibration_LensAlgorithmKind: "ParametricLens",
            kCMFormatDescriptionCameraCalibration_LensIdentifier: 7,
            kCMFormatDescriptionCameraCalibration_LensDomain: "Color",
            kCMFormatDescriptionCameraCalibration_LensRole: "Mono",
        ]
        #expect(Lenses(rawValue: [incomplete] as CFArray) == nil)
        #expect(Lenses(rawValue: [NSNumber(value: 7)] as CFArray) == nil)
    }

    @Test func drainingQueueDoesNotInvalidateAnExistingPresentationOrderIterator() throws {
        let queue = try CMBufferQueue(capacity: 3, handlers: .outputPTSSortedSampleBuffers)
        var notifications = 0
        let token = try queue.installTrigger(condition: .whenMinPresentationTimeStampChanges) { _ in notifications += 1 }
        let earlier = try CMQueueTests().sample(3)
        let later = try CMQueueTests().sample(7)
        try queue.enqueue(earlier)
        try queue.enqueue(later)
        #expect(notifications == 1)
        var iterator = queue.buffers.makeIterator()
        try queue.reset()
        #expect(notifications == 2 && queue.bufferCount == 0)
        #expect(iterator.next() === earlier)
        #expect(iterator.next() === later)
        #expect(iterator.next() == nil)
        try queue.removeTrigger(token)
    }

    @Test func changingTheRootRatePropagatesToGrandchildrenUntilReparenting() throws {
        let root = try CMTimebase(sourceClock: .hostTimeClock)
        let child = try CMTimebase(sourceTimebase: root)
        let leaf = try CMTimebase(sourceTimebase: child)
        let sibling = try CMTimebase(sourceTimebase: root)
        try child.setRate(0.5)
        try leaf.setRate(2)
        try sibling.setRate(1)
        try root.setRate(3)
        #expect(leaf.effectiveRate == 3 && sibling.effectiveRate == 3)
        #expect(CMTimebaseSetSourceClock(child, .hostTimeClock) == noErr)
        try root.setRate(0)
        #expect(leaf.effectiveRate == 1 && sibling.effectiveRate == 0)
        #expect(!CMClock.hostTimeClock.mightDrift(relativeTo: leaf))
        #expect(child.sourceTimebase == nil && leaf.sourceTimebase === child)
    }
}

extension TransportMetadataEdgeTests {
    @Test func legacySignedPCMRetainsVendorAtomsAndOnlyMarksMultibyteSamplesBigEndian() throws {
        let vendor: [UInt8] = [0, 0, 0, 10, 0x63, 0x6F, 0x6E, 0x66, 0x0A, 0x1B]
        for bits: UInt8 in [8, 16] {
            // Version zero QuickTime sound entry, two channels at 8000 Hz.
            var header: [UInt8] = [
                0, 0, 0, 46, 0x74, 0x77, 0x6F, 0x73,
                0, 0, 0, 0, 0, 0, 0, 1,
                0, 0, 0, 0, 0, 0, 0, 0,
                0, 2, 0, bits, 0, 0, 0, 0,
                0x1F, 0x40, 0, 0,
            ]
            header += vendor
            var decoded: CMAudioFormatDescription?
            let status = CMAudioFormatDescriptionCreateFromBigEndianSoundDescriptionData(
                allocator: nil, bigEndianSoundDescriptionData: header, size: header.count,
                flavor: .quickTimeMovie, formatDescriptionOut: &decoded)
            try #require(status == noErr)
            let description = try #require(decoded)
            let audio = try #require(description.audioStreamBasicDescription)
            #expect(audio.mSampleRate == 8000 && audio.mChannelsPerFrame == 2)
            #expect(audio.mBytesPerFrame == UInt32(bits / 4))
            #expect(audio.mFormatFlags & kAudioFormatFlagIsSignedInteger != 0)
            #expect((audio.mFormatFlags & kAudioFormatFlagIsBigEndian != 0) == (bits > 8))
            #expect(description.magicCookie == Data(vendor))
        }
    }

    @Test func subtitleImporterSkipsInvalidFontNamesAndMaintainsDisplayFlags() throws {
        var output: CMFormatDescription?
        let table: [String: Any] = ["1": "Roman", "2": NSNumber(value: 13)]
        let attributes: CFDictionary = [
            kCMTextFormatDescriptionExtension_FontTable: table,
            kCMTextFormatDescriptionExtension_DisplayFlags: 32,
        ]
        try #require(CMFormatDescriptionCreate(allocator: nil, mediaType: kCMMediaType_Subtitle,
            mediaSubType: kCMTextFormatType_3GText, extensions: attributes, formatDescriptionOut: &output) == noErr)
        let source = try #require(output)
        var flags: CMTextDisplayFlags = 0
        #expect(CMTextFormatDescriptionGetDisplayFlags(source, displayFlagsOut: &flags) == noErr)
        #expect(flags == 32)
        #expect(try source.fontName(localFontID: 1) == "Roman")
        var block: CMBlockBuffer?
        try #require(CMTextFormatDescriptionCopyAsBigEndianTextDescriptionBlockBuffer(
            allocator: nil, textFormatDescription: source, flavor: nil, blockBufferOut: &block) == noErr)
        let bytes = try #require(block)
        try #require(CMTextFormatDescriptionCreateFromBigEndianTextDescriptionBlockBuffer(
            allocator: nil, bigEndianTextDescriptionBlockBuffer: bytes, flavor: nil, mediaType: kCMMediaType_Subtitle,
            formatDescriptionOut: &output) == noErr)
        let subtitle = try #require(output)
        #expect(try subtitle.fontName(localFontID: 1) == "Roman")
        #expect(throws: (any Error).self) { try subtitle.fontName(localFontID: 2) }
        #expect(CMFormatDescription.Extensions(base: nil).isEmpty)
    }

    private struct FrozenClock: CMSyncProtocol {
        var time: CMTime { .zero }
        func rate<T: CMSyncProtocol>(relativeTo other: T) -> Double { 0 }
        func rateAndAnchorTime<T: CMSyncProtocol>(relativeTo other: T) throws
            -> (rate: Double, anchorTime: CMTime, referenceTime: CMTime) { (0, .zero, other.time) }
        func convertTime<T: CMSyncProtocol>(_ time: CMTime, to other: T) -> CMTime { .invalid }
        func mightDrift<T: CMSyncProtocol>(relativeTo other: T) -> Bool { false }
    }

    @Test func hostClockCannotInferAnAnchorForAnIndependentTimeSource() {
        let host = CMClock.hostTimeClock
        let foreign = FrozenClock()
        #expect(host.rate(relativeTo: foreign) == 0)
        #expect(!host.convertTime(.zero, to: foreign).isValid)
        #expect(!host.mightDrift(relativeTo: foreign))
        #expect(throws: (any Error).self) { try host.rateAndAnchorTime(relativeTo: foreign) }
    }
}

extension TransportMetadataEdgeTests {
    @Test func croppedHEVCFormatUsesChromaSamplingUnitsForTheConformanceWindow() throws {
        // A 64 by 32 picture cropped by one unit at the right and bottom.
        // The profile bytes contain the escape sequence 00 00 03 01.
        let prefix = Data([0x42, 1, 1, 0, 0, 3] + Array(repeating: UInt8(1), count: 10))
        let windows: [([UInt8], Int32, Int32)] = [
            ([160, 32, 130, 29, 84], 62, 30), // 4:2:0
            ([176, 32, 130, 29, 84], 62, 31), // 4:2:2
            ([192, 130, 8, 117, 80], 63, 31), // monochrome
        ]
        for (tail, width, height) in windows {
            let sets = [Data([0x40, 1]), prefix + Data(tail), Data([0x44, 1])]
            let format = try CMFormatDescription(hevcParameterSets: sets)
            #expect(format.dimensions == CMVideoDimensions(width: width, height: height))
            #expect(Array(format.parameterSets) == sets)
        }
    }

    @Test func nonStringKeysDoNotEscapeIntoSampleAttachmentIteration() throws {
        let sample = try CMQueueTests().sample(8)
        sample.sampleAttachments[0][.notSync] = true
        let entries = try #require(CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: true))
        let dictionary = try #require(entries.first as? NSMutableDictionary)
        dictionary[NSNumber(value: 1)] = "vendor"
        let exported = Array(sample.sampleAttachments[0])
        #expect(exported.count == 1 && exported.first?.key == .notSync)
        #expect(exported.first?.value as? Bool == true)
        let marker = "org.example.metadata.unknown-base"
        let status = CMMetadataDataTypeRegistryRegisterDataType(marker, description: "Incomplete",
            conformingDataTypes: [NSNull(), NSNumber(value: 4)])
        #expect(status == kCMMetadataDataTypeRegistryError_RequiresConformingBaseType)
        #expect(!CMMetadataDataTypeRegistryDataTypeIsRegistered(marker))
    }
}

extension TransportMetadataEdgeTests {
    @Test func aTimedSampleWithoutPayloadHasEmptyContentInBothViews() throws {
        let sample = try CMQueueTests().sample(1)
        try #require(sample.dataReadiness == .ready)
        let dynamic = CMReadySampleBuffer<CMSampleBuffer.DynamicContent>(unsafeBuffer: sample)
        guard case .dataBuffer(let bytes) = dynamic.content else {
            Issue.record("Expected a timed data sample")
            return
        }
        #expect(bytes.isEmpty)
        let typed = try #require(CMReadySampleBuffer<CMReadOnlyDataBlockBuffer>(dynamic))
        #expect(typed.content.isEmpty)
        #expect(typed.presentationTimeStamp == CMTime(value: 1, timescale: 10))
        #expect(typed.duration == dynamic.duration)
    }
}

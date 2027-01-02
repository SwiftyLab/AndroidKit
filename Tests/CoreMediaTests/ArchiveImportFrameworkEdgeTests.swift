@testable import CoreMedia
import Foundation
import Testing

@Suite struct ArchiveImportFrameworkEdgeTests {
    @Test func mappedTimesFromLegacyArchivesRetainValidRangesWhenOneSideIsAbsent() throws {
        let stamp = CMTime(value: 480, timescale: 30)
        var legacy = try #require(CMTimeCopyAsDictionary(stamp, allocator: nil))
        legacy.removeValue(forKey: kCMTimeEpochKey)
        let decoded = CMTimeMakeFromDictionary(legacy)
        #expect(decoded == stamp && decoded.epoch == 0)
        let range = CMTimeRange(start: decoded, duration: CMTime(value: 45, timescale: 30))
        let encoded = try #require(CMTimeRangeCopyAsDictionary(range, allocator: nil))
        let mapping = CMTimeMappingMakeFromDictionary([kCMTimeMappingTargetKey: encoded])
        #expect(!mapping.source.isValid && mapping.target == range)
        #expect(!CMTimeAdd(.negativeInfinity, .positiveInfinity).isValid)
        #expect(!CMTimeSubtract(.negativeInfinity, .negativeInfinity).isValid)
        #expect(CMTimeSubtract(.negativeInfinity, .positiveInfinity).isNegativeInfinity)
        #expect(!CMSyncGetTime("not a clock" as NSString).isValid)
    }

    @Test func emptyReferencesRespectTheCallersLengthPolicyAndShareStorage() throws {
        let source = try CMBlockBuffer(length: 6, flags: .assureMemoryNow)
        try Data([1, 2, 3, 4, 5, 6]).withUnsafeBytes { try source.replaceDataBytes(with: $0) }
        var storage: CMBlockBuffer?
        try #require(CMBlockBufferCreateEmpty(allocator: nil, capacity: 2, flags: 0, blockBufferOut: &storage) == noErr)
        let target = try #require(storage)
        try #require(CMBlockBufferAppendBufferReference(target, targetBBuf: source, offsetToData: 2, dataLength: 0,
                                                        flags: kCMBlockBufferPermitEmptyReferenceFlag) == noErr)
        #expect(CMBlockBufferGetDataLength(target) == 0)
        try #require(CMBlockBufferAppendBufferReference(target, targetBBuf: source, offsetToData: 2, dataLength: 0,
                                                        flags: 0) == noErr)
        #expect(try target.dataBytes() == Data([3, 4, 5, 6]))
        try target.fillDataBytes(with: 9)
        #expect(try source.dataBytes() == Data([1, 2, 9, 9, 9, 9]))
        #expect(CMBlockBufferAppendBufferReference(target, targetBBuf: source, offsetToData: 7, dataLength: 0,
                                                    flags: 0) == kCMBlockBufferBadOffsetParameterErr)
        var packet = CMMutableDataBlockBuffer(count: 4)
        packet.replaceAll(with: Data([1, 2, 3, 4]))
        let updated = packet.withContiguousMutableStorageIfAvailable { bytes in
            bytes[2] = 10
            return Array(bytes)
        }
        #expect(updated == [1, 2, 10, 4])
    }

    @Test func missingCleanApertureOffsetsCenterTheVisibleFrameForBothOrigins() throws {
        let aperture: [String: Any] = [
            kCMFormatDescriptionKey_CleanApertureWidth as String: 800,
            kCMFormatDescriptionKey_CleanApertureHeight as String: 450,
        ]
        var output: CMVideoFormatDescription?
        let status = CMVideoFormatDescriptionCreate(allocator: nil, codecType: kCMVideoCodecType_JPEG,
            width: 1024, height: 576, extensions: [kCMFormatDescriptionExtension_CleanAperture: aperture],
            formatDescriptionOut: &output)
        try #require(status == noErr)
        let format = try #require(output)
        for top in [true, false] {
            #expect(format.cleanAperture(originIsAtTopLeft: top) == CGRect(x: 112, y: 63, width: 800, height: 450))
        }
        #expect(CMFormatDescriptionEqualIgnoringExtensionKeys(nil, otherFormatDescription: nil,
            extensionKeysToIgnore: nil, sampleDescriptionExtensionAtomKeysToIgnore: nil))
        #expect(!CMFormatDescriptionEqualIgnoringExtensionKeys(nil, otherFormatDescription: format,
            extensionKeysToIgnore: nil, sampleDescriptionExtensionAtomKeysToIgnore: nil))
        var encoded: CMBlockBuffer?
        try #require(CMVideoFormatDescriptionCopyAsBigEndianImageDescriptionBlockBuffer(allocator: nil,
            videoFormatDescription: format, stringEncoding: 0, flavor: .isoFamily, blockBufferOut: &encoded) == noErr)
        let bytes = try #require(encoded).dataBytes()
        #expect(String(decoding: bytes.dropFirst(4).prefix(4), as: UTF8.self) == "mjpg")
    }

    @Test func headerQueriesReturnLengthsWithoutAllocatingParameterSetPointers() throws {
        let sps = CMFormatDescriptionTests.sps1080()
        let pps = Data([0x68, 0xCE, 0x38, 0x80])
        let description = try CMFormatDescription(h264ParameterSets: [sps, pps])
        var size = 0
        var count = 0
        let result = CMVideoFormatDescriptionGetH264ParameterSetAtIndex(description, parameterSetIndex: 0,
            parameterSetPointerOut: nil, parameterSetSizeOut: &size, parameterSetCountOut: &count, nalUnitHeaderLengthOut: nil)
        #expect(result == noErr && size == sps.count && count == 2)
        let missing = CMVideoFormatDescriptionGetH264ParameterSetAtIndex(description, parameterSetIndex: 2,
            parameterSetPointerOut: nil, parameterSetSizeOut: &size, parameterSetCountOut: nil, nalUnitHeaderLengthOut: nil)
        #expect(missing == kCMFormatDescriptionError_InvalidParameter)
        #expect(throws: (any Error).self) { try CMFormatDescription(h264ParameterSets: [Data(), pps]) }
        #expect(throws: (any Error).self) { try CMFormatDescription(hevcParameterSets: [Data(), pps]) }
    }

    @Test func firstBoxedMetadataSpecificationTakesTheFirstLocalIDAfterAnEmptyImport() throws {
        let type = kCMMetadataFormatType_Boxed
        var out: CMMetadataFormatDescription?
        try #require(CMMetadataFormatDescriptionCreateWithKeys(allocator: nil, metadataType: type, keys: nil,
                                                               formatDescriptionOut: &out) == noErr)
        let empty = try #require(out)
        let identifier = "mdta/clip.label"
        let fields: CFArray = [[kCMMetadataFormatDescriptionMetadataSpecificationKey_Identifier: identifier,
                               kCMMetadataFormatDescriptionMetadataSpecificationKey_DataType: kCMMetadataBaseDataType_UTF8]]
        try #require(CMMetadataFormatDescriptionCreateWithMetadataFormatDescriptionAndMetadataSpecifications(allocator: nil,
            sourceDescription: empty, metadataSpecifications: fields, formatDescriptionOut: &out) == noErr)
        let extended = try #require(out)
        #expect(extended.identifiers == [identifier] && extended.keyWithLocalID(1) != nil)
        try #require(CMMetadataFormatDescriptionCreateByMergingMetadataFormatDescriptions(allocator: nil,
            sourceDescription: empty, otherSourceDescription: extended, formatDescriptionOut: &out) == noErr)
        let merged = try #require(out)
        #expect(merged.identifiers == [identifier] && merged.keyWithLocalID(2) == nil)
        let invalid: CFArray = [NSNumber(value: 8)]
        #expect(CMMetadataFormatDescriptionCreateWithKeys(allocator: nil, metadataType: type, keys: invalid,
            formatDescriptionOut: &out) == kCMFormatDescriptionError_InvalidParameter)
        #expect(CMMetadataFormatDescriptionCreateWithMetadataSpecifications(allocator: nil, metadataType: type,
            metadataSpecifications: invalid, formatDescriptionOut: &out) == kCMFormatDescriptionError_InvalidParameter)
    }

    @Test func missingReferenceOffsetPointsToTheBeginningOfTheContainer() throws {
        let format = try CMFormatDescription(mediaType: .metadata, mediaSubType: .init(rawValue: kCMMetadataFormatType_Boxed))
        let timing = CMSampleBuffer.TimingPerSample.sequential(presentationTimeOfFirstSample: .zero,
            uniformDuration: CMTime(value: 1, timescale: 24), decodeTimeOfFirstSample: .zero)
        let properties = CMSampleBuffer.SamplePropertiesCollection(sampleCount: 1, sizes: .uniform(4), timings: timing)
        let url = URL(fileURLWithPath: "/archive/clip.mov")
        let reference = CMSampleDataReference(containerLocation: url, byteOffset: 32)
        let sample = CMReadySampleBuffer(sampleDataReference: reference, formatDescription: format, sampleProperties: properties)
        let underlying = sample._buffer
        CMRemoveAttachment(underlying, key: kCMSampleBufferAttachmentKey_SampleReferenceByteOffset)
        let restored = try #require(underlying._sampleReference)
        #expect(restored.containerLocation == url && restored.byteOffset == 0)
    }
}

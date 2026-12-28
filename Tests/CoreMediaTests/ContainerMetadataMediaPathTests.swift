import CoreMedia
import Foundation
import Testing

@Suite struct ContainerMetadataMediaPathTests {
    @Test func subtitleTableWritesNumericFontIDsInOrderAndIgnoresInvalidEntries() throws {
        let fonts = ["10": "Sans", "2": "Serif", "Bad": "Invalid", "65536": "Overflow"]
        let ext = [kCMTextFormatDescriptionExtension_FontTable: fonts]
        var source: CMTextFormatDescription?
        try #require(CMFormatDescriptionCreate(allocator: nil, mediaType: kCMMediaType_Text,
                                               mediaSubType: kCMTextFormatType_3GText, extensions: ext as CFDictionary,
                                               formatDescriptionOut: &source) == noErr)
        let description = try #require(source)
        var serialized: CMBlockBuffer?
        try #require(CMTextFormatDescriptionCopyAsBigEndianTextDescriptionBlockBuffer(
            allocator: nil, textFormatDescription: description, flavor: nil, blockBufferOut: &serialized) == noErr)
        let bytes = try #require(serialized)
        let data = try bytes.dataBytes()
        let first = try #require(data.range(of: Data("Serif".utf8)))
        let second = try #require(data.range(of: Data("Sans".utf8)))
        #expect(first.lowerBound < second.lowerBound)
        var copy: CMTextFormatDescription?
        try #require(CMTextFormatDescriptionCreateFromBigEndianTextDescriptionBlockBuffer(
            allocator: nil, bigEndianTextDescriptionBlockBuffer: bytes, flavor: nil, mediaType: kCMMediaType_Text,
            formatDescriptionOut: &copy) == noErr)
        let decoded = try #require(copy)
        #expect(try decoded.fontName(localFontID: 2) == "Serif")
        #expect(try decoded.fontName(localFontID: 10) == "Sans")
        let table = try #require(CMFormatDescriptionGetExtension(decoded,
            extensionKey: kCMTextFormatDescriptionExtension_FontTable) as? [String: String])
        #expect(table == ["2": "Serif", "10": "Sans"])
    }

    @Test func localizedMetadataRoundTripsUnicodeNamespaceAndEscapedKey() throws {
        // The namespace is four UTF-8 bytes, including one two-byte character.
        let identifier = "%C3%A9dx/chapter%2Fname"
        let specifications = [[kCMMetadataFormatDescriptionMetadataSpecificationKey_Identifier: identifier,
                               kCMMetadataFormatDescriptionMetadataSpecificationKey_DataType: kCMMetadataBaseDataType_UTF8,
                               kCMMetadataFormatDescriptionMetadataSpecificationKey_ExtendedLanguageTag: "es-MX"]] as CFArray
        var source: CMMetadataFormatDescription?
        try #require(CMMetadataFormatDescriptionCreateWithMetadataSpecifications(allocator: nil,
            metadataType: kCMMetadataFormatType_Boxed, metadataSpecifications: specifications,
            formatDescriptionOut: &source) == noErr)
        let description = try #require(source)
        #expect(description.identifiers == [identifier])
        var serialized: CMBlockBuffer?
        try #require(CMMetadataFormatDescriptionCopyAsBigEndianMetadataDescriptionBlockBuffer(
            allocator: nil, metadataFormatDescription: description, flavor: nil, blockBufferOut: &serialized) == noErr)
        let bytes = try #require(serialized)
        var copy: CMMetadataFormatDescription?
        try #require(CMMetadataFormatDescriptionCreateFromBigEndianMetadataDescriptionBlockBuffer(
            allocator: nil, bigEndianMetadataDescriptionBlockBuffer: bytes, flavor: nil, formatDescriptionOut: &copy) == noErr)
        let decoded = try #require(copy)
        let key = try #require(decoded.keyWithLocalID(1))
        #expect(decoded.identifiers == [identifier])
        #expect(key[kCMMetadataFormatDescriptionKey_LanguageTag] as? String == "es-MX")
        #expect(key[kCMMetadataFormatDescriptionKey_Value] as? Data == Data("chapter/name".utf8))
    }

    @Test func numericVendorAndOptionalExtensionNamesSurviveTheImageDescriptionBridge() throws {
        func image(_ vendor: Int) throws -> CMFormatDescription {
            var sample: CMVideoFormatDescription?
            let ext = [kCMFormatDescriptionExtension_Vendor: vendor]
            try #require(CMVideoFormatDescriptionCreate(allocator: nil, codecType: kCMVideoCodecType_H264, width: 64, height: 32,
                extensions: ext as CFDictionary, formatDescriptionOut: &sample) == noErr)
            return try #require(sample)
        }
        let first = try image(0x66696C6D)
        let other = try image(0x74657374)
        #expect(first != other)
        let ignore = NSArray(array: [kCMFormatDescriptionExtension_Vendor, NSNumber(value: 42)])
        #expect(CMFormatDescriptionEqualIgnoringExtensionKeys(first, otherFormatDescription: other,
            extensionKeysToIgnore: ignore, sampleDescriptionExtensionAtomKeysToIgnore: nil))
        var serialized: CMBlockBuffer?
        try #require(CMVideoFormatDescriptionCopyAsBigEndianImageDescriptionBlockBuffer(
            allocator: nil, videoFormatDescription: first, stringEncoding: 0x0800_0100, flavor: nil,
            blockBufferOut: &serialized) == noErr)
        let bytes = try #require(serialized)
        var copy: CMFormatDescription?
        try #require(CMVideoFormatDescriptionCreateFromBigEndianImageDescriptionBlockBuffer(
            allocator: nil, bigEndianImageDescriptionBlockBuffer: bytes, stringEncoding: 0x0800_0100,
            flavor: nil, formatDescriptionOut: &copy) == noErr)
        let decoded = try #require(copy)
        #expect(CMFormatDescriptionGetExtension(decoded, extensionKey: kCMFormatDescriptionExtension_Vendor) as? String == "film")
    }

    @Test func taggedDescriptionEqualityMatchesTracksOnceAndIgnoresPresentationTime() throws {
        typealias Group = CMReadySampleBuffer<[CMTaggedDynamicBuffer]>
        let duration = CMTime(value: 1, timescale: 24)
        let timing = CMSampleBuffer.TimingPerSample.sequential(presentationTimeOfFirstSample: .zero,
                                                               uniformDuration: duration, decodeTimeOfFirstSample: .zero)
        let layout = CMSampleBuffer.SamplePropertiesCollection(sampleCount: 1, sizes: .uniform(2), timings: timing)
        let format = try CMFormatDescription(mediaType: .metadata, mediaSubType: .init(rawValue: kCMMetadataFormatType_Boxed))
        let source = CMReadySampleBuffer<CMReadOnlyDataBlockBuffer>(dataBuffer: .init(Data([7, 9])),
                                                                   formatDescription: format, sampleProperties: layout)
        let a = CMTaggedDynamicBuffer(tags: [CMTag.trackID(1), CMTag.channelID(6)], content: source)
        let b = CMTaggedDynamicBuffer(tags: [CMTag.trackID(2)], content: source)
        let reversedTags = CMTaggedDynamicBuffer(tags: [CMTag.channelID(6), CMTag.trackID(1)], content: source)
        let original = Group(taggedBuffers: [a, b], presentationTimeStamp: .zero, duration: duration)
        let reverse = Group(taggedBuffers: [b, reversedTags], presentationTimeStamp: duration, duration: duration)
        let duplicated = Group(taggedBuffers: [b, b], presentationTimeStamp: .zero, duration: duration)
        let description = try #require(original.formatDescription)
        let clone = CMFormatDescription(referencing: description)
        #expect(description == clone)
        #expect(description == reverse.formatDescription)
        #expect(description != duplicated.formatDescription)
    }
}

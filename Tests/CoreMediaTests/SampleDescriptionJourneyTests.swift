import CoreMedia
import Foundation
import Testing

@Suite struct SampleDescriptionJourneyTests {
    private typealias Swap = (UnsafeMutablePointer<UInt8>, Int) -> OSStatus

    private func roundTrip(_ block: CMBlockBuffer?, _ toHost: Swap, _ toBig: Swap,
                           read: (UnsafePointer<UInt8>, Int, UnsafeMutablePointer<CMFormatDescription?>) -> OSStatus) throws -> CMFormatDescription {
        let encoded = try #require(block)
        let bytes = try encoded.dataBytes()
        var copy = Array(bytes)
        var result: CMFormatDescription?
        try copy.withUnsafeMutableBufferPointer { raw in
            let pointer = try #require(raw.baseAddress)
            #expect(toHost(pointer, 3) != noErr)
            try #require(toHost(pointer, raw.count) == noErr)
            #expect(Int(UnsafeRawPointer(pointer).loadUnaligned(as: UInt32.self)) == raw.count)
            try #require(toBig(pointer, raw.count) == noErr)
            #expect(read(pointer, 3, &result) != noErr)
            #expect(result == nil)
            try #require(read(pointer, raw.count, &result) == noErr)
        }
        #expect(Data(copy) == bytes)
        return try #require(result)
    }

    @Test func audioAndVideoDescriptionHeadersSurviveHostByteOrdering() throws {
        let video = try CMFormatDescription(videoCodecType: .h264, width: 320, height: 240)
        var block: CMBlockBuffer?
        let flavor = CMImageDescriptionFlavor("QuickTimeMovie")
        #expect(CMVideoFormatDescriptionCopyAsBigEndianImageDescriptionBlockBuffer(allocator: nil, videoFormatDescription: video,
            stringEncoding: 0x0800_0100, flavor: flavor, blockBufferOut: &block) == noErr)
        let picture = try roundTrip(block, CMSwapBigEndianImageDescriptionToHost, CMSwapHostEndianImageDescriptionToBig) {
            CMVideoFormatDescriptionCreateFromBigEndianImageDescriptionData(allocator: nil, bigEndianImageDescriptionData: $0,
                size: $1, stringEncoding: 0x0800_0100, flavor: CMImageDescriptionFlavor(rawValue: flavor.rawValue), formatDescriptionOut: $2)
        }
        #expect(picture.dimensions == video.dimensions)
        let stream = AudioStreamBasicDescription(mSampleRate: 44100, mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked, mBytesPerPacket: 4,
            mFramesPerPacket: 1, mBytesPerFrame: 4, mChannelsPerFrame: 2, mBitsPerChannel: 16, mReserved: 0)
        let audio = try CMFormatDescription(audioStreamBasicDescription: stream, layoutSize: 0, layout: nil, magicCookie: nil)
        #expect(CMAudioFormatDescriptionCopyAsBigEndianSoundDescriptionBlockBuffer(allocator: nil, audioFormatDescription: audio,
            flavor: nil, blockBufferOut: &block) == noErr)
        let decoded = try roundTrip(block, CMSwapBigEndianSoundDescriptionToHost, CMSwapHostEndianSoundDescriptionToBig) {
            CMAudioFormatDescriptionCreateFromBigEndianSoundDescriptionData(allocator: nil, bigEndianSoundDescriptionData: $0,
                size: $1, flavor: nil, formatDescriptionOut: $2)
        }
        #expect(CMAudioFormatDescriptionGetStreamBasicDescription(decoded)?.pointee.mSampleRate == 44100)
    }

    @Test func timeCodeCaptionsAndTextAreIndependentlyDecodable() throws {
        let clock = try CMFormatDescription(timeCodeFormatType: .timeCode32, frameDuration: CMTime(value: 1, timescale: 24),
                                             frameQuanta: 24, flags: [])
        var block: CMBlockBuffer?
        let flavor = CMTimeCodeDescriptionFlavor("QuickTimeMovie")
        #expect(CMTimeCodeFormatDescriptionCopyAsBigEndianTimeCodeDescriptionBlockBuffer(allocator: nil, timeCodeFormatDescription: clock,
            flavor: flavor, blockBufferOut: &block) == noErr)
        let decoded = try roundTrip(block, CMSwapBigEndianTimeCodeDescriptionToHost, CMSwapHostEndianTimeCodeDescriptionToBig) {
            CMTimeCodeFormatDescriptionCreateFromBigEndianTimeCodeDescriptionData(allocator: nil, bigEndianTimeCodeDescriptionData: $0,
                size: $1, flavor: CMTimeCodeDescriptionFlavor(rawValue: flavor.rawValue), formatDescriptionOut: $2)
        }
        #expect(decoded.frameDuration == clock.frameDuration && CMTimeCodeFormatDescriptionGetFrameQuanta(decoded) == 24)

        var caption: CMClosedCaptionFormatDescription?
        try #require(CMFormatDescriptionCreate(allocator: nil, mediaType: kCMMediaType_ClosedCaption, mediaSubType: kCMClosedCaptionFormatType_CEA608,
            extensions: nil, formatDescriptionOut: &caption) == noErr)
        let cc = try #require(caption)
        let ccFlavor = CMClosedCaptionDescriptionFlavor("QuickTimeMovie")
        #expect(CMClosedCaptionFormatDescriptionCopyAsBigEndianClosedCaptionDescriptionBlockBuffer(allocator: nil,
            closedCaptionFormatDescription: cc, flavor: ccFlavor, blockBufferOut: &block) == noErr)
        let data = try #require(block)
        let fromBytes = try roundTrip(data, CMSwapBigEndianClosedCaptionDescriptionToHost, CMSwapHostEndianClosedCaptionDescriptionToBig) {
            CMClosedCaptionFormatDescriptionCreateFromBigEndianClosedCaptionDescriptionData(allocator: nil,
                bigEndianClosedCaptionDescriptionData: $0, size: $1, flavor: CMClosedCaptionDescriptionFlavor(rawValue: ccFlavor.rawValue),
                formatDescriptionOut: $2)
        }
        var fromBlock: CMClosedCaptionFormatDescription?
        #expect(CMClosedCaptionFormatDescriptionCreateFromBigEndianClosedCaptionDescriptionBlockBuffer(allocator: nil,
            bigEndianClosedCaptionDescriptionBlockBuffer: data, flavor: nil, formatDescriptionOut: &fromBlock) == noErr)
        // Decoding also keeps the verbatim sample description in the extensions.
        #expect(fromBytes == fromBlock)
        #expect(fromBytes.mediaType == cc.mediaType && fromBytes.mediaSubType == cc.mediaSubType)

        var ext = CMFormatDescription.Extensions()
        ext[.fontTable] = .fontTable([7: "Serif"])
        let text = try CMFormatDescription(mediaType: .text, mediaSubType: .mobile3GPP, extensions: ext)
        let textFlavor = CMTextDescriptionFlavor("QuickTimeMovie")
        #expect(CMTextFormatDescriptionCopyAsBigEndianTextDescriptionBlockBuffer(allocator: nil, textFormatDescription: text,
            flavor: textFlavor, blockBufferOut: &block) == noErr)
        let track = try roundTrip(block, CMSwapBigEndianTextDescriptionToHost, CMSwapHostEndianTextDescriptionToBig) {
            CMTextFormatDescriptionCreateFromBigEndianTextDescriptionData(allocator: nil, bigEndianTextDescriptionData: $0,
                size: $1, flavor: CMTextDescriptionFlavor(rawValue: textFlavor.rawValue), mediaType: kCMMediaType_Text, formatDescriptionOut: $2)
        }
        #expect(try track.fontName(localFontID: 7) == "Serif")
    }

    @Test func boxedMetadataIdentifiersRetainLocalKeysWhenMerged() throws {
        let first = "mdta/example.title", second = "mdta/example.detail"
        var key: CFTypeRef?, keyBytes: CFData?
        #expect(CMMetadataCreateKeyFromIdentifier(allocator: nil, identifier: first, keyOut: &key) == noErr)
        #expect(CMMetadataCreateKeyFromIdentifierAsCFData(allocator: nil, identifier: first, keyOut: &keyBytes) == noErr)
        #expect(key as? String == "example.title")
        let bytes = try #require(keyBytes)
        #expect(Data(referencing: bytes) == Data("example.title".utf8))
        let utf8 = kCMMetadataBaseDataType_UTF8
        let uuid = kCMMetadataDataType_QuickTimeMetadataUUID
        #expect(!CMMetadataDataTypeRegistryGetDataTypeDescription(uuid).isEmpty)
        #expect(CMMetadataDataTypeRegistryGetConformingDataTypes(uuid).contains { $0 as? String == utf8 })
        #expect(CMMetadataDataTypeRegistryGetBaseDataTypes()?.contains { $0 as? String == utf8 } == true)
        func keys(_ id: String) -> CFArray {
            [[kCMMetadataFormatDescriptionMetadataSpecificationKey_Identifier: id,
              kCMMetadataFormatDescriptionMetadataSpecificationKey_DataType: utf8]] as CFArray
        }
        var out: CMMetadataFormatDescription?
        try #require(CMMetadataFormatDescriptionCreateWithMetadataSpecifications(allocator: nil, metadataType: kCMMetadataFormatType_Boxed,
            metadataSpecifications: keys(first), formatDescriptionOut: &out) == noErr)
        let source = try #require(out)
        let entry = try #require(CMMetadataFormatDescriptionGetKeyWithLocalID(source, localKeyID: 1))
        #expect(source.keyWithLocalID(2) == nil)
        var other: CMMetadataFormatDescription?
        try #require(CMMetadataFormatDescriptionCreateWithKeys(allocator: nil, metadataType: kCMMetadataFormatType_Boxed,
            keys: [entry] as CFArray, formatDescriptionOut: &other) == noErr)
        #expect(other?.identifiers == [first])
        try #require(CMMetadataFormatDescriptionCreateWithMetadataFormatDescriptionAndMetadataSpecifications(allocator: nil,
            sourceDescription: source, metadataSpecifications: keys(second), formatDescriptionOut: &other) == noErr)
        let extended = try #require(other)
        try #require(CMMetadataFormatDescriptionCreateByMergingMetadataFormatDescriptions(allocator: nil,
            sourceDescription: source, otherSourceDescription: extended, formatDescriptionOut: &out) == noErr)
        let merged = try #require(out)
        #expect(CMMetadataFormatDescriptionGetIdentifiers(merged) as? [String] == [first, second])
        var block: CMBlockBuffer?
        let flavor = CMMetadataDescriptionFlavor("QuickTimeMovie")
        #expect(CMMetadataFormatDescriptionCopyAsBigEndianMetadataDescriptionBlockBuffer(allocator: nil, metadataFormatDescription: merged,
            flavor: flavor, blockBufferOut: &block) == noErr)
        let parsed = try roundTrip(block, CMSwapBigEndianMetadataDescriptionToHost, CMSwapHostEndianMetadataDescriptionToBig) {
            CMMetadataFormatDescriptionCreateFromBigEndianMetadataDescriptionData(allocator: nil, bigEndianMetadataDescriptionData: $0,
                size: $1, flavor: CMMetadataDescriptionFlavor(rawValue: flavor.rawValue), formatDescriptionOut: $2)
        }
        #expect(parsed.identifiers == [first, second])
    }
}

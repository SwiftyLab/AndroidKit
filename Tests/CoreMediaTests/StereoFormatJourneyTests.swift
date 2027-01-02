import CoreMedia
import Foundation
import Testing

@Suite struct StereoFormatJourneyTests {
    private typealias Extensions = CMFormatDescription.Extensions
    private typealias Value = Extensions.Value

    @Test func propertyListAndTypedExtensionAccessAgree() throws {
        let profile = Value.MPEG2VideoProfile(string: "mp2v")
        #expect(Value.MPEG2VideoProfile(rawValue: profile.rawValue) == profile)
        #expect(Value.MPEG2VideoProfile(rawValue: Int32(bitPattern: profile.rawValue)) == profile)
        let values: [(String, Value)] = [
            ("field", .fieldDetail(.init(rawValue: "TemporalTopFirst"))),
            ("transfer", .transferFunction(.init(rawValue: "Linear"))),
            ("matrix", .yCbCrMatrix(.init(rawValue: "ITU_R_709_2"))),
            ("chroma", .chromaLocation(.init(rawValue: "Center"))),
            ("vendor", .vendor(.init(rawValue: "DEMO"))),
            ("alpha", .alphaChannelMode(.init(rawValue: "StraightAlpha"))),
            ("log", .logTransferFunction(.init(rawValue: "Log"))),
            ("eye", .heroEye(.init(rawValue: "Left"))),
            ("projection", .projectionKind(.init(rawValue: "Rectangular"))),
            ("packing", .viewPackingKind(.init(rawValue: "SideBySide"))),
            ("profile", .mpeg2VideoProfile(profile)),
            ("name", .sourceReferenceName(value: "Scene A", langCode: 0)),
            ("payload", .data(Data([1, 4, 9]) as NSData))
        ]
        let base = Dictionary(uniqueKeysWithValues: values.map { ($0.0, $0.1.propertyListRepresentation) })
        let original = Extensions(base: base)
        var updated = Extensions()
        for (name, value) in values {
            updated[name] = value.propertyListRepresentation
            #expect(updated[Extensions.Key(rawValue: name)] == value)
        }
        #expect(original == updated && Set([original, updated]).count == 1)
        #expect(updated.startIndex < updated.endIndex && Set(updated.indices).count == values.count)
        #expect(updated["vendor"] as? String == "DEMO")
        #expect(Set([Value.vendor("DEMO"), Value.string("DEMO")]).count == 1)
        #expect(Value.mpeg2VideoProfile(profile) == .number(Int32(bitPattern: profile.rawValue)))
        updated["vendor"] = nil
        #expect(updated != original)
        let format = try CMFormatDescription(videoCodecType: .h264, width: 64, height: 32, extensions: original)
        #expect(format.mediaType == CMFormatDescription.MediaType(string: "vide"))
        #expect(format.mediaSubType == CMFormatDescription.MediaSubType(string: "avc1"))
        #expect(format.dimensions != CMVideoDimensions())
    }

    @Test func stereoTagsDescribeIndependentDimensionsOfOneTrack() {
        var eyes = CMStereoViewComponents()
        eyes.insert(CMStereoViewComponents(rawValue: 1))
        eyes.insert(CMStereoViewComponents(rawValue: 2))
        var interpretation = CMStereoViewInterpretationOptions()
        interpretation.insert(CMStereoViewInterpretationOptions(rawValue: 1))
        let tags: [CMTag] = [CMTag.mediaSubType(.hevc), CMTag.pixelFormat(0x42475241), CMTag.packingType(.sideBySide),
                             CMTag.projectionType(.rectangular), CMTag.stereoView(eyes), CMTag.stereoViewInterpretation(interpretation)]
        #expect(tags.firstValue(matchingCategory: .mediaSubType) == .hevc)
        #expect(tags.firstValue(matchingCategory: .pixelFormat) == 0x42475241)
        #expect(tags.firstValue(matchingCategory: .packingType) == .sideBySide)
        #expect(tags.firstValue(matchingCategory: .projectionType) == .rectangular)
        #expect(tags.firstValue(matchingCategory: .stereoView)?.rawValue == 3)
        #expect(tags.firstValue(matchingCategory: .stereoViewInterpretation) == interpretation)
    }

    @Test func parameterSetsRemainAvailableAfterInputStorageExpires() throws {
        var h264: CMFormatDescription?, hevc: CMFormatDescription?
        let sequence = Array(CMFormatDescriptionTests.sps1080())
        let picture: [UInt8] = [0x68, 0xce, 0x38, 0x80]
        let avcStatus = sequence.withUnsafeBufferPointer { sps in
            picture.withUnsafeBufferPointer { pps in
                CMVideoFormatDescriptionCreateFromH264ParameterSets(allocator: nil, parameterSetCount: 2,
                    parameterSetPointers: [sps.baseAddress!, pps.baseAddress!], parameterSetSizes: [sps.count, pps.count],
                    nalUnitHeaderLength: 4, formatDescriptionOut: &h264)
            }
        }
        #expect(avcStatus == noErr && h264?.dimensions == CMVideoDimensions(width: 1920, height: 1080))
        // A single temporal layer followed by profile data and a 64 by 32 4:2:0 frame without cropping.
        let header: [UInt8] = [0x42, 1, 1] + Array(repeating: 1, count: 12) + [160, 32, 130, 20]
        let vps: [UInt8] = [0x40, 1], pps: [UInt8] = [0x44, 1]
        let status = (vps + header + pps).withUnsafeBufferPointer { raw in
            let start = raw.baseAddress!
            return CMVideoFormatDescriptionCreateFromHEVCParameterSets(allocator: nil, parameterSetCount: 3,
                parameterSetPointers: [start, start + vps.count, start + vps.count + header.count],
                parameterSetSizes: [vps.count, header.count, pps.count], nalUnitHeaderLength: 2, extensions: nil, formatDescriptionOut: &hevc)
        }
        try #require(status == noErr)
        let video = try #require(hevc)
        #expect(video.dimensions == CMVideoDimensions(width: 64, height: 32))
        var count = 0, size = 0, length: Int32 = 0
        var pointer: UnsafePointer<UInt8>?
        let result = CMVideoFormatDescriptionGetHEVCParameterSetAtIndex(video, parameterSetIndex: 1,
            parameterSetPointerOut: &pointer, parameterSetSizeOut: &size, parameterSetCountOut: &count, nalUnitHeaderLengthOut: &length)
        try #require(result == noErr && count == 3 && size == header.count && length == 2)
        let data = try #require(pointer)
        withExtendedLifetime(video) { #expect(Array(UnsafeBufferPointer(start: data, count: size)) == header) }
    }

    @Test func samplePropertyEditsRemainLocalToTheirFrame() {
        var attachment = CMSampleBuffer.SampleAttachments()
        attachment.audioIndependentSampleDecoderRefreshCount = 2
        attachment.cryptorSubsampleAuxiliaryData = Data([1, 3, 7])
        let duration = CMTime(value: 1, timescale: 30)
        let a = CMSampleTimingInfo(duration: duration, presentationTimeStamp: .zero, decodeTimeStamp: .invalid)
        let b = CMSampleTimingInfo(duration: duration, presentationTimeStamp: duration, decodeTimeStamp: .invalid)
        let timing: CMSampleBuffer.TimingPerSample = [a, b]
        #expect(a != b && timing == .distinct([a, b]))
        var properties: CMSampleBuffer.SamplePropertiesCollection = [
            .init(size: 8, timing: a, attachments: attachment), .init(size: 12, timing: b, attachments: attachment)
        ]
        properties[1].attachments.audioIndependentSampleDecoderRefreshCount = nil
        properties[1].attachments.cryptorSubsampleAuxiliaryData = nil
        #expect(properties[1].attachments.audioIndependentSampleDecoderRefreshCount == nil)
        #expect(properties[0].attachments.audioIndependentSampleDecoderRefreshCount == 2)
        #expect(properties[0].attachments.cryptorSubsampleAuxiliaryData == Data([1, 3, 7]))
        let info: CMCustomNotificationInfo = ["frames": properties.count, "duration": duration]
        let copy = CMCustomNotificationInfo(userInfo: info.userInfo)
        #expect(copy.userInfo["frames"] as? Int == 2 && copy.userInfo["duration"] as? CMTime == duration)
    }
}

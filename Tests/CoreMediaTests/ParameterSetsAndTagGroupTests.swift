@testable import CoreMedia
import Foundation
import Testing

@Suite struct ParameterSetsAndTagGroupTests {
    @Test func pictureOrderOffsetsSurviveCopyingTheParameterSets() throws {
        // Baseline profile, picture order type 1, offsets +1 and -1, two macroblocks by one.
        let sps = Data([0x67, 66, 0, 30, 0xd1, 0x35, 0x97, 0x40])
        let pps = Data([0x68, 0xce, 0x38, 0x80])
        let source = try CMFormatDescription(h264ParameterSets: [sps, pps])
        let copy = CMFormatDescription(referencing: source)
        #expect(copy.dimensions == CMVideoDimensions(width: 32, height: 16))
        #expect(Array(copy.parameterSets) == [sps, pps])
        #expect(copy == source)
        #expect(_h264Dimensions(Data(sps.prefix(5))) == nil)
    }

    @Test func groupIdentityIgnoresTagOrderButDistinguishesTheFormat() throws {
        let metadata = try CMFormatDescription(mediaType: .metadata, mediaSubType: .init(rawValue: kCMMetadataFormatType_Boxed))
        let tags: [CMTag] = [.trackID(4), .channelID(3)]
        let one = _TaggedGroupEntry(tags: tags, format: metadata)
        let reversed = _TaggedGroupEntry(tags: Array(tags.reversed()), format: CMFormatDescription(referencing: metadata))
        let missing = _TaggedGroupEntry(tags: tags, format: nil)
        #expect(one == reversed)
        #expect(one != missing)
        #expect(_sameGroup([one, missing], [missing, reversed]))
        #expect(!_sameGroup([one, one], [missing, reversed]))
    }
}

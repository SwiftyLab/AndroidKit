import CoreMedia
import Foundation
import Testing

private typealias BytesSample = CMReadySampleBuffer<CMReadOnlyDataBlockBuffer>
private typealias DynamicSample = CMReadySampleBuffer<CMSampleBuffer.DynamicContent>
private typealias GroupSample = CMReadySampleBuffer<[CMTaggedDynamicBuffer]>
private typealias MarkerSample = CMReadySampleBuffer<Never>

private func frame(_ value: Int64) -> CMTime { CMTime(value: value, timescale: 30) }

@Suite struct ReadySampleJourneyTests {
    private func samples() throws -> BytesSample {
        let format = try CMFormatDescription(mediaType: .metadata, mediaSubType: .init(rawValue: kCMMetadataFormatType_Boxed))
        let timings = CMSampleBuffer.TimingPerSample.sequential(presentationTimeOfFirstSample: frame(10),
            uniformDuration: frame(1), decodeTimeOfFirstSample: frame(8))
        let properties = CMSampleBuffer.SamplePropertiesCollection(sampleCount: 3, sizes: .uniform(2), timings: timings)
        return BytesSample(dataBuffer: .init(Data([10, 11, 20, 21, 30, 31])), formatDescription: format,
                           sampleProperties: properties)
    }

    @Test func outputTimingAndSampleChangesDoNotMutateTheSource() throws {
        let original = try samples()
        var edit = original
        edit.outputPresentationTimeStamp = frame(40)
        #expect(edit.duration == frame(3) && edit.outputDuration == frame(3))
        #expect(edit.presentationTimeStamp == frame(10) && edit.decodeTimeStamp == frame(8))
        #expect(edit.outputPresentationTimeStamp == frame(40) && edit.outputDecodeTimeStamp == frame(38))
        #expect(original.outputPresentationTimeStamp == frame(10))
        let output = CMSampleBuffer.TimingPerSample.sequential(presentationTimeOfFirstSample: frame(40),
            uniformDuration: frame(1), decodeTimeOfFirstSample: frame(38))
        #expect(edit.outputSampleTimings == output)

        var properties = edit.sampleProperties
        #expect(properties[2].timing.presentationTimeStamp == frame(12))
        properties[0].size = 1
        properties[1].size = 3
        properties[1].attachments.isNotSync = true
        properties[1].attachments.dependsOnOthers = true
        edit.sampleProperties = properties
        edit.content = CMReadOnlyDataBlockBuffer(Data([1, 2, 3, 4, 5, 6]))
        let pieces = edit.splitSamples()
        try #require(pieces.count == 3)
        #expect(pieces.map { Array($0.content) } == [[1], [2, 3, 4], [5, 6]])
        #expect(pieces.map(\.totalSampleSize) == [1, 3, 2])
        #expect(pieces.map(\.presentationTimeStamp) == [frame(10), frame(11), frame(12)])
        #expect(pieces[1].sampleProperties[0].attachments.isNotSync)
        #expect(pieces[1].sampleProperties[0].attachments.dependsOnOthers == true)
        #expect(!original.sampleProperties[1].attachments.isNotSync)
        #expect(original.splitSamples().map { Array($0.content) } == [[10, 11], [20, 21], [30, 31]])
    }

    @Test func referencesBecomeInlineDataAndThenMarkers() throws {
        let source = try samples()
        let url = URL(fileURLWithPath: "/clips/scene.mov")
        let start = CMSampleDataReference(containerLocation: url, byteOffset: 100)
        var referenced = CMReadySampleBuffer(sampleDataReference: start, formatDescription: source.formatDescription,
                                             sampleProperties: source.sampleProperties)
        let snapshot = referenced
        referenced.content.byteOffset += 12
        #expect(Set([snapshot.content, referenced.content]).count == 2)
        #expect(snapshot.content == start && referenced.content.byteOffset == 112)
        referenced.formatDescription = try CMFormatDescription(mediaType: .metadata,
            mediaSubType: .init(rawValue: kCMMetadataFormatType_ICY))
        let replacement: CMFormatDescription = referenced.formatDescription
        let previous: CMFormatDescription = snapshot.formatDescription
        #expect(replacement != previous)

        var dynamic = DynamicSample(referenced)
        #expect(dynamic.contentType == .sampleReference)
        guard case .sampleReference(let address) = dynamic.content else {
            Issue.record("Expected a sample reference")
            return
        }
        #expect(address == referenced.content)
        #expect(BytesSample(dynamic) == nil && MarkerSample(dynamic) == nil && GroupSample(dynamic) == nil)
        dynamic.content = .dataBuffer(source.content)
        let inline = try #require(BytesSample(dynamic))
        #expect(Array(inline.content) == Array(source.content))
        let inlineFormat: CMFormatDescription = inline.formatDescription
        #expect(inlineFormat == replacement)
        guard case .dataBuffer(let bytes) = dynamic.content else {
            Issue.record("Expected inline data")
            return
        }
        #expect(bytes.count == 6)
        dynamic.content = .sampleReference(start)
        #expect(dynamic.contentType == .sampleReference)
        dynamic.content = .markerOnly
        #expect(dynamic.sampleCount == 0)
        var marker = try #require(MarkerSample(dynamic))
        marker.markerTimeStamp = frame(36)
        marker.duration = frame(6)
        #expect(marker.markerTimeStamp == frame(36) && marker.duration == frame(6))
        #expect(dynamic.presentationTimeStamp == frame(10))
        #expect(DynamicSample(MarkerSample(markerAt: .zero)).formatDescription == nil)
    }

    @Test func aTaggedGroupMatchesItsTracksRegardlessOfOrder() throws {
        let source = try samples()
        let first = CMTaggedDynamicBuffer(tags: [CMTag.trackID(1), CMTag.channelID(11)], content: source)
        let second = CMTaggedDynamicBuffer(tags: [CMTag.trackID(2)], content: .dataSampleBuffer(source))
        var group = GroupSample(taggedBuffers: [first, second], presentationTimeStamp: frame(10), duration: frame(3))
        let description = try #require(group.formatDescription)
        let original = group
        group.presentationTimeStamp = frame(20)
        group.duration = frame(2)
        group.sampleAttachments.displayImmediately = true
        #expect(group.sampleAttachments.displayImmediately && !original.sampleAttachments.displayImmediately)
        #expect(group.presentationTimeStamp == frame(20) && group.duration == frame(2))
        #expect(original.presentationTimeStamp == frame(10) && original.duration == frame(3))
        let reordered = CMTaggedDynamicBuffer(tags: first.tags.reversed(), content: source)
        group.content = [second, reordered]
        group.content.withUnsafeTaggedBuffers { buffers in
            #expect(description.matchesTaggedBufferGroup(buffers))
            #expect(!description.matchesTaggedBufferGroup([buffers[0]]))
            #expect(!description.matchesTaggedBufferGroup([buffers[0], buffers[0]]))
            #expect(!source.formatDescription.matchesTaggedBufferGroup(buffers))
            #expect(buffers[0].tags.firstValue(matchingCategory: .trackID) == 2)
        }
        var dynamic = DynamicSample(source)
        dynamic.content = .taggedBuffers(group.content)
        let roundTrip = try #require(GroupSample(dynamic))
        #expect(roundTrip.content.map(\.tags) == [second.tags, reordered.tags])
        guard case .taggedBuffers(let members) = dynamic.content,
              case .dataSampleBuffer(let buffer) = members[0].content else {
            Issue.record("Expected a tagged sample buffer")
            return
        }
        #expect(buffer.sampleCount == 3 && Array(buffer.content) == Array(source.content))
        #expect(Set([original.contentType, dynamic.contentType, source.contentType, MarkerSample(markerAt: .zero).contentType]).count == 3)
    }

    @Test func frameMetadataSurvivesWrappingAndSplitting() throws {
        let info = CMSampleBuffer.HEVCTemporalInfo(temporalLayerID: 1, profileSpace: 0, tierFlag: 1, profileIndex: 2,
            profileCompatibilityFlags: Data([1, 2, 3, 4]), constraintIndicatorFlags: Data([4, 3, 2, 1]), levelIndex: 90)
        var flags = CMSampleBuffer.SampleAttachments()
        flags.isPartialSync = true
        flags.hasRedundantCoding = false
        flags.isDependedOnByOthers = true
        flags.earlierDisplayTimesAllowed = false
        flags.doNotDisplay = true
        flags.hevcTemporalSubLayerAccess = true
        flags.hevcStepwiseTemporalSubLayerAccess = true
        flags.hevcSyncSampleNALUnitType = 19
        flags.hevcTemporalInfo = info
        flags.hdr10PlusPerFrameData = Data([0x14, 0x20])
        flags[rawAttachment: "scene"] = "intro"
        var sequence = try samples()
        sequence.sampleProperties[1].attachments = flags
        let parts = sequence.splitSamples()
        try #require(parts.count == 3)
        let saved = parts[1].sampleProperties[0].attachments
        #expect(saved.isPartialSync && saved.doNotDisplay)
        #expect(saved.hasRedundantCoding == false && saved.isDependedOnByOthers == true)
        #expect(saved.earlierDisplayTimesAllowed == false)
        #expect(saved.hevcTemporalSubLayerAccess && saved.hevcStepwiseTemporalSubLayerAccess)
        #expect(saved.hevcSyncSampleNALUnitType == 19)
        #expect(saved.hevcTemporalInfo == info)
        #expect(saved.hdr10PlusPerFrameData == Data([0x14, 0x20]))
        #expect(saved[rawAttachment: "scene"] as? String == "intro")
        #expect(parts[0].sampleProperties[0].attachments.dictionaryRepresentation.isEmpty)
    }
}

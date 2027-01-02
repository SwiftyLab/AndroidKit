import CoreMedia
import Foundation
import Testing

@Suite struct SampleAttachmentFilteringTests {
    @Test func readyBufferFiltersNumericAttachmentKeysAndPreservesItsTypedSnapshot() throws {
        let sample = try CMQueueTests().sample(17)
        sample.sampleAttachments[0][.notSync] = true
        let entries = try #require(CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: true))
        let raw = try #require(entries.first as? NSMutableDictionary)
        raw[NSNumber(value: 9)] = "untyped"
        raw["FrameLabel"] = "sample"
        let ready = CMReadySampleBuffer<CMSampleBuffer.DynamicContent>(unsafeBuffer: sample)
        let values = ready.sampleProperties
        let marks = try #require(values.attachments?.first)
        #expect(marks.isNotSync)
        #expect(marks[rawAttachment: "FrameLabel"] as? String == "sample")
        #expect(marks.dictionaryRepresentation.count == 2)
        var copy = values
        copy[0].attachments.isNotSync = false
        #expect(!copy[0].attachments.isNotSync)
        #expect(values[0].attachments.isNotSync)
    }
}

extension SampleAttachmentFilteringTests {
    private final class FrameToken: Hashable, CustomStringConvertible {
        let sequence: Int
        init(_ sequence: Int) { self.sequence = sequence }
        static func == (lhs: FrameToken, rhs: FrameToken) -> Bool { lhs === rhs }
        func hash(into hasher: inout Hasher) { hasher.combine(sequence) }
        var description: String { "frame-\(sequence)" }
    }

    @Test func opaqueExtensionValuesPreserveIdentityAndNormalizeNonFoundationKeys() throws {
        typealias Value = CMFormatDescription.Extensions.Value
        let first = FrameToken(4)
        let second = FrameToken(5)
        let a = Value(first)
        let b = Value(second)
        #expect(a.propertyListRepresentation === first)
        #expect(a != b)
        #expect(Set([a, b]).count == 2)
        let pairs = [AnyHashable(first): "first", AnyHashable(second): "second"]
        let nested = Value(pairs as NSDictionary)
        let restored = try #require(nested.propertyListRepresentation as? NSDictionary)
        #expect(restored.count == 2)
        #expect(Set(restored.allValues.compactMap { $0 as? String }) == ["first", "second"])
    }
}

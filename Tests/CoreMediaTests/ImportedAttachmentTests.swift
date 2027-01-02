import CoreFoundation
@testable import CoreMedia
import Foundation
import Testing

/// A metadata importer exposes its field names as Swift keys with an NSString representation.
private struct FieldName: Hashable, NSCopying, _ObjectiveCBridgeable {
    let text: String

    func copy(with zone: NSZone? = nil) -> Any { self }
    func _bridgeToObjectiveC() -> NSString { text as NSString }

    static func _forceBridgeFromObjectiveC(_ source: NSString, result: inout Self?) {
        result = Self(text: source as String)
    }

    static func _conditionallyBridgeFromObjectiveC(_ source: NSString, result: inout Self?) -> Bool {
        result = Self(text: source as String)
        return true
    }

    static func _unconditionallyBridgeFromObjectiveC(_ source: NSString?) -> Self {
        Self(text: String._unconditionallyBridgeFromObjectiveC(source))
    }
}

private final class ImportedAttachments: NSMutableDictionary {
    private final class Names: NSEnumerator {
        var fields: [String]
        init(_ fields: [String]) { self.fields = fields; super.init() }
        override func nextObject() -> Any? { fields.popLast().map { FieldName(text: $0) } }
    }

    private var fields: [String: Any] = [:]
    override var count: Int { fields.count }
    override func keyEnumerator() -> NSEnumerator { Names(Array(fields.keys)) }
    override func object(forKey key: Any) -> Any? {
        guard let name = key as? NSString else { return nil }
        return fields[name as String]
    }
    override func setObject(_ object: Any, forKey key: AnyHashable) {
        if let name = key.base as? NSString { fields[name as String] = object }
    }
    override func removeObject(forKey key: Any) {
        if let name = key as? NSString { fields.removeValue(forKey: name as String) }
    }
}

@Suite struct ImportedAttachmentTests {
    @Test func importedFieldsSurviveIterationAndConversionToReadySamples() throws {
        let sample = try CMQueueTests().sample(17)
        sample._sampleAttachments = [ImportedAttachments()]
        let label = CMSampleBuffer.PerSampleAttachmentsDictionary.Key(rawValue: "FrameLabel")
        sample.sampleAttachments[0][.notSync] = true
        sample.sampleAttachments[0][label] = "Inset"
        let entries = Dictionary(uniqueKeysWithValues: sample.sampleAttachments[0].map { ($0.key, $0.value) })
        #expect(entries[.notSync] as? Bool == true)
        #expect(entries[label] as? String == "Inset")

        let ready = CMReadySampleBuffer<CMSampleBuffer.DynamicContent>(unsafeBuffer: sample)
        let properties = ready.sampleProperties
        let flags = try #require(properties.attachments?.first)
        #expect(flags.isNotSync)
        #expect(flags[rawAttachment: "FrameLabel"] as? String == "Inset")
        var edited = ready
        edited.sampleProperties[0].attachments.isNotSync = false
        #expect(!edited.sampleProperties[0].attachments.isNotSync)
        #expect(edited.sampleProperties[0].attachments[rawAttachment: "FrameLabel"] as? String == "Inset")
        #expect(ready.sampleProperties[0].attachments.isNotSync)
    }
}

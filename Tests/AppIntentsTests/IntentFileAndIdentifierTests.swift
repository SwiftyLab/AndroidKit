@testable import AppIntents
import Foundation
import Testing

@Suite struct IntentFileAndIdentifierTests {
    @Test func fileURLSurvivesEncodingAndObservesChangesToTheSource() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".txt")
        defer { try? FileManager.default.removeItem(at: url) }
        let bytes = Data("Pickup at noon".utf8)
        try bytes.write(to: url)
        let attachment = IntentFile(fileURL: url)
        let encoded = try JSONEncoder().encode(attachment)
        let restored = try JSONDecoder().decode(IntentFile.self, from: encoded)
        #expect(restored.data == bytes)
        try FileManager.default.removeItem(at: url)
        #expect(restored.data.isEmpty)
        let minimal = Data(#"{"filename":"draft"}"#.utf8)
        let draft = try JSONDecoder().decode(IntentFile.self, from: minimal)
        #expect(!draft.removedOnCompletion)
        #expect(draft.availableContentTypes.isEmpty)
        #expect(draft.data.isEmpty)
    }

    @Test func partialIdentifiersPreserveWhichDeviceKnowsTheRecipient() throws {
        typealias Key = SyncableEntityIdentifier<Int, String>
        let local = try #require(Key.entityIdentifier(for: "+15\n-"))
        let synced = try #require(Key.entityIdentifier(for: "-\n+contact%2F4"))
        #expect(local.local == 15 && local.stable == nil)
        #expect(synced.local == nil && synced.stable == "contact/4")
        #expect(local.entityIdentifierString == "+15\n-")
        #expect(synced.entityIdentifierString == "-\n+contact%2F4")
        let handle = IntentPerson.Handle(applicationDefined: "contact/4")
        #expect(handle.label == .other)
        var person = IntentPerson(identifier: .unknown, name: .unknown, handle: nil)
        #expect(String(localized: person.displayRepresentation.title).isEmpty)
        person.handle = handle
        #expect(person.displayRepresentation.subtitle == nil)
        person.name = .components(PersonNameComponents())
        #expect(String(localized: person.displayRepresentation.title).isEmpty)
        person.name = .displayName("Morgan")
        let detail = try #require(person.displayRepresentation.subtitle)
        #expect(String(localized: detail) == "contact/4")
    }
}

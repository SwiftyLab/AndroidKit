// The index's file: what one store writes, a store opened later on the same file reads back.

@testable import CoreSpotlight
import Foundation
import Testing

@Suite struct IndexFileTests {
    @Test func itemsSurviveReopening() throws {
        let file = FileManager.default.temporaryDirectory
            .appendingPathComponent("spotlight-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent("index.plist")
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }

        let attributes = CSSearchableItemAttributeSet(contentType: .image)
        attributes.title = "Lighthouse"
        attributes.rating = 4
        attributes.allDay = true
        attributes.contentURL = URL(string: "https://example.com/lighthouse")
        attributes.authors = [CSPerson(displayName: "Kim", handles: ["kim@example.com"], handleIdentifier: "email")]
        attributes.importantDates = [Date(timeIntervalSince1970: 60)]
        attributes.sharedItemContentType = .png
        attributes.emailHeaders = ["x-sample": ["one"]]
        let key = try #require(CSCustomAttributeKey(keyName: "mood"))
        attributes.setValue("calm" as NSString, forCustomKey: key)
        let item = CSSearchableItem(uniqueIdentifier: "l1", domainIdentifier: "photos", attributeSet: attributes)
        item.expirationDate = Date(timeIntervalSinceNow: 3600)

        let writer = SpotlightStore()
        writer.fileURL = file
        writer.apply([.index([item])], protectionClass: .complete, clientState: ("photos", Data([7])))
        writer.engage("l1")

        let reader = SpotlightStore()
        reader.fileURL = file
        let entries = reader.snapshot(protectionClasses: [.complete])
        let restored = try #require(entries.first)
        #expect(entries.count == 1)
        #expect(restored.engagement == 1)
        #expect(reader.clientState("photos") == Data([7]))
        #expect(reader.snapshot(protectionClasses: [.none]).isEmpty)
        let set = restored.record.item.attributeSet
        #expect(restored.record.item.domainIdentifier == "photos")
        #expect(set.title == "Lighthouse")
        #expect(set.rating == 4)
        #expect(set.allDay?.boolValue == true)
        #expect(set.contentURL?.host == "example.com")
        #expect(set.authors?.first?.handles == ["kim@example.com"])
        #expect(set.importantDates == [Date(timeIntervalSince1970: 60)])
        #expect(set.sharedItemContentType == .png)
        #expect(set.emailHeaders?["x-sample"]?.first as? String == "one")
        #expect((set.value(forCustomKey: key) as? NSString) == "calm")
        #expect(set.contentType == "public.image")
    }
}

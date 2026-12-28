import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct TextStorageArchivingTests {
        @Test func decodedTextStorageRemainsEditable() throws {
            let original = NSMutableAttributedString(string: "Board at 9")
            let emphasis = NSAttributedString.Key("emphasis")
            original.addAttribute(emphasis, value: "strong" as NSString, range: NSRange(location: 0, length: 5))
            let archive = NSKeyedArchiver(requiringSecureCoding: false)
            original.encode(with: archive)
            archive.finishEncoding()
            let decoder = try NSKeyedUnarchiver(forReadingFrom: archive.encodedData)
            decoder.decodingFailurePolicy = .setErrorAndReturn
            decoder.requiresSecureCoding = false
            defer { decoder.finishDecoding() }
            let storage = try #require(NSTextStorage(coder: decoder))
            #expect(storage.string == original.string)
            #expect(storage.attribute(emphasis, at: 0, effectiveRange: nil) as? String == "strong")
            storage.replaceCharacters(in: NSRange(location: 9, length: 1), with: "10")
            #expect(storage.string == "Board at 10" && original.string == "Board at 9")
        }
    }
}

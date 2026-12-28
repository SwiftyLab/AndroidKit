import Foundation
@testable import Security
import Testing

@Suite struct BoxedKeychainAttributeTests {
    @Test func largeUnsignedMetadataDoesNotWrapToANegativeIdentifier() throws {
        // This identifier is beyond Int64 and not exactly representable as a Double.
        // StoredValue compares numeric metadata using Foundation's doubleValue.
        let identifier = NSNumber(value: UInt64.max - 11)
        let input = try #require(ParsedQuery([
            kSecClass: kSecClassGenericPassword,
            kSecAttrAccount: "tickets",
            kSecAttrType: identifier,
        ]))
        let item = StoredItem(id: UUID(), itemClass: kSecClassGenericPassword as String,
                              attributes: input.attributes, data: nil)
        let archive = try JSONEncoder().encode(item)
        let restored = try JSONDecoder().decode(StoredItem.self, from: archive)
        let boxed = try #require(restored.attributes[kSecAttrType as String]?.object as? NSNumber)
        #expect(boxed.doubleValue == identifier.doubleValue)
        #expect(KeychainDatabase.matches(restored, input))
        let negative = try #require(ParsedQuery([
            kSecClass: kSecClassGenericPassword,
            kSecAttrType: NSNumber(value: -12),
        ]))
        #expect(!KeychainDatabase.matches(restored, negative))
    }
}

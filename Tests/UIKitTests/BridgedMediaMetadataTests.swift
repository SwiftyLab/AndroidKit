import AVFoundation
import CoreText
import Foundation
import Testing

/// An importer may expose its own Swift value while sharing a Foundation
/// representation with the native key or file URL.
struct ImportedValue<Value: _ObjectiveCBridgeable>: _ObjectiveCBridgeable {
    typealias _ObjectiveCType = Value._ObjectiveCType
    let value: Value

    func _bridgeToObjectiveC() -> _ObjectiveCType { value._bridgeToObjectiveC() }

    static func _forceBridgeFromObjectiveC(_ source: _ObjectiveCType, result: inout Self?) {
        var decoded: Value?
        Value._forceBridgeFromObjectiveC(source, result: &decoded)
        result = decoded.map { Self(value: $0) }
    }

    static func _conditionallyBridgeFromObjectiveC(_ source: _ObjectiveCType, result: inout Self?) -> Bool {
        var decoded: Value?
        let valid = Value._conditionallyBridgeFromObjectiveC(source, result: &decoded)
        result = decoded.map { Self(value: $0) }
        return valid
    }

    static func _unconditionallyBridgeFromObjectiveC(_ source: _ObjectiveCType?) -> Self {
        Self(value: Value._unconditionallyBridgeFromObjectiveC(source))
    }
}

extension SharedStateTests {
    @Suite struct BridgedMediaMetadataTests {
        @Test func importedKeysPreserveEscapedTextAndFourCharacterCodes() throws {
            let text = ImportedValue(value: "album/side B")
            let identifier = try #require(AVMetadataItem.identifier(forKey: text, keySpace: .common))
            #expect(identifier.rawValue == "common/album%2Fside%20B")
            #expect(AVMetadataItem.key(forIdentifier: identifier) as? String == text.value)

            let key = ImportedValue(value: "@nam")
            let song = try #require(AVMetadataItem.identifier(forKey: key, keySpace: .iTunes))
            #expect(song == .iTunesMetadataSongName)
            let code = try #require(AVMetadataItem.key(forIdentifier: song) as? NSNumber)
            #expect(code.uint32Value == 0xA96E_616D)
        }

        @Test func importedFontURLsKeepTheirPositionInBatchErrors() throws {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            let regular = folder.appendingPathComponent("Regular.ttf")
            let bold = folder.appendingPathComponent("Bold.ttf")
            var errors: [NSError] = []
            var completed = false
            CTFontManagerRegisterFontURLs([ImportedValue(value: regular), NSNull(), bold], .process, true) { failures, done in
                errors += failures.compactMap { $0 as? NSError }
                completed = done
                return true
            }
            try #require(completed && errors.count == 2)
            for (error, file) in zip(errors, [regular, bold]) {
                #expect(error.code == CTFontManagerError.fileNotFound.rawValue)
                let urls = try #require(error.userInfo[kCTFontManagerErrorFontURLsKey as String] as? [URL])
                #expect(urls == [file])
            }
        }
    }
}

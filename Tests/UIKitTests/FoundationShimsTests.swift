import Foundation
import Testing
@testable import UIKit

/// Foundation API that iOS has and Android's Foundation lacks, from UIKitFoundationShims and UIKit.
@Suite struct FoundationShimsTests {
    @Test func bundleMacroIsTheMainBundleWithoutAResourceBundle() {
        // This test target has no SwiftPM resources, so `#bundle` is where the app's resources go on Android.
        #expect(#bundle.bundleURL == Bundle.main.bundleURL)
        #expect(NSLocalizedString("No such key", bundle: #bundle, comment: "") == "No such key")
    }

    @Test func autoreleasingPointerReadsAndWritesItsPointee() {
        var value: NSDictionary? = nil
        withUnsafeMutablePointer(to: &value) { raw in
            let pointer = AutoreleasingUnsafeMutablePointer(raw)
            pointer.pointee = ["k": "v"]
            #expect(pointer[0]?["k"] as? String == "v")
        }
        #expect(value?["k"] as? String == "v")
        #expect(AutoreleasingUnsafeMutablePointer<NSDictionary?>(nil as UnsafeMutablePointer<NSDictionary?>?) == nil)
    }

    /// Foundation and CoreGraphics both declare it; a file that imports UIKit sees both.
    @Test func rectContainsRect() {
        let outer = CGRect(x: 0, y: 0, width: 10, height: 10)
        #expect(outer.contains(CGRect(x: 1, y: 1, width: 2, height: 2)))
        #expect(!outer.contains(CGRect(x: 8, y: 8, width: 4, height: 4)))
    }

    @Test func localeCountryCode() {
        #expect(NSLocale(localeIdentifier: "en_US").countryCode == "US")
        #expect(NSLocale(localeIdentifier: "fr_CA").countryCode == "CA")
        #expect(NSLocale(localeIdentifier: "fr").countryCode == nil)
    }

    /// An asynchronous operation announces its state as iOS's do; in an `Operation` subclass the calls go to
    /// Foundation's own `willChangeValue(forKey:)` and `didChangeValue(forKey:)` (they were ambiguous).
    @Test func operationSubclassAnnouncesStateChanges() {
        final class Step: Operation, @unchecked Sendable {
            private var executing = false
            override var isExecuting: Bool {
                get { executing }
                set { willChangeValue(forKey: "isExecuting"); executing = newValue; didChangeValue(forKey: "isExecuting") }
            }
        }
        let step = Step()
        step.isExecuting = true
        #expect(step.isExecuting)
    }

    @Test @MainActor func readsHTMLAndPlainTextDocuments() throws {
        let html = Data("<p>Meet at <b>2</b> &amp; more</p><ul><li>Window</li></ul>".utf8)
        var attributes: NSDictionary? = nil
        let read = try withUnsafeMutablePointer(to: &attributes) { pointer in
            try NSAttributedString(
                data: html,
                options: [.documentType: NSAttributedString.DocumentType.html, .characterEncoding: String.Encoding.utf8.rawValue],
                documentAttributes: AutoreleasingUnsafeMutablePointer(pointer)
            )
        }
        #expect(read.string == "Meet at 2 & more\n\n\u{2022} Window")
        let bold = read.attribute(.font, at: (read.string as NSString).range(of: "2").location, effectiveRange: nil) as? UIFont
        #expect(bold?.fontDescriptor.symbolicTraits.contains(.traitBold) == true)
        #expect(attributes?[NSAttributedString.DocumentAttributeKey.documentType.rawValue] as? String == "NSHTML")

        let plain = try NSAttributedString(data: Data("<not a tag".utf8), options: [.documentType: NSAttributedString.DocumentType.plain], documentAttributes: nil)
        #expect(plain.string == "<not a tag")
        #expect(try NSAttributedString(data: Data("Hello".utf8), documentAttributes: nil).string == "Hello")
        #expect(throws: CocoaError.self) {
            try NSAttributedString(data: Data("{\\rtf1 x}".utf8), documentAttributes: nil)
        }
    }

    @Test @MainActor func readsADocumentFromAFileInItsEncoding() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("document-\(UUID().uuidString).txt")
        defer { try? FileManager.default.removeItem(at: url) }
        try #require("caf\u{E9}".data(using: .utf16LittleEndian)).write(to: url)
        var attributes: NSDictionary? = nil
        let read = try withUnsafeMutablePointer(to: &attributes) { pointer in
            try NSAttributedString(
                url: url,
                options: [.documentType: NSAttributedString.DocumentType.plain, .characterEncoding: Int(String.Encoding.utf16LittleEndian.rawValue)],
                documentAttributes: AutoreleasingUnsafeMutablePointer(pointer)
            )
        }
        #expect(read.string == "caf\u{E9}")
        #expect(attributes?[NSAttributedString.DocumentAttributeKey.documentType.rawValue] as? String == "NSPlainText")
        #expect(attributes?[NSAttributedString.DocumentAttributeKey.characterEncoding.rawValue] as? UInt == String.Encoding.utf16LittleEndian.rawValue)
        // Without a type, leading whitespace before a tag still makes it HTML.
        let html = try NSAttributedString(data: Data("  <p>Hi</p>".utf8), documentAttributes: nil)
        #expect(html.string == "Hi")
        // Bytes that aren't in the encoding throw.
        #expect(throws: CocoaError.self) {
            try NSAttributedString(data: Data([0xFF, 0xFE, 0xFD]), options: [.characterEncoding: String.Encoding.utf8.rawValue], documentAttributes: nil)
        }
    }
}

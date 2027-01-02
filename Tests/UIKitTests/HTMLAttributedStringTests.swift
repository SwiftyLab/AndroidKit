import Testing
import Foundation
@_spi(AndroidKit) @testable import UIKit
@_spi(AndroidKit) @testable import WebKit

// WebKit's HTML loading of attributed strings, over UIKit's HTML reader.
extension SharedStateTests {
@MainActor @Suite struct HTMLAttributedStringTests {
    @Test func readsHTMLFromAStringDataAndAFile() async throws {
        let (text, attributes) = try await NSAttributedString.fromHTML("<p>Hello <b>there</b></p>")
        #expect(text.string.contains("Hello there"))
        #expect(attributes[.documentType] as? NSAttributedString.DocumentType == .html)
        let (fromData, _) = try await NSAttributedString.fromHTML(Data("<i>Data</i>".utf8))
        #expect(fromData.string.contains("Data"))
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("page-\(UUID().uuidString).html")
        try "<h1>File</h1>".write(to: file, atomically: true, encoding: .utf8)
        let (fromFile, _) = try await NSAttributedString.fromHTML(fileURL: file)
        #expect(fromFile.string.contains("File"))
        #expect(NSAttributedString.DocumentReadingOptionKey.readAccessURL.rawValue == "ReadAccessURL")

        let delivered = await withCheckedContinuation { continuation in
            NSAttributedString.loadFromHTML(string: "<u>Later</u>") { string, _, error in
                continuation.resume(returning: string?.string ?? "error \(String(describing: error))")
            }
        }
        #expect(delivered.contains("Later"))
    }
}
}

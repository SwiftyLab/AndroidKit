import Testing
@testable import UIKit

/// Foundation on Linux and Android compares attribute values through CoreFoundation, which halts on Swift
/// objects it mistakes for CF types (see `_cfSwiftObjectHeader`).
@Suite struct AttributedStringTests {
    /// The CF type ID CoreFoundation reads from the word after the object's header.
    private func cfTypeID(_ object: AnyObject) -> UInt64 {
        (Unmanaged.passUnretained(object).toOpaque().load(fromByteOffset: 16, as: UInt64.self) >> 8) & 0x3FF
    }

    @Test func attributeValueClassesCarryTheCFHeader() {
        let objects: [AnyObject] = [UIColor.red, UIColor.label, UIFont.systemFont(ofSize: 12), UIImage(),
                                    NSParagraphStyle(), NSMutableParagraphStyle(), NSShadow()]
        for object in objects { #expect(cfTypeID(object) == 0x3FF, "\(type(of: object))") }
    }

    @Test func appendingRunsWithUIKitValuesMergesEqualNeighbours() {
        let text = NSMutableAttributedString(string: "Rendered with ", attributes: [
            .font: UIFont.systemFont(ofSize: 20), .foregroundColor: UIColor.red,
        ])
        text.append(NSAttributedString(string: "FreeType", attributes: [
            .font: UIFont.boldSystemFont(ofSize: 20), .foregroundColor: UIColor.blue,
        ]))
        text.append(NSAttributedString(string: " and ", attributes: [
            .font: UIFont.systemFont(ofSize: 20), .foregroundColor: UIColor.red,
        ]))
        text.append(NSAttributedString(string: "shaped", attributes: [
            .font: UIFont.systemFont(ofSize: 20), .foregroundColor: UIColor.red,
            .paragraphStyle: NSParagraphStyle.default, .shadow: NSShadow(),
        ]))
        text.append(NSAttributedString(string: " text", attributes: [
            .font: UIFont.systemFont(ofSize: 20), .foregroundColor: UIColor(red: 1, green: 0, blue: 0, alpha: 1),
        ]))
        var runs = 0
        text.enumerateAttributes(in: NSRange(location: 0, length: text.length)) { _, _, _ in runs += 1 }
        #expect(runs == 5)
    }
}

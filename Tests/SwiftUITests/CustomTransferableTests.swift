import Foundation
import Testing
import UniformTypeIdentifiers
@testable import SwiftUI

private struct Recipe: Codable, Equatable, Transferable {
    var name: String
    var minutes: Int

    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .json)
        ProxyRepresentation(exporting: \.name)
    }
}

private struct Sketch: Equatable, Transferable {
    var strokes: [UInt8]

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(contentType: .png, exporting: { Data($0.strokes) }, importing: { Sketch(strokes: [UInt8]($0)) })
            .suggestedFileName("Sketch.png")
    }
}

private struct Recording: Transferable {
    var file: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .audio) { SentTransferredFile($0.file) } importing: { Recording(file: $0.file) }
    }
}

private struct Tag: Transferable {
    var label: String

    static var transferRepresentation: some TransferRepresentation {
        ProxyRepresentation(exporting: { (tag: Tag) in tag.label }, importing: { (label: String) in Tag(label: label) })
    }
}

@Suite struct CustomTransferableTests {
    private func temporaryDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    @Test func codableValuesExportAsJSONAndComeBack() async throws {
        let soup = Recipe(name: "Soup", minutes: 20)
        #expect(Recipe.exportedContentTypes() == [.json, .utf8PlainText, .plainText])
        let json = try await soup.exported(as: .json)
        #expect(try JSONDecoder().decode(Recipe.self, from: json) == soup)
        #expect(try await Recipe(importing: json, contentType: .json) == soup)
        // The proxy exports the name as text.
        #expect(String(decoding: try await soup.exported(as: .plainText), as: UTF8.self) == "Soup")
    }

    @Test func dataRepresentationsRoundTripUnderTheirSuggestedName() async throws {
        let sketch = Sketch(strokes: [1, 2, 3])
        let file = try await sketch.export(to: try temporaryDirectory(), contentType: nil)
        #expect(file.lastPathComponent == "Sketch.png")
        #expect(try Data(contentsOf: file) == Data([1, 2, 3]))
        #expect(try await Sketch(importing: file, contentType: nil) == sketch)
    }

    @Test func fileRepresentationsHandOverTheirFileUnderItsName() async throws {
        let source = try temporaryDirectory().appendingPathComponent("Interview.m4a")
        try Data([9, 8, 7]).write(to: source)
        let exported = try await Recording(file: source).export(to: try temporaryDirectory(), contentType: .audio)
        #expect(exported.lastPathComponent == "Interview.m4a")
        #expect(try Data(contentsOf: exported) == Data([9, 8, 7]))
        let imported = try await Recording(importing: exported, contentType: .audio)
        #expect(imported.file == exported)
        // Bare data reaches the importer as a file.
        let fromData = try await Recording(importing: Data([5]), contentType: .audio)
        #expect(try Data(contentsOf: fromData.file) == Data([5]))
    }

    @Test func proxiesTransferAsTheirProxysTypes() async throws {
        #expect(Tag.exportedContentTypes() == String.exportedContentTypes())
        #expect(String(decoding: try await Tag(label: "urgent").exported(as: .utf8PlainText), as: UTF8.self) == "urgent")
        #expect(try await Tag(importing: Data("later".utf8), contentType: .plainText).label == "later")
    }
}

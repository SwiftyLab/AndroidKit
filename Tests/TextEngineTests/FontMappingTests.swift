#if os(Linux)
import Foundation
import Testing
@testable import TextEngine

private let textFontPath = ["build/fonts/Roboto-Regular.ttf", "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"]
    .first { FileManager.default.fileExists(atPath: $0) }

/// Opening a font maps its file instead of reading all of it: the fallback search opens fonts of tens of megabytes.
@Suite struct FontMappingTests {
    @Test(.enabled(if: textFontPath != nil))
    func openingAFontMapsItsFile() throws {
        // A copy, so no other test's face maps the same file.
        let copy = FileManager.default.temporaryDirectory.appendingPathComponent("mapped-\(UUID().uuidString).ttf")
        try FileManager.default.copyItem(atPath: try #require(textFontPath), toPath: copy.path)
        defer { try? FileManager.default.removeItem(at: copy) }
        let face = try #require(FontFace(path: copy.path))
        let maps = try memoryMaps()
        #expect(maps.contains(copy.lastPathComponent))
        #expect(face.hasGlyph(for: "a"))
    }

    /// The process's memory mappings. They're read a page at a time, and Foundation's whole-file reads stop after
    /// the first page, so they'd miss the font whenever enough other mappings come before it.
    private func memoryMaps() throws -> String {
        let file = try #require(fopen("/proc/self/maps", "r"))
        defer { fclose(file) }
        var bytes: [UInt8] = [], page = [UInt8](repeating: 0, count: 4096)
        while case let count = fread(&page, 1, page.count, file), count > 0 { bytes += page[..<count] }
        return String(decoding: bytes, as: UTF8.self)
    }
}
#endif

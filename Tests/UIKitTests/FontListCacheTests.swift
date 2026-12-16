import Foundation
import Testing
@testable import UIKitPlatform

/// The system font list kept between launches, so a cold start doesn't open every installed font.
@Suite struct FontListCacheTests {
    private let folder: URL
    private let fonts: [FontFile]

    init() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("fonts-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let a = folder.appendingPathComponent("A-Regular.ttf").path, b = folder.appendingPathComponent("B é.ttc").path
        for path in [a, b] { try Data([0]).write(to: URL(fileURLWithPath: path)) }
        fonts = [
            FontFile(path: a),
            FontFile(path: a, weight: 700, italic: true, axes: [.init(tag: 0x7767_6874, value: 700), .init(tag: 0x7764_7468, value: 87.3)]),
            FontFile(path: b, index: 2, locales: "ja-Jpan,zh-Hant"),
            FontFile(path: b, index: 3, locales: ""),
        ]
    }

    private var file: String { folder.appendingPathComponent("list").path }

    /// What the cache returns, and whether it had to enumerate.
    private func read(key: String = "build 1") -> (fonts: [FontFile], enumerated: Bool) {
        var enumerated = false
        let result = FontListCache(path: file, key: key).fonts { enumerated = true; return fonts }
        return (result, enumerated)
    }

    @Test func secondReadDoesntEnumerate() {
        defer { try? FileManager.default.removeItem(at: folder) }
        let first = read(), second = read()
        #expect(first.enumerated && first.fonts == fonts)
        #expect(!second.enumerated && second.fonts == fonts)
    }

    @Test func anotherSystemBuildEnumeratesAgain() {
        defer { try? FileManager.default.removeItem(at: folder) }
        _ = read()
        #expect(read(key: "build 2").enumerated)
        #expect(!read(key: "build 2").enumerated)
        #expect(read().enumerated)
    }

    @Test func aFontThatIsGoneEnumeratesAgain() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        _ = read()
        try FileManager.default.removeItem(atPath: fonts[2].path)
        #expect(read().enumerated)
    }

    @Test func aDamagedListEnumeratesAgain() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        _ = read()
        let whole = try Data(contentsOf: URL(fileURLWithPath: file))
        for length in [0, 5, whole.count / 2, whole.count - 1] {
            try whole.prefix(length).write(to: URL(fileURLWithPath: file))
            let damaged = read()
            #expect(damaged.enumerated && damaged.fonts == fonts, "\(length) bytes")
        }
    }

    @Test func anUnwritablePlaceStillGivesTheFonts() {
        defer { try? FileManager.default.removeItem(at: folder) }
        let cache = FontListCache(path: "/nonexistent/list", key: "k")
        #expect(cache.fonts { fonts } == fonts)
    }

    @Test func anEmptyListIsntKept() {
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(FontListCache(path: file, key: "build 1").fonts { [] }.isEmpty)
        #expect(read().enumerated)
    }
}

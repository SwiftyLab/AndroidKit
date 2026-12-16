import CFreeType
import Foundation
import Rasterizer
import Testing
@testable import TextEngine

/// Fonts used from many threads at once, compared with the same work done on one thread.

private let robotoPath = [ProcessInfo.processInfo.environment["TEXTENGINE_VARIABLE_FONT"], "build/fonts/Roboto-Regular.ttf",
                          "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"]
    .compactMap { $0 }.first { FileManager.default.fileExists(atPath: $0) }
private let emojiPath = [ProcessInfo.processInfo.environment["TEXTENGINE_EMOJI_FONT"], "build/fonts/NotoColorEmoji.ttf"]
    .compactMap { $0 }.first { FileManager.default.fileExists(atPath: $0) }

private final class Crew<T>: @unchecked Sendable {
    let gate = NSCondition()
    var waiting = 0
    var results: [Int: T] = [:]
    let body: (Int) -> T
    init(_ body: @escaping (Int) -> T) { self.body = body }
}

/// Runs `body` on `count` threads that start together, and returns what each made.
private func onThreads<T>(_ count: Int, _ body: @escaping (Int) -> T) -> [T] {
    let crew = Crew(body), group = DispatchGroup()
    for i in 0..<count {
        group.enter()
        let thread = Thread {
            crew.gate.lock()
            crew.waiting += 1
            if crew.waiting == count { crew.gate.broadcast() }
            while crew.waiting < count { crew.gate.wait() }
            crew.gate.unlock()
            let result = crew.body(i)
            crew.gate.lock()
            crew.results[i] = result
            crew.gate.unlock()
            group.leave()
        }
        thread.stackSize = 4 << 20
        thread.start()
    }
    group.wait()
    return (0..<count).map { crew.results[$0]! }
}

@Suite(.serialized) struct FontConcurrencyTests {
    private struct Glyph: Equatable {
        var width, height, left, top: Int
        var coverage: [UInt8]
        var color: [UInt8]?
        init(_ i: GlyphImage) {
            width = i.width; height = i.height; left = i.left; top = i.top; coverage = i.coverage; color = i.color?.pixels
        }
    }

    private struct Run: Equatable {
        var path: String
        var variations: [FontVariation]
        var size: Float
        var glyphs: [UInt32]
        var positions: [SIMD2<Float>]
    }

    private func images(_ face: FontFace, size: Float) -> [Glyph] {
        "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789&@%".unicodeScalars.enumerated().map { i, s in
            Glyph(face.image(glyph: face.glyph(for: s), pixelSize: size, subpixel: Float(i % 4) / 4))
        }
    }

    private func runs(_ layout: TextLayout) -> [Run] {
        layout.lines.flatMap(\.runs).map {
            Run(path: $0.face.path, variations: $0.face.variations, size: $0.size, glyphs: $0.glyphs, positions: $0.positions)
        }
    }

    @Test(.enabled(if: robotoPath != nil))
    func oneFaceAtManySizes() throws {
        let path = try #require(robotoPath)
        let sizes = (0..<8).map { Float(11 + $0 * 5) }
        let alone = try #require(FontFace(path: path))
        let expected = sizes.map { images(alone, size: $0) }
        for _ in 0..<12 {
            let face = try #require(FontFace(path: path))
            let made = onThreads(sizes.count) { images(face, size: sizes[$0]) }
            for (a, b) in zip(made, expected) { #expect(a == b) }
        }
    }

    @Test(.enabled(if: robotoPath != nil))
    func oneFaceShapesMeasuresAndOutlines() throws {
        let path = try #require(robotoPath)
        struct Result: Equatable {
            var runs: [Run]
            var outlines: [Int]
            var axes: [FontFace.Axis]
            var metrics: FontMetrics
            var isColor: Bool
        }
        let texts = ["AVATAR To. Ty, fi ffl", "The quick brown fox", "0123 456.789", "r\u{e9}sum\u{e9} na\u{ef}ve",
                     "\u{416}\u{443}\u{43a} \u{434}\u{43e}\u{43c}", "\u{3b1}\u{3b2}\u{3b3}", "WAVE wave", "e\u{301}x"]
        func work(_ face: FontFace, _ i: Int) -> Result {
            let layout = TextLayout.make([TextSpan(text: texts[i], face: face, size: Float(10 + i))], width: 60)
            return Result(runs: runs(layout), outlines: texts[i].unicodeScalars.map { face.outline(glyph: face.glyph(for: $0)).elements.count },
                          axes: face.axes, metrics: face.metrics(size: Float(10 + i)), isColor: face.hasColorGlyphs)
        }
        let alone = try #require(FontFace(path: path, variations: [FontVariation("wght", 620)]))
        let expected = texts.indices.map { work(alone, $0) }
        for _ in 0..<30 {
            let face = try #require(FontFace(path: path, variations: [FontVariation("wght", 620)]))
            let made = onThreads(texts.count) { i in (0..<4).map { _ in work(face, i) } }
            for (a, b) in zip(made, expected) { #expect(a.allSatisfy { $0 == b }) }
        }
    }

    @Test(.enabled(if: robotoPath != nil && emojiPath != nil))
    func oneCollectionFindsFacesAndFallbacks() throws {
        let roboto = try #require(robotoPath), emoji = try #require(emojiPath)
        func collection() -> FontCollection {
            FontCollection(sources: [FontSource(path: roboto, family: "Roboto"), FontSource(path: "/no/such/font.ttf", family: "Missing"),
                                     FontSource(path: emoji, family: "Noto Color Emoji")])
        }
        func work(_ fonts: FontCollection, _ i: Int) -> [Run] {
            var made: [Run] = []
            for step in 0..<8 {
                guard let face = fonts.face(family: step % 3 == 0 ? "Missing" : "Roboto", weight: 100 + (i + step) % 8 * 100) else { continue }
                // A different emoji each time, so the fallback caches keep growing.
                let text = "Hi \(UnicodeScalar(0x1F600 + UInt32(i * 8 + step))!) 1\u{FE0F}\u{20E3} \u{2640}"
                made += runs(TextLayout.make([TextSpan(text: text, face: face, size: 20)], fonts: fonts))
            }
            return made
        }
        let alone = collection()
        let expected = (0..<8).map { work(alone, $0) }
        for _ in 0..<12 {
            let fonts = collection()
            let made = onThreads(8) { (runs: work(fonts, $0), face: fonts.face(family: "Roboto", weight: 400)) }
            for (a, b) in zip(made, expected) { #expect(a.runs == b) }
            // Everyone gets the same face: layouts compare faces by identity.
            let first = made[0].face
            #expect(first != nil && made.allSatisfy { $0.face === first })
        }
    }

    /// Glyphs are looked up in HarfBuzz (which threads can share), not in FreeType: both must agree.
    @Test(arguments: [robotoPath, emojiPath].compactMap { $0 })
    func glyphLookupsMatchFreeTypes(path: String) throws {
        let face = try #require(FontFace(path: path))
        var found = 0
        for value in UInt32(0)..<0x20000 {
            guard let scalar = UnicodeScalar(value) else { continue }
            let glyph = face.glyph(for: scalar)
            if glyph != UInt32(FT_Get_Char_Index(face.ftFace, FT_ULong(value))) {
                Issue.record("U+\(String(value, radix: 16)): \(glyph)")
            }
            if glyph != 0 { found += 1 }
        }
        #expect(found > 100)
    }

    @Test(.enabled(if: emojiPath != nil))
    func oneEmojiFacePaintsInColor() throws {
        let path = try #require(emojiPath)
        func work(_ face: FontFace, _ i: Int) -> [Glyph] {
            (0..<40).map { step in
                let scalar = UnicodeScalar(0x1F600 + UInt32((i * 5 + step) % 64))!
                let color = Color(r: Float(i % 3) / 2, g: 0.5, b: 0, a: 1)
                return Glyph(face.image(glyph: face.glyph(for: scalar), pixelSize: Float(5 + i % 4), foreground: color))
            }
        }
        let alone = try #require(FontFace(path: path))
        let expected = (0..<8).map { work(alone, $0) }
        #expect(expected.joined().allSatisfy { $0.color != nil })
        for _ in 0..<40 {
            let face = try #require(FontFace(path: path))
            let made = onThreads(8) { work(face, $0) }
            for (a, b) in zip(made, expected) { #expect(a == b) }
        }
    }
}

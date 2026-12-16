import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
/// The cost of drawing text into a large canvas, as a long label or text view does.
@MainActor @Suite(.serialized) struct TextDrawingPerformanceTests {
    /// Each glyph is added to its color's coverage mask, which is as big as the canvas. Copying the mask for every
    /// glyph took a long text view seconds on the main thread ("isn't responding"); added in place, the canvas is
    /// paid for once, so a thousand glyphs cost about as much as one.
    @Test func manyGlyphsDontEachPayForTheCanvas() {
        useTestFonts()
        let attributes: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 12), .foregroundColor: UIColor.red]
        let canvas = CGRect(x: 0, y: 0, width: 1600, height: 1600)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        func time(_ text: String) -> Duration {
            let string = NSAttributedString(string: text, attributes: attributes)
            return ContinuousClock().measure {
                _ = UIGraphicsImageRenderer(bounds: canvas, format: format).image { _ in string.draw(in: canvas) }
            }
        }
        let long = String(repeating: "abcde fghij ", count: 84)
        _ = time(long)  // Opens the font and fills the glyph cache.
        // The best of a few, so another process taking the CPU doesn't count.
        let one = (0..<3).map { _ in time("a") }.min()!
        let many = (0..<3).map { _ in time(long) }.min()!
        #expect(many < one * 8, "\(many) for \(long.count) characters, \(one) for one")
    }
}
}

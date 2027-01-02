import CoreFoundation
import CoreText
import Foundation
import QuartzCore
import Testing
@testable import UIKit

extension SharedStateTests {
    @Suite struct BridgedLabelArchiveTests {
        private final class LabelDecoder: NSCoder {
            override var allowsKeyedCoding: Bool { true }

            override func decodeObject(forKey key: String) -> Any? {
                switch key {
                case "frame": return ImportedValue(value: "{{5, 8}, {160, 44}}")
                case "typeface": return ImportedValue(value: "AbsentLabelFamily")
                default: return nil
                }
            }
        }

        @MainActor @Test func aDecodedLabelRetainsItsFrameAndDrawsWithAFallbackFont() throws {
            useTestFonts()
            let previous = _CTTextEngines.current
            defer { _CTTextEngines.current = previous }
            _UIKitTextEngine.install()

            let decoder = LabelDecoder()
            let label = CATextLayer()
            label.frame = decoder.decodeCGRect(forKey: "frame")
            try #require(label.frame == CGRect(x: 5, y: 8, width: 160, height: 44))
            label.font = decoder.decodeObject(forKey: "typeface")
            label.fontSize = 17
            label.string = "Next stop"
            let renderer = UIGraphicsImageRenderer(size: label.bounds.size)
            let restored = renderer.image { label.draw(in: $0.cgContext) }
            label.font = nil
            let fallback = renderer.image { label.draw(in: $0.cgContext) }
            let clear = renderer.image { _ in }
            #expect(restored.pngData() == fallback.pngData())
            #expect(restored.pngData() != clear.pngData())
        }
    }
}

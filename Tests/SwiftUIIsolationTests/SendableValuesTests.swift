// Swift 6 checks that colors and fonts are Sendable, as on iOS: apps keep them in `Sendable` values, in global
// constants, and pass them to other tasks. This target is in the Swift 6 language mode on purpose: in the Swift 5
// mode a missing conformance is only a warning.
import SwiftUI
import Testing

/// A theme as apps write them: a `Sendable` value with a color and a font.
private struct Theme: Sendable {
    var tint: UIColor
    var body: UIFont
}

/// Global constants must be `Sendable` in Swift 6.
private let accent = UIColor.systemPink
private let caption = UIFont.systemFont(ofSize: 12)

@Suite struct SendableValuesTests {
    @Test func colorsAndFontsCrossToAnotherTask() async {
        let theme = Theme(tint: accent, body: caption)
        let size = await Task.detached { theme.body.pointSize * theme.tint.cgColor.alpha }.value
        #expect(size == 12)
    }
}

import Foundation
import Testing
@testable import UIKit
import UIKitPlatform

/// A text view subclass as apps write them: it overrides the two designated initializers, so it inherits
/// `init(frame:)` and `init()`, as on iOS.
private final class SetUpTextView: UITextView {
    var didSetUp = false

    override init(frame: CGRect, textContainer: NSTextContainer?) {
        super.init(frame: frame, textContainer: textContainer)
        didSetUp = true
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        didSetUp = true
    }
}

/// Colors and fonts are Sendable, as on iOS, so they can be held in `Sendable` values and static constants.
private enum Style: Sendable {
    case tinted(UIColor)
    case font(UIFont)
}

private struct Palette: Sendable {
    static let colors: [UIColor] = [.red, .blue]
    static let fonts: [UIFont.TextStyle: UIFont] = [.body: .systemFont(ofSize: 17)]
}

@MainActor @Suite struct TextViewInitAndAttributesTests {
    @Test func textViewSubclassInheritsConvenienceInitializers() {
        let plain = SetUpTextView()
        #expect(plain.didSetUp)
        let framed = SetUpTextView(frame: CGRect(x: 0, y: 0, width: 100, height: 40))
        #expect(framed.didSetUp)
        #expect(framed.frame.width == 100)
        // `init(frame:)` still makes a working text view.
        let view = UITextView(frame: CGRect(x: 0, y: 0, width: 120, height: 40))
        view.text = "Hello"
        #expect(view.textStorage.string == "Hello")
        #expect(view.textContainer.size.width > 0)
    }

    @Test func underlineAndStrikethroughStylesAreUIKitAttributes() throws {
        var text = AttributedString("Read the terms")
        let terms = try #require(text.range(of: "terms"))
        text[terms][AttributeScopes.UIKitAttributes.UnderlineStyleAttribute.self] = .single
        text[terms][AttributeScopes.UIKitAttributes.StrikethroughStyleAttribute.self] = .double
        let run = try #require(text.runs.first { $0.range == terms })
        #expect(run.uiKit.underlineStyle == .single)
        let ns = _UIKitAttributedText.nsAttributedString(text, defaults: [:])
        let location = (ns.string as NSString).range(of: "terms").location
        #expect(ns.attribute(.underlineStyle, at: location, effectiveRange: nil) as? Int == NSUnderlineStyle.single.rawValue)
        #expect(ns.attribute(.strikethroughStyle, at: location, effectiveRange: nil) as? Int == NSUnderlineStyle.double.rawValue)
        #expect(ns.attribute(.underlineStyle, at: 0, effectiveRange: nil) == nil)
        let container = _UIKitAttributedText.container([.underlineStyle: NSUnderlineStyle.thick.rawValue])
        #expect(container[AttributeScopes.UIKitAttributes.UnderlineStyleAttribute.self] == .thick)
    }

    @Test func colorsAndFontsAreSendable() async {
        let style = Style.tinted(.systemPink)
        let font = Style.font(.systemFont(ofSize: 12))
        let size = await Task.detached { () -> CGFloat in
            guard case .tinted(let color) = style, case .font(let f) = font else { return 0 }
            return color.cgColor.alpha * f.pointSize
        }.value
        #expect(size == 12)
        #expect(Palette.colors.count == 2)
        #expect(Palette.fonts[.body]?.pointSize == 17)
    }
}

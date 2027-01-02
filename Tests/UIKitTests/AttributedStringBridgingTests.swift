import Foundation
import Testing
@testable import UIKit

/// `AttributedString` and `NSAttributedString` conversions, Markdown, `NSRange` conversions and `NSHashTable`,
/// which swift-corelibs-foundation lacks.
@Suite struct AttributedStringBridgingTests {
    @Test func nsAttributedStringBecomesAttributedStringWithUIKitAttributes() throws {
        let font = UIFont.boldSystemFont(ofSize: 17)
        let text = NSMutableAttributedString(string: "Hello ", attributes: [.font: font, .foregroundColor: UIColor.red])
        text.append(NSAttributedString(string: "link", attributes: [
            .link: URL(string: "https://example.com")!, .underlineStyle: NSUnderlineStyle.single.rawValue, .kern: 2.0,
        ]))
        let converted = AttributedString(text)
        #expect(String(converted.characters) == "Hello link")
        let runs = Array(converted.runs)
        #expect(runs.count == 2)
        #expect(runs[0].uiKit.font == font)
        #expect(runs[0].uiKit.foregroundColor == UIColor.red)
        #expect(runs[1].link == URL(string: "https://example.com"))
        #expect(runs[1].uiKit.underlineStyle == .single)
        #expect(runs[1].uiKit.kern == 2)
    }

    @Test func attributedStringBecomesNSAttributedString() {
        var text = AttributedString("Bold")
        text.uiKit.font = UIFont.boldSystemFont(ofSize: 12)
        var tail = AttributedString(" tail")
        tail.link = URL(string: "https://example.com/tail")
        tail.inlinePresentationIntent = .emphasized
        text.append(tail)
        let converted = NSAttributedString(text)
        #expect(converted.string == "Bold tail")
        #expect(converted.attribute(.font, at: 0, effectiveRange: nil) as? UIFont == UIFont.boldSystemFont(ofSize: 12))
        #expect(converted.attribute(.link, at: 5, effectiveRange: nil) as? URL == URL(string: "https://example.com/tail"))
        // And back, keeping the intent.
        let back = AttributedString(converted)
        #expect(back.runs.last?.inlinePresentationIntent == .emphasized)
        // Mutable strings take the same initializer.
        #expect(NSMutableAttributedString(text).string == "Bold tail")
    }

    @Test func everyUIKitAttributeCrossesOverWhateverTypeHoldsItsNumber() throws {
        // Code written for iOS stores numbers as Int, Double, Float or NSNumber, and styles as raw values or as
        // the style itself; each becomes the scope's typed attribute.
        let text = NSAttributedString(string: "styled", attributes: [
            .kern: 2,
            .tracking: Float(1.5),
            .baselineOffset: NSNumber(value: 3),
            .underlineStyle: NSNumber(value: NSUnderlineStyle.thick.rawValue),
            .underlineColor: UIColor.blue,
            .strikethroughStyle: NSUnderlineStyle.double,
            .strikethroughColor: UIColor.green,
        ])
        let run = try #require(AttributedString(text).runs.first)
        #expect(run.uiKit.kern == 2)
        #expect(run.uiKit.tracking == 1.5)
        #expect(run.uiKit.baselineOffset == 3)
        #expect(run.uiKit.underlineStyle == .thick)
        #expect(run.uiKit.underlineColor == UIColor.blue)
        #expect(run.uiKit.strikethroughStyle == .double)
        #expect(run.uiKit.strikethroughColor == UIColor.green)
        // And back, with the styles as raw values, as iOS stores them.
        let back = NSAttributedString(AttributedString(text))
        #expect(back.attribute(.underlineStyle, at: 0, effectiveRange: nil) as? Int == NSUnderlineStyle.thick.rawValue)
        #expect(back.attribute(.strikethroughStyle, at: 0, effectiveRange: nil) as? Int == NSUnderlineStyle.double.rawValue)
        #expect(back.attribute(.strikethroughColor, at: 0, effectiveRange: nil) as? UIColor == UIColor.green)
    }

    @Test func scopedConversionsKeepTheUIKitAttributes() throws {
        let text = NSAttributedString(string: "scoped", attributes: [.foregroundColor: UIColor.red, .kern: 1.0])
        let byKeyPath = try AttributedString(text, including: \.uiKit)
        let byType = try AttributedString(text, including: AttributeScopes.UIKitAttributes.self)
        #expect(byKeyPath.runs.first?.uiKit.foregroundColor == UIColor.red)
        #expect(byType.runs.first?.uiKit.kern == 1)
        let ns = try NSAttributedString(byKeyPath, including: \.uiKit)
        let nsByType = try NSAttributedString(byType, including: AttributeScopes.UIKitAttributes.self)
        #expect(ns.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? UIColor == UIColor.red)
        #expect(nsByType.string == "scoped")
    }

    @Test func markdownGivesIntentsAndLinks() throws {
        let text = try AttributedString(markdown: "Plain **strong** *em* `code` ~~gone~~ [site](https://example.com) \\*x\\*")
        #expect(String(text.characters) == "Plain strong em code gone site *x*")
        func intent(of word: String) -> InlinePresentationIntent? {
            text.runs.first { String(text[$0.range].characters) == word }?.inlinePresentationIntent
        }
        #expect(intent(of: "strong") == .stronglyEmphasized)
        #expect(intent(of: "em") == .emphasized)
        #expect(intent(of: "code") == .code)
        #expect(intent(of: "gone") == .strikethrough)
        #expect(text.runs.first { String(text[$0.range].characters) == "site" }?.link == URL(string: "https://example.com"))
    }

    @Test func markdownWhitespaceFollowsTheSyntaxOption() throws {
        let collapsed = try AttributedString(markdown: "a\n  b", options: .init(interpretedSyntax: .inlineOnly))
        #expect(String(collapsed.characters) == "a b")
        let kept = try AttributedString(markdown: "a\n  b", options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))
        #expect(String(kept.characters) == "a\n  b")
        // Unmatched markers and intraword underscores stay as text.
        let literal = try AttributedString(markdown: "2 * 3 and snake_case_name")
        #expect(String(literal.characters) == "2 * 3 and snake_case_name")
    }

    @Test func nsRangesConvertWithUTF16Offsets() throws {
        let text = AttributedString("👋 hi there")
        let range = try #require(text.range(of: "hi"))
        let nsRange = NSRange(range, in: text)
        #expect(nsRange.location == 3 && nsRange.length == 2)
        let back = try #require(Range<AttributedString.Index>(nsRange, in: text))
        #expect(String(text[back].characters) == "hi")
        #expect(Range<AttributedString.Index>(NSRange(location: 20, length: 1), in: text) == nil)
    }

    @Test func weakHashTableDropsDeallocatedMembers() {
        final class Member {}
        let table = NSHashTable<Member>.weakObjects()
        var member: Member? = Member()
        let kept = Member()
        table.add(member)
        table.add(kept)
        table.add(kept)
        #expect(table.count == 2)
        #expect(table.contains(kept))
        member = nil
        #expect(table.count == 1)
        #expect(table.allObjects.first === kept)
        table.remove(kept)
        #expect(table.count == 0)
    }

    @Test func strongHashTableComparesObjectsWithIsEqual() {
        let table = NSHashTable<NSString>(options: [])
        table.add(NSString(string: "a"))
        table.add(NSString(string: "a"))
        #expect(table.count == 1)
        let identity = NSHashTable<NSString>(options: .objectPointerPersonality)
        identity.add(NSString(string: "a"))
        identity.add(NSString(string: "a"))
        #expect(identity.count == 2)
    }

    @Test func barMinimizationIsSettable() {
        var minimization = UIBarMinimization()
        minimization.minimizationBehavior = .never
        minimization.restorationBehavior = .atScrollEdge
        minimization.safeAreaAdjustment = .disabled
        #expect(minimization.minimizationBehavior == .never)
        #expect(minimization.restorationBehavior == .atScrollEdge)
        #expect(minimization.safeAreaAdjustment == .disabled)
        #expect(minimization != UIBarMinimization())
    }

    @Test func rectContainsIsFoundations() {
        // A copy in CoreGraphics made this call ambiguous.
        let outer = CGRect(x: 0, y: 0, width: 10, height: 10)
        #expect(outer.contains(CGRect(x: 1, y: 1, width: 2, height: 2)))
        #expect(!outer.contains(CGRect(x: 9, y: 9, width: 2, height: 2)))
    }

    @Test func strokedOutlineCoversTheStroke() {
        let line = CGMutablePath()
        line.move(to: CGPoint(x: 0, y: 10))
        line.addLine(to: CGPoint(x: 20, y: 10))
        let outline = line.copy(strokingWithWidth: 4, lineCap: .butt, lineJoin: .miter, miterLimit: 10)
        #expect(outline.contains(CGPoint(x: 10, y: 11.5)))
        #expect(!outline.contains(CGPoint(x: 10, y: 13)))
        #expect(abs(outline.boundingBox.height - 4) < 0.01)
    }
}

import Foundation
import Testing
import TextEngine
import UIKitPlatform
@testable import SwiftUI
@testable import UIKit

/// A screen with a subtitle given as a `String` value, not a literal, and one given as `Text`.
private struct SubtitledByValue: View {
    let subtitle: String
    var body: some View {
        NavigationStack {
            VStack {
                Text("First").navigationSubtitle(subtitle)
            }
            .navigationTitle("Title")
        }
    }
}

private struct SubtitledByText: View {
    var body: some View {
        NavigationStack {
            Text("Body").navigationTitle("Title").navigationSubtitle(Text("From text"))
        }
    }
}

extension SwiftUISharedStateTests {
/// Overloads and behaviour that apps written for iOS rely on, each written the way it first failed to compile or
/// behaved differently from iOS.
@MainActor @Suite struct APIRegressionTests {
    @Test func buttonRoleAloneLabelsTheButton() {
        let hosted = Hosted(VStack {
            Button(role: .cancel) {}
            Button(role: .close) {}
            Button(role: .confirm) {}
            Button(role: .destructive) {}
        })
        for title in ["Cancel", "Close", "Done", "Delete"] {
            #expect(hosted.frame(of: title) != nil, "no \(title) button: \(hosted.texts)")
        }
    }

    @Test func textFieldTitledByAStringValueWithEditingCallbacks() throws {
        // A title held in a `String` (not a literal) picks the `StringProtocol` overload.
        let title: String = "Search"
        let hosted = Hosted(TextField(title, text: .constant(""), onEditingChanged: { _ in }, onCommit: {}))
        let field = try #require(hosted.all(UITextField.self).first)
        #expect(field.placeholder == "Search")
    }

    @Test func textFieldWithAxisAndLabel() throws {
        let hosted = Hosted(TextField(text: .constant(""), prompt: Text("Notes"), axis: .vertical) { Text("Label") })
        let field = try #require(hosted.all(UITextField.self).first)
        #expect(field.placeholder == "Notes")
    }

    @Test func radialGradientFromStops() {
        let gradient = RadialGradient(
            stops: [.init(color: .red, location: 0), .init(color: .green, location: 0.25), .init(color: .blue, location: 1)],
            center: .center, startRadius: 0, endRadius: 10)
        guard case .gradient(let colors, let locations, _, _, .radial) = gradient._resolve(in: EnvironmentValues()) else {
            Issue.record("Not a radial gradient")
            return
        }
        #expect(colors.count == 3)
        #expect(locations == [0, 0.25, 1])
    }

    @Test func navigationSubtitleFromAStringValueAndFromText() async throws {
        func subtitle(_ view: some View) async throws -> String? {
            let hosted = Hosted(view)
            await hosted.settle()
            let navigation = try #require(hosted.controller.children.compactMap { $0 as? UINavigationController }.first)
            return navigation.viewControllers.first?.navigationItem.subtitle
        }
        #expect(try await subtitle(SubtitledByValue(subtitle: "From a value")) == "From a value")
        #expect(try await subtitle(SubtitledByText()) == "From text")
    }

    @Test func uiKitStrikethroughStyleStrikesText() {
        var text = AttributedString("gone")
        text.uiKit.strikethroughStyle = .single
        text.uiKit.strikethroughColor = .red
        let converted = Text.convert(text, style: TextStyle(font: .body, color: .black), environment: EnvironmentValues())
        #expect(converted.attribute(.strikethroughStyle, at: 0, effectiveRange: nil) as? Int == NSUnderlineStyle.single.rawValue)
        #expect(converted.attribute(.strikethroughColor, at: 0, effectiveRange: nil) as? UIColor == .red)
    }

    @Test func markdownStrikethroughKeepsTheRunsOwnStrikethroughColor() throws {
        // `~~gone~~` strikes the run, but a strikethrough color the run already has stays.
        var text = try AttributedString(markdown: "~~gone~~")
        text.uiKit.strikethroughStyle = .single
        text.uiKit.strikethroughColor = .red
        let converted = Text.convert(text, style: TextStyle(font: .body, color: .black), environment: EnvironmentValues())
        #expect(converted.attribute(.strikethroughStyle, at: 0, effectiveRange: nil) as? Int == NSUnderlineStyle.single.rawValue)
        #expect(converted.attribute(.strikethroughColor, at: 0, effectiveRange: nil) as? UIColor == .red)
    }

    @Test func lineSpacingKeepsAParagraphStyleTheTextAlreadyHas() throws {
        // Text's own runs have no paragraph style today, so this is checked on the helper: a paragraph style
        // already there keeps its settings (the label's alignment and line breaking don't replace them) and gains
        // the spacing. Runs without one get the label's alignment and line breaking.
        let own = NSMutableParagraphStyle()
        own.alignment = .right
        own.paragraphSpacing = 12
        own.lineBreakMode = .byClipping
        let text = NSMutableAttributedString(string: "Styled", attributes: [.paragraphStyle: own])
        text.append(NSAttributedString(string: " plain"))
        let spaced = TextNode.spacingLines(text, lineSpacing: 5, lineHeightMultiple: 1.5, alignment: .center,
                                            lineBreakMode: .byTruncatingTail)
        let first = try #require(spaced.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle)
        #expect(first.alignment == .right)
        #expect(first.paragraphSpacing == 12)
        #expect(first.lineBreakMode == .byClipping)
        #expect(first.lineSpacing == 5)
        #expect(first.lineHeightMultiple == 1.5)
        let second = try #require(spaced.attribute(.paragraphStyle, at: 8, effectiveRange: nil) as? NSParagraphStyle)
        #expect(second.alignment == .center)
        #expect(second.lineBreakMode == .byTruncatingTail)
        #expect(second.lineSpacing == 5)
        // The text's own style isn't changed.
        #expect(own.lineSpacing == 0)
    }

    @Test func markdownCodeIsMonospaced() throws {
        // Code runs take the monospaced system font. A bare Linux test host has no monospaced family, where that
        // font would be the system one, so a RobotoMono family is listed (it's never drawn with) to tell them apart.
        let saved = _Fonts._collection
        _Fonts._collection = FontCollection(
            sources: _Fonts.collection.sources + [FontSource(path: "/nonexistent/RobotoMono-Regular.ttf", family: "RobotoMono")])
        defer { _Fonts._collection = saved }
        let markdown = try AttributedString(markdown: "run `make`")
        let converted = Text.convert(markdown, style: TextStyle(font: .body, color: .black), environment: EnvironmentValues())
        let plain = try #require(converted.attribute(.font, at: 0, effectiveRange: nil) as? UIFont)
        let code = try #require(converted.attribute(.font, at: 4, effectiveRange: nil) as? UIFont)
        #expect(code._family == "RobotoMono")
        #expect(code.fontDescriptor.symbolicTraits.contains(.traitMonoSpace))
        #expect(plain._family != "RobotoMono")
        #expect(code.pointSize == plain.pointSize)
    }

    @Test func lineSpacingAloneReachesTheText() throws {
        let hosted = Hosted(Text("Two\nlines").lineSpacing(6))
        let label = try #require(hosted.all(_TextLabel.self).first)
        let style = try #require(label.attributedText?.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle)
        #expect(style.lineSpacing == 6)
        #expect(style.lineHeightMultiple == 0)
    }

    @Test func rowInsetsByEdgeAddUpAcrossModifiers() throws {
        // `.listRowInsets(.vertical, 0)` inside `.listRowInsets(.leading, 60)` keeps both: the row loses its
        // vertical insets, so the row after it moves up by both of them. The rows are taller than a list's
        // minimum row height, which would hide the difference.
        func secondRowY(_ first: some View) throws -> CGFloat {
            let hosted = Hosted(List { first; Text("Second") }.listStyle(.plain), size: CGSize(width: 320, height: 600))
            return try #require(hosted.frame(of: "Second")).minY
        }
        let both = try secondRowY(Text("First").frame(height: 60).listRowInsets(.vertical, 0).listRowInsets(.leading, 60))
        let leadingOnly = try secondRowY(Text("First").frame(height: 60).listRowInsets(.leading, 60))
        #expect(abs((leadingOnly - both) - 22) < 0.5)

        // nil gives the edges the default inset, over insets set as a whole.
        let edges = _ListRowEdgeInsets(top: nil, leading: .some(nil), bottom: nil, trailing: .some(2))
        let insets = edges.applied(to: EdgeInsets(top: 4, leading: 4, bottom: 4, trailing: 4),
                                   defaults: EdgeInsets(top: 11, leading: 16, bottom: 11, trailing: 16))
        #expect(insets == EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 2))
    }

    @Test func springsBySettlingDurationAndDampingLimits() {
        // A spring made to settle in a time reports that time.
        let settling = Spring(settlingDuration: 0.8, dampingRatio: 0.6)
        #expect(abs(settling.settlingDuration - 0.8) < 1e-6)
        #expect(abs(settling.dampingRatio - 0.6) < 1e-9)
        // Response round-trips; a negative bounce is overdamped.
        #expect(abs(Spring(response: 0.4, dampingRatio: 0.7).response - 0.4) < 1e-9)
        let overdamped = Spring(duration: 0.5, bounce: -0.5)
        #expect(abs(overdamped.dampingRatio - 2) < 1e-9 && abs(overdamped.bounce + 0.5) < 1e-9)
        // Damping beyond critical is clamped unless over-damping is allowed.
        #expect(abs(Spring(stiffness: 100, damping: 1000).dampingRatio - 1) < 1e-9)
        #expect(abs(Spring(stiffness: 100, damping: 1000, allowOverDamping: true).dampingRatio - 50) < 1e-9)
        // From zero toward a target, velocity starts at the initial one.
        let spring = Spring(response: 0.5, dampingRatio: 0.5)
        #expect(spring.value(target: 4.0, time: 0) == 0)
        #expect(abs(spring.velocity(target: 4.0, initialVelocity: 2, time: 0) - 2) < 1e-9)
        #expect(abs(spring.value(target: 4.0, time: 10) - 4) < 1e-6)
        // An overdamped spring approaches its target more slowly than a critically damped one.
        let critical = Spring(response: 0.5, dampingRatio: 1), slower = Spring(response: 0.5, dampingRatio: 2)
        #expect(slower.value(target: 1.0, time: 0.3) < critical.value(target: 1.0, time: 0.3) - 0.05)
    }
}
}

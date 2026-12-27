import Foundation
import Testing
import UIKitPlatform
@testable import SwiftUI
@testable import UIKit

/// Shows which label visibility the environment gives, as a custom control style reads it.
private struct LabelsVisibilityReader: View {
    @Environment(\.labelsVisibility) private var visibility
    var body: some View { Text(visibility == .hidden ? "hidden" : visibility == .visible ? "visible" : "automatic") }
}

extension SwiftUISharedStateTests {
@MainActor @Suite struct TextAndLabelAPIsTests {
    private func paragraphStyle(_ hosted: Hosted<some View>) throws -> NSParagraphStyle? {
        let label = try #require(hosted.all(_TextLabel.self).first)
        let text = try #require(label.attributedText)
        return text.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle
    }

    @Test func lineSpacingAndLineHeightMultipleReachTheText() throws {
        let hosted = Hosted(Text("Two\nlines")
            .lineSpacing(4)
            .environment(\._lineHeightMultiple, 0.8)
            .multilineTextAlignment(.center))
        let style = try #require(try paragraphStyle(hosted))
        #expect(style.lineSpacing == 4)
        #expect(style.lineHeightMultiple == 0.8)
        // The paragraph style keeps the alignment the text is given.
        #expect(style.alignment == .center)

        // A smaller multiple makes the two lines shorter: what follows them moves up.
        func below(_ multiple: CGFloat) throws -> CGFloat {
            let hosted = Hosted(VStack(spacing: 0) {
                Text("Two\nlines").environment(\._lineHeightMultiple, multiple)
                Color.red.frame(width: 10, height: 10)
            })
            return try #require(hosted.shapeFrames().first).minY
        }
        #expect(try below(0.5) < below(0))
        // As on iOS, the glyphs still show whole: the label reaches past the lines, as far above as below.
        let tight = Hosted(VStack(spacing: 0) {
            Text("Two\nlines").environment(\._lineHeightMultiple, 0.5)
            Color.red.frame(width: 10, height: 10)
        })
        let label = try #require(tight.all(_TextLabel.self).first)
        let font = try #require(label.attributedText?.attribute(.font, at: 0, effectiveRange: nil) as? UIFont)
        let overflow = ceil(font.lineHeight * 0.5)
        let red = try #require(tight.shapeFrames().first)
        let labelFrame = label.convert(label.bounds, to: nil)
        #expect(abs(labelFrame.maxY - overflow - red.minY) < 0.5)
    }

    /// A Text with a line height multiple above 1, in a stack that's offered less than it would like, still gets
    /// a whole line: at least one line is as tall as the multiple makes it, as on iOS.
    @Test func aTallerLineIsntSqueezedToTheFontsHeight() throws {
        let hosted = Hosted(ScrollView {
            ZStack(alignment: .bottomLeading) {
                Color.gray.frame(height: 180)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Title").font(.system(size: 28)).environment(\._lineHeightMultiple, 1.1)
                    Text("Subtitle").font(.system(size: 14)).environment(\._lineHeightMultiple, 1.2)
                }
                .padding([.horizontal, .bottom], 16)
            }
        })
        for label in hosted.all(_TextLabel.self) {
            #expect(label.frame.height == label.intrinsicContentSize.height, "\(label.attributedText?.string ?? "")")
        }
    }

    /// `textScale(.secondary)` draws the text at the smaller size iOS uses (body's 17 points at 14.25), and its
    /// line keeps the height it had; `isEnabled: false` and `.default` leave it alone.
    @Test func secondaryTextScaleShrinksTheGlyphsButNotTheLine() throws {
        func label(_ view: some View) throws -> _TextLabel {
            try #require(Hosted(view).all(_TextLabel.self).first)
        }
        func pointSize(_ label: _TextLabel) throws -> CGFloat {
            try #require(label.attributedText?.attribute(.font, at: 0, effectiveRange: nil) as? UIFont).pointSize
        }
        let plain = try label(Text("Price").font(.system(size: 17)))
        let viaView = try label(Text("Price").font(.system(size: 17)).textScale(.secondary))
        let viaText = try label(Text("Price").textScale(.secondary).font(.system(size: 17)))
        #expect(try pointSize(plain) == 17)
        #expect(try abs(pointSize(viaView) - 14.25) < 0.01)
        #expect(try abs(pointSize(viaText) - 14.25) < 0.01)
        #expect(viaView.intrinsicContentSize.height == plain.intrinsicContentSize.height)
        #expect(viaView.intrinsicContentSize.width < plain.intrinsicContentSize.width)
        #expect(try pointSize(label(Text("Price").font(.system(size: 17)).textScale(.secondary, isEnabled: false))) == 17)
        #expect(try pointSize(label(Text("Price").font(.system(size: 17)).textScale(.default))) == 17)
        #expect(Text.Scale.default != Text.Scale.secondary)

        // In concatenated text only the scaled run shrinks.
        let mixed = try label(Text("12") + Text("$").textScale(.secondary))
        let text = try #require(mixed.attributedText)
        let first = try #require(text.attribute(.font, at: 0, effectiveRange: nil) as? UIFont)
        let last = try #require(text.attribute(.font, at: text.length - 1, effectiveRange: nil) as? UIFont)
        #expect(last.pointSize < first.pointSize)
    }

    @Test func secondaryPointSizesFollowTheMeasuredCurve() {
        #expect(Text.Scale.secondaryPointSize(for: 17) == 14.25)
        #expect(Text.Scale.secondaryPointSize(for: 40) == 26.75)
        #expect(abs(Text.Scale.secondaryPointSize(for: 16.5) - 13.875) < 0.001)
        #expect(abs(Text.Scale.secondaryPointSize(for: 3) - 2.625) < 0.001)
        #expect(abs(Text.Scale.secondaryPointSize(for: 200) - 95.25) < 0.001)
    }

    @Test func textWithoutSpacingHasNoParagraphStyle() throws {
        #expect(try paragraphStyle(Hosted(Text("Plain"))) == nil)
        #expect(EnvironmentValues()._lineHeightMultiple == 0)
    }

    @Test func labelsVisibilityFollowsLabelsHidden() throws {
        func shown(_ view: some View) throws -> String? {
            try #require(Hosted(view).all(_TextLabel.self).first).attributedText?.string
        }
        #expect(try shown(LabelsVisibilityReader()) == "automatic")
        #expect(try shown(LabelsVisibilityReader().labelsHidden()) == "hidden")
        #expect(try shown(LabelsVisibilityReader().labelsVisibility(.visible)) == "visible")
        var environment = EnvironmentValues()
        environment.labelsVisibility = .hidden
        #expect(environment.labelsHidden)
    }

    @Test func accessibilityLabelFromAView() throws {
        let hosted = Hosted(Rectangle().frame(width: 20, height: 20)
            .accessibilityLabel { _ in Text("Accept the terms") })
        let element = try #require(hosted.all(_AccessibilityView.self).first)
        #expect(element.accessibilityLabel == "Accept the terms")

        // With no text in the view, the label is what the views inside say.
        let inner = Hosted(Text("Inside").accessibilityLabel { label in label }.accessibilityAddTraits(.isButton))
        #expect(try #require(inner.all(_AccessibilityView.self).first).accessibilityLabel == "Inside")
    }

    @Test func gradientIsAShapeStyle() {
        let style = Gradient(colors: [.red, .blue])._resolve(in: EnvironmentValues())
        guard case .gradient(let colors, _, let start, let end, .linear) = style else {
            Issue.record("Not a linear gradient: \(style)")
            return
        }
        #expect(colors.count == 2)
        #expect(start == .top && end == .bottom)
        // `tint` takes it as on iOS.
        _ = Hosted(Rectangle().fill(.tint).tint(Gradient(colors: [.orange, .red])).frame(width: 10, height: 10))
    }

    @Test func contentSizeCategoryFromDynamicTypeSize() {
        #expect(UIContentSizeCategory(DynamicTypeSize.xxLarge) == .extraExtraLarge)
        #expect(UIContentSizeCategory(DynamicTypeSize.accessibility1) == .accessibilityMedium)
        #expect(UIContentSizeCategory(ContentSizeCategory.small) == .small)
        for size in DynamicTypeSize.allCases { #expect(DynamicTypeSize(UIContentSizeCategory(size)) == size) }
    }

    /// A Text isn't a label on iOS: an app's label proxies, which would change its font after it was measured and
    /// so cut its last word off, don't reach it. A UILabel in a hosted UIKit view still gets them.
    @Test func labelAppearanceProxiesDontRestyleText() throws {
        defer { _Appearance._reset() }
        UILabel.appearance().font = .systemFont(ofSize: 30, weight: .heavy)
        UILabel.appearance().textColor = .red
        let hosted = Hosted(VStack {
            Text("Two words").font(.system(size: 14, weight: .medium))
            PlainLabel()
        })
        let text = try #require(hosted.label("Two words"))
        let font = try #require(text.attributedText?.attribute(.font, at: 0, effectiveRange: nil) as? UIFont)
        #expect(font.pointSize == 14)
        #expect(text.textColor != .red)
        let unbounded = CGSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        #expect(text.bounds.width >= text.sizeThatFits(unbounded).width)
        let label = try #require(hosted.all(UILabel.self).first { !($0 is _TextLabel) })
        #expect(label.font.pointSize == 30 && label.textColor == .red)
    }
}
}

/// A plain UILabel in a SwiftUI view.
private struct PlainLabel: UIViewRepresentable {
    func makeUIView(context: Context) -> UILabel {
        let label = UILabel()
        label.text = "Label"
        return label
    }
    func updateUIView(_ uiView: UILabel, context: Context) {}
}


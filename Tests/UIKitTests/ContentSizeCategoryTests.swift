import Foundation
import Testing
@testable import UIKit
import UIKitPlatform
import TextEngine

private final class FontScaleService: AccessibilityService {
    var settings = AccessibilitySettings()
    func currentSettings() -> AccessibilitySettings { settings }
    func announce(_ text: String) {}
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct ContentSizeCategoryTests {
    private func traits(_ category: UIContentSizeCategory) -> UITraitCollection {
        UITraitCollection(preferredContentSizeCategory: category)
    }

    @Test func fontMetricsScaleFontsAndValues() {
        let metrics = UIFontMetrics(forTextStyle: .headline)
        let base = UIFont.systemFont(ofSize: 20, weight: .semibold)
        #expect(metrics.scaledFont(for: base, compatibleWith: traits(.large)).pointSize == 20)
        let xxxl = metrics.scaledFont(for: base, compatibleWith: traits(.extraExtraExtraLarge))
        #expect(abs(xxxl.pointSize - 20 * 23 / 17) < 0.001)
        #expect(xxxl._uiWeight == .semibold)
        // Capped, and scaling a scaled font starts again from its base.
        #expect(metrics.scaledFont(for: base, maximumPointSize: 22, compatibleWith: traits(.accessibilityLarge)).pointSize == 22)
        #expect(abs(metrics.scaledFont(for: xxxl, compatibleWith: traits(.small)).pointSize - 20 * 15 / 17) < 0.001)
        #expect(abs(UIFontMetrics.default.scaledValue(for: 10, compatibleWith: traits(.accessibilityMedium)) - 10 * 28 / 17) < 0.001)
        #expect(UIFontMetrics.default.scaledValue(for: 10, compatibleWith: traits(.large)) == 10)
    }

    @Test func onlyStyledAndScaledFontsAdjust() {
        #expect(UIFont.systemFont(ofSize: 17)._adjusted(compatibleWith: traits(.extraLarge)) == nil)
        let body = UIFont.preferredFont(forTextStyle: .body, compatibleWith: traits(.large))
        #expect(body._adjusted(compatibleWith: traits(.extraLarge))?.pointSize == 19)
        let scaled = UIFontMetrics.default.scaledFont(for: .systemFont(ofSize: 10), compatibleWith: traits(.large))
        #expect(abs((scaled._adjusted(compatibleWith: traits(.accessibilityMedium))?.pointSize ?? 0) - 10 * 28 / 17) < 0.001)
    }

    @Test func adjustingLabelsFollowTheFontScale() {
        let platform = HeadlessPlatform(), service = FontScaleService()
        platform.accessibility = service
        Platforms.current = platform
        _AccessibilityState.refresh(posting: false)
        defer {
            service.settings = AccessibilitySettings()
            _AccessibilityState.refresh(posting: true)
        }

        let adjusting = UILabel(), fixed = UILabel(), attributed = UILabel()
        adjusting.font = .preferredFont(forTextStyle: .body)
        adjusting.text = "Hello"
        adjusting.adjustsFontForContentSizeCategory = true
        fixed.font = .preferredFont(forTextStyle: .body)
        fixed.text = "Hello"
        attributed.attributedText = NSAttributedString(string: "Hi", attributes: [
            .font: UIFontMetrics(forTextStyle: .title1).scaledFont(for: .systemFont(ofSize: 30)),
        ])
        attributed.adjustsFontForContentSizeCategory = true
        let button = UIButton(type: .system)
        button.setTitle("Tap", for: .normal)
        button.titleLabel?.font = .preferredFont(forTextStyle: .callout)
        button.titleLabel?.adjustsFontForContentSizeCategory = true
        button.layoutIfNeeded()
        let before = adjusting.intrinsicContentSize

        var posted = false
        let observer = NotificationCenter.default.addObserver(forName: UIContentSizeCategory.didChangeNotification,
                                                              object: nil, queue: nil) { _ in
            // Adjusting labels already have their new fonts when the notification goes out.
            posted = MainActor.assumeIsolated { adjusting.font.pointSize == 23 }
        }
        defer { NotificationCenter.default.removeObserver(observer) }
        service.settings = AccessibilitySettings(fontScale: 1.5)
        _AccessibilityState.refresh(posting: true)

        #expect(posted)
        #expect(adjusting.font.pointSize == 23)
        #expect(fixed.font.pointSize == 17)
        let font = attributed.attributedText?.attribute(.font, at: 0, effectiveRange: nil) as? UIFont
        #expect(abs((font?.pointSize ?? 0) - 30 * 23 / 17) < 0.001)
        #expect(button.titleLabel?.font.pointSize == (16 * 23 / 17.0).rounded())
        if adjusting.font._face != nil { #expect(adjusting.intrinsicContentSize.height > before.height) }

        // Turned off, a label keeps its font.
        adjusting.adjustsFontForContentSizeCategory = false
        service.settings = AccessibilitySettings()
        _AccessibilityState.refresh(posting: true)
        #expect(adjusting.font.pointSize == 23)
        #expect(button.titleLabel?.font.pointSize == 16)
    }
}
}

extension SharedStateTests {
/// Text must never trap without fonts (a Linux host with no font files): it measures with fallback metrics.
@MainActor @Suite(.serialized) struct NoFontsTests {
    @Test func labelsMeasureWithoutFonts() {
        let saved = _Fonts._collection
        _Fonts._collection = FontCollection(sources: [])
        defer { _Fonts._collection = saved }

        let label = UILabel()
        #expect(label.font._face == nil)
        #expect(label.intrinsicContentSize == .zero)
        label.text = "Hello"
        let size = label.intrinsicContentSize
        #expect(size.height == label.font.lineHeight.rounded(.up))
        #expect(size.width > 0)
        label.text = ""
        #expect(label.intrinsicContentSize == .zero)
        label.text = "One\nTwo"
        label.numberOfLines = 0
        #expect(label.intrinsicContentSize.height == (2 * label.font.lineHeight).rounded(.up))
        label.numberOfLines = 1
        #expect(label.intrinsicContentSize.height == label.font.lineHeight.rounded(.up))
        label.numberOfLines = 0
        #expect(label.sizeThatFits(CGSize(width: 20, height: 1000)).width <= 20)
        // Drawing has nothing to draw, but doesn't trap.
        label.frame = CGRect(x: 0, y: 0, width: 100, height: 40)
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 100, height: 40))
        _ = renderer.image { _ in label.drawText(in: label.bounds) }
        #expect(_TextBlock.empty.size == .zero)
    }

    @Test func emptyLayoutsDoNotTrap() {
        let layout = TextLayout.make([])
        #expect(layout.lines.isEmpty)
        #expect(layout.size == .zero)
        #expect(TextLayout.make([], width: 100, maximumLines: 2).size == .zero)
    }
}
}

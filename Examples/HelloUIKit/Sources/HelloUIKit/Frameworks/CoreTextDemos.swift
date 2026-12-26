import CoreText
import UIKit

extension FrameworkDemo {
    /// This group's demos, listed on the Frameworks screen.
    @MainActor static var coreText: [FrameworkDemo] {
        [
            FrameworkDemo(title: "Font inspector", subtitle: "CTFont metrics, names and glyph outlines") { CoreTextFontInspectorViewController() },
            FrameworkDemo(title: "Glyph runs", subtitle: "Shaped glyphs, positions and advances of a CTLine") { CoreTextGlyphRunsViewController() },
            FrameworkDemo(title: "Text frames", subtitle: "CTFramesetter columns with a truncated last line") { CoreTextFrameViewController() },
        ]
    }
}

// MARK: - Font inspector

/// The fonts the demos pick from: the system font, a serif, a monospace and a bold italic.
private enum CoreTextSampleFonts {
    static let names = ["System", "Serif", "Monospace", "Bold italic"]

    static func system(_ size: CGFloat) -> CTFont {
        CTFontCreateUIFontForLanguage(.system, size, nil) ?? CTFontCreateWithName("Helvetica" as CFString, size, nil)
    }

    static func font(_ index: Int, size: CGFloat) -> CTFont {
        switch index {
        case 1: return CTFontCreateWithName("Georgia" as CFString, size, nil)
        case 2: return CTFontCreateUIFontForLanguage(.userFixedPitch, size, nil) ?? CTFontCreateWithName("Courier" as CFString, size, nil)
        case 3:
            let base = system(size)
            return CTFontCreateCopyWithSymbolicTraits(base, size, nil, [.traitBold, .traitItalic], [.traitBold, .traitItalic]) ?? base
        default: return system(size)
        }
    }
}

/// Draws a few glyphs' outlines from `CTFontCreatePathForGlyph`, with the font's metric lines behind them.
private final class GlyphOutlineView: UIView {
    var font: CTFont = CoreTextSampleFonts.font(0, size: 96) { didSet { setNeedsDisplay() } }
    var text = "Hxg" { didSet { setNeedsDisplay() } }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .secondarySystemBackground
        layer.cornerRadius = 12
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let characters = Array(text.utf16)
        var glyphs = [CGGlyph](repeating: 0, count: characters.count)
        CTFontGetGlyphsForCharacters(font, characters, &glyphs, characters.count)
        var advances = [CGSize](repeating: .zero, count: glyphs.count)
        let width = CGFloat(CTFontGetAdvancesForGlyphs(font, .horizontal, glyphs, &advances, glyphs.count))
        let ascent = CTFontGetAscent(font), descent = CTFontGetDescent(font)
        let originX = (bounds.width - width) / 2
        let baseline = (bounds.height + ascent - descent) / 2

        // Metric lines, in UIKit's y-down space.
        let metrics: [(String, CGFloat, UIColor)] = [
            ("ascent", ascent, .systemBlue), ("cap height", CTFontGetCapHeight(font), .systemGreen),
            ("x height", CTFontGetXHeight(font), .systemOrange), ("baseline", 0, .label), ("descent", -descent, .systemRed),
        ]
        for (name, value, color) in metrics {
            let y = baseline - value
            ctx.setStrokeColor(color.cgColor)
            ctx.setLineWidth(1)
            ctx.move(to: CGPoint(x: 8, y: y))
            ctx.addLine(to: CGPoint(x: bounds.width - 8, y: y))
            ctx.strokePath()
            (name as NSString).draw(at: CGPoint(x: 10, y: y - 14),
                                    withAttributes: [.font: UIFont.systemFont(ofSize: 10), .foregroundColor: color])
        }

        // The outlines: glyph space is y up, so flip around the baseline.
        var x = originX
        for (glyph, advance) in zip(glyphs, advances) {
            var transform = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: x, ty: baseline)
            if let path = CTFontCreatePathForGlyph(font, glyph, &transform) {
                ctx.addPath(path)
                ctx.setFillColor(UIColor.systemIndigo.withAlphaComponent(0.25).cgColor)
                ctx.setStrokeColor(UIColor.systemIndigo.cgColor)
                ctx.setLineWidth(1.5)
                ctx.drawPath(using: .fillStroke)
            }
            x += advance.width
        }
    }
}

final class CoreTextFontInspectorViewController: UIViewController {
    private let outline = GlyphOutlineView()
    private let details = UILabel()
    private let picker = UISegmentedControl(items: CoreTextSampleFonts.names)

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        picker.selectedSegmentIndex = 0
        picker.addAction(UIAction { [weak self] _ in self?.update() }, for: .valueChanged)
        details.numberOfLines = 0
        details.font = .monospacedSystemFont(ofSize: 13, weight: .regular)

        let stack = UIStackView(arrangedSubviews: [picker, outline, details])
        stack.axis = .vertical
        stack.spacing = 16
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: view.layoutMarginsGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: view.layoutMarginsGuide.trailingAnchor),
            outline.heightAnchor.constraint(equalToConstant: 200),
        ])
        update()
    }

    private func update() {
        let font = CoreTextSampleFonts.font(picker.selectedSegmentIndex, size: 96)
        outline.font = font
        let traits = CTFontGetSymbolicTraits(font)
        var traitNames: [String] = []
        if traits.contains(.traitBold) { traitNames.append("bold") }
        if traits.contains(.traitItalic) { traitNames.append("italic") }
        if traits.contains(.traitMonoSpace) { traitNames.append("monospace") }
        let lines = [
            "Family:      \(CTFontCopyFamilyName(font) as String)",
            "PostScript:  \(CTFontCopyPostScriptName(font) as String)",
            "Traits:      \(traitNames.isEmpty ? "none" : traitNames.joined(separator: ", "))",
            "Units/em:    \(CTFontGetUnitsPerEm(font))",
            "Glyphs:      \(CTFontGetGlyphCount(font))",
            String(format: "Ascent:      %.1f   Descent: %.1f", Double(CTFontGetAscent(font)), Double(CTFontGetDescent(font))),
            String(format: "Cap height:  %.1f   x height: %.1f", Double(CTFontGetCapHeight(font)), Double(CTFontGetXHeight(font))),
            String(format: "Slant angle: %.1f", Double(CTFontGetSlantAngle(font))),
        ]
        details.text = lines.joined(separator: "\n")
    }
}

// MARK: - Glyph runs

/// Draws a `CTLine` and marks each glyph's position (dots) and advance (ticks) from its runs.
private final class GlyphRunView: UIView {
    var line: CTLine? { didSet { setNeedsDisplay() } }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .secondarySystemBackground
        layer.cornerRadius = 12
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext(), let line else { return }
        var ascent: CGFloat = 0, descent: CGFloat = 0, leading: CGFloat = 0
        let width = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, &leading))
        let origin = CGPoint(x: max(12, (bounds.width - width) / 2), y: (bounds.height + ascent - descent) / 2)

        // Core Text draws y up: flip the context, then put the line's origin at the baseline.
        ctx.saveGState()
        ctx.translateBy(x: 0, y: bounds.height)
        ctx.scaleBy(x: 1, y: -1)
        ctx.textMatrix = .identity
        ctx.textPosition = CGPoint(x: origin.x, y: bounds.height - origin.y)
        CTLineDraw(line, ctx)
        ctx.restoreGState()

        let runs = CTLineGetGlyphRuns(line) as? [CTRun] ?? []
        let colors: [UIColor] = [.systemRed, .systemBlue, .systemGreen, .systemOrange]
        for (index, run) in runs.enumerated() {
            let count = CTRunGetGlyphCount(run)
            guard count > 0 else { continue }
            var positions = [CGPoint](repeating: .zero, count: count)
            var advances = [CGSize](repeating: .zero, count: count)
            CTRunGetPositions(run, CFRange(location: 0, length: 0), &positions)
            CTRunGetAdvances(run, CFRange(location: 0, length: 0), &advances)
            let color = colors[index % colors.count]
            ctx.setFillColor(color.cgColor)
            ctx.setStrokeColor(color.withAlphaComponent(0.6).cgColor)
            ctx.setLineWidth(1)
            for (position, advance) in zip(positions, advances) {
                let x = origin.x + position.x
                ctx.fillEllipse(in: CGRect(x: x - 3, y: origin.y - 3, width: 6, height: 6))
                ctx.move(to: CGPoint(x: x + advance.width, y: origin.y + descent + 4))
                ctx.addLine(to: CGPoint(x: x + advance.width, y: origin.y + descent + 12))
                ctx.strokePath()
            }
        }
    }
}

final class CoreTextGlyphRunsViewController: UIViewController {
    private let runView = GlyphRunView()
    private let field = UITextField()
    private let summary = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        field.borderStyle = .roundedRect
        field.text = "Office affine"
        field.addAction(UIAction { [weak self] _ in self?.update() }, for: .editingChanged)
        summary.numberOfLines = 0
        summary.font = .monospacedSystemFont(ofSize: 13, weight: .regular)

        let stack = UIStackView(arrangedSubviews: [field, runView, summary])
        stack.axis = .vertical
        stack.spacing = 16
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: view.layoutMarginsGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: view.layoutMarginsGuide.trailingAnchor),
            runView.heightAnchor.constraint(equalToConstant: 140),
        ])
        update()
    }

    private func update() {
        let text = field.text ?? ""
        let regular = CTFontCreateWithName("Georgia" as CFString, 34, nil)
        let bold = CTFontCreateCopyWithSymbolicTraits(regular, 34, nil, .traitBold, .traitBold) ?? regular
        let fontKey = NSAttributedString.Key(kCTFontAttributeName as String)
        let string = NSMutableAttributedString(string: text, attributes: [fontKey: regular])
        // From the first space on in bold, so the line has two runs.
        let length = (text as NSString).length
        let space = (text as NSString).range(of: " ")
        if space.location != NSNotFound {
            string.addAttribute(fontKey, value: bold, range: NSRange(location: space.location, length: length - space.location))
        }
        let line = CTLineCreateWithAttributedString(string)
        runView.line = line
        let runs = CTLineGetGlyphRuns(line) as? [CTRun] ?? []
        var rows = ["Characters: \(length)   Glyphs: \(CTLineGetGlyphCount(line))   Runs: \(runs.count)"]
        for (index, run) in runs.enumerated() {
            let range = CTRunGetStringRange(run)
            let count = CTRunGetGlyphCount(run)
            var glyphs = [CGGlyph](repeating: 0, count: count)
            CTRunGetGlyphs(run, CFRange(location: 0, length: 0), &glyphs)
            let width = CTRunGetTypographicBounds(run, CFRange(location: 0, length: 0), nil, nil, nil)
            rows.append(String(format: "Run %ld: characters %ld-%ld, %ld glyphs, %.1f wide", index, range.location,
                               range.location + range.length, count, width))
            rows.append("  glyph IDs: " + glyphs.prefix(12).map { String($0) }.joined(separator: " "))
        }
        rows.append("Fonts with ligatures set \"ffi\" as fewer glyphs than characters.")
        summary.text = rows.joined(separator: "\n")
    }
}

// MARK: - Text frames

/// Sets a paragraph in two columns with a framesetter, and truncates the last line of the second column.
private final class ColumnsView: UIView {
    var columnWidth: CGFloat = 140 { didSet { setNeedsDisplay() } }
    var onReport: ((String) -> Void)?

    static let text = """
    Core Text lays text out in frames. A framesetter breaks the string into lines that fit the path it is given, \
    and each frame reports the characters it shows, so the rest can flow into the next column. The last visible line \
    of the last column is truncated with an ellipsis, as a label does when the text doesn't fit. Drag the slider to \
    make the columns narrower and watch the text reflow from one column into the other.
    """

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .secondarySystemBackground
        layer.cornerRadius = 12
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let font = CoreTextSampleFonts.system(15)
        var alignment = CTTextAlignment.justified
        let style: CTParagraphStyle = withUnsafeBytes(of: &alignment) { bytes in
            let settings = [CTParagraphStyleSetting(spec: .alignment, valueSize: MemoryLayout<CTTextAlignment>.size,
                                                    value: bytes.baseAddress!)]
            return CTParagraphStyleCreate(settings, settings.count)
        }
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTParagraphStyleAttributeName as String): style,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): UIColor.label.cgColor,
        ]
        let string = NSAttributedString(string: Self.text, attributes: attributes)
        let framesetter = CTFramesetterCreateWithAttributedString(string)

        ctx.saveGState()
        ctx.translateBy(x: 0, y: bounds.height)
        ctx.scaleBy(x: 1, y: -1)
        ctx.textMatrix = .identity
        let inset: CGFloat = 12, gap: CGFloat = 16
        let height = bounds.height - 2 * inset
        var start = 0
        var report: [String] = []
        for column in 0..<2 {
            let box = CGRect(x: inset + CGFloat(column) * (columnWidth + gap), y: inset, width: columnWidth, height: height)
            let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: start, length: 0), CGPath(rect: box, transform: nil), nil)
            let visible = CTFrameGetVisibleStringRange(frame)
            let lines = CTFrameGetLines(frame) as? [CTLine] ?? []
            var origins = [CGPoint](repeating: .zero, count: lines.count)
            CTFrameGetLineOrigins(frame, CFRange(location: 0, length: 0), &origins)
            let cutShort = column == 1 && visible.location + visible.length < string.length
            for (index, (line, origin)) in zip(lines, origins).enumerated() {
                var drawn = line
                if cutShort && index == lines.count - 1 {
                    // The rest of the text as one line, truncated to the column so the ellipsis shows.
                    let rest = string.attributedSubstring(from: NSRange(location: CTLineGetStringRange(line).location,
                                                                        length: string.length - CTLineGetStringRange(line).location))
                    let token = CTLineCreateWithAttributedString(NSAttributedString(string: "\u{2026}", attributes: attributes))
                    drawn = CTLineCreateTruncatedLine(CTLineCreateWithAttributedString(rest), Double(columnWidth), .end, token) ?? line
                }
                ctx.textPosition = CGPoint(x: box.minX + origin.x, y: box.minY + origin.y)
                CTLineDraw(drawn, ctx)
            }
            report.append("Column \(column + 1): \(lines.count) lines, characters \(visible.location)-\(visible.location + visible.length)")
            start = visible.location + visible.length
            if start >= string.length { break }
        }
        ctx.restoreGState()
        let suggested = CTFramesetterSuggestFrameSizeWithConstraints(framesetter, CFRange(location: 0, length: 0), nil,
                                                                     CGSize(width: columnWidth, height: .greatestFiniteMagnitude), nil)
        report.append(String(format: "One column would need %.0f x %.0f points", Double(suggested.width), Double(suggested.height)))
        let text = report.joined(separator: "\n")
        DispatchQueue.main.async { [weak self] in self?.onReport?(text) }
    }
}

final class CoreTextFrameViewController: UIViewController {
    private let columns = ColumnsView()
    private let slider = UISlider()
    private let summary = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        slider.minimumValue = 80
        slider.maximumValue = 170
        slider.value = 140
        slider.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.columns.columnWidth = CGFloat(self.slider.value)
        }, for: .valueChanged)
        summary.numberOfLines = 0
        summary.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        columns.onReport = { [weak self] text in self?.summary.text = text }

        let caption = UILabel()
        caption.text = "Column width"
        caption.font = .preferredFont(forTextStyle: .footnote)
        let stack = UIStackView(arrangedSubviews: [caption, slider, columns, summary])
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: view.layoutMarginsGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: view.layoutMarginsGuide.trailingAnchor),
            columns.heightAnchor.constraint(equalToConstant: 260),
        ])
    }
}

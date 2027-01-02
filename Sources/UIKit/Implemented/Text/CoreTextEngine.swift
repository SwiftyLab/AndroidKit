import CoreText
import Foundation

/// The text engine behind CoreText's lines and frames and `CATextLayer`: TextKit's typesetter, as labels and
/// text views use. CoreText finds it through `_CTTextEngines`: installed when the app launches, and carried by
/// every `UIFont` so that text with a font finds it before then.
final class _UIKitTextEngine: _CTTextEngine, @unchecked Sendable {
    static let shared = _UIKitTextEngine()

    static func install() {
        if _CTTextEngines.current == nil { _CTTextEngines.current = shared }
    }

    /// CoreText's default font: 12-point Helvetica, or the system font where there's no Helvetica.
    private func defaultFont(size: CGFloat = 12) -> UIFont { UIFont(name: "Helvetica", size: size) ?? .systemFont(ofSize: size) }

    /// `string` with CoreText's own values as UIKit's, which the typesetter reads: its foreground color (a `CGColor`),
    /// fonts that aren't `UIFont`s, `CTParagraphStyle`s, and run delegates (as blank attachments of their size).
    private func normalized(_ string: NSAttributedString) -> NSAttributedString {
        let whole = NSRange(location: 0, length: string.length)
        let ctColor = NSAttributedString.Key(kCTForegroundColorAttributeName as String)
        let delegateKey = NSAttributedString.Key(kCTRunDelegateAttributeName as String)
        var colors: [(NSRange, CGColor)] = []
        var fonts: [(NSRange, UIFont)] = []
        var styles: [(NSRange, NSParagraphStyle)] = []
        var delegates: [(NSRange, CTRunDelegate)] = []
        string.enumerateAttributes(in: whole) { attributes, range, _ in
            if let value = attributes[ctColor], let color = _cgColor(value) { colors.append((range, color)) }
            if let font = attributes[.font] as? CTFont, !(font is UIFont) { fonts.append((range, Self.uiFont(font))) }
            if let style = attributes[.paragraphStyle] as? CTParagraphStyle { styles.append((range, Self.paragraphStyle(style))) }
            if let delegate = attributes[delegateKey] as? CTRunDelegate { delegates.append((range, delegate)) }
        }
        guard !colors.isEmpty || !fonts.isEmpty || !styles.isEmpty || !delegates.isEmpty else { return string }
        let copy = string._ownCopy()
        for (range, color) in colors where copy.attribute(.foregroundColor, at: range.location, effectiveRange: nil) == nil {
            copy.addAttribute(.foregroundColor, value: UIColor(cgColor: color), range: range)
        }
        for (range, font) in fonts { copy.addAttribute(.font, value: font, range: range) }
        for (range, style) in styles { copy.addAttribute(.paragraphStyle, value: style, range: range) }
        for (range, delegate) in delegates {
            let attachment = NSTextAttachment()
            attachment.bounds = CGRect(x: 0, y: -delegate._descent, width: delegate._width, height: delegate._ascent + delegate._descent)
            copy.addAttribute(.attachment, value: attachment, range: range)
        }
        return copy
    }

    /// The `UIFont` closest to a Core Text font: its family, size, weight and slant (not its matrix or variations).
    static func uiFont(_ font: CTFont) -> UIFont {
        let spec = font._ctSpec
        if let face = spec.face, UIFont(name: face.familyName, size: spec.size) == nil {
            return UIFont(_family: _Fonts.systemFamily, size: spec.size, weight: spec.weight, italic: spec.italic, isSystem: true)
        }
        return UIFont(_family: spec.face?.familyName ?? spec.family, size: spec.size, weight: spec.weight, italic: spec.italic,
                      isSystem: spec.isSystem)
    }

    /// A Core Text paragraph style as UIKit's.
    static func paragraphStyle(_ s: CTParagraphStyle) -> NSParagraphStyle {
        let p = NSMutableParagraphStyle()
        p.alignment = [CTTextAlignment.left: .left, .right: .right, .center: .center, .justified: .justified][s._alignment] ?? .natural
        p.firstLineHeadIndent = s._firstLineHeadIndent
        p.headIndent = s._headIndent
        p.tailIndent = s._tailIndent
        p.defaultTabInterval = s._defaultTabInterval
        p.lineBreakMode = NSLineBreakMode(rawValue: Int(s._lineBreakMode.rawValue)) ?? .byWordWrapping
        p.lineHeightMultiple = s._lineHeightMultiple
        p.maximumLineHeight = s._maximumLineHeight
        p.minimumLineHeight = s._minimumLineHeight
        p.lineSpacing = max(s._lineSpacing, s._minimumLineSpacing, s._lineSpacingAdjustment)
        p.paragraphSpacing = s._paragraphSpacing
        p.paragraphSpacingBefore = s._paragraphSpacingBefore
        p.baseWritingDirection = NSWritingDirection(rawValue: Int(s._baseWritingDirection.rawValue)) ?? .natural
        p.tabStops = s._tabStops.map {
            let alignment: NSTextAlignment = [CTTextAlignment.right: .right, .center: .center, .justified: .justified][$0._alignment] ?? .left
            return NSTextTab(textAlignment: alignment, location: CGFloat($0._location), options: [:])
        }
        return p
    }

    func font(for spec: _CTFontSpec) -> CTFont? {
        guard spec.face == nil, spec.matrix == .identity, spec.variations.isEmpty, spec.featureSettings.isEmpty else { return nil }
        let font = UIFont(_family: spec.family, size: spec.size, weight: spec.weight, italic: spec.italic, isSystem: spec.isSystem)
        font._textStyle = spec.textStyle.map(UIFont.TextStyle.init(rawValue:))
        font._registeredName = spec.postScriptName
        return font
    }

    private func _cgColor(_ value: Any) -> CGColor? {
        if let color = value as? UIColor { return color.cgColor }
        if let color = value as? CGColor { return color }
        return nil
    }

    private func typeset(_ text: NSAttributedString, width: CGFloat, maximumLines: Int = 0, lineBreakMode: NSLineBreakMode? = nil,
                         alignment: NSTextAlignment? = nil) -> _TKResult {
        let container = NSTextContainer(size: CGSize(width: width.isFinite ? max(width, 0.01) : 0, height: 0))
        container.lineFragmentPadding = 0
        container.maximumNumberOfLines = maximumLines
        var settings = _TKSettings()
        settings.defaultFont = defaultFont()
        settings.defaultColor = .black
        settings.lineBreakMode = lineBreakMode
        settings.alignment = alignment
        return _Typesetter(text: normalized(text)._ownCopy(), containers: [container], settings: settings, layoutManager: nil).run()
    }

    func lines(of string: NSAttributedString, width: CGFloat) -> [_CTLineLayout] {
        guard string.length > 0 else { return [] }
        let result = typeset(string, width: width)
        let fallback = defaultFont()
        let ns = string.string as NSString
        return result.lines.filter { $0.container == 0 }.map { tk in
            // The line starts at its first caret: alignment and indents move the carets, not the line's origin.
            let originX = tk.line.carets.map { CGFloat($0.x) }.min() ?? CGFloat(tk.line.origin.x)
            let carets = tk.line.carets.map { (index: $0.utf16Offset, x: CGFloat($0.x) - originX) }
            func x(_ index: Int) -> CGFloat {
                if let exact = carets.first(where: { $0.index == index }) { return exact.x }
                if let before = carets.last(where: { $0.index <= index }) { return before.x }
                return carets.first?.x ?? 0
            }
            var runs: [_CTRunLayout] = []
            string.enumerateAttributes(in: tk.range) { attributes, range, _ in
                let font = (attributes[.font] as? UIFont) ?? (attributes[.font] as? CTFont).map(Self.uiFont) ?? fallback
                let start = x(range.location), end = NSMaxRange(range) >= NSMaxRange(tk.range) ? CGFloat(tk.line.width) : x(NSMaxRange(range))
                let visible = ns.substring(with: range).filter { !$0.isNewline }
                runs.append(_CTRunLayout(range: range, attributes: attributes, x: start, width: max(0, end - start),
                                         ascent: font.ascender, descent: -font.descender, leading: font.leading,
                                         glyphCount: visible.count))
            }
            return _CTLineLayout(range: tk.range, origin: CGPoint(x: originX, y: CGFloat(tk.line.origin.y)),
                                 width: CGFloat(tk.line.width), ascent: CGFloat(tk.line.ascent), descent: CGFloat(tk.line.descent),
                                 leading: runs.map(\.leading).max() ?? 0, advance: tk.rect.height, carets: carets, runs: runs)
        }
    }

    func drawLine(_ string: NSAttributedString, range: NSRange, at origin: CGPoint, in ctx: CGContext) {
        guard range.length > 0, NSMaxRange(range) <= string.length else { return }
        // The line alone: its indent and spacing before are the frame's, already in `origin`.
        let result = typeset(string.attributedSubstring(from: range), width: .infinity, lineBreakMode: .byClipping, alignment: .left)
        let block = _Text.block(from: result, container: 0, textLength: range.length)
        guard let first = block.layout.lines.first else { return }
        _Text.draw(block, at: CGPoint(x: origin.x - CGFloat(first.origin.x), y: origin.y - CGFloat(first.origin.y)), in: ctx)
    }

    func attributes(font: Any?, fontSize: CGFloat, color: CGColor?) -> [NSAttributedString.Key: Any] {
        let size = fontSize > 0 ? fontSize : 12
        let resolved: UIFont
        switch font {
        case let f as UIFont: resolved = f.withSize(size)
        case let name as String: resolved = UIFont(name: name, size: size) ?? defaultFont(size: size)
        case let name as NSString: resolved = UIFont(name: name as String, size: size) ?? defaultFont(size: size)
        default: resolved = defaultFont(size: size)
        }
        var attributes: [NSAttributedString.Key: Any] = [.font: resolved]
        if let color { attributes[.foregroundColor] = UIColor(cgColor: color) }
        return attributes
    }

    func drawText(_ string: NSAttributedString, in bounds: CGRect, style: _CTTextBoxStyle, in ctx: CGContext) {
        let alignment: NSTextAlignment? = [1: .left, 2: .right, 3: .center, 4: .justified][style.alignment]
        let truncation: NSLineBreakMode? = [1: .byTruncatingHead, 2: .byTruncatingTail, 3: .byTruncatingMiddle][style.truncation]
        var text = string
        var result: _TKResult
        if style.wrapped {
            result = typeset(text, width: bounds.width, lineBreakMode: .byWordWrapping, alignment: alignment)
            // Truncate the last line that fits, when more follow.
            if let truncation {
                let fitting = max(1, result.lines.filter { $0.container == 0 && $0.usedRect.maxY <= bounds.height + 0.5 }.count)
                if fitting < result.lines.count || result.firstUnlaid < text.length {
                    result = typeset(text, width: bounds.width, maximumLines: fitting, lineBreakMode: truncation, alignment: alignment)
                }
            }
        } else if let truncation {
            // Each paragraph on one line, truncated at the width.
            text = Self.withLineBreakMode(truncation, text)
            result = typeset(text, width: bounds.width, alignment: alignment)
        } else {
            result = typeset(text, width: bounds.width, lineBreakMode: .byClipping, alignment: alignment)
        }
        let block = _Text.block(from: result, container: 0, textLength: text.length)
        ctx.saveGState()
        ctx.clip(to: bounds)
        _Text.draw(block, at: bounds.origin, maxHeight: bounds.height, in: ctx)
        ctx.restoreGState()
    }

    /// `text` with every paragraph's line break mode set to `mode`.
    private static func withLineBreakMode(_ mode: NSLineBreakMode, _ text: NSAttributedString) -> NSAttributedString {
        let copy = text._ownCopy()
        var styled: [(NSRange, NSParagraphStyle?)] = []
        copy.enumerateAttribute(.paragraphStyle, in: NSRange(location: 0, length: copy.length)) { value, range, _ in
            styled.append((range, value as? NSParagraphStyle))
        }
        for (range, style) in styled {
            let changed = (style?.mutableCopy() as? NSMutableParagraphStyle) ?? NSMutableParagraphStyle()
            changed.lineBreakMode = mode
            copy.addAttribute(.paragraphStyle, value: changed, range: range)
        }
        return copy
    }
}

extension UIColor: _CTColorCarrying {
    /// The color for CoreText's drawing.
    public var _ctCGColor: CGColor { cgColor }
}

extension UIFont: _CTTextEngineCarrying {
    /// The text engine, for CoreText and text layers to find through text set in this font.
    public var _ctTextEngine: any _CTTextEngine { _UIKitTextEngine.shared }
}

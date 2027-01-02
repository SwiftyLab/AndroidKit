import Foundation
import CoreGraphics
import UIKitFoundationShims
import FoundationNetworking
import QuartzCore
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport

extension _Text {
    /// Text blocks' and table cells' backgrounds and borders, offset by `origin`.
    static func drawDecorations(_ decorations: [_TKDecoration], at origin: CGPoint, in ctx: CGContext) {
        for d in decorations {
            let f = d.frame.offsetBy(dx: origin.x, dy: origin.y)
            ctx.saveGState()
            if let bg = d.background {
                ctx.setFillColor(bg.cgColor)
                ctx.fill(CGRect(x: f.minX + d.borders.left, y: f.minY + d.borders.top,
                                width: max(0, f.width - d.borders.left - d.borders.right),
                                height: max(0, f.height - d.borders.top - d.borders.bottom)))
            }
            // A border with no color set is drawn black.
            let edges: [(CGRectEdge, CGRect)] = [
                (.minYEdge, CGRect(x: f.minX, y: f.minY, width: f.width, height: d.borders.top)),
                (.maxYEdge, CGRect(x: f.minX, y: f.maxY - d.borders.bottom, width: f.width, height: d.borders.bottom)),
                (.minXEdge, CGRect(x: f.minX, y: f.minY, width: d.borders.left, height: f.height)),
                (.maxXEdge, CGRect(x: f.maxX - d.borders.right, y: f.minY, width: d.borders.right, height: f.height)),
            ]
            for (edge, rect) in edges where rect.width > 0 && rect.height > 0 {
                ctx.setFillColor((d.borderColors[edge] ?? .black).cgColor)
                ctx.fill(rect)
            }
            ctx.restoreGState()
        }
    }

    /// An attachment's image (or an adaptive image glyph's) in `frame`.
    static func drawAttachment(_ object: AnyObject, index: Int, frame: CGRect, container: NSTextContainer?) {
        if let attachment = object as? NSTextAttachment {
            guard !attachment.usesTextAttachmentView else { return }
            attachment.image(forBounds: CGRect(origin: .zero, size: frame.size), textContainer: container, characterIndex: index)?.draw(in: frame)
        } else if let glyph = object as? NSAdaptiveImageGlyph {
            glyph._imageValue?.draw(in: frame)
        }
    }

    /// An underline or strikethrough from `x0` to `x1` at `y` (its top), in the style's thickness, doubling
    /// and pattern.
    static func drawRule(style: Int, color: UIColor, from x0: CGFloat, to x1: CGFloat, y: CGFloat, thickness: CGFloat, in ctx: CGContext) {
        guard x1 > x0 else { return }
        let s = NSUnderlineStyle(rawValue: style)
        let thick = s.contains(.thick) ? thickness * 2 : thickness
        let pattern: [CGFloat]
        switch style & 0x700 {
        case NSUnderlineStyle.patternDot.rawValue: pattern = [1, 2]
        case NSUnderlineStyle.patternDash.rawValue: pattern = [4, 2]
        case NSUnderlineStyle.patternDashDot.rawValue: pattern = [4, 2, 1, 2]
        case NSUnderlineStyle.patternDashDotDot.rawValue: pattern = [4, 2, 1, 2, 1, 2]
        default: pattern = []
        }
        let rows: [CGFloat] = s.contains(.double) ? [y - thick, y + thick] : [y]
        ctx.saveGState()
        ctx.setFillColor(color.cgColor)
        for row in rows {
            if pattern.isEmpty {
                ctx.fill(CGRect(x: x0, y: row, width: x1 - x0, height: thick))
                continue
            }
            var x = x0, k = 0
            while x < x1 {
                let len = pattern[k % pattern.count] * thick
                if k % 2 == 0 { ctx.fill(CGRect(x: x, y: row, width: min(len, x1 - x), height: thick)) }
                x += len
                k += 1
            }
        }
        ctx.restoreGState()
    }
}

// MARK: - String drawing context

/// Asks string drawing to shrink text to fit (`minimumScaleFactor`), and reports the scale it used and the
/// bounds of what it drew.
open class NSStringDrawingContext: NSObject {
    var _actualScaleFactor: CGFloat = 1
    var _totalBounds: CGRect = .zero

    public override init() { super.init() }

    /// 0 (the default) or 1 means the text isn't shrunk.
    open var minimumScaleFactor: CGFloat = 0
    open var actualScaleFactor: CGFloat { _actualScaleFactor }
    open var totalBounds: CGRect { _totalBounds }

    // MARK: @generated stubs begin NSStringDrawingContext
    // MARK: @generated stubs end
}

extension NSAttributedString {
    /// The text with every font scaled by `scale`; characters without a font get the default 12 pt font, scaled.
    func _scaled(_ scale: CGFloat) -> NSAttributedString {
        guard scale != 1 else { return self }
        let copy = _ownCopy()
        let base = UIFont.systemFont(ofSize: 12)
        for run in copy._runs {
            let font = (run.attributes[.font] as? UIFont) ?? base
            copy.addAttribute(.font, value: font.withSize(font.pointSize * scale), range: run.range)
        }
        return copy
    }

    /// The layout string drawing uses: shrunk as far as `context.minimumScaleFactor` allows to fit `size`
    /// (its width for one line, its height for several), with the context's results set.
    func _drawingBlock(size: CGSize, options: NSStringDrawingOptions, context: NSStringDrawingContext?) -> _TextBlock {
        let multiline = options.contains(.usesLineFragmentOrigin)
        let width = multiline ? size.width : .infinity
        let maxLines = multiline ? 0 : 1
        func layout(_ scale: CGFloat) -> _TextBlock {
            _Text.layout(_scaled(scale), width: width > 0 ? width : .infinity, maximumLines: maxLines,
                         defaultFont: .systemFont(ofSize: 12 * scale))
        }
        func fits(_ b: _TextBlock) -> Bool {
            if multiline {
                return !(size.height > 0 && size.height.isFinite) || b.size.height <= size.height + 0.5
            }
            return !(size.width > 0 && size.width.isFinite) || b.size.width <= size.width + 0.5
        }
        var block = layout(1)
        var scale: CGFloat = 1
        if let context, context.minimumScaleFactor > 0, context.minimumScaleFactor < 1, !fits(block) {
            // The largest scale (to 1/100) that fits, down to the minimum.
            var lo = context.minimumScaleFactor, hi: CGFloat = 1
            var best = layout(lo)
            if fits(best) {
                for _ in 0..<7 {
                    let mid = (lo + hi) / 2
                    let b = layout(mid)
                    if fits(b) { lo = mid; best = b } else { hi = mid }
                }
            }
            scale = lo
            block = best
        }
        if let context {
            context._actualScaleFactor = scale
            context._totalBounds = CGRect(origin: .zero, size: block.size)
        }
        return block
    }
}

// MARK: - Attribute fixing and export

extension NSMutableAttributedString {
    /// Makes each paragraph's paragraph style its first character's, and removes attachments from characters
    /// other than U+FFFC.
    public func fixAttributes(in range: NSRange) {
        let ns = string as NSString
        let r = NSIntersectionRange(range, NSRange(location: 0, length: length))
        guard length > 0, r.location < length || r.length > 0 else { return }
        var paragraphs = ns.paragraphRange(for: r)
        if paragraphs.length == 0 { return }
        while paragraphs.length > 0 {
            let p = ns.paragraphRange(for: NSRange(location: paragraphs.location, length: 0))
            if p.length > 1 {
                let style = attribute(.paragraphStyle, at: p.location, effectiveRange: nil) as? NSParagraphStyle
                var uniform = true
                enumerateAttribute(.paragraphStyle, in: p, options: []) { value, _, stop in
                    if (value as? NSParagraphStyle) !== style { uniform = false; stop.pointee = true }
                }
                if !uniform {
                    if let style { addAttribute(.paragraphStyle, value: style, range: p) } else { removeAttribute(.paragraphStyle, range: p) }
                }
            }
            let next = NSMaxRange(p)
            guard next > paragraphs.location else { break }
            paragraphs = NSRange(location: next, length: max(0, NSMaxRange(paragraphs) - next))
        }
        var stray: [NSRange] = []
        enumerateAttribute(.attachment, in: r, options: []) { value, ar, _ in
            guard value != nil else { return }
            for i in ar.location..<NSMaxRange(ar) where ns.character(at: i) != 0xFFFC { stray.append(NSRange(location: i, length: 1)) }
        }
        for s in stray { removeAttribute(.attachment, range: s) }
    }
}

extension NSAttributedString {
    /// The document type of `documentAttributes[.documentType]`: a string, or a value whose raw value is one.
    private static func _documentType(_ dict: [NSAttributedString.DocumentAttributeKey: Any]) -> String? {
        switch dict[.documentType] {
        case let s as String: return s
        case let r as any RawRepresentable: return r.rawValue as? String
        default: return nil
        }
    }

    /// Exports `range` as plain text (`NSPlainText`, in `.characterEncoding`, UTF-8 by default), HTML
    /// (`NSHTML`) or RTF (`NSRTF`). RTFD, which needs file wrappers, and a missing document type throw
    /// `CocoaError(.fileWriteUnknown)`, as iOS does for documents it can't write.
    public func data(from range: NSRange, documentAttributes dict: [NSAttributedString.DocumentAttributeKey: Any] = [:]) throws -> Data {
        let r = NSIntersectionRange(range, NSRange(location: 0, length: length))
        let part = _ownSubstring(from: r)
        switch Self._documentType(dict) {
        case "NSPlainText":
            let raw = (dict[.characterEncoding] as? Int).map { UInt($0) } ?? (dict[.characterEncoding] as? UInt) ?? String.Encoding.utf8.rawValue
            guard let data = part.string.data(using: String.Encoding(rawValue: raw)) else { throw CocoaError(.fileWriteInapplicableStringEncoding) }
            return data
        case "NSHTML": return Data(part._html().utf8)
        case "NSRTF": return Data(part._rtf().utf8)
        default: throw CocoaError(.fileWriteUnknown)
        }
    }

    /// Reads a document: plain text (`NSPlainText`, in `.characterEncoding`, UTF-8 by default) or HTML (`NSHTML`).
    /// Without a `.documentType` it's HTML when it starts with a tag, plain text otherwise. `dict` gets the
    /// document type and, for plain text, the encoding.
    ///
    /// Differs from iOS: there's no web engine behind HTML, so it reads headings, paragraphs, line breaks, bold,
    /// italic, underline, lists, preformatted text and character entities, in the system font at 12 points, as
    /// `UIMarkupTextPrintFormatter` does; CSS, images, tables and links' targets are left out. RTF and RTFD throw
    /// `CocoaError(.featureUnsupported)`; text that isn't in the encoding throws `CocoaError(.fileReadInapplicableStringEncoding)`.
    public convenience init(
        data: Data, options: [NSAttributedString.DocumentReadingOptionKey: Any] = [:],
        documentAttributes dict: AutoreleasingUnsafeMutablePointer<NSDictionary?>?
    ) throws {
        func name(_ value: Any?) -> String? {
            switch value {
            case let s as String: return s
            case let r as any RawRepresentable: return r.rawValue as? String
            default: return nil
            }
        }
        let raw = (options[.characterEncoding] as? Int).map { UInt($0) } ?? (options[.characterEncoding] as? UInt)
            ?? String.Encoding.utf8.rawValue
        let encoding = String.Encoding(rawValue: raw)
        guard let text = String(data: data, encoding: encoding) else { throw CocoaError(.fileReadInapplicableStringEncoding) }
        let type = name(options[.documentType])
            ?? (text.drop { $0.isWhitespace }.hasPrefix("<") ? "NSHTML" : text.hasPrefix("{\\rtf") ? "NSRTF" : "NSPlainText")
        let result: NSAttributedString
        switch type {
        case "NSPlainText": result = NSAttributedString(string: text)
        case "NSHTML": result = _HTMLText.attributedString(text)
        default: throw CocoaError(.featureUnsupported)
        }
        if let dict {
            var attributes: [String: Any] = [NSAttributedString.DocumentAttributeKey.documentType.rawValue: type]
            if type == "NSPlainText" { attributes[NSAttributedString.DocumentAttributeKey.characterEncoding.rawValue] = raw }
            dict.pointee = NSDictionary(dictionary: attributes)
        }
        self.init(attributedString: result)
    }

    /// Reads the document at a file URL, as `init(data:options:documentAttributes:)` does.
    public convenience init(
        url: URL, options: [NSAttributedString.DocumentReadingOptionKey: Any] = [:],
        documentAttributes dict: AutoreleasingUnsafeMutablePointer<NSDictionary?>?
    ) throws {
        try self.init(data: Data(contentsOf: url), options: options, documentAttributes: dict)
    }

    /// File wrappers have no contents on Android, so this throws `CocoaError(.featureUnsupported)`.
    public func fileWrapper(from range: NSRange, documentAttributes dict: [NSAttributedString.DocumentAttributeKey: Any] = [:]) throws -> FileWrapper {
        throw CocoaError(.featureUnsupported)
    }

    private static func _hex(_ color: UIColor) -> String {
        let c = color._components
        func h(_ v: CGFloat) -> String { let s = String(Int((max(0, min(1, v)) * 255).rounded()), radix: 16); return s.count == 1 ? "0" + s : s }
        return "#" + h(c.r) + h(c.g) + h(c.b)
    }

    func _html() -> String {
        var body = ""
        let ns = string as NSString
        enumerateAttributes(in: NSRange(location: 0, length: length), options: []) { attrs, range, _ in
            var text = ns.substring(with: range)
                .replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
                .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\n", with: "<br>\n")
            var css: [String] = []
            if let font = attrs[.font] as? UIFont {
                css.append("font-size: \(Self._num(font.pointSize))px")
                let traits = font.fontDescriptor.symbolicTraits
                if traits.contains(.traitBold) { css.append("font-weight: bold") }
                if traits.contains(.traitItalic) { css.append("font-style: italic") }
            }
            if let color = attrs[.foregroundColor] as? UIColor { css.append("color: \(Self._hex(color))") }
            if let color = attrs[.backgroundColor] as? UIColor { css.append("background-color: \(Self._hex(color))") }
            var deco: [String] = []
            if (_Text.number(attrs[.underlineStyle]) ?? 0) != 0 { deco.append("underline") }
            if (_Text.number(attrs[.strikethroughStyle]) ?? 0) != 0 { deco.append("line-through") }
            if !deco.isEmpty { css.append("text-decoration: " + deco.joined(separator: " ")) }
            if !css.isEmpty { text = "<span style=\"\(css.joined(separator: "; "))\">\(text)</span>" }
            if let link = attrs[.link] {
                let href = (link as? URL)?.absoluteString ?? "\(link)"
                text = "<a href=\"\(href.replacingOccurrences(of: "\"", with: "&quot;"))\">\(text)</a>"
            }
            body += text
        }
        return "<!DOCTYPE html>\n<html>\n<head>\n<meta http-equiv=\"Content-Type\" content=\"text/html; charset=UTF-8\">\n</head>\n<body>\n"
            + body + "\n</body>\n</html>\n"
    }

    private static func _num(_ v: CGFloat) -> String { v == v.rounded() ? String(Int(v)) : String(Double(v)) }

    func _rtf() -> String {
        var colors: [String] = []
        var fonts: [String] = []
        func colorIndex(_ c: UIColor) -> Int {
            let k = c._components
            let entry = "\\red\(Int(k.r * 255))\\green\(Int(k.g * 255))\\blue\(Int(k.b * 255));"
            if let i = colors.firstIndex(of: entry) { return i + 1 }
            colors.append(entry)
            return colors.count
        }
        func fontIndex(_ f: UIFont) -> Int {
            let name = f.familyName.hasPrefix(".") ? "Helvetica" : f.familyName
            if let i = fonts.firstIndex(of: name) { return i }
            fonts.append(name)
            return fonts.count - 1
        }
        var body = ""
        let ns = string as NSString
        enumerateAttributes(in: NSRange(location: 0, length: length), options: []) { attrs, range, _ in
            var codes = ""
            let font = (attrs[.font] as? UIFont) ?? .systemFont(ofSize: 12)
            codes += "\\f\(fontIndex(font))\\fs\(Int((font.pointSize * 2).rounded()))"
            let traits = font.fontDescriptor.symbolicTraits
            codes += traits.contains(.traitBold) ? "\\b" : "\\b0"
            codes += traits.contains(.traitItalic) ? "\\i" : "\\i0"
            codes += (_Text.number(attrs[.underlineStyle]) ?? 0) != 0 ? "\\ul" : "\\ulnone"
            codes += (_Text.number(attrs[.strikethroughStyle]) ?? 0) != 0 ? "\\strike" : "\\strike0"
            if let c = attrs[.foregroundColor] as? UIColor { codes += "\\cf\(colorIndex(c))" } else { codes += "\\cf0" }
            var text = ""
            for unit in ns.substring(with: range).utf16 {
                switch unit {
                case 0x5C: text += "\\\\"
                case 0x7B: text += "\\{"
                case 0x7D: text += "\\}"
                case 0x0A: text += "\\\n"
                case 0x09: text += "\\tab "
                case 0..<0x80: text += String(UnicodeScalar(UInt8(unit)))
                default: text += "\\uc0\\u\(Int(Int16(bitPattern: unit))) "
                }
            }
            body += "{" + codes + " " + text + "}"
        }
        let fontTable = fonts.enumerated().map { "\\f\($0.offset)\\fnil \($0.element);" }.joined()
        return "{\\rtf1\\ansi\\ansicpg1252\\cocoartf2\n{\\fonttbl\(fontTable)}\n{\\colortbl;\(colors.joined())}\n" + body + "\n}"
    }
}

// MARK: - Constants

public var NSControlCharacterZeroAdvancementAction: Int { NSLayoutManager.ControlCharacterAction.zeroAdvancement.rawValue }
public var NSControlCharacterWhitespaceAction: Int { NSLayoutManager.ControlCharacterAction.whitespace.rawValue }
public var NSControlCharacterHorizontalTabAction: Int { NSLayoutManager.ControlCharacterAction.horizontalTab.rawValue }
public var NSControlCharacterLineBreakAction: Int { NSLayoutManager.ControlCharacterAction.lineBreak.rawValue }
public var NSControlCharacterParagraphBreakAction: Int { NSLayoutManager.ControlCharacterAction.paragraphBreak.rawValue }
public var NSControlCharacterContainerBreakAction: Int { NSLayoutManager.ControlCharacterAction.containerBreak.rawValue }

/// The deprecated `UITextInput` style keys: the attributed string keys they stand for.
public var UITextInputTextBackgroundColorKey: String { NSAttributedString.Key.backgroundColor.rawValue }
public var UITextInputTextColorKey: String { NSAttributedString.Key.foregroundColor.rawValue }
public var UITextInputTextFontKey: String { NSAttributedString.Key.font.rawValue }

extension CTTextAlignment {
    public init(_ nsTextAlignment: NSTextAlignment) {
        switch nsTextAlignment {
        case .left: self = .left
        case .center: self = .center
        case .right: self = .right
        case .justified: self = .justified
        case .natural: self = .natural
        }
    }
}

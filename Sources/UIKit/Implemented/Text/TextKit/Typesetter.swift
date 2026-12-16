import Foundation
import CoreGraphics
import UIKitFoundationShims
import TextEngine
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

// TextKit 1's typesetter: lays attributed text out into line fragments, container by container. Each line
// asks its container for a line fragment rect (so text flows around exclusion paths), breaks by word or
// character, places tabs at the paragraph's tab stops, makes room for attachments, draws list markers in
// the indent, lays out text blocks and tables, and truncates. Glyphs map one to one to UTF-16 characters:
// a cluster's glyphs belong to its first character, and the rest of the cluster has none (null glyphs).

/// A laid-out line fragment.
struct _TKLine {
    /// The characters (= glyphs) it holds, including a paragraph's terminator.
    var range: NSRange
    var rect: CGRect
    var usedRect: CGRect
    var container: Int
    /// The line as TextEngine draws it, in container coordinates. Its `utf16Range` leaves out the terminator.
    var line: TextLine
    /// For each run in `line.runs`, the character each glyph belongs to.
    var runChars: [[Int]]
    /// List markers and ellipses: drawn, but not part of the text.
    var extraRuns: [PositionedRun] = []
    /// Attachments (`NSTextAttachment` or `NSAdaptiveImageGlyph`): character index and frame (container
    /// coordinates, y down).
    var attachments: [(index: Int, frame: CGRect, object: AnyObject)] = []
    /// Characters hidden by an ellipsis.
    var truncated: NSRange?
    var baseline: CGFloat { CGFloat(line.baseline) }
}

/// A text block's or table cell's background and borders.
struct _TKDecoration {
    var container: Int
    /// The border box.
    var frame: CGRect
    var background: UIColor?
    /// Border widths (top, left, bottom, right) and colors.
    var borders: UIEdgeInsets
    var borderColors: [CGRectEdge: UIColor]
    var range: NSRange
}

struct _TKResult {
    var lines: [_TKLine] = []
    var decorations: [_TKDecoration] = []
    var styles: [_TextStyle] = []
    var extraRect: CGRect = .zero
    var extraUsedRect: CGRect = .zero
    var extraContainer: Int?
    /// The extra line as the editor sees it (an empty line after a final newline, or for empty text).
    var extraLine: TextLine?
    var firstUnlaid = 0
}

/// What the layout manager tells the typesetter beyond the text and containers.
struct _TKSettings {
    var defaultFont: UIFont = .systemFont(ofSize: 12)
    var defaultColor: UIColor = .black
    /// Overrides every paragraph's alignment (labels).
    var alignment: NSTextAlignment?
    /// The alignment of paragraphs that don't set one (text views).
    var defaultAlignment: NSTextAlignment = .natural
    /// Overrides every paragraph's line break mode: wrapping modes wrap, truncating ones truncate the last line.
    var lineBreakMode: NSLineBreakMode?
    var usesFontLeading = true
    var showsControlCharacters = false
    /// Glyphs a delegate made null: not shown, no advance.
    var hidden: Set<Int> = []
    /// Attachment sizes set with `setAttachmentSize(_:forGlyphRange:)`.
    var attachmentSizes: [Int: CGSize] = [:]
    /// The font of an empty text's line and of the line after a final newline.
    var typingFont: UIFont?
    /// For one paragraph laid out on its own (TextKit 2): its list marker, or `.some(nil)` for none.
    var paragraphMarker: String??
}

final class _Typesetter {
    let text: NSAttributedString
    let ns: NSString
    let containers: [NSTextContainer]
    let settings: _TKSettings
    weak var layoutManager: NSLayoutManager?
    var result = _TKResult()

    init(text: NSAttributedString, containers: [NSTextContainer], settings: _TKSettings, layoutManager: NSLayoutManager?) {
        self.text = text
        self.ns = text.string as NSString
        self.containers = containers
        self.settings = settings
        self.layoutManager = layoutManager
    }

    private var delegate: (any NSLayoutManagerDelegate)? { layoutManager?.delegate }

    // MARK: Flow

    struct Flow {
        var container = 0
        var y: CGFloat = 0
        var lines = 0
    }

    /// A paragraph: its content and the terminator after it.
    struct ParagraphRange {
        var content: NSRange
        var terminator: Int
        var end: Int { NSMaxRange(content) + terminator }
        var isContainerBreak = false
    }

    private var paragraphs: [ParagraphRange] = []
    private var markers: [Int: String] = [:]
    private var flowEnded = false

    func run() -> _TKResult {
        result.firstUnlaid = ns.length
        guard !containers.isEmpty else {
            result.firstUnlaid = 0
            return result
        }
        paragraphs = Self.paragraphRanges(ns)
        markers = listMarkers()
        var flow = Flow()
        var p = 0
        while p < paragraphs.count, !flowEnded {
            if let first = paragraphStyle(p)?.textBlocks.first {
                let group = blockGroup(from: p, outer: first)
                layoutBlockGroup(group, outer: first, flow: &flow)
                p = group.upperBound
                continue
            }
            layoutParagraph(p, region: nil, flow: &flow)
            if paragraphs[p].isContainerBreak, !flowEnded {
                flow.container += 1
                flow.y = 0
                flow.lines = 0
                if flow.container >= containers.count {
                    result.firstUnlaid = paragraphs[p].end
                    flowEnded = true
                }
            }
            p += 1
        }
        if !flowEnded { addExtraLine(flow: flow) }
        alignUnlimitedWidth()
        return result
    }

    static func paragraphRanges(_ ns: NSString) -> [ParagraphRange] {
        var out: [ParagraphRange] = []
        let n = ns.length
        var start = 0, i = 0
        while i < n {
            let c = ns.character(at: i)
            if c == 10 || c == 13 || c == 0x2029 || c == 0x0C {
                var t = 1
                if c == 13, i + 1 < n, ns.character(at: i + 1) == 10 { t = 2 }
                var r = ParagraphRange(content: NSRange(location: start, length: i - start), terminator: t)
                r.isContainerBreak = c == 0x0C
                out.append(r)
                i += t
                start = i
            } else {
                i += 1
            }
        }
        if start < n { out.append(ParagraphRange(content: NSRange(location: start, length: n - start), terminator: 0)) }
        return out
    }

    private func paragraphStyle(_ p: Int) -> NSParagraphStyle? {
        let loc = paragraphs[p].content.location
        guard loc < ns.length else { return nil }
        return text.attribute(.paragraphStyle, at: loc, effectiveRange: nil) as? NSParagraphStyle
    }

    // MARK: Lists

    /// Each list paragraph's marker, as shown (ordered markers get a period, as TextKit shows them).
    private func listMarkers() -> [Int: String] {
        if let marker = settings.paragraphMarker { return marker.map { [0: $0] } ?? [:] }
        return Self.listMarkers(paragraphs.indices.map { paragraphStyle($0)?.textLists ?? [] })
    }

    /// The markers of paragraphs, by index, from the lists each is in.
    static func listMarkers(_ textLists: [[NSTextList]]) -> [Int: String] {
        var out: [Int: String] = [:]
        var counters: [ObjectIdentifier: Int] = [:]
        var previous: [NSTextList] = []
        var shown: [ObjectIdentifier: String] = [:]
        for (p, lists) in textLists.enumerated() {
            guard let list = lists.last else {
                counters.removeAll(); shown.removeAll(); previous = []
                continue
            }
            // Lists the previous paragraph was in that this one isn't (deeper ones) start over next time.
            var common = 0
            while common < min(previous.count, lists.count), previous[common] === lists[common] { common += 1 }
            for l in previous[common...] where !lists.contains(where: { $0 === l }) { counters[ObjectIdentifier(l)] = nil }
            previous = lists
            let id = ObjectIdentifier(list)
            let number = counters[id].map { $0 + 1 } ?? list.startingItemNumber
            counters[id] = number
            var marker = list.marker(forItemNumber: number)
            if list.listOptions.contains(.prependEnclosingMarker), lists.count > 1,
               let parent = shown[ObjectIdentifier(lists[lists.count - 2])] {
                marker = parent + "." + marker
            }
            shown[id] = marker
            if list.isOrdered, list.markerFormat.rawValue.hasPrefix("{"), list.markerFormat.rawValue.hasSuffix("}") { marker += "." }
            out[p] = marker
        }
        return out
    }

    // MARK: Paragraph content

    enum Special { case none, tab, attachment(NSTextAttachment), adaptive(NSAdaptiveImageGlyph), lineBreak, hidden }

    struct SpanInfo {
        var font: UIFont
        var tag: Int
        var baselineOffset: CGFloat
    }

    /// A paragraph's characters as scalars, shaped.
    struct Content {
        var start = 0
        var length = 0
        var orig: [Unicode.Scalar] = []
        var u16: [Int] = []
        var adv: [CGFloat] = []
        var cluster: [Bool] = []
        var span: [Int] = []
        var spans: [SpanInfo] = []
        var special: [Special] = []
        var shaped: ShapedParagraph?
        var count: Int { orig.count }
        func index(_ s: Int) -> Int { start + (s < orig.count ? u16[s] : length) }
    }

    private func makeStyle(_ attrs: [NSAttributedString.Key: Any]) -> Int {
        let underline = Int(_Text.number(attrs[.underlineStyle]) ?? 0)
        let strike = Int(_Text.number(attrs[.strikethroughStyle]) ?? 0)
        var style = _TextStyle(color: (attrs[.foregroundColor] as? UIColor) ?? settings.defaultColor,
                               backgroundColor: attrs[.backgroundColor] as? UIColor,
                               underline: underline != 0, strikethrough: strike != 0, shadow: attrs[.shadow] as? NSShadow)
        style.underlineStyle = underline
        style.strikethroughStyle = strike
        style.underlineColor = attrs[.underlineColor] as? UIColor
        style.strikethroughColor = attrs[.strikethroughColor] as? UIColor
        result.styles.append(style)
        return result.styles.count - 1
    }

    private func content(of range: NSRange) -> Content {
        var c = Content()
        c.start = range.location
        c.length = range.length
        var teSpans: [TextSpan] = []
        var estimate = false
        var faces: [FontFace?] = []
        text.enumerateAttributes(in: range, options: []) { attrs, r, _ in
            let font = (attrs[.font] as? UIFont) ?? settings.defaultFont
            let tag = makeStyle(attrs)
            let spanIndex = c.spans.count
            c.spans.append(SpanInfo(font: font, tag: tag, baselineOffset: _Text.number(attrs[.baselineOffset]) ?? 0))
            let attachment = attrs[.attachment] as? NSTextAttachment
            let adaptive = attrs[.adaptiveImageGlyph] as? NSAdaptiveImageGlyph
            var shapedScalars = String.UnicodeScalarView()
            var offset = r.location - range.location
            for s in ns.substring(with: r).unicodeScalars {
                let index = range.location + offset
                var special = Special.none
                var shape = s
                switch s.value {
                case 0x09: special = .tab; shape = " "
                case 0xFFFC where attachment != nil: special = .attachment(attachment!); shape = " "
                case 0xFFFC where adaptive != nil: special = .adaptive(adaptive!); shape = " "
                case 0x2028, 0x0B: special = .lineBreak; shape = " "
                case 0x00...0x1F, 0x7F:
                    if settings.showsControlCharacters {
                        shape = Unicode.Scalar(s.value == 0x7F ? 0x2421 : 0x2400 + s.value)!
                    } else {
                        special = .hidden; shape = " "
                    }
                default: break
                }
                if settings.hidden.contains(index) { special = .hidden }
                c.orig.append(s)
                c.u16.append(offset)
                c.span.append(spanIndex)
                c.special.append(special)
                shapedScalars.append(shape)
                offset += s.utf16.count
            }
            if let face = font._face {
                teSpans.append(TextSpan(text: String(shapedScalars), face: face, size: Float(font.pointSize),
                                        kern: Float(_Text.number(attrs[.kern]) ?? 0)))
            } else {
                estimate = true
            }
            faces.append(font._face)
        }
        c.adv = Array(repeating: 0, count: c.orig.count)
        c.cluster = Array(repeating: true, count: c.orig.count)
        if !estimate, !teSpans.isEmpty {
            let shaped = ShapedParagraph(spans: teSpans, fonts: _Fonts.collection)
            c.shaped = shaped
            for i in c.orig.indices where i < shaped.advances.count {
                c.adv[i] = CGFloat(shaped.advances[i])
                c.cluster[i] = shaped.clusterStarts[i]
            }
        } else {
            // No font to shape with: half an em a character, as `_Text.estimate` measures.
            for i in c.orig.indices { c.adv[i] = c.spans[c.span[i]].font.pointSize / 2 }
        }
        for i in c.orig.indices {
            switch c.special[i] {
            case .hidden, .lineBreak: c.adv[i] = 0
            default: break
            }
        }
        return c
    }

    // MARK: Line metrics

    private func lineHeightBase(_ font: UIFont) -> (ascent: CGFloat, descent: CGFloat, leading: CGFloat) {
        (font.ascender, -font.descender, settings.usesFontLeading ? max(0, font.leading) : 0)
    }

    /// The line's ascent and descent over its spans and attachments.
    private func metrics(_ c: Content, _ range: Range<Int>, attachmentBounds: [Int: CGRect], fallback: UIFont)
        -> (ascent: CGFloat, descent: CGFloat, leading: CGFloat) {
        var ascent: CGFloat = 0, descent: CGFloat = 0, leading: CGFloat = 0
        var seen = Set<Int>()
        var any = false
        for i in range {
            if let b = attachmentBounds[i] {
                ascent = max(ascent, b.maxY); descent = max(descent, -b.minY); any = true
            }
            guard seen.insert(c.span[i]).inserted else { continue }
            let span = c.spans[c.span[i]]
            let m = lineHeightBase(span.font)
            ascent = max(ascent, m.ascent + span.baselineOffset)
            descent = max(descent, m.descent - span.baselineOffset)
            leading = max(leading, m.leading)
            any = true
        }
        if !any {
            let m = lineHeightBase(fallback)
            return m
        }
        return (ascent, descent, leading)
    }

    private func lineHeight(_ m: (ascent: CGFloat, descent: CGFloat, leading: CGFloat), style: NSParagraphStyle?) -> CGFloat {
        var h = m.ascent + m.descent + m.leading
        if let style {
            if style.lineHeightMultiple > 0 { h *= style.lineHeightMultiple }
            if style.minimumLineHeight > 0 { h = max(h, style.minimumLineHeight) }
            if style.maximumLineHeight > 0 { h = min(h, style.maximumLineHeight) }
        }
        return h
    }

    // MARK: Paragraph layout

    /// Where a block's content goes: a fixed column instead of the container's line fragments.
    struct Region {
        var x: CGFloat
        var width: CGFloat
    }

    private func alignment(_ style: NSParagraphStyle?) -> NSTextAlignment {
        if let alignment = settings.alignment { return alignment }
        guard let own = style?.alignment, own != .natural else { return settings.defaultAlignment }
        return own
    }

    private func breakMode(_ style: NSParagraphStyle?) -> NSLineBreakMode {
        let mode = style?.lineBreakMode ?? .byWordWrapping
        if let override = settings.lineBreakMode {
            switch override {
            case .byCharWrapping, .byClipping: return override
            default: return mode == .byCharWrapping ? .byCharWrapping : .byWordWrapping
            }
        }
        return mode
    }

    /// The truncation the last allowed line gets (the container's mode, or the label's).
    private func finalLineMode(_ container: NSTextContainer) -> NSLineBreakMode {
        settings.lineBreakMode ?? container.lineBreakMode
    }

    private static func truncates(_ m: NSLineBreakMode) -> Bool {
        m == .byTruncatingHead || m == .byTruncatingTail || m == .byTruncatingMiddle
    }

    /// Lays out paragraph `p` from `flow`, in `region` or in the containers.
    private func layoutParagraph(_ p: Int, region: Region?, flow: inout Flow) {
        let range = paragraphs[p]
        let style = paragraphStyle(p)
        var c = content(of: range.content)
        let isLastParagraph = p == paragraphs.count - 1
        let paragraphFont: UIFont = {
            let loc = range.content.length > 0 ? range.content.location : range.content.location
            if loc < ns.length, let f = text.attribute(.font, at: loc, effectiveRange: nil) as? UIFont { return f }
            if loc > 0, loc - 1 < ns.length, let f = text.attribute(.font, at: loc - 1, effectiveRange: nil) as? UIFont { return f }
            return settings.defaultFont
        }()
        let mode = breakMode(style)
        let singleLine = Self.truncates(mode) || mode == .byClipping
        let marker = markers[p]
        let level = style?.textLists.count ?? 0
        var markerRuns: [PositionedRun] = []
        var markerWidth: CGFloat = 0
        if let marker {
            let tag = makeStyle(range.content.length > 0 || range.content.location < ns.length
                                ? text.attributes(at: min(range.content.location, max(0, ns.length - 1)), effectiveRange: nil) : [:])
            (markerRuns, markerWidth) = shapeExtra(marker, font: paragraphFont, tag: tag)
        }
        var headIndent = style?.headIndent ?? 0
        var firstIndent = style?.firstLineHeadIndent ?? 0
        if level > 0 {
            let listIndent = CGFloat(level - 1) * 24 + max(24, markerWidth + 8)
            headIndent = max(headIndent, listIndent)
            firstIndent = max(firstIndent, listIndent)
        }
        let tail = style?.tailIndent ?? 0

        var s = 0
        var first = true
        var attachmentBounds: [Int: CGRect] = [:]
        repeat {
            guard flow.container < containers.count else {
                result.firstUnlaid = c.index(s)
                flowEnded = true
                return
            }
            let container = containers[flow.container]
            let limits = container._layoutSize
            let padding = container.lineFragmentPadding
            let regionX = region?.x ?? 0
            let regionWidth = region?.width ?? limits.width
            // The last line the container allows.
            if region == nil, container.maximumNumberOfLines > 0, flow.lines >= container.maximumNumberOfLines {
                nextContainer(&flow, at: c.index(s))
                continue
            }
            let isFinalAllowed = region == nil && container.maximumNumberOfLines > 0 && flow.lines == container.maximumNumberOfLines - 1
            let startFont = s < c.count ? c.spans[c.span[s]].font : paragraphFont
            let guessHeight = lineHeight(lineHeightBase(startFont), style: style)
            let charIndex = c.index(s)
            var before: CGFloat = 0
            if first, flow.y > 0 || p > 0 {
                before = style?.paragraphSpacingBefore ?? 0
                if let delegate, let lm = layoutManager,
                   let v = _OptionalRequirement.probe({ delegate.layoutManager(lm, paragraphSpacingBeforeGlyphAt: charIndex,
                                                                               withProposedLineFragmentRect: CGRect(x: regionX, y: flow.y, width: regionWidth, height: guessHeight)) }) {
                    before = v
                }
                if flow.y == 0 { before = 0 }
            }
            var proposed = CGRect(x: regionX, y: flow.y, width: regionWidth, height: before + guessHeight)
            var remaining = CGRect.zero
            var frag: CGRect
            if region != nil {
                frag = proposed
            } else {
                frag = container.lineFragmentRect(forProposedRect: proposed, at: charIndex, writingDirection: .leftToRight, remaining: &remaining)
                if frag.isEmpty {
                    let exclusionBottom = container.exclusionPaths.map { $0.bounds.maxY }.max() ?? -.infinity
                    if proposed.maxY > limits.height || proposed.minY > exclusionBottom || container.exclusionPaths.isEmpty {
                        nextContainer(&flow, at: charIndex)
                        continue
                    }
                    flow.y += max(1, guessHeight / 4)
                    continue
                }
            }
            // Attachments' sizes (once per paragraph, with the first line's rect).
            if first {
                for i in 0..<c.count {
                    switch c.special[i] {
                    case .attachment(let a):
                        var b = a.attachmentBounds(for: container, proposedLineFragment: frag, glyphPosition: .zero, characterIndex: c.index(i))
                        if let size = settings.attachmentSizes[c.index(i)] { b.size = size }
                        attachmentBounds[i] = b
                        c.adv[i] = b.width + 2 * a.lineLayoutPadding
                    case .adaptive:
                        let m = lineHeightBase(c.spans[c.span[i]].font)
                        let side = m.ascent + m.descent
                        attachmentBounds[i] = CGRect(x: 0, y: -m.descent, width: side, height: side)
                        c.adv[i] = side
                    default: break
                    }
                }
            }
            // One band: a fragment, then the rest of the line beside an exclusion.
            var bandBottom = frag.maxY
            var fragmentRect = frag
            var bandFirst = true
            var heightRetried = false
            while true {
                let indent = bandFirst ? (first ? firstIndent : headIndent) : 0
                let tabOrigin = regionX + padding
                let textStart = fragmentRect.minX + padding + (bandFirst ? max(0, indent - max(0, fragmentRect.minX - regionX)) : 0)
                var textEnd = fragmentRect.maxX - padding
                if tail > 0 { textEnd = min(textEnd, regionX + padding + tail) } else if tail < 0 { textEnd = min(textEnd, regionX + regionWidth - padding + tail) }
                let available = max(0, textEnd - textStart)
                let wraps = !(singleLine || limits.width >= .greatestFiniteMagnitude / 2 && region == nil)
                var lb = breakLine(c, from: s, available: available, penStart: textStart - tabOrigin, style: style, mode: mode, wraps: wraps)
                let moreAfter = lb.end < c.count || !isLastParagraph
                var truncateMode: NSLineBreakMode?
                if singleLine, Self.truncates(mode), lb.width > available + 0.01 {
                    truncateMode = mode
                } else if isFinalAllowed, moreAfter, Self.truncates(finalLineMode(container)) {
                    truncateMode = finalLineMode(container)
                    lb = breakLine(c, from: s, available: .greatestFiniteMagnitude, penStart: textStart - tabOrigin, style: style,
                                   mode: .byClipping, wraps: false)
                }
                let m = metrics(c, s..<lb.end, attachmentBounds: attachmentBounds, fallback: paragraphFont)
                let height = lineHeight(m, style: style)
                if region == nil, bandFirst, !heightRetried, height > guessHeight + 0.5 {
                    // A taller line than the first font suggested: ask for a rect that tall.
                    heightRetried = true
                    proposed.size.height = before + height
                    var rem = CGRect.zero
                    let taller = container.lineFragmentRect(forProposedRect: proposed, at: charIndex, writingDirection: .leftToRight, remaining: &rem)
                    if !taller.isEmpty, abs(taller.width - fragmentRect.width) > 0.5 || abs(taller.minX - fragmentRect.minX) > 0.5 {
                        fragmentRect = taller
                        remaining = rem
                        frag = taller
                        continue
                    }
                    if !taller.isEmpty { remaining = rem }
                }
                let lineTop = fragmentRect.minY + (bandFirst ? before : 0)
                let baseline = lineTop + (height - m.descent)
                var built = buildLine(c, lb, textStart: textStart, available: available, baseline: baseline, style: style,
                                      isParagraphEnd: lb.end >= c.count, truncate: truncateMode, attachmentBounds: attachmentBounds)
                let isLastLine = lb.end >= c.count || truncateMode != nil
                // Line spacing after every line but the text's last; paragraph spacing after the paragraph.
                var after: CGFloat = 0
                let lastGlyph = max(c.start, c.index(lb.end) - 1)
                if !(isLastLine && isLastParagraph) {
                    after = style?.lineSpacing ?? 0
                    if let delegate, let lm = layoutManager,
                       let v = _OptionalRequirement.probe({ delegate.layoutManager(lm, lineSpacingAfterGlyphAt: lastGlyph,
                                                                                   withProposedLineFragmentRect: fragmentRect) }) {
                        after = v
                    }
                }
                if isLastLine, !isLastParagraph {
                    var spacing = style?.paragraphSpacing ?? 0
                    if let delegate, let lm = layoutManager,
                       let v = _OptionalRequirement.probe({ delegate.layoutManager(lm, paragraphSpacingAfterGlyphAt: lastGlyph,
                                                                                   withProposedLineFragmentRect: fragmentRect) }) {
                        spacing = v
                    }
                    after += spacing
                }
                var rect = CGRect(x: fragmentRect.minX, y: fragmentRect.minY, width: fragmentRect.width,
                                  height: (bandFirst ? before : 0) + height + after)
                var used = CGRect(x: max(fragmentRect.minX, built.minX - padding), y: lineTop,
                                  width: 0, height: height)
                used.size.width = max(0, min(fragmentRect.maxX, built.maxX + padding) - used.minX)
                if lb.start == lb.end, c.count == 0 { used.size.width = 2 * padding; used.origin.x = fragmentRect.minX }
                // The whole line's characters: a paragraph's last line takes its terminator.
                let startIndex = c.index(lb.start)
                let endIndex = isLastLine ? range.end : c.index(lb.end)
                var glyphRange = NSRange(location: startIndex, length: endIndex - startIndex)
                var baselineOffset = baseline - rect.minY
                if let delegate, let lm = layoutManager {
                    var r = rect, u = used, b = baselineOffset
                    let changed = _OptionalRequirement.probe {
                        delegate.layoutManager(lm, shouldSetLineFragmentRect: &r, lineFragmentUsedRect: &u, baselineOffset: &b,
                                               in: container, forGlyphRange: glyphRange)
                    } ?? false
                    if changed {
                        let dy = (r.minY + b) - (rect.minY + baselineOffset)
                        rect = r; used = u; baselineOffset = b
                        if dy != 0 { built.shift(dy: dy) }
                    }
                }
                glyphRange.length = max(0, glyphRange.length)
                built.line.origin = SIMD2(Float(rect.minX), Float(used.minY))
                built.line.height = Float(used.height)
                built.line.ascent = Float(rect.minY + baselineOffset - used.minY)
                built.line.descent = max(0, Float(used.height) - built.line.ascent)
                if first, bandFirst, !markerRuns.isEmpty {
                    let x = textStart - 8 - markerWidth
                    for var run in markerRuns {
                        for k in run.positions.indices { run.positions[k] = SIMD2(run.positions[k].x + Float(x), Float(rect.minY + baselineOffset)) }
                        built.extraRuns.append(run)
                    }
                }
                result.lines.append(_TKLine(range: glyphRange, rect: rect, usedRect: used, container: flow.container, line: built.line,
                                            runChars: built.runChars, extraRuns: built.extraRuns, attachments: built.attachments,
                                            truncated: built.truncated))
                bandBottom = max(bandBottom, rect.maxY)
                s = lb.end
                first = false
                if truncateMode != nil {
                    s = c.count
                    if isFinalAllowed, region == nil {
                        flow.y = bandBottom
                        flow.lines += 1
                        // The container is full: the rest of the text goes to the next one.
                        let next = range.end
                        flow.container += 1
                        flow.y = 0
                        flow.lines = 0
                        if flow.container >= containers.count {
                            result.firstUnlaid = next
                            flowEnded = true
                        }
                        return
                    }
                    break
                }
                guard s < c.count, !lb.forced, region == nil, !remaining.isEmpty else { break }
                fragmentRect = remaining
                remaining = .zero
                bandFirst = false
                // What's left of the band, beside an exclusion.
                var rem = CGRect.zero
                let next = container.lineFragmentRect(forProposedRect: fragmentRect, at: c.index(s), writingDirection: .leftToRight, remaining: &rem)
                if next.isEmpty { break }
                fragmentRect = next
                remaining = rem
            }
            flow.y = bandBottom
            if region == nil { flow.lines += 1 }
        } while s < c.count
    }

    private func nextContainer(_ flow: inout Flow, at index: Int) {
        flow.container += 1
        flow.y = 0
        flow.lines = 0
        if flow.container >= containers.count {
            result.firstUnlaid = index
            flowEnded = true
        }
    }

    // MARK: Breaking

    struct LineBreak {
        var start: Int
        var end: Int
        /// Each scalar's advance on this line (tabs resolved), indexed from `start`.
        var widths: [CGFloat]
        /// The width without trailing whitespace.
        var width: CGFloat
        /// Ended by a line separator.
        var forced = false
    }

    private func isHangingSpace(_ c: Content, _ i: Int) -> Bool {
        switch c.special[i] {
        case .hidden: return true
        case .none: return c.orig[i].properties.isWhitespace && c.orig[i] != "\u{00A0}"
        default: return false
        }
    }

    private func isWhitespace(_ c: Content, _ i: Int) -> Bool {
        switch c.special[i] {
        case .tab, .lineBreak, .hidden: return true
        case .attachment, .adaptive: return false
        case .none: return c.orig[i].properties.isWhitespace
        }
    }

    /// A tab's advance at `pen` (from the tab origin), with `following` the width of the text after it up to
    /// the next tab and `toTerminator` that up to a decimal tab's terminator.
    private func tabAdvance(pen: CGFloat, following: CGFloat, toTerminator: CGFloat?, style: NSParagraphStyle?, space: CGFloat) -> CGFloat {
        let stops = style?.tabStops ?? _ParagraphValues.defaultTabStops
        if let stop = stops.first(where: { $0.location > pen + 0.01 }) {
            switch stop.alignment {
            case .right:
                if let t = toTerminator, stop._terminators != nil { return max(0, stop.location - pen - t) }
                return max(0, stop.location - pen - following)
            case .center: return max(0, stop.location - pen - following / 2)
            default: return stop.location - pen
            }
        }
        let interval = style?.defaultTabInterval ?? 0
        if interval > 0 { return (floor(pen / interval) + 1) * interval - pen }
        return space
    }

    private func breakLine(_ c: Content, from start: Int, available: CGFloat, penStart: CGFloat, style: NSParagraphStyle?,
                           mode: NSLineBreakMode, wraps: Bool) -> LineBreak {
        var widths: [CGFloat] = []
        var x: CGFloat = 0
        var e = start
        var candidates: [Int] = []
        var forced = false
        let n = c.count
        while e < n {
            if case .lineBreak = c.special[e] {
                widths.append(0)
                e += 1
                forced = true
                break
            }
            var w = c.adv[e]
            if case .tab = c.special[e] {
                var following: CGFloat = 0, toTerminator: CGFloat?
                var k = e + 1
                while k < n {
                    if case .tab = c.special[k] { break }
                    if case .lineBreak = c.special[k] { break }
                    if toTerminator == nil, let style, style.tabStops.contains(where: { $0._terminators != nil }),
                       let t = style.tabStops.first(where: { $0.location > penStart + x + 0.01 })?._terminators,
                       t.contains(c.orig[k]) {
                        toTerminator = following
                    }
                    following += c.adv[k]
                    k += 1
                }
                w = tabAdvance(pen: penStart + x, following: following, toTerminator: toTerminator, style: style, space: c.adv[e])
            }
            if wraps, x + w > available + 0.001, e > start, c.cluster[e], !isWhitespace(c, e) { break }
            widths.append(w)
            x += w
            e += 1
            if e >= n || c.cluster[e] {
                let next: Unicode.Scalar? = e < n ? c.orig[e] : nil
                if mode == .byCharWrapping || ShapedParagraph.canBreak(after: c.orig[e - 1], before: next) { candidates.append(e) }
            }
        }
        var end = e
        if wraps, e < n, !forced {
            switch mode {
            case .byCharWrapping:
                end = e
            default:
                var chosen: Int?
                for b in candidates.reversed() where b > start && b <= e {
                    if let delegate, let lm = layoutManager, b < n,
                       _OptionalRequirement.probe({ delegate.layoutManager(lm, shouldBreakLineByWordBeforeCharacterAt: c.index(b)) }) == false {
                        continue
                    }
                    chosen = b
                    break
                }
                if let chosen {
                    end = chosen
                } else {
                    // A word wider than the line breaks inside it, not right before closing punctuation.
                    while end - 1 > start, end < n, ShapedParagraph.noBreakBefore(c.orig[end]) { end -= 1 }
                    while end > start + 1, end < n, !c.cluster[end] { end -= 1 }
                }
            }
            // Spaces after the break stay on this line (they hang past its end).
            while end < n, isHangingSpace(c, end) { end += 1 }
        }
        widths = Array(widths.prefix(end - start))
        while widths.count < end - start { widths.append(c.adv[start + widths.count]) }
        var width = widths.reduce(0, +)
        var k = end
        while k > start, isWhitespace(c, k - 1) {
            k -= 1
            width -= widths[k - start]
        }
        return LineBreak(start: start, end: end, widths: widths, width: max(0, width), forced: forced)
    }

    // MARK: Building lines

    struct Built {
        var line: TextLine
        var runChars: [[Int]]
        var extraRuns: [PositionedRun] = []
        var attachments: [(index: Int, frame: CGRect, object: AnyObject)] = []
        var truncated: NSRange?
        var minX: CGFloat
        var maxX: CGFloat

        mutating func shift(dy: CGFloat) {
            for r in line.runs.indices { for p in line.runs[r].positions.indices { line.runs[r].positions[p].y += Float(dy) } }
            for r in extraRuns.indices { for p in extraRuns[r].positions.indices { extraRuns[r].positions[p].y += Float(dy) } }
            for a in attachments.indices { attachments[a].frame.origin.y += dy }
        }
    }

    /// Shapes `string` (list markers, ellipses) in `font`: runs positioned from x 0 on baseline 0, and the width.
    func shapeExtra(_ string: String, font: UIFont, tag: Int) -> ([PositionedRun], CGFloat) {
        guard let face = font._face else { return ([], CGFloat(string.unicodeScalars.count) * font.pointSize / 2) }
        let shaped = ShapedParagraph(spans: [TextSpan(text: string, face: face, size: Float(font.pointSize))], fonts: _Fonts.collection)
        var runs: [PositionedRun] = []
        var pen: Float = 0
        for run in shaped.runs {
            var out = PositionedRun.make(face: run.face, size: run.size, tag: tag, glyphs: [], positions: [])
            for g in run.glyphs {
                out.glyphs.append(g.glyph)
                out.positions.append(SIMD2(pen + g.offset.x, g.offset.y))
                pen += g.advance
            }
            runs.append(out)
        }
        return (runs, CGFloat(pen))
    }

    private func buildLine(_ c: Content, _ lb: LineBreak, textStart: CGFloat, available: CGFloat, baseline: CGFloat,
                           style: NSParagraphStyle?, isParagraphEnd: Bool, truncate: NSLineBreakMode?,
                           attachmentBounds: [Int: CGRect]) -> Built {
        var widths = lb.widths
        var visible = lb.start..<lb.end
        var ellipsis: (runs: [PositionedRun], width: CGFloat, at: Int)?
        var truncated: NSRange?
        if let truncate {
            // Cut to fit with an ellipsis, in the font where the cut is.
            let cutFont = lb.end > lb.start ? c.spans[c.span[max(lb.start, lb.end - 1)]] : nil
            let font = cutFont?.font ?? settings.defaultFont
            let (runs, width) = shapeExtra("\u{2026}", font: font, tag: cutFont?.tag ?? 0)
            let room = max(0, available - width)
            switch truncate {
            case .byTruncatingHead:
                var start = lb.end, w: CGFloat = 0
                while start > lb.start, w + widths[start - 1 - lb.start] <= room { w += widths[start - 1 - lb.start]; start -= 1 }
                while start < lb.end, !c.cluster[start] { start += 1 }
                visible = start..<lb.end
                ellipsis = (runs, width, lb.start)
                truncated = NSRange(location: c.index(lb.start), length: c.index(start) - c.index(lb.start))
            case .byTruncatingMiddle:
                var head = lb.start, tail = lb.end, w: CGFloat = 0
                var takeHead = true
                while head < tail {
                    let i = takeHead ? head : tail - 1
                    let add = widths[i - lb.start]
                    if w + add > room { break }
                    w += add
                    if takeHead { head += 1 } else { tail -= 1 }
                    takeHead.toggle()
                }
                while head > lb.start, head < lb.end, !c.cluster[head] { head -= 1 }
                while tail < lb.end, !c.cluster[tail] { tail += 1 }
                // Both sides are drawn; the hidden middle collapses to the ellipsis.
                for i in head..<tail { widths[i - lb.start] = 0 }
                if head < tail { widths[head - lb.start] = width }
                ellipsis = (runs, width, head)
                truncated = NSRange(location: c.index(head), length: c.index(tail) - c.index(head))
                visible = lb.start..<lb.end
            default:
                var end = lb.start, w: CGFloat = 0
                while end < lb.end, w + widths[end - lb.start] <= room { w += widths[end - lb.start]; end += 1 }
                while end > lb.start, end < lb.end, !c.cluster[end] { end -= 1 }
                while end > lb.start, isWhitespace(c, end - 1) { end -= 1 }
                visible = lb.start..<end
                ellipsis = (runs, width, end)
                truncated = NSRange(location: c.index(end), length: c.index(lb.end) - c.index(end))
            }
            if truncated?.length == 0 { truncated = nil; ellipsis = nil }
        }
        // Width of what's shown, without trailing whitespace.
        var shownWidth: CGFloat = 0
        var lastInk = visible.lowerBound
        for i in visible where !isWhitespace(c, i) { lastInk = i + 1 }
        for i in visible.lowerBound..<lastInk { shownWidth += widths[i - lb.start] }
        if let e = ellipsis, truncate != .byTruncatingMiddle { shownWidth += e.width }
        // Alignment and justification.
        var dx: CGFloat = 0
        var extraPerSpace: CGFloat = 0
        let free = available - shownWidth
        switch alignment(style) {
        case .center: dx = free / 2
        case .right: dx = free
        case .justified:
            if !isParagraphEnd, !lb.forced, truncate == nil, free > 0 {
                let spaces = (visible.lowerBound..<lastInk).filter { c.orig[$0] == " " }.count
                if spaces > 0 { extraPerSpace = free / CGFloat(spaces) }
            }
        default: break
        }
        if available >= .greatestFiniteMagnitude / 4 || !dx.isFinite { dx = 0; extraPerSpace = 0 }
        // Each scalar's x.
        var xs = [CGFloat](repeating: 0, count: lb.end - lb.start + 1)
        var x = textStart + dx
        if let e = ellipsis, truncate == .byTruncatingHead { x += e.width }
        for i in lb.start..<lb.end {
            let k = i - lb.start
            xs[k] = x
            if i < visible.lowerBound || i >= visible.upperBound {
                continue
            }
            x += widths[k]
            if extraPerSpace > 0, i < lastInk, c.orig[i] == " " { x += extraPerSpace }
        }
        xs[lb.end - lb.start] = x
        if truncate == .byTruncatingHead, let e = ellipsis {
            for i in lb.start..<visible.lowerBound { xs[i - lb.start] = textStart + dx + e.width }
        }
        if truncate == .byTruncatingTail || truncate == nil, ellipsis != nil {
            for i in visible.upperBound...lb.end { xs[i - lb.start] = x }
        }
        // Glyph runs.
        var runs: [PositionedRun] = []
        var runChars: [[Int]] = []
        if let shaped = c.shaped {
            for run in shaped.runs where run.range.overlaps(visible) {
                let span = c.spans[run.span]
                var out = PositionedRun.make(face: run.face, size: run.size, tag: span.tag, glyphs: [], positions: [])
                var chars: [Int] = []
                var prevCluster = -1
                var pen: CGFloat = 0
                for g in run.glyphs where visible.contains(g.cluster) {
                    if g.cluster != prevCluster { pen = xs[g.cluster - lb.start]; prevCluster = g.cluster }
                    switch c.special[g.cluster] {
                    case .none:
                        if truncate == .byTruncatingMiddle, let t = truncated, NSLocationInRange(c.index(g.cluster), t) { continue }
                        out.glyphs.append(g.glyph)
                        out.positions.append(SIMD2(Float(pen) + g.offset.x, Float(baseline - span.baselineOffset) + g.offset.y))
                        chars.append(c.index(g.cluster))
                    default: break
                    }
                    pen += CGFloat(g.advance)
                }
                if !out.glyphs.isEmpty { runs.append(out); runChars.append(chars) }
            }
        }
        var built = Built(line: TextLine.make(runs: runs, scalarRange: lb.start..<lb.end, utf16Range: c.index(lb.start)..<c.index(lb.end),
                                         origin: SIMD2(Float(textStart), 0), width: Float(shownWidth), ascent: 0, descent: 0,
                                         height: 0, carets: []),
                          runChars: runChars, minX: textStart + dx, maxX: textStart + dx + shownWidth)
        built.truncated = truncated
        if let e = ellipsis {
            let ex: CGFloat
            switch truncate {
            case .byTruncatingHead: ex = textStart + dx
            case .byTruncatingMiddle: ex = xs[e.at - lb.start]
            default: ex = xs[visible.upperBound - lb.start]
            }
            for var run in e.runs {
                for k in run.positions.indices { run.positions[k] = SIMD2(run.positions[k].x + Float(ex), Float(baseline) + run.positions[k].y) }
                built.extraRuns.append(run)
            }
        }
        // Attachments.
        for i in visible {
            switch c.special[i] {
            case .attachment(let a):
                guard let b = attachmentBounds[i] else { continue }
                built.attachments.append((c.index(i), CGRect(x: xs[i - lb.start] + a.lineLayoutPadding, y: baseline - b.maxY,
                                                             width: b.width, height: b.height), a))
            case .adaptive(let g):
                guard let b = attachmentBounds[i] else { continue }
                built.attachments.append((c.index(i), CGRect(x: xs[i - lb.start], y: baseline - b.maxY, width: b.width, height: b.height), g))
            default: break
            }
        }
        // Caret stops at each cluster, then the line's end.
        var carets: [CaretStop] = []
        for i in lb.start..<lb.end where c.cluster[i] {
            carets.append(CaretStop(utf16Offset: c.index(i), x: Float(xs[i - lb.start])))
        }
        carets.append(CaretStop(utf16Offset: c.index(lb.end), x: Float(xs[lb.end - lb.start])))
        built.line.carets = carets
        if lb.start == lb.end { built.line.carets = [CaretStop(utf16Offset: c.index(lb.start), x: Float(textStart + dx))] }
        return built
    }

    // MARK: Blocks and tables

    private func blockGroup(from p: Int, outer: NSTextBlock) -> Range<Int> {
        var end = p + 1
        let table = (outer as? NSTextTableBlock)?.table
        while end < paragraphs.count, let first = paragraphStyle(end)?.textBlocks.first {
            if let table {
                guard (first as? NSTextTableBlock)?.table === table else { break }
            } else if first !== outer {
                break
            }
            end += 1
        }
        return p..<end
    }

    private func regionWidth(_ flow: Flow) -> CGFloat {
        guard flow.container < containers.count else { return 0 }
        let w = containers[flow.container]._layoutSize.width
        return w >= .greatestFiniteMagnitude / 2 ? 600 : w
    }

    private func decoration(for block: NSTextBlock, frame: CGRect, reference: CGFloat, container: Int, range: NSRange) -> _TKDecoration {
        func w(_ e: CGRectEdge) -> CGFloat { block._resolvedWidth(.border, e, reference: reference) }
        var colors: [CGRectEdge: UIColor] = [:]
        for e in [CGRectEdge.minXEdge, .minYEdge, .maxXEdge, .maxYEdge] { colors[e] = block.borderColor(for: e) }
        return _TKDecoration(container: container, frame: frame, background: block.backgroundColor,
                             borders: UIEdgeInsets(top: w(.minYEdge), left: w(.minXEdge), bottom: w(.maxYEdge), right: w(.maxXEdge)),
                             borderColors: colors, range: range)
    }

    private func margins(_ block: NSTextBlock, reference: CGFloat) -> UIEdgeInsets {
        UIEdgeInsets(top: block._resolvedWidth(.margin, .minYEdge, reference: reference), left: block._resolvedWidth(.margin, .minXEdge, reference: reference),
                     bottom: block._resolvedWidth(.margin, .maxYEdge, reference: reference), right: block._resolvedWidth(.margin, .maxXEdge, reference: reference))
    }

    /// Lays out paragraphs `range` in a column from `y`; returns where they end.
    private func layoutColumn(_ range: Range<Int>, region: Region, y: CGFloat, flow: inout Flow) -> CGFloat {
        var f = flow
        f.y = y
        for p in range where !flowEnded { layoutParagraph(p, region: region, flow: &f) }
        return f.y
    }

    private func layoutBlockGroup(_ group: Range<Int>, outer: NSTextBlock, flow: inout Flow) {
        guard flow.container < containers.count else { return }
        let regionW = regionWidth(flow)
        let start = paragraphs[group.lowerBound].content.location
        let end = paragraphs[group.upperBound - 1].end
        let groupRange = NSRange(location: start, length: end - start)
        let firstDecoration = result.decorations.count
        if let cell = outer as? NSTextTableBlock {
            layoutTable(cell.table, group, regionWidth: regionW, flow: &flow)
        } else {
            let insets = outer._insets(reference: regionW)
            let margin = margins(outer, reference: regionW)
            var width = outer._resolvedValue(.width, reference: regionW) ?? (regionW - insets.left - insets.right)
            if let minW = outer._resolvedValue(.minimumWidth, reference: regionW) { width = max(width, minW) }
            if let maxW = outer._resolvedValue(.maximumWidth, reference: regionW) { width = min(width, maxW) }
            let top = flow.y
            let contentY = top + insets.top
            let endY = layoutColumn(group, region: Region(x: insets.left, width: max(0, width)), y: contentY, flow: &flow)
            var contentHeight = endY - contentY
            if let h = outer._resolvedValue(.height, reference: regionW) { contentHeight = h }
            if let h = outer._resolvedValue(.minimumHeight, reference: regionW) { contentHeight = max(contentHeight, h) }
            if let h = outer._resolvedValue(.maximumHeight, reference: regionW) { contentHeight = min(contentHeight, h) }
            let frame = CGRect(x: margin.left, y: top + margin.top, width: width + insets.left + insets.right - margin.left - margin.right,
                               height: contentHeight + insets.top + insets.bottom - margin.top - margin.bottom)
            result.decorations.insert(decoration(for: outer, frame: frame, reference: regionW, container: flow.container, range: groupRange),
                                      at: firstDecoration)
            flow.y = top + insets.top + contentHeight + insets.bottom
        }
        flow.lines += 1
    }

    private func layoutTable(_ table: NSTextTable, _ group: Range<Int>, regionWidth regionW: CGFloat, flow: inout Flow) {
        // Cells: runs of paragraphs with the same table block.
        var cells: [(block: NSTextTableBlock, paragraphs: Range<Int>)] = []
        for p in group {
            let block = (paragraphStyle(p)?.textBlocks.first as? NSTextTableBlock) ?? NSTextTableBlock(table: table, startingRow: 0, rowSpan: 1, startingColumn: 0, columnSpan: 1)
            if let last = cells.last, last.block === block {
                cells[cells.count - 1].paragraphs = last.paragraphs.lowerBound..<(p + 1)
            } else {
                cells.append((block, p..<(p + 1)))
            }
        }
        let columns = max(table.numberOfColumns, cells.map { $0.block.startingColumn + $0.block.columnSpan }.max() ?? 1, 1)
        let tInsets = table._insets(reference: regionW)
        let tMargin = margins(table, reference: regionW)
        let contentWidth = table._resolvedValue(.width, reference: regionW) ?? max(0, regionW - tInsets.left - tInsets.right)
        // Column widths: cells that set a width keep it; the rest share what's left.
        var widths = [CGFloat?](repeating: nil, count: columns)
        for cell in cells where cell.block.columnSpan == 1 && widths[cell.block.startingColumn] == nil {
            if let w = cell.block._resolvedValue(.width, reference: contentWidth) {
                let i = cell.block._insets(reference: contentWidth)
                widths[cell.block.startingColumn] = w + i.left + i.right
            }
        }
        let fixed = widths.compactMap { $0 }.reduce(0, +)
        let open = widths.filter { $0 == nil }.count
        let share = open > 0 ? max(0, contentWidth - fixed) / CGFloat(open) : 0
        let colWidths = widths.map { $0 ?? share }
        var colX: [CGFloat] = [tInsets.left]
        for w in colWidths { colX.append(colX.last! + w) }
        let top = flow.y
        var rowY: [CGFloat] = [top + tInsets.top]
        let rows = max(1, cells.map { $0.block.startingRow + $0.block.rowSpan }.max() ?? 1)
        var rowHeights = [CGFloat](repeating: 0, count: rows)
        struct Placed { var cell: Int; var lines: Range<Int>; var contentHeight: CGFloat; var insets: UIEdgeInsets }
        var placed: [Placed] = []
        for r in 0..<rows {
            let y = rowY[r]
            for (k, cell) in cells.enumerated() where cell.block.startingRow == r {
                let c0 = min(cell.block.startingColumn, columns - 1), c1 = min(columns, c0 + cell.block.columnSpan)
                let x = colX[c0], width = colX[c1] - x
                let insets = cell.block._insets(reference: contentWidth)
                let firstLine = result.lines.count
                let endY = layoutColumn(cell.paragraphs, region: Region(x: x + insets.left, width: max(0, width - insets.left - insets.right)),
                                        y: y + insets.top, flow: &flow)
                var contentHeight = endY - (y + insets.top)
                if let h = cell.block._resolvedValue(.height, reference: contentWidth) { contentHeight = max(contentHeight, h) }
                if let h = cell.block._resolvedValue(.minimumHeight, reference: contentWidth) { contentHeight = max(contentHeight, h) }
                placed.append(Placed(cell: k, lines: firstLine..<result.lines.count, contentHeight: contentHeight, insets: insets))
                let needed = contentHeight + insets.top + insets.bottom
                if cell.block.rowSpan == 1 { rowHeights[r] = max(rowHeights[r], needed) }
            }
            // Cells spanning rows that end here make the last of their rows tall enough.
            for p in placed {
                let b = cells[p.cell].block
                guard b.rowSpan > 1, b.startingRow + b.rowSpan - 1 == r else { continue }
                let spanned = (b.startingRow..<r).reduce(0) { $0 + rowHeights[$1] }
                rowHeights[r] = max(rowHeights[r], p.contentHeight + p.insets.top + p.insets.bottom - spanned)
            }
            rowY.append(y + rowHeights[r])
        }
        // Vertical alignment, backgrounds and borders.
        let tableDecorationIndex = result.decorations.count
        for p in placed {
            let b = cells[p.cell].block
            let c0 = min(b.startingColumn, columns - 1), c1 = min(columns, c0 + b.columnSpan)
            let r1 = min(rows, b.startingRow + b.rowSpan)
            let frameHeight = rowY[r1] - rowY[b.startingRow]
            let slack = frameHeight - (p.contentHeight + p.insets.top + p.insets.bottom)
            let dy: CGFloat = b.verticalAlignment == .middle ? slack / 2 : b.verticalAlignment == .bottom ? slack : 0
            if dy > 0 { for i in p.lines { shiftLine(i, dy: dy) } }
            let start = paragraphs[cells[p.cell].paragraphs.lowerBound].content.location
            let end = paragraphs[cells[p.cell].paragraphs.upperBound - 1].end
            let isEmpty = cells[p.cell].paragraphs.allSatisfy { paragraphs[$0].content.length == 0 }
            if table.hidesEmptyCells, isEmpty { continue }
            let m = margins(b, reference: contentWidth)
            let frame = CGRect(x: colX[c0] + m.left, y: rowY[b.startingRow] + m.top,
                               width: colX[c1] - colX[c0] - m.left - m.right, height: frameHeight - m.top - m.bottom)
            result.decorations.append(decoration(for: b, frame: frame, reference: contentWidth, container: flow.container,
                                                 range: NSRange(location: start, length: end - start)))
        }
        let tableFrame = CGRect(x: tMargin.left, y: top + tMargin.top, width: contentWidth + tInsets.left + tInsets.right - tMargin.left - tMargin.right,
                                height: rowY[rows] - top + tInsets.bottom - tMargin.top - tMargin.bottom)
        let start = paragraphs[group.lowerBound].content.location, end = paragraphs[group.upperBound - 1].end
        result.decorations.insert(decoration(for: table, frame: tableFrame, reference: regionW, container: flow.container,
                                             range: NSRange(location: start, length: end - start)),
                                  at: tableDecorationIndex)
        flow.y = rowY[rows] + tInsets.bottom
    }

    private func shiftLine(_ i: Int, dy: CGFloat) {
        var l = result.lines[i]
        l.rect.origin.y += dy
        l.usedRect.origin.y += dy
        l.line.origin.y += Float(dy)
        for r in l.line.runs.indices { for p in l.line.runs[r].positions.indices { l.line.runs[r].positions[p].y += Float(dy) } }
        for r in l.extraRuns.indices { for p in l.extraRuns[r].positions.indices { l.extraRuns[r].positions[p].y += Float(dy) } }
        for a in l.attachments.indices { l.attachments[a].frame.origin.y += dy }
        result.lines[i] = l
    }

    // MARK: Finishing

    /// The empty line after a final newline (or of an empty text), where the caret goes.
    private func addExtraLine(flow: Flow) {
        let n = ns.length
        guard n == 0 || [10, 13, 0x2029].contains(ns.character(at: n - 1)) else { return }
        var container = flow.container
        var y = flow.y
        if container >= containers.count { return }
        let c = containers[container]
        let font: UIFont
        if n > 0, let f = text.attribute(.font, at: n - 1, effectiveRange: nil) as? UIFont { font = f } else { font = settings.typingFont ?? settings.defaultFont }
        let style = n > 0 ? text.attribute(.paragraphStyle, at: n - 1, effectiveRange: nil) as? NSParagraphStyle : nil
        let h = lineHeight(lineHeightBase(font), style: style)
        let width = c._layoutSize.width >= .greatestFiniteMagnitude / 2 ? 0 : c._layoutSize.width
        if c._layoutSize.height < .greatestFiniteMagnitude / 2, y + h > c._layoutSize.height + 0.001, n > 0 {
            if container + 1 < containers.count { container += 1; y = 0 } else { return }
        }
        result.extraContainer = container
        result.extraRect = CGRect(x: 0, y: y, width: width, height: h)
        let padding = containers[container].lineFragmentPadding
        result.extraUsedRect = CGRect(x: 0, y: y, width: 2 * padding, height: h)
        let indent = style.map { max($0.firstLineHeadIndent, 0) } ?? 0
        var x = padding + indent
        switch alignment(style) {
        case .center: x = width / 2
        case .right: x = max(padding, width - padding)
        default: break
        }
        let m = lineHeightBase(font)
        result.extraLine = TextLine.make(runs: [], scalarRange: 0..<0, utf16Range: n..<n, origin: SIMD2(0, Float(y)), width: 0,
                                    ascent: Float(h - m.descent), descent: Float(m.descent), height: Float(h),
                                    carets: [CaretStop(utf16Offset: n, x: Float(x))])
    }

    /// In an unlimited width, lines align within the widest line (as `TextLayout` does).
    private func alignUnlimitedWidth() {
        for (ci, c) in containers.enumerated() where c._layoutSize.width >= .greatestFiniteMagnitude / 2 {
            let indices = result.lines.indices.filter { result.lines[$0].container == ci }
            let used = indices.map { result.lines[$0].usedRect.maxX }.max() ?? 0
            for i in indices {
                var l = result.lines[i]
                let p = paragraphs.firstIndex { NSLocationInRange(l.range.location, NSRange(location: $0.content.location, length: max(1, $0.end - $0.content.location))) }
                let style = p.flatMap { paragraphStyle($0) }
                let free = used - l.usedRect.maxX
                let dx: CGFloat
                switch alignment(style) {
                case .center: dx = free / 2
                case .right: dx = free
                default: dx = 0
                }
                l.rect.size.width = used
                guard dx != 0 else { result.lines[i] = l; continue }
                l.usedRect.origin.x += dx
                for r in l.line.runs.indices { for k in l.line.runs[r].positions.indices { l.line.runs[r].positions[k].x += Float(dx) } }
                for r in l.extraRuns.indices { for k in l.extraRuns[r].positions.indices { l.extraRuns[r].positions[k].x += Float(dx) } }
                for k in l.line.carets.indices { l.line.carets[k].x += Float(dx) }
                for a in l.attachments.indices { l.attachments[a].frame.origin.x += dx }
                result.lines[i] = l
            }
        }
    }
}

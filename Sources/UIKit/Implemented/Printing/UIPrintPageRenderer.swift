import Foundation
import UIKitPlatform
import UIKitFoundationShims
import FoundationNetworking
import CoreGraphics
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
import TextEngine

// Page layout for printing: papers, print info, the page renderer and the print formatters, which draw into
// the PDF that `UIPrintInteractionController` hands Android's print service.

public let UIPrintErrorDomain: String = "UIPrintErrorDomain"

public struct UIPrintError: Error, Hashable, Sendable, CustomNSError {
    public let code: Code
    public init(_ code: Code) { self.code = code }
    public static var errorDomain: String { UIPrintErrorDomain }
    public var errorCode: Int { code.rawValue }
    public static var jobFailed: Code { .jobFailed }
    public static var noContent: Code { .noContent }
    public static var notAvailable: Code { .notAvailable }
    public static var unknownImageFormat: Code { .unknownImageFormat }

    public enum Code: Int, Sendable {
        case jobFailed = 4
        case noContent = 2
        case notAvailable = 1
        case unknownImageFormat = 3
    }
}

// MARK: - Paper

/// A paper size and the area a printer can print on it.
open class UIPrintPaper: NSObject {
    let _size: CGSize
    let _printable: CGRect

    init(_size size: CGSize, margin: CGFloat = 18) {
        _size = size
        _printable = CGRect(origin: .zero, size: size).insetBy(dx: margin, dy: margin)
        super.init()
    }

    open var paperSize: CGSize { _size }
    open var printableRect: CGRect { _printable }
    @discardableResult open func printRect() -> CGRect { printableRect }

    static let letter = UIPrintPaper(_size: CGSize(width: 612, height: 792))
    static let legal = UIPrintPaper(_size: CGSize(width: 612, height: 1008))
    static let a4 = UIPrintPaper(_size: CGSize(width: 595.276, height: 841.89))
    static let a5 = UIPrintPaper(_size: CGSize(width: 419.528, height: 595.276))
    static let photo4x6 = UIPrintPaper(_size: CGSize(width: 288, height: 432), margin: 0)
    static let photo5x7 = UIPrintPaper(_size: CGSize(width: 360, height: 504), margin: 0)

    /// The papers UIKit offers a print job: the common sheet and photo sizes.
    static var standard: [UIPrintPaper] { [letter, legal, a4, a5, photo4x6, photo5x7] }

    /// Letter in the US and Canada (and a few others), A4 elsewhere, as the system's default paper.
    static var `default`: UIPrintPaper {
        let region = Locale.current.region?.identifier ?? "US"
        return ["US", "CA", "MX", "PH", "CL", "CO", "VE", "PR"].contains(region) ? letter : a4
    }

    /// The smallest paper the content fits on (either way round), else the largest.
    @discardableResult
    open class func bestPaper(forPageSize contentSize: CGSize, withPapersFrom paperList: [UIPrintPaper]) -> UIPrintPaper {
        guard !paperList.isEmpty else { return .default }
        func fits(_ p: UIPrintPaper) -> Bool {
            let r = p.printableRect.size
            return (r.width >= contentSize.width && r.height >= contentSize.height) || (r.height >= contentSize.width && r.width >= contentSize.height)
        }
        let area: (UIPrintPaper) -> CGFloat = { $0.paperSize.width * $0.paperSize.height }
        if let best = paperList.filter(fits).min(by: { area($0) < area($1) }) { return best }
        return paperList.max(by: { area($0) < area($1) })!
    }

    // MARK: @generated stubs begin UIPrintPaper
    // MARK: @generated stubs end
}

// MARK: - Print info

@preconcurrency @MainActor open class UIPrintInfo: NSObject, NSCopying {
    open var jobName: String = (MainBundle.infoValue("CFBundleName") as? String) ?? ProcessInfo.processInfo.processName
    open var orientation: UIPrintInfo.Orientation = .portrait
    open var outputType: UIPrintInfo.OutputType = .general
    open var duplex: UIPrintInfo.Duplex = .none
    /// Kept for the API: Android's print dialog picks the printer.
    open var printerID: String?

    public override init() { super.init() }

    @discardableResult open class func printInfo() -> UIPrintInfo { UIPrintInfo() }

    public init(dictionary: [AnyHashable: Any]?) {
        super.init()
        _apply(dictionary ?? [:])
    }

    public required init?(coder: NSCoder) {
        super.init()
        var d: [AnyHashable: Any] = [:]
        for key in ["jobName", "printerID"] { if let v = coder.decodeObject(forKey: key) as? String { d[key] = v } }
        for key in ["orientation", "outputType", "duplex"] where coder.containsValue(forKey: key) { d[key] = coder.decodeInteger(forKey: key) }
        _apply(d)
    }

    private func _apply(_ d: [AnyHashable: Any]) {
        if let v = d["jobName"] as? String { jobName = v }
        if let v = d["printerID"] as? String { printerID = v }
        if let v = d["orientation"] as? Int, let o = Orientation(rawValue: v) { orientation = o }
        if let v = d["outputType"] as? Int, let o = OutputType(rawValue: v) { outputType = o }
        if let v = d["duplex"] as? Int, let o = Duplex(rawValue: v) { duplex = o }
    }

    open var dictionaryRepresentation: [AnyHashable: Any] {
        var d: [AnyHashable: Any] = ["jobName": jobName, "orientation": orientation.rawValue, "outputType": outputType.rawValue,
                                     "duplex": duplex.rawValue]
        if let printerID { d["printerID"] = printerID }
        return d
    }

    nonisolated public func copy(with zone: NSZone? = nil) -> Any {
        MainActor.assumeIsolated { UIPrintInfo(dictionary: dictionaryRepresentation) }
    }

    // MARK: @generated stubs begin UIPrintInfo
    // MARK: @generated stubs end
}

// MARK: - Page renderer

/// Draws a print job's pages: a header, the content, the print formatters on the page and a footer, in the
/// printable rect of the paper the job prints on.
open class UIPrintPageRenderer: NSObject {
    open var headerHeight: CGFloat = 0
    open var footerHeight: CGFloat = 0
    var _paperRect: CGRect = CGRect(origin: .zero, size: UIPrintPaper.default.paperSize)
    var _printableRect: CGRect = UIPrintPaper.default.printableRect
    var _formatters: [UIPrintFormatter] = []

    public override init() { super.init() }

    /// The paper, set by the print system before it asks for pages.
    open var paperRect: CGRect { _paperRect }
    open var printableRect: CGRect { _printableRect }

    open var printFormatters: [UIPrintFormatter]? {
        get { _formatters.isEmpty ? nil : _formatters }
        set {
            for f in _formatters where f._renderer === self { f._renderer = nil }
            _formatters = newValue ?? []
            for f in _formatters { f._renderer = self }
        }
    }

    open func addPrintFormatter(_ formatter: UIPrintFormatter, startingAtPageAt pageIndex: Int) {
        formatter.removeFromPrintPageRenderer()
        formatter.startPage = max(0, pageIndex)
        formatter._renderer = self
        _formatters.append(formatter)
    }

    @discardableResult open func printFormattersForPage(at pageIndex: Int) -> [UIPrintFormatter]? {
        let found = _formatters.filter { pageIndex >= $0.startPage && pageIndex < $0.startPage + max($0.pageCount, 0) }
        return found.isEmpty ? nil : found
    }

    /// The pages the formatters need (0 without any); subclasses that draw their own content override it.
    open var numberOfPages: Int {
        _formatters.map { $0.startPage + $0.pageCount }.max() ?? 0
    }

    open func prepare(forDrawingPages range: NSRange) {}

    @discardableResult open func currentRenderingQuality(forRequested requestedRenderingQuality: UIPrintRenderingQuality) -> UIPrintRenderingQuality {
        requestedRenderingQuality
    }

    /// The header, the content, the page's formatters, then the footer, as on iOS.
    open func drawPage(at pageIndex: Int, in printableRect: CGRect) {
        let header = CGRect(x: printableRect.minX, y: printableRect.minY, width: printableRect.width, height: max(0, headerHeight))
        let footer = CGRect(x: printableRect.minX, y: printableRect.maxY - max(0, footerHeight), width: printableRect.width, height: max(0, footerHeight))
        let content = CGRect(x: printableRect.minX, y: header.maxY, width: printableRect.width, height: max(0, footer.minY - header.maxY))
        if headerHeight > 0 { _drawClipped(header) { drawHeaderForPage(at: pageIndex, in: header) } }
        drawContentForPage(at: pageIndex, in: content)
        for f in printFormattersForPage(at: pageIndex) ?? [] { drawPrintFormatter(f, forPageAt: pageIndex) }
        if footerHeight > 0 { _drawClipped(footer) { drawFooterForPage(at: pageIndex, in: footer) } }
    }

    private func _drawClipped(_ rect: CGRect, _ body: () -> Void) {
        guard let ctx = UIGraphicsGetCurrentContext() else { body(); return }
        ctx.saveGState()
        ctx.clip(to: rect)
        body()
        ctx.restoreGState()
    }

    open func drawHeaderForPage(at pageIndex: Int, in headerRect: CGRect) {}
    open func drawContentForPage(at pageIndex: Int, in contentRect: CGRect) {}
    open func drawFooterForPage(at pageIndex: Int, in footerRect: CGRect) {}

    open func drawPrintFormatter(_ printFormatter: UIPrintFormatter, forPageAt pageIndex: Int) {
        let rect = printFormatter.rectForPage(at: pageIndex)
        guard let ctx = UIGraphicsGetCurrentContext() else { printFormatter.draw(in: rect, forPageAt: pageIndex); return }
        ctx.saveGState()
        ctx.clip(to: rect)
        printFormatter.draw(in: rect, forPageAt: pageIndex)
        ctx.restoreGState()
    }

    /// The content area of the page between header and footer.
    var _contentRect: CGRect {
        CGRect(x: printableRect.minX, y: printableRect.minY + max(0, headerHeight), width: printableRect.width,
               height: max(0, printableRect.height - max(0, headerHeight) - max(0, footerHeight)))
    }

    /// The whole document as PDF, on `paper`.
    func _pdfData(paper: UIPrintPaper, landscape: Bool, info: [String: Any] = [:]) -> Data? {
        var size = paper.paperSize
        var printable = paper.printableRect
        if landscape {
            size = CGSize(width: size.height, height: size.width)
            printable = CGRect(x: printable.minY, y: printable.minX, width: printable.height, height: printable.width)
        }
        _paperRect = CGRect(origin: .zero, size: size)
        _printableRect = printable
        let pages = numberOfPages
        guard pages > 0 else { return nil }
        prepare(forDrawingPages: NSRange(location: 0, length: pages))
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = info
        let renderer = UIGraphicsPDFRenderer(bounds: _paperRect, format: format)
        return renderer.pdfData { ctx in
            for page in 0..<pages {
                ctx.beginPage()
                drawPage(at: page, in: printableRect)
            }
        }
    }

    // MARK: @generated stubs begin UIPrintPageRenderer
    // MARK: @generated stubs end
}

// MARK: - Formatters

/// Lays content out over pages of a page renderer's content area.
open class UIPrintFormatter: NSObject {
    weak var _renderer: UIPrintPageRenderer?
    open var startPage: Int = 0
    /// Deprecated: insets the content's first page (top) and every page's sides.
    open var contentInsets: UIEdgeInsets = .zero
    open var perPageContentInsets: UIEdgeInsets = .zero
    /// 0 means no limit.
    open var maximumContentHeight: CGFloat = 0
    open var maximumContentWidth: CGFloat = 0

    public override init() { super.init() }

    open var printPageRenderer: UIPrintPageRenderer? { _renderer }
    open var requiresMainThread: Bool { true }

    open func removeFromPrintPageRenderer() {
        guard let r = _renderer else { return }
        r._formatters.removeAll { $0 === self }
        _renderer = nil
    }

    /// The area a page has for this formatter: the renderer's content area less the insets and limits.
    func _area(forPageAt pageIndex: Int) -> CGRect {
        var rect = (_renderer?._contentRect ?? CGRect(origin: .zero, size: UIPrintPaper.default.printableRect.size)).inset(by: perPageContentInsets)
        rect.origin.x += contentInsets.left
        rect.size.width -= contentInsets.left + contentInsets.right
        if pageIndex == startPage {
            rect.origin.y += contentInsets.top
            rect.size.height -= contentInsets.top
        }
        if maximumContentWidth > 0 { rect.size.width = min(rect.width, maximumContentWidth) }
        if maximumContentHeight > 0 { rect.size.height = min(rect.height, maximumContentHeight) }
        rect.size.width = max(0, rect.width)
        rect.size.height = max(0, rect.height)
        return rect
    }

    /// How many pages the content takes; 0 for the base class, which has none.
    open var pageCount: Int { 0 }

    @discardableResult open func rectForPage(at pageIndex: Int) -> CGRect { _area(forPageAt: pageIndex) }

    open func draw(in rect: CGRect, forPageAt pageIndex: Int) {}

    // MARK: @generated stubs begin UIPrintFormatter
    // MARK: @generated stubs end
}

/// Plain or attributed text, broken into pages at line boundaries.
open class UISimpleTextPrintFormatter: UIPrintFormatter {
    private var _attributed: NSAttributedString?
    open var font: UIFont? { didSet { _invalidate() } }
    open var color: UIColor? { didSet { _invalidate() } }
    /// For paragraphs whose style doesn't set an alignment.
    open var textAlignment: NSTextAlignment = .natural { didSet { _invalidate() } }
    private var _cache: (width: CGFloat, heights: [CGFloat], block: _TextBlock, pages: [Range<Int>])?

    public override init() { super.init() }

    public init(text: String) {
        _attributed = NSAttributedString(string: text)
        super.init()
    }

    public init(attributedText: NSAttributedString) {
        _attributed = attributedText
        super.init()
    }

    open var text: String? {
        get { _attributed?.string }
        set { _attributed = newValue.map { NSAttributedString(string: $0) }; _invalidate() }
    }

    open var attributedText: NSAttributedString? {
        get { _attributed }
        set { _attributed = newValue; _invalidate() }
    }

    private func _invalidate() { _cache = nil }

    /// The text with the formatter's font and color where it sets none (system 12 pt, black, as on iOS).
    private var _styled: NSAttributedString {
        guard let base = _attributed else { return NSAttributedString(string: "") }
        let m = base._ownCopy()
        let all = NSRange(location: 0, length: m.length)
        m.enumerateAttributes(in: all) { attrs, range, _ in
            if attrs[.font] == nil { m.addAttribute(.font, value: font ?? UIFont.systemFont(ofSize: 12), range: range) }
            if attrs[.foregroundColor] == nil { m.addAttribute(.foregroundColor, value: color ?? UIColor.black, range: range) }
        }
        if font != nil || color != nil {
            if let font { m.addAttribute(.font, value: font, range: all) }
            if let color { m.addAttribute(.foregroundColor, value: color, range: all) }
        }
        return m
    }

    /// Lines laid out at the content width, split into pages by the height each page has.
    private func _layout() -> (block: _TextBlock, pages: [Range<Int>]) {
        let width = _area(forPageAt: startPage).width
        var heights: [CGFloat] = []
        for i in 0..<max(1, (_cache?.pages.count ?? 0) + 2) { heights.append(_area(forPageAt: startPage + i).height) }
        if let c = _cache, c.width == width, c.heights.first == heights.first { return (c.block, c.pages) }
        let text = _styled
        var hasParagraphStyles = false
        text.enumerateAttribute(.paragraphStyle, in: NSRange(location: 0, length: text.length), options: []) { value, _, stop in
            if value != nil { hasParagraphStyles = true; stop.pointee = true }
        }
        // TextKit's typesetter lays each paragraph out in its own style; plain text doesn't need it.
        let block = hasParagraphStyles || _Text.needsTextKit(text)
            ? _Text.textKitLayout(text, width: max(1, width), maximumLines: 0, defaultFont: .systemFont(ofSize: 12), defaultColor: .black,
                                  alignment: nil, lineBreakMode: nil, defaultAlignment: textAlignment)
            : _Text.layout(text, width: max(1, width), alignment: textAlignment)
        var pages: [Range<Int>] = []
        var start = 0
        let lines = block.layout.lines
        while start < lines.count {
            let available = _area(forPageAt: startPage + pages.count).height
            let top = CGFloat(lines[start].origin.y)
            var end = start
            while end < lines.count, CGFloat(lines[end].origin.y + lines[end].height) - top <= available + 0.5 { end += 1 }
            // A line taller than the page goes on a page of its own.
            if end == start { end = start + 1 }
            pages.append(start..<end)
            start = end
        }
        _cache = (width, heights, block, pages)
        return (block, pages)
    }

    open override var pageCount: Int {
        guard let a = _attributed, a.length > 0 else { return 0 }
        return _layout().pages.count
    }

    open override func draw(in rect: CGRect, forPageAt pageIndex: Int) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let (block, pages) = _layout()
        let index = pageIndex - startPage
        guard pages.indices.contains(index) else { return }
        _Text.draw(Self._page(of: block, lines: pages[index]), at: rect.origin, in: ctx)
    }

    /// The part of the layout on one page, moved up so its first line is at the top: lines with their glyphs,
    /// and the attachments and the text blocks' backgrounds and borders that reach into it.
    static func _page(of block: _TextBlock, lines range: Range<Int>) -> _TextBlock {
        var lines = Array(block.layout.lines[range])
        let top = lines.map(\.origin.y).min() ?? 0
        for i in lines.indices {
            lines[i].origin.y -= top
            for r in lines[i].runs.indices {
                for p in lines[i].runs[r].positions.indices { lines[i].runs[r].positions[p].y -= top }
            }
        }
        let height = lines.map { $0.origin.y + $0.height }.max() ?? 0
        var page = _TextBlock(layout: TextLayoutShim.make(lines: lines, width: block.layout.size.x, height: height), styles: block.styles)
        let span = CGRect(x: -CGFloat.greatestFiniteMagnitude / 4, y: CGFloat(top), width: .greatestFiniteMagnitude / 2, height: CGFloat(height))
        let units = lines.map(\.utf16Range)
        page.attachments = block.attachments.filter { a in units.contains { $0.contains(a.index) } }
            .map { ($0.object, $0.index, $0.frame.offsetBy(dx: 0, dy: -CGFloat(top))) }
        page.decorations = block.decorations.compactMap { d in
            let part = d.frame.intersection(span)
            guard !part.isNull, part.height > 0 else { return nil }
            var moved = d
            moved.frame = CGRect(x: d.frame.minX, y: part.minY - CGFloat(top), width: d.frame.width, height: part.height)
            return moved
        }
        return page
    }

    // MARK: @generated stubs begin UISimpleTextPrintFormatter
    // MARK: @generated stubs end
}

/// HTML, turned into attributed text (headings, paragraphs, line breaks, bold, italic, underline, lists,
/// preformatted text, links' text and character entities; other tags are left out with their markup) and
/// paginated like simple text. There's no web engine behind it: CSS, images and tables aren't drawn.
open class UIMarkupTextPrintFormatter: UIPrintFormatter {
    private let _text = UISimpleTextPrintFormatter()
    open var markupText: String? { didSet { _update() } }

    public override init() { super.init() }

    public init(markupText: String) {
        self.markupText = markupText
        super.init()
        _update()
    }

    private func _update() {
        _text.attributedText = markupText.map { _HTMLText.attributedString($0) }
    }

    private func _sync() {
        _text._renderer = _renderer
        _text.startPage = startPage
        _text.contentInsets = contentInsets
        _text.perPageContentInsets = perPageContentInsets
        _text.maximumContentWidth = maximumContentWidth
        _text.maximumContentHeight = maximumContentHeight
    }

    open override var pageCount: Int { _sync(); return _text.pageCount }

    open override func draw(in rect: CGRect, forPageAt pageIndex: Int) {
        _sync()
        _text.draw(in: rect, forPageAt: pageIndex)
    }

    // MARK: @generated stubs begin UIMarkupTextPrintFormatter
    // MARK: @generated stubs end
}

/// A view's drawing (its layer tree, as `render(in:)` draws it), scaled down to the page's width if it's wider,
/// and continued on further pages if it's taller than one page. A text view prints its text instead.
open class UIViewPrintFormatter: UIPrintFormatter {
    let _view: UIView

    init(_view view: UIView) {
        _view = view
        super.init()
    }

    open var view: UIView { _view }

    /// A text view prints all its text, flowed over the pages, rather than the part on screen.
    private var _text: UISimpleTextPrintFormatter?

    /// A copy of the text, so the pages drawn are the ones counted; `refreshed` takes a new copy.
    private func _syncedText(refreshed: Bool = false) -> UISimpleTextPrintFormatter? {
        if _text == nil || refreshed {
            guard let made = MainActor.assumeIsolated({ (_view as? UITextView).map(Self._printedText) }) else { return nil }
            if let old = _text, let a = old.attributedText, let b = made.attributedText, a.isEqual(to: b), old.textAlignment == made.textAlignment {
                // Unchanged: keep the pages already laid out.
            } else {
                _text = made
            }
        }
        guard let _text else { return nil }
        _text._renderer = _renderer
        _text.startPage = startPage
        _text.contentInsets = contentInsets
        _text.perPageContentInsets = perPageContentInsets
        _text.maximumContentWidth = maximumContentWidth
        _text.maximumContentHeight = maximumContentHeight
        return _text
    }

    @MainActor private static func _printedText(_ view: UITextView) -> UISimpleTextPrintFormatter {
        let text = NSMutableAttributedString(attributedString: view.textStorage)
        let font = view.font ?? .systemFont(ofSize: 12)
        text.enumerateAttribute(.font, in: NSRange(location: 0, length: text.length), options: []) { value, range, _ in
            if value == nil { text.addAttribute(.font, value: font, range: range) }
        }
        let formatter = UISimpleTextPrintFormatter(attributedText: text)
        formatter.textAlignment = view.textAlignment
        return formatter
    }

    private var _scale: CGFloat {
        let width = _area(forPageAt: startPage).width
        let w = MainActor.assumeIsolated { _view.bounds.width }
        return w > width && w > 0 ? width / w : 1
    }

    open override var pageCount: Int {
        if let text = _syncedText(refreshed: true) { return text.pageCount }
        let h = MainActor.assumeIsolated { _view.bounds.height } * _scale
        guard h > 0 else { return 0 }
        let page = max(1, _area(forPageAt: startPage + 1).height)
        let first = max(1, _area(forPageAt: startPage).height)
        return h <= first ? 1 : 1 + Int(((h - first) / page).rounded(.up))
    }

    open override func draw(in rect: CGRect, forPageAt pageIndex: Int) {
        if let text = _syncedText() {
            // Paper is white, so the text's dynamic colors are the light ones.
            UITraitCollection(userInterfaceStyle: .light).performAsCurrent { text.draw(in: rect, forPageAt: pageIndex) }
            return
        }
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let index = pageIndex - startPage
        guard index >= 0 else { return }
        let first = _area(forPageAt: startPage).height
        let offset = index == 0 ? 0 : first + CGFloat(index - 1) * _area(forPageAt: startPage + 1).height
        ctx.saveGState()
        ctx.translateBy(x: rect.minX, y: rect.minY - offset)
        ctx.scaleBy(x: _scale, y: _scale)
        MainActor.assumeIsolated {
            _view.layoutIfNeeded()
            _view.draw(_view.bounds, for: self)
        }
        ctx.restoreGState()
    }

    // MARK: @generated stubs begin UIViewPrintFormatter
    // MARK: @generated stubs end
}

/// A text layout made from lines that were already laid out (a page's share of a longer text).
enum TextLayoutShim {
    static func make(lines: [TextEngine.TextLine], width: Float, height: Float) -> TextEngine.TextLayout {
        TextEngine.TextLayout(lines: lines, size: SIMD2(width, height), isTruncated: false)
    }
}

// MARK: - HTML

/// Just enough HTML for printing markup: block and inline formatting and entities.
enum _HTMLText {
    static func attributedString(_ html: String, baseSize: CGFloat = 12) -> NSAttributedString {
        let out = NSMutableAttributedString(string: "")
        var bold = 0, italic = 0, underline = 0, pre = 0, heading = 0
        var listStack: [(ordered: Bool, count: Int)] = []
        var pendingSpace = false
        var skip = 0 // inside <head>, <style>, <script>, <title>
        // The output's last character and trailing newlines, kept as it grows (reading `out.string` each time
        // would make long documents quadratic).
        var lastCharacter: Character?
        var trailingNewlines = 0

        func font() -> UIFont {
            let sizes: [CGFloat] = [baseSize * 2, baseSize * 1.5, baseSize * 1.17, baseSize, baseSize * 0.83, baseSize * 0.67]
            let size = heading > 0 ? sizes[min(heading, 6) - 1] : baseSize
            if pre > 0 { return UIFont.monospacedSystemFont(ofSize: size, weight: bold > 0 ? .bold : .regular) }
            let weight: UIFont.Weight = (bold > 0 || heading > 0) ? .bold : .regular
            let f = UIFont.systemFont(ofSize: size, weight: weight)
            if italic > 0, let d = f.fontDescriptor.withSymbolicTraits(f.fontDescriptor.symbolicTraits.union(.traitItalic)) {
                return UIFont(descriptor: d, size: size)
            }
            return f
        }
        func append(_ s: String) {
            guard skip == 0, !s.isEmpty else { return }
            var attrs: [NSAttributedString.Key: Any] = [.font: font(), .foregroundColor: UIColor.black]
            if underline > 0 { attrs[.underlineStyle] = NSUnderlineStyle.single.rawValue }
            out.append(NSAttributedString(string: s, attributes: attrs))
            lastCharacter = s.last
            let newlines = s.reversed().prefix { $0 == "\n" }.count
            trailingNewlines = newlines == s.count ? trailingNewlines + newlines : newlines
        }
        func newline(_ count: Int = 1) {
            pendingSpace = false
            guard out.length > 0 else { return }
            if trailingNewlines < count { append(String(repeating: "\n", count: count - trailingNewlines)) }
        }
        func text(_ raw: String) {
            let decoded = decodeEntities(raw)
            if pre > 0 { append(decoded); return }
            var result = ""
            for c in decoded {
                if c.isWhitespace {
                    pendingSpace = true
                } else {
                    if pendingSpace, !(lastCharacter.map { $0.isWhitespace } ?? true) || !result.isEmpty { result.append(" ") }
                    pendingSpace = false
                    result.append(c)
                }
            }
            append(result)
        }

        var i = html.startIndex
        while i < html.endIndex {
            if html[i] == "<" {
                if html[i...].hasPrefix("<!--") {
                    i = html.range(of: "-->", range: i..<html.endIndex)?.upperBound ?? html.endIndex
                    continue
                }
                guard let close = html[i...].firstIndex(of: ">") else { text(String(html[i...])); break }
                let tag = html[html.index(after: i)..<close].trimmingCharacters(in: .whitespaces)
                i = html.index(after: close)
                let closing = tag.hasPrefix("/")
                let name = String((closing ? tag.dropFirst() : Substring(tag)).prefix { $0.isLetter || $0.isNumber }).lowercased()
                let delta = closing ? -1 : 1
                switch name {
                case "head", "style", "script", "title": skip = max(0, skip + delta)
                case "b", "strong": bold = max(0, bold + delta)
                case "i", "em", "cite": italic = max(0, italic + delta)
                case "u", "ins": underline = max(0, underline + delta)
                case "pre", "code", "tt": pre = max(0, pre + delta); if name == "pre" { newline() }
                case "h1", "h2", "h3", "h4", "h5", "h6":
                    newline(out.length > 0 ? 2 : 1)
                    heading = closing ? 0 : Int(String(name.dropFirst())) ?? 1
                    if closing { newline() }
                case "br": newline(); if out.length == 0 { append("\n") }
                case "p", "div", "section", "article", "header", "footer", "blockquote", "table", "tr":
                    newline(name == "p" ? 2 : 1)
                case "ul", "ol":
                    if closing { _ = listStack.popLast() } else { listStack.append((name == "ol", 0)) }
                    newline()
                case "li" where !closing:
                    newline()
                    let indent = String(repeating: "    ", count: max(0, listStack.count - 1))
                    if var top = listStack.popLast() {
                        top.count += 1
                        listStack.append(top)
                        append(indent + (top.ordered ? "\(top.count). " : "\u{2022} "))
                    } else {
                        append("\u{2022} ")
                    }
                case "td", "th": if !closing { append(" ") }
                case "hr": newline(); append("\u{2014}\u{2014}\u{2014}"); newline()
                default: break
                }
            } else {
                let next = html[i...].firstIndex(of: "<") ?? html.endIndex
                text(String(html[i..<next]))
                i = next
            }
        }
        // No trailing blank lines.
        while out.string.hasSuffix("\n") { out.deleteCharacters(in: NSRange(location: out.length - 1, length: 1)) }
        return out
    }

    static let entities: [String: String] = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": "\u{00A0}", "copy": "\u{00A9}", "reg": "\u{00AE}",
        "trade": "\u{2122}", "hellip": "\u{2026}", "mdash": "\u{2014}", "ndash": "\u{2013}", "lsquo": "\u{2018}", "rsquo": "\u{2019}",
        "ldquo": "\u{201C}", "rdquo": "\u{201D}", "bull": "\u{2022}", "middot": "\u{00B7}", "euro": "\u{20AC}", "pound": "\u{00A3}",
        "yen": "\u{00A5}", "deg": "\u{00B0}", "times": "\u{00D7}", "divide": "\u{00F7}",
    ]

    static func decodeEntities(_ s: String) -> String {
        guard s.contains("&") else { return s }
        var out = ""
        var i = s.startIndex
        while i < s.endIndex {
            if s[i] == "&", let semi = s[i...].prefix(12).firstIndex(of: ";") {
                let name = String(s[s.index(after: i)..<semi])
                var replacement: String?
                if name.hasPrefix("#x") || name.hasPrefix("#X") {
                    replacement = UInt32(name.dropFirst(2), radix: 16).flatMap(Unicode.Scalar.init).map { String(Character($0)) }
                } else if name.hasPrefix("#") {
                    replacement = UInt32(name.dropFirst()).flatMap(Unicode.Scalar.init).map { String(Character($0)) }
                } else {
                    replacement = entities[name]
                }
                if let replacement {
                    out += replacement
                    i = s.index(after: semi)
                    continue
                }
            }
            out.append(s[i])
            i = s.index(after: i)
        }
        return out
    }
}

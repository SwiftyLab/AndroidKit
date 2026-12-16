import Foundation
import CoreGraphics
import Rasterizer
import TextEngine

/// Writes a PDF 1.4 file from what recording contexts (see CoreGraphics' Recording.swift) draw: paths as PDF
/// paths, text as glyph outlines (UIKit's text drawing switches to them in a recording context), images and
/// coverage masks as Flate-compressed image XObjects with soft masks for alpha, gradients as axial and radial
/// shadings (their alpha is ignored), opacity and blend modes through extended graphics states, plus link
/// annotations (URLs and named destinations) and the document information dictionary. Shadows aren't drawn.
final class _PDFWriter: CGContextRecorder {
    private var objects: [Int: [UInt8]] = [:]
    private var nextObject = 1
    private var pageRefs: [Int] = []
    private var destinations: [String: (page: Int, point: CGPoint)] = [:]
    private let catalogRef: Int
    private let pagesRef: Int
    private let info: [String: Any]
    /// The bounds new pages default to.
    let defaultBounds: CGRect

    private(set) var page: _PDFPage?
    /// The one context every page draws through (as a PDF context is on iOS); its state resets at each page.
    private(set) lazy var context = CGContext(recordingTo: self, size: defaultBounds.size)

    func record(_ operation: CGRecordedOperation, alpha: CGFloat, blendMode: CGBlendMode, clips: [CGRecordedClip]) {
        // Drawing outside a page is dropped, as on iOS.
        page?.record(operation, alpha: alpha, blendMode: blendMode, clips: clips)
    }

    init(bounds: CGRect, info: [String: Any]) {
        defaultBounds = bounds.isEmpty ? CGRect(x: 0, y: 0, width: 612, height: 792) : bounds
        self.info = info
        catalogRef = 1
        pagesRef = 2
        nextObject = 3
    }

    func reserve() -> Int {
        defer { nextObject += 1 }
        return nextObject
    }

    func set(_ ref: Int, _ body: String) { objects[ref] = Array(body.utf8) }

    func set(_ ref: Int, dictionary: String, stream: [UInt8], compress: Bool = true) {
        let data = compress ? _Deflate.zlib(stream) : stream
        var bytes = Array("<<\(dictionary)\(compress ? " /Filter /FlateDecode" : "") /Length \(data.count)>>\nstream\n".utf8)
        bytes += data
        bytes += Array("\nendstream".utf8)
        objects[ref] = bytes
    }

    func add(_ body: String) -> Int {
        let ref = reserve()
        set(ref, body)
        return ref
    }

    // MARK: Pages

    /// Starts a page (ending the current one). Returns a context drawing into it, set up like UIKit's (y down,
    /// in points, the origin at the bounds' origin).
    @discardableResult
    func beginPage(bounds: CGRect?) -> CGContext {
        endPage()
        let b = (bounds?.isEmpty == false ? bounds! : defaultBounds).standardized
        let page = _PDFPage(writer: self, bounds: b, index: pageRefs.count)
        pageRefs.append(reserve())
        self.page = page
        let ctx = context
        ctx.resetRecording(size: b.size)
        // UIKit's coordinates: y down from the page's top left.
        ctx.translateBy(x: 0, y: b.height)
        ctx.scaleBy(x: 1, y: -1)
        ctx.translateBy(x: -b.minX, y: -b.minY)
        return ctx
    }

    func endPage() {
        guard let page else { return }
        self.page = nil
        let ref = pageRefs[page.index]
        let contentRef = reserve()
        set(contentRef, dictionary: "", stream: Array(page.content.utf8))
        var resources = ""
        if !page.extGStates.isEmpty {
            resources += " /ExtGState <<" + page.extGStates.map { " /\($0.name) \($0.ref) 0 R" }.joined() + " >>"
        }
        if !page.xObjects.isEmpty {
            resources += " /XObject <<" + page.xObjects.map { " /\($0.name) \($0.ref) 0 R" }.joined() + " >>"
        }
        if !page.shadings.isEmpty {
            resources += " /Shading <<" + page.shadings.map { " /\($0.name) \($0.ref) 0 R" }.joined() + " >>"
        }
        var annots = ""
        if !page.links.isEmpty {
            let refs = page.links.map { link -> Int in
                let r = Self.rect(link.rect, pageHeight: page.bounds.height)
                switch link.target {
                case .url(let url):
                    return add("<< /Type /Annot /Subtype /Link /Rect [\(r)] /Border [0 0 0] /A << /S /URI /URI \(Self.string(url.absoluteString)) >> >>")
                case .destination(let name):
                    return add("<< /Type /Annot /Subtype /Link /Rect [\(r)] /Border [0 0 0] /Dest \(Self.string(name)) >>")
                }
            }
            annots = " /Annots [" + refs.map { "\($0) 0 R" }.joined(separator: " ") + "]"
        }
        for (name, point) in page.destinations { destinations[name] = (page.index, CGPoint(x: point.x, y: page.bounds.height - point.y)) }
        let box = "0 0 \(Self.number(page.bounds.width)) \(Self.number(page.bounds.height))"
        set(ref, "<< /Type /Page /Parent \(pagesRef) 0 R /MediaBox [\(box)] /Resources << /ProcSet [/PDF /ImageC /ImageB]\(resources) >> /Contents \(contentRef) 0 R\(annots) >>")
    }

    /// The finished file.
    func finish() -> Data {
        endPage()
        if pageRefs.isEmpty {
            // iOS writes a document with no pages as a valid file with one empty page.
            beginPage(bounds: nil)
            endPage()
        }
        set(pagesRef, "<< /Type /Pages /Kids [\(pageRefs.map { "\($0) 0 R" }.joined(separator: " "))] /Count \(pageRefs.count) >>")
        var catalog = "<< /Type /Catalog /Pages \(pagesRef) 0 R"
        if !destinations.isEmpty {
            let entries = destinations.sorted { $0.key < $1.key }.map { name, d in
                "\(Self.string(name)) [\(pageRefs[d.page]) 0 R /XYZ \(Self.number(d.point.x)) \(Self.number(d.point.y)) null]"
            }
            catalog += " /Names << /Dests << /Names [\(entries.joined(separator: " "))] >> >>"
        }
        set(catalogRef, catalog + " >>")
        var infoEntries: [String] = ["/Producer \(Self.string("AndroidKit"))", "/CreationDate \(Self.string(Self.date(Date())))"]
        let keys: [(String, [String])] = [("Title", ["Title", "kCGPDFContextTitle"]), ("Author", ["Author", "kCGPDFContextAuthor"]),
                                          ("Subject", ["Subject", "kCGPDFContextSubject"]), ("Keywords", ["Keywords", "kCGPDFContextKeywords"]),
                                          ("Creator", ["Creator", "kCGPDFContextCreator"])]
        for (pdfKey, names) in keys {
            guard let value = names.lazy.compactMap({ self.info[$0] }).first else { continue }
            let text = (value as? [String])?.joined(separator: ", ") ?? "\(value)"
            infoEntries.append("/\(pdfKey) \(Self.string(text))")
        }
        let infoRef = add("<< \(infoEntries.joined(separator: " ")) >>")

        var out = Array("%PDF-1.4\n%\u{E2}\u{E3}\u{CF}\u{D3}\n".utf8)
        var offsets = [Int](repeating: 0, count: nextObject)
        for ref in 1..<nextObject {
            offsets[ref] = out.count
            out += Array("\(ref) 0 obj\n".utf8)
            out += objects[ref] ?? Array("null".utf8)
            out += Array("\nendobj\n".utf8)
        }
        let xref = out.count
        out += Array("xref\n0 \(nextObject)\n0000000000 65535 f \n".utf8)
        for ref in 1..<nextObject { out += Array(String(format: "%010d 00000 n \n", offsets[ref]).utf8) }
        out += Array("trailer\n<< /Size \(nextObject) /Root \(catalogRef) 0 R /Info \(infoRef) 0 R >>\nstartxref\n\(xref)\n%%EOF\n".utf8)
        return Data(out)
    }

    // MARK: Formatting

    static func number(_ v: CGFloat) -> String {
        guard v.isFinite else { return "0" }
        let rounded = (v * 1000).rounded() / 1000
        if rounded == rounded.rounded() { return String(Int(rounded)) }
        var s = String(format: "%.3f", Double(rounded))
        while s.hasSuffix("0") { s.removeLast() }
        if s.hasSuffix(".") { s.removeLast() }
        return s
    }

    /// A PDF string: literal for ASCII, UTF-16BE with a byte order mark otherwise.
    static func string(_ s: String) -> String {
        if s.allSatisfy({ $0.isASCII }) {
            var escaped = ""
            for c in s {
                switch c {
                case "(", ")", "\\": escaped += "\\\(c)"
                case "\n": escaped += "\\n"
                case "\r": escaped += "\\r"
                default: escaped.append(c)
                }
            }
            return "(\(escaped))"
        }
        return "<FEFF" + s.utf16.map { String(format: "%04X", $0) }.joined() + ">"
    }

    static func date(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyyMMddHHmmss"
        return "D:" + f.string(from: d) + "Z"
    }

    /// A UIKit rect (y down from the page's top) as a PDF rectangle.
    static func rect(_ r: CGRect, pageHeight: CGFloat) -> String {
        "\(number(r.minX)) \(number(pageHeight - r.maxY)) \(number(r.maxX)) \(number(pageHeight - r.minY))"
    }
}

/// One page: its content stream and resources, built from the operations its recording context draws.
final class _PDFPage: CGContextRecorder {
    enum LinkTarget { case url(URL), destination(String) }

    unowned let writer: _PDFWriter
    let bounds: CGRect
    let index: Int
    var content = ""
    var extGStates: [(name: String, ref: Int)] = []
    var xObjects: [(name: String, ref: Int)] = []
    var shadings: [(name: String, ref: Int)] = []
    var links: [(rect: CGRect, target: LinkTarget)] = []
    /// Named destinations on this page, in page coordinates (y down).
    var destinations: [String: CGPoint] = [:]
    private var stateNames: [String: String] = [:]

    init(writer: _PDFWriter, bounds: CGRect, index: Int) {
        self.writer = writer
        self.bounds = bounds
        self.index = index
        // Device space (y down, from the page's top left) to PDF space.
        content = "1 0 0 -1 0 \(_PDFWriter.number(bounds.height)) cm\n"
    }

    private func n(_ v: CGFloat) -> String { _PDFWriter.number(v) }

    private func emit(_ path: CGPath) {
        var current = CGPoint.zero, start = CGPoint.zero
        for e in path.elements {
            switch e {
            case .moveToPoint(let p): content += "\(n(p.x)) \(n(p.y)) m\n"; current = p; start = p
            case .addLineToPoint(let p): content += "\(n(p.x)) \(n(p.y)) l\n"; current = p
            case .addQuadCurveToPoint(let c, let p):
                let c1 = CGPoint(x: current.x + 2 / 3 * (c.x - current.x), y: current.y + 2 / 3 * (c.y - current.y))
                let c2 = CGPoint(x: p.x + 2 / 3 * (c.x - p.x), y: p.y + 2 / 3 * (c.y - p.y))
                content += "\(n(c1.x)) \(n(c1.y)) \(n(c2.x)) \(n(c2.y)) \(n(p.x)) \(n(p.y)) c\n"
                current = p
            case .addCurveToPoint(let c1, let c2, let p):
                content += "\(n(c1.x)) \(n(c1.y)) \(n(c2.x)) \(n(c2.y)) \(n(p.x)) \(n(p.y)) c\n"
                current = p
            case .closeSubpath: content += "h\n"; current = start
            }
        }
    }

    private static func blendName(_ mode: CGBlendMode) -> String? {
        switch mode {
        case .normal: return nil
        case .multiply: return "Multiply"
        case .screen: return "Screen"
        case .overlay: return "Overlay"
        case .darken: return "Darken"
        case .lighten: return "Lighten"
        case .colorDodge: return "ColorDodge"
        case .colorBurn: return "ColorBurn"
        case .softLight: return "SoftLight"
        case .hardLight: return "HardLight"
        case .difference: return "Difference"
        case .exclusion: return "Exclusion"
        case .hue: return "Hue"
        case .saturation: return "Saturation"
        case .color: return "Color"
        case .luminosity: return "Luminosity"
        default: return nil
        }
    }

    /// The graphics state for an opacity and blend mode (opaque, normal needs none).
    private func gs(alpha: CGFloat, blend: CGBlendMode) -> String? {
        let a = max(0, min(1, alpha))
        let blendName = Self.blendName(blend)
        guard a < 1 || blendName != nil else { return nil }
        let key = "\(n(a))|\(blendName ?? "")"
        if let name = stateNames[key] { return name }
        let name = "GS\(extGStates.count)"
        let ref = writer.add("<< /Type /ExtGState /CA \(n(a)) /ca \(n(a))\(blendName.map { " /BM /\($0)" } ?? "") >>")
        extGStates.append((name, ref))
        stateNames[key] = name
        return name
    }

    func record(_ operation: CGRecordedOperation, alpha: CGFloat, blendMode: CGBlendMode, clips: [CGRecordedClip]) {
        // Clearing has no meaning on paper.
        if blendMode == .clear || alpha <= 0 { return }
        var body = ""
        swap(&body, &content)
        defer {
            let op = content
            var clipping = ""
            for clip in clips {
                clipping += pathText(clip.path)
                clipping += clip.rule == .evenOdd ? "W* n\n" : "W n\n"
            }
            content = body + "q\n" + clipping
            if let name = gs(alpha: alpha, blend: blendMode) { content += "/\(name) gs\n" }
            content += op + "Q\n"
        }
        switch operation {
        case .fill(let path, let rule, let c):
            guard c.a > 0 else { return }
            if c.a < 1, let name = gs(alpha: alpha * c.a, blend: blendMode) { content += "/\(name) gs\n" }
            content += "\(n(c.r)) \(n(c.g)) \(n(c.b)) rg\n"
            emit(path)
            content += rule == .evenOdd ? "f*\n" : "f\n"
        case .stroke(let path, let width, let cap, let join, let miter, let dashes, let phase, let c):
            guard c.a > 0 else { return }
            if c.a < 1, let name = gs(alpha: alpha * c.a, blend: blendMode) { content += "/\(name) gs\n" }
            content += "\(n(c.r)) \(n(c.g)) \(n(c.b)) RG\n\(n(max(width, 0))) w\n"
            content += "\(cap == .round ? 1 : cap == .square ? 2 : 0) J \(join == .round ? 1 : join == .bevel ? 2 : 0) j \(n(miter)) M\n"
            if !dashes.isEmpty { content += "[\(dashes.map(n).joined(separator: " "))] \(n(phase)) d\n" }
            emit(path)
            content += "S\n"
        case .mask(let mask, let c):
            guard c.a > 0, let image = maskImage(mask, color: c) else { return }
            if c.a < 1, let name = gs(alpha: alpha * c.a, blend: blendMode) { content += "/\(name) gs\n" }
            content += "\(n(image.rect.width)) 0 0 \(n(-image.rect.height)) \(n(image.rect.minX)) \(n(image.rect.maxY)) cm\n/\(image.name) Do\n"
        case .image(let cgImage, let t, let interpolate):
            guard cgImage.width > 0, cgImage.height > 0 else { return }
            let name = imageXObject(cgImage.bitmap, interpolate: interpolate)
            // The unit square (y up, its top row the image's first) to pixel space (y down), then to the device.
            let w = CGFloat(cgImage.width), h = CGFloat(cgImage.height)
            let m = CGAffineTransform(a: w, b: 0, c: 0, d: -h, tx: 0, ty: h).concatenating(t)
            content += "\(n(m.a)) \(n(m.b)) \(n(m.c)) \(n(m.d)) \(n(m.tx)) \(n(m.ty)) cm\n/\(name) Do\n"
        case .linearGradient(let g, let s, let e, let options):
            let ref = writer.add("<< /ShadingType 2 /ColorSpace /DeviceRGB /Coords [\(n(s.x)) \(n(s.y)) \(n(e.x)) \(n(e.y))] /Function \(function(g)) /Extend [\(options.contains(.drawsBeforeStartLocation)) \(options.contains(.drawsAfterEndLocation))] >>")
            content += "/\(shading(ref)) sh\n"
        case .radialGradient(let g, let c0, let r0, let c1, let r1, let options):
            let ref = writer.add("<< /ShadingType 3 /ColorSpace /DeviceRGB /Coords [\(n(c0.x)) \(n(c0.y)) \(n(r0)) \(n(c1.x)) \(n(c1.y)) \(n(r1))] /Function \(function(g)) /Extend [\(options.contains(.drawsBeforeStartLocation)) \(options.contains(.drawsAfterEndLocation))] >>")
            content += "/\(shading(ref)) sh\n"
        }
    }

    /// A path's operators, without touching the content stream.
    private func pathText(_ path: CGPath) -> String {
        var saved = ""
        swap(&saved, &content)
        emit(path)
        swap(&saved, &content)
        return saved
    }

    private func shading(_ ref: Int) -> String {
        let name = "Sh\(shadings.count)"
        shadings.append((name, ref))
        return name
    }

    /// An interpolating function over the gradient's stops (exponential between two, stitched for more).
    private func function(_ g: CGGradient) -> String {
        var stops = zip(g.locations, g.colors.map(\.rgba)).map { (loc: max(0, min(1, $0.0)), c: $0.1) }.sorted { $0.loc < $1.loc }
        guard let first = stops.first, let last = stops.last else { return "<< /FunctionType 2 /Domain [0 1] /C0 [0 0 0] /C1 [0 0 0] /N 1 >>" }
        if first.loc > 0 { stops.insert((0, first.c), at: 0) }
        if last.loc < 1 { stops.append((1, last.c)) }
        if stops.count == 1 { stops.append((1, stops[0].c)) }
        func rgb(_ c: (r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat)) -> String { "\(n(c.r)) \(n(c.g)) \(n(c.b))" }
        let pieces = (1..<stops.count).map { i in
            "<< /FunctionType 2 /Domain [0 1] /C0 [\(rgb(stops[i - 1].c))] /C1 [\(rgb(stops[i].c))] /N 1 >>"
        }
        if pieces.count == 1 { return pieces[0] }
        let bounds = stops.dropFirst().dropLast().map { n($0.loc) }.joined(separator: " ")
        let encode = Array(repeating: "0 1", count: pieces.count).joined(separator: " ")
        return "<< /FunctionType 3 /Domain [0 1] /Functions [\(pieces.joined(separator: " "))] /Bounds [\(bounds)] /Encode [\(encode)] >>"
    }

    /// An RGB image XObject (with a soft mask unless it's opaque), from premultiplied RGBA.
    func imageXObject(_ bitmap: Rasterizer.Bitmap, interpolate: Bool) -> String {
        let count = bitmap.width * bitmap.height
        var rgb = [UInt8](repeating: 0, count: count * 3)
        var alpha = [UInt8](repeating: 0, count: count)
        var opaque = true
        bitmap.pixels.withUnsafeBufferPointer { p in
            for i in 0..<count {
                let a = p[i * 4 + 3]
                alpha[i] = a
                if a < 255 { opaque = false }
                for k in 0..<3 {
                    let v = p[i * 4 + k]
                    rgb[i * 3 + k] = a == 0 ? 0 : a == 255 ? v : UInt8(min(255, (Int(v) * 255 + Int(a) / 2) / Int(a)))
                }
            }
        }
        return addImage(width: bitmap.width, height: bitmap.height, rgb: rgb, alpha: opaque ? nil : alpha, interpolate: interpolate)
    }

    private func addImage(width: Int, height: Int, rgb: [UInt8], alpha: [UInt8]?, interpolate: Bool) -> String {
        var smask = ""
        if let alpha {
            let ref = writer.reserve()
            writer.set(ref, dictionary: "/Type /XObject /Subtype /Image /Width \(width) /Height \(height) /ColorSpace /DeviceGray /BitsPerComponent 8",
                       stream: alpha)
            smask = " /SMask \(ref) 0 R"
        }
        let ref = writer.reserve()
        writer.set(ref, dictionary: "/Type /XObject /Subtype /Image /Width \(width) /Height \(height) /ColorSpace /DeviceRGB /BitsPerComponent 8\(interpolate ? " /Interpolate true" : "")\(smask)",
                   stream: rgb)
        let name = "Im\(xObjects.count)"
        xObjects.append((name, ref))
        return name
    }

    /// Coverage as an image of the color, masked by the coverage, cropped to where it's drawn.
    private func maskImage(_ mask: CoverageMask, color: (r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat)) -> (name: String, rect: CGRect)? {
        guard mask.minY <= mask.maxY else { return nil }
        var minX = mask.width, maxX = -1
        for y in mask.minY...mask.maxY {
            for x in 0..<mask.width where mask.values[y * mask.width + x] > 0 { minX = min(minX, x); maxX = max(maxX, x) }
        }
        guard minX <= maxX else { return nil }
        let w = maxX - minX + 1, h = mask.maxY - mask.minY + 1
        var alpha = [UInt8](repeating: 0, count: w * h)
        for y in 0..<h {
            for x in 0..<w {
                alpha[y * w + x] = UInt8(max(0, min(1, mask.values[(mask.minY + y) * mask.width + minX + x])) * 255)
            }
        }
        let px: [UInt8] = [color.r, color.g, color.b].map { UInt8(max(0, min(1, $0)) * 255) }
        var rgb = [UInt8](repeating: 0, count: w * h * 3)
        for i in 0..<(w * h) { rgb[i * 3] = px[0]; rgb[i * 3 + 1] = px[1]; rgb[i * 3 + 2] = px[2] }
        let name = addImage(width: w, height: h, rgb: rgb, alpha: alpha, interpolate: false)
        return (name, CGRect(x: minX, y: mask.minY, width: w, height: h))
    }
}

// MARK: - Text as outlines

/// UIKit's text in a recording (PDF) context: glyph outlines filled in the text color, instead of glyph images.
enum _PDFText {
    /// Adds `glyph` at `pen` (user space, on the baseline) to `path`. False for glyphs drawn as images (color
    /// emoji), which go the usual way.
    static func addOutline(face: FontFace, size: Float, glyph: UInt32, at pen: CGPoint, into path: inout CGMutablePath?) -> Bool {
        guard !face.hasColorGlyphs else { return false }
        let outline = face.outline(glyph: glyph)
        let s = CGFloat(size / face.unitsPerEm)
        let target = path ?? CGMutablePath()
        func p(_ q: Rasterizer.Point) -> CGPoint { CGPoint(x: pen.x + CGFloat(q.x) * s, y: pen.y - CGFloat(q.y) * s) }
        for e in outline.elements {
            switch e {
            case .move(let a): target.move(to: p(a))
            case .line(let a): target.addLine(to: p(a))
            case .quad(let c, let a): target.addQuadCurve(to: p(a), control: p(c))
            case .cubic(let c1, let c2, let a): target.addCurve(to: p(a), control1: p(c1), control2: p(c2))
            case .close: target.closeSubpath()
            }
        }
        path = target
        return true
    }

    /// Fills each style's outlines in its color.
    static func fill(_ paths: [Int: CGMutablePath], colors: (Int) -> CGColor, in ctx: CGContext) {
        for (tag, path) in paths.sorted(by: { $0.key < $1.key }) where !path.isEmpty {
            ctx.saveGState()
            ctx.setFillColor(colors(tag))
            ctx.beginPath()
            ctx.addPath(path)
            ctx.fillPath(using: .winding)
            ctx.restoreGState()
        }
    }
}

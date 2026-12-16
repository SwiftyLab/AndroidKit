import Foundation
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

// PDF output: the renderer and UIKit's C-style PDF context functions write PDF 1.4 through `_PDFWriter`, which
// records what the context draws (paths, text as outlines, images, gradients) rather than rasterizing it.

open class UIGraphicsPDFRendererFormat: UIGraphicsRendererFormat {
    /// The document information: `kCGPDFContextTitle`, `…Author`, `…Subject`, `…Keywords`, `…Creator` (or the
    /// plain names "Title", "Author" and so on).
    open var documentInfo: [String: Any] = [:]

    public required init() { super.init() }

    // MARK: @generated stubs begin UIGraphicsPDFRendererFormat
    // MARK: @generated stubs end
}

open class UIGraphicsPDFRendererContext: UIGraphicsRendererContext {
    var _writer: _PDFWriter?

    /// The current page's bounds, or the renderer's before the first page.
    open var pdfContextBounds: CGRect {
        _writer?.page.map { $0.bounds } ?? format.bounds
    }

    /// Starts a page the size of the renderer's bounds.
    open func beginPage() { _writer?.beginPage(bounds: format.bounds) }

    open func beginPage(withBounds bounds: CGRect, pageInfo: [String: Any]) { _writer?.beginPage(bounds: bounds) }

    /// Makes `rect` (current user space) a link to `url`.
    open func setURL(_ url: URL, for rect: CGRect) { _UIPDFContextOps.setURL(url, rect: rect, writer: _writer, context: cgContext) }

    /// Names `point` (current user space) as a destination that links can go to.
    open func addDestination(withName name: String, at point: CGPoint) {
        _UIPDFContextOps.addDestination(name, at: point, writer: _writer, context: cgContext)
    }

    /// Makes `rect` a link to the named destination.
    open func setDestinationWithName(_ name: String, for rect: CGRect) {
        _UIPDFContextOps.setDestination(name, rect: rect, writer: _writer, context: cgContext)
    }

    // MARK: @generated stubs begin UIGraphicsPDFRendererContext
    // MARK: @generated stubs end
}

open class UIGraphicsPDFRenderer: UIGraphicsRenderer {
    public init(bounds: CGRect, format: UIGraphicsPDFRendererFormat) {
        super.init(bounds: bounds, format: format)
    }

    public convenience init(bounds: CGRect) {
        self.init(bounds: bounds, format: UIGraphicsPDFRendererFormat())
    }

    public override init() {
        super.init(bounds: .zero, format: UIGraphicsPDFRendererFormat())
    }

    private var _pdfFormat: UIGraphicsPDFRendererFormat {
        (format as? UIGraphicsPDFRendererFormat) ?? UIGraphicsPDFRendererFormat()
    }

    open override var allowsImageOutput: Bool { false }

    open override class func rendererContextClass() -> AnyClass { UIGraphicsPDFRendererContext.self }

    /// The PDF the actions draw. Each page starts with `beginPage()`; drawing before the first is dropped, and a
    /// document without pages gets one empty page, as on iOS.
    @discardableResult
    open func pdfData(actions: (UIGraphicsPDFRendererContext) -> Void) -> Data {
        let f = _pdfFormat
        let writer = _PDFWriter(bounds: f.bounds, info: f.documentInfo)
        let rc = UIGraphicsPDFRendererContext(_cgContext: writer.context, format: f)
        rc._writer = writer
        UIGraphicsPushContext(writer.context)
        actions(rc)
        UIGraphicsPopContext()
        return writer.finish()
    }

    open func writePDF(to url: URL, withActions actions: (UIGraphicsPDFRendererContext) -> Void) throws {
        try pdfData(actions: actions).write(to: url, options: .atomic)
    }

    // MARK: @generated stubs begin UIGraphicsPDFRenderer
    // MARK: @generated stubs end
}

enum _UIPDFContextOps {
    static func setURL(_ url: URL, rect: CGRect, writer: _PDFWriter?, context: CGContext) {
        writer?.page?.links.append((rect.applying(context.ctm).standardized, .url(url)))
    }

    static func addDestination(_ name: String, at point: CGPoint, writer: _PDFWriter?, context: CGContext) {
        writer?.page?.destinations[name] = point.applying(context.ctm)
    }

    static func setDestination(_ name: String, rect: CGRect, writer: _PDFWriter?, context: CGContext) {
        writer?.page?.links.append((rect.applying(context.ctm).standardized, .destination(name)))
    }
}

// MARK: - C-style PDF contexts

enum _PDFContexts {
    enum Target {
        case data(NSMutableData)
        case file(String)
    }
    /// The calling thread's, like the graphics context stack.
    static var stack: [(writer: _PDFWriter, target: Target)] {
        get { _ThreadState.current.pdfContexts }
        _modify { yield &_ThreadState.current.pdfContexts }
    }
}

private func _beginPDFContext(_ target: _PDFContexts.Target, _ bounds: CGRect, _ documentInfo: [AnyHashable: Any]?) {
    var info: [String: Any] = [:]
    for (k, v) in documentInfo ?? [:] { info["\(k)"] = v }
    let writer = _PDFWriter(bounds: bounds, info: info)
    _PDFContexts.stack.append((writer, target))
    UIGraphicsPushContext(writer.context)
}

/// Starts a PDF context whose document `UIGraphicsEndPDFContext()` appends to `data`.
public func UIGraphicsBeginPDFContextToData(_ data: NSMutableData, _ bounds: CGRect, _ documentInfo: [AnyHashable: Any]?) {
    _beginPDFContext(.data(data), bounds, documentInfo)
}

/// Starts a PDF context whose document `UIGraphicsEndPDFContext()` writes to `path`; false when the file can't
/// be created there.
@discardableResult
public func UIGraphicsBeginPDFContextToFile(_ path: String, _ bounds: CGRect, _ documentInfo: [AnyHashable: Any]?) -> Bool {
    guard FileManager.default.createFile(atPath: path, contents: Data()) else { return false }
    _beginPDFContext(.file(path), bounds, documentInfo)
    return true
}

/// Starts a page the size of the context's bounds.
public func UIGraphicsBeginPDFPage() { _PDFContexts.stack.last?.writer.beginPage(bounds: nil) }

public func UIGraphicsBeginPDFPageWithInfo(_ bounds: CGRect, _ pageInfo: [AnyHashable: Any]?) {
    _PDFContexts.stack.last?.writer.beginPage(bounds: bounds)
}

/// Finishes the document, writes it to its data or file, and pops the context.
public func UIGraphicsEndPDFContext() {
    guard let (writer, target) = _PDFContexts.stack.popLast() else { return }
    let data = writer.finish()
    if let i = _GraphicsStack.contexts.lastIndex(where: { $0 === writer.context }) { _GraphicsStack.contexts.remove(at: i) }
    switch target {
    case .data(let d): d.append(data)
    case .file(let path): try? data.write(to: URL(fileURLWithPath: path), options: .atomic)
    }
}

/// The current page's bounds, or the context's before the first page; `.zero` outside a PDF context.
@discardableResult
public func UIGraphicsGetPDFContextBounds() -> CGRect {
    guard let writer = _PDFContexts.stack.last?.writer else { return .zero }
    return writer.page?.bounds ?? writer.defaultBounds
}

public func UIGraphicsSetPDFContextURLForRect(_ url: URL, _ rect: CGRect) {
    guard let writer = _PDFContexts.stack.last?.writer else { return }
    _UIPDFContextOps.setURL(url, rect: rect, writer: writer, context: writer.context)
}

public func UIGraphicsAddPDFContextDestinationAtPoint(_ name: String, _ point: CGPoint) {
    guard let writer = _PDFContexts.stack.last?.writer else { return }
    _UIPDFContextOps.addDestination(name, at: point, writer: writer, context: writer.context)
}

public func UIGraphicsSetPDFContextDestinationForRect(_ name: String, _ rect: CGRect) {
    guard let writer = _PDFContexts.stack.last?.writer else { return }
    _UIPDFContextOps.setDestination(name, rect: rect, writer: writer, context: writer.context)
}

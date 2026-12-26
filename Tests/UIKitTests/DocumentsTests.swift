import Testing
import Foundation
import UIKitPlatform
import UniformTypeIdentifiers
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import UIKit

// Documents, media, printing, PDF, activities, the pasteboard's item providers, local notifications and web
// views, with fake platform services standing in for Android's.

/// Android's pickers, MediaStore, viewing and sharing files, and printing, answering as a test says.
@MainActor final class FakeDocuments: DocumentServices {
    var opened: [(mimeTypes: [String], multiple: Bool, folders: Bool, directory: String)] = []
    var exported: [[String]] = []
    var media: [(images: Bool, videos: Bool, limit: Int)] = []
    var captures: [String] = []
    var saved: [(path: String, mime: String, video: Bool)] = []
    var viewed: [(path: String, mime: String, chooser: String?)] = []
    var sharedFiles: [(paths: [String], text: String?)] = []
    var printed: [(data: Data, job: String)] = []
    var pending: ((PickerResult) -> Void)?
    var printCompletion: ((PrintOutcome) -> Void)?
    var camera = CameraAvailability(hasCamera: true, hasFrontCamera: true, hasRearCamera: true, hasFlash: false)
    var cacheDirectory: String? { NSTemporaryDirectory() }

    func openDocuments(mimeTypes: [String], allowsMultiple: Bool, folders: Bool, initialDirectoryURI: String?, copyTo directory: String,
                       completion: @escaping (PickerResult) -> Void) -> Bool {
        opened.append((mimeTypes, allowsMultiple, folders, directory))
        pending = completion
        return true
    }

    func exportDocuments(paths: [String], mimeTypes: [String], completion: @escaping (PickerResult) -> Void) -> Bool {
        exported.append(paths)
        pending = completion
        return true
    }

    func pickMedia(images: Bool, videos: Bool, limit: Int, copyTo directory: String, completion: @escaping (PickerResult) -> Void) -> Bool {
        media.append((images, videos, limit))
        pending = completion
        return true
    }

    func capture(video: Bool, front: Bool, maximumDuration: Double, outputPath: String, completion: @escaping (PickerResult) -> Void) -> Bool {
        captures.append(outputPath)
        pending = completion
        return true
    }

    func cameraAvailability() -> CameraAvailability { camera }

    func saveToPhotos(path: String, mimeType: String, isVideo: Bool, completion: @escaping (String?) -> Void) -> Bool {
        saved.append((path, mimeType, isVideo))
        completion(nil)
        return true
    }

    func viewFile(path: String, mimeType: String, chooserTitle: String?) -> Bool {
        viewed.append((path, mimeType, chooserTitle))
        return true
    }

    func shareFiles(paths: [String], mimeTypes: [String], text: String?, subject: String?, title: String?) -> Bool {
        sharedFiles.append((paths, text))
        return true
    }

    func printPDF(path: String, jobName: String, completion: @escaping (PrintOutcome) -> Void) -> Bool {
        printed.append(((try? Data(contentsOf: URL(fileURLWithPath: path))) ?? Data(), jobName))
        printCompletion = completion
        return true
    }
}

@MainActor final class FakeNotifications: LocalNotificationService {
    var scheduled: [LocalNotificationRequest] = []
    var cancelled: [String] = []
    var enabled = true
    var opened: String?
    var active = false
    var onDeliverWhileActive: ((String) -> Void)?

    func schedule(_ request: LocalNotificationRequest) -> Bool {
        scheduled.append(request)
        return true
    }

    func cancel(identifier: String) { cancelled.append(identifier) }
    var areNotificationsEnabled: Bool { enabled }
    func requestAuthorization(completion: @escaping (Bool) -> Void) { completion(enabled) }
    func setAppActive(_ active: Bool) { self.active = active }
    func takeOpenedNotification() -> String? {
        defer { opened = nil }
        return opened
    }
}

@MainActor final class FakeWebView: WebViewHandle {
    var frames: [(Int, Int, Int, Int)] = []
    var visible: [Bool] = []
    var loaded: [String] = []
    var html: [String] = []
    var scripts: [String] = []
    var destroyed = false
    var shouldStartLoad: ((String, WebNavigationType) -> Bool)?
    var didStartLoad: ((String) -> Void)?
    var didFinishLoad: ((String) -> Void)?
    var didFailLoad: ((String, Int, String) -> Void)?
    var goBackInApp: (() -> Bool)?

    func setFrame(x: Int, y: Int, width: Int, height: Int) { frames.append((x, y, width, height)) }
    func setVisible(_ visible: Bool) { self.visible.append(visible) }
    func loadURL(_ url: String, headers: [String: String]) { loaded.append(url) }
    func loadHTML(_ html: String, baseURL: String?, mimeType: String, encoding: String) { self.html.append(html) }
    func goBack() {}
    func goForward() {}
    func reload() {}
    func stopLoading() {}
    func evaluateJavaScript(_ script: String, completion: @escaping (String?) -> Void) { scripts.append(script) }
    func setScalesPageToFit(_ scales: Bool) {}
    func setMediaPlaybackRequiresUserGesture(_ requires: Bool) {}
    var canGoBack: Bool { false }
    var canGoForward: Bool { false }
    var currentURL: String? { loaded.last }
    func destroy() { destroyed = true }
}

@MainActor final class FakeWebViews: WebViewService {
    var made: [FakeWebView] = []
    func makeWebView() -> (any WebViewHandle)? {
        let v = FakeWebView()
        made.append(v)
        return v
    }
}

/// zlib inflate for the deflate streams the PDF writer makes (stored and fixed-Huffman blocks).
enum TestInflate {
    static func zlib(_ data: [UInt8]) -> [UInt8]? {
        guard data.count > 6 else { return nil }
        var bits = Bits(bytes: Array(data[2...]))
        var out: [UInt8] = []
        let lengthBase = [3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258]
        let lengthExtra = [0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0]
        let distBase = [1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097, 6145,
                        8193, 12289, 16385, 24577]
        let distExtra = [0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13]
        var final = 0
        repeat {
            final = bits.read(1)
            let type = bits.read(2)
            if type == 0 {
                bits.align()
                let len = bits.read(16)
                _ = bits.read(16)
                for _ in 0..<len { out.append(UInt8(bits.read(8))) }
            } else if type == 1 {
                while true {
                    // Fixed Huffman literal/length codes.
                    var code = bits.readReversed(7)
                    var symbol: Int
                    if code <= 0b0010111 {
                        symbol = 256 + code
                    } else {
                        code = (code << 1) | bits.read(1)
                        if code >= 0b00110000 && code <= 0b10111111 {
                            symbol = code - 0b00110000
                        } else if code >= 0b11000000 && code <= 0b11000111 {
                            symbol = 280 + code - 0b11000000
                        } else {
                            code = (code << 1) | bits.read(1)
                            symbol = 144 + code - 0b110010000
                        }
                    }
                    if symbol < 256 { out.append(UInt8(symbol)); continue }
                    if symbol == 256 { break }
                    let li = symbol - 257
                    let length = lengthBase[li] + bits.read(lengthExtra[li])
                    let di = bits.readReversed(5)
                    let distance = distBase[di] + bits.read(distExtra[di])
                    guard distance <= out.count else { return nil }
                    for _ in 0..<length { out.append(out[out.count - distance]) }
                }
            } else {
                return nil
            }
        } while final == 0
        return out
    }

    struct Bits {
        let bytes: [UInt8]
        var position = 0
        mutating func read(_ n: Int) -> Int {
            var v = 0
            for i in 0..<n {
                let byte = position / 8 < bytes.count ? Int(bytes[position / 8]) : 0
                v |= ((byte >> (position % 8)) & 1) << i
                position += 1
            }
            return v
        }
        mutating func readReversed(_ n: Int) -> Int {
            var v = 0
            for _ in 0..<n { v = (v << 1) | read(1) }
            return v
        }
        mutating func align() { position = (position + 7) / 8 * 8 }
    }
}

/// A PDF's text (Latin-1), its objects' offsets from the cross-reference table, and its decompressed streams.
struct ParsedPDF {
    let text: String
    let bytes: [UInt8]

    init(_ data: Data) {
        bytes = [UInt8](data)
        text = String(decoding: bytes.map { $0 < 128 ? $0 : 63 }, as: UTF8.self)
    }

    var pageCount: Int { text.components(separatedBy: "/Type /Page\n").count - 1 + text.components(separatedBy: "/Type /Page ").count - 1 }

    /// Whether every cross-reference entry points at its object.
    var crossReferencesAreRight: Bool {
        guard let start = text.range(of: "startxref\n", options: .backwards),
              let offset = Int(text[start.upperBound...].prefix { $0.isNumber }) else { return false }
        let xref = String(decoding: bytes[offset...], as: UTF8.self)
        let lines = xref.split(separator: "\n")
        guard lines.first == "xref", lines.count > 2 else { return false }
        let header = lines[1].split(separator: " ")
        guard header.count == 2, let count = Int(header[1]) else { return false }
        for n in 1..<count {
            let entry = lines[1 + n + 0 + 1 - 1 + 1 - 1 + 1].split(separator: " ")
            guard let at = Int(entry[0]) else { return false }
            let expected = "\(n) 0 obj"
            guard at + expected.count <= bytes.count, String(decoding: bytes[at..<(at + expected.count)], as: UTF8.self) == expected else { return false }
        }
        return true
    }

    /// The streams, inflated where they're Flate encoded.
    var streams: [String] {
        var result: [String] = []
        var search = text.startIndex
        while let s = text.range(of: "stream\n", range: search..<text.endIndex), let e = text.range(of: "\nendstream", range: s.upperBound..<text.endIndex) {
            let from = text.utf8.distance(from: text.startIndex, to: s.upperBound)
            let to = text.utf8.distance(from: text.startIndex, to: e.lowerBound)
            let raw = Array(bytes[from..<to])
            let dict = text[text.index(s.lowerBound, offsetBy: -min(200, text.distance(from: text.startIndex, to: s.lowerBound)))..<s.lowerBound]
            if dict.contains("/FlateDecode"), let inflated = TestInflate.zlib(raw) {
                result.append(String(decoding: inflated.map { $0 < 128 ? $0 : 63 }, as: UTF8.self))
            } else {
                result.append(String(decoding: raw.map { $0 < 128 ? $0 : 63 }, as: UTF8.self))
            }
            search = e.upperBound
        }
        return result
    }
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct DocumentsTests {
    init() { useTestFonts() }

    private static var kept: [UIWindow] = []

    private func window(_ root: UIViewController) -> UIWindow {
        let w = UIWindow(frame: UIScreen.main.bounds)
        Self.kept.append(w)
        w.rootViewController = root
        w.isHidden = false
        w.layoutIfNeeded()
        return w
    }

    private func wait(_ seconds: Double = 0.3) async throws {
        try await Task.sleep(for: .milliseconds(Int(seconds * 1000)))
    }

    private func withFakes<T>(_ body: (FakeDocuments) async throws -> T) async rethrows -> T {
        let fake = FakeDocuments()
        DocumentServicesOverride.documents = fake
        defer { DocumentServicesOverride.documents = nil }
        return try await body(fake)
    }

    // MARK: Deflate and PDF

    @Test func deflateRoundTripsThroughInflate() {
        var bytes: [UInt8] = []
        for i in 0..<20000 { bytes.append(UInt8((i * 7 + i / 13) % 251)) }
        bytes += Array("the quick brown fox jumps over the lazy dog ".utf8) + Array(repeating: 0x41, count: 3000)
        let packed = _Deflate.zlib(bytes)
        #expect(packed.count < bytes.count)
        #expect(TestInflate.zlib(packed) == bytes)
        let adler = _Deflate.adler32(bytes)
        let tail = packed.suffix(4).reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
        #expect(adler == tail)
        #expect(TestInflate.zlib(_Deflate.zlib([])) == [])
    }

    @Test func pdfRendererWritesPagesWithValidCrossReferences() {
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = ["Title": "Test Doc", "Author": "Tests"]
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 200, height: 300), format: format)
        #expect(!renderer.allowsImageOutput)
        let data = renderer.pdfData { ctx in
            ctx.beginPage()
            #expect(ctx.pdfContextBounds == CGRect(x: 0, y: 0, width: 200, height: 300))
            UIColor.red.setFill()
            UIRectFill(CGRect(x: 10, y: 10, width: 50, height: 40))
            ("Hi" as NSString).draw(at: CGPoint(x: 20, y: 100), withAttributes: [.font: UIFont.systemFont(ofSize: 14)])
            ctx.setURL(URL(string: "https://example.com")!, for: CGRect(x: 0, y: 0, width: 20, height: 20))
            ctx.beginPage(withBounds: CGRect(x: 0, y: 0, width: 300, height: 200), pageInfo: [:])
            UIColor.blue.setStroke()
            UIBezierPath(ovalIn: CGRect(x: 10, y: 10, width: 100, height: 50)).stroke()
        }
        let pdf = ParsedPDF(data)
        #expect(pdf.text.hasPrefix("%PDF-1.4"))
        #expect(pdf.text.hasSuffix("%%EOF\n"))
        #expect(pdf.crossReferencesAreRight)
        #expect(pdf.text.contains("/Count 2"))
        #expect(pdf.text.contains("/MediaBox [0 0 300 200]"))
        #expect(pdf.text.contains("(Test Doc)"))
        #expect(pdf.text.contains("/URI (https://example.com)"))
        let content = pdf.streams.joined(separator: "\n")
        // The red rectangle as a fill, the text as glyph outlines (filled paths), the oval stroked.
        #expect(content.contains("1 0 0 rg"))
        #expect(content.contains(" re") || content.contains(" l"))
        #expect(content.contains("f\n") || content.contains("f*\n") || content.contains(" f"))
        #expect(content.contains("0 0 1 RG"))
        #expect(content.contains("\nS\n"))
    }

    @Test func pdfContextFunctionsWriteToData() {
        let data = NSMutableData()
        UIGraphicsBeginPDFContextToData(data, CGRect(x: 0, y: 0, width: 100, height: 100), ["Title": "C"])
        UIGraphicsBeginPDFPage()
        #expect(UIGraphicsGetPDFContextBounds() == CGRect(x: 0, y: 0, width: 100, height: 100))
        #expect(UIGraphicsGetCurrentContext() != nil)
        UIColor.green.setFill()
        UIRectFill(CGRect(x: 0, y: 0, width: 10, height: 10))
        UIGraphicsBeginPDFPageWithInfo(CGRect(x: 0, y: 0, width: 50, height: 80), [:])
        UIGraphicsEndPDFContext()
        #expect(UIGraphicsGetCurrentContext() == nil)
        let pdf = ParsedPDF(data as Data)
        #expect(pdf.text.contains("/Count 2"))
        #expect(pdf.crossReferencesAreRight)
    }

    @Test func emptyPDFStillHasAPage() {
        let data = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 10, height: 10)).pdfData { _ in }
        #expect(ParsedPDF(data).text.contains("/Count 1"))
    }

    @Test func pdfImagesAreEmbeddedWithTheirAlpha() {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).image { ctx in
            UIColor.orange.withAlphaComponent(0.5).setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
        }
        let data = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 50, height: 50)).pdfData { ctx in
            ctx.beginPage()
            image.draw(in: CGRect(x: 5, y: 5, width: 20, height: 20))
        }
        let pdf = ParsedPDF(data)
        #expect(pdf.text.contains("/Subtype /Image"))
        #expect(pdf.text.contains("/SMask"))
        #expect(pdf.crossReferencesAreRight)
    }

    // MARK: Printing

    @Test func papersAndBestPaper() {
        let papers = UIPrintPaper.standard
        let photo = UIPrintPaper.bestPaper(forPageSize: CGSize(width: 280, height: 420), withPapersFrom: papers)
        #expect(photo.paperSize == CGSize(width: 288, height: 432))
        let big = UIPrintPaper.bestPaper(forPageSize: CGSize(width: 5000, height: 5000), withPapersFrom: papers)
        #expect(big.paperSize == CGSize(width: 612, height: 1008))
        #expect(UIPrintPaper.letter.printableRect == CGRect(x: 18, y: 18, width: 576, height: 756))
    }

    @Test func simpleTextFormatterPaginatesAndRenders() {
        let text = (1...200).map { "Line \($0)" }.joined(separator: "\n")
        let formatter = UISimpleTextPrintFormatter(text: text)
        let renderer = UIPrintPageRenderer()
        renderer.addPrintFormatter(formatter, startingAtPageAt: 0)
        let data = renderer._pdfData(paper: .a4, landscape: false)
        #expect(formatter.pageCount > 1)
        #expect(renderer.numberOfPages == formatter.pageCount)
        #expect(renderer.printFormattersForPage(at: 1)?.first === formatter)
        let pdf = ParsedPDF(data!)
        #expect(pdf.text.contains("/Count \(formatter.pageCount)"))
        #expect(pdf.crossReferencesAreRight)
        #expect(UIPrintPageRenderer()._pdfData(paper: .a4, landscape: false) == nil)
    }

    @Test func markupFormatterReadsHTML() {
        let s = _HTMLText.attributedString("<h1>Title</h1><p>One &amp; <b>two</b></p><ul><li>a</li><li>b</li></ul>")
        #expect(s.string.contains("Title"))
        #expect(s.string.contains("One & two"))
        #expect(s.string.contains("• a"))
        let formatter = UIMarkupTextPrintFormatter(markupText: "<p>Hello</p>")
        let renderer = UIPrintPageRenderer()
        renderer.addPrintFormatter(formatter, startingAtPageAt: 0)
        #expect(renderer._pdfData(paper: .letter, landscape: true) != nil)
    }

    @Test func viewFormatterPrintsAView() {
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 1000, height: 3000))
        view.backgroundColor = .yellow
        let formatter = view.viewPrintFormatter()
        let renderer = UIPrintPageRenderer()
        renderer.addPrintFormatter(formatter, startingAtPageAt: 0)
        _ = renderer._pdfData(paper: .letter, landscape: false)
        #expect(formatter.pageCount >= 2)
    }

    final class PrintLog: NSObject, UIPrintInteractionControllerDelegate {
        var log: [String] = []
        func printInteractionControllerWillPresentPrinterOptions(_ c: UIPrintInteractionController) { log.append("willPresent") }
        func printInteractionControllerDidPresentPrinterOptions(_ c: UIPrintInteractionController) { log.append("didPresent") }
        func printInteractionControllerWillDismissPrinterOptions(_ c: UIPrintInteractionController) { log.append("willDismiss") }
        func printInteractionControllerDidDismissPrinterOptions(_ c: UIPrintInteractionController) { log.append("didDismiss") }
        func printInteractionControllerWillStartJob(_ c: UIPrintInteractionController) { log.append("willStart") }
        func printInteractionControllerDidFinishJob(_ c: UIPrintInteractionController) { log.append("didFinish") }
        func printInteractionController(_ c: UIPrintInteractionController, choosePaper paperList: [UIPrintPaper]) -> UIPrintPaper {
            log.append("choosePaper")
            return paperList.first { $0.paperSize.width == 595.276 } ?? paperList[0]
        }
    }

    @Test func printInteractionPrintsAPDFThroughThePlatform() async {
        await withFakes { fake in
            let controller = UIPrintInteractionController.shared
            let delegate = PrintLog()
            controller.delegate = delegate
            controller.printPageRenderer = nil
            controller.printFormatter = UISimpleTextPrintFormatter(text: "Hello printer")
            let info = UIPrintInfo.printInfo()
            info.jobName = "Job"
            controller.printInfo = info
            var result: (Bool, (any Error)?)?
            #expect(controller.present(animated: true) { _, completed, error in result = (completed, error) })
            #expect(fake.printed.count == 1)
            #expect(fake.printed[0].job == "Job")
            #expect(ParsedPDF(fake.printed[0].data).text.hasPrefix("%PDF"))
            #expect(controller.printPaper?.paperSize.width == 595.276)
            fake.printCompletion?(.completed)
            #expect(result?.0 == true && result?.1 == nil)
            #expect(delegate.log == ["choosePaper", "willPresent", "didPresent", "willDismiss", "didDismiss", "willStart", "didFinish"])

            controller.printFormatter = nil
            controller.printingItem = UIImage(systemName: "star")
            #expect(controller.present(animated: false) { _, completed, error in result = (completed, error) })
            fake.printCompletion?(.cancelled)
            #expect(result?.0 == false && result?.1 == nil)
            controller.printingItem = nil
            controller.delegate = nil
        }
    }

    @Test func printingWithoutContentOrPlatformFails() async {
        let controller = UIPrintInteractionController.shared
        controller.printFormatter = nil
        controller.printPageRenderer = nil
        controller.printingItem = nil
        controller.printingItems = nil
        var error: (any Error)?
        #expect(!controller.present(animated: true) { _, _, e in error = e })
        #expect((error as? UIPrintError)?.code == .notAvailable)
        await withFakes { _ in
            #expect(!controller.present(animated: true) { _, _, e in error = e })
            #expect((error as? UIPrintError)?.code == .noContent)
            controller.printingItem = Data("not an image".utf8)
            #expect(!controller.present(animated: true) { _, _, e in error = e })
            #expect((error as? UIPrintError)?.code == .unknownImageFormat)
            controller.printingItem = nil
        }
        #expect(UIPrintInteractionController.canPrint(Data("%PDF-1.4\n".utf8)))
        #expect(!UIPrintInteractionController.canPrint(Data([1, 2, 3])))
        #expect(UIPrintInteractionController.printableUTIs.contains("com.adobe.pdf"))
        #expect((UIPrintError(.jobFailed) as NSError).domain == UIPrintErrorDomain)
    }

    @Test func printersAreUnreachableAsOnAnAppWithoutPrinterAccess() async throws {
        let printer = UIPrinter(url: URL(string: "ipp://printer.local/ipp")!)
        #expect(printer.displayName == "printer.local")
        var reached: Bool?
        printer.contactPrinter { reached = $0 }
        try await wait(0.1)
        #expect(reached == false)
        var error: (any Error)?
        #expect(!UIPrintInteractionController.shared.print(to: printer) { _, _, e in error = e })
        #expect((error as? UIPrintError)?.code == .notAvailable)
        let picker = UIPrinterPickerController(initiallySelectedPrinter: printer)
        var picked: Bool?
        #expect(!picker.present(animated: true) { _, selected, _ in picked = selected })
        try await wait(0.1)
        #expect(picked == false)
        #expect(picker.selectedPrinter === printer)
        #expect(UIPrintServiceExtension().printerDestinations(for: UIPrintInfo.printInfo()).isEmpty)
    }

    // MARK: Types and item providers

    @Test func uniformTypes() {
        #expect(UTType.png.conforms(to: .image))
        #expect(UTType.png.conforms(to: .data))
        #expect(!UTType.png.conforms(to: .text))
        #expect(UTType(filenameExtension: "PDF") == .pdf)
        #expect(UTType(mimeType: "image/jpeg") == .jpeg)
        #expect(UTType.plainText.preferredMIMEType == "text/plain")
        let dynamic = UTType(filenameExtension: "zzqx")
        #expect(dynamic?.isDynamic == true)
        #expect(dynamic?.preferredFilenameExtension == "zzqx")
        #expect(UTType("public.jpeg") == UTType.jpeg)
        let custom = UTType(exportedAs: "com.example.thing", conformingTo: .json)
        #expect(custom.conforms(to: .text))
    }

    @Test func itemProvidersLoadObjectsAndData() async throws {
        let provider = NSItemProvider(object: "hello" as NSString)
        #expect(provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier))
        #expect(provider.canLoadObject(ofClass: NSString.self))
        let text: String? = await withCheckedContinuation { c in _ = provider.loadObject(ofClass: String.self) { s, _ in c.resume(returning: s) } }
        #expect(text == "hello")

        let image = UIGraphicsImageRenderer(size: CGSize(width: 2, height: 2)).image { _ in UIColor.red.setFill(); UIRectFill(CGRect(x: 0, y: 0, width: 2, height: 2)) }
        let imageProvider = NSItemProvider(object: image)
        #expect(imageProvider.registeredTypeIdentifiers.contains(UTType.png.identifier))
        let data: Data? = await withCheckedContinuation { c in
            _ = imageProvider.loadDataRepresentation(forTypeIdentifier: UTType.png.identifier) { d, _ in c.resume(returning: d) }
        }
        #expect(data.map { Array($0.prefix(4)) } == [0x89, 0x50, 0x4E, 0x47])
        imageProvider.preferredPresentationSize = CGSize(width: 10, height: 20)
        imageProvider.preferredPresentationStyle = .inline
        #expect(imageProvider.preferredPresentationSize == CGSize(width: 10, height: 20))
        #expect(imageProvider.preferredPresentationStyle == .inline)
        let attributed = try NSAttributedString.object(withItemProviderData: Data("rich".utf8), typeIdentifier: UTType.utf8PlainText.identifier)
        #expect(attributed.string == "rich")
    }

    @Test func pasteboardItemProvidersRoundTrip() async throws {
        let board = UIPasteboard.withUniqueName()
        board.setObjects(["copied" as NSString])
        #expect(board.string == "copied")
        let providers = board.itemProviders
        #expect(providers.count == 1)
        #expect(providers[0].hasItemConformingToTypeIdentifier(UTType.plainText.identifier))
        let url = URL(string: "https://example.com/a")!
        let p = NSItemProvider()
        p.registerObject(url)
        board.itemProviders = [p]
        #expect(board.url == url)
        board.setItemProviders([NSItemProvider(object: "soon gone" as NSString)], localOnly: true, expirationDate: Date().addingTimeInterval(0.1))
        #expect(board.string == "soon gone")
        try await wait(0.4)
        #expect(board.string == nil)
        UIPasteboard.remove(withName: board.name)
    }

    @Test func concealedPasteboardItemsAreSetLikeOthers() {
        let board = UIPasteboard.withUniqueName()
        board.setObjects(["secret" as NSString], localOnly: false, expirationDate: nil, concealed: true)
        #expect(board.string == "secret")
        let url = URL(string: "https://example.com/b")!
        let provider = NSItemProvider()
        provider.registerObject(url)
        board.setItemProviders([provider], localOnly: true, expirationDate: nil, concealed: true)
        #expect(board.url == url)
        UIPasteboard.remove(withName: board.name)
    }

    @Test func navigationControllersKeepTheirBarContainerBehavior() {
        let nav = UINavigationController(rootViewController: UIViewController())
        #expect(nav.barContainerBehavior == .automatic)
        nav.barContainerBehavior = .local
        #expect(nav.barContainerBehavior == .local)
    }

    final class PasteTarget: UIView {
        var pasted: String?
        override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool { action == "paste:" }
        override func paste(_ sender: Any?) { pasted = UIPasteboard.general.string }
    }

    @Test func pasteControlEnablesForAcceptedTypesAndPastes() {
        let saved = UIPasteboard.general.items
        defer { UIPasteboard.general.items = saved }
        let target = PasteTarget()
        target.pasteConfiguration = UIPasteConfiguration(forAccepting: NSString.self)
        #expect(target.pasteConfiguration?.acceptableTypeIdentifiers.contains(UTType.utf8PlainText.identifier) == true)
        let control = UIPasteControl(configuration: UIPasteControl.Configuration())
        UIPasteboard.general.items = []
        control.target = target
        #expect(!control.isEnabled)
        UIPasteboard.general.string = "pasted text"
        control._refresh()
        #expect(control.isEnabled)
        control._paste()
        #expect(target.pasted == "pasted text")
        #expect(control.intrinsicContentSize.width > 0)
    }

    // MARK: Document picker and browser

    final class PickerLog: NSObject, UIDocumentPickerDelegate {
        var picked: [URL] = []
        var single: URL?
        var cancelled = 0
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) { picked = urls }
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentAt url: URL) { single = url }
        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { cancelled += 1 }
    }

    @Test func documentPickerOpensThroughTheStorageAccessFramework() async throws {
        try await withFakes { fake in
            let root = UIViewController()
            _ = window(root)
            let log = PickerLog()
            let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.pdf, .image], asCopy: true)
            picker.delegate = log
            picker.allowsMultipleSelection = true
            #expect(picker.documentPickerMode == .import)
            root.present(picker, animated: false)
            try await wait(0.1)
            #expect(fake.opened.count == 1)
            #expect(fake.opened[0].mimeTypes == ["application/pdf", "image/*"])
            #expect(fake.opened[0].multiple)
            let file = URL(fileURLWithPath: fake.opened[0].directory).appendingPathComponent("a.pdf")
            try Data("%PDF".utf8).write(to: file)
            fake.pending?(.picked([PickedFile(path: file.path, name: "a.pdf", mimeType: "application/pdf")]))
            try await wait(0.1)
            #expect(log.picked == [file])
            // A delegate with the new method doesn't also get the deprecated one, as on iOS.
            #expect(log.single == nil)
            #expect(root.presentedViewController == nil)

            let again = UIDocumentPickerViewController(forOpeningContentTypes: [.folder])
            again.delegate = log
            root.present(again, animated: false)
            try await wait(0.1)
            #expect(fake.opened.last?.folders == true)
            fake.pending?(.cancelled)
            try await wait(0.1)
            #expect(log.cancelled == 1)
        }
    }

    final class DeprecatedPickerLog: NSObject, UIDocumentPickerDelegate {
        var single: URL?
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentAt url: URL) { single = url }
    }

    @Test func documentPickerFallsBackToTheDeprecatedDelegateMethod() async throws {
        try await withFakes { fake in
            let root = UIViewController()
            _ = window(root)
            let log = DeprecatedPickerLog()
            let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.plainText], asCopy: true)
            picker.delegate = log
            root.present(picker, animated: false)
            try await wait(0.1)
            let file = URL(fileURLWithPath: fake.opened[0].directory).appendingPathComponent("a.txt")
            try Data("a".utf8).write(to: file)
            fake.pending?(.picked([PickedFile(path: file.path, name: "a.txt")]))
            try await wait(0.1)
            #expect(log.single == file)
        }
    }

    @Test func documentPickerExportsAndMoves() async throws {
        try await withFakes { fake in
            let root = UIViewController()
            _ = window(root)
            let log = PickerLog()
            let file = FileManager.default.temporaryDirectory.appendingPathComponent("export-\(UUID().uuidString).txt")
            try Data("x".utf8).write(to: file)
            let picker = UIDocumentPickerViewController(forExporting: [file])
            #expect(picker.documentPickerMode == .moveToService)
            picker.delegate = log
            root.present(picker, animated: false)
            try await wait(0.1)
            #expect(fake.exported == [[file.path]])
            fake.pending?(.picked([PickedFile(path: file.path, name: "x.txt", sourceURI: "content://docs/x.txt")]))
            try await wait(0.1)
            #expect(log.picked == [URL(string: "content://docs/x.txt")!])
            #expect(!FileManager.default.fileExists(atPath: file.path))
        }
    }

    @Test func documentPickerWithoutPlatformCancels() async throws {
        let root = UIViewController()
        _ = window(root)
        let log = PickerLog()
        let picker = UIDocumentPickerViewController(documentTypes: ["public.text"], in: .open)
        picker.delegate = log
        root.present(picker, animated: false)
        try await wait(0.1)
        #expect(log.cancelled == 1)
        #expect(root.presentedViewController == nil)
    }

    final class BrowserLog: NSObject, UIDocumentBrowserViewControllerDelegate {
        var picked: [URL] = []
        var imported: (URL, URL)?
        var source: URL?
        func documentBrowser(_ controller: UIDocumentBrowserViewController, didPickDocumentsAt documentURLs: [URL]) { picked = documentURLs }
        func documentBrowser(_ controller: UIDocumentBrowserViewController, didRequestDocumentCreationWithHandler importHandler: @escaping (URL?, UIDocumentBrowserViewController.ImportMode) -> Void) {
            importHandler(source, .copy)
        }
        func documentBrowser(_ controller: UIDocumentBrowserViewController, didImportDocumentAt sourceURL: URL, toDestinationURL destinationURL: URL) {
            imported = (sourceURL, destinationURL)
        }
    }

    final class DeprecatedBrowserLog: NSObject, UIDocumentBrowserViewControllerDelegate {
        var picked: [URL] = []
        func documentBrowser(_ controller: UIDocumentBrowserViewController, didPickDocumentURLs documentURLs: [URL]) { picked = documentURLs }
    }

    @Test func documentBrowserListsCreatesRenamesAndReveals() throws {
        let docs = _DocumentPlatform.documentsDirectory
        let name = "browser-\(UUID().uuidString)"
        let template = FileManager.default.temporaryDirectory.appendingPathComponent("\(name).txt")
        try Data("t".utf8).write(to: template)
        let browser = UIDocumentBrowserViewController(forOpening: [.plainText])
        let log = BrowserLog()
        log.source = template
        browser.delegate = log
        browser.loadViewIfNeeded()
        browser._create()
        let created = try #require(log.imported?.1)
        #expect(created.deletingLastPathComponent().standardizedFileURL.path == docs.standardizedFileURL.path)
        #expect(browser._list.urls.contains { $0.lastPathComponent == created.lastPathComponent })
        #expect(browser.allowedContentTypes == [UTType.plainText.identifier])

        var renamed: URL?
        browser.renameDocument(at: created, proposedName: name + "-renamed") { url, _ in renamed = url }
        #expect(renamed?.lastPathComponent == name + "-renamed.txt")

        var revealed: URL?
        browser.revealDocument(at: template, importIfNeeded: true) { url, _ in revealed = url }
        #expect(revealed?.deletingLastPathComponent().standardizedFileURL.path == docs.standardizedFileURL.path)
        var failure: (any Error)?
        browser.revealDocument(at: template, importIfNeeded: false) { _, e in failure = e }
        #expect((failure as? UIDocumentBrowserError)?.code == .noLocationAvailable)
        #expect((UIDocumentBrowserError(.generic) as NSError).domain == UIDocumentBrowserErrorDomain)

        browser._pick([renamed!])
        #expect(log.picked == [renamed!])
        // A delegate with only the deprecated method gets that one.
        let old = DeprecatedBrowserLog()
        browser.delegate = old
        browser._pick([renamed!])
        #expect(old.picked == [renamed!])
        for url in [renamed, revealed, template].compactMap({ $0 }) { try? FileManager.default.removeItem(at: url) }
    }

    // MARK: Interaction controller and document view controller

    @MainActor final class PreviewDelegate: NSObject, UIDocumentInteractionControllerDelegate {
        let presenter = UIViewController()
        var log: [String] = []
        func documentInteractionControllerViewControllerForPreview(_ controller: UIDocumentInteractionController) -> UIViewController { presenter }
        func documentInteractionControllerWillBeginPreview(_ controller: UIDocumentInteractionController) { log.append("willBegin") }
        func documentInteractionControllerDidEndPreview(_ controller: UIDocumentInteractionController) { log.append("didEnd") }
    }

    @Test func interactionControllerOpensFilesInOtherApps() async throws {
        try await withFakes { fake in
            let file = FileManager.default.temporaryDirectory.appendingPathComponent("view-\(UUID().uuidString).pdf")
            try Data("%PDF-1.4".utf8).write(to: file)
            defer { try? FileManager.default.removeItem(at: file) }
            let controller = UIDocumentInteractionController(url: file)
            #expect(controller.uti == UTType.pdf.identifier)
            #expect(controller.name == file.lastPathComponent)
            #expect(!controller.presentPreview(animated: true)) // no delegate, as on iOS
            let delegate = PreviewDelegate()
            controller.delegate = delegate
            #expect(controller.presentPreview(animated: true))
            #expect(fake.viewed.last?.mime == "application/pdf")
            #expect(fake.viewed.last?.chooser == nil)
            NotificationCenter.default.post(name: UIApplication.willResignActiveNotification, object: nil)
            NotificationCenter.default.post(name: UIApplication.didBecomeActiveNotification, object: nil)
            #expect(delegate.log == ["willBegin", "didEnd"])
            #expect(controller.presentOpenInMenu(from: .zero, in: UIView(), animated: true))
            #expect(fake.viewed.last?.chooser != nil)
            #expect(controller.presentOptionsMenu(from: .zero, in: UIView(), animated: true))
            #expect(fake.sharedFiles.last?.paths == [file.path])
            #expect(controller.gestureRecognizers.count == 2)
        }
    }

    final class TextDocument: UIDocument {
        var text = ""
        override func load(fromContents contents: Any, ofType typeName: String?) throws {
            text = String(decoding: (contents as? Data) ?? Data(), as: UTF8.self)
        }
    }

    final class OpenLog: UIDocumentViewController {
        var opened = 0
        override func documentDidOpen() { opened += 1 }
    }

    @Test func documentViewControllerOpensItsDocument() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("doc-\(UUID().uuidString).txt")
        try Data("content".utf8).write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        let document = TextDocument(fileURL: file)
        let controller = OpenLog(document: document)
        let nav = UINavigationController(rootViewController: controller)
        _ = window(nav)
        try await wait(0.5)
        #expect(controller.opened == 1)
        #expect(document.text == "content")
        #expect(controller.navigationItem.title == file.deletingPathExtension().lastPathComponent)
        #expect(controller.navigationItem.documentProperties != nil)
        #expect(controller.undoRedoItemGroup.barButtonItems.count == 2)
        #expect(UIDocumentViewController.LaunchOptions.createDocumentAction(withIntent: .default).title == "Create Document")

        // Appearing again (after a presented controller goes) doesn't announce the open document again.
        let cover = UIViewController()
        cover.modalPresentationStyle = .fullScreen
        controller.present(cover, animated: false)
        try await wait(0.2)
        cover.dismiss(animated: false)
        try await wait(0.5)
        #expect(controller.opened == 1)
    }

    @Test func managedDocumentsCantOpenWithoutCoreData() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("store-\(UUID().uuidString)")
        try Data().write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        let document = UIManagedDocument(fileURL: file)
        #expect(UIManagedDocument.persistentStoreName == "persistentStore")
        #expect(throws: CocoaError.self) { try document.configurePersistentStoreCoordinator(for: file, ofType: "SQLite", modelConfiguration: nil) }
        let opened: Bool = await withCheckedContinuation { c in document.open { c.resume(returning: $0) } }
        #expect(!opened)
    }

    @Test func documentMessagesRoundTrip() {
        let document = UIDocument(fileURL: URL(fileURLWithPath: "/tmp/x.txt"))
        let note = UIDocument.StateChangedMessage.makeNotification(UIDocument.StateChangedMessage(document: document))
        #expect(note.name == UIDocument.stateChangedNotification)
        #expect(UIDocument.StateChangedMessage.makeMessage(note)?.document === document)
        let moved = UIDocument.DidMoveToWritableLocationMessage(document: document, oldURL: URL(fileURLWithPath: "/tmp/old"))
        let back = UIDocument.DidMoveToWritableLocationMessage.makeMessage(UIDocument.DidMoveToWritableLocationMessage.makeNotification(moved))
        #expect(back?.oldURL.path == "/tmp/old")
        #expect(UIDocumentProperties(url: URL(fileURLWithPath: "/tmp/x.txt")).wantsIconRepresentation == false)
    }

    // MARK: Images and photos

    final class ImageLog: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        var info: [UIImagePickerController.InfoKey: Any]?
        var cancelled = false
        /// Whether the picker was still presented when the delegate heard (it's the delegate's to dismiss).
        var stillPresented: [Bool] = []
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            self.info = info
            stillPresented.append(picker.presentingViewController != nil)
            picker.dismiss(animated: false)
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            cancelled = true
            stillPresented.append(picker.presentingViewController != nil)
            picker.dismiss(animated: false)
        }
    }

    /// A delegate without the picker's methods: the picker dismisses itself.
    final class SilentImageDelegate: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {}

    @Test func imagePickerLeavesDismissalToItsDelegate() async throws {
        try await withFakes { fake in
            let root = UIViewController()
            _ = window(root)
            let silent = SilentImageDelegate()
            let picker = UIImagePickerController()
            picker.delegate = silent
            root.present(picker, animated: false)
            try await wait(0.1)
            fake.pending?(.cancelled)
            try await wait(0.5)
            #expect(root.presentedViewController == nil)

            // Presenting the same picker again starts the photo picker again.
            let log = ImageLog()
            picker.delegate = log
            root.present(picker, animated: false)
            try await wait(0.1)
            #expect(fake.media.count == 2)
            fake.pending?(.cancelled)
            try await wait(0.1)
            #expect(log.cancelled)
            #expect(log.stillPresented == [true])
            #expect(root.presentedViewController == nil)
        }
    }

    @Test func imagePickerUsesThePhotoPickerAndCamera() async throws {
        #expect(!UIImagePickerController.isSourceTypeAvailable(.camera))
        try await withFakes { fake in
            #expect(UIImagePickerController.isSourceTypeAvailable(.camera))
            #expect(UIImagePickerController.isSourceTypeAvailable(.photoLibrary))
            #expect(UIImagePickerController.isCameraDeviceAvailable(.front))
            #expect(!UIImagePickerController.isFlashAvailable(for: .rear))
            #expect(UIImagePickerController.availableMediaTypes(for: .camera) == ["public.image", "public.movie"])
            let root = UIViewController()
            _ = window(root)
            let log = ImageLog()
            let picker = UIImagePickerController()
            picker.delegate = log
            picker.allowsEditing = true
            root.present(picker, animated: false)
            try await wait(0.1)
            #expect(fake.media.count == 1 && fake.media[0].images && !fake.media[0].videos && fake.media[0].limit == 1)
            // The host has no image decoder, so a video stands in; an image that can't be read counts as cancelled.
            let file = FileManager.default.temporaryDirectory.appendingPathComponent("pick-\(UUID().uuidString).mp4")
            try Data([0, 0, 0, 0x18]).write(to: file)
            fake.pending?(.picked([PickedFile(path: file.path, name: "p.mp4", mimeType: "video/mp4", sourceURI: "content://media/1")]))
            try await wait(0.1)
            #expect(picker.presentingViewController == nil)
            #expect(log.stillPresented == [true])
            #expect(log.info?[.mediaType] as? String == "public.movie")
            #expect(log.info?[.mediaURL] as? URL == file)
            #expect(log.info?[.referenceURL] as? URL == URL(string: "content://media/1"))
            #expect(!log.cancelled)

            let camera = UIImagePickerController()
            camera.sourceType = .camera
            camera.cameraDevice = .front
            camera.delegate = log
            root.present(camera, animated: false)
            try await wait(0.1)
            #expect(fake.captures.count == 1)
            fake.pending?(.cancelled)
            try await wait(0.1)
            #expect(log.cancelled)
            #expect(!camera.startVideoCapture())
        }
    }

    final class SaveTarget: NSObject, SelectorPerforming {
        var results: [Any?] = []
        func perform(_ selector: Selector, with sender: Any?) { results.append(sender) }
    }

    @Test func savingToPhotosGoesToMediaStore() async {
        let target = SaveTarget()
        let image = UIImage(systemName: "star")!
        UIImageWriteToSavedPhotosAlbum(image, target, "image:didFinishSavingWithError:contextInfo:", nil)
        try? await wait(0.1)
        #expect(target.results.count == 1)
        #expect(target.results.first.map { $0 is NSError } == true)
        await withFakes { fake in
            UIImageWriteToSavedPhotosAlbum(image, target, "image:didFinishSavingWithError:contextInfo:", nil)
            try? await wait(0.1)
            #expect(fake.saved.count == 1)
            #expect(fake.saved.first.map { $0.mime == "image/png" || $0.mime == "image/jpeg" } == true)
            #expect(target.results.count == 2)
            #expect(target.results.last.map { $0 == nil } == true)
            #expect(!UIVideoAtPathIsCompatibleWithSavedPhotosAlbum("/nonexistent.mp4"))
            UISaveVideoAtPathToSavedPhotosAlbum("/nonexistent.mp4", target, "done", nil)
            try? await wait(0.1)
            #expect(target.results.count == 3)
            #expect(target.results.last.map { $0 is NSError } == true)
        }
    }

    @Test func imageReaderConfigurationAndUnreadableData() async {
        // The host has no image decoder (Android's BitmapFactory does the decoding), so only the failure path runs here.
        var config = UIImageReader.Configuration()
        #expect(config.preferredThumbnailSize == .zero)
        #expect(config.pixelsPerInch == 0)
        config.preferredThumbnailSize = CGSize(width: 100, height: 100)
        let reader = UIImageReader(configuration: config)
        #expect(reader.configuration.preferredThumbnailSize == CGSize(width: 100, height: 100))
        #expect(Self.syncImage(reader, Data([0])) == nil)
        let image = await UIImageReader.default.image(data: Data([1, 2, 3]))
        #expect(image == nil)
    }

    private static func syncImage(_ reader: UIImageReader, _ data: Data) -> UIImage? {
        reader.image(data: data)
    }

    // MARK: Activities

    final class Shout: UIActivity {
        var items: [Any] = []
        var performed = false
        override var activityType: UIActivity.ActivityType? { UIActivity.ActivityType("test.shout") }
        override var activityTitle: String? { "Shout" }
        override func canPerform(withActivityItems activityItems: [Any]) -> Bool { true }
        override func prepare(withActivityItems activityItems: [Any]) { items = activityItems }
        override func perform() { performed = true; activityDidFinish(true) }
    }

    final class Provider: UIActivityItemProvider, @unchecked Sendable {
        override var item: Any { "made for \(activityType?.rawValue ?? "nil")" }
    }

    @Test func applicationActivitiesShowInTheShareSheet() async throws {
        let root = UIViewController()
        _ = window(root)
        let shout = Shout()
        let share = UIActivityViewController(activityItems: ["hi", Provider(placeholderItem: "placeholder")], applicationActivities: [shout])
        var result: (UIActivity.ActivityType?, Bool)?
        share.completionWithItemsHandler = { type, completed, _, _ in result = (type, completed) }
        root.present(share, animated: false)
        try await wait(0.5)
        let sheet = try #require(share.presentedViewController as? UIAlertController)
        #expect(sheet.actions.map(\.title).contains("Shout"))
        #expect(sheet.actions.map(\.title).contains("Copy"))
        #expect(sheet.actions.map(\.title).contains("More…"))
        let action = try #require(sheet.actions.first { $0.title == "Shout" })
        sheet.dismiss(animated: false)
        action._handler?(action)
        try await wait(0.3)
        #expect(shout.performed)
        #expect(shout.items.first as? String == "hi")
        #expect(shout.items.last as? String == "made for test.shout")
        #expect(result?.0?.rawValue == "test.shout" && result?.1 == true)
    }

    @Test func shareSheetSharesImagesAsFiles() async throws {
        try await withFakes { fake in
            let root = UIViewController()
            _ = window(root)
            let share = UIActivityViewController(activityItems: ["caption", UIImage(systemName: "star")!], applicationActivities: nil)
            root.present(share, animated: false)
            try await wait(0.3)
            #expect(fake.sharedFiles.count == 1)
            #expect(fake.sharedFiles[0].paths.count == 1 && fake.sharedFiles[0].paths[0].hasSuffix(".png"))
            #expect(fake.sharedFiles[0].text == "caption")
            share._finish(completed: false)
        }
    }

    @Test func activityItemsConfigurationAnswersFromItsClosures() {
        let configuration = UIActivityItemsConfiguration(objects: ["a" as NSString])
        configuration.metadataProvider = { $0 == .title ? "Title" : nil }
        configuration.perItemMetadataProvider = { i, _ in "item \(i)" }
        configuration.applicationActivitiesProvider = { [Shout()] }
        #expect(configuration.itemProvidersForActivityItemsConfiguration.count == 1)
        #expect(configuration.activityItemsConfigurationMetadata(key: .title) as? String == "Title")
        #expect(configuration.activityItemsConfigurationMetadataForItem(at: 2, key: .messageBody) as? String == "item 2")
        #expect(configuration.activityItemsConfigurationSupports(interaction: .share))
        #expect(!configuration.activityItemsConfigurationSupports(interaction: .copy))
        #expect(configuration.applicationActivitiesForActivityItemsConfiguration?.count == 1)
        let view = UIView()
        view.activityItemsConfiguration = configuration
        #expect(view.activityItemsConfiguration === configuration)
        let restriction = UIActivityViewController.CollaborationModeRestriction(disabledMode: .collaborate, alertTitle: "T", alertMessage: "M")
        #expect(restriction.alertTitle == "T" && restriction.disabledMode == .collaborate)
    }

    // MARK: Notifications

    final class AppLog: UIResponder, UIApplicationDelegate {
        var received: [UILocalNotification] = []
        var registered: UIUserNotificationSettings?
        func application(_ application: UIApplication, didReceive notification: UILocalNotification) { received.append(notification) }
        func application(_ application: UIApplication, didRegister notificationSettings: UIUserNotificationSettings) { registered = notificationSettings }
    }

    @Test func localNotificationsScheduleDeliverAndCancel() async throws {
        let fake = FakeNotifications()
        DocumentServicesOverride.notifications = fake
        let savedApp = UIApplication._shared
        let app = UIApplication()
        let delegate = AppLog()
        app.delegate = delegate
        UIApplication._shared = app
        defer {
            UIApplication._shared = savedApp
            DocumentServicesOverride.notifications = nil
            UserDefaults.standard.removeObject(forKey: _LocalNotifications.storeKey)
        }
        app.cancelAllLocalNotifications()
        let n = UILocalNotification()
        n.fireDate = Date().addingTimeInterval(3600)
        n.alertTitle = "Title"
        n.alertBody = "Body"
        n.soundName = UILocalNotificationDefaultSoundName
        n.repeatInterval = .day
        n.userInfo = ["k": "v", "n": 3]
        app.scheduleLocalNotification(n)
        let request = try #require(fake.scheduled.last)
        #expect(request.title == "Title" && request.body == "Body" && request.playsSound)
        #expect(request.repeatInterval == NSCalendar.Unit.day.rawValue)
        #expect(abs(request.fireDate - n.fireDate!.timeIntervalSince1970) < 1)
        #expect(app.scheduledLocalNotifications?.count == 1)
        #expect(app.scheduledLocalNotifications?.first?.alertBody == "Body")

        // Firing while the app is active reaches the delegate; so does a tapped one.
        fake.onDeliverWhileActive?(request.payload)
        #expect(delegate.received.last?.userInfo?["k"] as? String == "v")
        fake.opened = request.payload
        _LocalNotifications.applicationDidBecomeActive()
        #expect(delegate.received.count == 2)
        #expect(fake.active)

        app.cancelLocalNotification(n)
        #expect(fake.cancelled == [request.identifier])
        #expect(app.scheduledLocalNotifications?.isEmpty == true)

        app.presentLocalNotificationNow(n)
        #expect(fake.scheduled.count == 2 && fake.scheduled[1].repeatInterval == 0)
        // Presented now under its own identifier, so it doesn't replace a scheduled one.
        #expect(fake.scheduled[1].identifier != request.identifier)

        // iOS schedules copies: one object scheduled twice (with a new date) is two notifications, and
        // cancelling a copy from scheduledLocalNotifications cancels its notification.
        let reused = UILocalNotification()
        reused.alertBody = "Reused"
        reused.fireDate = Date().addingTimeInterval(600)
        app.scheduleLocalNotification(reused)
        reused.fireDate = Date().addingTimeInterval(1200)
        app.scheduleLocalNotification(reused)
        #expect(Set(fake.scheduled.suffix(2).map(\.identifier)).count == 2)
        #expect(app.scheduledLocalNotifications?.count == 2)
        let first = try #require(app.scheduledLocalNotifications?.first)
        app.cancelLocalNotification(first)
        #expect(app.scheduledLocalNotifications?.count == 1)
        app.cancelAllLocalNotifications()
        #expect(app.scheduledLocalNotifications?.isEmpty == true)

        // A notification tapped to launch the app comes in the launch options, and isn't delivered again.
        let before = delegate.received.count
        fake.opened = request.payload
        #expect(_LocalNotifications.takeLaunchNotification()?.alertBody == "Body")
        _LocalNotifications.applicationDidBecomeActive()
        #expect(delegate.received.count == before)

        // A new service (the activity was re-created) gets the delivery handler too.
        let replacement = FakeNotifications()
        DocumentServicesOverride.notifications = replacement
        _ = _LocalNotifications.service
        replacement.onDeliverWhileActive?(request.payload)
        #expect(delegate.received.count == before + 1)
        DocumentServicesOverride.notifications = fake

        app.registerUserNotificationSettings(UIUserNotificationSettings(types: [.alert, .badge], categories: nil))
        try await wait(0.1)
        #expect(delegate.registered?.types == [.alert, .badge])
        fake.enabled = false
        #expect(app.currentUserNotificationSettings?.types == [])

        let category = UIMutableUserNotificationCategory()
        category.identifier = "c"
        let action = UIMutableUserNotificationAction()
        action.title = "Reply"
        action.behavior = .textInput
        category.setActions([action], for: .default)
        #expect(category.actions(for: .minimal)?.first?.title == "Reply")
        #expect(UIUserNotificationActionResponseTypedTextKey == "UIUserNotificationActionResponseTypedTextKey")
    }

    @Test func floatingFireDatesFollowTheCurrentTimeZone() {
        let n = UILocalNotification()
        n.fireDate = Date(timeIntervalSince1970: 1_000_000)
        #expect(_LocalNotifications.fireDate(n) == n.fireDate)
        n.timeZone = TimeZone(identifier: "UTC")
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        let wall = utc.dateComponents([.hour, .minute], from: n.fireDate!)
        let local = Calendar.current.dateComponents([.hour, .minute], from: _LocalNotifications.fireDate(n))
        #expect(wall == local)
    }

    // MARK: Web views

    final class WebLog: NSObject, UIWebViewDelegate {
        var log: [String] = []
        var errors: [NSError] = []
        var allow = true
        func webView(_ webView: UIWebView, shouldStartLoadWith request: URLRequest, navigationType: UIWebView.NavigationType) -> Bool {
            log.append("should \(request.url?.absoluteString ?? "") \(navigationType.rawValue)")
            return allow
        }
        func webViewDidStartLoad(_ webView: UIWebView) { log.append("start") }
        func webViewDidFinishLoad(_ webView: UIWebView) { log.append("finish") }
        func webView(_ webView: UIWebView, didFailLoadWithError error: any Error) { errors.append(error as NSError) }
    }

    @Test func webViewWithoutPlatformFailsLoads() async throws {
        let web = UIWebView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        let log = WebLog()
        web.delegate = log
        web.loadHTMLString("<p>x</p>", baseURL: nil)
        try await wait(0.1)
        #expect(log.errors.first?.code == NSURLErrorUnsupportedURL)
        #expect(web.stringByEvaluatingJavaScript(from: "1+1") == nil)
    }

    @Test func webViewDrivesAnAndroidWebViewOverItsFrame() async throws {
        let service = FakeWebViews()
        DocumentServicesOverride.webViews = service
        defer { DocumentServicesOverride.webViews = nil }
        let root = UIViewController()
        let w = window(root)
        let web = UIWebView(frame: CGRect(x: 10, y: 20, width: 100, height: 50))
        root.view.addSubview(web)
        let log = WebLog()
        web.delegate = log
        web.loadRequest(URLRequest(url: URL(string: "https://example.com/")!))
        let handle = try #require(service.made.first)
        #expect(handle.loaded == ["https://example.com/"])
        #expect(log.log.first == "should https://example.com/ 5")
        w.layoutIfNeeded()
        web.layoutIfNeeded()
        web._sync()
        let scale = w.screen.scale
        let frame = try #require(handle.frames.last)
        #expect(frame.0 == Int((10 * scale).rounded()) && frame.2 == Int((100 * scale).rounded()))
        #expect(handle.visible.last == true)
        handle.didStartLoad?("https://example.com/")
        #expect(web.isLoading)
        handle.didFinishLoad?("https://example.com/")
        #expect(!web.isLoading)
        #expect(web.request?.url?.absoluteString == "https://example.com/")
        log.allow = false
        #expect(handle.shouldStartLoad?("https://blocked.example/", .linkClicked) == false)
        handle.didFailLoad?("https://x/", -2, "no host")
        #expect(log.errors.last?.code == NSURLErrorCannotFindHost)
        web.isHidden = true
        web._sync()
        #expect(handle.visible.last == false)
        _ = web.stringByEvaluatingJavaScript(from: "document.title")
        #expect(handle.scripts == ["document.title"])
        web.removeFromSuperview()
    }

    @Test func findPasteboardNameAndLongMarkup() {
        #expect(UIPasteboardNameFind == "com.apple.UIKit.pboard.find")
        // Long markup converts with words spaced and blocks separated as for short markup.
        let html = String(repeating: "<p>Some <b>bold</b>   words\nhere</p>", count: 2000)
        let text = _HTMLText.attributedString(html).string
        #expect(text.hasPrefix("Some bold words here\n\nSome bold"))
        #expect(text.components(separatedBy: "\n\n").count == 2000)
    }

    @Test func photoSearchSuggestionsKeepTheirValues() {
        let s = UIPhotoSearchSuggestion()
        s.whoValues = ["Ann"]
        #expect(s.whoValues == ["Ann"] && s.whenValues.isEmpty)
    }
}
}

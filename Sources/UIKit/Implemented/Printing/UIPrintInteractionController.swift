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
import UIKitPlatform

// Printing through Android's print framework: the content becomes a PDF (UIPrintPageRenderer,
// UIGraphicsPDFRenderer) that PrintManager's dialog prints or saves. Android picks printers in its own
// dialog, so there's no printer picker or direct printing to a known printer.

@preconcurrency @MainActor open class UIPrintInteractionController: NSObject {
    private static let _shared = UIPrintInteractionController()
    private var _completion: CompletionHandler?
    private var _active = false
    private var _paper: UIPrintPaper?

    open class var shared: UIPrintInteractionController { _shared }

    /// Whether the platform can print (Android's print framework, through AndroidKit's Java helper).
    open class var isPrintingAvailable: Bool { _DocumentPlatform.documents != nil }

    /// PDF and the image formats UIKit decodes.
    open class var printableUTIs: Set<String> {
        ["com.adobe.pdf", "public.jpeg", "public.png", "com.compuserve.gif", "com.microsoft.bmp", "org.webmproject.webp",
         "public.heic", "public.heif", "public.image"]
    }

    @discardableResult open class func canPrint(_ data: Data) -> Bool {
        _isPDF(data) || UIImage(data: data) != nil
    }

    /// A file URL of a PDF or an image.
    @discardableResult open class func canPrint(_ url: URL) -> Bool {
        guard url.isFileURL, let data = try? Data(contentsOf: url) else { return false }
        return canPrint(data)
    }

    static func _isPDF(_ data: Data) -> Bool { data.prefix(5) == Data("%PDF-".utf8) }

    open weak var delegate: (any UIPrintInteractionControllerDelegate)?
    open var printInfo: UIPrintInfo?
    open var printPageRenderer: UIPrintPageRenderer?
    open var printFormatter: UIPrintFormatter?
    /// A PDF or image as `Data`, a `UIImage`, or a file URL of one.
    open var printingItem: Any?
    open var printingItems: [Any]?
    /// Kept for the API; Android's print dialog always offers these.
    open var showsNumberOfCopies = true
    open var showsPageRange = true
    open var showsPaperOrientation = true
    open var showsPaperSelectionForLoadedPapers = false

    /// The paper of the last job (or the one being printed).
    open var printPaper: UIPrintPaper? { _paper }

    /// Shows Android's print dialog for the content. The completion gets true when the job was queued (or saved
    /// as PDF), false with no error when the user cancelled.
    @discardableResult
    open func present(animated: Bool, completionHandler completion: CompletionHandler? = nil) -> Bool {
        _present(completion)
    }

    @discardableResult
    open func present(from item: UIBarButtonItem, animated: Bool, completionHandler completion: CompletionHandler? = nil) -> Bool {
        _present(completion)
    }

    @discardableResult
    open func present(from rect: CGRect, in view: UIView, animated: Bool, completionHandler completion: CompletionHandler? = nil) -> Bool {
        _present(completion)
    }

    /// Printing straight to a printer without the dialog isn't possible on Android: the completion gets
    /// `UIPrintError.notAvailable` and this returns false.
    @discardableResult
    open func print(to printer: UIPrinter, completionHandler completion: CompletionHandler? = nil) -> Bool {
        completion?(self, false, UIPrintError(.notAvailable))
        return false
    }

    /// The print dialog belongs to Android's print spooler and goes away on its own.
    open func dismiss(animated: Bool) {}

    private func _present(_ completion: CompletionHandler?) -> Bool {
        guard !_active else { return false }
        guard let service = _DocumentPlatform.documents else {
            completion?(self, false, UIPrintError(.notAvailable))
            return false
        }
        let data: Data
        do {
            data = try _documentData()
        } catch {
            completion?(self, false, error)
            return false
        }
        let url = _DocumentPlatform.scratchDirectory("print").appendingPathComponent("print.pdf")
        do { try data.write(to: url) } catch {
            completion?(self, false, UIPrintError(.jobFailed))
            return false
        }
        let info = printInfo ?? UIPrintInfo.printInfo()
        _completion = completion
        delegate?.printInteractionControllerWillPresentPrinterOptions(self)
        let shown = service.printPDF(path: url.path, jobName: info.jobName) { [weak self] outcome in
            MainActor.assumeIsolated { self?._finish(outcome, file: url) }
        }
        guard shown else {
            _completion = nil
            completion?(self, false, UIPrintError(.notAvailable))
            return false
        }
        _active = true
        delegate?.printInteractionControllerDidPresentPrinterOptions(self)
        return true
    }

    private func _finish(_ outcome: PrintOutcome, file: URL) {
        _active = false
        try? FileManager.default.removeItem(at: file.deletingLastPathComponent())
        delegate?.printInteractionControllerWillDismissPrinterOptions(self)
        delegate?.printInteractionControllerDidDismissPrinterOptions(self)
        let completion = _completion
        _completion = nil
        switch outcome {
        case .completed:
            delegate?.printInteractionControllerWillStartJob(self)
            delegate?.printInteractionControllerDidFinishJob(self)
            completion?(self, true, nil)
        case .cancelled:
            completion?(self, false, nil)
        case .failed:
            completion?(self, false, UIPrintError(.jobFailed))
        }
    }

    /// The paper: the delegate's choice from UIKit's papers, else the best for the content, else the default.
    func _choosePaper(contentSize: CGSize?) -> UIPrintPaper {
        let papers = UIPrintPaper.standard
        if let delegate, let paper = _OptionalRequirement.probe({ delegate.printInteractionController(self, choosePaper: papers) }) {
            return paper
        }
        if let size = contentSize { return UIPrintPaper.bestPaper(forPageSize: size, withPapersFrom: papers) }
        return .default
    }

    /// The content as one PDF: the page renderer's or formatter's pages, or the printing items (a PDF prints as
    /// it is; images print one to a page, scaled to fit).
    func _documentData() throws -> Data {
        let info = printInfo ?? UIPrintInfo.printInfo()
        let landscape = info.orientation == .landscape
        let docInfo: [String: Any] = ["Title": info.jobName]
        if let renderer = printPageRenderer ?? printFormatter.map({ f -> UIPrintPageRenderer in
            let r = UIPrintPageRenderer()
            f.removeFromPrintPageRenderer()
            r.addPrintFormatter(f, startingAtPageAt: 0)
            return r
        }) {
            let paper = _choosePaper(contentSize: nil)
            _paper = paper
            guard let data = renderer._pdfData(paper: paper, landscape: landscape, info: docInfo) else { throw UIPrintError(.noContent) }
            return data
        }
        let items = printingItems ?? printingItem.map { [$0] } ?? []
        guard !items.isEmpty else { throw UIPrintError(.noContent) }
        var images: [UIImage] = []
        for item in items {
            var value: Any = item
            if let url = item as? URL {
                guard url.isFileURL, let data = try? Data(contentsOf: url) else { throw UIPrintError(.noContent) }
                value = data
            }
            if let data = value as? Data {
                if Self._isPDF(data) {
                    // A PDF can't be combined with other items (no PDF merging here): it prints alone.
                    if items.count > 1 { _DocumentPlatform.log("printing only the first PDF of several printing items") }
                    _paper = .default
                    return data
                }
                guard let image = UIImage(data: data) else { throw UIPrintError(.unknownImageFormat) }
                images.append(image)
            } else if let image = value as? UIImage {
                images.append(image)
            } else {
                throw UIPrintError(.unknownImageFormat)
            }
        }
        let paper = _choosePaper(contentSize: images.first?.size)
        _paper = paper
        var size = paper.paperSize, area = paper.printableRect
        let wide = info.outputType == .photo || info.outputType == .photoGrayscale
            ? (images.first.map { $0.size.width > $0.size.height } ?? false) : landscape
        if wide {
            size = CGSize(width: size.height, height: size.width)
            area = CGRect(x: area.minY, y: area.minX, width: area.height, height: area.width)
        }
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = docInfo
        return UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: size), format: format).pdfData { ctx in
            for image in images {
                ctx.beginPage()
                let s = image.size
                guard s.width > 0, s.height > 0 else { continue }
                let scale = min(area.width / s.width, area.height / s.height, 1)
                let w = s.width * scale, h = s.height * scale
                image.draw(in: CGRect(x: area.midX - w / 2, y: area.midY - h / 2, width: w, height: h))
            }
        }
    }

    // MARK: @generated stubs begin UIPrintInteractionController
    // MARK: @generated stubs end
}

// MARK: - Printers

/// A printer at a URL. Android's print services find and talk to printers themselves, inside the print
/// dialog, so an app can't reach one: `contactPrinter` reports false and the details stay unknown.
@preconcurrency @MainActor open class UIPrinter: NSObject {
    private let _url: URL

    public init(url: URL) {
        _url = url
        super.init()
    }

    public override init() {
        _url = URL(string: "ipp://localhost/")!
        super.init()
    }

    open var url: URL { _url }
    open var displayName: String { _url.host ?? _url.absoluteString }
    open var displayLocation: String? { nil }
    open var makeAndModel: String? { nil }
    open var supportedJobTypes: UIPrinter.JobTypes { .unknown }
    open var supportsColor: Bool { false }
    open var supportsDuplex: Bool { false }

    /// Always false: the app can't reach printers on Android.
    open func contactPrinter(_ completionHandler: ((Bool) -> Void)? = nil) {
        guard let completionHandler else { return }
        DispatchQueue.main.async { completionHandler(false) }
    }

    // MARK: @generated stubs begin UIPrinter
    // MARK: @generated stubs end
}

/// A printer a print service extension offers. Kept as data; Android doesn't run print service extensions.
@preconcurrency @MainActor open class UIPrinterDestination: NSObject {
    open var url: URL
    open var displayName: String?
    open var txtRecord: Data?

    public init(url: URL) {
        self.url = url
        super.init()
    }

    public override init() {
        url = URL(string: "ipp://localhost/")!
        super.init()
    }

    public required init?(coder: NSCoder) {
        guard let s = coder.decodeObject(forKey: "url") as? String, let u = URL(string: s) else { return nil }
        url = u
        displayName = coder.decodeObject(forKey: "displayName") as? String
        txtRecord = coder.decodeObject(forKey: "txtRecord") as? Data
        super.init()
    }

    // MARK: @generated stubs begin UIPrinterDestination
    // MARK: @generated stubs end
}

/// The printer picker. Android chooses printers inside its print dialog and apps can't list them, so
/// presenting it finds no printers: the completion gets false (nothing picked) and no error, as when the user
/// cancels the picker on iOS.
@preconcurrency @MainActor open class UIPrinterPickerController: NSObject {
    private var _selected: UIPrinter?

    public init(initiallySelectedPrinter printer: UIPrinter?) {
        _selected = printer
        super.init()
    }

    public override init() { super.init() }

    open weak var delegate: (any UIPrinterPickerControllerDelegate)?
    open var selectedPrinter: UIPrinter? { _selected }

    @discardableResult
    open func present(animated: Bool, completionHandler completion: CompletionHandler? = nil) -> Bool { _present(completion) }

    @discardableResult
    open func present(from item: UIBarButtonItem, animated: Bool, completionHandler completion: CompletionHandler? = nil) -> Bool {
        _present(completion)
    }

    @discardableResult
    open func present(from rect: CGRect, in view: UIView, animated: Bool, completionHandler completion: CompletionHandler? = nil) -> Bool {
        _present(completion)
    }

    open func dismiss(animated: Bool) {}

    private func _present(_ completion: CompletionHandler?) -> Bool {
        _DocumentPlatform.log("UIPrinterPickerController: Android's print dialog picks printers; no printers to show")
        DispatchQueue.main.async { [self] in
            MainActor.assumeIsolated { completion?(self, false, nil) }
        }
        return false
    }

    // MARK: @generated stubs begin UIPrinterPickerController
    // MARK: @generated stubs end
}

/// A print service extension. Android has its own print services (`android.printservice`) and never asks the
/// app's, so this offers no destinations.
@preconcurrency @MainActor open class UIPrintServiceExtension: NSObject {
    @discardableResult
    open func printerDestinations(for printInfo: UIPrintInfo) -> [UIPrinterDestination] { [] }

    // MARK: @generated stubs begin UIPrintServiceExtension
    // MARK: @generated stubs end
}

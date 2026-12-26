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

// The document picker over Android's Storage Access Framework, and the deprecated menu and picker extension
// around it.

public let UIDocumentBrowserErrorDomain: String = "com.apple.DocumentManager"

public struct UIDocumentBrowserError: Error, Hashable, Sendable, CustomNSError {
    public let code: Code
    public init(_ code: Code) { self.code = code }
    public static var errorDomain: String { UIDocumentBrowserErrorDomain }
    public var errorCode: Int { code.rawValue }
    public static var generic: Code { .generic }
    public static var noLocationAvailable: Code { .noLocationAvailable }

    public enum Code: Int, Sendable {
        case generic = 1
        case noLocationAvailable = 2
    }
}

/// A view controller that stands for a system activity (a picker, the camera) while it's up: transparent,
/// over the presenter, it starts the activity when it appears and dismisses itself when the activity ends.
@MainActor final class _SystemActivityHost {
    private(set) var started = false
    private var finished = false

    static func configure(_ controller: UIViewController) {
        controller.modalPresentationStyle = .overFullScreen
        controller.modalTransitionStyle = .crossDissolve
    }

    static func makeView() -> UIView {
        let v = UIView(frame: UIScreen.main.bounds)
        v.backgroundColor = UIColor.black.withAlphaComponent(0.2)
        return v
    }

    /// Starts once; when `start` can't (no platform support), `unavailable` runs after dismissal.
    func appear(_ controller: UIViewController, start: () -> Bool, unavailable: @escaping () -> Void) {
        guard !started else { return }
        started = true
        finished = false
        if !start() { finish(controller, unavailable) }
    }

    /// Dismisses the controller (if presented), then runs `body`.
    func finish(_ controller: UIViewController, _ body: @escaping () -> Void) {
        guard !finished else { return }
        finished = true
        started = false
        if controller.presentingViewController != nil {
            controller.dismiss(animated: false) { body() }
        } else {
            body()
        }
    }
}

/// Picks documents with Android's document picker (`ACTION_OPEN_DOCUMENT`, or `ACTION_OPEN_DOCUMENT_TREE` for
/// folders), or exports files where the user picks (`ACTION_CREATE_DOCUMENT`). Present it; it runs the system
/// picker and dismisses itself. Android doesn't hand out file paths, so opened documents (copy or not) arrive
/// as copies in the temporary directory; exported files are reported by their `content://` URLs. Without
/// AndroidKit's Java helpers the picker reports a cancel.
@preconcurrency @MainActor open class UIDocumentPickerViewController: UIViewController {
    private var _mode: UIDocumentPickerMode = .import
    private var _contentTypes: [UTType] = [.item]
    private var _exportURLs: [URL] = []
    private var _asCopy = true
    private let _host = _SystemActivityHost()

    open weak var delegate: (any UIDocumentPickerDelegate)?
    open var allowsMultipleSelection = false
    /// Kept for the API; Android's picker shows names as the provider gives them.
    open var shouldShowFileExtensions = false
    /// A `content://` URL of a folder for the picker to start in (`EXTRA_INITIAL_URI`).
    open var directoryURL: URL?
    open var documentPickerMode: UIDocumentPickerMode { _mode }

    public init(forOpeningContentTypes contentTypes: [UTType], asCopy: Bool) {
        _contentTypes = contentTypes
        _asCopy = asCopy
        _mode = asCopy ? .import : .open
        super.init(nibName: nil, bundle: nil)
        _SystemActivityHost.configure(self)
    }

    public convenience init(forOpeningContentTypes contentTypes: [UTType]) {
        self.init(forOpeningContentTypes: contentTypes, asCopy: false)
    }

    public init(forExporting urls: [URL], asCopy: Bool) {
        _exportURLs = urls
        _asCopy = asCopy
        _mode = asCopy ? .exportToService : .moveToService
        super.init(nibName: nil, bundle: nil)
        _SystemActivityHost.configure(self)
    }

    public convenience init(forExporting urls: [URL]) {
        self.init(forExporting: urls, asCopy: false)
    }

    public init(documentTypes allowedUTIs: [String], in mode: UIDocumentPickerMode) {
        _contentTypes = allowedUTIs.map { UTType($0) ?? UTType(importedAs: $0) }
        _mode = mode == .import ? .import : .open
        _asCopy = mode == .import
        super.init(nibName: nil, bundle: nil)
        _SystemActivityHost.configure(self)
    }

    public init(url: URL, in mode: UIDocumentPickerMode) {
        _exportURLs = [url]
        _mode = mode == .moveToService ? .moveToService : .exportToService
        _asCopy = _mode == .exportToService
        super.init(nibName: nil, bundle: nil)
        _SystemActivityHost.configure(self)
    }

    public init(urls: [URL], in mode: UIDocumentPickerMode) {
        _exportURLs = urls
        _mode = mode == .moveToService ? .moveToService : .exportToService
        _asCopy = _mode == .exportToService
        super.init(nibName: nil, bundle: nil)
        _SystemActivityHost.configure(self)
    }

    public override init(nibName nibNameOrNil: String?, bundle nibBundleOrNil: Bundle?) {
        super.init(nibName: nibNameOrNil, bundle: nibBundleOrNil)
        _SystemActivityHost.configure(self)
    }

    public required init?(coder: NSCoder) { super.init(coder: coder) }

    open override func loadView() { view = _SystemActivityHost.makeView() }

    open override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        _host.appear(self, start: _start) { [weak self] in
            guard let self else { return }
            _DocumentPlatform.log("no document picker on this platform")
            self.delegate?.documentPickerWasCancelled(self)
        }
    }

    private var _isExport: Bool { _mode == .exportToService || _mode == .moveToService }

    private func _start() -> Bool {
        guard let service = _DocumentPlatform.documents else { return false }
        let done: (PickerResult) -> Void = { [weak self] result in MainActor.assumeIsolated { self?._finish(result) } }
        if _isExport {
            let files = _exportURLs.filter(\.isFileURL)
            guard !files.isEmpty else { return false }
            return service.exportDocuments(paths: files.map(\.path), mimeTypes: files.map { _DocumentPlatform.mimeType(forPath: $0.path) },
                                           completion: done)
        }
        let folders = _contentTypes.contains { $0 == .folder || $0 == .directory }
        let directory = _DocumentPlatform.scratchDirectory(_asCopy ? "Inbox" : "Open")
        return service.openDocuments(mimeTypes: _DocumentPlatform.mimeTypes(_contentTypes.filter { $0 != .folder && $0 != .directory }),
                                     allowsMultiple: allowsMultipleSelection, folders: folders,
                                     initialDirectoryURI: directoryURL.flatMap { $0.isFileURL ? nil : $0.absoluteString },
                                     copyTo: directory.path, completion: done)
    }

    func _finish(_ result: PickerResult) {
        _host.finish(self) { [weak self] in
            guard let self else { return }
            switch result {
            case .picked(let files) where !files.isEmpty:
                let urls: [URL]
                if self._isExport {
                    urls = files.map { f in f.sourceURI.flatMap(URL.init(string:)) ?? URL(fileURLWithPath: f.path) }
                    if !self._asCopy {
                        for url in self._exportURLs where url.isFileURL { try? FileManager.default.removeItem(at: url) }
                    }
                } else {
                    urls = files.map { URL(fileURLWithPath: $0.path, isDirectory: $0.isDirectory) }
                }
                // The deprecated single-URL method only for a delegate without the new one, as on iOS.
                guard let delegate = self.delegate else { return }
                if _OptionalRequirement.probe({ delegate.documentPicker(self, didPickDocumentsAt: urls) }) == nil, let first = urls.first {
                    delegate.documentPicker(self, didPickDocumentAt: first)
                }
            case .failed(let message):
                _DocumentPlatform.log("document picker failed: \(message)")
                self.delegate?.documentPickerWasCancelled(self)
            default:
                self.delegate?.documentPickerWasCancelled(self)
            }
        }
    }

    // MARK: @generated stubs begin UIDocumentPickerViewController
    // MARK: @generated stubs end
}

/// The deprecated document menu: an action sheet with "Browse" (a document picker for the same types or URL,
/// handed to the delegate to present, as iOS's menu does with its providers) and the options added with
/// `addOption(withTitle:image:order:handler:)`.
@preconcurrency @MainActor open class UIDocumentMenuViewController: UIViewController {
    private var _types: [String] = []
    private var _url: URL?
    private var _mode: UIDocumentPickerMode = .import
    private var _options: [(title: String, order: UIDocumentMenuOrder, handler: () -> Void)] = []
    private var _shown = false

    open weak var delegate: (any UIDocumentMenuDelegate)?

    public init(documentTypes allowedUTIs: [String], in mode: UIDocumentPickerMode) {
        _types = allowedUTIs
        _mode = mode
        super.init(nibName: nil, bundle: nil)
        _SystemActivityHost.configure(self)
    }

    public init(url: URL, in mode: UIDocumentPickerMode) {
        _url = url
        _mode = mode
        super.init(nibName: nil, bundle: nil)
        _SystemActivityHost.configure(self)
    }

    public override init(nibName nibNameOrNil: String?, bundle nibBundleOrNil: Bundle?) {
        super.init(nibName: nibNameOrNil, bundle: nibBundleOrNil)
        _SystemActivityHost.configure(self)
    }

    public required init?(coder: NSCoder) { super.init(coder: coder) }

    open func addOption(withTitle title: String, image: UIImage?, order: UIDocumentMenuOrder, handler: @escaping () -> Void) {
        _options.append((title, order, handler))
    }

    open override func loadView() { view = _SystemActivityHost.makeView() }

    /// The picker the menu's "Browse" item hands the delegate.
    func _makePicker() -> UIDocumentPickerViewController {
        if let url = _url { return UIDocumentPickerViewController(url: url, in: _mode) }
        return UIDocumentPickerViewController(documentTypes: _types, in: _mode)
    }

    open override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !_shown else { return }
        _shown = true
        let sheet = UIAlertController(title: nil, message: nil, preferredStyle: .actionSheet)
        func close(_ then: @escaping () -> Void) {
            dismiss(animated: false) { then() }
        }
        for option in _options where option.order == .first {
            sheet.addAction(UIAlertAction(title: option.title, style: .default) { _ in close(option.handler) })
        }
        sheet.addAction(UIAlertAction(title: "Browse", style: .default) { [weak self] _ in
            close { [weak self] in
                guard let self else { return }
                self.delegate?.documentMenu(self, didPickDocumentPicker: self._makePicker())
            }
        })
        for option in _options where option.order == .last {
            sheet.addAction(UIAlertAction(title: option.title, style: .default) { _ in close(option.handler) })
        }
        sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel) { [weak self] _ in
            close { [weak self] in
                guard let self else { return }
                self.delegate?.documentMenuWasCancelled(self)
            }
        })
        present(sheet, animated: true)
    }

    // MARK: @generated stubs begin UIDocumentMenuViewController
    // MARK: @generated stubs end
}

/// A document picker extension's view controller. Android never shows an app's picker extension (its
/// documents providers are `DocumentsProvider` services), so this is only ever used directly: it's in import
/// mode with no original or storage URL, and granting access just dismisses it.
@preconcurrency @MainActor open class UIDocumentPickerExtensionViewController: UIViewController {
    open var documentPickerMode: UIDocumentPickerMode { .import }
    open var originalURL: URL? { nil }
    open var validTypes: [String]? { nil }
    open var providerIdentifier: String { Bundle.main.bundleIdentifier ?? "" }
    open var documentStorageURL: URL? { nil }

    open func prepareForPresentation(in mode: UIDocumentPickerMode) {}

    open func dismissGrantingAccess(to url: URL?) {
        if presentingViewController != nil { dismiss(animated: true) }
    }

    // MARK: @generated stubs begin UIDocumentPickerExtensionViewController
    // MARK: @generated stubs end
}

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

// The document browser: the app's Documents folder as a list, with Android's document picker ("Browse") for
// documents elsewhere, which it imports into Documents.

/// Browses the app's Documents folder (newest first, filtered by the allowed content types), creates documents
/// through the delegate's creation handler, and imports documents from other providers with Android's document
/// picker. A long press on a document offers the custom actions, Rename, Share and Delete. Picked documents go
/// to `documentBrowser(_:didPickDocumentsAt:)`.
@preconcurrency @MainActor open class UIDocumentBrowserViewController: UIViewController {
    private let _types: [UTType]?
    private var _creationIntent: UIDocument.CreationIntent?
    lazy var _list = _DocumentBrowserList(browser: self)
    private lazy var _navigation = UINavigationController(rootViewController: _list)

    open weak var delegate: (any UIDocumentBrowserViewControllerDelegate)?
    open var allowsDocumentCreation = true { didSet { _list._updateItems() } }
    open var allowsPickingMultipleItems = true
    open var shouldShowFileExtensions = false { didSet { _list.tableView.reloadData() } }
    open var customActions: [UIDocumentBrowserAction] = []
    open var additionalLeadingNavigationBarButtonItems: [UIBarButtonItem] = [] { didSet { _list._updateItems() } }
    open var additionalTrailingNavigationBarButtonItems: [UIBarButtonItem] = [] { didSet { _list._updateItems() } }
    open var localizedCreateDocumentActionTitle = "Create Document"
    /// Kept for the API: the list's rows don't draw thumbnails.
    open var defaultDocumentAspectRatio: CGFloat = 1 / 1.4142
    open var browserUserInterfaceStyle: BrowserUserInterfaceStyle = .white {
        didSet { overrideUserInterfaceStyle = browserUserInterfaceStyle == .dark ? .dark : .unspecified }
    }

    public init(forOpening contentTypes: [UTType]?) {
        _types = contentTypes
        super.init(nibName: nil, bundle: nil)
    }

    public init(forOpeningFilesWithContentTypes allowedContentTypes: [String]?) {
        _types = allowedContentTypes.map { $0.map { UTType($0) ?? UTType(importedAs: $0) } }
        super.init(nibName: nil, bundle: nil)
    }

    public override init(nibName nibNameOrNil: String?, bundle nibBundleOrNil: Bundle?) {
        _types = nil
        super.init(nibName: nibNameOrNil, bundle: nibBundleOrNil)
    }

    public required init?(coder: NSCoder) {
        _types = nil
        super.init(coder: coder)
    }

    open var allowedContentTypes: [String] { (_types ?? [.item]).map(\.identifier) }
    open var recentDocumentsContentTypes: [String] { allowedContentTypes }
    open var contentTypesForRecentDocuments: [UTType] { _types ?? [.item] }
    open var activeDocumentCreationIntent: UIDocument.CreationIntent? { _creationIntent }

    open override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        addChild(_navigation)
        _navigation.view.frame = view.bounds
        _navigation.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(_navigation.view)
        _navigation.didMove(toParent: self)
    }

    open override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        _list._reload()
    }

    /// Whether a file is one of the browser's types.
    func _accepts(_ url: URL) -> Bool {
        guard let types = _types else { return true }
        if url.hasDirectoryPath { return types.contains { $0 == .folder || $0 == .directory } }
        let type = UTType(filenameExtension: url.pathExtension) ?? .data
        return types.contains { type.conforms(to: $0) }
    }

    // MARK: Documents

    func _pick(_ urls: [URL]) {
        guard !urls.isEmpty, let delegate else { return }
        // The deprecated method only for a delegate without the new one, as on iOS.
        if _OptionalRequirement.probe({ delegate.documentBrowser(self, didPickDocumentsAt: urls) }) == nil {
            delegate.documentBrowser(self, didPickDocumentURLs: urls)
        }
    }

    /// Asks the delegate for a new document, then imports it.
    func _create(intent: UIDocument.CreationIntent = .default) {
        _creationIntent = intent
        guard let delegate else { _creationIntent = nil; return }
        delegate.documentBrowser(self, didRequestDocumentCreationWithHandler: { [weak self] url, mode in
            MainActor.assumeIsolated {
                guard let self else { return }
                self._creationIntent = nil
                guard let url, mode != .none else { return }
                do {
                    let destination = try Self._place(url, in: _DocumentPlatform.documentsDirectory, move: mode == .move)
                    self._list._reload()
                    self.delegate?.documentBrowser(self, didImportDocumentAt: url, toDestinationURL: destination)
                } catch {
                    self.delegate?.documentBrowser(self, failedToImportDocumentAt: url, error: error)
                }
            }
        })
    }

    /// Android's document picker, importing what the user picks into Documents and picking it.
    func _browse() {
        guard let service = _DocumentPlatform.documents else {
            _DocumentPlatform.log("no document picker on this platform")
            return
        }
        let scratch = _DocumentPlatform.scratchDirectory("Import")
        let started = service.openDocuments(mimeTypes: _DocumentPlatform.mimeTypes(contentTypesForRecentDocuments),
                                            allowsMultiple: allowsPickingMultipleItems, folders: false, initialDirectoryURI: nil,
                                            copyTo: scratch.path) { [weak self] result in
            MainActor.assumeIsolated {
                guard let self, case .picked(let files) = result else { return }
                var urls: [URL] = []
                for file in files {
                    let source = URL(fileURLWithPath: file.path)
                    do {
                        urls.append(try Self._place(source, in: _DocumentPlatform.documentsDirectory, move: true))
                    } catch {
                        self.delegate?.documentBrowser(self, failedToImportDocumentAt: source, error: error)
                    }
                }
                try? FileManager.default.removeItem(at: scratch)
                self._list._reload()
                self._pick(urls)
            }
        }
        if !started { _DocumentPlatform.log("couldn't show the document picker") }
    }

    /// Copies or moves a file into a folder, numbering its name if it's taken.
    static func _place(_ url: URL, in directory: URL, move: Bool) throws -> URL {
        let fm = FileManager.default
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        if url.deletingLastPathComponent().standardizedFileURL.path == directory.standardizedFileURL.path { return url }
        let destination = _unique(url.lastPathComponent, in: directory)
        if move { try fm.moveItem(at: url, to: destination) } else { try fm.copyItem(at: url, to: destination) }
        return destination
    }

    static func _unique(_ name: String, in directory: URL) -> URL {
        let fm = FileManager.default
        var candidate = directory.appendingPathComponent(name)
        let ext = (name as NSString).pathExtension, base = (name as NSString).deletingPathExtension
        var n = 2
        while fm.fileExists(atPath: candidate.path) {
            candidate = directory.appendingPathComponent(ext.isEmpty ? "\(base) \(n)" : "\(base) \(n).\(ext)")
            n += 1
        }
        return candidate
    }

    open func revealDocument(at url: URL, importIfNeeded: Bool, completion: ((URL?, (any Error)?) -> Void)? = nil) {
        let documents = _DocumentPlatform.documentsDirectory.standardizedFileURL.path
        if url.standardizedFileURL.path.hasPrefix(documents + "/") {
            _list._reload()
            completion?(url, nil)
            return
        }
        guard importIfNeeded else {
            completion?(nil, UIDocumentBrowserError(.noLocationAvailable))
            return
        }
        do {
            let placed = try Self._place(url, in: _DocumentPlatform.documentsDirectory, move: false)
            _list._reload()
            completion?(placed, nil)
        } catch {
            completion?(nil, error)
        }
    }

    open func importDocument(at documentURL: URL, nextToDocumentAt neighbourURL: URL, mode importMode: ImportMode,
                             completionHandler completion: @escaping (URL?, (any Error)?) -> Void) {
        guard importMode != .none else { completion(documentURL, nil); return }
        do {
            let placed = try Self._place(documentURL, in: neighbourURL.deletingLastPathComponent(), move: importMode == .move)
            _list._reload()
            completion(placed, nil)
        } catch {
            completion(nil, error)
        }
    }

    open func renameDocument(at documentURL: URL, proposedName: String, completionHandler: @escaping (URL?, (any Error)?) -> Void) {
        var name = proposedName.replacingOccurrences(of: "/", with: "-")
        if (name as NSString).pathExtension.isEmpty, !documentURL.pathExtension.isEmpty { name += "." + documentURL.pathExtension }
        guard name != documentURL.lastPathComponent else { completionHandler(documentURL, nil); return }
        let destination = Self._unique(name, in: documentURL.deletingLastPathComponent())
        do {
            try FileManager.default.moveItem(at: documentURL, to: destination)
            _list._reload()
            completionHandler(destination, nil)
        } catch {
            completionHandler(nil, error)
        }
    }

    @discardableResult open func transitionController(forDocumentAt documentURL: URL) -> UIDocumentBrowserTransitionController {
        UIDocumentBrowserTransitionController()
    }

    @discardableResult open func transitionController(forDocumentURL documentURL: URL) -> UIDocumentBrowserTransitionController {
        transitionController(forDocumentAt: documentURL)
    }

    func _share(_ urls: [URL]) {
        var activities: [UIActivity] = []
        if let delegate, let a = _OptionalRequirement.probe({ delegate.documentBrowser(self, applicationActivitiesForDocumentURLs: urls) }) {
            activities = a
        }
        let share = UIActivityViewController(activityItems: urls, applicationActivities: activities)
        delegate?.documentBrowser(self, willPresent: share)
        present(share, animated: true)
    }

    // MARK: @generated stubs begin UIDocumentBrowserViewController
    // MARK: @generated stubs end
}

/// The browser's list of documents.
@MainActor final class _DocumentBrowserList: UITableViewController {
    weak var browser: UIDocumentBrowserViewController?
    private(set) var urls: [URL] = []

    init(browser: UIDocumentBrowserViewController) {
        self.browser = browser
        super.init(style: .plain)
        title = "Documents"
    }

    required init?(coder: NSCoder) { super.init(coder: coder) }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "document")
        _updateItems()
        _reload()
    }

    func _updateItems() {
        guard let browser else { return }
        var trailing: [UIBarButtonItem] = []
        if browser.allowsDocumentCreation {
            let add = UIBarButtonItem(barButtonSystemItem: .add, target: nil, action: nil)
            add.primaryAction = UIAction(title: browser.localizedCreateDocumentActionTitle, image: UIImage(systemName: "plus")) { [weak browser] _ in
                browser?._create()
            }
            add.accessibilityLabel = browser.localizedCreateDocumentActionTitle
            trailing.append(add)
        }
        trailing.append(UIBarButtonItem(primaryAction: UIAction(title: "Browse") { [weak browser] _ in browser?._browse() }))
        navigationItem.rightBarButtonItems = trailing + browser.additionalTrailingNavigationBarButtonItems
        navigationItem.leftBarButtonItems = browser.additionalLeadingNavigationBarButtonItems
    }

    func _reload() {
        let fm = FileManager.default
        let folder = _DocumentPlatform.documentsDirectory
        let found = (try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey],
                                                 options: [.skipsHiddenFiles])) ?? []
        func date(_ u: URL) -> Date { (try? u.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast }
        urls = found.filter { browser?._accepts($0) ?? true }.sorted { date($0) > date($1) }
        if isViewLoaded { tableView.reloadData() }
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { urls.count }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "document", for: indexPath)
        let url = urls[indexPath.row]
        let showExtension = browser?.shouldShowFileExtensions ?? false
        cell.textLabel?.text = showExtension ? url.lastPathComponent : url.deletingPathExtension().lastPathComponent
        cell.imageView?.image = UIImage(systemName: url.hasDirectoryPath ? "folder" : "doc")
        cell.accessoryType = .none
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        browser?._pick([urls[indexPath.row]])
    }

    override func tableView(_ tableView: UITableView, contextMenuConfigurationForRowAt indexPath: IndexPath, point: CGPoint) -> UIContextMenuConfiguration? {
        guard let browser else { return nil }
        let url = urls[indexPath.row]
        let type = UTType(filenameExtension: url.pathExtension) ?? .data
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self, weak browser] _ in
            var items: [UIMenuElement] = []
            for action in browser?.customActions ?? [] where action._applies(to: type) {
                items.append(UIAction(title: action.localizedTitle, image: action.image) { _ in action._handler([url]) })
            }
            items.append(UIAction(title: "Rename", image: UIImage(systemName: "pencil")) { _ in self?._rename(url) })
            items.append(UIAction(title: "Share", image: UIImage(systemName: "square.and.arrow.up")) { _ in browser?._share([url]) })
            items.append(UIAction(title: "Delete", image: UIImage(systemName: "trash"), attributes: .destructive) { _ in
                try? FileManager.default.removeItem(at: url)
                self?._reload()
            })
            return UIMenu(children: items)
        }
    }

    private func _rename(_ url: URL) {
        let alert = UIAlertController(title: "Rename", message: nil, preferredStyle: .alert)
        alert.addTextField { $0.text = url.deletingPathExtension().lastPathComponent }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Rename", style: .default) { [weak self, weak alert] _ in
            guard let name = alert?.textFields?.first?.text, !name.isEmpty else { return }
            self?.browser?.renameDocument(at: url, proposedName: name) { _, _ in }
        })
        present(alert, animated: true)
    }
}

/// An action the document browser offers for documents of its supported types (in a document's menu; the
/// navigation bar availability shows it there too).
open class UIDocumentBrowserAction: NSObject {
    private let _identifier: String
    private let _title: String
    private let _availability: Availability
    let _handler: ([URL]) -> Void

    public init(identifier: String, localizedTitle: String, availability: Availability, handler: @escaping ([URL]) -> Void) {
        _identifier = identifier
        _title = localizedTitle
        _availability = availability
        _handler = handler
        super.init()
    }

    public override init() {
        _identifier = ""
        _title = ""
        _availability = .menu
        _handler = { _ in }
        super.init()
    }

    open var identifier: String { _identifier }
    open var localizedTitle: String { _title }
    open var availability: Availability { _availability }
    open var image: UIImage?
    /// UTIs; `public.content` by default.
    open var supportedContentTypes: [String] = ["public.content"]
    open var supportsMultipleItems = true

    func _applies(to type: UTType) -> Bool {
        supportedContentTypes.contains { id in UTType(id).map { type.conforms(to: $0) } ?? false } || supportedContentTypes.isEmpty
    }

    // MARK: @generated stubs begin UIDocumentBrowserAction
    // MARK: @generated stubs end
}

/// The transition from the browser to a document's view controller: a cross-fade (there are no thumbnails to
/// zoom from).
@preconcurrency @MainActor open class UIDocumentBrowserTransitionController: NSObject, UIViewControllerAnimatedTransitioning {
    open var loadingProgress: Progress?
    open weak var targetView: UIView?

    open func transitionDuration(using transitionContext: (any UIViewControllerContextTransitioning)?) -> TimeInterval { 0.3 }

    open func animateTransition(using transitionContext: any UIViewControllerContextTransitioning) {
        let container = transitionContext.containerView
        guard let to = transitionContext.view(forKey: .to) ?? transitionContext.viewController(forKey: .to)?.view else {
            transitionContext.completeTransition(true)
            return
        }
        if let vc = transitionContext.viewController(forKey: .to) { to.frame = transitionContext.finalFrame(for: vc) }
        container.addSubview(to)
        to.alpha = 0
        UIView.animate(withDuration: transitionDuration(using: transitionContext), animations: { to.alpha = 1 }) { _ in
            transitionContext.completeTransition(!transitionContext.transitionWasCancelled)
        }
    }

    // MARK: @generated stubs begin UIDocumentBrowserTransitionController
    // MARK: @generated stubs end
}

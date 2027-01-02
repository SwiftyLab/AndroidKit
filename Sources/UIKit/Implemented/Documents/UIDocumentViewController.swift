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

/// Notification observers, removed with their owner.
private final class _ObserverTokens {
    var tokens: [any NSObjectProtocol] = []
    deinit { for token in tokens { NotificationCenter.default.removeObserver(token) } }
}

/// A view controller for one document (iOS 17): it opens the document when it appears, then calls
/// `documentDidOpen()`; its navigation item gets the document's name, properties and a rename handler. With
/// no document while it's the window's root, it shows the launch options' document browser, and opens what the
/// user picks there as a `UIDocument` (set the browser's delegate to open your own document class).
@preconcurrency @MainActor open class UIDocumentViewController: UIViewController {
    private var _document: UIDocument?
    /// The document `documentDidOpen()` was last called for: it's called once per document, not each time the
    /// view appears.
    private weak var _announced: UIDocument?
    private var _launchShown = false
    private lazy var _launchDelegate = _DocumentLaunchDelegate(owner: self)

    public init(document: UIDocument?) {
        super.init(nibName: nil, bundle: nil)
        self.document = document
    }

    public override init(nibName nibNameOrNil: String?, bundle nibBundleOrNil: Bundle?) {
        super.init(nibName: nibNameOrNil, bundle: nibBundleOrNil)
    }

    public required init?(coder: NSCoder) { super.init(coder: coder) }

    open var document: UIDocument? {
        get { _document }
        set {
            guard newValue !== _document else { return }
            _document = newValue
            _updateUndoItems()
            _configureNavigationItem()
            if isViewLoaded, view.window != nil, newValue != nil { _openAndAnnounce() }
        }
    }

    open lazy var launchOptions = LaunchOptions()

    /// Undo and redo for the document's undo manager, enabled while it has something to undo or redo.
    open private(set) lazy var undoRedoItemGroup: UIBarButtonItemGroup = {
        let undo = UIBarButtonItem(image: UIImage(systemName: "arrow.uturn.backward"), primaryAction: UIAction { [weak self] _ in
            if let manager = self?.document?.undoManager, manager.canUndo { manager.undo() }
            self?._updateUndoItems()
        }, menu: nil)
        let redo = UIBarButtonItem(image: UIImage(systemName: "arrow.uturn.forward"), primaryAction: UIAction { [weak self] _ in
            if let manager = self?.document?.undoManager, manager.canRedo { manager.redo() }
            self?._updateUndoItems()
        }, menu: nil)
        undo.accessibilityLabel = "Undo"
        redo.accessibilityLabel = "Redo"
        _undoItems = (undo, redo)
        _updateUndoItems()
        // UndoManager may be used on any thread; the items follow on the main queue.
        for name in [Notification.Name.NSUndoManagerDidCloseUndoGroup, .NSUndoManagerDidUndoChange, .NSUndoManagerDidRedoChange] {
            _undoObservers.tokens.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { [weak self] _ in
                DispatchQueue.main.async { MainActor.assumeIsolated { self?._updateUndoItems() } }
            })
        }
        return UIBarButtonItemGroup(barButtonItems: [undo, redo], representativeItem: nil)
    }()
    private var _undoItems: (undo: UIBarButtonItem, redo: UIBarButtonItem)?
    private let _undoObservers = _ObserverTokens()

    private func _updateUndoItems() {
        guard let items = _undoItems else { return }
        let manager = document?.undoManager
        items.undo.isEnabled = manager?.canUndo ?? false
        items.redo.isEnabled = manager?.canRedo ?? false
    }

    open func documentDidOpen() {}
    open func navigationItemDidUpdate() {}

    /// Opens the document if it's closed; the handler gets whether it's open.
    open func openDocument(completionHandler: @escaping (Bool) -> Void) {
        guard let document else { completionHandler(false); return }
        guard document.documentState.contains(.closed) else { completionHandler(true); return }
        document.open { ok in
            DispatchQueue.main.async { MainActor.assumeIsolated { completionHandler(ok) } }
        }
    }

    open override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        _configureNavigationItem()
    }

    open override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if document != nil {
            _openAndAnnounce()
        } else if !_launchShown, _isRoot {
            _launchShown = true
            let browser = launchOptions.browserViewController
            if browser.delegate == nil { browser.delegate = _launchDelegate }
            browser.modalPresentationStyle = .fullScreen
            present(browser, animated: false)
        }
    }

    /// Opens the document if needed, then calls `documentDidOpen()` if it hasn't been for this document.
    private func _openAndAnnounce() {
        guard let document, _announced !== document else { return }
        openDocument { [weak self] ok in
            guard let self, ok, self.document === document, self._announced !== document else { return }
            self._announced = document
            self.documentDidOpen()
        }
    }

    private var _isRoot: Bool {
        let root = view.window?.rootViewController
        return root === self || (root as? UINavigationController)?.viewControllers.first === self
    }

    func _openPicked(_ url: URL) {
        let shown = presentedViewController
        let open = { [weak self] in
            guard let self else { return }
            self.document = UIDocument(fileURL: url)
        }
        if shown != nil { dismiss(animated: true, completion: open) } else { open() }
    }

    private func _configureNavigationItem() {
        let item = navigationItem
        if let document {
            item.title = document.localizedName
            item.documentProperties = UIDocumentProperties(url: document.fileURL)
            item.style = .editor
        }
        navigationItemDidUpdate()
    }

    // MARK: @generated stubs begin UIDocumentViewController
    // MARK: @generated stubs end
}

extension UIDocumentViewController {
    /// What a document view controller shows when it has no document: a title, actions and the browser.
    @preconcurrency @MainActor open class LaunchOptions: NSObject {
        open var title: String = (MainBundle.infoValue("CFBundleName") as? String) ?? ProcessInfo.processInfo.processName
        open var subtitle: String?
        open var primaryAction: UIAction?
        open var secondaryAction: UIAction?
        open var backgroundAccessoryView: UIView?
        open var foregroundAccessoryView: UIView?
        open var documentTargetView: UIView?
        open lazy var browserViewController = UIDocumentBrowserViewController(forOpening: nil)
        @preconcurrency @MainActor public var background: UIBackgroundConfiguration = .clear()

        /// An action that asks the browser's delegate for a new document with the intent.
        @discardableResult
        open class func createDocumentAction(withIntent intent: UIDocument.CreationIntent) -> UIAction {
            UIAction(title: "Create Document", image: UIImage(systemName: "plus")) { action in
                // The browser the action belongs to: the presented one.
                let browser = (_DocumentPlatform.presenter as? UIDocumentBrowserViewController)
                    ?? (_DocumentPlatform.presenter?.presentingViewController as? UIDocumentBrowserViewController)
                browser?._create(intent: intent)
            }
        }

        // MARK: @generated stubs begin UIDocumentViewController.LaunchOptions
        // MARK: @generated stubs end
    }
}

/// Opens what the launch browser picks or creates, when the app gave the browser no delegate.
final class _DocumentLaunchDelegate: NSObject, UIDocumentBrowserViewControllerDelegate {
    weak var owner: UIDocumentViewController?
    init(owner: UIDocumentViewController) { self.owner = owner }

    func documentBrowser(_ controller: UIDocumentBrowserViewController, didPickDocumentsAt documentURLs: [URL]) {
        guard let url = documentURLs.first else { return }
        MainActor.assumeIsolated { owner?._openPicked(url) }
    }

    func documentBrowser(_ controller: UIDocumentBrowserViewController, didImportDocumentAt sourceURL: URL, toDestinationURL destinationURL: URL) {
        MainActor.assumeIsolated { owner?._openPicked(destinationURL) }
    }
}

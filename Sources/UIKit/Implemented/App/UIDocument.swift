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

/// A document backed by one file: `open` reads it (`read(from:)`, then `load(fromContents:ofType:)` on the main
/// queue with its `Data`), `save` writes `contents(forType:)` (Data or String) atomically on a background
/// queue, `close` saves unsaved changes. Changes recorded with `updateChangeCount(_:)` are saved by autosave
/// 15 seconds later, and when the app goes to the background. There's no file coordination, iCloud or
/// conflict handling, and file packages (FileWrapper contents) aren't supported.
nonisolated open class UIDocument: NSObject, UIUserActivityRestoring, @unchecked Sendable {
    private let _lock = NSLock()
    private var _fileURL: URL
    private var _state: UIDocument.State = .closed
    private var _changeCount = 0
    private var _savedChangeCount = 0
    private var _modificationDate: Date?
    private var _autosaveItem: DispatchWorkItem?
    private var _backgroundObserver: NSObjectProtocol?
    private var _undoManager: UndoManager?
    private static let _queue = DispatchQueue(label: "UIDocument.fileAccess")
    static let _autosaveDelay: TimeInterval = 15

    public init(fileURL url: URL) {
        _fileURL = url
        super.init()
    }

    public override init() {
        _fileURL = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("Untitled")
        super.init()
    }

    deinit {
        if let observer = _backgroundObserver { NotificationCenter.default.removeObserver(observer) }
        _autosaveItem?.cancel()
    }

    // MARK: Attributes

    open var fileURL: URL { _lock.withLock { _fileURL } }
    open var localizedName: String { fileURL.deletingPathExtension().lastPathComponent }
    /// The file's extension, as the document's type (a UTI on iOS).
    open var fileType: String? { fileURL.pathExtension.isEmpty ? nil : fileURL.pathExtension }
    open var savingFileType: String? { fileType }
    open var fileModificationDate: Date? {
        get { _lock.withLock { _modificationDate } }
        set { _lock.withLock { _modificationDate = newValue } }
    }
    open var documentState: UIDocument.State { _lock.withLock { _state } }
    open var progress: Progress? { nil }
    open var hasUnsavedChanges: Bool { _lock.withLock { _changeCount != _savedChangeCount } }
    open var userActivity: NSUserActivity?
    open var undoManager: UndoManager! {
        get { _lock.withLock { if _undoManager == nil { _undoManager = UndoManager() }; return _undoManager } }
        set { _lock.withLock { _undoManager = newValue } }
    }

    @discardableResult open func fileNameExtension(forType typeName: String?, saveOperation: UIDocument.SaveOperation) -> String {
        typeName ?? fileURL.pathExtension
    }

    // MARK: Opening and closing

    open func open(completionHandler: (@Sendable (Bool) -> Void)? = nil) {
        let url = fileURL
        performAsynchronousFileAccess {
            var success = true
            do {
                try self.read(from: url)
            } catch {
                success = false
                DispatchQueue.main.async { self.handleError(error, userInteractionPermitted: true) }
            }
            let succeeded = success
            DispatchQueue.main.async {
                if succeeded {
                    self._setState(.normal)
                    self._observeBackground()
                }
                completionHandler?(succeeded)
            }
        }
    }

    /// Reads the file and hands its data to `load(fromContents:ofType:)` on the main queue.
    open func read(from url: URL) throws {
        let data = try Data(contentsOf: url)
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        let type = fileType
        var loadError: (any Error)?
        let load = { do { try self.load(fromContents: data, ofType: type) } catch { loadError = error } }
        // Called on the main thread (an app reading directly), there's no queue to hop to.
        if Thread.isMainThread { load() } else { DispatchQueue.main.sync(execute: load) }
        if let loadError { throw loadError }
        fileModificationDate = attributes?[.modificationDate] as? Date
    }

    /// Subclasses load their model from `contents` (Data).
    open func load(fromContents contents: Any, ofType typeName: String?) throws {}

    open func close(completionHandler: (@Sendable (Bool) -> Void)? = nil) {
        let finish: @Sendable (Bool) -> Void = { success in
            self._lock.withLock { self._autosaveItem?.cancel(); self._autosaveItem = nil }
            self._setState(.closed)
            if let observer = self._backgroundObserver {
                NotificationCenter.default.removeObserver(observer)
                self._backgroundObserver = nil
            }
            completionHandler?(success)
        }
        if hasUnsavedChanges {
            save(to: fileURL, for: .forOverwriting, completionHandler: finish)
        } else {
            DispatchQueue.main.async { finish(true) }
        }
    }

    open func revert(toContentsOf url: URL, completionHandler: (@Sendable (Bool) -> Void)? = nil) {
        _lock.withLock { _fileURL = url }
        performAsynchronousFileAccess {
            var success = true
            do { try self.read(from: url) } catch { success = false }
            let succeeded = success
            DispatchQueue.main.async {
                if succeeded { self._lock.withLock { self._savedChangeCount = self._changeCount } }
                completionHandler?(succeeded)
            }
        }
    }

    // MARK: Saving

    /// Subclasses return the document's contents: Data, or a String (saved as UTF-8).
    @discardableResult open func contents(forType typeName: String) throws -> Any { Data() }

    open func save(to url: URL, for saveOperation: UIDocument.SaveOperation, completionHandler: (@Sendable (Bool) -> Void)? = nil) {
        let token = changeCountToken(for: saveOperation)
        let contents: Any
        do {
            contents = try self.contents(forType: savingFileType ?? "")
        } catch {
            handleError(error, userInteractionPermitted: true)
            DispatchQueue.main.async { completionHandler?(false) }
            return
        }
        nonisolated(unsafe) let saved = contents
        performAsynchronousFileAccess {
            var success = true
            do {
                let attributes = try self.fileAttributesToWrite(to: url, for: saveOperation)
                try self.writeContents(saved, andAttributes: attributes, safelyTo: url, for: saveOperation)
            } catch {
                success = false
                DispatchQueue.main.async { self.handleError(error, userInteractionPermitted: true) }
            }
            let succeeded = success
            DispatchQueue.main.async {
                if succeeded {
                    self._lock.withLock { self._fileURL = url }
                    self.updateChangeCount(withToken: token, for: saveOperation)
                    var state = self.documentState
                    state.remove(.savingError)
                    // A document saved for the first time is open from then on, as on iOS.
                    if saveOperation == .forCreating { state.remove(.closed) }
                    self._setState(state)
                    if !state.contains(.closed) { self._observeBackground() }
                } else {
                    self._setState(self.documentState.union(.savingError))
                }
                completionHandler?(succeeded)
            }
        }
    }

    @discardableResult open func fileAttributesToWrite(to url: URL, for saveOperation: UIDocument.SaveOperation) throws -> [AnyHashable: Any] {
        [:]
    }

    open func writeContents(_ contents: Any, andAttributes additionalFileAttributes: [AnyHashable: Any]? = nil, safelyTo url: URL, for saveOperation: UIDocument.SaveOperation) throws {
        try writeContents(contents, to: url, for: saveOperation, originalContentsURL: FileManager.default.fileExists(atPath: url.path) ? url : nil)
        fileModificationDate = Date()
    }

    open func writeContents(_ contents: Any, to url: URL, for saveOperation: UIDocument.SaveOperation, originalContentsURL: URL?) throws {
        let data: Data
        switch contents {
        case let d as Data: data = d
        case let s as String: data = Data(s.utf8)
        default:
            throw CocoaError(.fileWriteUnknown, userInfo: [NSLocalizedDescriptionKey: "UIDocument contents must be Data or String on Android"])
        }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
    }

    open func autosave(completionHandler: (@Sendable (Bool) -> Void)? = nil) {
        guard hasUnsavedChanges, !documentState.contains(.closed) else {
            DispatchQueue.main.async { completionHandler?(false) }
            return
        }
        save(to: fileURL, for: .forOverwriting, completionHandler: completionHandler)
    }

    /// Runs `block` on the document's serial file-access queue.
    open func performAsynchronousFileAccess(_ block: @escaping () -> Void) {
        nonisolated(unsafe) let work = block
        Self._queue.async { work() }
    }

    // MARK: Changes

    open func updateChangeCount(_ change: UIDocument.ChangeKind) {
        _lock.withLock {
            switch change {
            case .done, .redone: _changeCount += 1
            case .undone: _changeCount -= 1
            case .cleared: _savedChangeCount = _changeCount
            }
        }
        if change != .cleared { _scheduleAutosave() }
    }

    @discardableResult open func changeCountToken(for saveOperation: UIDocument.SaveOperation) -> Any {
        _lock.withLock { _changeCount }
    }

    open func updateChangeCount(withToken changeCountToken: Any, for saveOperation: UIDocument.SaveOperation) {
        guard let count = changeCountToken as? Int else { return }
        _lock.withLock { _savedChangeCount = count }
    }

    private func _scheduleAutosave() {
        let item = DispatchWorkItem { [weak self] in self?.autosave(completionHandler: nil) }
        _lock.withLock {
            _autosaveItem?.cancel()
            _autosaveItem = item
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + Self._autosaveDelay, execute: item)
    }

    private func _observeBackground() {
        guard _backgroundObserver == nil else { return }
        _backgroundObserver = NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: nil) { [weak self] _ in
            self?.autosave(completionHandler: nil)
        }
    }

    private func _setState(_ state: UIDocument.State) {
        let changed = _lock.withLock { () -> Bool in
            defer { _state = state }
            return _state != state
        }
        if changed { NotificationCenter.default.post(name: UIDocument.stateChangedNotification, object: self) }
    }

    // MARK: Editing and errors

    open func disableEditing() { _setState(documentState.union(.editingDisabled)) }
    open func enableEditing() {
        var state = documentState
        state.remove(.editingDisabled)
        _setState(state)
    }

    /// Logs the error; subclasses can show it.
    open func handleError(_ error: any Error, userInteractionPermitted: Bool) {
        finishedHandlingError(error, recovered: false)
    }

    open func finishedHandlingError(_ error: any Error, recovered: Bool) {}
    open func userInteractionNoLongerPermitted(forError error: any Error) {}

    // MARK: User activity

    open func updateUserActivityState(_ userActivity: NSUserActivity) {
        userActivity.addUserInfoEntries(from: [UIDocument.userActivityURLKey: fileURL.absoluteString])
    }

    open func restoreUserActivityState(_ userActivity: NSUserActivity) {}

    // MARK: @generated stubs begin UIDocument
    nonisolated public static let didMoveToWritableLocationNotification: NSNotification.Name = NSNotification.Name(rawValue: "UIDocumentDidMoveToWritableLocationNotification")
    public static let didMoveToWritableLocationOldURLKey: String = "UIDocumentDidMoveToWritableLocationOldURLKey"
    nonisolated public static let stateChangedNotification: NSNotification.Name = NSNotification.Name(rawValue: "UIDocumentStateChangedNotification")
    public static let userActivityURLKey: String = "NSUserActivityDocumentURL"
    // MARK: @generated stubs end
}

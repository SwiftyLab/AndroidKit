import Foundation
import CoreGraphics
import UIKitFoundationShims
import UIKitPlatform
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

/// The share sheet. With application activities (custom `UIActivity`s that can act on the items), it first
/// shows them in an in-app sheet, with Copy, Save to Photos and Print where the items allow and they aren't
/// excluded, and "More…" for Android's chooser; otherwise it goes straight to the chooser. The chooser gets the
/// items' text and URLs as `EXTRA_TEXT`, and images and file URLs as files (`ACTION_SEND` /
/// `ACTION_SEND_MULTIPLE` through AndroidKit's file provider). Android doesn't tell the app which target the
/// user picked in its chooser, or whether they backed out, so the completion then reports whether the chooser
/// was shown, with a nil activity type, when the app comes back to the front. Item providers (from an
/// activity items configuration) are loaded before sharing.
@preconcurrency @MainActor open class UIActivityViewController: UIViewController {
    private var _items: [Any] = []
    private var _applicationActivities: [UIActivity] = []
    private var _configuration: (any UIActivityItemsConfigurationReading)?
    private var _started = false
    private var _finished = false
    private var _leftApp = false
    private var _observers: [NSObjectProtocol] = []
    /// The application activity being performed.
    private var _activity: UIActivity?

    public init(activityItems: [Any], applicationActivities: [UIActivity]?) {
        _items = activityItems
        _applicationActivities = applicationActivities ?? []
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .overFullScreen
        modalTransitionStyle = .crossDissolve
    }

    /// Shares the configuration's item providers, with its application activities.
    public convenience init(activityItemsConfiguration: any UIActivityItemsConfigurationReading) {
        self.init(activityItems: [], applicationActivities: activityItemsConfiguration.applicationActivitiesForActivityItemsConfiguration)
        _configuration = activityItemsConfiguration
    }

    public override init(nibName nibNameOrNil: String?, bundle nibBundleOrNil: Bundle?) {
        super.init(nibName: nibNameOrNil, bundle: nibBundleOrNil)
        modalPresentationStyle = .overFullScreen
        modalTransitionStyle = .crossDissolve
    }

    public required init?(coder: NSCoder) { super.init(coder: coder) }

    open var completionHandler: UIActivityViewController.CompletionHandler?
    open var completionWithItemsHandler: UIActivityViewController.CompletionWithItemsHandler?
    /// Hides the application activities of these types, and the in-app Copy (`.copyToPasteboard`), Save to
    /// Photos (`.saveToCameraRoll`) and Print (`.print`). Android's chooser lists the apps that take the intent.
    open var excludedActivityTypes: [UIActivity.ActivityType]?
    open var excludedActivitySectionTypes: UIActivitySectionTypes = []
    open var allowsProminentActivity = true

    open override func loadView() {
        let v = UIView(frame: UIScreen.main.bounds)
        v.backgroundColor = .clear
        // Should the chooser not show, a tap gives the app back.
        v.addGestureRecognizer(UITapGestureRecognizer { [weak self] _ in self?._finish(completed: false) })
        view = v
    }

    open override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !_started else { return }
        _started = true
        if let configuration = _configuration {
            Self._load(configuration.itemProvidersForActivityItemsConfiguration) { [weak self] items in
                guard let self else { return }
                self._items = items
                self._begin()
            }
        } else {
            _begin()
        }
    }

    private func _begin() {
        let resolved = _resolvedItems(for: nil)
        let activities = _applicationActivities.filter { a in
            !(excludedActivityTypes ?? []).contains { $0 == a.activityType } && a.canPerform(withActivityItems: resolved)
        }
        let builtIns = _builtInActivities(resolved)
        if activities.isEmpty {
            _chooser()
        } else {
            _showSheet(activities, builtIns: builtIns, items: resolved)
        }
    }

    // MARK: The in-app sheet

    private struct _BuiltIn {
        let type: UIActivity.ActivityType
        let title: String
        let run: (@escaping (Bool) -> Void) -> Void
    }

    private func _builtInActivities(_ items: [Any]) -> [_BuiltIn] {
        let excluded = excludedActivityTypes ?? []
        var result: [_BuiltIn] = []
        let texts = items.compactMap { item -> String? in
            if let s = item as? String { return s }
            if let s = item as? NSAttributedString { return s.string }
            return nil
        }
        let urls = items.compactMap { $0 as? URL }
        let images = items.compactMap { $0 as? UIImage }
        if !excluded.contains(.copyToPasteboard), !(texts.isEmpty && urls.isEmpty && images.isEmpty) {
            result.append(_BuiltIn(type: .copyToPasteboard, title: "Copy") { done in
                var dictionaries: [[String: Any]] = texts.map { [UTType.utf8PlainText.identifier: $0] }
                dictionaries += urls.map { [UTType.url.identifier: $0] }
                dictionaries += images.map { [UTType.png.identifier: $0] }
                UIPasteboard.general.items = dictionaries
                done(true)
            })
        }
        if !excluded.contains(.saveToCameraRoll), !images.isEmpty, _DocumentPlatform.documents != nil {
            result.append(_BuiltIn(type: .saveToCameraRoll, title: "Save to Photos") { done in
                let saver = _PhotosSaver(count: images.count, done: done)
                for image in images { UIImageWriteToSavedPhotosAlbum(image, saver, "saved", nil) }
            })
        }
        let printable = images.map { $0 as Any } + urls.filter { $0.isFileURL && UIPrintInteractionController.canPrint($0) }.map { $0 as Any }
        if !excluded.contains(.print), !printable.isEmpty, UIPrintInteractionController.isPrintingAvailable {
            result.append(_BuiltIn(type: .print, title: "Print") { done in
                let controller = UIPrintInteractionController.shared
                controller.printingItems = printable
                if !controller.present(animated: true, completionHandler: { _, completed, _ in done(completed) }) { done(false) }
            })
        }
        return result
    }

    private func _showSheet(_ activities: [UIActivity], builtIns: [_BuiltIn], items: [Any]) {
        let sheet = UIAlertController(title: nil, message: nil, preferredStyle: .actionSheet)
        for activity in activities {
            let action = UIAlertAction(title: activity.activityTitle ?? "", style: .default) { [weak self] _ in
                self?._perform(activity, items: self?._resolvedItems(for: activity.activityType) ?? items)
            }
            sheet.addAction(action)
        }
        for builtIn in builtIns {
            sheet.addAction(UIAlertAction(title: builtIn.title, style: .default) { [weak self] _ in
                builtIn.run { completed in self?._finish(type: builtIn.type, completed: completed) }
            })
        }
        sheet.addAction(UIAlertAction(title: "More…", style: .default) { [weak self] _ in self?._chooser() })
        sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel) { [weak self] _ in self?._finish(completed: false) })
        present(sheet, animated: true)
    }

    private func _perform(_ activity: UIActivity, items: [Any]) {
        _activity = activity
        activity._owner = self
        activity.prepare(withActivityItems: items)
        if let controller = activity.activityViewController {
            present(controller, animated: true)
        } else {
            activity.perform()
        }
    }

    /// Called by `UIActivity.activityDidFinish(_:)`.
    func _activityDidFinish(_ activity: UIActivity, completed: Bool) {
        guard activity === _activity else { return }
        _activity = nil
        activity._owner = nil
        let finish: () -> Void = { [weak self] in self?._finish(type: activity.activityType, completed: completed) }
        if let shown = presentedViewController, shown === activity.activityViewController {
            shown.dismiss(animated: true, completion: finish)
        } else {
            finish()
        }
    }

    // MARK: The chooser

    private func _chooser() {
        let items = _resolvedItems(for: nil)
        var texts: [String] = []
        var files: [URL] = []
        var scratch: URL?
        for item in items {
            switch item {
            case let s as String: texts.append(s)
            case let s as NSAttributedString: texts.append(s.string)
            case let u as URL where u.isFileURL: files.append(u)
            case let u as URL: texts.append(u.absoluteString)
            case let image as UIImage:
                let folder = scratch ?? _DocumentPlatform.scratchDirectory("Share")
                scratch = folder
                let file = folder.appendingPathComponent("Image \(files.count + 1).png")
                if let data = image.pngData(), (try? data.write(to: file)) != nil { files.append(file) }
            default: Platforms.current?.log(.warning, "UIKit: UIActivityViewController shares text, URLs, images and files; skipping \(type(of: item))")
            }
        }
        let subject = _subject()
        let title = _previewTitle()
        _watchReturn()
        if !files.isEmpty, let service = _DocumentPlatform.documents {
            let text = texts.isEmpty ? nil : texts.joined(separator: "\n")
            if !service.shareFiles(paths: files.map(\.path), mimeTypes: files.map { _DocumentPlatform.mimeType(forPath: $0.path) },
                                   text: text, subject: subject, title: title) {
                _finish(completed: false)
            }
            return
        }
        if !files.isEmpty { Platforms.current?.log(.warning, "UIKit: no file sharing on this platform; sharing the text only") }
        let shareItems = _shareItems()
        guard let service = SharingServices.override ?? (Platforms.current as? any SharingServiceProviding)?.sharing else {
            Platforms.current?.log(.warning, "UIKit: no share sheet on this platform")
            _finish(completed: false)
            return
        }
        if !service.share(shareItems, subject: subject, title: title) {
            _finish(completed: false)
        }
    }

    private func _watchReturn() {
        guard _observers.isEmpty else { return }
        let center = NotificationCenter.default
        _observers.append(center.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: nil) { [weak self] _ in
            MainActor.assumeIsolated { self?._leftApp = true }
        })
        _observers.append(center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: nil) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self._leftApp else { return }
                self._finish(completed: true)
            }
        })
    }

    /// The first item source's subject.
    private func _subject() -> String? {
        for item in _items {
            guard let source = item as? any UIActivityItemSource else { continue }
            if let subject = _OptionalRequirement.probe({ source.activityViewController(self, subjectForActivityType: nil) }), !subject.isEmpty {
                return subject
            }
        }
        return nil
    }

    /// The title of the first item source's link metadata, which iOS's sheet shows in its header: Android's
    /// sheet shows it as the shared content's title.
    private func _previewTitle() -> String? {
        for item in _items {
            guard let source = item as? any UIActivityItemSource else { continue }
            if let metadata = _OptionalRequirement.probe({ source.activityViewControllerLinkMetadata(self) }),
               let title = metadata?.title, !title.isEmpty {
                return title
            }
        }
        return nil
    }

    open override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        // Dismissed some other way (the back gesture, the app dismissing it), unless it's covered by an
        // activity's own view controller or the in-app sheet.
        if !_finished, presentedViewController == nil, _activity == nil, !isBeingPresented { _complete(nil, false) }
    }

    /// Dismisses this controller, then calls the handlers.
    func _finish(type: UIActivity.ActivityType? = nil, completed: Bool) {
        guard !_finished else { return }
        if presentingViewController == nil { _complete(type, completed); return }
        _finished = true
        dismiss(animated: false) { [weak self] in self?._callHandlers(type, completed) }
    }

    func _finish(completed: Bool) { _finish(type: nil, completed: completed) }

    private func _complete(_ type: UIActivity.ActivityType?, _ completed: Bool) {
        guard !_finished else { return }
        _finished = true
        _callHandlers(type, completed)
    }

    private func _callHandlers(_ type: UIActivity.ActivityType?, _ completed: Bool) {
        for o in _observers { NotificationCenter.default.removeObserver(o) }
        _observers = []
        completionWithItemsHandler?(type, completed, nil, nil)
        completionHandler?(type, completed)
        _started = false
        _finished = false
        _leftApp = false
    }

    /// The items for an activity: item sources and providers asked for their item.
    func _resolvedItems(for type: UIActivity.ActivityType?) -> [Any] {
        _items.compactMap { item -> Any? in
            if let source = item as? any UIActivityItemSource { return source.activityViewController(self, itemForActivityType: type) }
            return item
        }
    }

    /// The items as text and URLs: strings, attributed strings, URLs, and what item sources give for them.
    func _shareItems() -> [ShareItem] {
        var result: [ShareItem] = []
        for value in _resolvedItems(for: nil) {
            switch value {
            case let s as String: result.append(.text(s))
            case let s as NSAttributedString: result.append(.text(s.string))
            case let u as URL: result.append(.url(u.absoluteString))
            default: Platforms.current?.log(.warning, "UIKit: UIActivityViewController shares text and URLs only; skipping \(type(of: value))")
            }
        }
        return result
    }

    /// Loads item providers' values: text, URLs, images, or files for other data.
    static func _load(_ providers: [NSItemProvider], completion: @escaping @MainActor ([Any]) -> Void) {
        final class Results: @unchecked Sendable { var values: [Int: Any] = [:]; let lock = NSLock() }
        let results = Results()
        let group = DispatchGroup()
        for (index, provider) in providers.enumerated() {
            guard let type = provider.registeredTypeIdentifiers.first else { continue }
            let uttype = UTType(type) ?? .data
            group.enter()
            if uttype.conforms(to: .url) {
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    results.lock.withLock { results.values[index] = url }
                    group.leave()
                }
            } else if uttype.conforms(to: .text) {
                _ = provider.loadObject(ofClass: String.self) { text, _ in
                    results.lock.withLock { results.values[index] = text }
                    group.leave()
                }
            } else {
                _ = provider.loadDataRepresentation(forTypeIdentifier: type) { data, _ in
                    var value: Any?
                    if let data {
                        if uttype.conforms(to: .image), let image = UIImage(data: data) {
                            value = image
                        } else {
                            let name = (provider.suggestedName ?? "Item") + (uttype.preferredFilenameExtension.map { ".\($0)" } ?? "")
                            let file = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(UUID().uuidString)
                                .appendingPathComponent(name)
                            try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                            if (try? data.write(to: file)) != nil { value = file }
                        }
                    }
                    results.lock.withLock { results.values[index] = value }
                    group.leave()
                }
            }
        }
        group.notify(queue: .main) {
            let values = results.lock.withLock { results.values.sorted { $0.key < $1.key }.map(\.value) }
            MainActor.assumeIsolated { completion(values) }
        }
    }

    // MARK: @generated stubs begin UIActivityViewController
    // MARK: @generated stubs end
}

/// Counts saves to Photos for the share sheet's Save to Photos.
private final class _PhotosSaver: NSObject, SelectorPerforming {
    private var remaining: Int
    private var failed = false
    private let done: (Bool) -> Void

    init(count: Int, done: @escaping (Bool) -> Void) {
        remaining = count
        self.done = done
    }

    func perform(_ selector: Selector, with sender: Any?) {
        if sender != nil { failed = true }
        remaining -= 1
        if remaining == 0 { done(!failed) }
    }
}

extension UIActivityViewController {
    /// Why a collaboration mode isn't available, for the share sheet's alert. Android's chooser has no
    /// collaboration modes, so these are kept as data.
    open class CollaborationModeRestriction: NSObject, NSSecureCoding, @unchecked Sendable {
        open private(set) var disabledMode: UIActivityCollaborationMode
        open private(set) var alertTitle: String?
        open private(set) var alertMessage: String?
        open private(set) var alertDismissButtonTitle: String?
        open private(set) var alertRecoverySuggestionButtonTitle: String?
        open private(set) var alertRecoverySuggestionButtonLaunchURL: URL?

        public init(disabledMode: UIActivityCollaborationMode) {
            self.disabledMode = disabledMode
            alertTitle = nil; alertMessage = nil; alertDismissButtonTitle = nil
            alertRecoverySuggestionButtonTitle = nil; alertRecoverySuggestionButtonLaunchURL = nil
            super.init()
        }

        public init(disabledMode: UIActivityCollaborationMode, alertTitle: String, alertMessage: String) {
            self.disabledMode = disabledMode
            self.alertTitle = alertTitle; self.alertMessage = alertMessage; alertDismissButtonTitle = nil
            alertRecoverySuggestionButtonTitle = nil; alertRecoverySuggestionButtonLaunchURL = nil
            super.init()
        }

        public init(disabledMode: UIActivityCollaborationMode, alertTitle: String, alertMessage: String, alertDismissButtonTitle: String) {
            self.disabledMode = disabledMode
            self.alertTitle = alertTitle; self.alertMessage = alertMessage; self.alertDismissButtonTitle = alertDismissButtonTitle
            alertRecoverySuggestionButtonTitle = nil; alertRecoverySuggestionButtonLaunchURL = nil
            super.init()
        }

        public init(disabledMode: UIActivityCollaborationMode, alertTitle: String, alertMessage: String, alertDismissButtonTitle: String,
                    alertRecoverySuggestionButtonTitle: String, alertRecoverySuggestionButtonLaunch alertRecoverySuggestionButtonLaunchURL: URL) {
            self.disabledMode = disabledMode
            self.alertTitle = alertTitle; self.alertMessage = alertMessage; self.alertDismissButtonTitle = alertDismissButtonTitle
            self.alertRecoverySuggestionButtonTitle = alertRecoverySuggestionButtonTitle
            self.alertRecoverySuggestionButtonLaunchURL = alertRecoverySuggestionButtonLaunchURL
            super.init()
        }

        public override convenience init() { self.init(disabledMode: .sendCopy) }

        public static var supportsSecureCoding: Bool { true }

        public required init?(coder: NSCoder) {
            disabledMode = UIActivityCollaborationMode(rawValue: coder.decodeInteger(forKey: "disabledMode")) ?? .sendCopy
            alertTitle = coder.decodeObject(forKey: "alertTitle") as? String
            alertMessage = coder.decodeObject(forKey: "alertMessage") as? String
            alertDismissButtonTitle = coder.decodeObject(forKey: "alertDismissButtonTitle") as? String
            alertRecoverySuggestionButtonTitle = coder.decodeObject(forKey: "alertRecoverySuggestionButtonTitle") as? String
            alertRecoverySuggestionButtonLaunchURL = (coder.decodeObject(forKey: "alertRecoverySuggestionButtonLaunchURL") as? String).flatMap(URL.init(string:))
            super.init()
        }

        public func encode(with coder: NSCoder) {
            coder.encode(disabledMode.rawValue, forKey: "disabledMode")
            coder.encode(alertTitle, forKey: "alertTitle")
            coder.encode(alertMessage, forKey: "alertMessage")
            coder.encode(alertDismissButtonTitle, forKey: "alertDismissButtonTitle")
            coder.encode(alertRecoverySuggestionButtonTitle, forKey: "alertRecoverySuggestionButtonTitle")
            coder.encode(alertRecoverySuggestionButtonLaunchURL?.absoluteString, forKey: "alertRecoverySuggestionButtonLaunchURL")
        }

        @discardableResult open func description() -> String {
            "<CollaborationModeRestriction disabledMode: \(disabledMode) title: \(alertTitle ?? "nil")>"
        }

        // MARK: @generated stubs begin UIActivityViewController.CollaborationModeRestriction
        // MARK: @generated stubs end
    }
}

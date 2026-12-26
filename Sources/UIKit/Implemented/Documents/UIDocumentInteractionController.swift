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

/// Hands a file to other apps. Android has no in-app Quick Look, so the preview opens the file in the app
/// that views its type (`ACTION_VIEW`), the Open In menu is Android's chooser over the same intent, and the
/// options menu is the share sheet. The file goes out through AndroidKit's file provider as a
/// `content://` URL the receiving app may read. The "end" callbacks come when the user returns to the app;
/// Android doesn't say which app was picked, so the application is nil.
@preconcurrency @MainActor open class UIDocumentInteractionController: NSObject, UIActionSheetDelegate {
    open var url: URL? {
        didSet {
            if !_utiSet { _uti = nil }
            if !_nameSet { _name = nil }
        }
    }
    private var _uti: String?
    private var _utiSet = false
    private var _name: String?
    private var _nameSet = false
    open weak var delegate: (any UIDocumentInteractionControllerDelegate)?
    open var annotation: Any?

    public init(url: URL) {
        self.url = url
        super.init()
    }

    public override init() { super.init() }

    /// The file's type, from its extension unless set.
    open var uti: String? {
        get { _uti ?? url.flatMap { UTType(filenameExtension: $0.pathExtension)?.identifier } }
        set { _uti = newValue; _utiSet = newValue != nil }
    }

    open var name: String? {
        get { _name ?? url?.lastPathComponent }
        set { _name = newValue; _nameSet = newValue != nil }
    }

    open var icons: [UIImage] {
        let type = uti.flatMap(UTType.init) ?? .data
        let symbol = type.conforms(to: .image) ? "photo" : type.conforms(to: .movie) ? "film" : type.conforms(to: .pdf) ? "doc.richtext"
            : type.conforms(to: .text) ? "doc.text" : "doc"
        return [UIImage(systemName: symbol)].compactMap { $0 }
    }

    /// A tap that previews and a long press that shows the options menu, to add to a view showing the file.
    open private(set) lazy var gestureRecognizers: [UIGestureRecognizer] = [
        UITapGestureRecognizer { [weak self] _ in self?.presentPreview(animated: true) },
        UILongPressGestureRecognizer { [weak self] g in
            guard g.state == .began, let self, let view = g.view else { return }
            self.presentOptionsMenu(from: view.bounds, in: view, animated: true)
        },
    ]

    private var _mimeType: String {
        (uti.flatMap(UTType.init))?.preferredMIMEType ?? url.map { _DocumentPlatform.mimeType(forPath: $0.path) } ?? "*/*"
    }

    private func _send(chooser: String?) -> Bool {
        guard let url, url.isFileURL, FileManager.default.fileExists(atPath: url.path), let service = _DocumentPlatform.documents else { return false }
        return service.viewFile(path: url.path, mimeType: _mimeType, chooserTitle: chooser)
    }

    /// Like iOS, needs the delegate's `documentInteractionControllerViewControllerForPreview(_:)`.
    @discardableResult open func presentPreview(animated: Bool) -> Bool {
        guard let delegate, _OptionalRequirement.probe({ delegate.documentInteractionControllerViewControllerForPreview(self) }) != nil
        else { return false }
        delegate.documentInteractionControllerWillBeginPreview(self)
        guard _send(chooser: nil) else {
            delegate.documentInteractionControllerDidEndPreview(self)
            return false
        }
        _DocumentPlatform.whenBackFromOtherApp { [weak self] in
            guard let self else { return }
            self.delegate?.documentInteractionControllerDidEndPreview(self)
        }
        return true
    }

    @discardableResult open func presentOpenInMenu(from rect: CGRect, in view: UIView, animated: Bool) -> Bool { _openIn() }
    @discardableResult open func presentOpenInMenu(from item: UIBarButtonItem, animated: Bool) -> Bool { _openIn() }

    private func _openIn() -> Bool {
        delegate?.documentInteractionControllerWillPresentOpenInMenu(self)
        guard _send(chooser: "Open with") else {
            delegate?.documentInteractionControllerDidDismissOpenInMenu(self)
            return false
        }
        delegate?.documentInteractionController(self, willBeginSendingToApplication: nil)
        _DocumentPlatform.whenBackFromOtherApp { [weak self] in
            guard let self else { return }
            self.delegate?.documentInteractionController(self, didEndSendingToApplication: nil)
            self.delegate?.documentInteractionControllerDidDismissOpenInMenu(self)
        }
        return true
    }

    @discardableResult open func presentOptionsMenu(from rect: CGRect, in view: UIView, animated: Bool) -> Bool { _options() }
    @discardableResult open func presentOptionsMenu(from item: UIBarButtonItem, animated: Bool) -> Bool { _options() }

    private func _options() -> Bool {
        guard let url, url.isFileURL, FileManager.default.fileExists(atPath: url.path), let service = _DocumentPlatform.documents else { return false }
        delegate?.documentInteractionControllerWillPresentOptionsMenu(self)
        guard service.shareFiles(paths: [url.path], mimeTypes: [_mimeType], text: nil, subject: nil, title: name) else {
            delegate?.documentInteractionControllerDidDismissOptionsMenu(self)
            return false
        }
        _DocumentPlatform.whenBackFromOtherApp { [weak self] in
            guard let self else { return }
            self.delegate?.documentInteractionControllerDidDismissOptionsMenu(self)
        }
        return true
    }

    /// The menus and preview are other apps' screens, which the app can't close.
    open func dismissMenu(animated: Bool) {}
    open func dismissPreview(animated: Bool) {}

    // MARK: @generated stubs begin UIDocumentInteractionController
    // MARK: @generated stubs end
}

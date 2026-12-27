import Foundation
import CoreGraphics
import QuartzCore
import UIKitFoundationShims
import UIKitPlatform
import FoundationNetworking
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport

// API for services Android doesn't have: they behave as iOS does on a device without the feature (see
// docs/uikit/limits.md). Values are kept, interactions never begin, and controllers report failure to their delegates.

// MARK: - Ad attribution

/// A tap on an ad, for private click measurement. Android has no such reporting through UIKit: the values are
/// kept, and opening a URL with one attached opens it without a report (`reportEndpoint` is nil).
@preconcurrency @MainActor open class UIEventAttribution: NSObject {
    private let _sourceIdentifier: UInt8
    private let _destinationURL: URL
    private let _sourceDescription: String
    private let _purchaser: String

    public init(sourceIdentifier: UInt8, destinationURL: URL, sourceDescription: String, purchaser: String) {
        _sourceIdentifier = sourceIdentifier
        _destinationURL = destinationURL
        _sourceDescription = sourceDescription
        _purchaser = purchaser
        super.init()
    }

    public override convenience init() {
        self.init(sourceIdentifier: 0, destinationURL: URL(fileURLWithPath: "/"), sourceDescription: "", purchaser: "")
    }

    open var sourceIdentifier: UInt8 { _sourceIdentifier }
    open var destinationURL: URL { _destinationURL }
    open var sourceDescription: String { _sourceDescription }
    open var purchaser: String { _purchaser }
    /// Where the attribution report would go: nil, as no report is sent.
    open var reportEndpoint: URL? { nil }
}

// MARK: - Conversation contexts (keyboard extensions' Mail and Messages context)

/// The conversation a keyboard extension is typing into. Android has no UIKit keyboard extensions, so no one
/// reads it: the values are kept.
open class UIConversationContext: NSObject {
    public override init() { super.init() }
    open var entries: [UIConversationContext.Entry] = []
    open var participantNameByIdentifier: [String: PersonNameComponents] = [:]
    open var responsePrimaryRecipientIdentifiers: Set<String> = []
    open var selfIdentifiers: Set<String> = []
    open var threadIdentifier: String = ""
}

extension UIConversationContext {
    open class Entry: NSObject {
        public override init() { super.init() }
        open var entryIdentifier: String = ""
        open var primaryRecipientIdentifiers: Set<String> = []
        open var replyThreadIdentifier: String?
        open var senderIdentifier: String = ""
        open var sentDate = Date()
        open var text: String = ""
    }
}

open class UIMailConversationContext: UIConversationContext {
    open var responseHasCustomSignature = false
    open var responseSecondaryRecipientIdentifiers: Set<String> = []
    open var responseSubject: String = ""
}

extension UIMailConversationContext {
    open class MailEntry: UIConversationContext.Entry {
        open var kind: UIMailConversationContext.MailEntry.Kind = .none
        open var responseSecondaryRecipientIdentifiers: Set<String> = []
    }
}

open class UIMessageConversationContext: UIConversationContext {
    open var isJunk = false
}

extension UIMessageConversationContext {
    open class MessageEntry: UIConversationContext.Entry {
        open var dataKind: UIMessageConversationContext.MessageEntry.DataKind = .text
        open var wasSentBySelf = false
    }
}

// MARK: - iCloud sharing

/// iCloud's sharing sheet. Android has no iCloud account, so presenting it shows nothing: once it would appear,
/// the delegate hears `failedToSaveShareWithError` with a `CKErrorDomain` "not authenticated" error (code 9, as
/// iOS reports without an iCloud account) and the controller dismisses itself.
@preconcurrency @MainActor open class UICloudSharingController: UIViewController {
    public override init(nibName nibNameOrNil: String?, bundle nibBundleOrNil: Bundle?) { super.init(nibName: nibNameOrNil, bundle: nibBundleOrNil) }
    public required init?(coder: NSCoder) { super.init(coder: coder) }

    open weak var delegate: (any UICloudSharingControllerDelegate)?
    open var availablePermissions: UICloudSharingController.PermissionOptions = []

    /// The error presenting reports: CloudKit's "not authenticated".
    static let _notAuthenticated = NSError(domain: "CKErrorDomain", code: 9,
                                           userInfo: [NSLocalizedDescriptionKey: "iCloud isn't available on Android."])
    private var _reported = false

    open override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
    }

    open override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !_reported else { return }
        _reported = true
        delegate?.cloudSharingController(self, failedToSaveShareWithError: Self._notAuthenticated)
        if presentingViewController != nil { dismiss(animated: animated) }
    }

    /// An item source for a share sheet that shares nothing (there is no share to send).
    @discardableResult open func activityItemSource() -> any UIActivityItemSource { _EmptyActivityItemSource() }
}

final class _EmptyActivityItemSource: NSObject, UIActivityItemSource {
    func activityViewControllerPlaceholderItem(_ activityViewController: UIActivityViewController) -> Any { "" }
    func activityViewController(_ activityViewController: UIActivityViewController, itemForActivityType activityType: UIActivity.ActivityType?) -> Any? { nil }
}

// MARK: - Video editing

/// The system video trimmer. Android has no such editor UIKit can show: `canEditVideo(atPath:)` is false, and
/// a presented editor tells its delegate `didFailWithError` (`NSCocoaErrorDomain`, `NSFeatureUnsupportedError`)
/// as it appears.
@preconcurrency @MainActor open class UIVideoEditorController: UINavigationController {
    @discardableResult open class func canEditVideo(atPath videoPath: String) -> Bool { false }
    open var videoMaximumDuration: TimeInterval = 600
    open var videoPath: String = ""
    open var videoQuality: UIImagePickerController.QualityType = .typeMedium

    static let _unsupported = NSError(domain: NSCocoaErrorDomain, code: 3328 /* NSFeatureUnsupportedError */,
                                      userInfo: [NSLocalizedDescriptionKey: "Video editing isn't available on Android."])
    private var _reported = false

    open override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !_reported else { return }
        _reported = true
        (delegate as? any UIVideoEditorControllerDelegate)?.videoEditorController(self, didFailWithError: Self._unsupported)
    }
}

// MARK: - 3D Touch

/// A Peek and Pop action. Peeks registered with `registerForPreviewing(with:sourceView:)` show as context
/// menus (a long press), where these become the menu's actions.
@preconcurrency @MainActor open class UIPreviewAction: NSObject, UIPreviewActionItem {
    let _title: String
    let _style: UIPreviewAction.Style
    let _handler: (any UIPreviewActionItem, UIViewController) -> Void

    init(_title: String, style: UIPreviewAction.Style, handler: @escaping (any UIPreviewActionItem, UIViewController) -> Void) {
        self._title = _title
        _style = style
        _handler = handler
        super.init()
    }

    public convenience init(title: String, style: UIPreviewAction.Style, handler: @escaping (UIPreviewAction, UIViewController) -> Void) {
        self.init(_title: title, style: style) { item, vc in handler(item as! UIPreviewAction, vc) }
    }

    open var title: String { _title }
    open var handler: (any UIPreviewActionItem, UIViewController) -> Void { _handler }
}

@preconcurrency @MainActor open class UIPreviewActionGroup: NSObject, UIPreviewActionItem {
    let _title: String
    let _style: UIPreviewAction.Style
    let _actions: [UIPreviewAction]

    init(_title: String, style: UIPreviewAction.Style, actions: [UIPreviewAction]) {
        self._title = _title
        _style = style
        _actions = actions
        super.init()
    }

    public convenience init(title: String, style: UIPreviewAction.Style, actions: [UIPreviewAction]) {
        self.init(_title: title, style: style, actions: actions)
    }

    open var title: String { _title }
}

/// Pressure-driven previews. Android screens report no 3D Touch pressure, so the interaction never begins:
/// its delegate isn't asked, and `location(in:)` is where it was made (zero).
@preconcurrency @MainActor open class UIPreviewInteraction: NSObject {
    private weak var _view: UIView?
    public init(view: UIView) {
        _view = view
        super.init()
    }
    public override convenience init() { self.init(view: UIView()) }
    open weak var delegate: (any UIPreviewInteractionDelegate)?
    open var view: UIView? { _view }
    open func cancel() {}
    @discardableResult open func location(in coordinateSpace: (any UICoordinateSpace)?) -> CGPoint { .zero }
}

/// What `registerForPreviewing(with:sourceView:)` returns: a context menu interaction on the source view that
/// asks the previewing delegate for the peeked controller, shows its `previewActionItems` as the menu, and
/// pops (commits) when the preview is tapped. The delegate is held weakly: it's usually the registering view
/// controller, which keeps this context.
@MainActor final class _PreviewingContext: NSObject, UIViewControllerPreviewing, UIContextMenuInteractionDelegate {
    private weak var _delegate: (any UIViewControllerPreviewingDelegate)?
    private weak var _sourceView: UIView?
    private var _interaction: UIContextMenuInteraction?
    var sourceRect: CGRect = .zero
    private var _peeked: UIViewController?
    private let _failure: UIGestureRecognizer = {
        let g = UILongPressGestureRecognizer()
        g.isEnabled = false
        return g
    }()

    init(delegate: any UIViewControllerPreviewingDelegate, sourceView: UIView) {
        _delegate = delegate
        _sourceView = sourceView
        super.init()
        let interaction = UIContextMenuInteraction(delegate: self)
        sourceView.addInteraction(interaction)
        _interaction = interaction
    }

    var delegate: any UIViewControllerPreviewingDelegate { _delegate ?? _NoPreviewingDelegate() }
    var sourceView: UIView { _sourceView ?? UIView() }
    var previewingGestureRecognizerForFailureRelationship: UIGestureRecognizer { _failure }

    func unregister() {
        if let interaction = _interaction { _sourceView?.removeInteraction(interaction) }
        _interaction = nil
    }

    func contextMenuInteraction(_ interaction: UIContextMenuInteraction, configurationForMenuAtLocation location: CGPoint) -> UIContextMenuConfiguration? {
        guard let vc = _delegate?.previewingContext(self, viewControllerForLocation: location) else { return nil }
        _peeked = vc
        let items = vc.previewActionItems
        return UIContextMenuConfiguration(identifier: nil, previewProvider: { vc }, actionProvider: { _ in
            UIMenu(title: "", children: items.compactMap { Self._menuElement(for: $0, peeked: vc) })
        })
    }

    func contextMenuInteraction(_ interaction: UIContextMenuInteraction, willPerformPreviewActionForMenuWith configuration: UIContextMenuConfiguration, animator: any UIContextMenuInteractionCommitAnimating) {
        guard let vc = _peeked else { return }
        animator.preferredCommitStyle = .pop
        animator.addCompletion { [weak self] in
            guard let self else { return }
            self._delegate?.previewingContext(self, commit: vc)
        }
    }

    static func _menuElement(for item: any UIPreviewActionItem, peeked: UIViewController) -> UIMenuElement? {
        if let action = item as? UIPreviewAction {
            let attributes: UIMenuElement.Attributes = action._style == .destructive ? [.destructive] : []
            return UIAction(title: action.title, attributes: attributes, state: action._style == .selected ? .on : .off) { _ in
                action.handler(action, peeked)
            }
        }
        if let group = item as? UIPreviewActionGroup {
            return UIMenu(title: group.title, children: group._actions.compactMap { _menuElement(for: $0, peeked: peeked) })
        }
        return nil
    }
}

/// What a previewing context reports as its delegate once the real one is gone: it previews nothing.
@MainActor final class _NoPreviewingDelegate: NSObject, UIViewControllerPreviewingDelegate {
    func previewingContext(_ previewingContext: any UIViewControllerPreviewing, viewControllerForLocation location: CGPoint) -> UIViewController? { nil }
    func previewingContext(_ previewingContext: any UIViewControllerPreviewing, commit viewControllerToCommit: UIViewController) {}
}

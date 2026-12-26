import Messages
import UIKit
import UIKitPlatform

/// The `attachments` dictionary key of an attachment's URL.
public let MFMessageComposeViewControllerAttachmentURL = "__kMFMessageComposeViewControllerAttachmentURL"
/// The `attachments` dictionary key of an attachment's alternate file name.
public let MFMessageComposeViewControllerAttachmentAlternateFilename = "__kMFMessageComposeViewControllerAttachmentAlternateFilename"
/// The `userInfo` key, a Boolean, of `MFMessageComposeViewControllerTextMessageAvailabilityDidChange`.
public let MFMessageComposeViewControllerTextMessageAvailabilityKey = "__kMFMessageComposeViewControllerTextMessageAvailabilityKey"

extension NSNotification.Name {
    /// Posted when texts become available or unavailable, with `MFMessageComposeViewControllerTextMessageAvailabilityKey`.
    public static let MFMessageComposeViewControllerTextMessageAvailabilityDidChange =
        NSNotification.Name("MFMessageComposeViewControllerTextMessageAvailabilityDidChangeNotification")
}

/// How the message composer ended.
public enum MessageComposeResult: Int, Sendable {
    case cancelled = 0
    case sent = 1
    case failed = 2
}

/// Hears how the message composer ended; dismiss the composer from it.
/// Not isolated to the main actor, as on iOS, though the controller only calls it on the main thread: main-actor
/// delegates conform with `@preconcurrency`.
public protocol MFMessageComposeViewControllerDelegate: AnyObject {
    func messageComposeViewController(_ controller: MFMessageComposeViewController, didFinishWith result: MessageComposeResult)
}

/// A text message the user finishes in their SMS app. Present it as on iOS: it stands, transparent, over the
/// presenter while the SMS app's compose screen (`ACTION_SENDTO` on `smsto:`, the body as `sms_body`) is up, and
/// tells its delegate when the user comes back. SMS apps don't say whether they sent the message, so the result is
/// `.sent` whenever the compose screen opened; it's `.failed` when it couldn't open. Subjects and attachments
/// aren't supported.
@preconcurrency @MainActor open class MFMessageComposeViewController: UINavigationController {
    /// Whether an SMS app can compose: an app handles `smsto:` (declare it in the manifest's `<queries>`).
    open class func canSendText() -> Bool {
        SystemAppServicesOverride.current?.canComposeTextMessage ?? false
    }

    /// False: the `smsto:` intent has no subject.
    open class func canSendSubject() -> Bool { false }
    /// False: the `smsto:` intent has no attachments.
    open class func canSendAttachments() -> Bool { false }
    open class func isSupportedAttachmentUTI(_ uti: String) -> Bool { false }

    open weak var messageComposeDelegate: (any MFMessageComposeViewControllerDelegate)?
    /// The phone numbers (or addresses) to send to.
    open var recipients: [String]?
    open var body: String?
    /// Kept, not sent (see `canSendSubject()`).
    open var subject: String?

    private var _started = false

    public init() {
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .overFullScreen
        modalTransitionStyle = .crossDissolve
    }

    public required init?(coder aDecoder: NSCoder) { super.init(coder: aDecoder) }

    /// Attachments aren't supported: returns false and attaches nothing.
    @discardableResult
    open func addAttachmentURL(_ attachmentURL: URL, withAlternateFilename alternateFilename: String?) -> Bool { false }

    /// Attachments aren't supported: returns false and attaches nothing.
    @discardableResult
    open func addAttachmentData(_ attachmentData: Data, typeIdentifier uti: String, filename: String) -> Bool { false }

    /// The attachments added: none, as attachments aren't supported.
    open var attachments: [[AnyHashable: Any]]? { nil }

    /// An iMessage app's message to send. Android has no iMessage apps.
    @available(Android, unavailable, message: "Not available on Android: there are no iMessage app messages")
    open var message: MSMessage? {
        get { _message }
        set { _message = newValue }
    }
    private var _message: MSMessage?

    /// Inserts a collaboration (a shared document link). Android's SMS apps have no shared collaborations.
    @available(Android, unavailable, message: "Not available on Android: SMS apps have no shared collaborations")
    open func insertCollaborationItemProvider(_ itemProvider: NSItemProvider) -> Bool { false }

    /// Android's SMS apps don't hide their attachment button on request, so it can't be used there.
    @available(Android, unavailable, message: "Not available on Android: SMS apps don't hide their attachment button")
    open func disableUserAttachments() {}

    open override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor.black.withAlphaComponent(0.2)
        setNavigationBarHidden(true, animated: false)
    }

    open override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !_started else { return }
        _started = true
        let draft = TextMessageDraft(recipients: recipients ?? [], body: body ?? "")
        let started = SystemAppServicesOverride.current?.composeTextMessage(draft) { [weak self] in
            MainActor.assumeIsolated { self?._finish(.sent) }
        } ?? false
        if !started { _finish(.failed) }
    }

    private func _finish(_ result: MessageComposeResult) {
        if let delegate = messageComposeDelegate {
            delegate.messageComposeViewController(self, didFinishWith: result)
        } else if presentingViewController != nil {
            dismiss(animated: true)
        }
    }
}

extension MFMessageComposeViewController {
    /// The typed form of `MFMessageComposeViewControllerTextMessageAvailabilityDidChange`.
    public struct TextMessageAvailabilityDidChangeMessage: NotificationCenter.AsyncMessage, Sendable {
        public typealias Subject = MFMessageComposeViewController
        /// Whether texts can be sent now.
        public var canSendText: Bool

        public init(canSendText: Bool) { self.canSendText = canSendText }

        public static var name: Notification.Name { .MFMessageComposeViewControllerTextMessageAvailabilityDidChange }

        public static func makeMessage(_ notification: Notification) -> MFMessageComposeViewController.TextMessageAvailabilityDidChangeMessage? {
            guard notification.name == name else { return nil }
            let value = notification.userInfo?[MFMessageComposeViewControllerTextMessageAvailabilityKey]
            guard let canSend = (value as? Bool) ?? (value as? NSNumber)?.boolValue else { return nil }
            return Self(canSendText: canSend)
        }

        public static func makeNotification(_ message: MFMessageComposeViewController.TextMessageAvailabilityDidChangeMessage) -> Notification {
            Notification(name: name, object: nil,
                         userInfo: [MFMessageComposeViewControllerTextMessageAvailabilityKey: NSNumber(value: message.canSendText)])
        }
    }
}

extension NotificationCenter.MessageIdentifier
    where Self == NotificationCenter.BaseMessageIdentifier<MFMessageComposeViewController.TextMessageAvailabilityDidChangeMessage> {
    /// Names `MFMessageComposeViewController.TextMessageAvailabilityDidChangeMessage`.
    public static var textMessageAvailabilityDidChange: NotificationCenter.BaseMessageIdentifier<MFMessageComposeViewController.TextMessageAvailabilityDidChangeMessage> {
        .init()
    }
}

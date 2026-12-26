import UIKit
import UIKitPlatform

/// How the mail composer ended.
public enum MFMailComposeResult: Int, Sendable {
    case cancelled = 0
    case saved = 1
    case sent = 2
    case failed = 3
}

/// The error domain of the mail composer's errors.
public let MFMailComposeErrorDomain = "MFMailComposeErrorDomain"

/// Why the mail composer failed.
public struct MFMailComposeError: Error, Hashable, Sendable {
    public enum Code: Int, Sendable {
        case saveFailed = 0
        case sendFailed = 1
    }

    public let code: Code

    public init(_ code: Code) { self.code = code }

    public static var errorDomain: String { MFMailComposeErrorDomain }
    public static var saveFailed: Code { .saveFailed }
    public static var sendFailed: Code { .sendFailed }
}

/// Hears how the mail composer ended. Dismiss the composer from `mailComposeController(_:didFinishWith:error:)`;
/// a delegate without it, or no delegate, leaves the composer to dismiss itself.
/// Not isolated to the main actor, as on iOS, though the controller only calls it on the main thread: main-actor
/// delegates conform with `@preconcurrency`.
public protocol MFMailComposeViewControllerDelegate: AnyObject {
    func mailComposeController(_ controller: MFMailComposeViewController, didFinishWith result: MFMailComposeResult, error: (any Error)?)
}

extension MFMailComposeViewControllerDelegate {
    public func mailComposeController(_ controller: MFMailComposeViewController, didFinishWith result: MFMailComposeResult,
                                      error: (any Error)?) {
        _ComposeProbe.missing = true
    }
}

/// Notes whether a delegate left out an optional method: the default implementations set `missing`. Only the
/// main thread touches it.
enum _ComposeProbe {
    nonisolated(unsafe) static var missing = false

    /// Runs `call`; returns false when it reached a default implementation.
    static func implemented(_ call: () -> Void) -> Bool {
        missing = false
        call()
        defer { missing = false }
        return !missing
    }
}

/// An email the user finishes in their mail app. Present it as on iOS: it stands, transparent, over the presenter
/// while the mail app's compose screen (`ACTION_SENDTO` on `mailto:`, or `ACTION_SEND` limited to mail apps when
/// there are attachments) is up, and tells its delegate when the user comes back. Android's mail apps don't say
/// whether they sent the mail, so the result is `.sent` whenever the compose screen opened; it's `.failed` when it
/// couldn't open (no mail app, or no AndroidKit Java helpers).
@preconcurrency @MainActor open class MFMailComposeViewController: UINavigationController {
    /// Whether a mail app can compose: an app handles `mailto:` (declare it in the manifest's `<queries>`).
    open class func canSendMail() -> Bool {
        SystemAppServicesOverride.current?.canComposeMail ?? false
    }

    open weak var mailComposeDelegate: (any MFMailComposeViewControllerDelegate)?

    private var _draft = MailDraft()
    private var _attachments: [(data: Data, mimeType: String, fileName: String)] = []
    private var _started = false

    public init() {
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .overFullScreen
        modalTransitionStyle = .crossDissolve
    }

    public required init?(coder aDecoder: NSCoder) { super.init(coder: aDecoder) }

    open func setSubject(_ subject: String) { _draft.subject = subject }
    open func setToRecipients(_ toRecipients: [String]?) { _draft.to = toRecipients ?? [] }
    open func setCcRecipients(_ ccRecipients: [String]?) { _draft.cc = ccRecipients ?? [] }
    open func setBccRecipients(_ bccRecipients: [String]?) { _draft.bcc = bccRecipients ?? [] }

    open func setMessageBody(_ body: String, isHTML: Bool) {
        _draft.body = body
        _draft.isHTML = isHTML
    }

    /// Attaches a file, written to the temporary directory when the composer opens.
    open func addAttachmentData(_ attachment: Data, mimeType: String, fileName filename: String) {
        _attachments.append((attachment, mimeType, filename))
    }

    /// Inserts a collaboration (a shared document link) from `itemProvider`. Android's mail apps have no shared
    /// collaborations, so it can't be used there.
    @available(Android, unavailable, message: "Not available on Android: mail apps have no shared collaborations")
    open func insertCollaborationItemProvider(_ itemProvider: NSItemProvider) async -> Bool { false }

    /// The completion-handler form of `insertCollaborationItemProvider(_:)`.
    @available(Android, unavailable, message: "Not available on Android: mail apps have no shared collaborations")
    open func insertCollaborationItemProvider(_ itemProvider: NSItemProvider, completionHandler: @escaping (Bool) -> Void) {
        completionHandler(false)
    }

    /// The address to send from. Android's mail intents can't name the account (the mail app chooses it), so it
    /// can't be used there.
    @available(Android, unavailable, message: "Not available on Android: the mail app chooses the sending account")
    open func setPreferredSendingEmailAddress(_ emailAddress: String) { _preferredSendingAddress = emailAddress }
    private(set) var _preferredSendingAddress: String?

    open override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor.black.withAlphaComponent(0.2)
        setNavigationBarHidden(true, animated: false)
    }

    open override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !_started else { return }
        _started = true
        var draft = _draft
        draft.attachments = _writeAttachments()
        let started = SystemAppServicesOverride.current?.composeMail(draft) { [weak self] in
            MainActor.assumeIsolated { self?._finish(.sent, error: nil) }
        } ?? false
        if !started {
            _finish(.failed, error: NSError(domain: MFMailComposeErrorDomain, code: MFMailComposeError.Code.sendFailed.rawValue,
                                            userInfo: [NSLocalizedDescriptionKey: "No mail app can compose this message."]))
        }
    }

    private func _writeAttachments() -> [MessageAttachment] {
        guard !_attachments.isEmpty else { return [] }
        let folder = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent("MessageUI-\(UUID().uuidString)", isDirectory: true)
        // Left there: the mail app may read them after the user is back (a saved draft). Android clears the cache
        // folder, where the temporary directory is, when it needs the space.
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var written: [MessageAttachment] = []
        for (index, attachment) in _attachments.enumerated() {
            // Its own folder, so attachments with the same name both keep it.
            let name = attachment.fileName.isEmpty ? "attachment" : (attachment.fileName as NSString).lastPathComponent
            let dir = folder.appendingPathComponent("\(index)", isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let file = dir.appendingPathComponent(name)
            guard (try? attachment.data.write(to: file)) != nil else { continue }
            written.append(MessageAttachment(path: file.path, mimeType: attachment.mimeType, fileName: name))
        }
        return written
    }

    private func _finish(_ result: MFMailComposeResult, error: (any Error)?) {
        let handled = mailComposeDelegate.map { delegate in
            _ComposeProbe.implemented { delegate.mailComposeController(self, didFinishWith: result, error: error) }
        } ?? false
        if !handled, presentingViewController != nil { dismiss(animated: true) }
    }
}

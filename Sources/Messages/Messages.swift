// Messages for Android: an iMessage app's view controller and the messages it makes. Android has no Messages
// app to host one, so nothing presents an `MSMessagesAppViewController` or calls its conversation methods; it can
// still be shown as an ordinary view controller, and the messages it builds are kept as built.

@_exported import Foundation
// As on iOS, `import Messages` brings UIKit along: its controller is a UIKit view controller.
@_exported import UIKit

/// How a Messages app's view is shown.
public enum MSMessagesAppPresentationStyle: UInt, Sendable {
    case compact
    case expanded
    case transcript
}

/// Where a Messages app's view is shown.
public enum MSMessagesAppPresentationContext: UInt, Sendable {
    case messages
    case media
}

/// The error domain of Messages' errors.
public let MSMessagesErrorDomain = "com.apple.messages.messagesapp-error"

/// The error domain of sticker errors (`MSSticker`).
public let MSStickersErrorDomain = "com.apple.messages.stickers-error"

/// Why Messages refused a request.
public enum MSMessageErrorCode: Int, Sendable {
    case unknown = -1
    case fileNotFound = 1
    case fileUnreadable = 2
    case improperFileType = 3
    case improperFileURL = 4
    case stickerFileImproperFileAttributes = 5
    case stickerFileImproperFileSize = 6
    case stickerFileImproperFileFormat = 7
    case urlExceedsMaxSize = 8
    case sendWithoutRecentInteraction = 9
    case sendWhileNotVisible = 10
    case apiUnavailableInPresentationContext = 11
}

/// Messages that update one another in a conversation, such as the moves of a game.
open class MSSession: NSObject, @unchecked Sendable {
    public override init() {
        super.init()
    }
}

/// How a message looks in the transcript.
open class MSMessageLayout: NSObject, @unchecked Sendable {
    public override init() {
        super.init()
    }
}

/// A message bubble with an image, titles and captions.
open class MSMessageTemplateLayout: MSMessageLayout, @unchecked Sendable {
    open var caption: String?
    open var subcaption: String?
    open var trailingCaption: String?
    open var trailingSubcaption: String?
    open var image: UIImage?
    open var mediaFileURL: URL?
    open var imageTitle: String?
    open var imageSubtitle: String?
}

/// A message bubble the app draws itself, with a template layout for where it can't.
open class MSMessageLiveLayout: MSMessageLayout, @unchecked Sendable {
    public let alternateLayout: MSMessageTemplateLayout

    public init(alternateLayout: MSMessageTemplateLayout) {
        self.alternateLayout = alternateLayout
        super.init()
    }
}

/// A message an app puts in a conversation, with a URL it gets back when the message is opened.
open class MSMessage: NSObject, @unchecked Sendable {
    public let session: MSSession?
    open var layout: MSMessageLayout?
    open var url: URL?
    open var shouldExpire = false
    open var accessibilityLabel: String?
    open var summaryText: String?
    open var error: (any Error)?
    open private(set) var isPending = true
    /// Made up when the message is made: there's no conversation to take it from.
    public let senderParticipantIdentifier = UUID()

    public override init() {
        session = nil
        super.init()
    }

    public init(session: MSSession) {
        self.session = session
        super.init()
    }
}

/// A conversation the Messages app is open in. Android has no Messages app, so there's never one to insert into or
/// send to: the insert and send methods are unavailable on Android (elsewhere they call back with
/// `MSMessageErrorCode.apiUnavailableInPresentationContext`, and the async forms throw it).
open class MSConversation: NSObject, @unchecked Sendable {
    public let localParticipantIdentifier = UUID()
    open private(set) var remoteParticipantIdentifiers: [UUID] = []
    open private(set) var selectedMessage: MSMessage?

    public override init() {
        super.init()
    }

    /// The error every request gets: there's no Messages app to take it.
    static var unavailableError: NSError {
        NSError(domain: MSMessagesErrorDomain, code: MSMessageErrorCode.apiUnavailableInPresentationContext.rawValue)
    }

    private func refuse(_ completionHandler: (@Sendable ((any Error)?) -> Void)?) {
        guard let completionHandler else { return }
        let error = Self.unavailableError
        DispatchQueue.main.async { completionHandler(error) }
    }

    @available(Android, unavailable, message: "Not available on Android: there's no Messages conversation to put it in; share it with UIActivityViewController")
    open func insert(_ message: MSMessage, completionHandler: (@Sendable ((any Error)?) -> Void)? = nil) { refuse(completionHandler) }
    @available(Android, unavailable, message: "Not available on Android: there's no Messages conversation to put it in; share it with UIActivityViewController")
    open func insert(_ message: MSMessage) async throws { throw Self.unavailableError }
    @available(Android, unavailable, message: "Not available on Android: there's no Messages conversation to put it in; share it with UIActivityViewController")
    open func insert(_ sticker: MSSticker, completionHandler: (@Sendable ((any Error)?) -> Void)? = nil) { refuse(completionHandler) }
    @available(Android, unavailable, message: "Not available on Android: there's no Messages conversation to put it in; share it with UIActivityViewController")
    open func insert(_ sticker: MSSticker) async throws { throw Self.unavailableError }
    @available(Android, unavailable, message: "Not available on Android: there's no Messages conversation to put it in; share it with UIActivityViewController")
    open func insertText(_ text: String, completionHandler: (@Sendable ((any Error)?) -> Void)? = nil) { refuse(completionHandler) }
    @available(Android, unavailable, message: "Not available on Android: there's no Messages conversation to put it in; share it with UIActivityViewController")
    open func insertText(_ text: String) async throws { throw Self.unavailableError }
    @available(Android, unavailable, message: "Not available on Android: there's no Messages conversation to put it in; share it with UIActivityViewController")
    open func insertAttachment(
        _ URL: URL, withAlternateFilename filename: String?, completionHandler: (@Sendable ((any Error)?) -> Void)? = nil
    ) {
        refuse(completionHandler)
    }
    @available(Android, unavailable, message: "Not available on Android: there's no Messages conversation to put it in; share it with UIActivityViewController")
    open func insertAttachment(_ URL: URL, withAlternateFilename filename: String?) async throws { throw Self.unavailableError }
    @available(Android, unavailable, message: "Not available on Android: there's no Messages conversation to put it in; share it with UIActivityViewController")
    open func send(_ message: MSMessage, completionHandler: (@Sendable ((any Error)?) -> Void)? = nil) { refuse(completionHandler) }
    @available(Android, unavailable, message: "Not available on Android: there's no Messages conversation to put it in; share it with UIActivityViewController")
    open func send(_ message: MSMessage) async throws { throw Self.unavailableError }
    @available(Android, unavailable, message: "Not available on Android: there's no Messages conversation to put it in; share it with UIActivityViewController")
    open func send(_ sticker: MSSticker, completionHandler: (@Sendable ((any Error)?) -> Void)? = nil) { refuse(completionHandler) }
    @available(Android, unavailable, message: "Not available on Android: there's no Messages conversation to put it in; share it with UIActivityViewController")
    open func send(_ sticker: MSSticker) async throws { throw Self.unavailableError }
    @available(Android, unavailable, message: "Not available on Android: there's no Messages conversation to put it in; share it with UIActivityViewController")
    open func sendText(_ text: String, completionHandler: (@Sendable ((any Error)?) -> Void)? = nil) { refuse(completionHandler) }
    @available(Android, unavailable, message: "Not available on Android: there's no Messages conversation to put it in; share it with UIActivityViewController")
    open func sendText(_ text: String) async throws { throw Self.unavailableError }
    @available(Android, unavailable, message: "Not available on Android: there's no Messages conversation to put it in; share it with UIActivityViewController")
    open func sendAttachment(
        _ URL: URL, withAlternateFilename filename: String?, completionHandler: (@Sendable ((any Error)?) -> Void)? = nil
    ) {
        refuse(completionHandler)
    }
    @available(Android, unavailable, message: "Not available on Android: there's no Messages conversation to put it in; share it with UIActivityViewController")
    open func sendAttachment(_ URL: URL, withAlternateFilename filename: String?) async throws { throw Self.unavailableError }
}

/// What a Messages app's view controller tells Messages about its message bubble in the transcript.
public protocol MSMessagesAppTranscriptPresentation {
    /// The size the view wants within `size`.
    func contentSizeThatFits(_ size: CGSize) -> CGSize
    /// The bubble's tint, nil for the default.
    var messageTintColor: UIColor? { get }
    /// The bubble's corner radius.
    var messageCornerRadius: CGFloat { get }
    /// Asks Messages to read `messageTintColor` again.
    func invalidateMessageTintColor()
}

/// The view controller of an iMessage app. Messages calls its conversation methods on iOS; Android never does,
/// and it has no conversation, so it works as a plain view controller.
@preconcurrency @MainActor
open class MSMessagesAppViewController: UIViewController, @preconcurrency MSMessagesAppTranscriptPresentation {
    /// The conversation the app is open in: nil on Android.
    open private(set) var activeConversation: MSConversation?
    /// How the view is shown: `.expanded` on Android, where it's an ordinary view controller.
    open private(set) var presentationStyle: MSMessagesAppPresentationStyle = .expanded
    open private(set) var presentationContext: MSMessagesAppPresentationContext = .messages

    /// Asks Messages to show the view in another style. Nothing changes on Android.
    open func requestPresentationStyle(_ presentationStyle: MSMessagesAppPresentationStyle) {}

    /// Asks Messages to close the app. On Android, dismisses the controller if it was presented.
    open func dismiss() {
        if presentingViewController != nil { dismiss(animated: true) }
    }

    open func willBecomeActive(with conversation: MSConversation) {}
    open func didBecomeActive(with conversation: MSConversation) {}
    open func willResignActive(with conversation: MSConversation) {}
    open func didResignActive(with conversation: MSConversation) {}
    open func willSelect(_ message: MSMessage, conversation: MSConversation) {}
    open func didSelect(_ message: MSMessage, conversation: MSConversation) {}
    open func didReceive(_ message: MSMessage, conversation: MSConversation) {}
    open func didStartSending(_ message: MSMessage, conversation: MSConversation) {}
    open func didCancelSending(_ message: MSMessage, conversation: MSConversation) {}
    open func willTransition(to presentationStyle: MSMessagesAppPresentationStyle) {}
    open func didTransition(to presentationStyle: MSMessagesAppPresentationStyle) {}

    open func contentSizeThatFits(_ size: CGSize) -> CGSize { size }

    /// The transcript bubble's tint: nil, the default. Nothing draws a transcript on Android.
    open var messageTintColor: UIColor? { nil }
    /// The transcript bubble's corner radius. Nothing draws a transcript on Android.
    open var messageCornerRadius: CGFloat { 0 }
    /// Nothing to tell on Android: there's no transcript.
    open func invalidateMessageTintColor() {}
}

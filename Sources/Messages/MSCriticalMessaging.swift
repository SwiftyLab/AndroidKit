// The values of critical messaging: sending an SMS to a person's chosen contacts when it matters, which the
// person approves for each recipient. They're plain values; sending goes through `MSCriticalSMSMessenger`.

import Foundation

/// Why critical messaging failed.
public enum MSCriticalMessagingError: Int, Error, Sendable {
    case unknown = 0
    case invalidAuthenticationRequest = 1
    case notSupported = 2
    case notAuthorized = 3
    case sendFailed = 4
}

extension MSCriticalMessagingError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .unknown: "An unknown critical messaging error occurred."
        case .invalidAuthenticationRequest: "The authorization request isn't valid."
        case .notSupported: "Critical messaging isn't supported on this device."
        case .notAuthorized: "The recipient hasn't approved critical messages from this app."
        case .sendFailed: "The critical message couldn't be sent."
        }
    }
}

extension MSCriticalMessagingError: CustomNSError {
    public static var errorDomain: String { "MSCriticalMessagingErrorDomain" }
    public var errorCode: Int { rawValue }
}

/// Whether a recipient approved critical messages from the app.
public enum MSCriticalMessagingAuthorizationStatus: Int, Sendable {
    case unknown = 0
    case denied = 1
    case approved = 2
}

/// A phone number critical messages go to.
public struct MSRecipient: Hashable, Sendable {
    public var phoneNumber: String

    public init(phoneNumber: String) {
        self.phoneNumber = phoneNumber
    }
}

/// The text of a critical message.
public struct MSCriticalMessage: Sendable {
    public var messageText: String

    public init(messageText: String) {
        self.messageText = messageText
    }
}

/// Sends critical messages to the recipients who approved them. Its members aren't implemented on Android yet.
open class MSCriticalSMSMessenger: NSObject {
    public override init() { super.init() }
}

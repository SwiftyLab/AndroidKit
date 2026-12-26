// Sharing the user's Focus status with SiriKit.
// The types hold what they're made with. Android has no Siri: nothing sends these intents, so an app or a test
// calls its handlers itself.

import Foundation

/// The possible focus status authorization status values.
public enum INFocusStatusAuthorizationStatus: Int, @unchecked Sendable {
    case notDetermined = 0
    case restricted = 1
    case denied = 2
    case authorized = 3
}

/// Asks the app to share focus status.
open class INShareFocusStatusIntent: INIntent, @unchecked Sendable {
    open internal(set) var focusStatus: INFocusStatus?

    public override init() {
        super.init()
    }

    public init(focusStatus: INFocusStatus?) {
        super.init()
        self.focusStatus = focusStatus
    }
}

/// Handles `INShareFocusStatusIntent`.
public protocol INShareFocusStatusIntentHandling: NSObjectProtocol {
    func handle(
        intent: INShareFocusStatusIntent, completion: @escaping @Sendable (INShareFocusStatusIntentResponse) -> Void
    )
    func handle(intent: INShareFocusStatusIntent) async -> INShareFocusStatusIntentResponse
    func confirm(
        intent: INShareFocusStatusIntent, completion: @escaping @Sendable (INShareFocusStatusIntentResponse) -> Void
    )
    func confirm(intent: INShareFocusStatusIntent) async -> INShareFocusStatusIntentResponse
}

extension INShareFocusStatusIntentHandling {
    public func handle(intent: INShareFocusStatusIntent) async -> INShareFocusStatusIntentResponse {
        await awaitCompletion { handle(intent: intent, completion: $0) }
    }

    public func confirm(
        intent: INShareFocusStatusIntent, completion: @escaping @Sendable (INShareFocusStatusIntentResponse) -> Void
    ) {
        completion(INShareFocusStatusIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(intent: INShareFocusStatusIntent) async -> INShareFocusStatusIntentResponse {
        await awaitCompletion { confirm(intent: intent, completion: $0) }
    }
}

/// The reply to `INShareFocusStatusIntent`, with its result code.
open class INShareFocusStatusIntentResponse: INIntentResponse, @unchecked Sendable {
    open internal(set) var code: INShareFocusStatusIntentResponseCode = .unspecified

    override init() {
        super.init()
    }

    public init(code: INShareFocusStatusIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self.code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INShareFocusStatusIntentResponse`.
public enum INShareFocusStatusIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    case inProgress = 2
    case success = 3
    case failure = 4
    case failureRequiringAppLaunch = 5
}

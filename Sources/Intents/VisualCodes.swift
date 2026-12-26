// SiriKit's visual codes domain: showing a payment or contact code.
// The types hold what they're made with. Android has no Siri: nothing sends these intents, so an app or a test
// calls its handlers itself.

import Foundation

/// Asks the app to get visual code.
@available(*, deprecated)
open class INGetVisualCodeIntent: INIntent, @unchecked Sendable {
    var _visualCodeType: INVisualCodeType = .unknown
    open var visualCodeType: INVisualCodeType { _visualCodeType }

    public override init() {
        super.init()
    }

    public init(visualCodeType: INVisualCodeType) {
        super.init()
        self._visualCodeType = visualCodeType
    }
}

/// Handles `INGetVisualCodeIntent`.
@available(*, deprecated)
public protocol INGetVisualCodeIntentHandling: NSObjectProtocol {
    func handle(intent: INGetVisualCodeIntent, completion: @escaping @Sendable (INGetVisualCodeIntentResponse) -> Void)
    func handle(intent: INGetVisualCodeIntent) async -> INGetVisualCodeIntentResponse
    func confirm(intent: INGetVisualCodeIntent, completion: @escaping @Sendable (INGetVisualCodeIntentResponse) -> Void)
    func confirm(intent: INGetVisualCodeIntent) async -> INGetVisualCodeIntentResponse
    func resolveVisualCodeType(
        for intent: INGetVisualCodeIntent,
        with completion: @escaping @Sendable (INVisualCodeTypeResolutionResult) -> Void
    )
    func resolveVisualCodeType(for intent: INGetVisualCodeIntent) async -> INVisualCodeTypeResolutionResult
}

@available(*, deprecated)
extension INGetVisualCodeIntentHandling {
    public func handle(intent: INGetVisualCodeIntent) async -> INGetVisualCodeIntentResponse {
        await awaitCompletion { handle(intent: intent, completion: $0) }
    }

    public func confirm(
        intent: INGetVisualCodeIntent, completion: @escaping @Sendable (INGetVisualCodeIntentResponse) -> Void
    ) {
        completion(INGetVisualCodeIntentResponse(code: .ready, userActivity: nil))
    }

    public func confirm(intent: INGetVisualCodeIntent) async -> INGetVisualCodeIntentResponse {
        await awaitCompletion { confirm(intent: intent, completion: $0) }
    }

    public func resolveVisualCodeType(
        for intent: INGetVisualCodeIntent,
        with completion: @escaping @Sendable (INVisualCodeTypeResolutionResult) -> Void
    ) {
        completion(.notRequired())
    }

    public func resolveVisualCodeType(for intent: INGetVisualCodeIntent) async -> INVisualCodeTypeResolutionResult {
        await awaitCompletion { resolveVisualCodeType(for: intent, with: $0) }
    }
}

/// The reply to `INGetVisualCodeIntent`, with its result code.
@available(*, deprecated)
open class INGetVisualCodeIntentResponse: INIntentResponse, @unchecked Sendable {
    var _code: INGetVisualCodeIntentResponseCode = .unspecified
    open var code: INGetVisualCodeIntentResponseCode { _code }
    var _visualCodeImage: INImage?
    open var visualCodeImage: INImage? {
        get { _visualCodeImage }
        set { _visualCodeImage = newValue }
    }

    override init() {
        super.init()
    }

    public init(code: INGetVisualCodeIntentResponseCode, userActivity: NSUserActivity?) {
        super.init()
        self._code = code
        self.userActivity = userActivity
    }
}

/// The result codes of `INGetVisualCodeIntentResponse`.
@available(*, deprecated)
public enum INGetVisualCodeIntentResponseCode: Int, @unchecked Sendable {
    case unspecified = 0
    case ready = 1
    case continueInApp = 2
    case inProgress = 3
    case success = 4
    case failure = 5
    case failureRequiringAppLaunch = 6
    case failureAppConfigurationRequired = 7
}

/// A visual code domain handling, as intents carry it.
@available(*, deprecated)
public protocol INVisualCodeDomainHandling: INGetVisualCodeIntentHandling {
}

/// The possible visual code type values.
@available(*, deprecated)
public enum INVisualCodeType: Int, @unchecked Sendable {
    case unknown = 0
    case contact = 1
    case requestPayment = 2
    case sendPayment = 3
    case transit = 4
    case bus = 5
    case subway = 6
}

/// What a handler decided about a visual code type parameter.
@available(*, deprecated)
open class INVisualCodeTypeResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedVisualCodeType: INVisualCodeType) -> Self {
        make(.success, [resolvedVisualCodeType])
    }

    open class func confirmationRequired(with visualCodeTypeToConfirm: INVisualCodeType) -> Self {
        make(.confirmationRequired, [visualCodeTypeToConfirm])
    }
}

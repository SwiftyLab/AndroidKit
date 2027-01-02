// App Intents for Android: the declarations an app writes for Siri and Shortcuts compile, and the app runs its
// intents itself (`callAsFunction()` or `perform()`), in the foreground. Android has no system that discovers
// intents or runs them, so what an intent asks of the user (a confirmation, a choice, a value) is asked in an
// alert over the app's key window; with no window it throws `AppIntentError`.

@_exported import Foundation
@_exported import FoundationNetworking
@_exported import UIKitFoundationShims

/// An action the app offers the system: its parameters are `@Parameter` properties and `perform()` does it.
/// Android never runs one; the app can still call `perform()` itself.
public protocol AppIntent: PersistentlyIdentifiable, Sendable {
    associatedtype PerformResult: IntentResult
    associatedtype SummaryContent: ParameterSummary

    static var title: LocalizedStringResource { get }
    static var description: IntentDescription? { get }
    static var openAppWhenRun: Bool { get }
    static var supportedModes: IntentModes { get }
    static var authenticationPolicy: IntentAuthenticationPolicy { get }
    static var isDiscoverable: Bool { get }
    static var allowedExecutionTargets: IntentExecutionTargets { get }
    static var parameterSummary: SummaryContent { get }

    init()
    func perform() async throws -> PerformResult
}

extension AppIntent {
    public typealias Parameter = IntentParameter
    public typealias When = ParameterSummaryWhenCondition
    public typealias Summary = IntentParameterSummary<Self>
    public typealias ExecutionTargets = IntentExecutionTargets
    public typealias Option = IntentChoiceOption

    /// The intent's type name.
    public static var persistentIdentifier: String { String(describing: Self.self) }
    public static var allowedExecutionTargets: IntentExecutionTargets { .default }

    public static var description: IntentDescription? { nil }
    public static var openAppWhenRun: Bool { false }
    public static var supportedModes: IntentModes { openAppWhenRun ? .foreground : .background }
    public static var authenticationPolicy: IntentAuthenticationPolicy { .alwaysAllowed }
    public static var isDiscoverable: Bool { true }
    public static var parameterSummary: some ParameterSummary { IntentParameterSummary<Self>() }

    /// What the intent knows of how the system runs it. On Android the app runs it, in the foreground, and
    /// there's no system to hand it on to.
    public var systemContext: IntentSystemContext { IntentSystemContext() }

    /// Records that the user did this, in `IntentDonationManager.shared`.
    @discardableResult
    public func donate() -> IntentDonationIdentifier { IntentDonationManager.shared.donate(intent: self) }

    @discardableResult
    public func donate(result: some IntentResult) -> IntentDonationIdentifier {
        IntentDonationManager.shared.donate(intent: self, result: result)
    }

    /// Runs the intent: loads its asynchronous dependencies, performs it, donates it if asked to and returns
    /// its result's value.
    public func callAsFunction(donate donateOnCompletion: Bool = true) async throws -> PerformResult.Value
    where PerformResult: ReturnsValue {
        let result = try await _run(donate: donateOnCompletion)
        guard let value = result.value else { throw AppIntentError(.noValue, dialog: nil) }
        return value
    }

    /// Runs the intent. An intent that is only a URL, a `URLRepresentableIntent` with no `perform()` of its
    /// own, has its URL opened in the app instead.
    public func callAsFunction(donate donateOnCompletion: Bool = true) async throws where PerformResult.Value == Never {
        if PerformResult.self == Never.self, let urlIntent = self as? any URLRepresentableIntent {
            try await urlIntent._openRepresentedURL()
            if donateOnCompletion { donate() }
            return
        }
        _ = try await _run(donate: donateOnCompletion)
    }

    /// Performs the intent as the current one, after loading its asynchronous dependencies.
    func _run(donate donateOnCompletion: Bool) async throws -> PerformResult {
        try await _CurrentIntent.$value.withValue(self) {
            try await _loadDependencies(of: self)
            let result = try await perform()
            if donateOnCompletion { donate(result: result) }
            return result
        }
    }

    /// Asks the user to pick one of `options`, in an alert over the app. Picking an option of style `.cancel`
    /// returns it, as on iOS; with no window to show the alert in this throws.
    public func requestChoice(between options: [IntentChoiceOption], dialog: IntentDialog? = nil) async throws
        -> IntentChoiceOption
    {
        try await _IntentPrompt.requestChoice(between: options, dialog: dialog)
    }

    /// An error that, thrown from `perform()`, asks the system to open the app and carry on there. On Android
    /// the app is already open, so it only ends `perform()`.
    public func needsToContinueInForegroundError(
        _ dialog: IntentDialog? = nil, alwaysConfirm: Bool = true
    ) -> AppIntentError {
        AppIntentError(.needsForeground, dialog: dialog)
    }

    /// Asks the system to bring the app forward. On Android the app runs its intents in the foreground, so this
    /// returns at once.
    public func continueInForeground(_ dialog: IntentDialog? = nil, alwaysConfirm: Bool = true) async throws {}

    /// Asks the user to confirm, in an alert over the app with `actionName` as its button. Declining throws
    /// `AppIntentError.UserActionRequired.confirmation`; so does having no window to show the alert in.
    public func requestConfirmation(
        conditions: ConfirmationConditions = [], actionName: ConfirmationActionName = .continue,
        dialog: IntentDialog
    ) async throws {
        try await _IntentPrompt.requestConfirmation(actionName: actionName, dialog: dialog, title: Self.title)
    }

    public func requestConfirmation() async throws {
        try await _IntentPrompt.requestConfirmation(actionName: .continue, dialog: nil, title: Self.title)
    }

    @available(*, deprecated)
    public func requestConfirmation<Result: IntentResult>(
        result: Result, confirmationActionName: ConfirmationActionName = .continue, showPrompt: Bool = true
    ) async throws {
        try await _IntentPrompt.requestConfirmation(
            actionName: confirmationActionName, dialog: (result as? any _ResultDialogReadable)?._dialog,
            title: Self.title
        )
    }

    @available(*, deprecated)
    public func requestConfirmation<Result: IntentResult>(
        output: Result, confirmationActionName: ConfirmationActionName = .continue, showPrompt: Bool = true
    ) async throws {
        try await requestConfirmation(result: output, confirmationActionName: confirmationActionName)
    }

    /// Asks the user to confirm, showing the dialog; the snippet intent isn't shown on Android.
    public func requestConfirmation<Snippet: SnippetIntent>(
        conditions: ConfirmationConditions = [], actionName: ConfirmationActionName = .continue,
        dialog: IntentDialog? = nil, showDialogAsPrompt: Bool = true, snippetIntent: Snippet
    ) async throws {
        try await _IntentPrompt.requestConfirmation(actionName: actionName, dialog: dialog, title: Self.title)
    }
}

/// An intent that can ask to finish in the app (iOS 16 to 18). See `AppIntent.needsToContinueInForegroundError`.
public protocol ForegroundContinuableIntent: AppIntent {}

extension ForegroundContinuableIntent {
    public func needsToContinueInForegroundError(
        _ dialog: IntentDialog? = nil, continuation: (@MainActor () async throws -> Void)? = nil
    ) -> AppIntentError {
        AppIntentError(.needsForeground, dialog: dialog)
    }

    /// Runs `continuation` on the main actor: on Android the app is already in the foreground.
    public func requestToContinueInForeground<ResultValue: Sendable>(
        _ dialog: IntentDialog? = nil, continuation: @MainActor () async throws -> ResultValue = { () }
    ) async throws -> ResultValue {
        try await continuation()
    }
}

/// An intent that reports its progress.
public protocol ProgressReportingIntent: AppIntent {}

extension ProgressReportingIntent {
    /// The intent's progress. Nothing observes it on Android, and each read gives a new `Progress`, so values set
    /// on it aren't kept.
    public var progress: Progress { Progress(totalUnitCount: 0) }
}

/// An intent that comes with the system, such as opening a URL.
public protocol SystemIntent: AppIntent {}

/// An intent that opens one of the app's entities or enum cases.
public protocol OpenIntent: SystemIntent {
    associatedtype Value: AppValue
    var target: Value { get set }
}

/// An intent the system can also run by opening a URL.
public protocol URLRepresentableIntent: AppIntent {
    static var urlRepresentation: IntentURLRepresentation<Self> { get }
}

/// An intent that shows a snippet view.
public protocol SnippetIntent: AppIntent where PerformResult: ShowsSnippetView {}

/// The system's intent to open a URL, which an intent hands on in its result.
public struct OpenURLIntent: SystemIntent, URLRepresentableIntent {
    public static var title: LocalizedStringResource = "Open URL"
    public static var urlRepresentation: IntentURLRepresentation<OpenURLIntent> { "\(\.$url)" }

    @IntentParameter(title: "URL")
    public var url: URL

    public init() {}

    public init(_ url: URL) {
        self.url = url
    }

    public typealias PerformResult = IntentResultContainer<Never, Never, Never, Never>
    public typealias SummaryContent = IntentParameterSummary<OpenURLIntent>

    public static var parameterSummary: IntentParameterSummary<OpenURLIntent> { IntentParameterSummary() }

    /// Opens `url` with `UIApplication.open`, which on Android starts the app that handles it.
    public func perform() async throws -> IntentResultContainer<Never, Never, Never, Never> {
        let url = url
        let opened = await _IntentPrompt.open(url)
        guard opened else { throw AppIntentError.Unrecoverable.notAllowed }
        return .result()
    }
}

/// The ways the system can run an intent: in the background, in the foreground, or both.
public struct IntentModes: OptionSet, Hashable, Sendable {
    public let rawValue: Int

    public init(rawValue: Int) {
        self.rawValue = rawValue
    }

    public static var background: IntentModes { IntentModes(rawValue: 1 << 0) }
    public static var foreground: IntentModes { foreground(.immediate) }

    public static func foreground(_ foregroundMode: ForegroundMode) -> IntentModes {
        IntentModes(rawValue: foregroundMode.rawValue)
    }

    /// When a foreground intent brings the app forward.
    public struct ForegroundMode: Hashable, Sendable {
        let rawValue: Int
        public static var immediate: ForegroundMode { ForegroundMode(rawValue: 1 << 1) }
        public static var deferred: ForegroundMode { ForegroundMode(rawValue: 1 << 2) }
        public static var dynamic: ForegroundMode { ForegroundMode(rawValue: 1 << 3) }
    }

    /// The mode an intent is running in.
    public struct Current: Hashable, Sendable, CustomDebugStringConvertible {
        let isForeground: Bool
        public static var background: Current { Current(isForeground: false) }
        public static var foreground: Current { Current(isForeground: true) }

        /// Whether the system could bring the app forward: never on Android.
        public var canContinueInForeground: Bool { false }

        public var debugDescription: String { isForeground ? "foreground" : "background" }
    }
}

/// What the device has to be for an intent to run.
public enum IntentAuthenticationPolicy: Hashable, Sendable {
    case alwaysAllowed
    case requiresAuthentication
    case requiresLocalDeviceAuthentication
}

/// How the system runs the current intent.
public struct IntentSystemContext: Sendable {
    public var preciseTimestamp: Date? { nil }
    public var isVoiceOnly: Bool { false }
    public var locale: Locale { .current }
    /// Always `.foreground` on Android, where the app itself runs intents.
    public var currentMode: IntentModes.Current { .foreground }
}

/// An intent's description in Shortcuts.
public struct IntentDescription: ExpressibleByStringLiteral, Sendable {
    public var descriptionText: LocalizedStringResource
    public var categoryName: LocalizedStringResource?
    public var searchKeywords: [LocalizedStringResource]
    public var resultValueName: LocalizedStringResource?

    public init(
        _ descriptionText: LocalizedStringResource, categoryName: LocalizedStringResource? = nil,
        searchKeywords: [LocalizedStringResource] = [], resultValueName: LocalizedStringResource?
    ) {
        self.descriptionText = descriptionText
        self.categoryName = categoryName
        self.searchKeywords = searchKeywords
        self.resultValueName = resultValueName
    }

    public init(
        _ descriptionText: LocalizedStringResource, categoryName: LocalizedStringResource? = nil,
        searchKeywords: [LocalizedStringResource] = []
    ) {
        self.init(descriptionText, categoryName: categoryName, searchKeywords: searchKeywords, resultValueName: nil)
    }

    public init(stringLiteral value: String) {
        self.init(LocalizedStringResource(stringLiteral: value))
    }
}

/// Identifies a donation in `IntentDonationManager`.
public struct IntentDonationIdentifier: Hashable, Sendable, Codable {
    let uuid: UUID

    init() {
        uuid = UUID()
    }
}

/// The button title of a confirmation prompt.
public struct ConfirmationActionName: Hashable, Sendable {
    let name: String
    private var acceptLabel: String?
    private var denyLabelText: String?
    private var destructive = false

    init(name: String) {
        self.name = name
    }

    /// An action with the app's own button titles.
    public static func custom(
        acceptLabel: LocalizedStringResource, acceptAlternatives: [LocalizedStringResource],
        denyLabel: LocalizedStringResource, denyAlternatives: [LocalizedStringResource], destructive: Bool = false
    ) -> ConfirmationActionName {
        var action = ConfirmationActionName(name: "custom")
        action.acceptLabel = String(localized: acceptLabel)
        action.denyLabelText = String(localized: denyLabel)
        action.destructive = destructive
        return action
    }

    /// The confirming button's title: the custom label, or the action's name in words ("Turn On" for turnOn).
    var label: String {
        if let acceptLabel { return acceptLabel }
        let words = name.reduce(into: "") { text, character in
            if character.isUppercase { text += " " }
            text.append(character)
        }
        return words.prefix(1).uppercased() + words.dropFirst()
    }

    var denyLabel: String? { denyLabelText }
    var isDestructive: Bool { destructive }

    public static var add: Self { Self(name: "add") }
    public static var addData: Self { Self(name: "addData") }
    public static var book: Self { Self(name: "book") }
    public static var buy: Self { Self(name: "buy") }
    public static var call: Self { Self(name: "call") }
    public static var checkIn: Self { Self(name: "checkIn") }
    public static var `continue`: Self { Self(name: "continue") }
    public static var create: Self { Self(name: "create") }
    public static var `do`: Self { Self(name: "do") }
    public static var download: Self { Self(name: "download") }
    public static var filter: Self { Self(name: "filter") }
    public static var find: Self { Self(name: "find") }
    public static var get: Self { Self(name: "get") }
    public static var go: Self { Self(name: "go") }
    public static var log: Self { Self(name: "log") }
    public static var open: Self { Self(name: "open") }
    public static var order: Self { Self(name: "order") }
    public static var pay: Self { Self(name: "pay") }
    public static var play: Self { Self(name: "play") }
    public static var playSound: Self { Self(name: "playSound") }
    public static var post: Self { Self(name: "post") }
    public static var request: Self { Self(name: "request") }
    public static var run: Self { Self(name: "run") }
    public static var search: Self { Self(name: "search") }
    public static var send: Self { Self(name: "send") }
    public static var set: Self { Self(name: "set") }
    public static var share: Self { Self(name: "share") }
    public static var start: Self { Self(name: "start") }
    public static var startNavigation: Self { Self(name: "startNavigation") }
    public static var toggle: Self { Self(name: "toggle") }
    public static var turnOff: Self { Self(name: "turnOff") }
    public static var turnOn: Self { Self(name: "turnOn") }
    public static var view: Self { Self(name: "view") }
}

/// When the system asks for confirmation even though the intent didn't.
public struct ConfirmationConditions: OptionSet, Hashable, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let lowConfidenceSource = ConfirmationConditions(rawValue: 1 << 0)
}

/// An error from App Intents: one of the predefined kinds (`UserActionRequired`, `PermissionRequired`,
/// `Unrecoverable`), one with the app's own description, or one a request to the user ends with on Android.
public struct AppIntentError: Error, Sendable, Equatable, CustomStringConvertible, CustomLocalizedStringResourceConvertible {
    enum Reason: Hashable, Sendable {
        case restartPerform
        case needsForeground
        case noSystemPrompt
        case needsValue
        case invalidValue
        case outOfRange
        case userCancelled
        case notPerformable
        case noValue
        case predefined(String)
        case custom
    }

    let reason: Reason
    /// The dialog the request would have shown.
    public let dialog: IntentDialog?
    private let customDescription: LocalizedStringResource?

    init(_ reason: Reason, dialog: IntentDialog?, description: LocalizedStringResource? = nil) {
        self.reason = reason
        self.dialog = dialog
        customDescription = description
    }

    /// An error with the app's own description.
    public init(description: LocalizedStringResource) {
        self.init(.custom, dialog: nil, description: description)
    }

    /// A predefined error, with the app's description of it.
    public init(predefinedError: AppIntentError, description: LocalizedStringResource) {
        self.init(predefinedError.reason, dialog: predefinedError.dialog, description: description)
    }

    /// An error with `error`'s description.
    public init(wrapping error: some CustomLocalizedStringResourceConvertible & Error) {
        self.init(description: error.localizedStringResource)
    }

    public init(wrapping convertible: some CustomAppIntentErrorConvertible) {
        self = convertible.appIntentError
    }

    /// Asks the system to run `perform()` again.
    public static var restartPerform: AppIntentError { AppIntentError(.restartPerform, dialog: nil) }

    /// Errors that ask the user to do something first.
    public enum UserActionRequired {
        public static let signin = AppIntentError(.predefined("signin"), dialog: nil)
        public static let accountSetup = AppIntentError(.predefined("accountSetup"), dialog: nil)
        /// Also what declining a confirmation throws.
        public static let confirmation = AppIntentError(.userCancelled, dialog: nil)
    }

    /// Errors that ask for a permission.
    public enum PermissionRequired {
        public static let siri = AppIntentError(.predefined("siri"), dialog: nil)
        public static let localNetwork = AppIntentError(.predefined("localNetwork"), dialog: nil)
        public static let bluetooth = AppIntentError(.predefined("bluetooth"), dialog: nil)
        public static let photos = AppIntentError(.predefined("photos"), dialog: nil)
        public static let contacts = AppIntentError(.predefined("contacts"), dialog: nil)

        public static func location(precise: Bool = false) -> AppIntentError {
            AppIntentError(.predefined(precise ? "preciseLocation" : "location"), dialog: nil)
        }
    }

    /// Errors that end the intent for good.
    public enum Unrecoverable {
        public static let networkFailure = AppIntentError(.predefined("networkFailure"), dialog: nil)
        public static let partialFailure = AppIntentError(.predefined("partialFailure"), dialog: nil)
        public static let notAllowed = AppIntentError(.predefined("notAllowed"), dialog: nil)
        @available(*, deprecated)
        public static let unknown = AppIntentError(.predefined("unknown"), dialog: nil)
        public static let unsupportedOnDevice = AppIntentError(.predefined("unsupportedOnDevice"), dialog: nil)
        public static let featureCurrentlyRestricted = AppIntentError(.predefined("featureCurrentlyRestricted"), dialog: nil)
        public static let entityNotFound = AppIntentError(.predefined("entityNotFound"), dialog: nil)
    }

    public var description: String {
        if let customDescription { return String(localized: customDescription) }
        switch reason {
        case .restartPerform: return "AppIntentError.restartPerform"
        case .needsForeground: return "AppIntentError: the intent asked to continue in the app"
        case .noSystemPrompt: return "AppIntentError: there's no window to ask the user in"
        case .needsValue: return "AppIntentError: a parameter needs a value"
        case .invalidValue: return "AppIntentError: the value isn't valid"
        case .outOfRange: return "AppIntentError: the value is outside the parameter's range"
        case .userCancelled: return "AppIntentError: the user cancelled"
        case .notPerformable: return "AppIntentError: a configuration intent isn't performed"
        case .noValue: return "AppIntentError: the result has no value"
        case .predefined(let name): return "AppIntentError.\(name)"
        case .custom: return "AppIntentError"
        }
    }

    public var localizedDescription: String { String(localized: localizedStringResource) }

    public var localizedStringResource: LocalizedStringResource {
        customDescription ?? dialog?.full ?? LocalizedStringResource(String.LocalizationValue(description))
    }

    /// Errors are equal when they're of the same kind.
    public static func == (lhs: AppIntentError, rhs: AppIntentError) -> Bool { lhs.reason == rhs.reason }

    /// Whether `error` is one of these, of the same kind, e.g. to tell a continue-in-app request apart.
    public static func ~= (pattern: AppIntentError, error: any Error) -> Bool {
        (error as? AppIntentError)?.reason == pattern.reason
    }
}

extension Never: AppIntent {
    public typealias PerformResult = Never
    public typealias SummaryContent = Never
    public static var title: LocalizedStringResource { "" }
    public static var parameterSummary: Never { fatalError("Never has no values") }
    public init() { fatalError("Never has no values") }
    public func perform() async throws -> Never { switch self {} }
}

extension Never: IntentResult {
    public typealias Value = Never
    public typealias Snippet = Never
    public typealias Dialog = Never
    public typealias OpensAppIntent = Never
    public var value: Never? { switch self {} }
}

extension Never: ParameterSummary {
    public typealias Intent = Never
}

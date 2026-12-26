// What `perform()` returns: a value, a dialog, an intent to run next or a snippet, combined in
// `IntentResultContainer`, which the static `.result(...)` functions build.

/// The result of an intent. Its associated types say what it carries; each is `Never` when it carries none.
public protocol IntentResult: Sendable {
    associatedtype Value: _IntentValue = Never
    associatedtype Snippet = Never
    associatedtype Dialog = Never
    associatedtype OpensAppIntent: AppIntent = Never

    var value: Value? { get }
}

/// A result with a value for the next action in a shortcut.
public protocol ReturnsValue<Value>: IntentResult {}

/// A result that runs another intent once this one finishes.
public protocol OpensIntent: IntentResult {}

/// A result with a dialog for the system to show or speak.
public protocol ProvidesDialog: IntentResult where Dialog == IntentDialog {}

/// A result with a SwiftUI view for the system to show. A result with no snippet is one too, as on iOS, where
/// `Never` is a view.
public protocol ShowsSnippetView: IntentResult where Snippet: _SnippetViewContent {}

/// What a snippet view result can hold: a view, or none (`Never`). It stands in for SwiftUI's `View`, which
/// AppIntents doesn't depend on.
public protocol _SnippetViewContent {}

extension Never: _SnippetViewContent {}

/// A result that shows another intent's snippet.
public protocol ShowsSnippetIntent: IntentResult where Snippet == _SnippetIntentContainer {}

/// The snippet view of a result, type-erased. Holds the view as `Any`; nothing shows it on Android.
public struct _SnippetViewContainer: @unchecked Sendable {
    public let view: Any
    public init(_ view: Any) { self.view = view }
}

extension _SnippetViewContainer: _SnippetViewContent {}

/// The snippet intent of a result, type-erased.
public struct _SnippetIntentContainer: @unchecked Sendable {
    public let intent: any SnippetIntent
    public init(_ intent: any SnippetIntent) { self.intent = intent }
}

/// The intent result `.result(...)` builds. Its parts are kept, so tests can read what `perform()` returned.
public struct IntentResultContainer<Value: _IntentValue, OpensAppIntent: AppIntent, Snippet, Dialog>: IntentResult,
    @unchecked Sendable
{
    public var value: Value?
    public var dialog: IntentDialog?
    /// The intent to run next, when its type is part of the result's.
    public var opensIntent: OpensAppIntent?
    public var activityIdentifier: String?
    /// The intent to run next, whatever its type.
    public var nextIntent: (any AppIntent)?
    public var snippetView: _SnippetViewContainer?
    public var snippetIntent: _SnippetIntentContainer?
    /// The intent a result's action button runs (a Live Activity's or a snippet's button).
    public var actionButtonIntent: (any AppIntent)?

    init(
        value: Value? = nil, dialog: IntentDialog? = nil, opensIntent: OpensAppIntent? = nil,
        nextIntent: (any AppIntent)? = nil, snippetView: _SnippetViewContainer? = nil,
        snippetIntent: _SnippetIntentContainer? = nil
    ) {
        self.value = value
        self.dialog = dialog
        self.opensIntent = opensIntent
        self.nextIntent = nextIntent ?? opensIntent
        self.snippetView = snippetView
        self.snippetIntent = snippetIntent
    }
}

extension IntentResultContainer: ReturnsValue {}
extension IntentResultContainer: OpensIntent {}
extension IntentResultContainer: ProvidesDialog where Dialog == IntentDialog {}
extension IntentResultContainer: ShowsSnippetView where Snippet: _SnippetViewContent {}
extension IntentResultContainer: ShowsSnippetIntent where Snippet == _SnippetIntentContainer {}

extension IntentResult {
    public static func result() -> Self where Self == IntentResultContainer<Never, Never, Never, Never> {
        .init()
    }

    public static func result<Value: _IntentValue>(value: Value) -> Self
    where Self == IntentResultContainer<Value, Never, Never, Never> {
        .init(value: value)
    }

    @_disfavoredOverload
    public static func result<OpensAppIntent: AppIntent>(opensIntent: OpensAppIntent) -> Self
    where Self == IntentResultContainer<Never, OpensAppIntent, Never, Never> {
        .init(opensIntent: opensIntent)
    }

    public static func result(opensIntent: some AppIntent) -> Self
    where Self == IntentResultContainer<Never, Never, Never, Never> {
        .init(nextIntent: opensIntent)
    }

    public static func result(dialog: IntentDialog) -> Self
    where Self == IntentResultContainer<Never, Never, Never, IntentDialog> {
        .init(dialog: dialog)
    }

    @_disfavoredOverload
    public static func result<Value: _IntentValue, OpensAppIntent: AppIntent>(
        value: Value, opensIntent: OpensAppIntent
    ) -> Self where Self == IntentResultContainer<Value, OpensAppIntent, Never, Never> {
        .init(value: value, opensIntent: opensIntent)
    }

    public static func result<Value: _IntentValue>(value: Value, opensIntent: some AppIntent) -> Self
    where Self == IntentResultContainer<Value, Never, Never, Never> {
        .init(value: value, nextIntent: opensIntent)
    }

    public static func result<Value: _IntentValue>(value: Value, dialog: IntentDialog) -> Self
    where Self == IntentResultContainer<Value, Never, Never, IntentDialog> {
        .init(value: value, dialog: dialog)
    }

    @_disfavoredOverload
    public static func result<Value: _IntentValue, OpensAppIntent: AppIntent>(
        value: Value, opensIntent: OpensAppIntent, dialog: IntentDialog
    ) -> Self where Self == IntentResultContainer<Value, OpensAppIntent, Never, IntentDialog> {
        .init(value: value, dialog: dialog, opensIntent: opensIntent)
    }

    public static func result<Value: _IntentValue>(
        value: Value, opensIntent: some AppIntent, dialog: IntentDialog
    ) -> Self where Self == IntentResultContainer<Value, Never, Never, IntentDialog> {
        .init(value: value, dialog: dialog, nextIntent: opensIntent)
    }

    @_disfavoredOverload
    public static func result<OpensAppIntent: AppIntent>(opensIntent: OpensAppIntent, dialog: IntentDialog) -> Self
    where Self == IntentResultContainer<Never, OpensAppIntent, Never, IntentDialog> {
        .init(dialog: dialog, opensIntent: opensIntent)
    }

    public static func result(opensIntent: some AppIntent, dialog: IntentDialog) -> Self
    where Self == IntentResultContainer<Never, Never, Never, IntentDialog> {
        .init(dialog: dialog, nextIntent: opensIntent)
    }

    public static func result(snippetIntent: some SnippetIntent) -> Self
    where Self == IntentResultContainer<Never, Never, _SnippetIntentContainer, Never> {
        .init(snippetIntent: _SnippetIntentContainer(snippetIntent))
    }

    public static func result(dialog: IntentDialog, snippetIntent: some SnippetIntent) -> Self
    where Self == IntentResultContainer<Never, Never, _SnippetIntentContainer, IntentDialog> {
        .init(dialog: dialog, snippetIntent: _SnippetIntentContainer(snippetIntent))
    }

    public static func result<Value: _IntentValue>(value: Value, snippetIntent: some SnippetIntent) -> Self
    where Self == IntentResultContainer<Value, Never, _SnippetIntentContainer, Never> {
        .init(value: value, snippetIntent: _SnippetIntentContainer(snippetIntent))
    }

    public static func result<Value: _IntentValue>(
        value: Value, dialog: IntentDialog, snippetIntent: some SnippetIntent = EmptySnippetIntent()
    ) -> Self where Self == IntentResultContainer<Value, Never, _SnippetIntentContainer, IntentDialog> {
        .init(value: value, dialog: dialog, snippetIntent: _SnippetIntentContainer(snippetIntent))
    }

    public static func result(
        opensIntent: some AppIntent, snippetIntent: some SnippetIntent = EmptySnippetIntent()
    ) -> Self where Self == IntentResultContainer<Never, Never, _SnippetIntentContainer, Never> {
        .init(nextIntent: opensIntent, snippetIntent: _SnippetIntentContainer(snippetIntent))
    }

    public static func result(
        opensIntent: some AppIntent, dialog: IntentDialog, snippetIntent: some SnippetIntent = EmptySnippetIntent()
    ) -> Self where Self == IntentResultContainer<Never, Never, _SnippetIntentContainer, IntentDialog> {
        .init(dialog: dialog, nextIntent: opensIntent, snippetIntent: _SnippetIntentContainer(snippetIntent))
    }

    public static func result<Value: _IntentValue>(
        value: Value, opensIntent: some AppIntent, snippetIntent: some SnippetIntent = EmptySnippetIntent()
    ) -> Self where Self == IntentResultContainer<Value, Never, _SnippetIntentContainer, Never> {
        .init(value: value, nextIntent: opensIntent, snippetIntent: _SnippetIntentContainer(snippetIntent))
    }

    public static func result<Value: _IntentValue>(
        value: Value, opensIntent: some AppIntent, dialog: IntentDialog,
        snippetIntent: some SnippetIntent = EmptySnippetIntent()
    ) -> Self where Self == IntentResultContainer<Value, Never, _SnippetIntentContainer, IntentDialog> {
        .init(value: value, dialog: dialog, nextIntent: opensIntent, snippetIntent: _SnippetIntentContainer(snippetIntent))
    }

    // MARK: Action buttons

    public static func result<Intent: AppIntent>(actionButtonIntent: Intent) -> Self
    where Self == IntentResultContainer<Never, Never, Never, Never> {
        .withActionButton(.init(), actionButtonIntent, activityIdentifier: nil)
    }

    public static func result<Intent: AppIntent>(actionButtonIntent: Intent, dialog: IntentDialog) -> Self
    where Self == IntentResultContainer<Never, Never, Never, IntentDialog> {
        .withActionButton(.init(dialog: dialog), actionButtonIntent, activityIdentifier: nil)
    }

    public static func result<Intent: AppIntent>(actionButtonIntent: Intent, activityIdentifier: String) -> Self
    where Self == IntentResultContainer<Never, Never, Never, Never> {
        .withActionButton(.init(), actionButtonIntent, activityIdentifier: activityIdentifier)
    }

    public static func result<Intent: AppIntent>(
        actionButtonIntent: Intent, activityIdentifier: String, dialog: IntentDialog
    ) -> Self where Self == IntentResultContainer<Never, Never, Never, IntentDialog> {
        .withActionButton(.init(dialog: dialog), actionButtonIntent, activityIdentifier: activityIdentifier)
    }

    public static func result<Value: _IntentValue, Intent: AppIntent>(value: Value, actionButtonIntent: Intent) -> Self
    where Self == IntentResultContainer<Value, Never, Never, Never> {
        .withActionButton(.init(value: value), actionButtonIntent, activityIdentifier: nil)
    }

    public static func result<Value: _IntentValue, Intent: AppIntent>(
        value: Value, actionButtonIntent: Intent, dialog: IntentDialog
    ) -> Self where Self == IntentResultContainer<Value, Never, Never, IntentDialog> {
        .withActionButton(.init(value: value, dialog: dialog), actionButtonIntent, activityIdentifier: nil)
    }

    public static func result<Value: _IntentValue, Intent: AppIntent>(
        value: Value, actionButtonIntent: Intent, activityIdentifier: String
    ) -> Self where Self == IntentResultContainer<Value, Never, Never, Never> {
        .withActionButton(.init(value: value), actionButtonIntent, activityIdentifier: activityIdentifier)
    }

    public static func result<Value: _IntentValue, Intent: AppIntent>(
        value: Value, actionButtonIntent: Intent, activityIdentifier: String, dialog: IntentDialog
    ) -> Self where Self == IntentResultContainer<Value, Never, Never, IntentDialog> {
        .withActionButton(.init(value: value, dialog: dialog), actionButtonIntent, activityIdentifier: activityIdentifier)
    }
}

extension IntentResultContainer {
    /// `result` with its action button's intent, and the Live Activity it's for.
    static func withActionButton(_ result: Self, _ intent: some AppIntent, activityIdentifier: String?) -> Self {
        var result = result
        result.actionButtonIntent = intent
        result.activityIdentifier = activityIdentifier
        return result
    }
}

/// What the system shows or says to the user: a full form, and a shorter one for when a snippet is shown too.
public struct IntentDialog: ExpressibleByStringInterpolation, Sendable {
    public typealias StringInterpolation = String.LocalizationValue.StringInterpolation

    public var full: LocalizedStringResource
    public var supporting: LocalizedStringResource?
    public var systemImageName: String?

    public init(_ string: LocalizedStringResource) {
        full = string
    }

    public init(full: LocalizedStringResource, supporting: LocalizedStringResource) {
        self.full = full
        self.supporting = supporting
    }

    public init(full: LocalizedStringResource, systemImageName: String) {
        self.full = full
        self.systemImageName = systemImageName
    }

    public init(full: LocalizedStringResource, supporting: LocalizedStringResource, systemImageName: String) {
        self.full = full
        self.supporting = supporting
        self.systemImageName = systemImageName
    }

    public init(stringLiteral value: String) {
        self.init(LocalizedStringResource(stringLiteral: value))
    }

    public init(stringInterpolation: String.LocalizationValue.StringInterpolation) {
        self.init(LocalizedStringResource(stringInterpolation: stringInterpolation))
    }
}

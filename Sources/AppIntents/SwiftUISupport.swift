// The App Intents API that takes SwiftUI views: results with a snippet view, and confirmation with one.
//
// The disfavored forms below take a view of any type, and a plain closure where iOS takes a `@ViewBuilder` one; a
// closure that returns one view, as most do, compiles unchanged. They're kept for code shared with targets that
// don't import SwiftUI. AppIntents' target depends on AndroidKit's SwiftUI (see docs/frameworks/app-extensions.md), so
// the `View` and `@ViewBuilder` forms after them are built too and win over these, and closures with several statements
// or `if`s work.

extension IntentResult {
    @_disfavoredOverload
    public static func result<Content>(view: Content) -> Self
    where Self == IntentResultContainer<Never, Never, _SnippetViewContainer, Never> {
        .init(snippetView: _SnippetViewContainer(view))
    }

    // Not disfavored: it has to beat the `view:` form for a trailing closure, which would take the closure as
    // the view. The `@ViewBuilder` form below still wins, as its `Content` is constrained.
    public static func result<Content>(view: () -> Content) -> Self
    where Self == IntentResultContainer<Never, Never, _SnippetViewContainer, Never> {
        .init(snippetView: _SnippetViewContainer(view()))
    }

    @_disfavoredOverload
    public static func result<Content>(dialog: IntentDialog, view: Content) -> Self
    where Self == IntentResultContainer<Never, Never, _SnippetViewContainer, IntentDialog> {
        .init(dialog: dialog, snippetView: _SnippetViewContainer(view))
    }

    // Not disfavored: it has to beat the `view:` form for a trailing closure, which would take the closure as
    // the view. The `@ViewBuilder` form below still wins, as its `Content` is constrained.
    public static func result<Content>(dialog: IntentDialog, content: () -> Content) -> Self
    where Self == IntentResultContainer<Never, Never, _SnippetViewContainer, IntentDialog> {
        .init(dialog: dialog, snippetView: _SnippetViewContainer(content()))
    }

    @_disfavoredOverload
    public static func result<Value: _IntentValue, Content>(value: Value, dialog: IntentDialog, view: Content) -> Self
    where Self == IntentResultContainer<Value, Never, _SnippetViewContainer, IntentDialog> {
        .init(value: value, dialog: dialog, snippetView: _SnippetViewContainer(view))
    }

    @_disfavoredOverload
    public static func result<Value: _IntentValue, Content>(value: Value, view: Content) -> Self
    where Self == IntentResultContainer<Value, Never, _SnippetViewContainer, Never> {
        .init(value: value, snippetView: _SnippetViewContainer(view))
    }
}

extension AppIntent {
    /// Asks the user to confirm in an alert over the key window. The alert shows the dialog, not `content`, and
    /// throws when there's no window or the user cancels.
    @_disfavoredOverload
    public func requestConfirmation<Content>(
        conditions: ConfirmationConditions = [], actionName: ConfirmationActionName = .continue,
        dialog: IntentDialog? = nil, showDialogAsPrompt: Bool = true, content: () -> Content
    ) async throws {
        try await _IntentPrompt.requestConfirmation(actionName: actionName, dialog: dialog, title: Self.title)
    }
}

#if canImport(SwiftUI)
import SwiftUI

extension IntentResult {
    public static func result<Content: View>(@ViewBuilder view: () -> Content) -> Self
    where Self == IntentResultContainer<Never, Never, _SnippetViewContainer, Never> {
        .init(snippetView: _SnippetViewContainer(view()))
    }

    public static func result<Content: View>(view: Content) -> Self
    where Self == IntentResultContainer<Never, Never, _SnippetViewContainer, Never> {
        .init(snippetView: _SnippetViewContainer(view))
    }

    public static func result<Content: View>(dialog: IntentDialog, view: Content) -> Self
    where Self == IntentResultContainer<Never, Never, _SnippetViewContainer, IntentDialog> {
        .init(dialog: dialog, snippetView: _SnippetViewContainer(view))
    }

    public static func result<Content: View>(dialog: IntentDialog, @ViewBuilder content: () -> Content) -> Self
    where Self == IntentResultContainer<Never, Never, _SnippetViewContainer, IntentDialog> {
        .init(dialog: dialog, snippetView: _SnippetViewContainer(content()))
    }

    public static func result<Value: _IntentValue, Content: View>(value: Value, dialog: IntentDialog, view: Content)
        -> Self where Self == IntentResultContainer<Value, Never, _SnippetViewContainer, IntentDialog>
    {
        .init(value: value, dialog: dialog, snippetView: _SnippetViewContainer(view))
    }

    public static func result<Value: _IntentValue, Content: View>(value: Value, view: Content) -> Self
    where Self == IntentResultContainer<Value, Never, _SnippetViewContainer, Never> {
        .init(value: value, snippetView: _SnippetViewContainer(view))
    }
}

extension AppIntent {
    /// Asks the user to confirm in an alert over the key window. The alert shows the dialog, not `content`, and
    /// throws when there's no window or the user cancels.
    public func requestConfirmation<Content: View>(
        conditions: ConfirmationConditions = [], actionName: ConfirmationActionName = .continue,
        dialog: IntentDialog? = nil, showDialogAsPrompt: Bool = true, @ViewBuilder content: () -> Content
    ) async throws {
        try await _IntentPrompt.requestConfirmation(actionName: actionName, dialog: dialog, title: Self.title)
    }
}
#endif

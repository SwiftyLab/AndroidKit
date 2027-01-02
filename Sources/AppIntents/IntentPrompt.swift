// The requests an intent makes of the user (a value, a choice, a confirmation). On iOS the system asks; on
// Android the app runs its intents itself, in the foreground, so they're asked in a `UIAlertController` over
// the app's key window. With no window to show it in (a test, or before the app has launched) the request
// throws `AppIntentError`, as it did before there was a prompt.

import UIKit

@MainActor
enum _IntentPrompt {
    /// The topmost view controller of the key window, to present a prompt from.
    static func presenter() -> UIViewController? {
        guard let app = UIApplication._running else { return nil }
        var controller = (app.keyWindow ?? app.windows.first { !$0.isHidden })?.rootViewController
        while let presented = controller?.presentedViewController, presented !== controller { controller = presented }
        return controller
    }

    /// Text for a value in a prompt: its display representation, or its description.
    nonisolated static func label(for value: Any) -> String {
        if let value = value as? any InstanceDisplayRepresentable { return String(localized: value.displayRepresentation.title) }
        if let value = value as? any CustomLocalizedStringResourceConvertible {
            return String(localized: value.localizedStringResource)
        }
        return String(describing: value)
    }

    static func text(_ resource: LocalizedStringResource?) -> String? { resource.map { String(localized: $0) } }

    /// Shows an alert with `actions` (title, style, result) and a cancel button, and returns the picked result.
    /// Cancelling throws `AppIntentError.UserActionRequired.confirmation`'s kind of error: the user declined.
    static func present<Result>(
        title: String?, message: String?, style: UIAlertController.Style = .alert,
        actions: [(String, UIAlertAction.Style, Result)], cancelTitle: String? = "Cancel",
        textField: ((UITextField) -> Void)? = nil, failure: AppIntentError,
        transform: ((UIAlertController, Result) -> Result?)? = nil
    ) async throws -> Result {
        guard let presenter = presenter() else { throw failure }
        return try await withCheckedThrowingContinuation { continuation in
            let alert = UIAlertController(title: title, message: message, preferredStyle: style)
            if let textField { alert.addTextField(configurationHandler: textField) }
            for (actionTitle, actionStyle, result) in actions {
                alert.addAction(UIAlertAction(title: actionTitle, style: actionStyle) { [weak alert] _ in
                    if let transform, let alert {
                        if let value = transform(alert, result) {
                            continuation.resume(returning: value)
                        } else {
                            continuation.resume(throwing: AppIntentError(.invalidValue, dialog: nil))
                        }
                    } else {
                        continuation.resume(returning: result)
                    }
                })
            }
            if let cancelTitle {
                alert.addAction(UIAlertAction(title: cancelTitle, style: .cancel) { _ in
                    continuation.resume(throwing: AppIntentError(.userCancelled, dialog: nil))
                })
            }
            presenter.present(alert, animated: true)
        }
    }

    static func choose<Value>(among items: [Value], title: LocalizedStringResource, dialog: IntentDialog?)
        async throws -> Value
    {
        try await present(
            title: text(dialog?.full) ?? text(title), message: nil, style: .actionSheet,
            actions: items.map { (label(for: $0), .default, $0) },
            failure: AppIntentError(.needsValue, dialog: dialog)
        )
    }

    static func confirm<Value>(item: Value, title: LocalizedStringResource, dialog: IntentDialog?) async throws -> Bool {
        do {
            return try await present(
                title: text(dialog?.full) ?? label(for: item), message: dialog == nil ? nil : label(for: item),
                actions: [("Yes", .default, true), ("No", .cancel, false)], cancelTitle: nil,
                failure: AppIntentError(.noSystemPrompt, dialog: dialog)
            )
        }
    }

    /// Asks for a value typed in, for text, numbers and URLs, or picked, for Booleans and enums.
    static func requestValue<Value>(
        _ type: Value.Type, title: LocalizedStringResource, dialog: IntentDialog?, options: _ParameterOptions
    ) async throws -> Value {
        let failure = AppIntentError(.needsValue, dialog: dialog)
        let heading = text(dialog?.full) ?? text(title)
        if Value.self == Bool.self {
            let names: Bool.IntentDisplayName? = options.value(for: "displayName")
            let yes = text(names?.true) ?? "Yes", no = text(names?.false) ?? "No"
            return try await present(
                title: heading, message: nil, actions: [(yes, .default, true as! Value), (no, .default, false as! Value)],
                failure: failure
            )
        }
        if let enumType = Value.self as? any (AppEnum & CaseIterable).Type {
            let cases = enumType._anyAllCases.compactMap { $0 as? Value }
            return try await choose(among: cases, title: title, dialog: dialog)
        }
        let parse: (String) -> Value?
        switch Value.self {
        case is String.Type: parse = { $0 as? Value }
        case is Int.Type: parse = { Int($0.trimmingCharacters(in: .whitespaces)) as? Value }
        case is Double.Type: parse = { Double($0.trimmingCharacters(in: .whitespaces)) as? Value }
        case is URL.Type: parse = { URL(string: $0.trimmingCharacters(in: .whitespaces)) as? Value }
        case is AttributedString.Type: parse = { AttributedString($0) as? Value }
        default: throw failure
        }
        let isNumber = Value.self == Int.self || Value.self == Double.self
        let inputOptions: String.IntentInputOptions? = options.value(for: "inputOptions")
        // The text is read when OK is tapped; the placeholder result is replaced by `transform`.
        return try await present(
            title: heading, message: nil, actions: [("OK", .default, Optional<Value>.none)],
            textField: { field in
                field.placeholder = String(localized: title)
                if isNumber { field.keyboardType = .decimalPad }
                if let inputOptions {
                    field.autocorrectionType = inputOptions.autocorrect ? .yes : .no
                    if inputOptions.keyboardType == .URL { field.keyboardType = .URL }
                    if inputOptions.keyboardType == .numberPad { field.keyboardType = .numberPad }
                }
            },
            failure: failure,
            transform: { alert, _ in
                let entered = alert.textFields?.first?.text ?? ""
                return entered.isEmpty ? nil : parse(entered).map { .some($0) }
            }
        ) ?? { throw AppIntentError(.invalidValue, dialog: dialog) }()
    }
}

extension _IntentPrompt {
    /// Asks to confirm, with the action's name as the button; declining throws.
    static func requestConfirmation(
        actionName: ConfirmationActionName, dialog: IntentDialog?, title: LocalizedStringResource
    ) async throws {
        _ = try await present(
            title: text(dialog?.full) ?? text(title), message: text(dialog?.supporting),
            actions: [(actionName.label, actionName.isDestructive ? .destructive : .default, ())],
            cancelTitle: actionName.denyLabel ?? "Cancel",
            failure: AppIntentError(.noSystemPrompt, dialog: dialog)
        )
    }

    /// Asks to pick an option. An option of style `.cancel` becomes the alert's cancel button, and is returned.
    static func requestChoice(between options: [IntentChoiceOption], dialog: IntentDialog?) async throws
        -> IntentChoiceOption
    {
        let cancel = options.first { $0.style == .cancel }
        let actions: [(String, UIAlertAction.Style, IntentChoiceOption)] = options.filter { $0.style != .cancel }.map {
            (String(localized: $0.title), $0.style == .destructive ? .destructive : .default, $0)
        }
        guard let cancel else {
            return try await present(
                title: text(dialog?.full), message: text(dialog?.supporting), actions: actions, cancelTitle: nil,
                failure: AppIntentError(.noSystemPrompt, dialog: dialog)
            )
        }
        do {
            return try await present(
                title: text(dialog?.full), message: text(dialog?.supporting), actions: actions,
                cancelTitle: String(localized: cancel.title), failure: AppIntentError(.noSystemPrompt, dialog: dialog)
            )
        } catch let error as AppIntentError where error.reason == .userCancelled {
            return cancel
        }
    }

    /// Opens a URL with the app's `UIApplication`; false when there's no app running.
    static func open(_ url: URL) async -> Bool {
        guard let app = UIApplication._running else { return false }
        return await withCheckedContinuation { continuation in
            app.open(url, options: [:]) { continuation.resume(returning: $0) }
        }
    }
}

/// A result whose dialog can be read without knowing its type.
protocol _ResultDialogReadable {
    var _dialog: IntentDialog? { get }
}

extension IntentResultContainer: _ResultDialogReadable {
    var _dialog: IntentDialog? { dialog }
}

extension CaseIterable {
    /// The cases, type-erased.
    static var _anyAllCases: [Any] { allCases.map { $0 as Any } }
}

extension DynamicOptionsProvider {
    /// The options' values, type-erased.
    func _anyItems() async throws -> [Any] { try await results().items.map { $0 as Any } }
}

extension EntityQuery {
    /// The suggested entities, type-erased.
    func _anySuggested() async throws -> [Any] { try await suggestedEntities().items.map { $0 as Any } }
}

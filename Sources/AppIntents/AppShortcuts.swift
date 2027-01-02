// App Shortcuts: the intents an app offers with spoken phrases, declared in `AppShortcutsProvider.appShortcuts`
// with a result builder. Kept as declared; Android has no Siri or Shortcuts to register them with.

/// A token in a phrase that the system fills in.
public enum AppShortcutPhraseToken: Hashable, Sendable {
    /// The app's name, which every phrase has to say.
    case applicationName
}

/// A phrase that runs an intent, written `"Find \(\.$book) in \(.applicationName)"`.
public struct AppShortcutPhrase<Intent: AppIntent>: ExpressibleByStringInterpolation {
    /// The phrase, with `${applicationName}` for the app's name and `${index}` for each parameter.
    public let format: String
    public let parameterKeyPaths: [PartialKeyPath<Intent>]

    public init(_ value: String) {
        format = value
        parameterKeyPaths = []
    }

    public init(stringLiteral value: String) {
        self.init(value)
    }

    public init(stringInterpolation: StringInterpolation) {
        format = stringInterpolation.format
        parameterKeyPaths = stringInterpolation.parameterKeyPaths
    }

    public struct StringInterpolation: StringInterpolationProtocol {
        var format = ""
        var parameterKeyPaths: [PartialKeyPath<Intent>] = []

        public init(literalCapacity: Int, interpolationCount: Int) {}

        public mutating func appendLiteral(_ literal: String) {
            format += literal
        }

        public mutating func appendInterpolation(_ token: AppShortcutPhraseToken) {
            format += "${applicationName}"
        }

        public mutating func appendInterpolation<Value: _IntentValue & Sendable, Subject>(_ subject: Subject)
        where Subject: KeyPath<Intent, IntentParameter<Value>> {
            format += "${\(parameterKeyPaths.count)}"
            parameterKeyPaths.append(subject)
        }
    }
}

/// An intent the app offers without setup, with the phrases that run it.
public struct AppShortcut {
    /// The intent, as given.
    public let intent: any AppIntent
    /// Each phrase's text, with `${applicationName}` for the app's name and `${index}` for its parameters.
    public let phrases: [String]
    public let shortTitle: LocalizedStringResource?
    public let systemImageName: String?
    /// The parameter presentation it was made with, if any (an `AppShortcutParameterPresentation`).
    var parameterPresentation: Any?

    public init<Intent: AppIntent>(
        intent: Intent, phrases: [AppShortcutPhrase<Intent>], shortTitle: LocalizedStringResource? = nil,
        systemImageName: String? = nil
    ) {
        self.intent = intent
        self.phrases = phrases.map(\.format)
        self.shortTitle = shortTitle
        self.systemImageName = systemImageName
    }
}

@resultBuilder
public enum AppShortcutsBuilder {
    public static func buildExpression(_ component: AppShortcut) -> [AppShortcut] { [component] }
    public static func buildBlock(_ components: [AppShortcut]...) -> [AppShortcut] { components.flatMap { $0 } }
    public static func buildBlock() -> [AppShortcut] { [] }
    public static func buildOptional(_ component: [AppShortcut]?) -> [AppShortcut] { component ?? [] }
    public static func buildEither(first component: [AppShortcut]) -> [AppShortcut] { component }
    public static func buildEither(second component: [AppShortcut]) -> [AppShortcut] { component }
    public static func buildLimitedAvailability(_ component: [AppShortcut]) -> [AppShortcut] { component }
    public static func buildArray(_ components: [[AppShortcut]]) -> [AppShortcut] { components.flatMap { $0 } }
}

/// The colors a shortcut's tile in the Shortcuts app can have.
public enum ShortcutTileColor: Hashable, Sendable {
    case red, orange, tangerine, yellow, lime, teal, lightBlue, blue, navy, grape, purple, pink
    case grayBlue, grayGreen, grayBrown
}

/// Declares the app's shortcuts.
public protocol AppShortcutsProvider: Sendable {
    @AppShortcutsBuilder static var appShortcuts: [AppShortcut] { get }
    static var shortcutTileColor: ShortcutTileColor { get }
}

extension AppShortcutsProvider {
    public static var shortcutTileColor: ShortcutTileColor { .blue }

    /// Phrases that shouldn't run any of the app's shortcuts. None by default.
    public static var negativePhrases: NegativeAppShortcutPhrases { NegativeAppShortcutPhrases(phrases: []) }

    /// Tells the system the parameters' suggested values changed. Android has no Shortcuts app to tell.
    @available(Android, unavailable, message: "Not available on Android: there is no Shortcuts app to refresh")
    public static func updateAppShortcutParameters() {}
}

/// A group of App Shortcuts that a type gives.
public protocol AppShortcutsContent {
    var appShortcuts: [AppShortcut] { get }
}

extension AppShortcutsContent {
    /// None, unless the type gives some.
    public var appShortcuts: [AppShortcut] { [] }
}

/// A phrase that should not run any of the app's shortcuts, written `"Turn off \(.applicationName)"`.
public struct NegativeAppShortcutPhrase: ExpressibleByStringInterpolation {
    /// The phrase, with `${applicationName}` for the app's name.
    public let format: String

    public init(_ phraseKey: String) {
        format = phraseKey
    }

    public init(stringLiteral value: String) {
        self.init(value)
    }

    public init(stringInterpolation: StringInterpolation) {
        format = stringInterpolation.format
    }

    public struct StringInterpolation: StringInterpolationProtocol {
        var format = ""

        public init(literalCapacity: Int, interpolationCount: Int) {
            format.reserveCapacity(literalCapacity)
        }

        public mutating func appendLiteral(_ literal: String) {
            format += literal
        }

        public mutating func appendInterpolation(_ token: AppShortcutPhraseToken) {
            format += "${applicationName}"
        }
    }
}

/// The phrases that should not run any of the app's shortcuts, which `AppShortcutsProvider.negativePhrases` gives.
public struct NegativeAppShortcutPhrases {
    public let phrases: [NegativeAppShortcutPhrase]

    public init(phrases: [NegativeAppShortcutPhrase]) {
        self.phrases = phrases
    }
}

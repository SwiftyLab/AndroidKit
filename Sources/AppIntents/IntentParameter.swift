// `@Parameter` (`IntentParameter`) and `@Property` (`EntityProperty`): classes, as on iOS, so an intent struct's
// non-mutating methods can set them and a test can key answers by the parameter's identity.

import CoreSpotlight

/// An intent parameter or entity property, whatever its value type.
public protocol AnyIntentValue: Sendable {
    associatedtype Value: _IntentValue & Sendable
    var isOptional: Bool { get }
    var title: LocalizedStringResource { get }
}

/// Whether a parameter takes the output of the previous action in a shortcut.
public enum InputConnectionBehavior: Hashable, Sendable {
    case `default`
    case never
    case connectToPreviousIntentResult
}

/// Whether the system shows an entity property to users.
public struct IntentVisibility: Hashable, Sendable {
    let isInternal: Bool
    public static var `default`: IntentVisibility { IntentVisibility(isInternal: false) }
    public static var `internal`: IntentVisibility { IntentVisibility(isInternal: true) }
}

/// The value of a parameter or property, behind a lock: intents are `Sendable` and may be read from any task.
final class _IntentValueStorage<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Value?

    init(_ value: Value?) {
        self.value = value
    }

    var current: Value? {
        get { lock.withLock { value } }
        set { lock.withLock { value = newValue } }
    }

    /// Sets the value, or unsets it when `newValue` is an optional holding nil, as clearing a parameter does.
    func assign(_ newValue: Value) {
        current = _isNilOptional(newValue) ? nil : newValue
    }
}

/// Whether `value` is an optional holding nil. Setting a parameter or property to one unsets it, so that its
/// default applies again.
private func _isNilOptional<Value>(_ value: Value) -> Bool {
    let mirror = Mirror(reflecting: value)
    return mirror.displayStyle == .optional && mirror.children.isEmpty
}

/// Whether `Value` is an optional, so that an unset value reads as nil.
private func _isOptional<Value>(_ type: Value.Type) -> Bool {
    type is any ExpressibleByNilLiteral.Type
}

/// The value an unset parameter or property reads as: its default, or nil for an optional. Reading an unset
/// non-optional one is a programming error, as on iOS.
private func _unsetValue<Value>(_ type: Value.Type, default defaultValue: Any?, title: LocalizedStringResource) -> Value {
    if let defaultValue, let value = defaultValue as? Value { return value }
    if let nilLiteral = Value.self as? any ExpressibleByNilLiteral.Type, let value = nilLiteral.init(nilLiteral: ()) as? Value {
        return value
    }
    fatalError("The value of \(String(localized: title)) was read before it was set")
}

/// The options a parameter was declared with beyond its title (its range, unit, control style, options
/// provider, resolvers, …), by the label it was given with. `IntentParameter`'s and `IntentParameterContext`'s
/// typed properties read them.
final class _ParameterOptions: @unchecked Sendable {
    let values: [String: Any]

    init(_ values: [String: Any] = [:]) {
        self.values = values
    }

    func value<T>(for key: String) -> T? { values[key].flatMap { $0 as? T } }
}

/// A parameter of an intent, written `@Parameter`. The system fills it in on iOS; on Android whoever makes the
/// intent sets it. Asking the user for a value (`requestValue` and the like) shows an alert over the app's key
/// window when there is one (see `_IntentPrompt`), and throws `AppIntentError` when there isn't.
@propertyWrapper
public final class IntentParameter<Value: _IntentValue & Sendable>: AnyIntentValue, @unchecked Sendable {
    private let _defaultValue: Any?
    public let title: LocalizedStringResource
    public let description: LocalizedStringResource?
    public let requestValueDialog: IntentDialog?
    public let requestDisambiguationDialog: IntentDialog?
    public let inputConnectionBehavior: InputConnectionBehavior
    let _options: _ParameterOptions
    private let storage = _IntentValueStorage<Value>(nil)

    init(
        _title title: LocalizedStringResource, description: LocalizedStringResource?, defaultValue: Any?,
        requestValueDialog: IntentDialog?, requestDisambiguationDialog: IntentDialog?,
        inputConnectionBehavior: InputConnectionBehavior, options: [String: Any]
    ) {
        self.title = title
        self.description = description
        _defaultValue = defaultValue
        self.requestValueDialog = requestValueDialog
        self.requestDisambiguationDialog = requestDisambiguationDialog
        self.inputConnectionBehavior = inputConnectionBehavior
        _options = _ParameterOptions(options)
    }

    public convenience init(
        title: LocalizedStringResource, description: LocalizedStringResource? = nil,
        default defaultValue: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil,
        requestDisambiguationDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default
    ) {
        self.init(
            _title: title, description: description, defaultValue: defaultValue, requestValueDialog: requestValueDialog,
            requestDisambiguationDialog: requestDisambiguationDialog, inputConnectionBehavior: inputConnectionBehavior,
            options: [:]
        )
    }

    /// A parameter whose value is set when it's declared, e.g. `@Parameter(title: "Count") var count = 1`.
    public convenience init(
        wrappedValue: Value, title: LocalizedStringResource, description: LocalizedStringResource? = nil,
        requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default
    ) {
        self.init(
            title: title, description: description, requestValueDialog: requestValueDialog,
            inputConnectionBehavior: inputConnectionBehavior
        )
        storage.assign(wrappedValue)
    }

    public convenience init() {
        self.init(title: "")
    }

    /// The value the parameter has until it's set.
    public var defaultValue: Value.UnwrappedType? { _defaultValue.flatMap { $0 as? Value.UnwrappedType } }

    public var isOptional: Bool { _isOptional(Value.self) }

    public var wrappedValue: Value {
        get { storage.current ?? _unsetValue(Value.self, default: _defaultValue, title: title) }
        set { storage.assign(newValue) }
    }

    public var projectedValue: IntentParameter<Value> { self }

    public enum ValueState {
        case unset
        case set(Value)
    }

    public var valueState: ValueState {
        storage.current.map { .set($0) } ?? .unset
    }

    /// What resolvers are given about the parameter.
    var _context: IntentParameterContext<Value> {
        IntentParameterContext(title: title, isOptional: isOptional, options: _options)
    }

    /// The parameter's resolvers, in the order they were declared.
    var _resolvers: [any Resolver] { _options.value(for: "resolvers") ?? [] }

    /// The choices the parameter's options provider or query gives, for asking the user to pick one.
    func _choices() async throws -> [Value.ValueType]? {
        if let provider = _options.values["optionsProvider"] as? any DynamicOptionsProvider {
            return try await provider._anyItems().compactMap { $0 as? Value.ValueType }
        }
        if let query = _options.values["query"] as? any EntityQuery {
            return try await query._anySuggested().compactMap { $0 as? Value.ValueType }
        }
        return nil
    }

    /// Asks the user for a value, in an alert over the app: text for text and numbers, a list for enums and for
    /// parameters with options. Throws `AppIntentError` when the app shows no window, or the value's type can't
    /// be asked for, and when the user cancels.
    public func requestValue(_ dialog: IntentDialog? = nil) async throws -> Value.ValueType {
        let dialog = dialog ?? requestValueDialog
        if let choices = try await _choices() {
            return try await _IntentPrompt.choose(among: choices, title: title, dialog: dialog)
        }
        return try await _IntentPrompt.requestValue(Value.ValueType.self, title: title, dialog: dialog, options: _options)
    }

    /// Asks the user to pick one of `itemsToDisambiguate`, in an alert over the app.
    public func requestDisambiguation(
        among itemsToDisambiguate: [Value.ValueType], dialog: IntentDialog? = nil
    ) async throws -> Value.ValueType {
        try await _IntentPrompt.choose(
            among: itemsToDisambiguate, title: title, dialog: dialog ?? requestDisambiguationDialog
        )
    }

    /// Asks the user whether `itemToConfirm` is right, in an alert over the app.
    public func requestConfirmation(for itemToConfirm: Value.ValueType, dialog: IntentDialog? = nil) async throws
        -> Bool
    {
        try await _IntentPrompt.confirm(item: itemToConfirm, title: title, dialog: dialog)
    }

    /// The error that, thrown from `perform()`, asks for a value on iOS. Here it only ends `perform()`.
    public func needsValueError(_ dialog: IntentDialog? = nil) -> AppIntentError {
        AppIntentError(.needsValue, dialog: dialog ?? requestValueDialog)
    }

    public func needsDisambiguationError(
        among itemsToDisambiguate: [Value.ValueType], dialog: IntentDialog? = nil
    ) -> AppIntentError {
        AppIntentError(.needsValue, dialog: dialog ?? requestDisambiguationDialog)
    }
}

/// What a resolver knows of the parameter it resolves a value for: its title and the options it was declared
/// with, and the same requests to the user that the parameter makes.
public struct IntentParameterContext<Value: _IntentValue & Sendable>: AnyIntentValue, Sendable {
    public let title: LocalizedStringResource
    public let isOptional: Bool
    let _options: _ParameterOptions

    init(title: LocalizedStringResource, isOptional: Bool, options: _ParameterOptions) {
        self.title = title
        self.isOptional = isOptional
        _options = options
    }

    /// A context for a parameter with no options, e.g. to call a resolver directly.
    init(title: LocalizedStringResource = "", options: [String: Any] = [:]) {
        self.init(title: title, isOptional: _isOptional(Value.self), options: _ParameterOptions(options))
    }

    public func requestValue(_ dialog: IntentDialog? = nil) async throws -> Value.ValueType {
        try await _IntentPrompt.requestValue(Value.ValueType.self, title: title, dialog: dialog, options: _options)
    }

    public func requestDisambiguation(
        among itemsToDisambiguate: [Value.ValueType], dialog: IntentDialog? = nil
    ) async throws -> Value.ValueType {
        try await _IntentPrompt.choose(among: itemsToDisambiguate, title: title, dialog: dialog)
    }

    public func requestConfirmation(for itemToConfirm: Value.ValueType, dialog: IntentDialog? = nil) async throws
        -> Bool
    {
        try await _IntentPrompt.confirm(item: itemToConfirm, title: title, dialog: dialog)
    }

    public func needsValueError(_ dialog: IntentDialog? = nil) -> AppIntentError {
        AppIntentError(.needsValue, dialog: dialog)
    }

    public func needsDisambiguationError(
        among itemsToDisambiguate: [Value.ValueType], dialog: IntentDialog? = nil
    ) -> AppIntentError {
        AppIntentError(.needsValue, dialog: dialog)
    }
}

extension IntentParameter.ValueState: Equatable where Value: Equatable {
    public static func == (lhs: Self, rhs: Self) -> Bool {
        switch (lhs, rhs) {
        case (.unset, .unset): return true
        case (.set(let a), .set(let b)): return a == b
        default: return false
        }
    }
}

/// An entity property, whatever its value type, as a transient entity finds it to take its identifier from.
protocol _EntityPropertyInstance: AnyObject {
    var instanceToken: UUID { get }
}

extension EntityProperty: _EntityPropertyInstance {}

/// A property of an entity, written `@Property`, which Shortcuts can show and filter on.
@propertyWrapper
public final class EntityProperty<Value: _IntentValue & Sendable>: AnyIntentValue, @unchecked Sendable,
    CustomStringConvertible
{
    private let lockedTitle: _IntentValueStorage<LocalizedStringResource>
    public let propertyDescription: LocalizedStringResource?
    public let visibility: IntentVisibility
    /// The Spotlight attribute the property fills in when its entity is indexed. Recorded only.
    public let indexingKey: PartialKeyPath<CSSearchableItemAttributeSet>?
    private let storage = _IntentValueStorage<Value>(nil)
    /// Made with the property and shared by every copy of its entity: what a transient entity's `id` comes from.
    let instanceToken = UUID()

    public init(
        title: LocalizedStringResource, description: LocalizedStringResource? = nil,
        visibility: IntentVisibility = .default, indexingKey: PartialKeyPath<CSSearchableItemAttributeSet>? = nil
    ) {
        lockedTitle = _IntentValueStorage(title)
        propertyDescription = description
        self.visibility = visibility
        self.indexingKey = indexingKey
    }

    public convenience init(
        wrappedValue: Value, title: LocalizedStringResource, description: LocalizedStringResource? = nil,
        visibility: IntentVisibility = .default
    ) {
        self.init(title: title, description: description, visibility: visibility)
        storage.assign(wrappedValue)
    }

    /// A property titled after the Spotlight attribute it fills in.
    public convenience init(indexingKey: PartialKeyPath<CSSearchableItemAttributeSet>) {
        self.init(title: "", indexingKey: indexingKey)
    }

    public convenience init(title: LocalizedStringResource, indexingKey: PartialKeyPath<CSSearchableItemAttributeSet>) {
        self.init(title: title, description: nil, indexingKey: indexingKey)
    }

    public convenience init(identifier: String) {
        self.init(title: LocalizedStringResource(String.LocalizationValue(identifier)))
    }

    public convenience init(identifier: String, title: LocalizedStringResource) {
        self.init(title: title)
    }

    public convenience init() {
        self.init(title: "")
    }

    public var title: LocalizedStringResource {
        get { lockedTitle.current ?? "" }
        set { lockedTitle.current = newValue }
    }

    public var isOptional: Bool { _isOptional(Value.self) }

    public var wrappedValue: Value {
        get { storage.current ?? _unsetValue(Value.self, default: nil, title: title) }
        set { storage.assign(newValue) }
    }

    public var projectedValue: EntityProperty<Value> { self }

    /// The value, or nil while it's unset.
    var _currentValue: Value? { storage.current }

    public var description: String {
        storage.current.map { String(describing: $0) } ?? "nil"
    }
}

/// The options an entity property can have.
public struct EntityPropertyModifiers: OptionSet, Sendable {
    public var rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let readOnly = EntityPropertyModifiers(rawValue: 1 << 0)
    public static let async = EntityPropertyModifiers(rawValue: 1 << 1)
}

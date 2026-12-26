// The kinds of intent the system has a role for (playing audio, deleting entities, setting a value, a widget's
// configuration, …), queries for values, URL representations and predictions. They're protocols and values the
// app conforms to and fills in, so app code compiles and an intent can be run from the app's own UI; on Android
// no system part reads them.

import UniformTypeIdentifiers

// MARK: Intent kinds

/// An intent that plays audio.
public protocol AudioPlaybackIntent: SystemIntent {}

/// An intent that starts playing audio (iOS 16).
@available(*, deprecated, renamed: "AudioPlaybackIntent")
public protocol AudioStartingIntent: SystemIntent {}

/// An intent that records audio.
public protocol AudioRecordingIntent: SystemIntent {}

/// An intent that changes a live activity.
public protocol LiveActivityIntent: SystemIntent {}

/// An intent that starts a live activity (iOS 16).
@available(*, deprecated, renamed: "LiveActivityIntent")
public protocol LiveActivityStartingIntent: SystemIntent {}

/// An intent whose parameters configure a widget; it only holds them.
public protocol WidgetConfigurationIntent: AppIntent {
    associatedtype NeverResult = Never
}

extension WidgetConfigurationIntent {
    /// Throws: a configuration intent isn't performed.
    public func perform() async throws -> Never { throw AppIntentError(.notPerformable, dialog: nil) }
}

/// An intent whose parameters configure a control; it only holds them.
public protocol ControlConfigurationIntent: AppIntent {
    associatedtype NeverResult = Never
}

extension ControlConfigurationIntent {
    /// Throws: a configuration intent isn't performed.
    public func perform() async throws -> Never { throw AppIntentError(.notPerformable, dialog: nil) }
}

/// An intent that deletes entities.
public protocol DeleteIntent: SystemIntent {
    associatedtype Entity: AppEntity
    associatedtype Target: AppEntityCollectionValue = [Entity]
    var entities: [Entity] { get }
}

extension DeleteIntent where Target == [Entity] {
    /// The entities to delete.
    public var target: [Entity] { entities }
}

/// An intent that sets a value, such as a setting's.
public protocol SetValueIntent<ValueType>: AppIntent {
    associatedtype ValueType: _IntentValue
    var value: ValueType { get set }
}

/// An intent that shows search results in the app.
public protocol ShowInAppSearchResultsIntent: SystemIntent {
    associatedtype Criteria: SearchCriteria
    static var searchScopes: Criteria.SearchScopes { get }
    var criteria: Criteria { get set }
}

extension ShowInAppSearchResultsIntent {
    public static var openAppWhenRun: Bool { true }
}

extension ShowInAppSearchResultsIntent where Criteria.SearchScopes == () {
    public static var searchScopes: Void { () }
}

/// An intent that plays a video found by a search term.
public protocol PlayVideoIntent: SystemIntent {
    static var supportedCategories: [VideoCategory] { get }
    var term: String { get set }
}

extension PlayVideoIntent {
    public static var openAppWhenRun: Bool { true }
}

/// An intent that opens the app at some content, named by an identifier the app's scenes can match.
public protocol TargetContentProvidingIntent: AppIntent {
    var contentIdentifier: String { get }
}

extension TargetContentProvidingIntent {
    /// The intent's type name, unless the intent says otherwise.
    public var contentIdentifier: String { Self.persistentIdentifier }

    /// Does nothing more: the app is already open, at the content the intent names.
    public func perform() async throws -> some IntentResult { IntentResultContainer<Never, Never, Never, Never>() }
}

extension TargetContentProvidingIntent where Self: OpenIntent {
    /// The intent's type name, unless the intent says otherwise.
    public var contentIdentifier: String { Self.persistentIdentifier }

    /// Does nothing more: the app is already open, at the target.
    public func perform() async throws -> some IntentResult { IntentResultContainer<Never, Never, Never, Never>() }
}

extension OpenIntent {
    public static var openAppWhenRun: Bool { true }

    /// Does nothing more: running the intent opened the app, and the app shows `target` from its own code.
    public func perform() async throws -> some IntentResult { IntentResultContainer<Never, Never, Never, Never>() }
}

/// An intent that asks the system to undo what it did, through the app's undo manager.
public protocol UndoableIntent: SystemIntent {}

extension UndoableIntent {
    /// The undo manager of the app's key window, when there is one.
    @MainActor public var undoManager: UndoManager? { _IntentPrompt.presenter()?.undoManager }
}

/// Why an intent was cancelled.
public struct IntentCancellationReason: Equatable, Sendable, CustomDebugStringConvertible {
    let name: String
    public static var timeout: IntentCancellationReason { IntentCancellationReason(name: "timeout") }
    public static var userCancelled: IntentCancellationReason { IntentCancellationReason(name: "userCancelled") }
    public var debugDescription: String { name }
}

/// An intent that hears when it's cancelled.
public protocol CancellableIntent: AppIntent {}

extension CancellableIntent {
    /// Runs `operation`, calling `handler` with `.userCancelled` if the task running it is cancelled.
    public func withIntentCancellationHandler<T>(
        operation: () async throws -> T, onCancel handler: @Sendable (IntentCancellationReason) -> Void,
        isolation: isolated (any Actor)? = #isolation
    ) async rethrows -> T {
        try await withTaskCancellationHandler(operation: operation, onCancel: { handler(.userCancelled) }, isolation: isolation)
    }
}

/// Options for a long-running intent's background task.
public struct LongRunningTaskOptions: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let requiresGPU = LongRunningTaskOptions(rawValue: 1 << 0)
}

/// An intent that keeps running after the app leaves the foreground.
public protocol LongRunningIntent: ProgressReportingIntent {}

extension LongRunningIntent {
    /// Runs `operation`. On Android it runs as a task of the app's process, like any other: nothing keeps the
    /// process alive once the app is in the background.
    @discardableResult
    public func performBackgroundTask<T>(
        options: LongRunningTaskOptions = [], operation: @escaping () async throws -> T
    ) async throws -> T {
        try await operation()
    }

    @discardableResult
    public func performBackgroundTask<T>(
        options: LongRunningTaskOptions = [], operation: @escaping () async throws -> T,
        onCancel: @escaping @Sendable (IntentCancellationReason) -> Void
    ) async throws -> T where Self: CancellableIntent {
        try await withTaskCancellationHandler(operation: operation, onCancel: { onCancel(.userCancelled) })
    }
}

/// A replacement for a deprecated intent, with a message.
public struct IntentDeprecation<ReplacementIntent: AppIntent> {
    public var message: LocalizedStringResource
    public var replacedBy: ReplacementIntent.Type?

    public init(message: LocalizedStringResource, replacedBy: ReplacementIntent.Type?) {
        self.message = message
        self.replacedBy = replacedBy
    }

    public init(message: LocalizedStringResource) where ReplacementIntent == Never {
        self.init(message: message, replacedBy: nil)
    }

    public init(replacedBy: ReplacementIntent.Type) {
        self.init(message: "", replacedBy: replacedBy)
    }
}

/// An intent the app no longer offers.
public protocol DeprecatedAppIntent: AppIntent {
    associatedtype ReplacementIntent: AppIntent = Never
    static var deprecation: IntentDeprecation<ReplacementIntent> { get }
}

/// An intent that replaces a SiriKit custom intent, keeping its class name.
public protocol CustomIntentMigratedAppIntent: AppIntent {
    static var intentClassName: String { get }
}

extension CustomIntentMigratedAppIntent {
    /// The custom intent's class name, so the two are taken for one.
    public static var persistentIdentifier: String { intentClassName }
}

/// A type that turns into an `AppIntentError`.
public protocol CustomAppIntentErrorConvertible {
    var appIntentError: AppIntentError { get }
}

/// A group of intents from a package or framework, which the app lists.
public protocol AppIntentsPackage {
    static var includedPackages: [any AppIntentsPackage.Type] { get }
}

extension AppIntentsPackage {
    public static var includedPackages: [any AppIntentsPackage.Type] { [] }
}

/// The kinds of widget a configuration can be for.
public enum IntentWidgetFamily: Hashable, Sendable {
    case systemSmall
    case systemMedium
    case systemLarge
    case systemExtraLarge
    case systemExtraLargePortrait
    case accessoryCorner
    case accessoryCircular
    case accessoryRectangular
    case accessoryInline
}

/// Where an intent or a query can run: the app, or one of its extensions. Android runs everything in the app.
public struct IntentExecutionTargets: OptionSet, Hashable, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    public static var main: IntentExecutionTargets { IntentExecutionTargets(rawValue: 1 << 0) }
    public static var appIntentsExtension: IntentExecutionTargets { IntentExecutionTargets(rawValue: 1 << 1) }
    public static var widgetKitExtension: IntentExecutionTargets { IntentExecutionTargets(rawValue: 1 << 2) }
    public static var `default`: IntentExecutionTargets { [.main, .appIntentsExtension, .widgetKitExtension] }

    public init(arrayLiteral elements: IntentExecutionTargets...) {
        self.init(rawValue: elements.reduce(0) { $0 | $1.rawValue })
    }
}

/// One of the choices `requestChoice(between:dialog:)` offers.
public struct IntentChoiceOption: Equatable, Sendable {
    public struct Style: Hashable, Sendable {
        let kind: Int
        public static var `default`: IntentChoiceOption.Style { Style(kind: 0) }
        public static var cancel: IntentChoiceOption.Style { Style(kind: 1) }
        public static var destructive: IntentChoiceOption.Style { Style(kind: 2) }
    }

    public let title: LocalizedStringResource
    public let style: IntentChoiceOption.Style

    public init(title: LocalizedStringResource, style: IntentChoiceOption.Style = .default) {
        self.title = title
        self.style = style
    }

    public static var cancel: IntentChoiceOption { IntentChoiceOption(title: "Cancel", style: .cancel) }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.style == rhs.style && String(localized: lhs.title) == String(localized: rhs.title)
    }
}

// MARK: Entity kinds

/// An entity of which there's only one, such as the app's settings.
public protocol UniqueAppEntity: AppEntity where DefaultQuery: UniqueAppEntityQuery {}

extension UniqueAppEntity where ID == String {
    /// The entity's type name: there's only one of it.
    public var id: String { Self.persistentIdentifier }
}

extension UniqueAppEntity {
    /// The type's name.
    public var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: Self.typeDisplayRepresentation.name)
    }
}

/// The query of a unique entity, which finds the one entity.
public protocol UniqueAppEntityQuery: EnumerableEntityQuery where Entity: UniqueAppEntity {
    associatedtype Unique where Entity == Unique
    func uniqueEntity() async throws -> Unique
}

extension UniqueAppEntityQuery {
    public func entities(for identifiers: [Unique.ID]) async throws -> [Unique] {
        let entity = try await uniqueEntity()
        return identifiers.contains(entity.id) ? [entity] : []
    }

    public func suggestedEntities() async throws -> [Unique] { [try await uniqueEntity()] }
    public func allEntities() async throws -> [Unique] { [try await uniqueEntity()] }
}

/// A unique entity's query, made with the closure that gives the entity.
public struct UniqueAppEntityProvider<Entity: UniqueAppEntity>: UniqueAppEntityQuery {
    public typealias Unique = Entity
    public typealias Result = [Entity]
    public typealias DefaultValue = Entity

    private let provider: (@Sendable () async throws -> Entity)?

    public init() {
        provider = nil
    }

    public init(_ provider: @escaping @Sendable () async throws -> Entity) {
        self.provider = provider
    }

    public func uniqueEntity() async throws -> Entity {
        guard let provider else { throw AppIntentError.Unrecoverable.entityNotFound }
        return try await provider()
    }

    public func entities(for identifiers: [Entity.ID]) async throws -> [Entity] {
        let entity = try await uniqueEntity()
        return identifiers.contains(entity.id) ? [entity] : []
    }

    public func suggestedEntities() async throws -> [Entity] { [try await uniqueEntity()] }
    public func allEntities() async throws -> [Entity] { [try await uniqueEntity()] }
}

/// Who an entity belongs to.
public struct EntityOwnership: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let unknown = EntityOwnership(rawValue: 1 << 0)
    public static let shared = EntityOwnership(rawValue: 1 << 1)
    public static let `public` = EntityOwnership(rawValue: 1 << 2)
}

/// An entity that says who it belongs to.
public protocol OwnershipProvidingEntity: AppEntity {
    var ownership: EntityOwnership { get }
}

/// A value that can be tagged with the entity it shows.
public protocol AppEntityAnnotatable {
    var appEntityIdentifier: EntityIdentifier? { get set }
}

extension NSUserActivity {
    private static let entityKey = "AppIntents.appEntityIdentifier"
    private static let widgetIntentKey = "AppIntents.widgetConfigurationIntent"

    /// The entity the activity shows. Kept with the activity, in this process.
    public var appEntityIdentifier: EntityIdentifier? {
        get { _AssociatedValues.value(of: self, key: Self.entityKey) }
        set { _AssociatedValues.set(newValue, of: self, key: Self.entityKey) }
    }

    /// The configuration intent of the widget the activity came from: one the app put on it, if any, as Android
    /// widgets don't open the app with one.
    public func widgetConfigurationIntent<Intent: WidgetConfigurationIntent>(of intentType: Intent.Type = Intent.self)
        -> Intent?
    {
        _AssociatedValues.value(of: self, key: Self.widgetIntentKey)
    }
}

/// Values kept for objects whose class has no room for them, until the object goes away.
enum _AssociatedValues {
    private final class Entry {
        weak var object: AnyObject?
        var values: [String: Any] = [:]
        init(_ object: AnyObject) { self.object = object }
    }

    nonisolated(unsafe) private static var entries: [ObjectIdentifier: Entry] = [:]
    private static let lock = NSLock()

    static func value<T>(of object: AnyObject, key: String) -> T? {
        lock.withLock {
            guard let entry = entries[ObjectIdentifier(object)], entry.object === object else { return nil }
            return entry.values[key] as? T
        }
    }

    static func set(_ value: Any?, of object: AnyObject, key: String) {
        lock.withLock {
            entries = entries.filter { $0.value.object != nil }
            let id = ObjectIdentifier(object)
            let entry = entries[id].flatMap { $0.object === object ? $0 : nil } ?? Entry(object)
            entry.values[key] = value
            entries[id] = entry
        }
    }
}

// MARK: Queries

/// A query that finds values for an input, such as places for a search term.
public protocol IntentValueQuery: PersistentlyIdentifiable, Sendable {
    associatedtype Input: _IntentValue
    associatedtype Result: ResultsCollection
    associatedtype ResultValue = Result.Result.ValueType

    init()
    func values(for input: Input) async throws -> Result
}

extension IntentValueQuery {
    public typealias ExecutionTargets = IntentExecutionTargets
    public static var allowedExecutionTargets: IntentExecutionTargets { .default }
}

extension EntityQuery {
    public typealias ExecutionTargets = IntentExecutionTargets
    public static var allowedExecutionTargets: IntentExecutionTargets { .default }

    /// The display representations of the entities with these identifiers.
    public func displayRepresentations(for identifiers: [Entity.ID]) async throws -> [Entity.ID: DisplayRepresentation] {
        var representations: [Entity.ID: DisplayRepresentation] = [:]
        for entity in try await entities(for: identifiers) { representations[entity.id] = entity.displayRepresentation }
        return representations
    }
}

extension EnumerableEntityQuery {
    /// The description of the "Find" intent the system makes of the query: none by default.
    public static var findIntentDescription: IntentDescription? { nil }
}

// MARK: URL representations

/// A value that goes into a URL representation as a path or query component.
public protocol CustomURLRepresentationParameterConvertible {
    var urlRepresentationParameter: String? { get async }
}

extension String {
    public var urlRepresentationParameter: String? { self }
}

extension Int {
    public var urlRepresentationParameter: String? { String(self) }
}

extension URL {
    public var urlRepresentationParameter: String? { absoluteString }
}

/// Fills a URL template: each `${…}` placeholder is replaced, percent-encoded, by its value.
func _expandURLTemplate(_ template: String, values: [String?]) -> URL? {
    var result = "", index = 0, rest = Substring(template)
    while let open = rest.range(of: "${") {
        result += rest[..<open.lowerBound]
        guard let close = rest[open.upperBound...].firstIndex(of: "}") else { return nil }
        guard index < values.count, let value = values[index] else { return nil }
        result += value.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed.subtracting(.init(charactersIn: "/?&="))) ?? value
        index += 1
        rest = rest[rest.index(after: close)...]
    }
    result += rest
    return URL(string: result)
}

/// The URL an intent opens instead of being performed, written `"https://example.com/items/\(\.$item)"`.
public struct IntentURLRepresentation<Intent: AppIntent>: ExpressibleByStringInterpolation {
    let template: String
    let keyPaths: [PartialKeyPath<Intent>]
    /// Makes the URL some other way than from the template, as the `OpenIntent` representations do.
    var custom: ((Intent) async -> URL?)?

    public init(_ value: String) {
        template = value
        keyPaths = []
    }

    init(custom: @escaping (Intent) async -> URL?) {
        template = ""
        keyPaths = []
        self.custom = custom
    }

    public init(stringLiteral value: String) { self.init(value) }

    public init(stringInterpolation: IntentURLRepresentation<Intent>.StringInterpolation) {
        template = stringInterpolation.template
        keyPaths = stringInterpolation.keyPaths
    }

    public struct StringInterpolation: StringInterpolationProtocol {
        var template = ""
        var keyPaths: [PartialKeyPath<Intent>] = []

        public init(literalCapacity: Int, interpolationCount: Int) {}

        public mutating func appendLiteral(_ literal: String) { template += literal }

        public mutating func appendInterpolation<ValueType: _IntentValue & Sendable, Subject>(_ subject: Subject)
        where Subject: KeyPath<Intent, IntentParameter<ValueType>> {
            template += "${\(keyPaths.count)}"
            keyPaths.append(subject)
        }
    }

    /// The URL for `intent`'s parameter values.
    func url(for intent: Intent) async -> URL? {
        if let custom { return await custom(intent) }
        var values: [String?] = []
        for keyPath in keyPaths {
            let parameter = intent[keyPath: keyPath]
            values.append(await _urlParameter(of: parameter))
        }
        return _expandURLTemplate(template, values: values)
    }
}

/// The URL text of a parameter's value, or of an entity property's.
func _urlParameter(of wrapper: Any) async -> String? {
    let value: Any
    if let parameter = wrapper as? any _WrappedValueReadable { guard let read = parameter._anyWrappedValue else { return nil }; value = read }
    else { value = wrapper }
    if let convertible = value as? any CustomURLRepresentationParameterConvertible {
        return await convertible.urlRepresentationParameter
    }
    if let entity = value as? any AppEntity { return entity.id.entityIdentifierString }
    return String(describing: value)
}

/// A parameter or property whose value can be read without knowing its type.
protocol _WrappedValueReadable {
    var _anyWrappedValue: Any? { get }
}

extension IntentParameter: _WrappedValueReadable {
    var _anyWrappedValue: Any? {
        if case .set(let value) = valueState { return value }
        return defaultValue
    }
}

extension EntityProperty: _WrappedValueReadable {
    var _anyWrappedValue: Any? { _currentValue }
}

extension URLRepresentableIntent {
    public typealias URLRepresentation = IntentURLRepresentation<Self>

    /// The URL for this intent's parameter values, from its type's representation.
    public var urlRepresentation: URL? {
        get async { await Self.urlRepresentation.url(for: self) }
    }
}

extension URLRepresentableIntent {
    /// Opens the intent's URL in the app, which is what the system does instead of performing it. It can't
    /// return, so it throws `notPerformable` once the URL is open; `callAsFunction()` opens the URL and returns.
    public func perform() async throws -> Never {
        try await _openRepresentedURL()
        throw AppIntentError(.notPerformable, dialog: nil)
    }

    func _openRepresentedURL() async throws {
        guard let url = await urlRepresentation, await _IntentPrompt.open(url) else {
            throw AppIntentError.Unrecoverable.notAllowed
        }
    }
}

extension URLRepresentableIntent where Self: OpenIntent, Self.Value: URLRepresentableEntity {
    /// The target entity's URL.
    public static var urlRepresentation: URLRepresentation {
        IntentURLRepresentation(custom: { intent in await intent.target.urlRepresentation })
    }

    public func perform() async throws -> Never {
        try await _openRepresentedURL()
        throw AppIntentError(.notPerformable, dialog: nil)
    }
}

extension URLRepresentableIntent where Self: OpenIntent, Self.Value: URLRepresentableEnum {
    /// The target case's URL.
    public static var urlRepresentation: URLRepresentation {
        IntentURLRepresentation(custom: { intent in intent.target.urlRepresentation })
    }

    public func perform() async throws -> Never {
        try await _openRepresentedURL()
        throw AppIntentError(.notPerformable, dialog: nil)
    }
}

/// The URL an entity is shown at, written `"https://example.com/items/\(.id)"`.
public struct EntityURLRepresentation<Entity: AppEntity>: ExpressibleByStringInterpolation {
    let template: String
    let parts: [StringInterpolation.Part]

    public init(_ value: String) {
        template = value
        parts = []
    }

    public init(stringLiteral value: String) { self.init(value) }

    public init(stringInterpolation: EntityURLRepresentation<Entity>.StringInterpolation) {
        template = stringInterpolation.template
        parts = stringInterpolation.parts
    }

    public struct StringInterpolation: StringInterpolationProtocol {
        public enum Token: Hashable {
            case id
        }

        enum Part {
            case id
            case property(PartialKeyPath<Entity>)
        }

        var template = ""
        var parts: [Part] = []

        public init(literalCapacity: Int, interpolationCount: Int) {}

        public mutating func appendLiteral(_ literal: String) { template += literal }

        public mutating func appendInterpolation(_ subject: EntityURLRepresentation<Entity>.StringInterpolation.Token) {
            template += "${\(parts.count)}"
            parts.append(.id)
        }

        public mutating func appendInterpolation<ValueType: _IntentValue & Sendable, Subject>(_ subject: Subject)
        where Subject: KeyPath<Entity, EntityProperty<ValueType>> {
            template += "${\(parts.count)}"
            parts.append(.property(subject))
        }
    }

    func url(for entity: Entity) async -> URL? {
        var values: [String?] = []
        for part in parts {
            switch part {
            case .id: values.append(entity.id.entityIdentifierString)
            case .property(let keyPath): values.append(await _urlParameter(of: entity[keyPath: keyPath]))
            }
        }
        return _expandURLTemplate(template, values: values)
    }
}

/// An entity with a URL.
public protocol URLRepresentableEntity: AppEntity, CustomURLRepresentationParameterConvertible {
    static var urlRepresentation: URLRepresentation { get }
}

extension URLRepresentableEntity {
    public typealias URLRepresentation = EntityURLRepresentation<Self>

    /// The entity's URL, from its type's representation.
    public var urlRepresentation: URL? {
        get async { await Self.urlRepresentation.url(for: self) }
    }

    /// The entity's identifier, as a URL component.
    public var urlRepresentationParameter: String? { id.entityIdentifierString }
}

/// The URL an enum case is shown at: one template for every case, or one URL per case.
public struct EnumURLRepresentation<Enum: AppEnum>: ExpressibleByStringInterpolation {
    let template: String?
    let perCase: [Enum: String]
    let parts: [StringInterpolation.Part]

    public init(_ value: String) {
        template = value
        perCase = [:]
        parts = []
    }

    public init(stringLiteral value: String) { self.init(value) }

    public init(stringInterpolation: EnumURLRepresentation<Enum>.StringInterpolation) {
        template = stringInterpolation.template
        perCase = [:]
        parts = stringInterpolation.parts
    }

    public init(_ urlRepresentations: [Enum: EnumURLRepresentation<Enum>.EnumSingleURLRepresentation]) {
        template = nil
        perCase = urlRepresentations.mapValues(\.url)
        parts = []
    }

    /// One case's URL.
    public struct EnumSingleURLRepresentation: ExpressibleByStringInterpolation {
        public typealias StringInterpolation = EnumURLRepresentation<Enum>.StringInterpolation
        let url: String

        public init(stringLiteral value: String) { url = value }

        public init(stringInterpolation: EnumURLRepresentation<Enum>.StringInterpolation) {
            url = stringInterpolation.template
        }
    }

    public struct StringInterpolation: StringInterpolationProtocol {
        public enum Token: Hashable {
            case rawValue
        }

        enum Part {
            case rawValue
            case fixed(Enum)
        }

        var template = ""
        var parts: [Part] = []

        public init(literalCapacity: Int, interpolationCount: Int) {}

        public mutating func appendLiteral(_ literal: String) { template += literal }

        public mutating func appendInterpolation(_ subject: Enum) {
            template += String(subject.rawValue)
        }

        public mutating func appendInterpolation(_ subject: EnumURLRepresentation<Enum>.StringInterpolation.Token) {
            template += "${\(parts.count)}"
            parts.append(.rawValue)
        }
    }

    func url(for value: Enum) -> URL? {
        if let url = perCase[value] { return URL(string: url) }
        guard let template else { return nil }
        return _expandURLTemplate(template, values: parts.map { _ in String(value.rawValue) })
    }
}

/// An enum with a URL for each case.
public protocol URLRepresentableEnum: AppEnum, CustomURLRepresentationParameterConvertible {
    static var urlRepresentation: URLRepresentation { get }
}

extension URLRepresentableEnum {
    public typealias URLRepresentation = EnumURLRepresentation<Self>

    public var urlRepresentation: URL? { Self.urlRepresentation.url(for: self) }

    public var urlRepresentationParameter: String? { String(rawValue) }
}

extension OpenURLIntent {
    /// An intent opening an enum case's URL. Throws when the case has none.
    public init(urlRepresentable: some URLRepresentableEnum) throws {
        guard let url = urlRepresentable.urlRepresentation else { throw AppIntentError.Unrecoverable.entityNotFound }
        self.init(url)
    }

    /// An intent opening an entity's URL. Throws when the entity has none.
    public init(urlRepresentable: some URLRepresentableEntity) async throws {
        guard let url = await urlRepresentable.urlRepresentation else { throw AppIntentError.Unrecoverable.entityNotFound }
        self.init(url)
    }
}

// MARK: Predictions

/// What the system may suggest of an intent.
public protocol IntentPredictionConfiguration {
    associatedtype Intent: AppIntent
}

/// A suggestion of an intent, shown with a display representation of its parameters' values.
public struct IntentPrediction<Intent: AppIntent, T>: IntentPredictionConfiguration {
    /// The parameters the suggestion is for.
    public let parameters: T
    let display: Any

    public init(displayRepresentation: @escaping () -> DisplayRepresentation) where T == () {
        parameters = ()
        display = displayRepresentation
    }

    public init<V0, P0>(parameters: T, displayRepresentation: @escaping (V0) -> DisplayRepresentation)
    where T == KeyPath<Intent, P0>, V0: _IntentValue & Sendable, P0: IntentParameter<V0> {
        self.parameters = parameters
        display = displayRepresentation
    }

    public init<V0, V1, P0, P1, K0, K1>(
        parameters: T, displayRepresentation: @escaping (V0, V1) -> DisplayRepresentation
    ) where T == (K0, K1), V0: _IntentValue & Sendable, V1: _IntentValue & Sendable, P0: IntentParameter<V0>,
        P1: IntentParameter<V1>, K0: KeyPath<Intent, P0>, K1: KeyPath<Intent, P1>
    {
        self.parameters = parameters
        display = displayRepresentation
    }

    public init<V0, V1, V2, P0, P1, P2, K0, K1, K2>(
        parameters: T, displayRepresentation: @escaping (V0, V1, V2) -> DisplayRepresentation
    ) where T == (K0, K1, K2), V0: _IntentValue & Sendable, V1: _IntentValue & Sendable, V2: _IntentValue & Sendable,
        P0: IntentParameter<V0>, P1: IntentParameter<V1>, P2: IntentParameter<V2>, K0: KeyPath<Intent, P0>,
        K1: KeyPath<Intent, P1>, K2: KeyPath<Intent, P2>
    {
        self.parameters = parameters
        display = displayRepresentation
    }

    // Four parameters and more, up to fifteen as on iOS.
    public init<V0, V1, V2, V3, P0, P1, P2, P3, K0, K1, K2, K3>(
        parameters: T, displayRepresentation: @escaping (V0, V1, V2, V3) -> DisplayRepresentation
    ) where T == (K0, K1, K2, K3),
        V0: _IntentValue & Sendable,
        V1: _IntentValue & Sendable,
        V2: _IntentValue & Sendable,
        V3: _IntentValue & Sendable,
        P0: IntentParameter<V0>,
        P1: IntentParameter<V1>,
        P2: IntentParameter<V2>,
        P3: IntentParameter<V3>,
        K0: KeyPath<Intent, P0>,
        K1: KeyPath<Intent, P1>,
        K2: KeyPath<Intent, P2>,
        K3: KeyPath<Intent, P3>
    {
        self.parameters = parameters
        display = displayRepresentation
    }

    public init<V0, V1, V2, V3, V4, P0, P1, P2, P3, P4, K0, K1, K2, K3, K4>(
        parameters: T, displayRepresentation: @escaping (V0, V1, V2, V3, V4) -> DisplayRepresentation
    ) where T == (K0, K1, K2, K3, K4),
        V0: _IntentValue & Sendable,
        V1: _IntentValue & Sendable,
        V2: _IntentValue & Sendable,
        V3: _IntentValue & Sendable,
        V4: _IntentValue & Sendable,
        P0: IntentParameter<V0>,
        P1: IntentParameter<V1>,
        P2: IntentParameter<V2>,
        P3: IntentParameter<V3>,
        P4: IntentParameter<V4>,
        K0: KeyPath<Intent, P0>,
        K1: KeyPath<Intent, P1>,
        K2: KeyPath<Intent, P2>,
        K3: KeyPath<Intent, P3>,
        K4: KeyPath<Intent, P4>
    {
        self.parameters = parameters
        display = displayRepresentation
    }

    public init<V0, V1, V2, V3, V4, V5, P0, P1, P2, P3, P4, P5, K0, K1, K2, K3, K4, K5>(
        parameters: T, displayRepresentation: @escaping (V0, V1, V2, V3, V4, V5) -> DisplayRepresentation
    ) where T == (K0, K1, K2, K3, K4, K5),
        V0: _IntentValue & Sendable,
        V1: _IntentValue & Sendable,
        V2: _IntentValue & Sendable,
        V3: _IntentValue & Sendable,
        V4: _IntentValue & Sendable,
        V5: _IntentValue & Sendable,
        P0: IntentParameter<V0>,
        P1: IntentParameter<V1>,
        P2: IntentParameter<V2>,
        P3: IntentParameter<V3>,
        P4: IntentParameter<V4>,
        P5: IntentParameter<V5>,
        K0: KeyPath<Intent, P0>,
        K1: KeyPath<Intent, P1>,
        K2: KeyPath<Intent, P2>,
        K3: KeyPath<Intent, P3>,
        K4: KeyPath<Intent, P4>,
        K5: KeyPath<Intent, P5>
    {
        self.parameters = parameters
        display = displayRepresentation
    }

    public init<V0, V1, V2, V3, V4, V5, V6, P0, P1, P2, P3, P4, P5, P6, K0, K1, K2, K3, K4, K5, K6>(
        parameters: T, displayRepresentation: @escaping (V0, V1, V2, V3, V4, V5, V6) -> DisplayRepresentation
    ) where T == (K0, K1, K2, K3, K4, K5, K6),
        V0: _IntentValue & Sendable,
        V1: _IntentValue & Sendable,
        V2: _IntentValue & Sendable,
        V3: _IntentValue & Sendable,
        V4: _IntentValue & Sendable,
        V5: _IntentValue & Sendable,
        V6: _IntentValue & Sendable,
        P0: IntentParameter<V0>,
        P1: IntentParameter<V1>,
        P2: IntentParameter<V2>,
        P3: IntentParameter<V3>,
        P4: IntentParameter<V4>,
        P5: IntentParameter<V5>,
        P6: IntentParameter<V6>,
        K0: KeyPath<Intent, P0>,
        K1: KeyPath<Intent, P1>,
        K2: KeyPath<Intent, P2>,
        K3: KeyPath<Intent, P3>,
        K4: KeyPath<Intent, P4>,
        K5: KeyPath<Intent, P5>,
        K6: KeyPath<Intent, P6>
    {
        self.parameters = parameters
        display = displayRepresentation
    }

    public init<V0, V1, V2, V3, V4, V5, V6, V7, P0, P1, P2, P3, P4, P5, P6, P7, K0, K1, K2, K3, K4, K5, K6, K7>(
        parameters: T, displayRepresentation: @escaping (V0, V1, V2, V3, V4, V5, V6, V7) -> DisplayRepresentation
    ) where T == (K0, K1, K2, K3, K4, K5, K6, K7),
        V0: _IntentValue & Sendable,
        V1: _IntentValue & Sendable,
        V2: _IntentValue & Sendable,
        V3: _IntentValue & Sendable,
        V4: _IntentValue & Sendable,
        V5: _IntentValue & Sendable,
        V6: _IntentValue & Sendable,
        V7: _IntentValue & Sendable,
        P0: IntentParameter<V0>,
        P1: IntentParameter<V1>,
        P2: IntentParameter<V2>,
        P3: IntentParameter<V3>,
        P4: IntentParameter<V4>,
        P5: IntentParameter<V5>,
        P6: IntentParameter<V6>,
        P7: IntentParameter<V7>,
        K0: KeyPath<Intent, P0>,
        K1: KeyPath<Intent, P1>,
        K2: KeyPath<Intent, P2>,
        K3: KeyPath<Intent, P3>,
        K4: KeyPath<Intent, P4>,
        K5: KeyPath<Intent, P5>,
        K6: KeyPath<Intent, P6>,
        K7: KeyPath<Intent, P7>
    {
        self.parameters = parameters
        display = displayRepresentation
    }

    public init<V0, V1, V2, V3, V4, V5, V6, V7, V8, P0, P1, P2, P3, P4, P5, P6, P7, P8, K0, K1, K2, K3, K4, K5, K6, K7, K8>(
        parameters: T, displayRepresentation: @escaping (V0, V1, V2, V3, V4, V5, V6, V7, V8) -> DisplayRepresentation
    ) where T == (K0, K1, K2, K3, K4, K5, K6, K7, K8),
        V0: _IntentValue & Sendable,
        V1: _IntentValue & Sendable,
        V2: _IntentValue & Sendable,
        V3: _IntentValue & Sendable,
        V4: _IntentValue & Sendable,
        V5: _IntentValue & Sendable,
        V6: _IntentValue & Sendable,
        V7: _IntentValue & Sendable,
        V8: _IntentValue & Sendable,
        P0: IntentParameter<V0>,
        P1: IntentParameter<V1>,
        P2: IntentParameter<V2>,
        P3: IntentParameter<V3>,
        P4: IntentParameter<V4>,
        P5: IntentParameter<V5>,
        P6: IntentParameter<V6>,
        P7: IntentParameter<V7>,
        P8: IntentParameter<V8>,
        K0: KeyPath<Intent, P0>,
        K1: KeyPath<Intent, P1>,
        K2: KeyPath<Intent, P2>,
        K3: KeyPath<Intent, P3>,
        K4: KeyPath<Intent, P4>,
        K5: KeyPath<Intent, P5>,
        K6: KeyPath<Intent, P6>,
        K7: KeyPath<Intent, P7>,
        K8: KeyPath<Intent, P8>
    {
        self.parameters = parameters
        display = displayRepresentation
    }

    public init<V0, V1, V2, V3, V4, V5, V6, V7, V8, V9, P0, P1, P2, P3, P4, P5, P6, P7, P8, P9, K0, K1, K2, K3, K4, K5, K6, K7, K8, K9>(
        parameters: T, displayRepresentation: @escaping (V0, V1, V2, V3, V4, V5, V6, V7, V8, V9) -> DisplayRepresentation
    ) where T == (K0, K1, K2, K3, K4, K5, K6, K7, K8, K9),
        V0: _IntentValue & Sendable,
        V1: _IntentValue & Sendable,
        V2: _IntentValue & Sendable,
        V3: _IntentValue & Sendable,
        V4: _IntentValue & Sendable,
        V5: _IntentValue & Sendable,
        V6: _IntentValue & Sendable,
        V7: _IntentValue & Sendable,
        V8: _IntentValue & Sendable,
        V9: _IntentValue & Sendable,
        P0: IntentParameter<V0>,
        P1: IntentParameter<V1>,
        P2: IntentParameter<V2>,
        P3: IntentParameter<V3>,
        P4: IntentParameter<V4>,
        P5: IntentParameter<V5>,
        P6: IntentParameter<V6>,
        P7: IntentParameter<V7>,
        P8: IntentParameter<V8>,
        P9: IntentParameter<V9>,
        K0: KeyPath<Intent, P0>,
        K1: KeyPath<Intent, P1>,
        K2: KeyPath<Intent, P2>,
        K3: KeyPath<Intent, P3>,
        K4: KeyPath<Intent, P4>,
        K5: KeyPath<Intent, P5>,
        K6: KeyPath<Intent, P6>,
        K7: KeyPath<Intent, P7>,
        K8: KeyPath<Intent, P8>,
        K9: KeyPath<Intent, P9>
    {
        self.parameters = parameters
        display = displayRepresentation
    }

    public init<V0, V1, V2, V3, V4, V5, V6, V7, V8, V9, V10, P0, P1, P2, P3, P4, P5, P6, P7, P8, P9, P10, K0, K1, K2, K3, K4, K5, K6, K7, K8, K9, K10>(
        parameters: T, displayRepresentation: @escaping (V0, V1, V2, V3, V4, V5, V6, V7, V8, V9, V10) -> DisplayRepresentation
    ) where T == (K0, K1, K2, K3, K4, K5, K6, K7, K8, K9, K10),
        V0: _IntentValue & Sendable,
        V1: _IntentValue & Sendable,
        V2: _IntentValue & Sendable,
        V3: _IntentValue & Sendable,
        V4: _IntentValue & Sendable,
        V5: _IntentValue & Sendable,
        V6: _IntentValue & Sendable,
        V7: _IntentValue & Sendable,
        V8: _IntentValue & Sendable,
        V9: _IntentValue & Sendable,
        V10: _IntentValue & Sendable,
        P0: IntentParameter<V0>,
        P1: IntentParameter<V1>,
        P2: IntentParameter<V2>,
        P3: IntentParameter<V3>,
        P4: IntentParameter<V4>,
        P5: IntentParameter<V5>,
        P6: IntentParameter<V6>,
        P7: IntentParameter<V7>,
        P8: IntentParameter<V8>,
        P9: IntentParameter<V9>,
        P10: IntentParameter<V10>,
        K0: KeyPath<Intent, P0>,
        K1: KeyPath<Intent, P1>,
        K2: KeyPath<Intent, P2>,
        K3: KeyPath<Intent, P3>,
        K4: KeyPath<Intent, P4>,
        K5: KeyPath<Intent, P5>,
        K6: KeyPath<Intent, P6>,
        K7: KeyPath<Intent, P7>,
        K8: KeyPath<Intent, P8>,
        K9: KeyPath<Intent, P9>,
        K10: KeyPath<Intent, P10>
    {
        self.parameters = parameters
        display = displayRepresentation
    }

    public init<V0, V1, V2, V3, V4, V5, V6, V7, V8, V9, V10, V11, P0, P1, P2, P3, P4, P5, P6, P7, P8, P9, P10, P11, K0, K1, K2, K3, K4, K5, K6, K7, K8, K9, K10, K11>(
        parameters: T, displayRepresentation: @escaping (V0, V1, V2, V3, V4, V5, V6, V7, V8, V9, V10, V11) -> DisplayRepresentation
    ) where T == (K0, K1, K2, K3, K4, K5, K6, K7, K8, K9, K10, K11),
        V0: _IntentValue & Sendable,
        V1: _IntentValue & Sendable,
        V2: _IntentValue & Sendable,
        V3: _IntentValue & Sendable,
        V4: _IntentValue & Sendable,
        V5: _IntentValue & Sendable,
        V6: _IntentValue & Sendable,
        V7: _IntentValue & Sendable,
        V8: _IntentValue & Sendable,
        V9: _IntentValue & Sendable,
        V10: _IntentValue & Sendable,
        V11: _IntentValue & Sendable,
        P0: IntentParameter<V0>,
        P1: IntentParameter<V1>,
        P2: IntentParameter<V2>,
        P3: IntentParameter<V3>,
        P4: IntentParameter<V4>,
        P5: IntentParameter<V5>,
        P6: IntentParameter<V6>,
        P7: IntentParameter<V7>,
        P8: IntentParameter<V8>,
        P9: IntentParameter<V9>,
        P10: IntentParameter<V10>,
        P11: IntentParameter<V11>,
        K0: KeyPath<Intent, P0>,
        K1: KeyPath<Intent, P1>,
        K2: KeyPath<Intent, P2>,
        K3: KeyPath<Intent, P3>,
        K4: KeyPath<Intent, P4>,
        K5: KeyPath<Intent, P5>,
        K6: KeyPath<Intent, P6>,
        K7: KeyPath<Intent, P7>,
        K8: KeyPath<Intent, P8>,
        K9: KeyPath<Intent, P9>,
        K10: KeyPath<Intent, P10>,
        K11: KeyPath<Intent, P11>
    {
        self.parameters = parameters
        display = displayRepresentation
    }

    public init<V0, V1, V2, V3, V4, V5, V6, V7, V8, V9, V10, V11, V12, P0, P1, P2, P3, P4, P5, P6, P7, P8, P9, P10, P11, P12, K0, K1, K2, K3, K4, K5, K6, K7, K8, K9, K10, K11, K12>(
        parameters: T, displayRepresentation: @escaping (V0, V1, V2, V3, V4, V5, V6, V7, V8, V9, V10, V11, V12) -> DisplayRepresentation
    ) where T == (K0, K1, K2, K3, K4, K5, K6, K7, K8, K9, K10, K11, K12),
        V0: _IntentValue & Sendable,
        V1: _IntentValue & Sendable,
        V2: _IntentValue & Sendable,
        V3: _IntentValue & Sendable,
        V4: _IntentValue & Sendable,
        V5: _IntentValue & Sendable,
        V6: _IntentValue & Sendable,
        V7: _IntentValue & Sendable,
        V8: _IntentValue & Sendable,
        V9: _IntentValue & Sendable,
        V10: _IntentValue & Sendable,
        V11: _IntentValue & Sendable,
        V12: _IntentValue & Sendable,
        P0: IntentParameter<V0>,
        P1: IntentParameter<V1>,
        P2: IntentParameter<V2>,
        P3: IntentParameter<V3>,
        P4: IntentParameter<V4>,
        P5: IntentParameter<V5>,
        P6: IntentParameter<V6>,
        P7: IntentParameter<V7>,
        P8: IntentParameter<V8>,
        P9: IntentParameter<V9>,
        P10: IntentParameter<V10>,
        P11: IntentParameter<V11>,
        P12: IntentParameter<V12>,
        K0: KeyPath<Intent, P0>,
        K1: KeyPath<Intent, P1>,
        K2: KeyPath<Intent, P2>,
        K3: KeyPath<Intent, P3>,
        K4: KeyPath<Intent, P4>,
        K5: KeyPath<Intent, P5>,
        K6: KeyPath<Intent, P6>,
        K7: KeyPath<Intent, P7>,
        K8: KeyPath<Intent, P8>,
        K9: KeyPath<Intent, P9>,
        K10: KeyPath<Intent, P10>,
        K11: KeyPath<Intent, P11>,
        K12: KeyPath<Intent, P12>
    {
        self.parameters = parameters
        display = displayRepresentation
    }

    public init<V0, V1, V2, V3, V4, V5, V6, V7, V8, V9, V10, V11, V12, V13, P0, P1, P2, P3, P4, P5, P6, P7, P8, P9, P10, P11, P12, P13, K0, K1, K2, K3, K4, K5, K6, K7, K8, K9, K10, K11, K12, K13>(
        parameters: T, displayRepresentation: @escaping (V0, V1, V2, V3, V4, V5, V6, V7, V8, V9, V10, V11, V12, V13) -> DisplayRepresentation
    ) where T == (K0, K1, K2, K3, K4, K5, K6, K7, K8, K9, K10, K11, K12, K13),
        V0: _IntentValue & Sendable,
        V1: _IntentValue & Sendable,
        V2: _IntentValue & Sendable,
        V3: _IntentValue & Sendable,
        V4: _IntentValue & Sendable,
        V5: _IntentValue & Sendable,
        V6: _IntentValue & Sendable,
        V7: _IntentValue & Sendable,
        V8: _IntentValue & Sendable,
        V9: _IntentValue & Sendable,
        V10: _IntentValue & Sendable,
        V11: _IntentValue & Sendable,
        V12: _IntentValue & Sendable,
        V13: _IntentValue & Sendable,
        P0: IntentParameter<V0>,
        P1: IntentParameter<V1>,
        P2: IntentParameter<V2>,
        P3: IntentParameter<V3>,
        P4: IntentParameter<V4>,
        P5: IntentParameter<V5>,
        P6: IntentParameter<V6>,
        P7: IntentParameter<V7>,
        P8: IntentParameter<V8>,
        P9: IntentParameter<V9>,
        P10: IntentParameter<V10>,
        P11: IntentParameter<V11>,
        P12: IntentParameter<V12>,
        P13: IntentParameter<V13>,
        K0: KeyPath<Intent, P0>,
        K1: KeyPath<Intent, P1>,
        K2: KeyPath<Intent, P2>,
        K3: KeyPath<Intent, P3>,
        K4: KeyPath<Intent, P4>,
        K5: KeyPath<Intent, P5>,
        K6: KeyPath<Intent, P6>,
        K7: KeyPath<Intent, P7>,
        K8: KeyPath<Intent, P8>,
        K9: KeyPath<Intent, P9>,
        K10: KeyPath<Intent, P10>,
        K11: KeyPath<Intent, P11>,
        K12: KeyPath<Intent, P12>,
        K13: KeyPath<Intent, P13>
    {
        self.parameters = parameters
        display = displayRepresentation
    }

    public init<V0, V1, V2, V3, V4, V5, V6, V7, V8, V9, V10, V11, V12, V13, V14, P0, P1, P2, P3, P4, P5, P6, P7, P8, P9, P10, P11, P12, P13, P14, K0, K1, K2, K3, K4, K5, K6, K7, K8, K9, K10, K11, K12, K13, K14>(
        parameters: T, displayRepresentation: @escaping (V0, V1, V2, V3, V4, V5, V6, V7, V8, V9, V10, V11, V12, V13, V14) -> DisplayRepresentation
    ) where T == (K0, K1, K2, K3, K4, K5, K6, K7, K8, K9, K10, K11, K12, K13, K14),
        V0: _IntentValue & Sendable,
        V1: _IntentValue & Sendable,
        V2: _IntentValue & Sendable,
        V3: _IntentValue & Sendable,
        V4: _IntentValue & Sendable,
        V5: _IntentValue & Sendable,
        V6: _IntentValue & Sendable,
        V7: _IntentValue & Sendable,
        V8: _IntentValue & Sendable,
        V9: _IntentValue & Sendable,
        V10: _IntentValue & Sendable,
        V11: _IntentValue & Sendable,
        V12: _IntentValue & Sendable,
        V13: _IntentValue & Sendable,
        V14: _IntentValue & Sendable,
        P0: IntentParameter<V0>,
        P1: IntentParameter<V1>,
        P2: IntentParameter<V2>,
        P3: IntentParameter<V3>,
        P4: IntentParameter<V4>,
        P5: IntentParameter<V5>,
        P6: IntentParameter<V6>,
        P7: IntentParameter<V7>,
        P8: IntentParameter<V8>,
        P9: IntentParameter<V9>,
        P10: IntentParameter<V10>,
        P11: IntentParameter<V11>,
        P12: IntentParameter<V12>,
        P13: IntentParameter<V13>,
        P14: IntentParameter<V14>,
        K0: KeyPath<Intent, P0>,
        K1: KeyPath<Intent, P1>,
        K2: KeyPath<Intent, P2>,
        K3: KeyPath<Intent, P3>,
        K4: KeyPath<Intent, P4>,
        K5: KeyPath<Intent, P5>,
        K6: KeyPath<Intent, P6>,
        K7: KeyPath<Intent, P7>,
        K8: KeyPath<Intent, P8>,
        K9: KeyPath<Intent, P9>,
        K10: KeyPath<Intent, P10>,
        K11: KeyPath<Intent, P11>,
        K12: KeyPath<Intent, P12>,
        K13: KeyPath<Intent, P13>,
        K14: KeyPath<Intent, P14>
    {
        self.parameters = parameters
        display = displayRepresentation
    }

    /// The display representation of a prediction with no parameters.
    func displayRepresentation() -> DisplayRepresentation? { (display as? () -> DisplayRepresentation)?() }
}

/// Several predictions.
public struct TupleIntentPrediction<Intent: AppIntent, T>: IntentPredictionConfiguration {
    let predictions: T
}

/// Lists an intent's predictions.
@resultBuilder
public enum IntentPredictionsBuilder<Intent: AppIntent> {
    public static func buildExpression<A0: IntentPredictionConfiguration>(_ expression: A0) -> A0
    where Intent == A0.Intent {
        expression
    }

    public static func buildBlock<A0: IntentPredictionConfiguration>(_ block: A0) -> A0 where Intent == A0.Intent {
        block
    }
}

/// An intent the system can suggest, with its predictions.
public protocol PredictableIntent: AppIntent {
    associatedtype Prediction: IntentPredictionConfiguration
    @IntentPredictionsBuilder<Self> static var predictionConfiguration: Prediction { get }
}

// MARK: Snippets

/// A snippet intent that shows nothing, to end a snippet's flow.
public struct EmptySnippetIntent: SnippetIntent {
    public static var title: LocalizedStringResource = "Empty Snippet"
    public static var isDiscoverable: Bool = false

    public typealias PerformResult = IntentResultContainer<Never, Never, Never, Never>
    public typealias SummaryContent = IntentParameterSummary<EmptySnippetIntent>

    public static var parameterSummary: IntentParameterSummary<EmptySnippetIntent> { IntentParameterSummary() }

    public init() {}

    public func perform() async throws -> IntentResultContainer<Never, Never, Never, Never> {
        IntentResultContainer<Never, Never, Never, Never>()
    }
}

extension SnippetIntent {
    /// Asks the system to show the snippet again. Nothing shows snippets on Android.
    public static func reload() {}
}

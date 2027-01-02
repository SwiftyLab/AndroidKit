// The system value types intents take and return: people, payment methods, currency amounts, search criteria,
// identifiers of entities and collections of them. Plain values, so they work the same on Android.

import UniformTypeIdentifiers

// MARK: People

/// A person an intent is about, such as the recipient of a message.
public struct IntentPerson: Sendable, Equatable, Codable, DisplayRepresentable, _IntentValue {
    public var name: IntentPerson.Name
    public var isMe: Bool
    public var identifier: IntentPerson.Identifier
    public var handle: IntentPerson.Handle?
    public var aliases: [IntentPerson.Handle]
    public var image: DisplayRepresentation.Image?

    public init(
        identifier: IntentPerson.Identifier, name: IntentPerson.Name, handle: IntentPerson.Handle?,
        aliases: [IntentPerson.Handle] = [], isMe: Bool = false, image: DisplayRepresentation.Image? = nil
    ) {
        self.identifier = identifier
        self.name = name
        self.handle = handle
        self.aliases = aliases
        self.isMe = isMe
        self.image = image
    }

    /// A person known only by a handle, such as a phone number.
    public init(handle: IntentPerson.Handle) {
        self.init(identifier: .unknown, name: .unknown, handle: handle)
    }

    /// What a parameter of people accepts.
    public enum ParameterMode: String, Hashable {
        case contact
        case email
        case phone
        case emailOrPhone
    }

    /// Where the person comes from: a contact, or the app's own records.
    public enum Identifier: Hashable, Sendable, Codable {
        case contact(String)
        case applicationDefined(String)
        case unknown
    }

    /// The person's name, as text or in parts.
    public enum Name: Equatable, Sendable, Codable {
        case displayName(String)
        case components(PersonNameComponents)
        case unknown
    }

    /// A way to reach the person, with what it is (home, work, …).
    public struct Handle: Hashable, Sendable, Codable {
        public enum Value: Hashable, Sendable, Codable {
            case phoneNumber(String)
            case emailAddress(String)
            case applicationDefined(String)
        }

        public enum Label: Hashable, Sendable, Codable {
            case home
            case work
            case iPhone
            case mobile
            case main
            case homeFax
            case workFax
            case pager
            case other
            case school
            case custom(String)
        }

        public var value: IntentPerson.Handle.Value
        public var label: IntentPerson.Handle.Label

        public init(_ value: IntentPerson.Handle.Value, label: IntentPerson.Handle.Label = .other) {
            self.value = value
            self.label = label
        }

        public init(phoneNumber phoneNumberString: String, label: IntentPerson.Handle.Label = .other) {
            self.init(.phoneNumber(phoneNumberString), label: label)
        }

        public init(emailAddress emailAddressString: String, label: IntentPerson.Handle.Label = .other) {
            self.init(.emailAddress(emailAddressString), label: label)
        }

        public init(applicationDefined stringValue: String, label labelString: String? = nil) {
            self.init(.applicationDefined(stringValue), label: labelString.map { .custom($0) } ?? .other)
        }

        var text: String {
            switch value {
            case .phoneNumber(let string), .emailAddress(let string), .applicationDefined(let string): return string
            }
        }
    }

    public static var typeDisplayRepresentation: TypeDisplayRepresentation { "Person" }

    /// The name when there's one, otherwise the handle.
    public var displayRepresentation: DisplayRepresentation {
        let title: String
        switch name {
        case .displayName(let string): title = string
        case .components(let components): title = components._displayName
        case .unknown: title = handle?.text ?? ""
        }
        let subtitle = handle.map(\.text).flatMap { $0 == title ? nil : $0 }
        return DisplayRepresentation(
            title: LocalizedStringResource(String.LocalizationValue(title)),
            subtitle: subtitle.map { LocalizedStringResource(String.LocalizationValue($0)) }, image: image
        )
    }
}

extension PersonNameComponents {
    /// The name's parts in order, or its nickname when it has no other.
    var _displayName: String {
        let parts = [namePrefix, givenName, middleName, familyName, nameSuffix].compactMap { $0 }.filter { !$0.isEmpty }
        return parts.isEmpty ? nickname ?? "" : parts.joined(separator: " ")
    }

    public static var typeDisplayRepresentation: TypeDisplayRepresentation { "Name" }

    /// The name, formatted for the current locale.
    public var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: LocalizedStringResource(String.LocalizationValue(_displayName))
        )
    }
}

// MARK: Payments

/// How a payment is made: a type of account, with its name and a hint such as the last digits.
public struct IntentPaymentMethod: Sendable, DisplayRepresentable, _IntentValue {
    public enum PaymentType: Hashable, Sendable {
        case unknown
        case checking
        case savings
        case brokerage
        case debit
        case credit
        case prepaid
        case store
        case applePay
    }

    public let paymentType: IntentPaymentMethod.PaymentType
    private let nameResource: LocalizedStringResource?
    public let identificationHint: String?
    public let icon: DisplayRepresentation.Image?

    public init(
        type: IntentPaymentMethod.PaymentType, name: LocalizedStringResource? = nil,
        identificationHint: String? = nil, icon: DisplayRepresentation.Image? = nil
    ) {
        paymentType = type
        nameResource = name
        self.identificationHint = identificationHint
        self.icon = icon
    }

    public var name: String? { nameResource.map { String(localized: $0) } }

    public static var typeDisplayRepresentation: TypeDisplayRepresentation { "Payment Method" }

    public var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: nameResource ?? LocalizedStringResource(String.LocalizationValue(String(describing: paymentType))),
            subtitle: identificationHint.map { LocalizedStringResource(String.LocalizationValue($0)) }, image: icon
        )
    }
}

/// An amount of money in a currency, e.g. 12.50 EUR.
public struct IntentCurrencyAmount: Hashable, Sendable, DisplayRepresentable, _IntentValue {
    public let amount: Decimal
    /// The ISO 4217 code, such as "USD".
    public let currencyCode: String

    public init(amount: Decimal, currencyCode: String) {
        self.amount = amount
        self.currencyCode = currencyCode
    }

    public static var typeDisplayRepresentation: TypeDisplayRepresentation { "Currency Amount" }

    /// The amount formatted as currency for the current locale.
    public var displayRepresentation: DisplayRepresentation {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = currencyCode
        let text = formatter.string(from: amount as NSDecimalNumber) ?? "\(amount) \(currencyCode)"
        return DisplayRepresentation(title: LocalizedStringResource(String.LocalizationValue(text)))
    }
}

// MARK: Text and Boolean options

extension String {
    /// How a text parameter is typed in: the keyboard, capitalization and corrections.
    public struct IntentInputOptions {
        public enum KeyboardType: Hashable {
            case `default`
            case asciiCapable
            case numbersAndPunctuation
            case URL
            case numberPad
        }

        public enum CapitalizationType: Hashable {
            case none
            case words
            case sentences
            case allCharacters
        }

        public var keyboardType: String.IntentInputOptions.KeyboardType
        public var capitalizationType: String.IntentInputOptions.CapitalizationType
        public var multiline: Bool
        public var autocorrect: Bool
        public var smartQuotes: Bool
        public var smartDashes: Bool

        public init(
            keyboardType: String.IntentInputOptions.KeyboardType = .asciiCapable,
            capitalizationType: String.IntentInputOptions.CapitalizationType = .sentences, multiline: Bool = false,
            autocorrect: Bool = true, smartQuotes: Bool = true, smartDashes: Bool = true
        ) {
            self.keyboardType = keyboardType
            self.capitalizationType = capitalizationType
            self.multiline = multiline
            self.autocorrect = autocorrect
            self.smartQuotes = smartQuotes
            self.smartDashes = smartDashes
        }
    }
}

extension String.IntentInputOptions: @unchecked Sendable {}

extension Bool {
    /// The names a Boolean parameter shows for its two values, e.g. "On" and "Off".
    public struct IntentDisplayName {
        public let `true`: LocalizedStringResource
        public let `false`: LocalizedStringResource

        public init(true: LocalizedStringResource, false: LocalizedStringResource) {
            self.true = `true`
            self.false = `false`
        }
    }
}

extension Bool.IntentDisplayName: @unchecked Sendable {}

/// How many values a parameter of several values takes.
public struct IntentCollectionSize: Equatable, ExpressibleByIntegerLiteral, Sendable {
    public let min: Int
    public let max: Int

    public init(min: Int, max: Int) {
        self.min = min
        self.max = max
    }

    public init(exactly: Int) {
        self.init(min: exactly, max: exactly)
    }

    public init(integerLiteral value: Int) {
        self.init(exactly: value)
    }

    /// Whether `count` values fit.
    func contains(_ count: Int) -> Bool { count >= min && count <= max }
}

// MARK: Search

/// What a search intent looks for.
public protocol SearchCriteria: _IntentValue, Hashable, Sendable {
    associatedtype SearchScopes = Void
}

/// A search for text.
public struct StringSearchCriteria: SearchCriteria {
    public typealias SearchScopes = [StringSearchScope]
    public var term: String

    public init(term: String) {
        self.term = term
    }
}

/// A search for some of a type's entities.
public struct EntityCollectionSearchCriteria<Entity: AppEntity>: SearchCriteria {
    public typealias SearchScopes = Void
    public var entities: EntityCollection<Entity>

    public init(entities: EntityCollection<Entity>) {
        self.entities = entities
    }
}

/// Where a text search looks.
public enum StringSearchScope: String, AppEnum {
    case general
    case movies
    case tv
    case freeformVideo

    public static var persistentIdentifier: String { "StringSearchScope" }
    public static var typeDisplayRepresentation: TypeDisplayRepresentation = "Search Scope"
    public static var caseDisplayRepresentations: [StringSearchScope: DisplayRepresentation] = [
        .general: "General", .movies: "Movies", .tv: "TV", .freeformVideo: "Videos",
    ]
}

/// The kind of video a play-video intent plays.
public enum VideoCategory: String, AppEnum {
    case movies
    case tv
    case freeform

    public static var persistentIdentifier: String { "VideoCategory" }
    public static var typeDisplayRepresentation: TypeDisplayRepresentation = "Video Category"
    public static var caseDisplayRepresentations: [VideoCategory: DisplayRepresentation] = [
        .movies: "Movies", .tv: "TV", .freeform: "Videos",
    ]
}

// MARK: Entity identifiers

/// An entity's type and identifier, to refer to it from elsewhere (a user activity, a Spotlight item, …).
public struct EntityIdentifier: Hashable, Sendable, CustomStringConvertible {
    public let entityType: any AppEntity.Type
    public let identifier: String

    /// The longest identifier string an entity identifier carries.
    public static let valueMaximumLength: Int = 1024

    public init<Entity: AppEntity>(for entity: Entity) {
        self.init(for: Entity.self, identifier: entity.id)
    }

    public init<Entity: AppEntity>(for entityType: Entity.Type, identifier: Entity.ID) {
        _EntityTypeRegistry.register(entityType)
        self.entityType = entityType
        self.identifier = identifier.entityIdentifierString
    }

    /// An identifier read back from `description`, for an entity type the app has used in this process.
    public init?(activityIdentifier: String) {
        guard let separator = activityIdentifier.firstIndex(of: "/") else { return nil }
        let typeName = String(activityIdentifier[..<separator])
        guard let type = _EntityTypeRegistry.type(named: typeName) else { return nil }
        entityType = type
        identifier = String(activityIdentifier[activityIdentifier.index(after: separator)...])
    }

    /// The entity type's persistent identifier and the entity's identifier, as `Type/identifier`.
    public var description: String { "\(entityType.persistentIdentifier)/\(identifier)" }

    public static func == (lhs: EntityIdentifier, rhs: EntityIdentifier) -> Bool {
        ObjectIdentifier(lhs.entityType) == ObjectIdentifier(rhs.entityType) && lhs.identifier == rhs.identifier
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(ObjectIdentifier(entityType))
        hasher.combine(identifier)
    }
}

/// The entity types `EntityIdentifier`s were made for, so that one can be read back from its description.
enum _EntityTypeRegistry {
    nonisolated(unsafe) private static var types: [String: any AppEntity.Type] = [:]
    private static let lock = NSLock()

    static func register(_ type: any AppEntity.Type) {
        lock.withLock { types[type.persistentIdentifier] = type }
    }

    static func type(named name: String) -> (any AppEntity.Type)? {
        lock.withLock { types[name] }
    }
}

/// An identifier of an entity that has one on this device and another that stays the same across devices.
public struct SyncableEntityIdentifier<LocalID: EntityIdentifierConvertible & Sendable,
    StableID: EntityIdentifierConvertible & Sendable>: Sendable
{
    public let local: LocalID?
    public let stable: StableID?

    public init(local: LocalID, stable: StableID) {
        self.local = local
        self.stable = stable
    }

    init(local: LocalID?, stable: StableID?) {
        self.local = local
        self.stable = stable
    }
}

extension SyncableEntityIdentifier: Equatable, Hashable, EntityIdentifierConvertible, CustomStringConvertible {
    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.entityIdentifierString == rhs.entityIdentifierString }
    public func hash(into hasher: inout Hasher) { hasher.combine(entityIdentifierString) }

    /// Both identifiers, each escaped, joined by a newline (which escaping keeps out of them).
    public var entityIdentifierString: String {
        func escape(_ string: String?) -> String {
            string.map { "+" + ($0.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? $0) } ?? "-"
        }
        return escape(local?.entityIdentifierString) + "\n" + escape(stable?.entityIdentifierString)
    }

    public static func entityIdentifier(for string: String) -> SyncableEntityIdentifier<LocalID, StableID>? {
        let parts = string.split(separator: "\n", omittingEmptySubsequences: false)
        guard parts.count == 2 else { return nil }
        func unescape(_ part: Substring) -> String?? {
            if part == "-" { return .some(nil) }
            guard part.first == "+" else { return nil }
            return .some(String(part.dropFirst()).removingPercentEncoding)
        }
        guard let local = unescape(parts[0]), let stable = unescape(parts[1]) else { return nil }
        let localID = local.flatMap(LocalID.entityIdentifier(for:))
        let stableID = stable.flatMap(StableID.entityIdentifier(for:))
        if local != nil && localID == nil || stable != nil && stableID == nil { return nil }
        return SyncableEntityIdentifier(local: localID, stable: stableID)
    }

    public var description: String {
        "SyncableEntityIdentifier(local: \(local.map { "\($0)" } ?? "nil"), stable: \(stable.map { "\($0)" } ?? "nil"))"
    }
}

extension SyncableEntityIdentifier where LocalID == StableID {
    /// An identifier that's the same on every device.
    public init(id: LocalID) {
        self.init(local: id, stable: id)
    }
}

/// An entity whose identifier syncs across devices.
public protocol SyncableEntity: AppEntity {}

/// An entity that is a file, identified by its URL or, before it's saved, by a draft identifier.
public protocol FileEntity: AppEntity where ID == FileEntityIdentifier {
    static var supportedContentTypes: [UTType] { get }
}

/// The identifier of a file entity: a file's URL, or a draft's identifier.
public struct FileEntityIdentifier: Hashable, Sendable, Codable, EntityIdentifierConvertible {
    private enum Storage: Hashable, Codable {
        case file(URL)
        case draft(String)
    }

    private let storage: Storage

    /// The identifier of the file at `url`, which has to be a file URL.
    public static func file(url: URL) throws -> FileEntityIdentifier {
        guard url.isFileURL else { throw CocoaError(.fileReadUnsupportedScheme, userInfo: [NSURLErrorKey: url]) }
        return FileEntityIdentifier(storage: .file(url.standardizedFileURL))
    }

    public static func draft(identifier: String) -> FileEntityIdentifier {
        FileEntityIdentifier(storage: .draft(identifier))
    }

    public var fileURL: URL? {
        get async throws {
            if case .file(let url) = storage { return url }
            return nil
        }
    }

    public var draftIdentifier: String? {
        if case .draft(let identifier) = storage { return identifier }
        return nil
    }

    public var isDraft: Bool { draftIdentifier != nil }

    public var entityIdentifierString: String {
        switch storage {
        case .file(let url): return "file:" + url.absoluteString
        case .draft(let identifier): return "draft:" + identifier
        }
    }

    public static func entityIdentifier(for entityIdentifierString: String) -> FileEntityIdentifier? {
        if entityIdentifierString.hasPrefix("draft:") {
            return .draft(identifier: String(entityIdentifierString.dropFirst(6)))
        }
        if entityIdentifierString.hasPrefix("file:"), let url = URL(string: String(entityIdentifierString.dropFirst(5))) {
            return try? .file(url: url)
        }
        return nil
    }
}

extension Float: EntityIdentifierConvertible {
    public var entityIdentifierString: String { String(self) }
    public static func entityIdentifier(for entityIdentifierString: String) -> Float? { Float(entityIdentifierString) }
}

// MARK: Entity collections

/// A value that's a collection of entities.
public protocol AppEntityCollectionValue: _IntentValue {}

extension Array: AppEntityCollectionValue where Element: AppEntity {}

/// Some entities of a type, by identifier, with the entities themselves when they're known.
public struct EntityCollection<Entity: AppEntity>: Sendable {
    public var identifiers: [Entity.ID]
    private var known: [Entity]

    public init(identifiers: [Entity.ID] = []) {
        self.identifiers = identifiers
        known = []
    }

    public init(entities: [Entity]) {
        identifiers = entities.map(\.id)
        known = entities
    }

    public mutating func append(_ entity: Entity) {
        identifiers.append(entity.id)
        known.append(entity)
    }

    public mutating func append(_ identifier: Entity.ID) {
        identifiers.append(identifier)
    }

    public mutating func append<S: Sequence>(contentsOf entities: S) where S.Element == Entity {
        for entity in entities { append(entity) }
    }

    public mutating func remove(_ identifier: Entity.ID) {
        identifiers.removeAll { $0 == identifier }
        known.removeAll { $0.id == identifier }
    }

    public func contains(_ identifier: Entity.ID) -> Bool { identifiers.contains(identifier) }

    public mutating func append(contentsOf newIdentifiers: [Entity.ID]) {
        identifiers.append(contentsOf: newIdentifiers)
    }

    public mutating func remove(_ entity: Entity) { remove(entity.id) }

    public func contains(_ entity: Entity) -> Bool { contains(entity.id) }

    /// The entities, from those the collection was made with and, for the rest, the entity's default query.
    public func resolvedEntities() async throws -> [Entity] {
        let missing = identifiers.filter { id in !known.contains { $0.id == id } }
        let found = missing.isEmpty ? [] : try await Entity.defaultQuery.entities(for: missing)
        return identifiers.compactMap { id in known.first { $0.id == id } ?? found.first { $0.id == id } }
    }
}

extension EntityCollection: Equatable {
    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.identifiers == rhs.identifiers }
}

extension EntityCollection: Hashable {
    public func hash(into hasher: inout Hasher) { hasher.combine(identifiers) }
}

extension EntityCollection: Collection {
    public typealias Index = Int
    public typealias Indices = DefaultIndices<EntityCollection<Entity>>
    public typealias Iterator = IndexingIterator<EntityCollection<Entity>>
    public typealias SubSequence = Slice<EntityCollection<Entity>>

    public var startIndex: Int { identifiers.startIndex }
    public var endIndex: Int { identifiers.endIndex }
    public func index(after i: Int) -> Int { i + 1 }
    public subscript(position: Int) -> Entity.ID { identifiers[position] }
    public var count: Int { identifiers.count }
    public var isEmpty: Bool { identifiers.isEmpty }
}

extension EntityCollection: ExpressibleByArrayLiteral {
    public init(arrayLiteral elements: Entity.ID...) {
        self.init(identifiers: elements)
    }
}

extension EntityCollection: AppEntityCollectionValue {
    public typealias ValueType = Entity
    public typealias UnwrappedType = EntityCollection<Entity>
}

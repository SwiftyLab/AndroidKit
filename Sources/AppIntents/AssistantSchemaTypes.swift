// The protocols the schema macros conform a type to, and the traits `@AppIntent(_:)` and `@AppEntity(_:)` take.
// On Android a schema type is an ordinary intent, entity or enum: these give it the title and display
// representations a schema implies, so it needs no more than it does on iOS. No assistant reads them.

// MARK: Schema conformances

/// An intent that follows an assistant schema.
public protocol AssistantIntent: AppIntent {}

/// An entity that follows an assistant schema.
public protocol AssistantEntity: AppEntity {}

/// An enum that follows an assistant schema.
public protocol AssistantEnum: AppEnum {}

/// An intent made by `@AppIntent(schema:)` or `@AssistantIntent(schema:)`.
public protocol AssistantSchemaIntent: AssistantIntent {
    static var isAssistantOnly: Bool { get }
    /// The schema `@AppIntent(schema:)` names; the macro provides it.
    static var __appSchemaIntent: AppSchema { get }
    /// The schema `@AssistantIntent(schema:)` names, as its identifier; the macro provides it.
    static var __assistantSchemaIntent: String { get }
}

extension AssistantSchemaIntent {
    public static var isAssistantOnly: Bool { false }
    public static var __appSchemaIntent: AppSchema { AppSchema(identifier: "", kind: "intent") }
    public static var __assistantSchemaIntent: String { "" }

    /// The schema's member name in words ("Create Album" for `.photos.createAlbum`), or the type's.
    public static var title: LocalizedStringResource {
        LocalizedStringResource(String.LocalizationValue(
            _schemaTitle([__appSchemaIntent.identifier, __assistantSchemaIntent], type: Self.self, dropping: "Intent")
        ))
    }
}

/// An entity made by `@AppEntity(schema:)` or `@AssistantEntity(schema:)`.
public protocol AssistantSchemaEntity: AssistantEntity {
    static var isAssistantOnly: Bool { get }
    static var __appSchemaEntity: AppSchema { get }
    static var __assistantSchemaEntity: String { get }
}

extension AssistantSchemaEntity {
    public static var isAssistantOnly: Bool { false }
    public static var __appSchemaEntity: AppSchema { AppSchema(identifier: "", kind: "entity") }
    public static var __assistantSchemaEntity: String { "" }

    /// The schema's member name in words ("Asset" for `.photos.asset`), or the type's.
    public static var typeDisplayRepresentation: TypeDisplayRepresentation {
        TypeDisplayRepresentation(name: LocalizedStringResource(String.LocalizationValue(
            _schemaTitle([__appSchemaEntity.identifier, __assistantSchemaEntity], type: Self.self, dropping: "Entity")
        )))
    }
}

/// An enum made by `@AppEnum(schema:)` or `@AssistantEnum(schema:)`.
public protocol AssistantSchemaEnum: AssistantEnum {
    static var isAssistantOnly: Bool { get }
    static var __appSchemaEnum: AppSchema { get }
    static var __assistantSchemaEnum: String { get }
}

extension AssistantSchemaEnum {
    public static var isAssistantOnly: Bool { false }
    public static var __appSchemaEnum: AppSchema { AppSchema(identifier: "", kind: "enum") }
    public static var __assistantSchemaEnum: String { "" }

    /// The schema's member name in words, or the type's.
    public static var typeDisplayRepresentation: TypeDisplayRepresentation {
        TypeDisplayRepresentation(name: LocalizedStringResource(String.LocalizationValue(
            _schemaTitle([__appSchemaEnum.identifier, __assistantSchemaEnum], type: Self.self, dropping: "Enum")
        )))
    }

    /// Each case's name in words: "Black And White" for `blackAndWhite`.
    public static var caseDisplayRepresentations: [Self: DisplayRepresentation] {
        Dictionary(uniqueKeysWithValues: allCases.map { value in
            (value, DisplayRepresentation(title: LocalizedStringResource(String.LocalizationValue(
                _words(String(describing: value))
            ))))
        })
    }
}

extension AppSchema {
    init(identifier: String, kind: String) {
        self.identifier = identifier
        self.kind = kind
    }
}

/// The schema `@AppIntent(schema:)` and its siblings record.
public func _appSchema(intent schema: some AppSchemaIntent) -> AppSchema { AppSchema(schema) }
public func _appSchema(entity schema: some AppSchemaEntity) -> AppSchema { AppSchema(schema) }
public func _appSchema(enum schema: some AppSchemaEnum) -> AppSchema { AppSchema(schema) }

/// The identifier of an `AssistantSchemas` value, which `@AssistantIntent(schema:)` and its siblings record.
public func _assistantSchemaIdentifier(intent schema: some AssistantSchemas.Intent) -> String {
    (schema as? AssistantSchemas.IntentSchema)?.identifier ?? ""
}

public func _assistantSchemaIdentifier(entity schema: some AssistantSchemas.Entity) -> String {
    (schema as? AssistantSchemas.EntitySchema)?.identifier ?? ""
}

public func _assistantSchemaIdentifier(enum schema: some AssistantSchemas.Enum) -> String {
    (schema as? AssistantSchemas.EnumSchema)?.identifier ?? ""
}

/// The last part of the first non-empty identifier in words, else the type's name in words without `suffix`.
func _schemaTitle(_ identifiers: [String], type: Any.Type, dropping suffix: String) -> String {
    if let identifier = identifiers.first(where: { !$0.isEmpty }), let member = identifier.split(separator: ".").last {
        return _words(String(member))
    }
    var name = String(describing: type)
    if name.hasSuffix(suffix), name.count > suffix.count { name.removeLast(suffix.count) }
    return _words(name)
}

/// `createAlbum` → "Create Album", `URLBookmark` → "URL Bookmark".
func _words(_ name: String) -> String {
    var words: [String] = []
    var current = ""
    let characters = Array(name)
    for (index, character) in characters.enumerated() {
        if character == "_" || character == " " {
            if !current.isEmpty { words.append(current); current = "" }
            continue
        }
        let next = index + 1 < characters.count ? characters[index + 1] : nil
        let previous = index > 0 ? characters[index - 1] : nil
        // A new word at a capital after a lowercase letter or digit, or at the last capital of an acronym.
        if character.isUppercase, !current.isEmpty,
           previous.map({ $0.isLowercase || $0.isNumber }) == true || next.map(\.isLowercase) == true {
            words.append(current)
            current = ""
        }
        current.append(character)
    }
    if !current.isEmpty { words.append(current) }
    return words.map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: " ")
}

// MARK: Traits

/// What `@AppIntent(_:)` marks an intent as: `.tool`.
public struct AppIntentTraits: SetAlgebra, Sendable, Hashable {
    public typealias Element = AppIntentTraits
    public typealias ArrayLiteralElement = AppIntentTraits.Element
    private var bits: UInt

    private init(bits: UInt) { self.bits = bits }
    public init() { bits = 0 }

    /// An intent the system's language model can call. Recorded only: Android has no such model.
    public static let tool = AppIntentTraits(bits: 1 << 0)

    public func contains(_ member: AppIntentTraits) -> Bool { bits & member.bits == member.bits }
    public func union(_ other: AppIntentTraits) -> AppIntentTraits { AppIntentTraits(bits: bits | other.bits) }
    public func intersection(_ other: AppIntentTraits) -> AppIntentTraits { AppIntentTraits(bits: bits & other.bits) }
    public func symmetricDifference(_ other: AppIntentTraits) -> AppIntentTraits { AppIntentTraits(bits: bits ^ other.bits) }

    @discardableResult
    public mutating func insert(_ newMember: AppIntentTraits) -> (inserted: Bool, memberAfterInsert: AppIntentTraits) {
        let inserted = !contains(newMember)
        bits |= newMember.bits
        return (inserted, newMember)
    }

    @discardableResult
    public mutating func remove(_ member: AppIntentTraits) -> AppIntentTraits? {
        let removed = intersection(member)
        bits &= ~member.bits
        return removed.isEmpty ? nil : removed
    }

    @discardableResult
    public mutating func update(with newMember: AppIntentTraits) -> AppIntentTraits? {
        let present = intersection(newMember)
        bits |= newMember.bits
        return present.isEmpty ? nil : present
    }

    public mutating func formUnion(_ other: AppIntentTraits) { bits |= other.bits }
    public mutating func formIntersection(_ other: AppIntentTraits) { bits &= other.bits }
    public mutating func formSymmetricDifference(_ other: AppIntentTraits) { bits ^= other.bits }

    public static func == (a: AppIntentTraits, b: AppIntentTraits) -> Bool { a.bits == b.bits }
}

/// What `@AppEntity(_:)` marks an entity as: `.generable`.
public struct AppEntityTraits: SetAlgebra, Sendable, Hashable {
    public typealias Element = AppEntityTraits
    public typealias ArrayLiteralElement = AppEntityTraits.Element
    private var bits: UInt

    private init(bits: UInt) { self.bits = bits }
    public init() { bits = 0 }

    /// An entity a language model can make. Recorded only: Android has no such model.
    public static let generable = AppEntityTraits(bits: 1 << 0)

    public func contains(_ member: AppEntityTraits) -> Bool { bits & member.bits == member.bits }
    public func union(_ other: AppEntityTraits) -> AppEntityTraits { AppEntityTraits(bits: bits | other.bits) }
    public func intersection(_ other: AppEntityTraits) -> AppEntityTraits { AppEntityTraits(bits: bits & other.bits) }
    public func symmetricDifference(_ other: AppEntityTraits) -> AppEntityTraits { AppEntityTraits(bits: bits ^ other.bits) }

    @discardableResult
    public mutating func insert(_ newMember: AppEntityTraits) -> (inserted: Bool, memberAfterInsert: AppEntityTraits) {
        let inserted = !contains(newMember)
        bits |= newMember.bits
        return (inserted, newMember)
    }

    @discardableResult
    public mutating func remove(_ member: AppEntityTraits) -> AppEntityTraits? {
        let removed = intersection(member)
        bits &= ~member.bits
        return removed.isEmpty ? nil : removed
    }

    @discardableResult
    public mutating func update(with newMember: AppEntityTraits) -> AppEntityTraits? {
        let present = intersection(newMember)
        bits |= newMember.bits
        return present.isEmpty ? nil : present
    }

    public mutating func formUnion(_ other: AppEntityTraits) { bits |= other.bits }
    public mutating func formIntersection(_ other: AppEntityTraits) { bits &= other.bits }
    public mutating func formSymmetricDifference(_ other: AppEntityTraits) { bits ^= other.bits }

    public static func == (a: AppEntityTraits, b: AppEntityTraits) -> Bool { a.bits == b.bits }
}

/// An intent the system's language model can call (`@AppIntent(.tool)`). On Android it's an ordinary intent.
public protocol ToolIntent: AppIntent {}

/// An entity a language model can make (`@AppEntity(.generable)`). On Android it's an ordinary transient entity.
public protocol GenerableEntity: TransientAppEntity {}

// The types an intent parameter or entity property can hold, and the identifiers entities use.

import UniformTypeIdentifiers

/// A type an intent parameter or entity property can hold. `ValueType` is what asking for a value gives back:
/// the wrapped type for an optional.
/// `Specification` is the resolvers a parameter of the type has unless it declares its own.
public protocol _IntentValue {
    associatedtype ValueType: _IntentValue = Self
    associatedtype UnwrappedType: _IntentValue = Self
    associatedtype Specification: ResolverSpecification = EmptyResolverSpecification<Self>
    where Specification.Output == UnwrappedType
    static var defaultResolverSpecification: Specification { get }
}

extension _IntentValue where Specification == EmptyResolverSpecification<Self> {
    public static var defaultResolverSpecification: EmptyResolverSpecification<Self> { EmptyResolverSpecification() }
}

extension Optional: _IntentValue where Wrapped: _IntentValue {
    public typealias ValueType = Wrapped.ValueType
    public typealias UnwrappedType = Wrapped.UnwrappedType
    public typealias Specification = EmptyResolverSpecification<Wrapped.UnwrappedType>
    public static var defaultResolverSpecification: EmptyResolverSpecification<Wrapped.UnwrappedType> {
        EmptyResolverSpecification()
    }
}

/// A parameter of several values: its `ValueType` is the element's, as asking for a value gives one element.
extension Array: _IntentValue where Element: _IntentValue {
    public typealias ValueType = Element
    public typealias UnwrappedType = [Element]
    public typealias Specification = EmptyResolverSpecification<[Element]>
    public typealias UnderlyingSequence = [Element]
    public static var defaultResolverSpecification: EmptyResolverSpecification<[Element]> { EmptyResolverSpecification() }
}

extension Set: _IntentValue where Element: _IntentValue & Hashable {
    public typealias ValueType = Element
    public typealias UnwrappedType = Set<Element>
    public typealias Specification = EmptyResolverSpecification<Set<Element>>
    public typealias UnderlyingSequence = Set<Element>
    public static var defaultResolverSpecification: EmptyResolverSpecification<Set<Element>> { EmptyResolverSpecification() }
}

extension Float: _IntentValue {}
extension Decimal: _IntentValue {}
extension Never: _IntentValue {}
extension Measurement: _IntentValue {}

/// A type with an identifier the system keeps across runs: by default, its type name.
public protocol PersistentlyIdentifiable {
    static var persistentIdentifier: String { get }
}

extension PersistentlyIdentifiable {
    public static var persistentIdentifier: String { String(describing: Self.self) }
}

/// The app's own value types for intents: entities and enums.
public protocol AppValue: PersistentlyIdentifiable, TypeDisplayRepresentable, _IntentValue, Sendable {}

/// An entity identifier that converts to and from a string.
public protocol EntityIdentifierConvertible {
    var entityIdentifierString: String { get }
    static func entityIdentifier(for entityIdentifierString: String) -> Self?
}

extension String: EntityIdentifierConvertible {
    public var entityIdentifierString: String { self }
    public static func entityIdentifier(for entityIdentifierString: String) -> String? { entityIdentifierString }
}

extension UUID: EntityIdentifierConvertible {
    public var entityIdentifierString: String { uuidString }
    public static func entityIdentifier(for entityIdentifierString: String) -> UUID? {
        UUID(uuidString: entityIdentifierString)
    }
}

extension Int: EntityIdentifierConvertible {
    public var entityIdentifierString: String { String(self) }
    public static func entityIdentifier(for entityIdentifierString: String) -> Int? { Int(entityIdentifierString) }
}

/// A file passed to or from an intent: its data, or the URL it's at.
public struct IntentFile: Sendable, Hashable, Codable, DisplayRepresentable, _IntentValue {
    public enum IntentFileError: Error, Hashable, Sendable, CustomNSError {
        case failedToLoadData
        case failedToLoadFile

        public static var errorDomain: String { "AppIntents.IntentFile.IntentFileError" }
        public var errorCode: Int { self == .failedToLoadData ? 1 : 2 }
        public var errorUserInfo: [String: Any] { [:] }
    }

    private let storedData: Data?
    public let fileURL: URL?
    public var filename: String
    public var type: UTType?
    /// Whether the file is deleted once the intent finishes. Nothing deletes it on Android.
    public var removedOnCompletion: Bool = false

    public init(data: Data, filename: String, type: UTType? = nil) {
        storedData = data
        fileURL = nil
        self.filename = filename
        self.type = type
    }

    public init(fileURL: URL, filename: String? = nil, type: UTType? = nil) {
        storedData = nil
        self.fileURL = fileURL
        self.filename = filename ?? fileURL.lastPathComponent
        self.type = type ?? UTType(filenameExtension: fileURL.pathExtension)
    }

    private enum CodingKeys: String, CodingKey {
        case data, fileURL, filename, type, removedOnCompletion
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        storedData = try container.decodeIfPresent(Data.self, forKey: .data)
        fileURL = try container.decodeIfPresent(URL.self, forKey: .fileURL)
        filename = try container.decode(String.self, forKey: .filename)
        type = try container.decodeIfPresent(String.self, forKey: .type).flatMap { UTType($0) }
        removedOnCompletion = try container.decodeIfPresent(Bool.self, forKey: .removedOnCompletion) ?? false
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(storedData, forKey: .data)
        try container.encodeIfPresent(fileURL, forKey: .fileURL)
        try container.encode(filename, forKey: .filename)
        try container.encodeIfPresent(type?.identifier, forKey: .type)
        try container.encode(removedOnCompletion, forKey: .removedOnCompletion)
    }

    /// The file's contents; empty if the file can't be read.
    public var data: Data {
        if let storedData { return storedData }
        return fileURL.flatMap { try? Data(contentsOf: $0) } ?? Data()
    }

    public func data(contentType: UTType) async throws -> Data {
        if let storedData { return storedData }
        guard let fileURL, let data = try? Data(contentsOf: fileURL) else { throw IntentFileError.failedToLoadData }
        return data
    }

    /// The type the file has, which is the only one it's offered as.
    public var availableContentTypes: [UTType] { type.map { [$0] } ?? [] }

    /// A file URL with the contents: the file itself when it has one, otherwise a new file in
    /// `destinationDirectory` (by default the temporary directory).
    public func file(contentType: UTType, destinationDirectory: URL? = nil) async throws
        -> (fileURL: URL, openedInPlace: Bool)
    {
        if let fileURL, storedData == nil {
            guard FileManager.default.fileExists(atPath: fileURL.path) else { throw IntentFileError.failedToLoadFile }
            return (fileURL, true)
        }
        let directory = destinationDirectory ?? FileManager.default.temporaryDirectory
        let destination = directory.appendingPathComponent(filename.isEmpty ? UUID().uuidString : filename)
        do {
            try data.write(to: destination)
        } catch {
            throw IntentFileError.failedToLoadFile
        }
        return (destination, false)
    }

    /// Calls `fileHandler` with a file URL of the contents and whether it's the file itself.
    public func withFile<Result>(
        contentType: UTType, allowOpenInPlace: Bool = false, fileHandler: @escaping (URL, Bool) async throws -> Result
    ) async throws -> Result {
        if allowOpenInPlace, let fileURL, storedData == nil { return try await fileHandler(fileURL, true) }
        let copy = try await file(contentType: contentType, destinationDirectory: nil)
        if copy.openedInPlace { return try await fileHandler(copy.fileURL, true) }
        defer { try? FileManager.default.removeItem(at: copy.fileURL) }
        return try await fileHandler(copy.fileURL, false)
    }

    public static var typeDisplayRepresentation: TypeDisplayRepresentation { "File" }

    public var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: LocalizedStringResource(String.LocalizationValue(filename)))
    }
}

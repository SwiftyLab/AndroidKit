import Foundation

/// Where a coordinator keeps objects. SQLite and binary stores are files written whole at each save; in-memory
/// stores keep their objects until they're removed.
open class NSPersistentStore: NSObject, @unchecked Sendable {
    /// A store type, by name.
    public struct StoreType: RawRepresentable, Hashable, Sendable {
        public var rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let sqlite = StoreType(rawValue: NSSQLiteStoreType)
        public static let binary = StoreType(rawValue: NSBinaryStoreType)
        public static let inMemory = StoreType(rawValue: NSInMemoryStoreType)
    }

    weak var _coordinator: NSPersistentStoreCoordinator?
    private let _configurationName: String
    private let _options: [AnyHashable: Any]?
    var _type: String
    /// Rows by entity name, then primary key.
    var _tables: [String: [Int64: _CDRow]] = [:]
    var _nextPK: [String: Int64] = [:]
    /// The store's persistent history, when it tracks it.
    var _history = _CDHistory()
    private var _metadata: [String: Any] = [:]

    public init(persistentStoreCoordinator root: NSPersistentStoreCoordinator?, configurationName name: String?, at url: URL, options: [AnyHashable: Any]? = nil) {
        _coordinator = root
        _configurationName = name ?? "PF_DEFAULT_CONFIGURATION_NAME"
        _options = options
        self.url = url
        _type = NSSQLiteStoreType
        super.init()
        isReadOnly = (options?[NSReadOnlyPersistentStoreOption] as? Bool) ?? false
        _metadata = [NSStoreUUIDKey: UUID().uuidString, NSStoreTypeKey: _type]
    }

    /// The metadata of the store file at `url`.
    open class func metadataForPersistentStore(with url: URL) throws -> [String: Any] {
        try _CDStoreFile.read(url).metadata
    }

    /// Replaces the metadata of the store file at `url`.
    open class func setMetadata(_ metadata: [String: Any]?, forPersistentStoreAt url: URL) throws {
        var file = try _CDStoreFile.read(url)
        file.metadata = metadata ?? [:]
        try file.write(to: url)
    }

    open class func migrationManagerClass() -> AnyClass { NSObject.self }

    open var persistentStoreCoordinator: NSPersistentStoreCoordinator? { _coordinator }
    open var configurationName: String { _configurationName }
    open var options: [AnyHashable: Any]? { _options }
    open var url: URL?
    open var type: String { _type }
    open var isReadOnly = false

    open var identifier: String! {
        get { _metadata[NSStoreUUIDKey] as? String }
        set { _metadata[NSStoreUUIDKey] = newValue }
    }

    open var metadata: [String: Any]! {
        get { _metadata }
        set {
            var value = newValue ?? [:]
            if value[NSStoreUUIDKey] == nil { value[NSStoreUUIDKey] = identifier }
            value[NSStoreTypeKey] = _type
            _metadata = value
        }
    }

    /// Reads the store's metadata from its file, if there is one.
    open func loadMetadata() throws {
        guard _type != NSInMemoryStoreType, let url, FileManager.default.fileExists(atPath: url.path) else { return }
        _metadata = try _CDStoreFile.read(url).metadata
    }

    open func didAdd(to coordinator: NSPersistentStoreCoordinator) {}
    open func willRemove(from coordinator: NSPersistentStoreCoordinator?) {}

    // MARK: Rows

    var _keepsFile: Bool { _type != NSInMemoryStoreType && url != nil }

    func _load() throws {
        guard _keepsFile, let url, FileManager.default.fileExists(atPath: url.path) else { return }
        let file = try _CDStoreFile.read(url)
        _tables = file.tables
        _nextPK = file.nextPK
        _history = file.history ?? _CDHistory()
        var metadata = file.metadata
        metadata[NSStoreTypeKey] = _type
        _metadata = metadata
    }

    func _newPK(for entity: NSEntityDescription) -> Int64 {
        let name = entity.name ?? ""
        let next = (_nextPK[name] ?? 1)
        _nextPK[name] = next + 1
        return next
    }

    func _id(entity: NSEntityDescription, pk: Int64) -> NSManagedObjectID {
        NSManagedObjectID(entity: entity, key: .permanent(pk), store: self)
    }
}

// MARK: Store files

/// A store file: JSON with the metadata and every row, values tagged with their type.
struct _CDStoreFile {
    static let format = "AndroidKit CoreData store 1"
    var metadata: [String: Any]
    var tables: [String: [Int64: _CDRow]]
    var nextPK: [String: Int64]
    var history: _CDHistory? = nil

    private struct Encoded: Codable {
        var format: String
        var metadata: Data
        var nextPK: [String: Int64]
        var tables: [String: [String: [String: StoredValue]]]
        var history: _CDHistory?
    }

    struct EntityRef: Codable { var entity: String; var pk: Int64; var store: String? }

    enum StoredValue: Codable {
        case string(String)
        case integer(Int64)
        case double(Double)
        case float(Float)
        case bool(Bool)
        case decimal(String)
        case date(Double)
        case data(Data)
        case uuid(String)
        case url(String)
        case plist(Data)
        case archived(Data)
        case objectID(String)
        case refs([EntityRef])
    }

    static func read(_ url: URL) throws -> _CDStoreFile {
        guard let data = FileManager.default.contents(atPath: url.path) else {
            throw _CDErrors.store(.persistentStoreOpen, "The store file can't be read", url: url)
        }
        let encoded: Encoded
        do {
            encoded = try JSONDecoder().decode(Encoded.self, from: data)
        } catch {
            throw _CDErrors.store(.persistentStoreInvalidType, "The file isn't a store this platform reads", url: url, underlying: error)
        }
        guard encoded.format == format else {
            throw _CDErrors.store(.persistentStoreIncompatibleVersionHash, "The store was written in another format", url: url)
        }
        let metadata = (try? PropertyListSerialization.propertyList(from: encoded.metadata, format: nil)) as? [String: Any] ?? [:]
        // Rows are decoded once the coordinator knows the model (object IDs need entities), so keep them encoded.
        var tables: [String: [Int64: _CDRow]] = [:]
        for (entity, rows) in encoded.tables {
            var table: [Int64: _CDRow] = [:]
            for (key, values) in rows {
                guard let pk = Int64(key) else { continue }
                table[pk] = values.mapValues { _CDPendingValue(stored: $0) as Any }
            }
            tables[entity] = table
        }
        return _CDStoreFile(metadata: metadata, tables: tables, nextPK: encoded.nextPK, history: encoded.history)
    }

    func write(to url: URL) throws {
        var tablesOut: [String: [String: [String: StoredValue]]] = [:]
        for (entity, rows) in tables {
            var out: [String: [String: StoredValue]] = [:]
            for (pk, row) in rows {
                var values: [String: StoredValue] = [:]
                for (key, value) in row {
                    if let stored = Self.encode(value) { values[key] = stored }
                }
                out[String(pk)] = values
            }
            tablesOut[entity] = out
        }
        let plistMetadata = metadata.filter { PropertyListSerialization.propertyList($0.value, isValidFor: .binary) }
        let metadataData = (try? PropertyListSerialization.data(fromPropertyList: plistMetadata, format: .binary, options: 0)) ?? Data()
        let encoded = Encoded(format: Self.format, metadata: metadataData, nextPK: nextPK, tables: tablesOut,
                              history: history.flatMap { $0.transactions.isEmpty && $0.nextTransaction == 1 ? nil : $0 })
        let data = try JSONEncoder().encode(encoded)
        try data.write(to: url, options: .atomic)
    }

    static func encode(_ value: Any) -> StoredValue? {
        switch value {
        case let pending as _CDPendingValue: return pending.stored
        case let v as String: return .string(v)
        case let v as Bool: return .bool(v)
        case let v as Int16: return .integer(Int64(v))
        case let v as Int32: return .integer(Int64(v))
        case let v as Int64: return .integer(v)
        case let v as Int: return .integer(Int64(v))
        case let v as Double: return .double(v)
        case let v as Float: return .float(v)
        case let v as Decimal: return .decimal(NSDecimalNumber(decimal: v).stringValue)
        case let v as Date: return .date(v.timeIntervalSinceReferenceDate)
        case let v as Data: return .data(v)
        case let v as UUID: return .uuid(v.uuidString)
        case let v as URL: return .url(v.absoluteString)
        case let v as NSManagedObjectID: return .objectID(v.uriRepresentation().absoluteString)
        case let ids as [NSManagedObjectID]:
            return .refs(ids.compactMap { id in
                guard case .permanent(let pk) = id._key else { return nil }
                return EntityRef(entity: id.entity.name ?? "", pk: pk, store: id._storeIdentifier)
            })
        default:
            if PropertyListSerialization.propertyList(value, isValidFor: .binary),
               let data = try? PropertyListSerialization.data(fromPropertyList: value, format: .binary, options: 0) {
                return .plist(data)
            }
            if let object = value as? NSObject, object is NSCoding,
               let data = try? NSKeyedArchiver.archivedData(withRootObject: object, requiringSecureCoding: false) {
                return .archived(data)
            }
            return nil
        }
    }
}

/// A value read from a store file before the coordinator turned it back into its type (object IDs need the model).
struct _CDPendingValue {
    var stored: _CDStoreFile.StoredValue
}

extension _CDStoreFile.StoredValue {
    /// The value, with object IDs made with `id`.
    func decoded(attribute: NSAttributeDescription?, id: (String, Int64, String?) -> NSManagedObjectID?, uri: (String) -> NSManagedObjectID?) -> Any? {
        switch self {
        case .string(let v): return v
        case .integer(let v):
            switch attribute?.attributeType {
            case .integer16AttributeType?: return Int16(truncatingIfNeeded: v)
            case .integer32AttributeType?: return Int32(truncatingIfNeeded: v)
            case .booleanAttributeType?: return v != 0
            case .doubleAttributeType?: return Double(v)
            default: return v
            }
        case .double(let v): return attribute?.attributeType == .floatAttributeType ? Float(v) : v
        case .float(let v): return v
        case .bool(let v): return v
        case .decimal(let v): return Decimal(string: v)
        case .date(let v): return Date(timeIntervalSinceReferenceDate: v)
        case .data(let v): return v
        case .uuid(let v): return UUID(uuidString: v)
        case .url(let v): return URL(string: v)
        case .plist(let v): return try? PropertyListSerialization.propertyList(from: v, format: nil)
        case .archived(let v): return _CDTransform.decode(v, attribute: attribute)
        case .objectID(let v): return uri(v)
        case .refs(let refs): return refs.compactMap { id($0.entity, $0.pk, $0.store) }
        }
    }
}

/// Transformable values, stored with keyed archiving (or as property lists when they are one).
enum _CDTransform {
    static func decode(_ data: Data, attribute: NSAttributeDescription?) -> Any? {
        guard let unarchiver = try? NSKeyedUnarchiver(forReadingFrom: data) else { return nil }
        unarchiver.requiresSecureCoding = false
        defer { unarchiver.finishDecoding() }
        return unarchiver.decodeObject(forKey: NSKeyedArchiveRootObjectKey)
    }
}

// MARK: Descriptions

/// How to add a store: its type, URL, options and whether to add it in the background.
open class NSPersistentStoreDescription: NSObject, NSCopying, @unchecked Sendable {
    private var _options: [String: NSObject] = [:]
    private var _pragmas: [String: NSObject] = [:]

    public override init() {
        super.init()
        shouldMigrateStoreAutomatically = true
        shouldInferMappingModelAutomatically = true
    }

    public convenience init(url: URL) {
        self.init()
        self.url = url
    }

    open var type: String = NSSQLiteStoreType
    open var configuration: String?
    open var url: URL?
    open var options: [String: NSObject] { _options }

    open func setOption(_ option: NSObject?, forKey key: String) { _options[key] = option }

    open var isReadOnly: Bool {
        get { (_options[NSReadOnlyPersistentStoreOption] as? NSNumber)?.boolValue ?? false }
        set { _options[NSReadOnlyPersistentStoreOption] = NSNumber(value: newValue) }
    }

    open var timeout: TimeInterval {
        get { (_options[NSPersistentStoreTimeoutOption] as? NSNumber)?.doubleValue ?? 240 }
        set { _options[NSPersistentStoreTimeoutOption] = NSNumber(value: newValue) }
    }

    open var sqlitePragmas: [String: NSObject] { _pragmas }

    open func setValue(_ value: NSObject?, forPragmaNamed name: String) { _pragmas[name] = value }

    open var shouldAddStoreAsynchronously = false

    open var shouldMigrateStoreAutomatically: Bool {
        get { (_options[NSMigratePersistentStoresAutomaticallyOption] as? NSNumber)?.boolValue ?? false }
        set { _options[NSMigratePersistentStoresAutomaticallyOption] = NSNumber(value: newValue) }
    }

    open var shouldInferMappingModelAutomatically: Bool {
        get { (_options[NSInferMappingModelAutomaticallyOption] as? NSNumber)?.boolValue ?? false }
        set { _options[NSInferMappingModelAutomaticallyOption] = NSNumber(value: newValue) }
    }

    open func copy(with zone: NSZone? = nil) -> Any {
        let copy = NSPersistentStoreDescription()
        copy.type = type
        copy.configuration = configuration
        copy.url = url
        copy._options = _options
        copy._pragmas = _pragmas
        copy.shouldAddStoreAsynchronously = shouldAddStoreAsynchronously
        return copy
    }

    open override var description: String {
        "<NSPersistentStoreDescription> (type: \(type), url: \(url?.absoluteString ?? "nil"))"
    }
}

import Foundation

// MARK: Model

/// The entities a store holds: built in code, or read from an Xcode data model (`.xcdatamodeld` or
/// `.xcdatamodel`) in the bundle.
open class NSManagedObjectModel: NSObject, NSCopying, @unchecked Sendable {
    private var _entities: [NSEntityDescription] = []
    private var _configurations: [String: [NSEntityDescription]] = [:]
    private var _fetchTemplates: [String: NSFetchRequest<NSFetchRequestResult>] = [:]

    public override init() { super.init() }

    /// Reads the model at `url`: an `.xcdatamodeld` folder (its current version), an `.xcdatamodel` folder, or its
    /// `contents` file. A compiled `.momd` or `.mom` can't be read here; Xcode writes them only for iOS.
    public convenience init?(contentsOf url: URL) {
        guard let parsed = _CDModelReader.read(url) else { return nil }
        self.init()
        entities = parsed.entities
        for (name, entities) in parsed.configurations { setEntities(entities, forConfigurationName: name) }
        for (name, request) in parsed.fetchRequests { setFetchRequestTemplate(request, forName: name) }
    }

    /// A model with every entity of `models`, or nil when two declare the same entity name.
    public init?(byMerging models: [NSManagedObjectModel]?) {
        super.init()
        var seen = Set<String>()
        var all: [NSEntityDescription] = []
        for model in models ?? [] {
            for entity in model.entities {
                guard let name = entity.name, seen.insert(name).inserted else { return nil }
                all.append(entity)
            }
        }
        entities = all.map { $0 }
    }

    /// A model merged from `models`; the store's metadata isn't checked, as stores here don't record version hashes.
    public convenience init?(byMerging models: [NSManagedObjectModel], forStoreMetadata metadata: [String: Any]) {
        self.init(byMerging: models)
    }

    /// The model merged from every data model in `bundles` (the main bundle when nil).
    open class func mergedModel(from bundles: [Bundle]?) -> NSManagedObjectModel? {
        let urls = (bundles ?? [Bundle.main]).flatMap(_CDModelReader.modelURLs(in:))
        let models = urls.compactMap(NSManagedObjectModel.init(contentsOf:))
        return NSManagedObjectModel(byMerging: models)
    }

    open class func mergedModel(from bundles: [Bundle]?, forStoreMetadata metadata: [String: Any]) -> NSManagedObjectModel? {
        mergedModel(from: bundles)
    }

    /// The entities, which then belong to this model.
    open var entities: [NSEntityDescription] {
        get { _entities }
        set {
            _entities = newValue
            for entity in newValue { entity._model = self }
            _CDModelReader.resolveRelationships(newValue)
            _CDClassRegistry.shared.add(self)
        }
    }

    open var entitiesByName: [String: NSEntityDescription] {
        Dictionary(_entities.compactMap { e in e.name.map { ($0, e) } }, uniquingKeysWith: { a, _ in a })
    }

    open var configurations: [String] { _configurations.keys.sorted() }

    open func entities(forConfigurationName configuration: String?) -> [NSEntityDescription]? {
        guard let configuration, configuration != "PF_DEFAULT_CONFIGURATION_NAME" else { return entities }
        return _configurations[configuration]
    }

    open func setEntities(_ entities: [NSEntityDescription], forConfigurationName configuration: String) {
        _configurations[configuration] = entities
    }

    open var localizationDictionary: [String: String]?

    open var versionIdentifiers: Set<AnyHashable> = []

    open var fetchRequestTemplatesByName: [String: NSFetchRequest<NSFetchRequestResult>] { _fetchTemplates }

    open func fetchRequestTemplate(forName name: String) -> NSFetchRequest<NSFetchRequestResult>? {
        _fetchTemplates[name]
    }

    /// A copy of the template `name` whose predicate reads its `$variables` from `variables`.
    open func fetchRequestFromTemplate(withName name: String, substitutionVariables variables: [String: Any]) -> NSFetchRequest<NSFetchRequestResult>? {
        guard let template = _fetchTemplates[name], let copy = template.copy() as? NSFetchRequest<NSFetchRequestResult> else {
            return nil
        }
        if let predicate = template.predicate {
            copy.predicate = NSPredicate { object, bindings in
                predicate.evaluate(with: object, substitutionVariables: (bindings ?? [:]).merging(variables) { a, _ in a })
            }
        }
        return copy
    }

    open func setFetchRequestTemplate(_ fetchRequestTemplate: NSFetchRequest<NSFetchRequestResult>?, forName name: String) {
        _fetchTemplates[name] = fetchRequestTemplate
    }

    /// Whether a store's metadata fits. Stores here keep the values whose names still match, so any store fits.
    open func isConfiguration(withName configuration: String?, compatibleWithStoreMetadata metadata: [String: Any]) -> Bool {
        true
    }

    open var entityVersionHashesByName: [String: Data] {
        Dictionary(_entities.compactMap { e in e.name.map { ($0, e.versionHash) } }, uniquingKeysWith: { a, _ in a })
    }

    /// A checksum of the entities' version hashes.
    open var versionChecksum: String {
        var hasher = _CDHash()
        for name in entityVersionHashesByName.keys.sorted() {
            hasher.combine(name)
            hasher.combine(entityVersionHashesByName[name] ?? Data())
        }
        return hasher.data.base64EncodedString()
    }

    open func copy(with zone: NSZone? = nil) -> Any {
        let copy = NSManagedObjectModel()
        copy.entities = _entities.map { $0.copy() as! NSEntityDescription }
        copy._fetchTemplates = _fetchTemplates
        copy.versionIdentifiers = versionIdentifiers
        copy.localizationDictionary = localizationDictionary
        return copy
    }

    /// The entity whose managed object class is `type`, by its name with or without the module.
    func _entity(forClass type: AnyClass) -> NSEntityDescription? {
        let full = String(reflecting: type), short = String(describing: type)
        return _entities.first { $0.managedObjectClassName == full }
            ?? _entities.first { $0.managedObjectClassName == short }
            ?? _entities.first { ($0.managedObjectClassName ?? "").split(separator: ".").last.map(String.init) == short }
            ?? _entities.first { $0.name == short }
    }
}

/// A stable hash for version hashes (FNV-1a over the values, written out to 32 bytes).
struct _CDHash {
    private var state: UInt64 = 0xcbf2_9ce4_8422_2325
    mutating func combine(_ string: String) { combine(Data(string.utf8)) }
    mutating func combine(_ data: Data) {
        for byte in data {
            state ^= UInt64(byte)
            state = state &* 0x100_0000_01b3
        }
        state ^= 0xff
    }
    var data: Data {
        var out = Data()
        var value = state
        for round in 0..<4 {
            value = (value ^ UInt64(round)) &* 0x9e37_79b9_7f4a_7c15
            withUnsafeBytes(of: value.bigEndian) { out.append(contentsOf: $0) }
        }
        return out
    }
}

// MARK: Entities

/// One kind of object in a model: its name, class, attributes and relationships.
open class NSEntityDescription: NSObject, NSCopying, @unchecked Sendable {
    weak var _model: NSManagedObjectModel?
    private var _properties: [NSPropertyDescription] = []
    private var _subentities: [NSEntityDescription] = []
    weak var _superentity: NSEntityDescription?

    public override init() { super.init() }

    /// The entity named `entityName` in the model of `context`'s coordinator.
    open class func entity(forEntityName entityName: String, in context: NSManagedObjectContext) -> NSEntityDescription? {
        context._model?.entitiesByName[entityName]
    }

    /// Makes an object of the entity `entityName` and inserts it into `context`.
    open class func insertNewObject(forEntityName entityName: String, into context: NSManagedObjectContext) -> NSManagedObject {
        guard let entity = entity(forEntityName: entityName, in: context) else {
            preconditionFailure("No entity named \(entityName) in the context's model")
        }
        return NSManagedObject._make(entity._managedObjectClass, entity: entity, insertInto: context)
    }

    /// The model the entity belongs to.
    open var managedObjectModel: NSManagedObjectModel {
        guard let model = _model ?? _superentity?.managedObjectModel else {
            preconditionFailure("The entity \(name ?? "") isn't in a model")
        }
        return model
    }

    open var name: String?

    /// The class objects of this entity are made as, by name ("Item" or "MyApp.Item").
    open var managedObjectClassName: String! = "NSManagedObject"

    open var isAbstract = false

    open var renamingIdentifier: String?

    open var userInfo: [AnyHashable: Any]?

    open var versionHashModifier: String?

    open var uniquenessConstraints: [[Any]] = []

    open var indexes: [NSFetchIndexDescription] = [] {
        didSet { for index in indexes { index._entity = self } }
    }

    @available(*, deprecated, message: "Use indexes")
    open var compoundIndexes: [[Any]] = []

    /// The entities that inherit from this one, which then have it as their superentity.
    open var subentities: [NSEntityDescription] {
        get { _subentities }
        set {
            _subentities = newValue
            for entity in newValue { entity._superentity = self }
        }
    }

    open var subentitiesByName: [String: NSEntityDescription] {
        Dictionary(_subentities.compactMap { e in e.name.map { ($0, e) } }, uniquingKeysWith: { a, _ in a })
    }

    open var superentity: NSEntityDescription? { _superentity }

    /// The entity's own properties and those it inherits.
    open var properties: [NSPropertyDescription] {
        get { (_superentity?.properties ?? []) + _properties }
        set {
            _properties = newValue
            for property in newValue { property._entity = self }
        }
    }

    open var propertiesByName: [String: NSPropertyDescription] {
        Dictionary(properties.map { ($0.name, $0) }, uniquingKeysWith: { _, b in b })
    }

    open var attributesByName: [String: NSAttributeDescription] {
        Dictionary(properties.compactMap { p in (p as? NSAttributeDescription).map { (p.name, $0) } }, uniquingKeysWith: { _, b in b })
    }

    open var relationshipsByName: [String: NSRelationshipDescription] {
        Dictionary(properties.compactMap { p in (p as? NSRelationshipDescription).map { (p.name, $0) } }, uniquingKeysWith: { _, b in b })
    }

    open func relationships(forDestination entity: NSEntityDescription) -> [NSRelationshipDescription] {
        properties.compactMap { $0 as? NSRelationshipDescription }.filter { $0.destinationEntity === entity }
    }

    /// Whether this entity is `entity` or one of its subentities.
    open func isKindOf(entity: NSEntityDescription) -> Bool {
        var current: NSEntityDescription? = self
        while let e = current {
            if e === entity || (e.name != nil && e.name == entity.name) { return true }
            current = e._superentity
        }
        return false
    }

    open var versionHash: Data {
        var hasher = _CDHash()
        hasher.combine(name ?? "")
        hasher.combine(isAbstract ? "abstract" : "")
        hasher.combine(versionHashModifier ?? "")
        for property in properties.sorted(by: { $0.name < $1.name }) where !property.isTransient {
            hasher.combine(property.versionHash)
        }
        return hasher.data
    }

    /// This entity and its subentities, all the way down.
    var _selfAndSubentities: [NSEntityDescription] {
        [self] + _subentities.flatMap(\._selfAndSubentities)
    }

    /// The root of the entity's inheritance, which names the table its objects are kept in.
    var _rootEntity: NSEntityDescription { _superentity?._rootEntity ?? self }

    /// The class to make objects of: the registered subclass for the entity, else `managedObjectClassName` looked up
    /// by name, else `NSManagedObject`.
    var _managedObjectClass: NSManagedObject.Type {
        if let registered = _CDClassRegistry.shared.managedClass(for: self) { return registered }
        if let className = managedObjectClassName, className != "NSManagedObject",
           let type = NSClassFromString(className) as? NSManagedObject.Type {
            return type
        }
        return _superentity?._managedObjectClass ?? NSManagedObject.self
    }

    open func copy(with zone: NSZone? = nil) -> Any {
        let copy = NSEntityDescription()
        copy.name = name
        copy.managedObjectClassName = managedObjectClassName
        copy.isAbstract = isAbstract
        copy.renamingIdentifier = renamingIdentifier
        copy.userInfo = userInfo
        copy.versionHashModifier = versionHashModifier
        copy.uniquenessConstraints = uniquenessConstraints
        copy.properties = _properties.map { $0.copy() as! NSPropertyDescription }
        return copy
    }

    open override var description: String { "<NSEntityDescription \(name ?? "")>" }
}

/// The managed object subclasses seen for each entity name: a subclass is found by name when its entity names it
/// with its module, and it's recorded when code makes an object of it or fetches with it as the result type.
final class _CDClassRegistry: @unchecked Sendable {
    static let shared = _CDClassRegistry()
    private let lock = NSLock()
    private var classes: [String: NSManagedObject.Type] = [:]
    private var entities: [ObjectIdentifier: NSEntityDescription] = [:]
    private var models: [Weak] = []

    private struct Weak { weak var model: NSManagedObjectModel? }

    func register(_ type: NSManagedObject.Type, for entity: NSEntityDescription) {
        guard type != NSManagedObject.self, let name = entity.name else { return }
        lock.lock(); defer { lock.unlock() }
        classes[name] = type
        entities[ObjectIdentifier(type)] = entity
    }

    func managedClass(for entity: NSEntityDescription) -> NSManagedObject.Type? {
        guard let name = entity.name else { return nil }
        lock.lock(); defer { lock.unlock() }
        return classes[name]
    }

    func add(_ model: NSManagedObjectModel) {
        lock.lock(); defer { lock.unlock() }
        models.removeAll { $0.model == nil || $0.model === model }
        models.append(Weak(model: model))
    }

    /// The entity `type` was last seen with, else the one a live model has for it by name.
    func entity(for type: AnyClass) -> NSEntityDescription? {
        lock.lock()
        let known = entities[ObjectIdentifier(type)]
        let live = models.compactMap(\.model)
        lock.unlock()
        if let known { return known }
        for model in live.reversed() {
            if let entity = model._entity(forClass: type), entity.managedObjectClassName != "NSManagedObject" || entity.name == String(describing: type) {
                return entity
            }
        }
        return nil
    }
}

// MARK: Properties

/// A property of an entity: an attribute, a relationship or a fetched property.
open class NSPropertyDescription: NSObject, NSCopying, @unchecked Sendable {
    weak var _entity: NSEntityDescription?
    private var _validationPredicates: [NSPredicate] = []
    private var _validationWarnings: [Any] = []

    public override init() { super.init() }

    /// The entity the property belongs to.
    open var entity: NSEntityDescription {
        guard let entity = _entity else { preconditionFailure("The property \(name) isn't in an entity") }
        return entity
    }

    open var name: String = ""
    open var isOptional = true
    open var isTransient = false
    @available(*, deprecated, message: "Records aren't stored outside the store.")
    open var isStoredInExternalRecord = false
    open var userInfo: [AnyHashable: Any]?
    open var renamingIdentifier: String?
    open var versionHashModifier: String?

    @available(*, deprecated, message: "Use NSEntityDescription.indexes")
    open var isIndexed = false

    open var validationPredicates: [NSPredicate] { _validationPredicates }
    open var validationWarnings: [Any] { _validationWarnings }

    /// Predicates a value must match to save, each with the message its failure gives.
    open func setValidationPredicates(_ validationPredicates: [NSPredicate]?, withValidationWarnings validationWarnings: [String]?) {
        _validationPredicates = validationPredicates ?? []
        _validationWarnings = validationWarnings ?? []
    }

    open var versionHash: Data {
        var hasher = _CDHash()
        hasher.combine(name)
        hasher.combine(isOptional ? "optional" : "")
        hasher.combine(isTransient ? "transient" : "")
        hasher.combine(versionHashModifier ?? "")
        _hashDetails(into: &hasher)
        return hasher.data
    }

    func _hashDetails(into hasher: inout _CDHash) {}

    func _copyBase(to copy: NSPropertyDescription) {
        copy.name = name
        copy.isOptional = isOptional
        copy.isTransient = isTransient
        copy.userInfo = userInfo
        copy.renamingIdentifier = renamingIdentifier
        copy.versionHashModifier = versionHashModifier
        copy.setValidationPredicates(_validationPredicates, withValidationWarnings: _validationWarnings as? [String])
    }

    open func copy(with zone: NSZone? = nil) -> Any {
        let copy = NSPropertyDescription()
        _copyBase(to: copy)
        return copy
    }
}

/// The type of an attribute's values.
public enum NSAttributeType: UInt, @unchecked Sendable {
    case undefinedAttributeType = 0
    case integer16AttributeType = 100
    case integer32AttributeType = 200
    case integer64AttributeType = 300
    case decimalAttributeType = 400
    case doubleAttributeType = 500
    case floatAttributeType = 600
    case stringAttributeType = 700
    case booleanAttributeType = 800
    case dateAttributeType = 900
    case binaryDataAttributeType = 1000
    case UUIDAttributeType = 1100
    case URIAttributeType = 1200
    case transformableAttributeType = 1800
    case objectIDAttributeType = 2000
    case compositeAttributeType = 2100
}

/// A value of an entity: its type, default and storage options.
open class NSAttributeDescription: NSPropertyDescription, @unchecked Sendable {
    /// An attribute's type.
    public struct AttributeType: RawRepresentable, Hashable, Sendable {
        public var rawValue: NSAttributeType
        public init(rawValue: NSAttributeType) { self.rawValue = rawValue }
        public static let undefined = AttributeType(rawValue: .undefinedAttributeType)
        public static let integer16 = AttributeType(rawValue: .integer16AttributeType)
        public static let integer32 = AttributeType(rawValue: .integer32AttributeType)
        public static let integer64 = AttributeType(rawValue: .integer64AttributeType)
        public static let decimal = AttributeType(rawValue: .decimalAttributeType)
        public static let double = AttributeType(rawValue: .doubleAttributeType)
        public static let float = AttributeType(rawValue: .floatAttributeType)
        public static let string = AttributeType(rawValue: .stringAttributeType)
        public static let boolean = AttributeType(rawValue: .booleanAttributeType)
        public static let date = AttributeType(rawValue: .dateAttributeType)
        public static let binaryData = AttributeType(rawValue: .binaryDataAttributeType)
        public static let uuid = AttributeType(rawValue: .UUIDAttributeType)
        public static let uri = AttributeType(rawValue: .URIAttributeType)
        public static let transformable = AttributeType(rawValue: .transformableAttributeType)
        public static let objectID = AttributeType(rawValue: .objectIDAttributeType)
        public static let composite = AttributeType(rawValue: .compositeAttributeType)
    }

    public override init() { super.init() }

    open var attributeType: NSAttributeType = .undefinedAttributeType

    open var type: AttributeType {
        get { AttributeType(rawValue: attributeType) }
        set { attributeType = newValue.rawValue }
    }

    /// The name of the class of the attribute's values, from its type unless set.
    open var attributeValueClassName: String? {
        get { _valueClassName ?? Self.defaultClassName(attributeType) }
        set { _valueClassName = newValue }
    }
    private var _valueClassName: String?

    private static func defaultClassName(_ type: NSAttributeType) -> String? {
        switch type {
        case .integer16AttributeType, .integer32AttributeType, .integer64AttributeType, .doubleAttributeType,
             .floatAttributeType, .booleanAttributeType: return "NSNumber"
        case .decimalAttributeType: return "NSDecimalNumber"
        case .stringAttributeType: return "NSString"
        case .dateAttributeType: return "NSDate"
        case .binaryDataAttributeType: return "NSData"
        case .UUIDAttributeType: return "NSUUID"
        case .URIAttributeType: return "NSURL"
        case .objectIDAttributeType: return "NSManagedObjectID"
        default: return nil
        }
    }

    /// What a new object starts with.
    open var defaultValue: Any?

    /// The name of the `ValueTransformer` a transformable attribute's values are stored through.
    open var valueTransformerName: String?

    open var allowsExternalBinaryDataStorage = false

    open var preservesValueInHistoryOnDeletion = false

    open var allowsCloudEncryption = false

    override func _hashDetails(into hasher: inout _CDHash) {
        hasher.combine("attribute \(attributeType.rawValue)")
    }

    open override func copy(with zone: NSZone? = nil) -> Any {
        let copy = NSAttributeDescription()
        _copyAttribute(to: copy)
        return copy
    }

    func _copyAttribute(to copy: NSAttributeDescription) {
        _copyBase(to: copy)
        copy.attributeType = attributeType
        copy._valueClassName = _valueClassName
        copy.defaultValue = defaultValue
        copy.valueTransformerName = valueTransformerName
        copy.allowsExternalBinaryDataStorage = allowsExternalBinaryDataStorage
        copy.preservesValueInHistoryOnDeletion = preservesValueInHistoryOnDeletion
        copy.allowsCloudEncryption = allowsCloudEncryption
    }

    /// `value` as the type this attribute stores, so that a value set as `Int` reads back as the `Int16` an
    /// Integer 16 attribute holds. Values that don't convert are kept as given.
    func _normalized(_ value: Any?) -> Any? {
        guard let value, !(value is NSNull) else { return nil }
        let number = _PredicateValues.number(value)
        switch attributeType {
        case .integer16AttributeType: return number.flatMap { Int16(exactly: $0.rounded(.towardZero)) } ?? value
        case .integer32AttributeType: return number.flatMap { Int32(exactly: $0.rounded(.towardZero)) } ?? value
        case .integer64AttributeType:
            if let v = value as? Int64 { return v }
            if let v = value as? Int { return Int64(v) }
            return number.flatMap { Int64(exactly: $0.rounded(.towardZero)) } ?? value
        case .doubleAttributeType: return number ?? value
        case .floatAttributeType: return number.map { Float($0) } ?? value
        case .booleanAttributeType: return number.map { $0 != 0 } ?? value
        case .decimalAttributeType:
            if let v = value as? Decimal { return v }
            if let v = value as? NSDecimalNumber { return v.decimalValue }
            if let v = value as? Int { return Decimal(v) }
            return number.map { Decimal($0) } ?? value
        case .stringAttributeType:
            if let v = value as? NSString { return v as String }
            return value
        case .dateAttributeType:
            if let v = value as? NSDate { return v as Date }
            return value
        case .binaryDataAttributeType:
            if let v = value as? NSData { return v as Data }
            return value
        case .UUIDAttributeType:
            if let v = value as? NSUUID { return v as UUID }
            if let v = value as? String { return UUID(uuidString: v) ?? value }
            return value
        case .URIAttributeType:
            if let v = value as? NSURL { return v as URL }
            if let v = value as? String { return URL(string: v) ?? value }
            return value
        default: return value
        }
    }
}

/// How deleting an object treats the objects a relationship points to.
public enum NSDeleteRule: UInt, @unchecked Sendable {
    case noActionDeleteRule = 0
    case nullifyDeleteRule = 1
    case cascadeDeleteRule = 2
    case denyDeleteRule = 3
}

/// A link from an entity's objects to another entity's: to one or to many, with its inverse and delete rule.
open class NSRelationshipDescription: NSPropertyDescription, @unchecked Sendable {
    weak var _destination: NSEntityDescription?
    weak var _inverse: NSRelationshipDescription?
    /// The names the data model gives, resolved once the model has all its entities.
    var _destinationName: String?
    var _inverseName: String?

    public override init() { super.init() }

    open var destinationEntity: NSEntityDescription? {
        get { _destination }
        set { _destination = newValue }
    }

    open var inverseRelationship: NSRelationshipDescription? {
        get { _inverse }
        set { _inverse = newValue }
    }

    /// The most objects the relationship holds: 1 for to-one, 0 for no limit.
    open var maxCount: Int = 1
    open var minCount: Int = 0
    open var deleteRule: NSDeleteRule = .nullifyDeleteRule
    open var isOrdered = false

    /// Whether it holds a set of objects rather than one.
    open var isToMany: Bool { maxCount != 1 }

    override func _hashDetails(into hasher: inout _CDHash) {
        hasher.combine("relationship \(destinationEntity?.name ?? "") \(isToMany) \(isOrdered)")
    }

    open override func copy(with zone: NSZone? = nil) -> Any {
        let copy = NSRelationshipDescription()
        _copyBase(to: copy)
        copy._destination = _destination
        copy._inverse = _inverse
        copy._destinationName = _destinationName ?? _destination?.name
        copy._inverseName = _inverseName ?? _inverse?.name
        copy.maxCount = maxCount
        copy.minCount = minCount
        copy.deleteRule = deleteRule
        copy.isOrdered = isOrdered
        return copy
    }
}

/// A property whose value is the result of a fetch request, evaluated when it's read.
open class NSFetchedPropertyDescription: NSPropertyDescription, @unchecked Sendable {
    public override init() { super.init() }

    open var fetchRequest: NSFetchRequest<NSFetchRequestResult>?

    open override func copy(with zone: NSZone? = nil) -> Any {
        let copy = NSFetchedPropertyDescription()
        _copyBase(to: copy)
        copy.fetchRequest = fetchRequest
        return copy
    }
}

// MARK: Indexes

/// How an index element is ordered.
public enum NSFetchIndexElementType: UInt, @unchecked Sendable {
    case binary = 0
    case rTree = 1
}

/// An index over some of an entity's properties. Stores here keep everything in memory, so indexes are kept with
/// the model but don't change how fetches run.
open class NSFetchIndexDescription: NSObject, NSCopying, @unchecked Sendable {
    weak var _entity: NSEntityDescription?

    public init(name: String, elements: [NSFetchIndexElementDescription]?) {
        self.name = name
        self.elements = elements ?? []
        super.init()
        for element in self.elements { element._index = self }
    }

    open var name: String
    open var elements: [NSFetchIndexElementDescription] {
        didSet { for element in elements { element._index = self } }
    }
    open var entity: NSEntityDescription? { _entity }
    open var partialIndexPredicate: NSPredicate?

    open func copy(with zone: NSZone? = nil) -> Any {
        let copy = NSFetchIndexDescription(name: name, elements: elements.map { $0.copy() as! NSFetchIndexElementDescription })
        copy.partialIndexPredicate = partialIndexPredicate
        return copy
    }
}

/// One property of an index.
open class NSFetchIndexElementDescription: NSObject, NSCopying, @unchecked Sendable {
    weak var _index: NSFetchIndexDescription?
    private let _property: NSPropertyDescription

    public init(property: NSPropertyDescription, collationType: NSFetchIndexElementType) {
        _property = property
        self.collationType = collationType
        super.init()
    }

    open var property: NSPropertyDescription? { _property }
    open var propertyName: String? { _property.name }
    open var collationType: NSFetchIndexElementType
    open var isAscending = true
    open var indexDescription: NSFetchIndexDescription? { _index }

    open func copy(with zone: NSZone? = nil) -> Any {
        let copy = NSFetchIndexElementDescription(property: _property, collationType: collationType)
        copy.isAscending = isAscending
        return copy
    }
}

/// An attribute made of several named values, stored together.
open class NSCompositeAttributeDescription: NSAttributeDescription, @unchecked Sendable {
    /// The attributes this one is made of.
    open var elements: [NSAttributeDescription] = []
}

/// Names a model by its version checksum so it can be found later.
open class NSManagedObjectModelReference: NSObject, @unchecked Sendable {
    private let _resolve: () -> NSManagedObjectModel
    private lazy var _model: NSManagedObjectModel = _resolve()
    public let versionChecksum: String

    public init(model: NSManagedObjectModel, versionChecksum: String) {
        _resolve = { model }
        self.versionChecksum = versionChecksum
        super.init()
    }

    public init(fileURL: URL, versionChecksum: String) {
        _resolve = { NSManagedObjectModel(contentsOf: fileURL) ?? NSManagedObjectModel() }
        self.versionChecksum = versionChecksum
        super.init()
    }

    public init(name modelName: String, in bundle: Bundle?, versionChecksum: String) {
        _resolve = {
            _CDModelReader.modelURL(named: modelName, in: bundle ?? .main).flatMap(NSManagedObjectModel.init(contentsOf:)) ?? NSManagedObjectModel()
        }
        self.versionChecksum = versionChecksum
        super.init()
    }

    public init(entityVersionHashes versionHash: [AnyHashable: Any], in bundle: Bundle?, versionChecksum: String) {
        _resolve = {
            let wanted = Set(versionHash.keys.compactMap { $0 as? String })
            let bundles = bundle.map { [$0] } ?? [Bundle.main]
            let models = bundles.flatMap { _CDModelReader.modelURLs(in: $0) }.compactMap(NSManagedObjectModel.init(contentsOf:))
            return models.first { model in
                Set(model.entitiesByName.keys) == wanted && model.entities.allSatisfy { entity in
                    (versionHash[entity.name ?? ""] as? Data).map { $0 == entity.versionHash } ?? true
                }
            } ?? NSManagedObjectModel()
        }
        self.versionChecksum = versionChecksum
        super.init()
    }

    /// The model this reference names, loaded the first time it's asked for.
    open var resolvedModel: NSManagedObjectModel { _model }
}

import Combine
import Foundation

/// What a fetch request can return: managed objects, object IDs, dictionaries or numbers.
///
/// Differs from iOS: a name for `AnyObject` rather than a protocol, as only Objective-C protocols can stand for
/// themselves as a generic argument, which `NSFetchRequest<NSFetchRequestResult>` needs.
public typealias NSFetchRequestResult = AnyObject

// MARK: Object IDs

/// The identity of a managed object, the same in every context: temporary until the object is first saved, then
/// permanent.
open class NSManagedObjectID: NSObject, NSCopying, @unchecked Sendable {
    enum Key: Hashable {
        case temporary(UUID)
        case permanent(Int64)
    }

    let _entity: NSEntityDescription
    let _key: Key
    let _storeIdentifier: String?
    weak var _store: NSPersistentStore?

    init(entity: NSEntityDescription, key: Key, store: NSPersistentStore?) {
        _entity = entity
        _key = key
        _store = store
        _storeIdentifier = store?.identifier
        super.init()
    }

    open var entity: NSEntityDescription { _entity }

    /// The store the object is saved in; nil while the ID is temporary.
    open weak var persistentStore: NSPersistentStore? { _store }

    open var isTemporaryID: Bool {
        if case .temporary = _key { return true }
        return false
    }

    /// A URL naming the object, which `NSPersistentStoreCoordinator.managedObjectID(forURIRepresentation:)` reads.
    open func uriRepresentation() -> URL {
        let entity = _entity.name ?? ""
        switch _key {
        case .temporary(let uuid): return URL(string: "x-coredata:///\(entity)/t\(uuid.uuidString)")!
        case .permanent(let pk): return URL(string: "x-coredata://\(_storeIdentifier ?? "")/\(entity)/p\(pk)")!
        }
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? NSManagedObjectID else { return false }
        return other._key == _key && other._entity.name == _entity.name && other._storeIdentifier == _storeIdentifier
    }

    open override var hash: Int {
        var hasher = Hasher()
        hasher.combine(_key)
        hasher.combine(_entity.name)
        hasher.combine(_storeIdentifier)
        return hasher.finalize()
    }

    open func copy(with zone: NSZone? = nil) -> Any { self }

    open override var description: String { "<\(uriRepresentation().absoluteString)>" }
}

// MARK: Managed objects

/// What an object holds: its values (relationships as the related objects or their IDs) and how they changed.
final class _CDObjectState {
    var entity: NSEntityDescription
    var objectID: NSManagedObjectID
    weak var context: NSManagedObjectContext?
    /// Attribute values, and for relationships a `_CDRelationship`.
    var values: [String: Any] = [:]
    /// The values as last fetched or saved, in row form (relationships as object IDs).
    var committed: _CDRow = [:]
    var changedKeys = Set<String>()
    var isInserted = false
    var isDeleted = false
    var isFault = false

    init(entity: NSEntityDescription, objectID: NSManagedObjectID) {
        self.entity = entity
        self.objectID = objectID
    }
}

/// A relationship's value: the related objects, or their IDs until they're first read.
struct _CDRelationship {
    var objects: [NSManagedObject]?
    var ids: [NSManagedObjectID]

    init(ids: [NSManagedObjectID]) { self.ids = ids; objects = nil }
    init(objects: [NSManagedObject]) { self.objects = objects; ids = objects.map(\.objectID) }
}

/// A row: attribute values and, for relationships, arrays of object IDs.
typealias _CDRow = [String: Any]

/// An object of an entity in a context. Its values are read and set by key (`value(forKey:)`,
/// `setValue(_:forKey:)` or `self[key]`), so a subclass declares its properties as accessors over them:
///
///     final class Item: NSManagedObject {
///         var title: String? {
///             get { value(forKey: "title") as? String }
///             set { setValue(newValue, forKey: "title") }
///         }
///     }
///
/// Differs from iOS: `@NSManaged` properties compile but don't link, as nothing writes their accessors without
/// the Objective-C runtime; write the accessors as above (they compile on iOS too).
open class NSManagedObject: NSObject, ObservableObject, KeyValueCodingUndefinedKeys, _PredicateComparableValue {
    let __cdState: _CDObjectState
    private lazy var _objectWillChange = ObservableObjectPublisher()

    /// Makes an object of `entity` and, when `context` is given, inserts it there.
    public init(entity: NSEntityDescription, insertInto context: NSManagedObjectContext?) {
        let id = NSManagedObjectID(entity: entity, key: .temporary(UUID()), store: nil)
        __cdState = _CDObjectState(entity: entity, objectID: id)
        super.init()
        _CDClassRegistry.shared.register(type(of: self), for: entity)
        _applyDefaults()
        if let context { context.insert(self) }
    }

    /// A new object of `type` (a subclass whose initializers aren't known here), with the entity's defaults.
    static func _make(_ type: NSManagedObject.Type, entity: NSEntityDescription, insertInto context: NSManagedObjectContext?) -> NSManagedObject {
        let object = type.init(_cdFetched: entity, objectID: NSManagedObjectID(entity: entity, key: .temporary(UUID()), store: nil))
        object._applyDefaults()
        if let context { context.insert(object) }
        return object
    }

    private func _applyDefaults() {
        for (name, attribute) in entity.attributesByName {
            if let value = attribute.defaultValue { __cdState.values[name] = attribute._normalized(value) }
        }
    }

    /// Makes an object of the entity this class is for, found in `moc`'s model, and inserts it there.
    public convenience init(context moc: NSManagedObjectContext) {
        guard let entity = moc._model?._entity(forClass: Self.self) else {
            preconditionFailure("No entity in the context's model has the class \(String(reflecting: Self.self))")
        }
        self.init(entity: entity, insertInto: moc)
    }

    /// An object made from saved values, which its context registers. Contexts make fetched objects with this
    /// rather than `init(entity:insertInto:)`, so a subclass that declares designated initializers declares this
    /// one too.
    public required init(_cdFetched entity: NSEntityDescription, objectID: NSManagedObjectID) {
        __cdState = _CDObjectState(entity: entity, objectID: objectID)
        super.init()
    }

    /// The entity this class is for, in the model of the first context that made or fetched one.
    open class func entity() -> NSEntityDescription {
        if let entity = _CDClassRegistry.shared.entity(for: self) { return entity }
        preconditionFailure("No entity is known for \(String(reflecting: self)) yet")
    }

    /// A fetch request for this class's entity.
    open class func fetchRequest() -> NSFetchRequest<NSFetchRequestResult> {
        let request = NSFetchRequest<NSFetchRequestResult>()
        if let entity = _CDClassRegistry.shared.entity(for: self) {
            request.entity = entity
        } else {
            request._entityName = String(describing: self)
        }
        return request
    }

    open class var contextShouldIgnoreUnmodeledPropertyChanges: Bool { true }

    open var entity: NSEntityDescription { __cdState.entity }
    open var objectID: NSManagedObjectID { __cdState.objectID }
    open var managedObjectContext: NSManagedObjectContext? { __cdState.context }

    open var isInserted: Bool { __cdState.isInserted && !__cdState.isDeleted }
    open var isUpdated: Bool { !__cdState.changedKeys.isEmpty && !__cdState.isInserted && !__cdState.isDeleted }
    open var isDeleted: Bool { __cdState.isDeleted }
    open var isFault: Bool { __cdState.isFault }
    open var hasChanges: Bool { __cdState.isInserted || __cdState.isDeleted || !__cdState.changedKeys.isEmpty }
    open var hasPersistentChangedValues: Bool {
        !changedValues().keys.filter { entity.propertiesByName[$0]?.isTransient == false }.isEmpty
    }
    /// 0: every value is here (objects here are filled when they're fetched).
    open var faultingState: Int { __cdState.isFault ? 1 : 0 }

    public typealias ObjectWillChangePublisher = ObservableObjectPublisher
    public var objectWillChange: ObservableObjectPublisher { _objectWillChange }

    // MARK: Values

    /// The value of the property `key`: an attribute's value, the related object (to-one), an `NSSet` or
    /// `NSOrderedSet` of related objects (to-many), or a fetched property's results.
    open func value(forKey key: String) -> Any? {
        willAccessValue(forKey: key)
        defer { didAccessValue(forKey: key) }
        return _value(forKey: key)
    }

    /// Sets the property `key`. Relationships keep their inverse in step.
    open func setValue(_ value: Any?, forKey key: String) {
        guard let property = entity.propertiesByName[key] else {
            KeyValueCoding.undefinedKeyHandler(self, key)
            return
        }
        willChangeValue(forKey: key)
        _objectWillChange.send()
        if let relationship = property as? NSRelationshipDescription {
            _setRelationship(relationship, to: _CDObjects.list(value), updateInverse: true)
        } else if let attribute = property as? NSAttributeDescription {
            _setAttribute(attribute, attribute._normalized(value))
        }
        didChangeValue(forKey: key)
    }

    /// The same as `value(forKey:)` and `setValue(_:forKey:)`.
    public subscript(key: String) -> Any? {
        get { value(forKey: key) }
        set { setValue(newValue, forKey: key) }
    }

    /// The value `key` holds, without the access hooks.
    open func primitiveValue(forKey key: String) -> Any? { _value(forKey: key) }

    /// Sets `key` without the change hooks or the inverse relationship.
    open func setPrimitiveValue(_ value: Any?, forKey key: String) {
        guard let property = entity.propertiesByName[key] else {
            __cdState.values[key] = value
            return
        }
        if let relationship = property as? NSRelationshipDescription {
            _setRelationship(relationship, to: _CDObjects.list(value), updateInverse: false)
        } else if let attribute = property as? NSAttributeDescription {
            _setAttribute(attribute, attribute._normalized(value))
        }
    }

    /// A mutable set whose changes go to the to-many relationship `key`.
    open func mutableSetValue(forKey key: String) -> NSMutableSet {
        _CDRelationshipSet(owner: self, key: key)
    }

    /// A mutable ordered set whose changes go to the ordered to-many relationship `key`.
    open func mutableOrderedSetValue(forKey key: String) -> NSMutableOrderedSet {
        let set = NSMutableOrderedSet(array: _relatedObjects(key))
        return set
    }

    public func value(forUndefinedKey key: String) -> Any? {
        if entity.propertiesByName[key] != nil { return value(forKey: key) }
        KeyValueCoding.undefinedKeyHandler(self, key)
        return nil
    }

    public func setValue(_ value: Any?, forUndefinedKey key: String) {
        setValue(value, forKey: key)
    }

    public var _predicateComparisonValue: AnyHashable { objectID }

    func _value(forKey key: String) -> Any? {
        guard let property = entity.propertiesByName[key] else {
            if let found = Mirror(reflecting: self).children.first(where: { $0.label == key || $0.label == "_" + key }) {
                return found.value
            }
            return __cdState.values[key]
        }
        if let relationship = property as? NSRelationshipDescription {
            let objects = _relatedObjects(key)
            if !relationship.isToMany { return objects.first }
            return relationship.isOrdered ? NSOrderedSet(array: objects) : NSSet(array: objects)
        }
        if let fetched = property as? NSFetchedPropertyDescription {
            guard let request = fetched.fetchRequest, let context = managedObjectContext else { return nil }
            return (try? context._fetchAny(request, source: self)) ?? []
        }
        return __cdState.values[key]
    }

    /// The objects the relationship `key` holds, read from their IDs the first time.
    func _relatedObjects(_ key: String) -> [NSManagedObject] {
        guard var relation = __cdState.values[key] as? _CDRelationship else { return [] }
        if let objects = relation.objects { return objects }
        guard let context = managedObjectContext else { return [] }
        let objects = relation.ids.map { context.object(with: $0) }.filter { !$0.isDeleted }
        relation.objects = objects
        __cdState.values[key] = relation
        return objects
    }

    func _setAttribute(_ attribute: NSAttributeDescription, _ value: Any?) {
        let old = __cdState.values[attribute.name]
        if _PredicateValues.equal(old, value, []) && (old == nil) == (value == nil) { return }
        __cdState.values[attribute.name] = value
        _markChanged(attribute.name)
    }

    func _setRelationship(_ relationship: NSRelationshipDescription, to objects: [NSManagedObject], updateInverse: Bool) {
        let key = relationship.name
        var unique: [NSManagedObject] = []
        for object in objects where !unique.contains(where: { $0 === object }) { unique.append(object) }
        if !relationship.isToMany, unique.count > 1 { unique = [unique[0]] }
        let old = _relatedObjects(key)
        if old.count == unique.count, zip(old, unique).allSatisfy({ $0 === $1 }) { return }
        if let context = managedObjectContext {
            for object in unique where object.managedObjectContext == nil { context.insert(object) }
        }
        __cdState.values[key] = _CDRelationship(objects: unique)
        _markChanged(key)
        guard updateInverse, let inverse = relationship.inverseRelationship else { return }
        let removed = old.filter { o in !unique.contains { $0 === o } }
        let added = unique.filter { o in !old.contains { $0 === o } }
        for object in removed { object._inverse(inverse, remove: self) }
        for object in added { object._inverse(inverse, add: self) }
    }

    /// Takes `object` out of this object's side of a relationship whose other side changed.
    func _inverse(_ relationship: NSRelationshipDescription, remove object: NSManagedObject) {
        let current = _relatedObjects(relationship.name)
        guard current.contains(where: { $0 === object }) else { return }
        _objectWillChange.send()
        __cdState.values[relationship.name] = _CDRelationship(objects: current.filter { $0 !== object })
        _markChanged(relationship.name)
    }

    /// Puts `object` into this object's side of a relationship whose other side changed. A to-one side moves:
    /// the object it held before loses this one.
    func _inverse(_ relationship: NSRelationshipDescription, add object: NSManagedObject) {
        let current = _relatedObjects(relationship.name)
        guard !current.contains(where: { $0 === object }) else { return }
        _objectWillChange.send()
        if relationship.isToMany {
            __cdState.values[relationship.name] = _CDRelationship(objects: current + [object])
        } else {
            if let inverse = relationship.inverseRelationship {
                for previous in current { previous._inverse(inverse, remove: self) }
            }
            __cdState.values[relationship.name] = _CDRelationship(objects: [object])
        }
        _markChanged(relationship.name)
    }

    func _markChanged(_ key: String) {
        __cdState.changedKeys.insert(key)
        managedObjectContext?._objectDidChange(self)
    }

    /// The object's values in row form, for saving or handing to a parent context.
    func _row() -> _CDRow {
        var row: _CDRow = [:]
        for (key, value) in __cdState.values {
            if let relation = value as? _CDRelationship {
                row[key] = relation.objects?.map(\.objectID) ?? relation.ids
            } else {
                row[key] = value
            }
        }
        return row
    }

    /// Fills the object from a row, dropping its own values.
    func _load(_ row: _CDRow) {
        __cdState.values = [:]
        for (key, value) in row {
            if let ids = value as? [NSManagedObjectID], entity.relationshipsByName[key] != nil {
                __cdState.values[key] = _CDRelationship(ids: ids)
            } else {
                __cdState.values[key] = value
            }
        }
        __cdState.committed = row
        __cdState.changedKeys = []
        __cdState.isFault = false
    }

    // MARK: Changes

    /// The values set since the object was fetched or last saved.
    open func changedValues() -> [String: Any] {
        var result: [String: Any] = [:]
        for key in __cdState.changedKeys {
            let current = _value(forKey: key)
            if __cdState.isInserted == false, let committed = __cdState.committed[key] {
                if let ids = committed as? [NSManagedObjectID], current is NSManagedObject || current is NSSet || current is NSOrderedSet {
                    if ids == _relatedObjects(key).map(\.objectID) { continue }
                } else if _PredicateValues.equal(committed, current, []) {
                    continue
                }
            }
            result[key] = current ?? NSNull()
        }
        return result
    }

    /// The same as `changedValues()`: changes aren't grouped into events here.
    open func changedValuesForCurrentEvent() -> [String: Any] { changedValues() }

    /// The values as last fetched or saved, for `keys` (all when nil).
    open func committedValues(forKeys keys: [String]?) -> [String: Any] {
        var result: [String: Any] = [:]
        for key in keys ?? Array(entity.propertiesByName.keys) {
            guard let value = __cdState.committed[key] else { continue }
            if let ids = value as? [NSManagedObjectID], let relationship = entity.relationshipsByName[key] {
                let objects = ids.compactMap { managedObjectContext?.object(with: $0) }
                result[key] = relationship.isToMany ? NSSet(array: objects) as Any : (objects.first.map { $0 as Any } ?? NSNull())
            } else {
                result[key] = value
            }
        }
        return result
    }

    open func objectIDs(forRelationshipNamed key: String) -> [NSManagedObjectID] {
        guard let relation = __cdState.values[key] as? _CDRelationship else { return [] }
        return relation.objects?.map(\.objectID) ?? relation.ids
    }

    /// Whether the relationship `key` still holds IDs rather than objects.
    open func hasFault(forRelationshipNamed key: String) -> Bool {
        (__cdState.values[key] as? _CDRelationship)?.objects == nil && __cdState.values[key] != nil
    }

    // MARK: Hooks

    open func awakeFromFetch() {}
    open func awakeFromInsert() {}
    open func awake(fromSnapshotEvents flags: NSSnapshotEventType) {}
    open func willSave() {}
    open func didSave() {}
    open func prepareForDeletion() {}
    open func willTurnIntoFault() {}
    open func didTurnIntoFault() {}
    open func willAccessValue(forKey key: String?) {}
    open func didAccessValue(forKey key: String?) {}

    // MARK: Validation

    /// Checks the value for `key`: required, the model's validation predicates. Throws the validation error.
    open func validateValue(_ value: AutoreleasingUnsafeMutablePointer<AnyObject?>, forKey key: String) throws {
        try _validate(key: key, value: value.pointee)
    }

    open func validateForInsert() throws { try _validateAll() }
    open func validateForUpdate() throws { try _validateAll() }

    /// Fails when a relationship with the deny rule still holds objects.
    open func validateForDelete() throws {
        for relationship in entity.relationshipsByName.values where relationship.deleteRule == .denyDeleteRule {
            if !_relatedObjects(relationship.name).isEmpty {
                throw _CDErrors.validation(.validationRelationshipDeniedDelete, object: self, key: relationship.name, value: nil)
            }
        }
    }

    func _validate(key: String, value: Any?) throws {
        guard let property = entity.propertiesByName[key], !property.isTransient else { return }
        let value = value.flatMap { $0 is NSNull ? nil : $0 }
        if let relationship = property as? NSRelationshipDescription {
            let count = _relatedObjects(key).count
            if !relationship.isOptional && count == 0 {
                throw _CDErrors.validation(.validationMissingMandatoryProperty, object: self, key: key, value: nil)
            }
            if relationship.isToMany {
                if relationship.minCount > 0 && count > 0 && count < relationship.minCount {
                    throw _CDErrors.validation(.validationRelationshipLacksMinimumCount, object: self, key: key, value: nil)
                }
                if relationship.maxCount > 0 && count > relationship.maxCount {
                    throw _CDErrors.validation(.validationRelationshipExceedsMaximumCount, object: self, key: key, value: nil)
                }
            }
            return
        }
        guard let value else {
            if !property.isOptional {
                throw _CDErrors.validation(.validationMissingMandatoryProperty, object: self, key: key, value: nil)
            }
            return
        }
        for predicate in property.validationPredicates where !predicate.evaluate(with: value) {
            throw _CDErrors.validation(.managedObjectValidation, object: self, key: key, value: value, predicate: predicate)
        }
    }

    func _validateAll() throws {
        var errors: [Error] = []
        for key in entity.propertiesByName.keys.sorted() {
            do {
                if entity.relationshipsByName[key] != nil {
                    try _validate(key: key, value: nil)
                } else {
                    try _validate(key: key, value: __cdState.values[key])
                }
            } catch {
                errors.append(error)
            }
        }
        if errors.count == 1 { throw errors[0] }
        if errors.count > 1 { throw _CDErrors.multiple(errors) }
    }

    open override var description: String {
        "<\(type(of: self)): \(objectID.uriRepresentation().absoluteString)> \(entity.name ?? "")"
    }
}

/// The objects a relationship value holds, from whatever a caller sets it to.
enum _CDObjects {
    static func list(_ value: Any?) -> [NSManagedObject] {
        switch value {
        case nil, is NSNull: return []
        case let object as NSManagedObject: return [object]
        case let set as NSOrderedSet: return set.array.compactMap { $0 as? NSManagedObject }
        case let set as NSSet: return set.allObjects.compactMap { $0 as? NSManagedObject }
        case let array as NSArray: return array.compactMap { $0 as? NSManagedObject }
        case let value?:
            return (_PredicateValues.collection(value) ?? []).compactMap { $0 as? NSManagedObject }
        }
    }
}

/// A set standing for a to-many relationship: adding and removing objects changes the relationship.
final class _CDRelationshipSet: NSMutableSet {
    private weak var owner: NSManagedObject?
    private var key: String = ""

    init(owner: NSManagedObject, key: String) {
        self.owner = owner
        self.key = key
        super.init(capacity: 0)
    }

    required convenience init(arrayLiteral elements: Any...) {
        self.init(capacity: elements.count)
    }

    required init(capacity numItems: Int) {
        super.init(capacity: numItems)
    }

    required init?(coder: NSCoder) { nil }

    private var objects: [NSManagedObject] { owner?._relatedObjects(key) ?? [] }

    override var count: Int { objects.count }

    override func member(_ object: Any) -> Any? {
        guard let object = object as? NSManagedObject else { return nil }
        return objects.first { $0 === object }
    }

    override func objectEnumerator() -> NSEnumerator { NSArray(array: objects).objectEnumerator() }

    override func add(_ object: Any) {
        guard let owner, let object = object as? NSManagedObject else { return }
        owner.setValue(NSSet(array: objects + [object]), forKey: key)
    }

    override func remove(_ object: Any) {
        guard let owner, let object = object as? NSManagedObject else { return }
        owner.setValue(NSSet(array: objects.filter { $0 !== object }), forKey: key)
    }
}

/// The errors saving and validating throw.
enum _CDErrors {
    static func validation(_ code: CocoaError.Code, object: NSManagedObject, key: String, value: Any?, predicate: NSPredicate? = nil) -> CocoaError {
        var info: [String: Any] = [
            NSValidationObjectErrorKey: object, NSValidationKeyErrorKey: key,
            NSLocalizedDescriptionKey: "\(key) of \(object.entity.name ?? "an object") isn't valid",
        ]
        if let value { info[NSValidationValueErrorKey] = value }
        if let predicate { info[NSValidationPredicateErrorKey] = predicate }
        return CocoaError(code, userInfo: info)
    }

    static func multiple(_ errors: [Error]) -> CocoaError {
        CocoaError(.validationMultipleErrors, userInfo: [
            NSDetailedErrorsKey: errors.map { $0 as NSError },
            NSLocalizedDescriptionKey: "Multiple validation errors occurred.",
        ])
    }

    static func store(_ code: CocoaError.Code, _ message: String, url: URL? = nil, underlying: Error? = nil) -> CocoaError {
        var info: [String: Any] = [NSLocalizedDescriptionKey: message]
        if let url { info[NSURLErrorKey] = url; info[NSFilePathErrorKey] = url.path }
        if let underlying { info[NSUnderlyingErrorKey] = underlying as NSError }
        return CocoaError(code, userInfo: info)
    }
}

/// Events that change an object's values from its snapshot: refreshes, rollbacks, undo and merges.
public struct NSSnapshotEventType: OptionSet, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static var undoInsertion: NSSnapshotEventType { .init(rawValue: 1 << 1) }
    public static var undoDeletion: NSSnapshotEventType { .init(rawValue: 1 << 2) }
    public static var undoUpdate: NSSnapshotEventType { .init(rawValue: 1 << 3) }
    public static var rollback: NSSnapshotEventType { .init(rawValue: 1 << 4) }
    public static var refresh: NSSnapshotEventType { .init(rawValue: 1 << 5) }
    public static var mergePolicy: NSSnapshotEventType { .init(rawValue: 1 << 6) }
}

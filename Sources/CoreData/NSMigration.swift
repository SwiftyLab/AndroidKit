import Foundation

// Mapping models and the migration manager: a store is migrated by reading it with the source model, making the
// destination objects entity mapping by entity mapping through each mapping's migration policy, and saving them
// to a store of the destination model.

/// What an entity mapping does.
public enum NSEntityMappingType: UInt, @unchecked Sendable {
    case undefinedEntityMappingType = 0
    case customEntityMappingType = 1
    case addEntityMappingType = 2
    case removeEntityMappingType = 3
    case copyEntityMappingType = 4
    case transformEntityMappingType = 5
}

// MARK: Mapping models

/// How the entities of a source model become those of a destination model.
open class NSMappingModel: NSObject, @unchecked Sendable {
    private var _entityMappings: [NSEntityMapping] = []

    public override init() { super.init() }

    /// A mapping model file. Compiled mapping models (`.cdm`) are Apple's archive format, which can't be read
    /// here, so this is nil for any file.
    public convenience init?(contentsOf url: URL?) {
        return nil
    }

    /// The mapping model in `bundles` (the main bundle when nil) between the two models. Bundles here hold no
    /// compiled mapping models, so there's none: use `inferredMappingModel(forSourceModel:destinationModel:)`, or
    /// build one in code.
    public convenience init?(from bundles: [Bundle]?, forSourceModel sourceModel: NSManagedObjectModel?, destinationModel: NSManagedObjectModel?) {
        return nil
    }

    /// The mapping lightweight migration would use: entities and properties matched by name or by their
    /// `renamingIdentifier`, new entities added, removed ones dropped.
    open class func inferredMappingModel(forSourceModel sourceModel: NSManagedObjectModel, destinationModel: NSManagedObjectModel) throws -> NSMappingModel {
        let model = NSMappingModel()
        let sources = sourceModel.entitiesByName
        var matched = Set<String>()
        for destination in destinationModel.entities {
            guard let name = destination.name else { continue }
            let source = sources[destination.renamingIdentifier ?? name] ?? sources[name]
            let mapping = NSEntityMapping()
            mapping.destinationEntityName = name
            mapping.destinationEntityVersionHash = destination.versionHash
            guard let source, let sourceName = source.name, !destination.isAbstract else {
                if !destination.isAbstract {
                    mapping.name = "Add\(name)"
                    mapping.mappingType = .addEntityMappingType
                    model._entityMappings.append(mapping)
                }
                continue
            }
            matched.insert(sourceName)
            mapping.sourceEntityName = sourceName
            mapping.sourceEntityVersionHash = source.versionHash
            mapping.name = "\(sourceName)To\(name)"
            mapping.mappingType = source.versionHash == destination.versionHash ? .copyEntityMappingType : .transformEntityMappingType
            mapping.attributeMappings = destination.properties.compactMap { $0 as? NSAttributeDescription }.filter { !$0.isTransient }.map { attribute in
                let property = NSPropertyMapping()
                property.name = attribute.name
                let from = attribute.renamingIdentifier.flatMap { source.attributesByName[$0] } ?? source.attributesByName[attribute.name]
                property._sourceName = from?.name
                return property
            }
            mapping.relationshipMappings = destination.properties.compactMap { $0 as? NSRelationshipDescription }.map { relationship in
                let property = NSPropertyMapping()
                property.name = relationship.name
                let from = relationship.renamingIdentifier.flatMap { source.relationshipsByName[$0] } ?? source.relationshipsByName[relationship.name]
                property._sourceName = from?.name
                return property
            }
            model._entityMappings.append(mapping)
        }
        for source in sourceModel.entities where !matched.contains(source.name ?? "") && !source.isAbstract {
            let mapping = NSEntityMapping()
            mapping.name = "Remove\(source.name ?? "")"
            mapping.sourceEntityName = source.name
            mapping.sourceEntityVersionHash = source.versionHash
            mapping.mappingType = .removeEntityMappingType
            model._entityMappings.append(mapping)
        }
        return model
    }

    open var entityMappings: [NSEntityMapping]! {
        get { _entityMappings }
        set { _entityMappings = newValue ?? [] }
    }

    open var entityMappingsByName: [String: NSEntityMapping] {
        Dictionary(_entityMappings.map { ($0.name ?? "", $0) }, uniquingKeysWith: { a, _ in a })
    }
}

/// How one source entity's objects become destination objects.
open class NSEntityMapping: NSObject, @unchecked Sendable {
    public override init() { super.init() }

    open var name: String!
    open var mappingType: NSEntityMappingType = .undefinedEntityMappingType
    open var sourceEntityName: String?
    open var sourceEntityVersionHash: Data?
    open var destinationEntityName: String?
    open var destinationEntityVersionHash: Data?
    /// The mappings of the destination's attributes; nil maps each attribute from the source one of its name.
    open var attributeMappings: [NSPropertyMapping]?
    /// The mappings of the destination's relationships; nil maps each from the source one of its name.
    open var relationshipMappings: [NSPropertyMapping]?
    /// Kept for compatibility: expressions can't be evaluated here, so every source object is migrated.
    open var sourceExpression: NSExpression?
    open var userInfo: [AnyHashable: Any]?
    /// The `NSEntityMigrationPolicy` subclass to migrate with, by name ("MyApp.MyPolicy").
    open var entityMigrationPolicyClassName: String?
}

/// How one destination property gets its value.
open class NSPropertyMapping: NSObject, @unchecked Sendable {
    /// The source property an inferred mapping reads.
    var _sourceName: String?

    public override init() { super.init() }

    open var name: String?
    /// Kept for compatibility: Android's Foundation can't evaluate expressions, so the value comes from the source
    /// property of the same name (or the one an inferred mapping matched).
    open var valueExpression: NSExpression?
    open var userInfo: [AnyHashable: Any]?

    var _sourceKey: String? { _sourceName ?? name }
}

// MARK: Migration policies

/// What a migration does for one entity mapping. Subclass it and name the subclass in the mapping's
/// `entityMigrationPolicyClassName` to change how objects are made.
open class NSEntityMigrationPolicy: NSObject, @unchecked Sendable {
    public required override init() { super.init() }

    open func begin(_ mapping: NSEntityMapping, with manager: NSMigrationManager) throws {}

    /// Makes the destination object for `sInstance` and copies the mapped attributes into it.
    open func createDestinationInstances(forSource sInstance: NSManagedObject, in mapping: NSEntityMapping, manager: NSMigrationManager) throws {
        guard let entity = manager.destinationEntity(for: mapping) else { return }
        let destination = NSEntityDescription.insertNewObject(forEntityName: entity.name ?? "", into: manager.destinationContext)
        let sourceAttributes = sInstance.entity.attributesByName
        let mappings = mapping.attributeMappings ?? entity.attributesByName.keys.sorted().map { name in
            let property = NSPropertyMapping()
            property.name = name
            return property
        }
        for property in mappings {
            guard let name = property.name, entity.attributesByName[name] != nil,
                  let key = property._sourceKey, sourceAttributes[key] != nil else { continue }
            destination.setValue(sInstance.value(forKey: key), forKey: name)
        }
        manager.associate(sourceInstance: sInstance, withDestinationInstance: destination, for: mapping)
    }

    open func endInstanceCreation(forMapping mapping: NSEntityMapping, manager: NSMigrationManager) throws {}

    /// Points `dInstance`'s relationships at the destination objects of its source object's related objects.
    open func createRelationships(forDestination dInstance: NSManagedObject, in mapping: NSEntityMapping, manager: NSMigrationManager) throws {
        guard let source = manager.sourceInstances(forEntityMappingName: mapping.name ?? "", destinationInstances: [dInstance]).first else { return }
        let relationships = dInstance.entity.relationshipsByName
        let sourceRelationships = source.entity.relationshipsByName
        let mappings = mapping.relationshipMappings ?? relationships.keys.sorted().map { name in
            let property = NSPropertyMapping()
            property.name = name
            return property
        }
        for property in mappings {
            guard let name = property.name, let relationship = relationships[name],
                  let key = property._sourceKey, sourceRelationships[key] != nil else { continue }
            let related = _CDRelated.objects(source.value(forKey: key))
            let mapped = related.compactMap { manager._destination(for: $0) }
            if relationship.isToMany {
                if relationship.isOrdered {
                    dInstance.setValue(NSOrderedSet(array: mapped), forKey: name)
                } else {
                    dInstance.setValue(NSSet(array: mapped), forKey: name)
                }
            } else {
                dInstance.setValue(mapped.first, forKey: name)
            }
        }
    }

    open func endRelationshipCreation(forMapping mapping: NSEntityMapping, manager: NSMigrationManager) throws {}

    open func performCustomValidation(forMapping mapping: NSEntityMapping, manager: NSMigrationManager) throws {}

    open func end(_ mapping: NSEntityMapping, manager: NSMigrationManager) throws {}
}

enum _CDRelated {
    static func objects(_ value: Any?) -> [NSManagedObject] {
        switch value {
        case let object as NSManagedObject: return [object]
        case let set as Set<NSManagedObject>: return Array(set)
        case let array as [NSManagedObject]: return array
        case let set as NSSet: return set.allObjects.compactMap { $0 as? NSManagedObject }
        case let set as NSOrderedSet: return set.array.compactMap { $0 as? NSManagedObject }
        default: return []
        }
    }
}

// MARK: The migration manager

/// Migrates a store from one model to another with a mapping model.
open class NSMigrationManager: NSObject, @unchecked Sendable {
    private let _sourceModel: NSManagedObjectModel
    private let _destinationModel: NSManagedObjectModel
    private var _mappingModel = NSMappingModel()
    private var _sourceContext: NSManagedObjectContext?
    private var _destinationContext: NSManagedObjectContext?
    private var _currentMapping: NSEntityMapping?
    private var _progress: Float = 0
    private var _cancelError: Error?
    /// Destination objects by mapping name and source object, and the way back.
    private var _forward: [String: [ObjectIdentifier: [NSManagedObject]]] = [:]
    private var _backward: [String: [ObjectIdentifier: [NSManagedObject]]] = [:]
    private var _created: [String: [NSManagedObject]] = [:]
    private var _anyDestination: [ObjectIdentifier: NSManagedObject] = [:]

    public init(sourceModel: NSManagedObjectModel, destinationModel: NSManagedObjectModel) {
        _sourceModel = sourceModel
        _destinationModel = destinationModel
        super.init()
    }

    open var sourceModel: NSManagedObjectModel { _sourceModel }
    open var destinationModel: NSManagedObjectModel { _destinationModel }
    open var mappingModel: NSMappingModel { _mappingModel }
    open var userInfo: [AnyHashable: Any]?
    /// Kept for compatibility: every store type migrates the same way here.
    open var usesStoreSpecificMigrationManager = false

    /// The context the source store is read through, while a migration runs.
    open var sourceContext: NSManagedObjectContext {
        _sourceContext ?? NSManagedObjectContext(concurrencyType: .privateQueueConcurrencyType)
    }

    /// The context destination objects are made in, while a migration runs.
    open var destinationContext: NSManagedObjectContext {
        _destinationContext ?? NSManagedObjectContext(concurrencyType: .privateQueueConcurrencyType)
    }

    open var currentEntityMapping: NSEntityMapping { _currentMapping ?? NSEntityMapping() }

    /// How far the running migration is, from 0 to 1.
    open var migrationProgress: Float { _progress }

    open func sourceEntity(for mEntity: NSEntityMapping) -> NSEntityDescription? {
        mEntity.sourceEntityName.flatMap { _sourceModel.entitiesByName[$0] }
    }

    open func destinationEntity(for mEntity: NSEntityMapping) -> NSEntityDescription? {
        mEntity.destinationEntityName.flatMap { _destinationModel.entitiesByName[$0] }
    }

    open func associate(sourceInstance: NSManagedObject, withDestinationInstance destinationInstance: NSManagedObject, for entityMapping: NSEntityMapping) {
        let name = entityMapping.name ?? ""
        _forward[name, default: [:]][ObjectIdentifier(sourceInstance), default: []].append(destinationInstance)
        _backward[name, default: [:]][ObjectIdentifier(destinationInstance), default: []].append(sourceInstance)
        _created[name, default: []].append(destinationInstance)
        if _anyDestination[ObjectIdentifier(sourceInstance)] == nil { _anyDestination[ObjectIdentifier(sourceInstance)] = destinationInstance }
    }

    /// The destination objects made for `sourceInstances` (for all of the mapping's when nil).
    open func destinationInstances(forEntityMappingName mappingName: String, sourceInstances: [NSManagedObject]?) -> [NSManagedObject] {
        guard let sourceInstances else { return _created[mappingName] ?? [] }
        return sourceInstances.flatMap { _forward[mappingName]?[ObjectIdentifier($0)] ?? [] }
    }

    /// The source objects `destinationInstances` were made from (all of the mapping's when nil).
    open func sourceInstances(forEntityMappingName mappingName: String, destinationInstances: [NSManagedObject]?) -> [NSManagedObject] {
        guard let destinationInstances else {
            var seen = Set<ObjectIdentifier>()
            return (_backward[mappingName] ?? [:]).values.flatMap { $0 }.filter { seen.insert(ObjectIdentifier($0)).inserted }
        }
        return destinationInstances.flatMap { _backward[mappingName]?[ObjectIdentifier($0)] ?? [] }
    }

    func _destination(for source: NSManagedObject) -> NSManagedObject? { _anyDestination[ObjectIdentifier(source)] }

    /// Stops the running migration: `migrateStore` throws `error`.
    open func cancelMigrationWithError(_ error: any Error) { _cancelError = error }

    /// Forgets the associations of the last migration.
    open func reset() {
        _forward = [:]; _backward = [:]; _created = [:]; _anyDestination = [:]
        _currentMapping = nil; _progress = 0; _cancelError = nil
        _sourceContext = nil; _destinationContext = nil
    }

    /// Reads the store at `sourceURL` with the source model and writes a store of the destination model at `dURL`,
    /// with `mappings` (inferred when nil).
    open func migrateStore(from sourceURL: URL, sourceType sStoreType: String, options sOptions: [AnyHashable: Any]? = nil, with mappings: NSMappingModel?,
                           toDestinationURL dURL: URL, destinationType dStoreType: String, destinationOptions dOptions: [AnyHashable: Any]? = nil) throws {
        reset()
        _mappingModel = try mappings ?? NSMappingModel.inferredMappingModel(forSourceModel: _sourceModel, destinationModel: _destinationModel)
        let sourceCoordinator = NSPersistentStoreCoordinator(managedObjectModel: _sourceModel)
        let destinationCoordinator = NSPersistentStoreCoordinator(managedObjectModel: _destinationModel)
        do {
            try sourceCoordinator.addPersistentStore(ofType: sStoreType, configurationName: nil, at: sourceURL, options: sOptions)
        } catch {
            throw CocoaError(CocoaError.Code(rawValue: NSMigrationManagerSourceStoreError), userInfo: [
                NSLocalizedDescriptionKey: "The source store can't be opened", NSUnderlyingErrorKey: error as NSError,
            ])
        }
        do {
            try destinationCoordinator.addPersistentStore(ofType: dStoreType, configurationName: nil, at: dURL, options: dOptions)
        } catch {
            throw CocoaError(CocoaError.Code(rawValue: NSMigrationManagerDestinationStoreError), userInfo: [
                NSLocalizedDescriptionKey: "The destination store can't be opened", NSUnderlyingErrorKey: error as NSError,
            ])
        }
        let source = NSManagedObjectContext(concurrencyType: .privateQueueConcurrencyType)
        source.persistentStoreCoordinator = sourceCoordinator
        let destination = NSManagedObjectContext(concurrencyType: .privateQueueConcurrencyType)
        destination.persistentStoreCoordinator = destinationCoordinator
        _sourceContext = source
        _destinationContext = destination
        defer { _currentMapping = nil }

        let mappings = _mappingModel.entityMappings.filter {
            ![.addEntityMappingType, .removeEntityMappingType].contains($0.mappingType) && $0.sourceEntityName != nil && $0.destinationEntityName != nil
        }
        var policies: [ObjectIdentifier: NSEntityMigrationPolicy] = [:]
        func policy(_ mapping: NSEntityMapping) throws -> NSEntityMigrationPolicy {
            if let known = policies[ObjectIdentifier(mapping)] { return known }
            var made = NSEntityMigrationPolicy()
            if let name = mapping.entityMigrationPolicyClassName, !name.isEmpty {
                guard let type = NSClassFromString(name) as? NSEntityMigrationPolicy.Type else {
                    throw CocoaError(CocoaError.Code(rawValue: NSEntityMigrationPolicyError), userInfo: [
                        NSLocalizedDescriptionKey: "No migration policy class named \(name)",
                    ])
                }
                made = type.init()
            }
            policies[ObjectIdentifier(mapping)] = made
            return made
        }
        func checkCancelled() throws {
            if let error = _cancelError {
                _cancelError = nil
                throw error
            }
        }
        let steps = Float(max(mappings.count * 3, 1))
        var done: Float = 0
        func step() { done += 1; _progress = min(done / steps, 1) }

        for mapping in mappings {
            _currentMapping = mapping
            let policy = try policy(mapping)
            try policy.begin(mapping, with: self)
            let request = NSFetchRequest<NSManagedObject>(entityName: mapping.sourceEntityName ?? "")
            request.includesSubentities = false
            for object in try source.fetch(request) {
                try policy.createDestinationInstances(forSource: object, in: mapping, manager: self)
                try checkCancelled()
            }
            try policy.endInstanceCreation(forMapping: mapping, manager: self)
            try checkCancelled()
            step()
        }
        for mapping in mappings {
            _currentMapping = mapping
            let policy = try policy(mapping)
            for object in destinationInstances(forEntityMappingName: mapping.name ?? "", sourceInstances: nil) {
                try policy.createRelationships(forDestination: object, in: mapping, manager: self)
                try checkCancelled()
            }
            try policy.endRelationshipCreation(forMapping: mapping, manager: self)
            try checkCancelled()
            step()
        }
        for mapping in mappings {
            _currentMapping = mapping
            let policy = try policy(mapping)
            try policy.performCustomValidation(forMapping: mapping, manager: self)
            try policy.end(mapping, manager: self)
            try checkCancelled()
            step()
        }
        try destination.save()
        _progress = 1
    }

    public func migrateStore(from sourceURL: URL, type sourceType: NSPersistentStore.StoreType, options sourceOptions: [AnyHashable: Any]? = nil, mapping: NSMappingModel,
                             to destinationURL: URL, type destinationType: NSPersistentStore.StoreType, options destinationOptions: [AnyHashable: Any]? = nil) throws {
        try migrateStore(from: sourceURL, sourceType: sourceType.rawValue, options: sourceOptions, with: mapping,
                         toDestinationURL: destinationURL, destinationType: destinationType.rawValue, destinationOptions: destinationOptions)
    }
}

// MARK: Staged migration

/// One step of a staged migration.
open class NSMigrationStage: NSObject, @unchecked Sendable {
    public override init() { super.init() }

    open var label: String!
}

/// A step between model versions that lightweight migration handles.
open class NSLightweightMigrationStage: NSMigrationStage, @unchecked Sendable {
    private var _checksums: [String] = []

    public convenience init(_ checksums: [String]) {
        self.init()
        _checksums = checksums
    }

    open var versionChecksums: [String] { _checksums }
}

/// A step from one model version to the next, with code to run before and after the store changes model.
open class NSCustomMigrationStage: NSMigrationStage, @unchecked Sendable {
    private var _current: NSManagedObjectModelReference!
    private var _next: NSManagedObjectModelReference!

    public convenience init(migratingFrom currentModel: NSManagedObjectModelReference, to nextModel: NSManagedObjectModelReference) {
        self.init()
        _current = currentModel
        _next = nextModel
    }

    open var currentModel: NSManagedObjectModelReference { _current }
    open var nextModel: NSManagedObjectModelReference { _next }

    /// Runs with the store still on `currentModel`, through the manager's `container`.
    public var willMigrateHandler: ((NSStagedMigrationManager, NSCustomMigrationStage) throws -> Void)?
    /// Runs once the store is on `nextModel`, through the manager's `container`.
    public var didMigrateHandler: ((NSStagedMigrationManager, NSCustomMigrationStage) throws -> Void)?
}

/// The stages a store goes through to reach the newest model, given to a store as its
/// `NSPersistentStoreStagedMigrationManagerOptionKey` option.
open class NSStagedMigrationManager: NSObject, @unchecked Sendable {
    private var _stages: [NSMigrationStage] = []
    private var _container: NSPersistentContainer?

    public convenience init(_ stages: [NSMigrationStage]) {
        self.init()
        _stages = stages
    }

    open var stages: [NSMigrationStage] { _stages }

    /// The container the running stage's handler works through; nil outside a handler.
    open var container: NSPersistentContainer? { _container }

    /// Runs the custom stages from the one whose current model the store at `url` was last saved with. Lightweight
    /// steps need nothing here: a store keeps the values whose names still match the new model.
    func _migrate(storeAt url: URL, type: String, options: [AnyHashable: Any]?) throws {
        guard type != NSInMemoryStoreType, FileManager.default.fileExists(atPath: url.path) else { return }
        let checksum = try _CDStoreFile.read(url).metadata[NSPersistentStoreModelVersionChecksumKey] as? String
        guard checksum != nil else { return }
        let custom = _stages.compactMap { $0 as? NSCustomMigrationStage }
        guard let start = custom.firstIndex(where: { $0.currentModel._matches(checksum) }) else { return }
        var storeOptions = options ?? [:]
        storeOptions[NSPersistentStoreStagedMigrationManagerOptionKey] = nil
        for stage in custom[start...] {
            if let handler = stage.willMigrateHandler {
                try _run(handler, stage, model: stage.currentModel.resolvedModel, url: url, type: type, options: storeOptions)
            }
            let next = stage.nextModel.resolvedModel
            if let handler = stage.didMigrateHandler {
                try _run(handler, stage, model: next, url: url, type: type, options: storeOptions)
            } else {
                try _resave(url: url, type: type, model: next)
            }
        }
    }

    private func _run(_ handler: (NSStagedMigrationManager, NSCustomMigrationStage) throws -> Void, _ stage: NSCustomMigrationStage,
                      model: NSManagedObjectModel, url: URL, type: String, options: [AnyHashable: Any]) throws {
        let container = NSPersistentContainer(name: url.deletingPathExtension().lastPathComponent, managedObjectModel: model)
        try container.persistentStoreCoordinator.addPersistentStore(ofType: type, configurationName: nil, at: url, options: options)
        _container = container
        defer { _container = nil }
        try handler(self, stage)
        if container.viewContext.hasChanges { try container.viewContext.save() }
        try _resave(url: url, type: type, model: model, coordinator: container.persistentStoreCoordinator)
    }

    /// Writes the store again so its metadata names `model`.
    private func _resave(url: URL, type: String, model: NSManagedObjectModel, coordinator: NSPersistentStoreCoordinator? = nil) throws {
        let coordinator = coordinator ?? NSPersistentStoreCoordinator(managedObjectModel: model)
        let store = try coordinator.persistentStore(for: url) ?? coordinator.addPersistentStore(ofType: type, configurationName: nil, at: url)
        try store._save(model: model)
    }
}

extension NSManagedObjectModelReference {
    /// Whether the reference names the model a store with this checksum was saved with: by the checksum it was
    /// made with, or by its model's own.
    func _matches(_ checksum: String?) -> Bool {
        guard let checksum else { return false }
        return versionChecksum == checksum || resolvedModel.versionChecksum == checksum
    }
}

// MARK: Expression properties

/// A property whose value comes from an expression, for dictionary fetches. Android's Foundation can't evaluate
/// expressions, so such properties are left out of the results.
open class NSExpressionDescription: NSPropertyDescription, @unchecked Sendable {
    public override init() { super.init() }

    open var expression: NSExpression?
    open var expressionResultType: NSAttributeType = .undefinedAttributeType

    public var resultType: NSAttributeDescription.AttributeType {
        get { NSAttributeDescription.AttributeType(rawValue: expressionResultType) }
        set { expressionResultType = newValue.rawValue }
    }

    open override func copy(with zone: NSZone? = nil) -> Any {
        let copy = NSExpressionDescription()
        _copyBase(to: copy)
        copy.expression = expression
        copy.expressionResultType = expressionResultType
        return copy
    }
}

/// An attribute whose value comes from an expression on the object. Android's Foundation can't evaluate
/// expressions, so the value is stored as set, like any attribute.
open class NSDerivedAttributeDescription: NSAttributeDescription, @unchecked Sendable {
    public override init() { super.init() }

    open var derivationExpression: NSExpression?

    open override func copy(with zone: NSZone? = nil) -> Any {
        let copy = NSDerivedAttributeDescription()
        _copyAttribute(to: copy)
        copy.derivationExpression = derivationExpression
        return copy
    }
}

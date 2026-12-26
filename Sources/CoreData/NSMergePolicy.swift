import Foundation

/// How a save settles objects that clash with what's saved.
public enum NSMergePolicyType: UInt, @unchecked Sendable {
    case errorMergePolicyType = 0
    case mergeByPropertyStoreTrumpMergePolicyType = 1
    case mergeByPropertyObjectTrumpMergePolicyType = 2
    case overwriteMergePolicyType = 3
    case rollbackMergePolicyType = 4
}

/// A policy for clashes at save. Uniqueness constraints are settled by it: with the error policy a save that
/// inserts a second object with the same constrained values fails; with the others the objects become one, keeping
/// the new values (object trump, overwrite) or the saved ones (store trump, rollback).
open class NSMergePolicy: NSObject, @unchecked Sendable {
    private let _type: NSMergePolicyType

    public init(merge ty: NSMergePolicyType) {
        _type = ty
        super.init()
    }

    open var mergeType: NSMergePolicyType { _type }

    private static let _error = NSMergePolicy(merge: .errorMergePolicyType)
    private static let _storeTrump = NSMergePolicy(merge: .mergeByPropertyStoreTrumpMergePolicyType)
    private static let _objectTrump = NSMergePolicy(merge: .mergeByPropertyObjectTrumpMergePolicyType)
    private static let _overwrite = NSMergePolicy(merge: .overwriteMergePolicyType)
    private static let _rollback = NSMergePolicy(merge: .rollbackMergePolicyType)

    open class var error: NSMergePolicy { _error }
    open class var mergeByPropertyStoreTrump: NSMergePolicy { _storeTrump }
    open class var mergeByPropertyObjectTrump: NSMergePolicy { _objectTrump }
    open class var overwrite: NSMergePolicy { _overwrite }
    open class var rollback: NSMergePolicy { _rollback }

    /// Settles `list`; the error policy throws, the others keep the side their type names.
    open func resolve(mergeConflicts list: [Any]) throws {
        if _type == .errorMergePolicyType, !list.isEmpty {
            throw CocoaError(.managedObjectMerge, userInfo: [NSPersistentStoreSaveConflictsErrorKey: list])
        }
    }

    open func resolve(optimisticLockingConflicts list: [NSMergeConflict]) throws {
        try resolve(mergeConflicts: list)
    }

    open func resolve(constraintConflicts list: [NSConstraintConflict]) throws {
        if _type == .errorMergePolicyType, !list.isEmpty {
            throw CocoaError(.managedObjectConstraintMerge, userInfo: [NSPersistentStoreSaveConflictsErrorKey: list])
        }
    }

    /// The policy a context's `mergePolicy` value stands for.
    static func from(_ value: Any) -> NSMergePolicy {
        if let policy = value as? NSMergePolicy { return policy }
        if let type = value as? NSMergePolicyType { return NSMergePolicy(merge: type) }
        return .error
    }
}

public var NSErrorMergePolicy: AnyObject { NSMergePolicy.error }
public var NSMergeByPropertyStoreTrumpMergePolicy: AnyObject { NSMergePolicy.mergeByPropertyStoreTrump }
public var NSMergeByPropertyObjectTrumpMergePolicy: AnyObject { NSMergePolicy.mergeByPropertyObjectTrump }
public var NSOverwriteMergePolicy: AnyObject { NSMergePolicy.overwrite }
public var NSRollbackMergePolicy: AnyObject { NSMergePolicy.rollback }

/// An object whose saved version changed since it was fetched.
open class NSMergeConflict: NSObject {
    private let _source: NSManagedObject
    private let _cached: [String: Any]?
    private let _persisted: [String: Any]?
    let _newVersion: Int
    let _oldVersion: Int

    public init(source srcObject: NSManagedObject, newVersion newvers: Int, oldVersion oldvers: Int, cachedSnapshot cachesnap: [String: Any]?, persistedSnapshot persnap: [String: Any]?) {
        _source = srcObject
        _newVersion = newvers
        _oldVersion = oldvers
        _cached = cachesnap
        _persisted = persnap
        super.init()
    }

    open var sourceObject: NSManagedObject { _source }
    open var objectSnapshot: [String: Any]? { _source.committedValues(forKeys: nil) }
    open var cachedSnapshot: [String: Any]? { _cached }
    open var persistedSnapshot: [String: Any]? { _persisted }
    open var newVersionNumber: Int { _newVersion }
    open var oldVersionNumber: Int { _oldVersion }
}

/// Objects whose values clash on a uniqueness constraint.
open class NSConstraintConflict: NSObject {
    private let _constraint: [String]
    private let _database: NSManagedObject?
    private let _databaseSnapshot: [String: Any]?
    private let _conflicting: [NSManagedObject]
    private let _conflictingSnapshots: [[AnyHashable: Any]]
    private let _values: [String: Any]

    public convenience init(constraint contraint: [String], database databaseObject: NSManagedObject?, databaseSnapshot: [AnyHashable: Any]?, conflicting conflictingObjects: [NSManagedObject], conflictingSnapshots: [Any]) {
        var values: [String: Any] = [:]
        if let first = conflictingObjects.first {
            for key in contraint { values[key] = first.value(forKey: key) ?? NSNull() }
        }
        self.init(constraint: contraint, database: databaseObject, databaseSnapshot: databaseSnapshot,
                  conflicting: conflictingObjects, conflictingSnapshots: conflictingSnapshots, values: values)
    }

    init(constraint: [String], database: NSManagedObject?, databaseSnapshot: [AnyHashable: Any]?, conflicting: [NSManagedObject], conflictingSnapshots: [Any], values: [String: Any]) {
        _constraint = constraint
        _database = database
        var snapshot: [String: Any]?
        if let databaseSnapshot {
            snapshot = [:]
            for (key, value) in databaseSnapshot { if let key = key as? String { snapshot?[key] = value } }
        }
        _databaseSnapshot = snapshot
        _conflicting = conflicting
        _conflictingSnapshots = conflictingSnapshots.compactMap { $0 as? [AnyHashable: Any] ?? ($0 as? [String: Any]).map { d in
            Dictionary(uniqueKeysWithValues: d.map { (AnyHashable($0.key), $0.value) })
        } }
        _values = values
        super.init()
    }

    open var constraint: [String] { _constraint }
    open var constraintValues: [String: Any] { _values }
    open var databaseObject: NSManagedObject? { _database }
    open var databaseSnapshot: [String: Any]? { _databaseSnapshot }
    open var conflictingObjects: [NSManagedObject] { _conflicting }
    open var conflictingSnapshots: [[AnyHashable: Any]] { _conflictingSnapshots }
}

import Foundation

// MARK: Store types and options

public let NSSQLiteStoreType: String = "SQLite"
public let NSBinaryStoreType: String = "Binary"
public let NSInMemoryStoreType: String = "InMemory"

public let NSStoreTypeKey: String = "NSStoreType"
public let NSStoreUUIDKey: String = "NSStoreUUID"
public let NSStoreModelVersionHashesKey: String = "NSStoreModelVersionHashes"
public let NSStoreModelVersionIdentifiersKey: String = "NSStoreModelVersionIdentifiers"
public let NSPersistentStoreOSCompatibility: String = "NSPersistentStoreOSCompatibility"
public let NSPersistentStoreModelVersionChecksumKey: String = "NSStoreModelVersionChecksumKey"

public let NSReadOnlyPersistentStoreOption: String = "NSReadOnlyPersistentStoreOption"
public let NSPersistentStoreTimeoutOption: String = "NSPersistentStoreTimeoutOption"
public let NSSQLitePragmasOption: String = "NSSQLitePragmasOption"
public let NSSQLiteAnalyzeOption: String = "NSSQLiteAnalyzeOption"
public let NSSQLiteManualVacuumOption: String = "NSSQLiteManualVacuumOption"
public let NSIgnorePersistentStoreVersioningOption: String = "NSIgnorePersistentStoreVersioningOption"
public let NSMigratePersistentStoresAutomaticallyOption: String = "NSMigratePersistentStoresAutomaticallyOption"
public let NSInferMappingModelAutomaticallyOption: String = "NSInferMappingModelAutomaticallyOption"
public let NSPersistentStoreFileProtectionKey: String = "NSPersistentStoreFileProtectionKey"
public let NSPersistentHistoryTrackingKey: String = "NSPersistentHistoryTrackingKey"
public let NSPersistentStoreRemoteChangeNotificationPostOptionKey: String = "NSPersistentStoreRemoteChangeNotificationOptionKey"
public let NSPersistentStoreForceDestroyOption: String = "NSPersistentStoreForceDestroyOption"
public let NSPersistentStoreConnectionPoolMaxSizeKey: String = "NSPersistentStoreConnectionPoolMaxSize"
public let NSBinaryStoreSecureDecodingClasses: String = "NSBinaryStoreSecureDecodingClasses"
public let NSBinaryStoreInsecureDecodingCompatibilityOption: String = "_NSBinaryStoreInsecureDecodingCompatibilityOption"
public let NSPersistentStoreStagedMigrationManagerOptionKey: String = "NSPersistentStoreStagedMigrationManagerOptionKey"
public let NSPersistentStoreDeferredLightweightMigrationOptionKey: String = "NSPersistentStoreDeferredLightweightMigrationOptionKey"

// MARK: Notification keys

public let NSInsertedObjectsKey: String = "inserted"
public let NSUpdatedObjectsKey: String = "updated"
public let NSDeletedObjectsKey: String = "deleted"
public let NSRefreshedObjectsKey: String = "refreshed"
public let NSInvalidatedObjectsKey: String = "invalidated"
public let NSInvalidatedAllObjectsKey: String = "invalidatedAll"
public let NSInsertedObjectIDsKey: String = "inserted_objectIDs"
public let NSUpdatedObjectIDsKey: String = "updated_objectIDs"
public let NSDeletedObjectIDsKey: String = "deleted_objectIDs"
public let NSRefreshedObjectIDsKey: String = "refreshed_objectIDs"
public let NSInvalidatedObjectIDsKey: String = "invalidated_objectIDs"
public let NSManagedObjectContextQueryGenerationKey: String = "newQueryGeneration"
public let NSAddedPersistentStoresKey: String = "added"
public let NSRemovedPersistentStoresKey: String = "removed"
public let NSUUIDChangedPersistentStoresKey: String = "changedUUID"
public let NSPersistentStoreURLKey: String = "storeURL"
public let NSPersistentHistoryTokenKey: String = "historyToken"

extension NSNotification.Name {
    public static let NSManagedObjectContextObjectsDidChange = NSNotification.Name("NSManagedObjectContextObjectsDidChangeNotification")
    public static let NSManagedObjectContextWillSave = NSNotification.Name("NSManagingContextWillSaveChangesNotification")
    public static let NSManagedObjectContextDidSave = NSNotification.Name("NSManagingContextDidSaveChangesNotification")
    public static let NSManagedObjectContextDidSaveObjectIDs = NSNotification.Name("NSManagedObjectContextDidSaveObjectIDsNotification")
    public static let NSManagedObjectContextDidMergeChangesObjectIDs = NSNotification.Name("NSManagedObjectContextDidMergeChangesObjectIDsNotification")
    public static let NSPersistentStoreCoordinatorStoresWillChange = NSNotification.Name("NSPersistentStoreCoordinatorStoresWillChangeNotification")
    public static let NSPersistentStoreCoordinatorStoresDidChange = NSNotification.Name("NSPersistentStoreCoordinatorStoresDidChangeNotification")
    public static let NSPersistentStoreCoordinatorWillRemoveStore = NSNotification.Name("NSPersistentStoreCoordinatorWillRemoveStoreNotification")
    public static let NSPersistentStoreRemoteChange = NSNotification.Name("NSPersistentStoreRemoteChangeNotification")
}

// MARK: Errors

public let NSDetailedErrorsKey: String = "NSDetailedErrors"
public let NSValidationObjectErrorKey: String = "NSValidationErrorObject"
public let NSValidationKeyErrorKey: String = "NSValidationErrorKey"
public let NSValidationPredicateErrorKey: String = "NSValidationErrorPredicate"
public let NSValidationValueErrorKey: String = "NSValidationErrorValue"
public let NSAffectedStoresErrorKey: String = "NSAffectedStoresErrorKey"
public let NSAffectedObjectsErrorKey: String = "NSAffectedObjectsErrorKey"
public let NSPersistentStoreSaveConflictsErrorKey: String = "conflictList"
public let NSSQLiteErrorDomain: String = "NSSQLiteErrorDomain"

public var NSManagedObjectValidationError: Int { 1550 }
public var NSManagedObjectConstraintValidationError: Int { 1551 }
public var NSValidationMultipleErrorsError: Int { 1560 }
public var NSValidationMissingMandatoryPropertyError: Int { 1570 }
public var NSValidationRelationshipLacksMinimumCountError: Int { 1580 }
public var NSValidationRelationshipExceedsMaximumCountError: Int { 1590 }
public var NSValidationRelationshipDeniedDeleteError: Int { 1600 }
public var NSValidationNumberTooLargeError: Int { 1610 }
public var NSValidationNumberTooSmallError: Int { 1620 }
public var NSValidationDateTooLateError: Int { 1630 }
public var NSValidationDateTooSoonError: Int { 1640 }
public var NSValidationInvalidDateError: Int { 1650 }
public var NSValidationStringTooLongError: Int { 1660 }
public var NSValidationStringTooShortError: Int { 1670 }
public var NSValidationStringPatternMatchingError: Int { 1680 }
public var NSValidationInvalidURIError: Int { 1690 }
public var NSManagedObjectContextLockingError: Int { 132000 }
public var NSPersistentStoreCoordinatorLockingError: Int { 132010 }
public var NSManagedObjectReferentialIntegrityError: Int { 133000 }
public var NSManagedObjectExternalRelationshipError: Int { 133010 }
public var NSManagedObjectMergeError: Int { 133020 }
public var NSManagedObjectConstraintMergeError: Int { 133021 }
public var NSPersistentStoreInvalidTypeError: Int { 134000 }
public var NSPersistentStoreTypeMismatchError: Int { 134010 }
public var NSPersistentStoreIncompatibleSchemaError: Int { 134020 }
public var NSPersistentStoreSaveError: Int { 134030 }
public var NSPersistentStoreIncompleteSaveError: Int { 134040 }
public var NSPersistentStoreSaveConflictsError: Int { 134050 }
public var NSCoreDataError: Int { 134060 }
public var NSPersistentStoreOperationError: Int { 134070 }
public var NSPersistentStoreOpenError: Int { 134080 }
public var NSPersistentStoreTimeoutError: Int { 134090 }
public var NSPersistentStoreUnsupportedRequestTypeError: Int { 134091 }
public var NSPersistentStoreIncompatibleVersionHashError: Int { 134100 }
public var NSMigrationError: Int { 134110 }
public var NSMigrationConstraintViolationError: Int { 134111 }
public var NSMigrationCancelledError: Int { 134120 }
public var NSMigrationMissingSourceModelError: Int { 134130 }
public var NSMigrationMissingMappingModelError: Int { 134140 }
public var NSMigrationManagerSourceStoreError: Int { 134150 }
public var NSMigrationManagerDestinationStoreError: Int { 134160 }
public var NSEntityMigrationPolicyError: Int { 134170 }
public var NSSQLiteError: Int { 134180 }
public var NSInferredMappingModelError: Int { 134190 }
public var NSExternalRecordImportError: Int { 134200 }
public var NSPersistentHistoryTokenExpiredError: Int { 134301 }
public var NSManagedObjectModelReferenceNotFoundError: Int { 134504 }
public var NSStagedMigrationFrameworkVersionMismatchError: Int { 134505 }
public var NSStagedMigrationBackwardMigrationError: Int { 134506 }

extension CocoaError.Code {
    public static var managedObjectValidation: CocoaError.Code { .init(rawValue: 1550) }
    public static var validationMultipleErrors: CocoaError.Code { .init(rawValue: 1560) }
    public static var validationMissingMandatoryProperty: CocoaError.Code { .init(rawValue: 1570) }
    public static var validationRelationshipLacksMinimumCount: CocoaError.Code { .init(rawValue: 1580) }
    public static var validationRelationshipExceedsMaximumCount: CocoaError.Code { .init(rawValue: 1590) }
    public static var validationRelationshipDeniedDelete: CocoaError.Code { .init(rawValue: 1600) }
    public static var validationNumberTooLarge: CocoaError.Code { .init(rawValue: 1610) }
    public static var validationNumberTooSmall: CocoaError.Code { .init(rawValue: 1620) }
    public static var validationDateTooLate: CocoaError.Code { .init(rawValue: 1630) }
    public static var validationDateTooSoon: CocoaError.Code { .init(rawValue: 1640) }
    public static var validationInvalidDate: CocoaError.Code { .init(rawValue: 1650) }
    public static var validationStringTooLong: CocoaError.Code { .init(rawValue: 1660) }
    public static var validationStringTooShort: CocoaError.Code { .init(rawValue: 1670) }
    public static var validationStringPatternMatching: CocoaError.Code { .init(rawValue: 1680) }
    public static var managedObjectContextLocking: CocoaError.Code { .init(rawValue: 132000) }
    public static var persistentStoreCoordinatorLocking: CocoaError.Code { .init(rawValue: 132010) }
    public static var managedObjectReferentialIntegrity: CocoaError.Code { .init(rawValue: 133000) }
    public static var managedObjectExternalRelationship: CocoaError.Code { .init(rawValue: 133010) }
    public static var managedObjectMerge: CocoaError.Code { .init(rawValue: 133020) }
    public static var managedObjectConstraintMerge: CocoaError.Code { .init(rawValue: 133021) }
    public static var persistentStoreInvalidType: CocoaError.Code { .init(rawValue: 134000) }
    public static var persistentStoreTypeMismatch: CocoaError.Code { .init(rawValue: 134010) }
    public static var persistentStoreIncompatibleSchema: CocoaError.Code { .init(rawValue: 134020) }
    public static var persistentStoreSave: CocoaError.Code { .init(rawValue: 134030) }
    public static var persistentStoreIncompleteSave: CocoaError.Code { .init(rawValue: 134040) }
    public static var persistentStoreSaveConflicts: CocoaError.Code { .init(rawValue: 134050) }
    public static var coreData: CocoaError.Code { .init(rawValue: 134060) }
    public static var persistentStoreOperation: CocoaError.Code { .init(rawValue: 134070) }
    public static var persistentStoreOpen: CocoaError.Code { .init(rawValue: 134080) }
    public static var persistentStoreTimeout: CocoaError.Code { .init(rawValue: 134090) }
    public static var persistentStoreUnsupportedRequestType: CocoaError.Code { .init(rawValue: 134091) }
    public static var persistentStoreIncompatibleVersionHash: CocoaError.Code { .init(rawValue: 134100) }
    public static var migration: CocoaError.Code { .init(rawValue: 134110) }
    public static var migrationCancelled: CocoaError.Code { .init(rawValue: 134120) }
    public static var migrationMissingSourceModel: CocoaError.Code { .init(rawValue: 134130) }
    public static var migrationMissingMappingModel: CocoaError.Code { .init(rawValue: 134140) }
    public static var migrationManagerSourceStore: CocoaError.Code { .init(rawValue: 134150) }
    public static var migrationManagerDestinationStore: CocoaError.Code { .init(rawValue: 134160) }
    public static var entityMigrationPolicy: CocoaError.Code { .init(rawValue: 134170) }
    public static var sqlite: CocoaError.Code { .init(rawValue: 134180) }
    public static var inferredMappingModel: CocoaError.Code { .init(rawValue: 134190) }
    public static var externalRecordImport: CocoaError.Code { .init(rawValue: 134200) }

    @available(*, deprecated, renamed: "managedObjectValidation")
    public static var managedObjectValidationError: CocoaError.Code { .managedObjectValidation }
    @available(*, deprecated, renamed: "managedObjectConstraintMerge")
    public static var managedObjectConstraintMergeError: CocoaError.Code { .managedObjectConstraintMerge }
    @available(*, deprecated, renamed: "validationMultipleErrors")
    public static var validationMultipleErrorsError: CocoaError.Code { .validationMultipleErrors }
    @available(*, deprecated, renamed: "validationMissingMandatoryProperty")
    public static var validationMissingMandatoryPropertyError: CocoaError.Code { .validationMissingMandatoryProperty }
    @available(*, deprecated, renamed: "validationRelationshipLacksMinimumCount")
    public static var validationRelationshipLacksMinimumCountError: CocoaError.Code { .validationRelationshipLacksMinimumCount }
    @available(*, deprecated, renamed: "validationRelationshipExceedsMaximumCount")
    public static var validationRelationshipExceedsMaximumCountError: CocoaError.Code { .validationRelationshipExceedsMaximumCount }
    @available(*, deprecated, renamed: "validationRelationshipDeniedDelete")
    public static var validationRelationshipDeniedDeleteError: CocoaError.Code { .validationRelationshipDeniedDelete }
    @available(*, deprecated, renamed: "validationNumberTooLarge")
    public static var validationNumberTooLargeError: CocoaError.Code { .validationNumberTooLarge }
    @available(*, deprecated, renamed: "validationNumberTooSmall")
    public static var validationNumberTooSmallError: CocoaError.Code { .validationNumberTooSmall }
    @available(*, deprecated, renamed: "validationDateTooLate")
    public static var validationDateTooLateError: CocoaError.Code { .validationDateTooLate }
    @available(*, deprecated, renamed: "validationDateTooSoon")
    public static var validationDateTooSoonError: CocoaError.Code { .validationDateTooSoon }
    @available(*, deprecated, renamed: "validationInvalidDate")
    public static var validationInvalidDateError: CocoaError.Code { .validationInvalidDate }
    @available(*, deprecated, renamed: "validationStringTooLong")
    public static var validationStringTooLongError: CocoaError.Code { .validationStringTooLong }
    @available(*, deprecated, renamed: "validationStringTooShort")
    public static var validationStringTooShortError: CocoaError.Code { .validationStringTooShort }
    @available(*, deprecated, renamed: "validationStringPatternMatching")
    public static var validationStringPatternMatchingError: CocoaError.Code { .validationStringPatternMatching }
    @available(*, deprecated, renamed: "managedObjectContextLocking")
    public static var managedObjectContextLockingError: CocoaError.Code { .managedObjectContextLocking }
    @available(*, deprecated, renamed: "persistentStoreCoordinatorLocking")
    public static var persistentStoreCoordinatorLockingError: CocoaError.Code { .persistentStoreCoordinatorLocking }
    @available(*, deprecated, renamed: "managedObjectReferentialIntegrity")
    public static var managedObjectReferentialIntegrityError: CocoaError.Code { .managedObjectReferentialIntegrity }
    @available(*, deprecated, renamed: "managedObjectExternalRelationship")
    public static var managedObjectExternalRelationshipError: CocoaError.Code { .managedObjectExternalRelationship }
    @available(*, deprecated, renamed: "managedObjectMerge")
    public static var managedObjectMergeError: CocoaError.Code { .managedObjectMerge }
    @available(*, deprecated, renamed: "persistentStoreInvalidType")
    public static var persistentStoreInvalidTypeError: CocoaError.Code { .persistentStoreInvalidType }
    @available(*, deprecated, renamed: "persistentStoreTypeMismatch")
    public static var persistentStoreTypeMismatchError: CocoaError.Code { .persistentStoreTypeMismatch }
    @available(*, deprecated, renamed: "persistentStoreIncompatibleSchema")
    public static var persistentStoreIncompatibleSchemaError: CocoaError.Code { .persistentStoreIncompatibleSchema }
    @available(*, deprecated, renamed: "persistentStoreSave")
    public static var persistentStoreSaveError: CocoaError.Code { .persistentStoreSave }
    @available(*, deprecated, renamed: "persistentStoreIncompleteSave")
    public static var persistentStoreIncompleteSaveError: CocoaError.Code { .persistentStoreIncompleteSave }
    @available(*, deprecated, renamed: "persistentStoreSaveConflicts")
    public static var persistentStoreSaveConflictsError: CocoaError.Code { .persistentStoreSaveConflicts }
    @available(*, deprecated, renamed: "coreData")
    public static var coreDataError: CocoaError.Code { .coreData }
    @available(*, deprecated, renamed: "persistentStoreOperation")
    public static var persistentStoreOperationError: CocoaError.Code { .persistentStoreOperation }
    @available(*, deprecated, renamed: "persistentStoreOpen")
    public static var persistentStoreOpenError: CocoaError.Code { .persistentStoreOpen }
    @available(*, deprecated, renamed: "persistentStoreTimeout")
    public static var persistentStoreTimeoutError: CocoaError.Code { .persistentStoreTimeout }
    @available(*, deprecated, renamed: "persistentStoreUnsupportedRequestType")
    public static var persistentStoreUnsupportedRequestTypeError: CocoaError.Code { .persistentStoreUnsupportedRequestType }
    @available(*, deprecated, renamed: "persistentStoreIncompatibleVersionHash")
    public static var persistentStoreIncompatibleVersionHashError: CocoaError.Code { .persistentStoreIncompatibleVersionHash }
    @available(*, deprecated, renamed: "migration")
    public static var migrationError: CocoaError.Code { .migration }
    @available(*, deprecated, renamed: "migrationCancelled")
    public static var migrationCancelledError: CocoaError.Code { .migrationCancelled }
    @available(*, deprecated, renamed: "migrationMissingSourceModel")
    public static var migrationMissingSourceModelError: CocoaError.Code { .migrationMissingSourceModel }
    @available(*, deprecated, renamed: "migrationMissingMappingModel")
    public static var migrationMissingMappingModelError: CocoaError.Code { .migrationMissingMappingModel }
    @available(*, deprecated, renamed: "migrationManagerSourceStore")
    public static var migrationManagerSourceStoreError: CocoaError.Code { .migrationManagerSourceStore }
    @available(*, deprecated, renamed: "migrationManagerDestinationStore")
    public static var migrationManagerDestinationStoreError: CocoaError.Code { .migrationManagerDestinationStore }
    @available(*, deprecated, renamed: "entityMigrationPolicy")
    public static var entityMigrationPolicyError: CocoaError.Code { .entityMigrationPolicy }
    @available(*, deprecated, renamed: "sqlite")
    public static var sqliteError: CocoaError.Code { .sqlite }
    @available(*, deprecated, renamed: "inferredMappingModel")
    public static var inferredMappingModelError: CocoaError.Code { .inferredMappingModel }
    @available(*, deprecated, renamed: "externalRecordImport")
    public static var externalRecordImportError: CocoaError.Code { .externalRecordImport }
}

extension CocoaError {
    public static var coreData: CocoaError.Code { CocoaError.Code.coreData }
    public static var entityMigrationPolicy: CocoaError.Code { CocoaError.Code.entityMigrationPolicy }
    public static var externalRecordImport: CocoaError.Code { CocoaError.Code.externalRecordImport }
    public static var inferredMappingModel: CocoaError.Code { CocoaError.Code.inferredMappingModel }
    public static var managedObjectConstraintMerge: CocoaError.Code { CocoaError.Code.managedObjectConstraintMerge }
    public static var managedObjectContextLocking: CocoaError.Code { CocoaError.Code.managedObjectContextLocking }
    public static var managedObjectExternalRelationship: CocoaError.Code { CocoaError.Code.managedObjectExternalRelationship }
    public static var managedObjectMerge: CocoaError.Code { CocoaError.Code.managedObjectMerge }
    public static var managedObjectReferentialIntegrity: CocoaError.Code { CocoaError.Code.managedObjectReferentialIntegrity }
    public static var managedObjectValidation: CocoaError.Code { CocoaError.Code.managedObjectValidation }
    public static var migration: CocoaError.Code { CocoaError.Code.migration }
    public static var migrationCancelled: CocoaError.Code { CocoaError.Code.migrationCancelled }
    public static var migrationManagerDestinationStore: CocoaError.Code { CocoaError.Code.migrationManagerDestinationStore }
    public static var migrationManagerSourceStore: CocoaError.Code { CocoaError.Code.migrationManagerSourceStore }
    public static var migrationMissingMappingModel: CocoaError.Code { CocoaError.Code.migrationMissingMappingModel }
    public static var migrationMissingSourceModel: CocoaError.Code { CocoaError.Code.migrationMissingSourceModel }
    public static var persistentStoreCoordinatorLocking: CocoaError.Code { CocoaError.Code.persistentStoreCoordinatorLocking }
    public static var persistentStoreIncompatibleSchema: CocoaError.Code { CocoaError.Code.persistentStoreIncompatibleSchema }
    public static var persistentStoreIncompatibleVersionHash: CocoaError.Code { CocoaError.Code.persistentStoreIncompatibleVersionHash }
    public static var persistentStoreIncompleteSave: CocoaError.Code { CocoaError.Code.persistentStoreIncompleteSave }
    public static var persistentStoreInvalidType: CocoaError.Code { CocoaError.Code.persistentStoreInvalidType }
    public static var persistentStoreOpen: CocoaError.Code { CocoaError.Code.persistentStoreOpen }
    public static var persistentStoreOperation: CocoaError.Code { CocoaError.Code.persistentStoreOperation }
    public static var persistentStoreSave: CocoaError.Code { CocoaError.Code.persistentStoreSave }
    public static var persistentStoreSaveConflicts: CocoaError.Code { CocoaError.Code.persistentStoreSaveConflicts }
    public static var persistentStoreTimeout: CocoaError.Code { CocoaError.Code.persistentStoreTimeout }
    public static var persistentStoreTypeMismatch: CocoaError.Code { CocoaError.Code.persistentStoreTypeMismatch }
    public static var persistentStoreUnsupportedRequestType: CocoaError.Code { CocoaError.Code.persistentStoreUnsupportedRequestType }
    public static var sqlite: CocoaError.Code { CocoaError.Code.sqlite }
    public static var validationDateTooLate: CocoaError.Code { CocoaError.Code.validationDateTooLate }
    public static var validationDateTooSoon: CocoaError.Code { CocoaError.Code.validationDateTooSoon }
    public static var validationInvalidDate: CocoaError.Code { CocoaError.Code.validationInvalidDate }
    public static var validationMissingMandatoryProperty: CocoaError.Code { CocoaError.Code.validationMissingMandatoryProperty }
    public static var validationMultipleErrors: CocoaError.Code { CocoaError.Code.validationMultipleErrors }
    public static var validationNumberTooLarge: CocoaError.Code { CocoaError.Code.validationNumberTooLarge }
    public static var validationNumberTooSmall: CocoaError.Code { CocoaError.Code.validationNumberTooSmall }
    public static var validationRelationshipDeniedDelete: CocoaError.Code { CocoaError.Code.validationRelationshipDeniedDelete }
    public static var validationRelationshipExceedsMaximumCount: CocoaError.Code { CocoaError.Code.validationRelationshipExceedsMaximumCount }
    public static var validationRelationshipLacksMinimumCount: CocoaError.Code { CocoaError.Code.validationRelationshipLacksMinimumCount }
    public static var validationStringPatternMatching: CocoaError.Code { CocoaError.Code.validationStringPatternMatching }
    public static var validationStringTooLong: CocoaError.Code { CocoaError.Code.validationStringTooLong }
    public static var validationStringTooShort: CocoaError.Code { CocoaError.Code.validationStringTooShort }
    @available(*, deprecated)
    public static var coreDataError: CocoaError.Code { CocoaError.Code.coreDataError }
    @available(*, deprecated)
    public static var entityMigrationPolicyError: CocoaError.Code { CocoaError.Code.entityMigrationPolicyError }
    @available(*, deprecated)
    public static var externalRecordImportError: CocoaError.Code { CocoaError.Code.externalRecordImportError }
    @available(*, deprecated)
    public static var inferredMappingModelError: CocoaError.Code { CocoaError.Code.inferredMappingModelError }
    @available(*, deprecated)
    public static var managedObjectConstraintMergeError: CocoaError.Code { CocoaError.Code.managedObjectConstraintMergeError }
    @available(*, deprecated)
    public static var managedObjectContextLockingError: CocoaError.Code { CocoaError.Code.managedObjectContextLockingError }
    @available(*, deprecated)
    public static var managedObjectExternalRelationshipError: CocoaError.Code { CocoaError.Code.managedObjectExternalRelationshipError }
    @available(*, deprecated)
    public static var managedObjectMergeError: CocoaError.Code { CocoaError.Code.managedObjectMergeError }
    @available(*, deprecated)
    public static var managedObjectReferentialIntegrityError: CocoaError.Code { CocoaError.Code.managedObjectReferentialIntegrityError }
    @available(*, deprecated)
    public static var managedObjectValidationError: CocoaError.Code { CocoaError.Code.managedObjectValidationError }
    @available(*, deprecated)
    public static var migrationCancelledError: CocoaError.Code { CocoaError.Code.migrationCancelledError }
    @available(*, deprecated)
    public static var migrationError: CocoaError.Code { CocoaError.Code.migrationError }
    @available(*, deprecated)
    public static var migrationManagerDestinationStoreError: CocoaError.Code { CocoaError.Code.migrationManagerDestinationStoreError }
    @available(*, deprecated)
    public static var migrationManagerSourceStoreError: CocoaError.Code { CocoaError.Code.migrationManagerSourceStoreError }
    @available(*, deprecated)
    public static var migrationMissingMappingModelError: CocoaError.Code { CocoaError.Code.migrationMissingMappingModelError }
    @available(*, deprecated)
    public static var migrationMissingSourceModelError: CocoaError.Code { CocoaError.Code.migrationMissingSourceModelError }
    @available(*, deprecated)
    public static var persistentStoreCoordinatorLockingError: CocoaError.Code { CocoaError.Code.persistentStoreCoordinatorLockingError }
    @available(*, deprecated)
    public static var persistentStoreIncompatibleSchemaError: CocoaError.Code { CocoaError.Code.persistentStoreIncompatibleSchemaError }
    @available(*, deprecated)
    public static var persistentStoreIncompatibleVersionHashError: CocoaError.Code { CocoaError.Code.persistentStoreIncompatibleVersionHashError }
    @available(*, deprecated)
    public static var persistentStoreIncompleteSaveError: CocoaError.Code { CocoaError.Code.persistentStoreIncompleteSaveError }
    @available(*, deprecated)
    public static var persistentStoreInvalidTypeError: CocoaError.Code { CocoaError.Code.persistentStoreInvalidTypeError }
    @available(*, deprecated)
    public static var persistentStoreOpenError: CocoaError.Code { CocoaError.Code.persistentStoreOpenError }
    @available(*, deprecated)
    public static var persistentStoreOperationError: CocoaError.Code { CocoaError.Code.persistentStoreOperationError }
    @available(*, deprecated)
    public static var persistentStoreSaveConflictsError: CocoaError.Code { CocoaError.Code.persistentStoreSaveConflictsError }
    @available(*, deprecated)
    public static var persistentStoreSaveError: CocoaError.Code { CocoaError.Code.persistentStoreSaveError }
    @available(*, deprecated)
    public static var persistentStoreTimeoutError: CocoaError.Code { CocoaError.Code.persistentStoreTimeoutError }
    @available(*, deprecated)
    public static var persistentStoreTypeMismatchError: CocoaError.Code { CocoaError.Code.persistentStoreTypeMismatchError }
    @available(*, deprecated)
    public static var persistentStoreUnsupportedRequestTypeError: CocoaError.Code { CocoaError.Code.persistentStoreUnsupportedRequestTypeError }
    @available(*, deprecated)
    public static var sqliteError: CocoaError.Code { CocoaError.Code.sqliteError }
    @available(*, deprecated)
    public static var validationDateTooLateError: CocoaError.Code { CocoaError.Code.validationDateTooLateError }
    @available(*, deprecated)
    public static var validationDateTooSoonError: CocoaError.Code { CocoaError.Code.validationDateTooSoonError }
    @available(*, deprecated)
    public static var validationInvalidDateError: CocoaError.Code { CocoaError.Code.validationInvalidDateError }
    @available(*, deprecated)
    public static var validationMissingMandatoryPropertyError: CocoaError.Code { CocoaError.Code.validationMissingMandatoryPropertyError }
    @available(*, deprecated)
    public static var validationMultipleErrorsError: CocoaError.Code { CocoaError.Code.validationMultipleErrorsError }
    @available(*, deprecated)
    public static var validationNumberTooLargeError: CocoaError.Code { CocoaError.Code.validationNumberTooLargeError }
    @available(*, deprecated)
    public static var validationNumberTooSmallError: CocoaError.Code { CocoaError.Code.validationNumberTooSmallError }
    @available(*, deprecated)
    public static var validationRelationshipDeniedDeleteError: CocoaError.Code { CocoaError.Code.validationRelationshipDeniedDeleteError }
    @available(*, deprecated)
    public static var validationRelationshipExceedsMaximumCountError: CocoaError.Code { CocoaError.Code.validationRelationshipExceedsMaximumCountError }
    @available(*, deprecated)
    public static var validationRelationshipLacksMinimumCountError: CocoaError.Code { CocoaError.Code.validationRelationshipLacksMinimumCountError }
    @available(*, deprecated)
    public static var validationStringPatternMatchingError: CocoaError.Code { CocoaError.Code.validationStringPatternMatchingError }
    @available(*, deprecated)
    public static var validationStringTooLongError: CocoaError.Code { CocoaError.Code.validationStringTooLongError }
    @available(*, deprecated)
    public static var validationStringTooShortError: CocoaError.Code { CocoaError.Code.validationStringTooShortError }

    /// The objects a save error is about.
    public var affectedObjects: [AnyObject]? { userInfo[NSAffectedObjectsErrorKey] as? [AnyObject] }
    /// The stores a save error is about.
    public var affectedStores: [AnyObject]? { userInfo[NSAffectedStoresErrorKey] as? [AnyObject] }
    /// The conflicts a save with the error merge policy found.
    public var persistentStoreSaveConflicts: [NSMergeConflict]? { userInfo[NSPersistentStoreSaveConflictsErrorKey] as? [NSMergeConflict] }
    /// The key that failed validation.
    public var validationKey: String? { userInfo[NSValidationKeyErrorKey] as? String }
    /// The object that failed validation.
    public var validationObject: Any? { userInfo[NSValidationObjectErrorKey] }
    /// The predicate that failed.
    public var validationPredicate: NSPredicate? { userInfo[NSValidationPredicateErrorKey] as? NSPredicate }
    /// The value that failed validation.
    public var validationValue: Any? { userInfo[NSValidationValueErrorKey] }
}

// MARK: Migration

/// Keys for the variables a mapping model's expressions see.
public let NSMigrationManagerKey: String = "manager"
public let NSMigrationSourceObjectKey: String = "source"
public let NSMigrationDestinationObjectKey: String = "destination"
public let NSMigrationEntityMappingKey: String = "entityMapping"
public let NSMigrationPropertyMappingKey: String = "propertyMapping"
public let NSMigrationEntityPolicyKey: String = "entityPolicy"

/// The store option that names a store's Core Spotlight delegate.
public let NSCoreDataCoreSpotlightExporter: String = "NSCoreDataCoreSpotlightExporter"

// MARK: Versions

/// The version of Core Data the app runs with: that of the iOS SDK this module follows.
public nonisolated(unsafe) var NSCoreDataVersionNumber: Double = 1526.0

public var NSCoreDataVersionNumber10_4: Double { 46.0 }
public var NSCoreDataVersionNumber10_4_3: Double { 77.0 }
public var NSCoreDataVersionNumber10_5: Double { 185.0 }
public var NSCoreDataVersionNumber10_5_3: Double { 186.0 }
public var NSCoreDataVersionNumber10_6: Double { 246.0 }
public var NSCoreDataVersionNumber10_6_2: Double { 250.0 }
public var NSCoreDataVersionNumber10_6_3: Double { 251.0 }
public var NSCoreDataVersionNumber10_7: Double { 358.4 }
public var NSCoreDataVersionNumber10_7_2: Double { 358.12 }
public var NSCoreDataVersionNumber10_7_3: Double { 358.13 }
public var NSCoreDataVersionNumber10_7_4: Double { 358.14 }
public var NSCoreDataVersionNumber10_8: Double { 407.5 }
public var NSCoreDataVersionNumber10_8_2: Double { 407.7 }
public var NSCoreDataVersionNumber10_9: Double { 481.0 }
public var NSCoreDataVersionNumber10_9_2: Double { 481.1 }
public var NSCoreDataVersionNumber10_9_3: Double { 481.3 }
public var NSCoreDataVersionNumber10_10: Double { 526.0 }
public var NSCoreDataVersionNumber10_10_2: Double { 526.1 }
public var NSCoreDataVersionNumber10_10_3: Double { 526.2 }
public var NSCoreDataVersionNumber10_11: Double { 640.0 }
public var NSCoreDataVersionNumber10_11_3: Double { 641.3 }
public var NSCoreDataVersionNumber_iPhoneOS_3_0: Double { 241.0 }
public var NSCoreDataVersionNumber_iPhoneOS_3_1: Double { 248.0 }
public var NSCoreDataVersionNumber_iPhoneOS_3_2: Double { 310.2 }
public var NSCoreDataVersionNumber_iPhoneOS_4_0: Double { 320.5 }
public var NSCoreDataVersionNumber_iPhoneOS_4_1: Double { 320.11 }
public var NSCoreDataVersionNumber_iPhoneOS_4_2: Double { 320.15 }
public var NSCoreDataVersionNumber_iPhoneOS_4_3: Double { 320.17 }
public var NSCoreDataVersionNumber_iPhoneOS_5_0: Double { 386.1 }
public var NSCoreDataVersionNumber_iPhoneOS_5_1: Double { 386.5 }
public var NSCoreDataVersionNumber_iPhoneOS_6_0: Double { 419.0 }
public var NSCoreDataVersionNumber_iPhoneOS_6_1: Double { 419.1 }
public var NSCoreDataVersionNumber_iPhoneOS_7_0: Double { 479.1 }
public var NSCoreDataVersionNumber_iPhoneOS_7_1: Double { 479.3 }
public var NSCoreDataVersionNumber_iPhoneOS_8_0: Double { 519.0 }
public var NSCoreDataVersionNumber_iPhoneOS_8_3: Double { 519.15 }
public var NSCoreDataVersionNumber_iPhoneOS_9_0: Double { 640.0 }
public var NSCoreDataVersionNumber_iPhoneOS_9_2: Double { 641.4 }
public var NSCoreDataVersionNumber_iPhoneOS_9_3: Double { 641.6 }

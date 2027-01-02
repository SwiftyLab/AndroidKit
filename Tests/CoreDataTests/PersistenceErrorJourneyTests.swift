import CoreData
import Foundation
import Testing

@Suite struct PersistenceErrorJourneyTests {
    /// Legacy save handlers and Swift callers should classify the same bridged NSError identically.
    @available(*, deprecated)
    @Test func errorAliasesRoundTripThroughNSError() throws {
        typealias Code = CocoaError.Code
        let aliases: [(Int, Code, Code, Code, Code)] = [
            (NSManagedObjectValidationError, .managedObjectValidation, .managedObjectValidationError,
             CocoaError.managedObjectValidation, CocoaError.managedObjectValidationError),
            (NSValidationMultipleErrorsError, .validationMultipleErrors, .validationMultipleErrorsError,
             CocoaError.validationMultipleErrors, CocoaError.validationMultipleErrorsError),
            (NSValidationMissingMandatoryPropertyError, .validationMissingMandatoryProperty, .validationMissingMandatoryPropertyError,
             CocoaError.validationMissingMandatoryProperty, CocoaError.validationMissingMandatoryPropertyError),
            (NSValidationRelationshipLacksMinimumCountError, .validationRelationshipLacksMinimumCount, .validationRelationshipLacksMinimumCountError,
             CocoaError.validationRelationshipLacksMinimumCount, CocoaError.validationRelationshipLacksMinimumCountError),
            (NSValidationRelationshipExceedsMaximumCountError, .validationRelationshipExceedsMaximumCount, .validationRelationshipExceedsMaximumCountError,
             CocoaError.validationRelationshipExceedsMaximumCount, CocoaError.validationRelationshipExceedsMaximumCountError),
            (NSValidationRelationshipDeniedDeleteError, .validationRelationshipDeniedDelete, .validationRelationshipDeniedDeleteError,
             CocoaError.validationRelationshipDeniedDelete, CocoaError.validationRelationshipDeniedDeleteError),
            (NSValidationNumberTooLargeError, .validationNumberTooLarge, .validationNumberTooLargeError,
             CocoaError.validationNumberTooLarge, CocoaError.validationNumberTooLargeError),
            (NSValidationNumberTooSmallError, .validationNumberTooSmall, .validationNumberTooSmallError,
             CocoaError.validationNumberTooSmall, CocoaError.validationNumberTooSmallError),
            (NSValidationDateTooLateError, .validationDateTooLate, .validationDateTooLateError,
             CocoaError.validationDateTooLate, CocoaError.validationDateTooLateError),
            (NSValidationDateTooSoonError, .validationDateTooSoon, .validationDateTooSoonError,
             CocoaError.validationDateTooSoon, CocoaError.validationDateTooSoonError),
            (NSValidationInvalidDateError, .validationInvalidDate, .validationInvalidDateError,
             CocoaError.validationInvalidDate, CocoaError.validationInvalidDateError),
            (NSValidationStringTooLongError, .validationStringTooLong, .validationStringTooLongError,
             CocoaError.validationStringTooLong, CocoaError.validationStringTooLongError),
            (NSValidationStringTooShortError, .validationStringTooShort, .validationStringTooShortError,
             CocoaError.validationStringTooShort, CocoaError.validationStringTooShortError),
            (NSValidationStringPatternMatchingError, .validationStringPatternMatching, .validationStringPatternMatchingError,
             CocoaError.validationStringPatternMatching, CocoaError.validationStringPatternMatchingError),
            (NSManagedObjectContextLockingError, .managedObjectContextLocking, .managedObjectContextLockingError,
             CocoaError.managedObjectContextLocking, CocoaError.managedObjectContextLockingError),
            (NSPersistentStoreCoordinatorLockingError, .persistentStoreCoordinatorLocking, .persistentStoreCoordinatorLockingError,
             CocoaError.persistentStoreCoordinatorLocking, CocoaError.persistentStoreCoordinatorLockingError),
            (NSManagedObjectReferentialIntegrityError, .managedObjectReferentialIntegrity, .managedObjectReferentialIntegrityError,
             CocoaError.managedObjectReferentialIntegrity, CocoaError.managedObjectReferentialIntegrityError),
            (NSManagedObjectExternalRelationshipError, .managedObjectExternalRelationship, .managedObjectExternalRelationshipError,
             CocoaError.managedObjectExternalRelationship, CocoaError.managedObjectExternalRelationshipError),
            (NSManagedObjectMergeError, .managedObjectMerge, .managedObjectMergeError,
             CocoaError.managedObjectMerge, CocoaError.managedObjectMergeError),
            (NSManagedObjectConstraintMergeError, .managedObjectConstraintMerge, .managedObjectConstraintMergeError,
             CocoaError.managedObjectConstraintMerge, CocoaError.managedObjectConstraintMergeError),
            (NSPersistentStoreInvalidTypeError, .persistentStoreInvalidType, .persistentStoreInvalidTypeError,
             CocoaError.persistentStoreInvalidType, CocoaError.persistentStoreInvalidTypeError),
            (NSPersistentStoreTypeMismatchError, .persistentStoreTypeMismatch, .persistentStoreTypeMismatchError,
             CocoaError.persistentStoreTypeMismatch, CocoaError.persistentStoreTypeMismatchError),
            (NSPersistentStoreIncompatibleSchemaError, .persistentStoreIncompatibleSchema, .persistentStoreIncompatibleSchemaError,
             CocoaError.persistentStoreIncompatibleSchema, CocoaError.persistentStoreIncompatibleSchemaError),
            (NSPersistentStoreSaveError, .persistentStoreSave, .persistentStoreSaveError,
             CocoaError.persistentStoreSave, CocoaError.persistentStoreSaveError),
            (NSPersistentStoreIncompleteSaveError, .persistentStoreIncompleteSave, .persistentStoreIncompleteSaveError,
             CocoaError.persistentStoreIncompleteSave, CocoaError.persistentStoreIncompleteSaveError),
            (NSPersistentStoreSaveConflictsError, .persistentStoreSaveConflicts, .persistentStoreSaveConflictsError,
             CocoaError.persistentStoreSaveConflicts, CocoaError.persistentStoreSaveConflictsError),
            (NSCoreDataError, .coreData, .coreDataError,
             CocoaError.coreData, CocoaError.coreDataError),
            (NSPersistentStoreOperationError, .persistentStoreOperation, .persistentStoreOperationError,
             CocoaError.persistentStoreOperation, CocoaError.persistentStoreOperationError),
            (NSPersistentStoreOpenError, .persistentStoreOpen, .persistentStoreOpenError,
             CocoaError.persistentStoreOpen, CocoaError.persistentStoreOpenError),
            (NSPersistentStoreTimeoutError, .persistentStoreTimeout, .persistentStoreTimeoutError,
             CocoaError.persistentStoreTimeout, CocoaError.persistentStoreTimeoutError),
            (NSPersistentStoreUnsupportedRequestTypeError, .persistentStoreUnsupportedRequestType, .persistentStoreUnsupportedRequestTypeError,
             CocoaError.persistentStoreUnsupportedRequestType, CocoaError.persistentStoreUnsupportedRequestTypeError),
            (NSPersistentStoreIncompatibleVersionHashError, .persistentStoreIncompatibleVersionHash, .persistentStoreIncompatibleVersionHashError,
             CocoaError.persistentStoreIncompatibleVersionHash, CocoaError.persistentStoreIncompatibleVersionHashError),
            (NSMigrationError, .migration, .migrationError,
             CocoaError.migration, CocoaError.migrationError),
            (NSMigrationCancelledError, .migrationCancelled, .migrationCancelledError,
             CocoaError.migrationCancelled, CocoaError.migrationCancelledError),
            (NSMigrationMissingSourceModelError, .migrationMissingSourceModel, .migrationMissingSourceModelError,
             CocoaError.migrationMissingSourceModel, CocoaError.migrationMissingSourceModelError),
            (NSMigrationMissingMappingModelError, .migrationMissingMappingModel, .migrationMissingMappingModelError,
             CocoaError.migrationMissingMappingModel, CocoaError.migrationMissingMappingModelError),
            (NSMigrationManagerSourceStoreError, .migrationManagerSourceStore, .migrationManagerSourceStoreError,
             CocoaError.migrationManagerSourceStore, CocoaError.migrationManagerSourceStoreError),
            (NSMigrationManagerDestinationStoreError, .migrationManagerDestinationStore, .migrationManagerDestinationStoreError,
             CocoaError.migrationManagerDestinationStore, CocoaError.migrationManagerDestinationStoreError),
            (NSEntityMigrationPolicyError, .entityMigrationPolicy, .entityMigrationPolicyError,
             CocoaError.entityMigrationPolicy, CocoaError.entityMigrationPolicyError),
            (NSSQLiteError, .sqlite, .sqliteError,
             CocoaError.sqlite, CocoaError.sqliteError),
            (NSInferredMappingModelError, .inferredMappingModel, .inferredMappingModelError,
             CocoaError.inferredMappingModel, CocoaError.inferredMappingModelError),
            (NSExternalRecordImportError, .externalRecordImport, .externalRecordImportError,
             CocoaError.externalRecordImport, CocoaError.externalRecordImportError),

        ]
        for (raw, code, legacy, typed, legacyTyped) in aliases {
            let error = CocoaError(code, userInfo: [NSValidationKeyErrorKey: "isbn"])
            let bridged = error as NSError
            #expect(bridged.domain == NSCocoaErrorDomain && bridged.code == raw)
            let decoded = try #require(bridged as? CocoaError)
            #expect(decoded.code == typed && decoded.code == legacy && decoded.code == legacyTyped)
            #expect(decoded.validationKey == "isbn")
        }
    }

    @Test func validationAndConflictDetailsReachSaveHandlers() throws {
        let coordinator = try Fixtures.coordinator()
        let context = Fixtures.context(coordinator)
        let original = Book(context: context)
        original.title = "First"
        original.setValue("book-1", forKey: "isbn")
        try context.save()
        let draft = Book(context: context)
        draft.setValue("book-1", forKey: "isbn")
        let predicate = NSPredicate(value: false)
        let validation = CocoaError(.managedObjectValidation, userInfo: [
            NSAffectedObjectsErrorKey: [draft], NSAffectedStoresErrorKey: coordinator.persistentStores,
            NSValidationObjectErrorKey: draft, NSValidationPredicateErrorKey: predicate, NSValidationValueErrorKey: "book-1"
        ])
        #expect(validation.affectedObjects?.first === draft)
        #expect(validation.affectedStores?.first === coordinator.persistentStores.first)
        #expect(validation.validationPredicate === predicate && validation.validationObject as? Book === draft)
        #expect(validation.validationValue as? String == "book-1")

        let conflict = NSMergeConflict(source: original, newVersion: 2, oldVersion: 1,
            cachedSnapshot: ["title": "Original"], persistedSnapshot: ["title": "Revised"])
        #expect(conflict.sourceObject === original && conflict.objectSnapshot?["title"] as? String == "First")
        #expect(conflict.oldVersionNumber == 1 && conflict.newVersionNumber == 2)
        #expect(conflict.cachedSnapshot?["title"] as? String == "Original")
        #expect(conflict.persistedSnapshot?["title"] as? String == "Revised")
        let duplicate = NSConstraintConflict(constraint: ["isbn"], database: original, databaseSnapshot: ["isbn": "book-1"],
            conflicting: [draft], conflictingSnapshots: [["isbn": "book-1"]])
        #expect(duplicate.constraint == ["isbn"] && duplicate.constraintValues["isbn"] as? String == "book-1")
        #expect(duplicate.databaseObject === original && duplicate.databaseSnapshot?["isbn"] as? String == "book-1")
        #expect(duplicate.conflictingObjects.first === draft && duplicate.conflictingSnapshots.count == 1)
        let reject = try #require(NSErrorMergePolicy as? NSMergePolicy)
        do {
            try reject.resolve(optimisticLockingConflicts: [conflict])
            Issue.record("Expected an optimistic locking conflict")
        } catch let error as CocoaError {
            #expect(error.code == .managedObjectMerge && error.persistentStoreSaveConflicts?.first === conflict)
        }
        #expect(throws: CocoaError.self) { try reject.resolve(constraintConflicts: [duplicate]) }
        for policy in [NSMergeByPropertyStoreTrumpMergePolicy, NSMergeByPropertyObjectTrumpMergePolicy,
                       NSOverwriteMergePolicy, NSRollbackMergePolicy] {
            let resolver = try #require(policy as? NSMergePolicy)
            try resolver.resolve(optimisticLockingConflicts: [conflict])
            try resolver.resolve(constraintConflicts: [duplicate])
        }
    }
}

[AndroidKit](../../README.md) / [Other frameworks](README.md)

# CoreData

An object graph and persistent store written in Swift, with iOS's API: containers, models, contexts, fetches and
stores.

<details>
<summary>More about CoreData</summary>

An object graph and persistent store written in Swift, with iOS's API: `NSPersistentContainer` (which loads
`Name.xcdatamodeld` from the main bundle, or the main bundle's merged model), `NSManagedObjectModel` built in code
or read from an Xcode data model, entities with attributes, relationships (inverses kept in step, delete rules
nullify, cascade and deny), fetched properties, uniqueness constraints and fetch indexes, and
`NSManagedObjectContext` on a private or the main queue with `perform`, `performAndWait` and `async` `perform`,
insert, delete, `save` (validation, merge policies on uniqueness constraints, child contexts that save into their
parent), `rollback`, `reset`, `refresh`, `automaticallyMergesChangesFromParent`
and `mergeChanges(fromContextDidSave:)`, with iOS's notifications (`ObjectsDidChange`, `WillSave`, `DidSave`,
`DidSaveObjectIDs`). `NSFetchRequest` fetches objects, IDs, counts or dictionaries, with predicates, sort
descriptors, offset, limit and batch size, pending changes included; `NSBatchInsertRequest`,
`NSBatchUpdateRequest` and `NSBatchDeleteRequest` change the store directly; `NSFetchedResultsController` groups
results into sections and tells its delegate about inserts, deletes, moves and updates, as per-object calls or
a `CollectionDifference`. `NSPersistentStoreCoordinator` adds, removes, migrates (copies), replaces and destroys
stores. Object IDs have iOS's `x-coredata://` URIs.

Android's Foundation has no `NSPredicate(format:)` and no key-based `NSSortDescriptor`. UIKitFoundationShims adds
both ([NSPredicateFormat.swift](../../Sources/UIKitFoundationShims/NSPredicateFormat.swift)): the format is parsed
here, with comparisons, `BEGINSWITH`, `CONTAINS`, `LIKE`, `MATCHES`, `IN`, `BETWEEN`, the `[cd]` options,
`ANY`/`ALL`/`NONE`, `SUBQUERY`, key paths with `@count`, `@sum`, `@avg`, `@min` and `@max`, `%@` and `%K`
arguments and `$` variables, and values are read with `value(forKey:)`.

</details>

<details>
<summary>Limits (10 items)</summary>

- **No `@NSManaged`.** It compiles but doesn't link, as Android has no Objective-C runtime to write the accessors.
  Write them over `value(forKey:)` and `setValue(_:forKey:)` (`get { value(forKey: "title") as? String }`), which
  work the same on iOS. Subclasses that declare their own designated initializers must also declare
  `required init(_cdFetched:objectID:)`, which the context uses to make fetched objects.
- **A different file.** The SQLite and binary store types write a JSON file of AndroidKit's own, not SQLite: an
  iOS store file can't be opened, and every save writes the whole file (atomically). The store is kept in memory
  while it's open, so very large stores use a lot of memory. There's no faulting: fetched objects have all their
  values.
- **Models.** `.xcdatamodeld` and `.xcdatamodel` folders are read as XML (BundlePacker copies them); compiled
  `.momd` and `.mom` files can't be read. Without the hidden `.xccurrentversion`, the highest-numbered version is
  the current one. Models aren't stored with the file, so `cachedModelForPersistentStore` fails.
- **No value transformers, expressions kept but not evaluated.** Transformable attributes are kept with keyed
  archiving or as property lists; `valueTransformerName` is ignored. `NSExpressionDescription` and
  `NSDerivedAttributeDescription` can be built and copied, but their expressions are never evaluated (Android's
  Foundation `NSExpression` is opaque): a derived attribute is stored like a plain one, and expression values in
  batch updates aren't there. `NSFetchRequestExpressionType` is unavailable on Android.
- **Migration is in Swift, on the whole store.** A model that changes keeps the stored values whose names still
  match, without a mapping model (lightweight migration). `NSMappingModel.inferredMappingModel` matches entities
  and properties by name and `renamingIdentifier`; `NSMappingModel(contentsOf:)` and `init(from:...)` return nil, as
  compiled `.cdm` files can't be read. `NSMigrationManager.migrateStore` copies a store between models through the
  mapping's `NSEntityMigrationPolicy` (by class name, with `NSClassFromString`, so the policy class needs its
  module-qualified name), with `associations`, `migrationProgress` and `cancelMigrationWithError(_:)`.
  `NSStagedMigrationManager`, passed in the store options (`NSPersistentStoreStagedMigrationManagerOptionKey`), runs
  each `NSCustomMigrationStage`'s handlers from the stage whose model the store was saved with; lightweight stages
  do nothing beyond the name matching above, and model checksums are this module's own, not iOS's.
- **Persistent history is in the store file.** With `NSPersistentHistoryTrackingKey`, each save, batch request and
  merge records a transaction (author, context name, timestamp, inserts, updates with their changed properties,
  deletes with tombstones of the attributes marked `preservesValueInHistoryOnDeletion`), kept in the JSON file.
  `NSPersistentHistoryChangeRequest` fetches (after a date, token or transaction, with a fetch request on the
  `NSPersistentHistoryTransaction` and `NSPersistentHistoryChange` entity descriptions) and deletes history;
  a token from before deleted history throws `NSPersistentHistoryTokenExpiredError`. Save notifications carry
  `NSPersistentHistoryTokenKey`, and `NSPersistentHistoryTransaction.objectIDNotification()` merges into other
  contexts. The typed messages (`NSManagedObjectContext.DidSaveMessage` and the rest,
  `NSPersistentStoreCoordinator.StoresDidChangeMessage`, `RemoteChangeMessage`) convert to and from the
  notifications. `NSAtomicStore` and `NSIncrementalStore` aren't written yet (they trap).
- **Fetched results.** `NSFetchRequestResult` is `AnyObject`, as Swift protocols that aren't Objective-C's don't
  conform to themselves. The delegate's methods all have default implementations that do nothing.
- **Threads.** `async` `perform` waits for the context's queue on a thread of the cooperative pool. Contexts don't
  check that they're used on their queue. Changes aren't registered with the context's `undoManager`: `undo()`
  and `redo()` only call it.
- **Predicates.** `NSPredicate(format:)` takes `Any` arguments, as Android's Foundation can't pass arrays, dates or
  UUIDs as `CVarArg`; a format that doesn't parse stops the app, as iOS raises an exception.
  `willChangeValue(forKey:)` and `didChangeValue(forKey:)` do nothing (see [Key-value coding and
  observing](objectivec.md#key-value-coding-and-observing)).
- **iCloud.** `NSPersistentCloudKitContainer` works as a local container that never syncs. Its CloudKit API
  (events, schema initialization, `cloudKitContainerOptions`) and the ubiquitous-content store options are
  unavailable on Android, as it has no iCloud. Core Spotlight indexing (`NSCoreDataCoreSpotlightDelegate`) isn't
  written yet (it traps).

</details>

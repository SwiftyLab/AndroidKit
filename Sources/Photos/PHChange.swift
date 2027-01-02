import Foundation
import UIKitPlatform

/// Hears about changes to the library. Called on a background queue, as on iOS.
public protocol PHPhotoLibraryChangeObserver: AnyObject {
    func photoLibraryDidChange(_ changeInstance: PHChange)
}

/// Hears that the library became unavailable. Never called on Android.
public protocol PHPhotoLibraryAvailabilityObserver: AnyObject {
    func photoLibraryDidBecomeUnavailable(_ photoLibrary: PHPhotoLibrary)
}

/// A change to the library: the library as it is now, against which a fetch result or object can be compared. It
/// reads the library when first asked, on the asking thread (the observer's background queue), and keeps what it
/// read for the other results compared with it.
open class PHChange: NSObject, @unchecked Sendable {
    let _snapshot: _PHLibrarySnapshot?

    init(snapshot: _PHLibrarySnapshot?) {
        _snapshot = snapshot
        super.init()
    }

    /// A change that changed nothing.
    public override convenience init() { self.init(snapshot: nil) }

    /// How the fetch result changed; nil when it didn't, or for a result that didn't come from a fetch.
    open func __changeDetails(for fetchResult: PHFetchResult<AnyObject>) -> PHFetchResultChangeDetails<PHObject>? {
        guard let query = fetchResult._query, let _snapshot else { return nil }
        let before = fetchResult._objects.compactMap { $0 as? PHAsset }
        let after = query.run(_snapshot)
        let details = PHFetchResultChangeDetails<PHObject>(
            before: fetchResult._retyped(), after: PHFetchResult<PHObject>(objects: after, query: query), beforeAssets: before, afterAssets: after)
        return details._isEmpty ? nil : details
    }

    public func changeDetails<T: AnyObject>(for fetchResult: PHFetchResult<T>) -> PHFetchResultChangeDetails<T>? {
        guard let details = __changeDetails(for: fetchResult._retyped()) else { return nil }
        // The result before the changes is the caller's own, as on iOS.
        return PHFetchResultChangeDetails<T>(before: fetchResult, after: details.fetchResultAfterChanges._retyped(),
                                             removed: details.removedIndexes ?? [], inserted: details.insertedIndexes ?? [],
                                             changed: details.changedIndexes ?? [], incremental: details.hasIncrementalChanges)
    }

    /// How the object changed; nil when it didn't.
    open func changeDetails<T: PHObject>(for object: T) -> PHObjectChangeDetails<T>? {
        guard let asset = object as? PHAsset, let _snapshot else { return nil }
        let now = _snapshot.assets(identifiers: [asset.localIdentifier])[asset.localIdentifier]
        guard now != asset.record else { return nil }
        return PHObjectChangeDetails(before: object, after: now.map { PHAsset($0) as! T }, deleted: now == nil)
    }
}

/// How an object changed.
open class PHObjectChangeDetails<ObjectType: PHObject>: NSObject, @unchecked Sendable {
    public let objectBeforeChanges: ObjectType
    public let objectAfterChanges: ObjectType?
    public let objectWasDeleted: Bool
    public var assetContentChanged: Bool { objectAfterChanges != nil }

    init(before: ObjectType, after: ObjectType?, deleted: Bool) {
        objectBeforeChanges = before
        objectAfterChanges = after
        objectWasDeleted = deleted
        super.init()
    }
}

/// How a fetch result changed: what was removed (by index before), inserted and changed (by index after). When
/// items moved relative to each other, there are no incremental changes and the result should be reloaded.
open class PHFetchResultChangeDetails<ObjectType: AnyObject>: NSObject, @unchecked Sendable {
    private let before: PHFetchResult<ObjectType>
    private let after: PHFetchResult<ObjectType>
    private let removed: IndexSet
    private let inserted: IndexSet
    private let changed: IndexSet
    private let incremental: Bool

    /// Details with no changes, for subclasses (test fixtures) that override the properties.
    public override init() {
        before = PHFetchResult()
        after = PHFetchResult()
        removed = []
        inserted = []
        changed = []
        incremental = true
        super.init()
    }

    init(before: PHFetchResult<ObjectType>, after: PHFetchResult<ObjectType>, removed: IndexSet, inserted: IndexSet, changed: IndexSet, incremental: Bool) {
        self.before = before
        self.after = after
        self.removed = removed
        self.inserted = inserted
        self.changed = changed
        self.incremental = incremental
        super.init()
    }

    convenience init(before: PHFetchResult<ObjectType>, after: PHFetchResult<ObjectType>, beforeAssets: [PHAsset], afterAssets: [PHAsset]) {
        let beforeIDs = beforeAssets.map(\.localIdentifier), afterIDs = afterAssets.map(\.localIdentifier)
        let beforeSet = Set(beforeIDs), afterSet = Set(afterIDs)
        let removed = IndexSet(beforeIDs.indices.filter { !afterSet.contains(beforeIDs[$0]) })
        let inserted = IndexSet(afterIDs.indices.filter { !beforeSet.contains(afterIDs[$0]) })
        var records: [String: LibraryAsset] = [:]
        for a in beforeAssets { records[a.localIdentifier] = a.record }
        let changed = IndexSet(afterAssets.indices.filter { i in records[afterIDs[i]].map { $0 != afterAssets[i].record } ?? false })
        // Items in both keep their order unless something moved.
        let keptBefore = beforeIDs.filter { afterSet.contains($0) }, keptAfter = afterIDs.filter { beforeSet.contains($0) }
        self.init(before: before, after: after, removed: removed, inserted: inserted, changed: changed, incremental: keptBefore == keptAfter)
    }

    /// Compares two fetch results, matching objects by their local identifier (or identity, for other objects).
    public convenience init(from fromResult: PHFetchResult<ObjectType>, to toResult: PHFetchResult<ObjectType>, changedObjects: [ObjectType]) {
        func key(_ o: AnyObject) -> String { (o as? PHObject)?.localIdentifier ?? "\(ObjectIdentifier(o))" }
        let beforeIDs = fromResult._objects.map(key), afterIDs = toResult._objects.map(key)
        let beforeSet = Set(beforeIDs), afterSet = Set(afterIDs), changedSet = Set(changedObjects.map(key))
        let removed = IndexSet(beforeIDs.indices.filter { !afterSet.contains(beforeIDs[$0]) })
        let inserted = IndexSet(afterIDs.indices.filter { !beforeSet.contains(afterIDs[$0]) })
        let changed = IndexSet(afterIDs.indices.filter { beforeSet.contains(afterIDs[$0]) && changedSet.contains(afterIDs[$0]) })
        let keptBefore = beforeIDs.filter { afterSet.contains($0) }, keptAfter = afterIDs.filter { beforeSet.contains($0) }
        self.init(before: fromResult, after: toResult, removed: removed, inserted: inserted, changed: changed, incremental: keptBefore == keptAfter)
    }

    var _isEmpty: Bool { removed.isEmpty && inserted.isEmpty && changed.isEmpty && incremental }

    func _retyped<T: AnyObject>(as type: T.Type = T.self) -> PHFetchResultChangeDetails<T> {
        PHFetchResultChangeDetails<T>(before: fetchResultBeforeChanges._retyped(), after: fetchResultAfterChanges._retyped(),
                                      removed: removedIndexes ?? [], inserted: insertedIndexes ?? [], changed: changedIndexes ?? [],
                                      incremental: hasIncrementalChanges)
    }

    open var fetchResultBeforeChanges: PHFetchResult<ObjectType> { before }
    open var fetchResultAfterChanges: PHFetchResult<ObjectType> { after }
    open var hasIncrementalChanges: Bool { incremental }
    open var removedIndexes: IndexSet? { incremental ? removed : nil }
    open var removedObjects: [ObjectType] { incremental ? before.objects(at: removed) : [] }
    open var insertedIndexes: IndexSet? { incremental ? inserted : nil }
    open var insertedObjects: [ObjectType] { incremental ? after.objects(at: inserted) : [] }
    open var changedIndexes: IndexSet? { incremental ? changed : nil }
    open var changedObjects: [ObjectType] { incremental ? after.objects(at: changed) : [] }
    /// False: moves aren't reported; a reorder makes `hasIncrementalChanges` false.
    open var hasMoves: Bool { false }

    open func enumerateMoves(_ handler: (Int, Int) -> Void) {}
}

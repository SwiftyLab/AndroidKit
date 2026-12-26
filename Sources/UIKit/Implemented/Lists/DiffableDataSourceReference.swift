import Foundation
import CoreGraphics
import QuartzCore
import UIKitFoundationShims
import FoundationNetworking
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport

// The Objective-C flavoured diffable classes (`...Reference`) wrap the Swift ones, with hashable
// identifiers. As on iOS, identifiers must be hashable: anything else traps.

/// An identifier as the Swift snapshots hold it. Reference snapshots are used on the main actor, as on iOS.
struct _DiffableID: Hashable, @unchecked Sendable {
    let value: AnyHashable
    var base: Any { value.base }
}

func _diffableIdentifier(_ value: Any) -> _DiffableID {
    if let h = value as? AnyHashable { return _DiffableID(value: h) }
    fatalError("Diffable data source identifiers must be Hashable; got \(type(of: value))")
}

private func _ids(_ values: [Any]) -> [_DiffableID] { values.map(_diffableIdentifier) }
private func _out(_ values: [_DiffableID]) -> [Any] { values.map(\.base) }

// MARK: - NSDiffableDataSourceSnapshotReference

open class NSDiffableDataSourceSnapshotReference: NSObject, NSCopying {
    var _snapshot: NSDiffableDataSourceSnapshot<_DiffableID, _DiffableID>

    public override init() {
        _snapshot = NSDiffableDataSourceSnapshot()
        super.init()
    }

    init(_snapshot snapshot: NSDiffableDataSourceSnapshot<_DiffableID, _DiffableID>) {
        _snapshot = snapshot
        super.init()
    }

    open func copy(with zone: NSZone? = nil) -> Any { NSDiffableDataSourceSnapshotReference(_snapshot: _snapshot) }

    open var numberOfItems: Int { _snapshot.numberOfItems }
    open var numberOfSections: Int { _snapshot.numberOfSections }
    open var sectionIdentifiers: [Any] { _out(_snapshot.sectionIdentifiers) }
    open var itemIdentifiers: [Any] { _out(_snapshot.itemIdentifiers) }
    open var reloadedItemIdentifiers: [Any] { _out(_snapshot.reloadedItemIdentifiers) }
    open var reconfiguredItemIdentifiers: [Any] { _out(_snapshot.reconfiguredItemIdentifiers) }
    open var reloadedSectionIdentifiers: [Any] { _out(_snapshot.reloadedSectionIdentifiers) }

    @discardableResult open func numberOfItems(inSection sectionIdentifier: Any) -> Int {
        _snapshot.numberOfItems(inSection: _diffableIdentifier(sectionIdentifier))
    }
    @discardableResult open func itemIdentifiersInSection(withIdentifier sectionIdentifier: Any) -> [Any] {
        _out(_snapshot.itemIdentifiers(inSection: _diffableIdentifier(sectionIdentifier)))
    }
    @discardableResult open func sectionIdentifier(forSectionContainingItemIdentifier itemIdentifier: Any) -> Any? {
        _snapshot.sectionIdentifier(containingItem: _diffableIdentifier(itemIdentifier))?.base
    }
    /// `NSNotFound` when the snapshot doesn't have it.
    @discardableResult open func index(ofItemIdentifier itemIdentifier: Any) -> Int {
        _snapshot.indexOfItem(_diffableIdentifier(itemIdentifier)) ?? NSNotFound
    }
    @discardableResult open func index(ofSectionIdentifier sectionIdentifier: Any) -> Int {
        _snapshot.indexOfSection(_diffableIdentifier(sectionIdentifier)) ?? NSNotFound
    }

    open func appendItems(withIdentifiers identifiers: [Any]) { _snapshot.appendItems(_ids(identifiers)) }
    open func appendItems(withIdentifiers identifiers: [Any], intoSectionWithIdentifier sectionIdentifier: Any) {
        _snapshot.appendItems(_ids(identifiers), toSection: _diffableIdentifier(sectionIdentifier))
    }
    open func insertItems(withIdentifiers identifiers: [Any], beforeItemWithIdentifier itemIdentifier: Any) {
        _snapshot.insertItems(_ids(identifiers), beforeItem: _diffableIdentifier(itemIdentifier))
    }
    open func insertItems(withIdentifiers identifiers: [Any], afterItemWithIdentifier itemIdentifier: Any) {
        _snapshot.insertItems(_ids(identifiers), afterItem: _diffableIdentifier(itemIdentifier))
    }
    open func deleteItems(withIdentifiers identifiers: [Any]) { _snapshot.deleteItems(_ids(identifiers)) }
    open func deleteAllItems() { _snapshot.deleteAllItems() }
    open func moveItem(withIdentifier fromIdentifier: Any, beforeItemWithIdentifier toIdentifier: Any) {
        _snapshot.moveItem(_diffableIdentifier(fromIdentifier), beforeItem: _diffableIdentifier(toIdentifier))
    }
    open func moveItem(withIdentifier fromIdentifier: Any, afterItemWithIdentifier toIdentifier: Any) {
        _snapshot.moveItem(_diffableIdentifier(fromIdentifier), afterItem: _diffableIdentifier(toIdentifier))
    }
    open func reloadItems(withIdentifiers identifiers: [Any]) { _snapshot.reloadItems(_ids(identifiers)) }
    open func reconfigureItems(withIdentifiers identifiers: [Any]) { _snapshot.reconfigureItems(_ids(identifiers)) }

    open func appendSections(withIdentifiers sectionIdentifiers: [Any]) { _snapshot.appendSections(_ids(sectionIdentifiers)) }
    open func insertSections(withIdentifiers sectionIdentifiers: [Any], beforeSectionWithIdentifier toSectionIdentifier: Any) {
        _snapshot.insertSections(_ids(sectionIdentifiers), beforeSection: _diffableIdentifier(toSectionIdentifier))
    }
    open func insertSections(withIdentifiers sectionIdentifiers: [Any], afterSectionWithIdentifier toSectionIdentifier: Any) {
        _snapshot.insertSections(_ids(sectionIdentifiers), afterSection: _diffableIdentifier(toSectionIdentifier))
    }
    open func deleteSections(withIdentifiers sectionIdentifiers: [Any]) { _snapshot.deleteSections(_ids(sectionIdentifiers)) }
    open func moveSection(withIdentifier fromSectionIdentifier: Any, beforeSectionWithIdentifier toSectionIdentifier: Any) {
        _snapshot.moveSection(_diffableIdentifier(fromSectionIdentifier), beforeSection: _diffableIdentifier(toSectionIdentifier))
    }
    open func moveSection(withIdentifier fromSectionIdentifier: Any, afterSectionWithIdentifier toSectionIdentifier: Any) {
        _snapshot.moveSection(_diffableIdentifier(fromSectionIdentifier), afterSection: _diffableIdentifier(toSectionIdentifier))
    }
    open func reloadSections(withIdentifiers sectionIdentifiers: [Any]) { _snapshot.reloadSections(_ids(sectionIdentifiers)) }

    // MARK: @generated stubs begin NSDiffableDataSourceSnapshotReference
    // MARK: @generated stubs end
}

// MARK: - NSDiffableDataSourceSectionSnapshotReference

open class NSDiffableDataSourceSectionSnapshotReference: NSObject, NSCopying {
    var _snapshot: NSDiffableDataSourceSectionSnapshot<_DiffableID>

    public override init() {
        _snapshot = NSDiffableDataSourceSectionSnapshot()
        super.init()
    }

    init(_snapshot snapshot: NSDiffableDataSourceSectionSnapshot<_DiffableID>) {
        _snapshot = snapshot
        super.init()
    }

    open func copy(with zone: NSZone? = nil) -> Any { NSDiffableDataSourceSectionSnapshotReference(_snapshot: _snapshot) }

    open var items: [Any] { _out(_snapshot.items) }
    open var rootItems: [Any] { _out(_snapshot.rootItems) }
    open var visibleItems: [Any] { _out(_snapshot.visibleItems) }
    @discardableResult open func expandedItems() -> [Any] { _out(_snapshot.expandedItems) }

    @discardableResult open func containsItem(_ item: Any) -> Bool { _snapshot.contains(_diffableIdentifier(item)) }
    /// `NSNotFound` when the snapshot doesn't have it.
    @discardableResult open func index(ofItem item: Any) -> Int { _snapshot.index(of: _diffableIdentifier(item)) ?? NSNotFound }
    @discardableResult open func level(ofItem item: Any) -> Int { _snapshot.level(of: _diffableIdentifier(item)) }
    @discardableResult open func parent(ofChildItem childItem: Any) -> Any? { _snapshot.parent(of: _diffableIdentifier(childItem))?.base }
    @discardableResult open func isExpanded(_ item: Any) -> Bool { _snapshot.isExpanded(_diffableIdentifier(item)) }
    @discardableResult open func isVisible(_ item: Any) -> Bool { _snapshot.isVisible(_diffableIdentifier(item)) }

    @discardableResult open func ofParentItem(_ parentItem: Any) -> NSDiffableDataSourceSectionSnapshotReference {
        ofParentItem(parentItem, includingParentItem: false)
    }
    @discardableResult open func ofParentItem(_ parentItem: Any, includingParentItem: Bool) -> NSDiffableDataSourceSectionSnapshotReference {
        NSDiffableDataSourceSectionSnapshotReference(_snapshot: _snapshot.snapshot(of: _diffableIdentifier(parentItem), includingParent: includingParentItem))
    }

    open func appendItems(_ items: [Any]) { _snapshot.append(_ids(items)) }
    open func appendItems(_ items: [Any], intoParentItem parentItem: Any?) { _snapshot.append(_ids(items), to: parentItem.map(_diffableIdentifier)) }
    open func insertItems(_ items: [Any], beforeItem beforeIdentifier: Any) { _snapshot.insert(_ids(items), before: _diffableIdentifier(beforeIdentifier)) }
    open func insertItems(_ items: [Any], afterItem afterIdentifier: Any) { _snapshot.insert(_ids(items), after: _diffableIdentifier(afterIdentifier)) }
    open func insert(_ snapshot: NSDiffableDataSourceSectionSnapshotReference, beforeItem item: Any) {
        _snapshot.insert(snapshot._snapshot, before: _diffableIdentifier(item))
    }
    /// Returns the item the snapshot went after.
    @discardableResult open func insert(_ snapshot: NSDiffableDataSourceSectionSnapshotReference, afterItem item: Any) -> Any {
        _snapshot.insert(snapshot._snapshot, after: _diffableIdentifier(item))
        return item
    }
    open func deleteItems(_ items: [Any]) { _snapshot.delete(_ids(items)) }
    open func deleteAllItems() { _snapshot.deleteAll() }
    open func expandItems(_ items: [Any]) { _snapshot.expand(_ids(items)) }
    open func collapseItems(_ items: [Any]) { _snapshot.collapse(_ids(items)) }
    open func replaceChildren(ofParentItem parentItem: Any, with snapshot: NSDiffableDataSourceSectionSnapshotReference) {
        _snapshot.replace(childrenOf: _diffableIdentifier(parentItem), using: snapshot._snapshot)
    }
    @discardableResult open func visualDescription() -> String { _snapshot.visualDescription() }

    // MARK: @generated stubs begin NSDiffableDataSourceSectionSnapshotReference
    // MARK: @generated stubs end
}

// MARK: - UITableViewDiffableDataSourceReference

/// A table data source driven by reference snapshots: a `UITableViewDiffableDataSource` of hashables
/// underneath.
@preconcurrency @MainActor open class UITableViewDiffableDataSourceReference: NSObject, UITableViewDataSource {
    let _source: UITableViewDiffableDataSource<_DiffableID, _DiffableID>

    public init(tableView: UITableView, cellProvider: @escaping UITableViewDiffableDataSourceReferenceCellProvider) {
        _source = UITableViewDiffableDataSource(tableView: tableView) { t, ip, item in cellProvider(t, ip, item.base) }
        super.init()
        tableView.dataSource = self
    }

    /// iOS marks this unavailable; here the data source is attached to no table (see
    /// `UITableViewDiffableDataSource.init()`).
    public override init() {
        _source = UITableViewDiffableDataSource()
        super.init()
    }

    open var defaultRowAnimation: UITableView.RowAnimation {
        get { _source.defaultRowAnimation }
        set { _source.defaultRowAnimation = newValue }
    }

    @discardableResult open func snapshot() -> NSDiffableDataSourceSnapshotReference { NSDiffableDataSourceSnapshotReference(_snapshot: _source.snapshot()) }
    open func applySnapshot(_ snapshot: NSDiffableDataSourceSnapshotReference, animatingDifferences: Bool) {
        applySnapshot(snapshot, animatingDifferences: animatingDifferences, completion: nil)
    }
    open func applySnapshot(_ snapshot: NSDiffableDataSourceSnapshotReference, animatingDifferences: Bool, completion: (() -> Void)? = nil) {
        _source.apply(snapshot._snapshot, animatingDifferences: animatingDifferences, completion: completion)
    }
    open func applySnapshot(usingReloadData snapshot: NSDiffableDataSourceSnapshotReference) { applySnapshot(usingReloadData: snapshot, completion: nil) }
    open func applySnapshot(usingReloadData snapshot: NSDiffableDataSourceSnapshotReference, completion: (() -> Void)? = nil) {
        _source.applySnapshotUsingReloadData(snapshot._snapshot, completion: completion)
    }

    @discardableResult open func itemIdentifier(for indexPath: IndexPath) -> Any? { _source.itemIdentifier(for: indexPath)?.base }
    @discardableResult open func indexPath(forItemIdentifier identifier: Any) -> IndexPath? { _source.indexPath(for: _diffableIdentifier(identifier)) }
    @discardableResult open func sectionIdentifier(for index: Int) -> Any? { _source.sectionIdentifier(for: index)?.base }
    /// `NSNotFound` when the data source doesn't have it.
    @discardableResult open func index(forSectionIdentifier identifier: Any) -> Int { _source.index(for: _diffableIdentifier(identifier)) ?? NSNotFound }

    open func numberOfSections(in tableView: UITableView) -> Int { _source.numberOfSections(in: tableView) }
    open func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { _source.tableView(tableView, numberOfRowsInSection: section) }
    open func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell { _source.tableView(tableView, cellForRowAt: indexPath) }

    // MARK: @generated stubs begin UITableViewDiffableDataSourceReference
    // MARK: @generated stubs end
}

// MARK: - UICollectionViewDiffableDataSourceReference

/// A collection view data source driven by reference snapshots: a `UICollectionViewDiffableDataSource` of
/// hashables underneath.
@preconcurrency @MainActor open class UICollectionViewDiffableDataSourceReference: NSObject, UICollectionViewDataSource {
    let _source: UICollectionViewDiffableDataSource<_DiffableID, _DiffableID>

    public init(collectionView: UICollectionView, cellProvider: @escaping UICollectionViewDiffableDataSourceReferenceCellProvider) {
        _source = UICollectionViewDiffableDataSource(collectionView: collectionView) { c, ip, item in cellProvider(c, ip, item.base) }
        super.init()
        collectionView.dataSource = self
    }

    /// iOS marks this unavailable; here the data source is attached to no collection view.
    public override init() {
        _source = UICollectionViewDiffableDataSource()
        super.init()
    }

    open var supplementaryViewProvider: UICollectionViewDiffableDataSourceReferenceSupplementaryViewProvider? {
        get { _source.supplementaryViewProvider }
        set { _source.supplementaryViewProvider = newValue }
    }

    @discardableResult open func snapshot() -> NSDiffableDataSourceSnapshotReference { NSDiffableDataSourceSnapshotReference(_snapshot: _source.snapshot()) }
    @discardableResult open func snapshot(forSection section: Any) -> NSDiffableDataSourceSectionSnapshotReference {
        NSDiffableDataSourceSectionSnapshotReference(_snapshot: _source.snapshot(for: _diffableIdentifier(section)))
    }
    open func applySnapshot(_ snapshot: NSDiffableDataSourceSnapshotReference, animatingDifferences: Bool) {
        applySnapshot(snapshot, animatingDifferences: animatingDifferences, completion: nil)
    }
    open func applySnapshot(_ snapshot: NSDiffableDataSourceSnapshotReference, animatingDifferences: Bool, completion: (() -> Void)? = nil) {
        _source.apply(snapshot._snapshot, animatingDifferences: animatingDifferences, completion: completion)
    }
    open func applySnapshot(_ snapshot: NSDiffableDataSourceSectionSnapshotReference, toSection sectionIdentifier: Any, animatingDifferences: Bool) {
        applySnapshot(snapshot, toSection: sectionIdentifier, animatingDifferences: animatingDifferences, completion: nil)
    }
    open func applySnapshot(_ snapshot: NSDiffableDataSourceSectionSnapshotReference, toSection sectionIdentifier: Any, animatingDifferences: Bool,
                            completion: (() -> Void)? = nil) {
        _source.apply(snapshot._snapshot, to: _diffableIdentifier(sectionIdentifier), animatingDifferences: animatingDifferences, completion: completion)
    }
    open func applySnapshot(usingReloadData snapshot: NSDiffableDataSourceSnapshotReference) { applySnapshot(usingReloadData: snapshot, completion: nil) }
    open func applySnapshot(usingReloadData snapshot: NSDiffableDataSourceSnapshotReference, completion: (() -> Void)? = nil) {
        _source.applySnapshotUsingReloadData(snapshot._snapshot, completion: completion)
    }

    @discardableResult open func itemIdentifier(for indexPath: IndexPath) -> Any? { _source.itemIdentifier(for: indexPath)?.base }
    @discardableResult open func indexPath(forItemIdentifier identifier: Any) -> IndexPath? { _source.indexPath(for: _diffableIdentifier(identifier)) }
    @discardableResult open func sectionIdentifier(for index: Int) -> Any? { _source.sectionIdentifier(for: index)?.base }
    /// `NSNotFound` when the data source doesn't have it.
    @discardableResult open func index(forSectionIdentifier identifier: Any) -> Int { _source.index(for: _diffableIdentifier(identifier)) ?? NSNotFound }

    open func numberOfSections(in collectionView: UICollectionView) -> Int { _source.numberOfSections(in: collectionView) }
    open func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        _source.collectionView(collectionView, numberOfItemsInSection: section)
    }
    open func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        _source.collectionView(collectionView, cellForItemAt: indexPath)
    }
    open func collectionView(_ collectionView: UICollectionView, viewForSupplementaryElementOfKind kind: String, at indexPath: IndexPath) -> UICollectionReusableView {
        _source.collectionView(collectionView, viewForSupplementaryElementOfKind: kind, at: indexPath)
    }

    // MARK: @generated stubs begin UICollectionViewDiffableDataSourceReference
    // MARK: @generated stubs end
}

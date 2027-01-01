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

// MARK: - NSDiffableDataSourceSnapshot

/// The sections and items a diffable data source shows, by identifier.
public struct NSDiffableDataSourceSnapshot<SectionIdentifierType, ItemIdentifierType>: Sendable
    where SectionIdentifierType: Hashable, SectionIdentifierType: Sendable, ItemIdentifierType: Hashable, ItemIdentifierType: Sendable {

    private var _sections: [SectionIdentifierType] = []
    private var _items: [[ItemIdentifierType]] = []
    private var _reloadedItems: [ItemIdentifierType] = []
    private var _reconfiguredItems: [ItemIdentifierType] = []
    private var _reloadedSections: [SectionIdentifierType] = []

    public init() {}

    // MARK: Reading

    public var numberOfSections: Int { _sections.count }
    public var numberOfItems: Int { _items.reduce(0) { $0 + $1.count } }
    public var sectionIdentifiers: [SectionIdentifierType] { _sections }
    public var itemIdentifiers: [ItemIdentifierType] { Array(_items.joined()) }
    public var reloadedItemIdentifiers: [ItemIdentifierType] { _reloadedItems }
    public var reconfiguredItemIdentifiers: [ItemIdentifierType] { _reconfiguredItems }
    public var reloadedSectionIdentifiers: [SectionIdentifierType] { _reloadedSections }

    public func numberOfItems(inSection identifier: SectionIdentifierType) -> Int { itemIdentifiers(inSection: identifier).count }

    public func itemIdentifiers(inSection identifier: SectionIdentifierType) -> [ItemIdentifierType] {
        guard let s = _sections.firstIndex(of: identifier) else { preconditionFailure("UIKit: invalid section identifier \(identifier)") }
        return _items[s]
    }

    public func sectionIdentifier(containingItem identifier: ItemIdentifierType) -> SectionIdentifierType? {
        _location(of: identifier).map { _sections[$0.section] }
    }

    public func indexOfItem(_ identifier: ItemIdentifierType) -> Int? {
        var base = 0
        for items in _items {
            if let i = items.firstIndex(of: identifier) { return base + i }
            base += items.count
        }
        return nil
    }

    public func indexOfSection(_ identifier: SectionIdentifierType) -> Int? { _sections.firstIndex(of: identifier) }

    func _location(of item: ItemIdentifierType) -> (section: Int, item: Int)? {
        for (s, items) in _items.enumerated() { if let i = items.firstIndex(of: item) { return (s, i) } }
        return nil
    }

    func _locations() -> [ItemIdentifierType: (section: Int, item: Int)] {
        var result: [ItemIdentifierType: (section: Int, item: Int)] = [:]
        for (s, items) in _items.enumerated() { for (i, id) in items.enumerated() { result[id] = (s, i) } }
        return result
    }

    func _item(at indexPath: IndexPath) -> ItemIdentifierType? {
        guard indexPath.count == 2, indexPath[0] >= 0, indexPath[0] < _items.count, indexPath[1] >= 0, indexPath[1] < _items[indexPath[0]].count else { return nil }
        return _items[indexPath[0]][indexPath[1]]
    }

    /// Replaces a section's items (appending the section when it's new).
    mutating func _setItems(_ items: [ItemIdentifierType], inSection section: SectionIdentifierType) {
        if let s = _sections.firstIndex(of: section) { _items[s] = items } else { _sections.append(section); _items.append(items) }
    }

    /// Moves the item at `from` so it ends up at `to` (both index paths of the snapshot before and after).
    mutating func _moveItem(from: IndexPath, to: IndexPath) {
        guard _item(at: from) != nil, to.count == 2, to[0] >= 0, to[0] < _items.count else { return }
        let id = _items[from[0]].remove(at: from[1])
        _items[to[0]].insert(id, at: min(max(0, to[1]), _items[to[0]].count))
    }

    func _clearingChanges() -> Self {
        var copy = self
        copy._reloadedItems = []
        copy._reconfiguredItems = []
        copy._reloadedSections = []
        return copy
    }

    // MARK: Sections

    public mutating func appendSections(_ identifiers: [SectionIdentifierType]) {
        Self._requireUnique(identifiers, kind: "section")
        for id in identifiers {
            precondition(!_sections.contains(id), "UIKit: section identifier \(id) is already in the snapshot")
            _sections.append(id)
            _items.append([])
        }
    }

    private mutating func _insertSections(_ identifiers: [SectionIdentifierType], at index: Int) {
        Self._requireUnique(identifiers, kind: "section")
        for id in identifiers { precondition(!_sections.contains(id), "UIKit: section identifier \(id) is already in the snapshot") }
        _sections.insert(contentsOf: identifiers, at: index)
        _items.insert(contentsOf: identifiers.map { _ in [] }, at: index)
    }

    public mutating func insertSections(_ identifiers: [SectionIdentifierType], beforeSection toIdentifier: SectionIdentifierType) {
        guard let i = _sections.firstIndex(of: toIdentifier) else { preconditionFailure("UIKit: invalid section identifier \(toIdentifier)") }
        _insertSections(identifiers, at: i)
    }

    public mutating func insertSections(_ identifiers: [SectionIdentifierType], afterSection toIdentifier: SectionIdentifierType) {
        guard let i = _sections.firstIndex(of: toIdentifier) else { preconditionFailure("UIKit: invalid section identifier \(toIdentifier)") }
        _insertSections(identifiers, at: i + 1)
    }

    public mutating func deleteSections(_ identifiers: [SectionIdentifierType]) {
        for id in identifiers {
            guard let i = _sections.firstIndex(of: id) else { continue }
            _sections.remove(at: i)
            _items.remove(at: i)
        }
    }

    private mutating func _moveSection(_ identifier: SectionIdentifierType, to target: SectionIdentifierType, after: Bool) {
        guard let from = _sections.firstIndex(of: identifier) else { preconditionFailure("UIKit: invalid section identifier \(identifier)") }
        guard identifier != target else { return }
        let section = _sections.remove(at: from), items = _items.remove(at: from)
        guard let t = _sections.firstIndex(of: target) else { preconditionFailure("UIKit: invalid section identifier \(target)") }
        _sections.insert(section, at: after ? t + 1 : t)
        _items.insert(items, at: after ? t + 1 : t)
    }

    public mutating func moveSection(_ identifier: SectionIdentifierType, beforeSection toIdentifier: SectionIdentifierType) {
        _moveSection(identifier, to: toIdentifier, after: false)
    }

    public mutating func moveSection(_ identifier: SectionIdentifierType, afterSection toIdentifier: SectionIdentifierType) {
        _moveSection(identifier, to: toIdentifier, after: true)
    }

    public mutating func reloadSections(_ identifiers: [SectionIdentifierType]) {
        for id in identifiers where !_sections.contains(id) {
            preconditionFailure("UIKit: can't reload section identifier \(id), which isn't in the snapshot")
        }
        _reloadedSections += identifiers
    }

    /// Identifiers given together must differ: a snapshot holds each once.
    private static func _requireUnique<T: Hashable>(_ identifiers: [T], kind: String) {
        guard identifiers.count > 1 else { return }
        var seen = Set<T>()
        for id in identifiers where !seen.insert(id).inserted {
            preconditionFailure("UIKit: the \(kind) identifiers given aren't unique: \(id) is there more than once")
        }
    }

    /// Takes out items the snapshot already has, so adding them again moves them.
    private mutating func _removeExisting(_ identifiers: [ItemIdentifierType]) {
        let moving = Set(identifiers)
        for s in _items.indices where _items[s].contains(where: moving.contains) { _items[s].removeAll { moving.contains($0) } }
    }

    // MARK: Items

    public mutating func appendItems(_ identifiers: [ItemIdentifierType], toSection sectionIdentifier: SectionIdentifierType? = nil) {
        let s: Int
        if let sectionIdentifier {
            guard let i = _sections.firstIndex(of: sectionIdentifier) else { preconditionFailure("UIKit: invalid section identifier \(sectionIdentifier)") }
            s = i
        } else {
            precondition(!_sections.isEmpty, "UIKit: there are no sections in the snapshot to append items to")
            s = _sections.count - 1
        }
        Self._requireUnique(identifiers, kind: "item")
        _removeExisting(identifiers)
        _items[s].append(contentsOf: identifiers)
    }

    private mutating func _insertItems(_ identifiers: [ItemIdentifierType], at target: ItemIdentifierType, after: Bool) {
        guard _location(of: target) != nil else { preconditionFailure("UIKit: invalid item identifier \(target)") }
        Self._requireUnique(identifiers, kind: "item")
        _removeExisting(identifiers.filter { $0 != target })
        guard let (s, i) = _location(of: target) else { preconditionFailure("UIKit: invalid item identifier \(target)") }
        _items[s].insert(contentsOf: identifiers, at: after ? i + 1 : i)
    }

    public mutating func insertItems(_ identifiers: [ItemIdentifierType], beforeItem beforeIdentifier: ItemIdentifierType) {
        _insertItems(identifiers, at: beforeIdentifier, after: false)
    }

    public mutating func insertItems(_ identifiers: [ItemIdentifierType], afterItem afterIdentifier: ItemIdentifierType) {
        _insertItems(identifiers, at: afterIdentifier, after: true)
    }

    public mutating func deleteItems(_ identifiers: [ItemIdentifierType]) {
        let doomed = Set(identifiers)
        for s in _items.indices { _items[s].removeAll { doomed.contains($0) } }
    }

    public mutating func deleteAllItems() {
        _sections = []
        _items = []
    }

    private mutating func _moveItem(_ identifier: ItemIdentifierType, to target: ItemIdentifierType, after: Bool) {
        guard let (s, i) = _location(of: identifier) else { preconditionFailure("UIKit: invalid item identifier \(identifier)") }
        guard identifier != target else { return }
        guard _location(of: target) != nil else { preconditionFailure("UIKit: invalid item identifier \(target)") }
        _items[s].remove(at: i)
        _insertItems([identifier], at: target, after: after)
    }

    public mutating func moveItem(_ identifier: ItemIdentifierType, beforeItem toIdentifier: ItemIdentifierType) {
        _moveItem(identifier, to: toIdentifier, after: false)
    }

    public mutating func moveItem(_ identifier: ItemIdentifierType, afterItem toIdentifier: ItemIdentifierType) {
        _moveItem(identifier, to: toIdentifier, after: true)
    }

    public mutating func reloadItems(_ identifiers: [ItemIdentifierType]) {
        _requireItems(identifiers, to: "reload")
        _reloadedItems += identifiers
    }

    public mutating func reconfigureItems(_ identifiers: [ItemIdentifierType]) {
        _requireItems(identifiers, to: "reconfigure")
        _reconfiguredItems += identifiers
    }

    private func _requireItems(_ identifiers: [ItemIdentifierType], to change: String) {
        guard !identifiers.isEmpty else { return }
        let present = _locations()
        for id in identifiers where present[id] == nil {
            preconditionFailure("UIKit: can't \(change) item identifier \(id), which isn't in the snapshot")
        }
    }

    /// The section and item changes from `old` to this snapshot, in update order: deletions (and
    /// reloads) in old index paths, insertions in new ones. Moves become a deletion and an insertion.
    func _changes(from old: Self) -> (deletedSections: IndexSet, insertedSections: IndexSet, deletedItems: [IndexPath],
                                      insertedItems: [IndexPath], reloadedItems: [IndexPath], reconfiguredItems: [IndexPath]) {
        var deletedSections = IndexSet(), insertedSections = IndexSet()
        let sectionDiff = _sections.difference(from: old._sections)
        for change in sectionDiff {
            switch change {
            case .remove(let offset, _, _): deletedSections.insert(offset)
            case .insert(let offset, _, _): insertedSections.insert(offset)
            }
        }
        var deletedItems: [IndexPath] = [], insertedItems: [IndexPath] = [], reloaded: [IndexPath] = [], reconfigured: [IndexPath] = []
        for (newSection, id) in _sections.enumerated() where !insertedSections.contains(newSection) {
            guard let oldSection = old._sections.firstIndex(of: id), !deletedSections.contains(oldSection) else { continue }
            for change in _items[newSection].difference(from: old._items[oldSection]) {
                switch change {
                case .remove(let offset, _, _): deletedItems.append(IndexPath(indexes: [oldSection, offset]))
                case .insert(let offset, _, _): insertedItems.append(IndexPath(indexes: [newSection, offset]))
                }
            }
        }
        if !_reloadedItems.isEmpty || !_reconfiguredItems.isEmpty {
            // One pass over each snapshot instead of a linear search per item.
            let oldLocations = old._locations(), newLocations = _locations()
            for id in _reloadedItems { if let (s, i) = oldLocations[id], newLocations[id] != nil { reloaded.append(IndexPath(indexes: [s, i])) } }
            for id in _reconfiguredItems { if let (s, i) = newLocations[id] { reconfigured.append(IndexPath(indexes: [s, i])) } }
        }
        for id in _reloadedSections {
            if let s = old._sections.firstIndex(of: id), !deletedSections.contains(s) {
                for i in old._items[s].indices { reloaded.append(IndexPath(indexes: [s, i])) }
            }
        }
        return (deletedSections, insertedSections, deletedItems, insertedItems, reloaded, reconfigured)
    }

    // MARK: @generated stubs begin NSDiffableDataSourceSnapshot
    // MARK: @generated stubs end
}

// MARK: - UITableViewDiffableDataSource

/// A table data source driven by snapshots: `apply(_:animatingDifferences:)` works out the inserted,
/// deleted and moved rows and sections and updates the table (inserted rows fade in when animating).
@preconcurrency @MainActor open class UITableViewDiffableDataSource<SectionIdentifierType, ItemIdentifierType>: NSObject, UITableViewDataSource
    where SectionIdentifierType: Hashable, SectionIdentifierType: Sendable, ItemIdentifierType: Hashable, ItemIdentifierType: Sendable {

    public typealias CellProvider = (UITableView, IndexPath, ItemIdentifierType) -> UITableViewCell?

    private weak var _tableView: UITableView?
    private let _cellProvider: CellProvider
    private var _snapshot = NSDiffableDataSourceSnapshot<SectionIdentifierType, ItemIdentifierType>()

    @preconcurrency @MainActor public init(tableView: UITableView, cellProvider: @escaping UITableViewDiffableDataSource<SectionIdentifierType, ItemIdentifierType>.CellProvider) {
        _tableView = tableView
        _cellProvider = cellProvider
        super.init()
        tableView.dataSource = self
    }

    /// iOS marks this unavailable; here it makes a data source attached to no table, whose cell provider
    /// returns nil. Snapshots still apply to it (and only change what it reports).
    public override init() {
        _cellProvider = { _, _, _ in nil }
        super.init()
    }

    @preconcurrency @MainActor public var defaultRowAnimation: UITableView.RowAnimation = .automatic

    @preconcurrency @MainActor open func snapshot() -> NSDiffableDataSourceSnapshot<SectionIdentifierType, ItemIdentifierType> { _snapshot._clearingChanges() }

    @preconcurrency @MainActor open func apply(_ snapshot: NSDiffableDataSourceSnapshot<SectionIdentifierType, ItemIdentifierType>, animatingDifferences: Bool = true,
                               completion: (() -> Void)? = nil) {
        let old = _snapshot
        _snapshot = snapshot
        guard let tableView = _tableView else { completion?(); return }
        let changes = snapshot._changes(from: old)
        let animation: UITableView.RowAnimation = animatingDifferences ? defaultRowAnimation : .none
        // As for a collection view: a table that hasn't read its counts yet reloads.
        if old.numberOfSections == 0 && old.numberOfItems == 0 || !tableView._hasModel {
            tableView.reloadData()
        } else {
            tableView.performBatchUpdates {
                if !changes.reloadedItems.isEmpty { tableView.reloadRows(at: changes.reloadedItems, with: animation) }
                if !changes.deletedItems.isEmpty { tableView.deleteRows(at: changes.deletedItems, with: animation) }
                if !changes.deletedSections.isEmpty { tableView.deleteSections(changes.deletedSections, with: animation) }
                if !changes.insertedSections.isEmpty { tableView.insertSections(changes.insertedSections, with: animation) }
                if !changes.insertedItems.isEmpty { tableView.insertRows(at: changes.insertedItems, with: animation) }
            }
        }
        if !changes.reconfiguredItems.isEmpty { tableView.reconfigureRows(at: changes.reconfiguredItems) }
        if let completion { DispatchQueue.main.async { completion() } }
    }

    @preconcurrency @MainActor open func apply(_ snapshot: NSDiffableDataSourceSnapshot<SectionIdentifierType, ItemIdentifierType>, animatingDifferences: Bool = true) async {
        apply(snapshot, animatingDifferences: animatingDifferences, completion: nil)
    }

    @preconcurrency @MainActor open func applySnapshotUsingReloadData(_ snapshot: NSDiffableDataSourceSnapshot<SectionIdentifierType, ItemIdentifierType>,
                                                      completion: (() -> Void)? = nil) {
        _snapshot = snapshot
        _tableView?.reloadData()
        if let completion { DispatchQueue.main.async { completion() } }
    }

    @preconcurrency @MainActor open func applySnapshotUsingReloadData(_ snapshot: NSDiffableDataSourceSnapshot<SectionIdentifierType, ItemIdentifierType>) async {
        applySnapshotUsingReloadData(snapshot, completion: nil)
    }

    @preconcurrency @MainActor open func itemIdentifier(for indexPath: IndexPath) -> ItemIdentifierType? { _snapshot._item(at: indexPath) }

    @preconcurrency @MainActor open func indexPath(for itemIdentifier: ItemIdentifierType) -> IndexPath? {
        _snapshot._location(of: itemIdentifier).map { IndexPath(row: $0.item, section: $0.section) }
    }

    @preconcurrency @MainActor open func sectionIdentifier(for index: Int) -> SectionIdentifierType? {
        index >= 0 && index < _snapshot.numberOfSections ? _snapshot.sectionIdentifiers[index] : nil
    }

    @preconcurrency @MainActor open func index(for sectionIdentifier: SectionIdentifierType) -> Int? { _snapshot.indexOfSection(sectionIdentifier) }

    @preconcurrency @MainActor public func description() -> String { "<UITableViewDiffableDataSource: \(_snapshot.numberOfSections) sections, \(_snapshot.numberOfItems) items>" }

    // MARK: UITableViewDataSource

    @preconcurrency @MainActor open func numberOfSections(in tableView: UITableView) -> Int { _snapshot.numberOfSections }

    @preconcurrency @MainActor open func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        section < _snapshot.numberOfSections ? _snapshot.numberOfItems(inSection: _snapshot.sectionIdentifiers[section]) : 0
    }

    @preconcurrency @MainActor open func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard let item = _snapshot._item(at: indexPath), let cell = _cellProvider(tableView, indexPath, item) else {
            preconditionFailure("UIKit: UITableViewDiffableDataSource's cell provider returned no cell for \(indexPath)")
        }
        return cell
    }

    @preconcurrency @MainActor open func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? { nil }
    @preconcurrency @MainActor open func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? { nil }
    @preconcurrency @MainActor open func tableView(_ tableView: UITableView, canEditRowAt indexPath: IndexPath) -> Bool { false }
    @preconcurrency @MainActor open func tableView(_ tableView: UITableView, canMoveRowAt indexPath: IndexPath) -> Bool { false }
    @preconcurrency @MainActor open func tableView(_ tableView: UITableView, commit editingStyle: UITableViewCell.EditingStyle, forRowAt indexPath: IndexPath) {}
    /// A row the user dragged to a new place moves in the snapshot too.
    @preconcurrency @MainActor open func tableView(_ tableView: UITableView, moveRowAt sourceIndexPath: IndexPath, to destinationIndexPath: IndexPath) {
        _snapshot._moveItem(from: sourceIndexPath, to: destinationIndexPath)
    }
    @preconcurrency @MainActor open func sectionIndexTitles(for tableView: UITableView) -> [String]? { nil }
    @preconcurrency @MainActor open func tableView(_ tableView: UITableView, sectionForSectionIndexTitle title: String, at index: Int) -> Int { index }

    // MARK: @generated stubs begin UITableViewDiffableDataSource
    // MARK: @generated stubs end
}

// MARK: - UICollectionViewDiffableDataSource

/// A collection view data source driven by snapshots, like `UITableViewDiffableDataSource`.
@preconcurrency @MainActor open class UICollectionViewDiffableDataSource<SectionIdentifierType, ItemIdentifierType>: NSObject, UICollectionViewDataSource
    where SectionIdentifierType: Hashable, SectionIdentifierType: Sendable, ItemIdentifierType: Hashable, ItemIdentifierType: Sendable {

    public typealias CellProvider = (UICollectionView, IndexPath, ItemIdentifierType) -> UICollectionViewCell?
    public typealias SupplementaryViewProvider = (UICollectionView, String, IndexPath) -> UICollectionReusableView?

    private weak var _collectionView: UICollectionView?
    private let _cellProvider: CellProvider
    private var _snapshot = NSDiffableDataSourceSnapshot<SectionIdentifierType, ItemIdentifierType>()
    /// Each section's outline, for the sections given one with `apply(_:to:)`.
    private var _sectionSnapshots: [SectionIdentifierType: NSDiffableDataSourceSectionSnapshot<ItemIdentifierType>] = [:]

    @preconcurrency @MainActor public var supplementaryViewProvider: UICollectionViewDiffableDataSource<SectionIdentifierType, ItemIdentifierType>.SupplementaryViewProvider?

    @preconcurrency @MainActor public init(collectionView: UICollectionView, cellProvider: @escaping UICollectionViewDiffableDataSource<SectionIdentifierType, ItemIdentifierType>.CellProvider) {
        _collectionView = collectionView
        _cellProvider = cellProvider
        super.init()
        collectionView.dataSource = self
        collectionView._outlineToggle = { [weak self] ip in self?._toggleOutline(at: ip) ?? false }
        collectionView._outlineState = { [weak self] ip in self?._outlineState(at: ip) }
    }

    /// iOS marks this unavailable; here it makes a data source attached to no collection view, whose cell
    /// provider returns nil. Snapshots still apply to it (and only change what it reports).
    public override init() {
        _cellProvider = { _, _, _ in nil }
        super.init()
    }

    @preconcurrency @MainActor open func snapshot() -> NSDiffableDataSourceSnapshot<SectionIdentifierType, ItemIdentifierType> { _snapshot._clearingChanges() }

    @preconcurrency @MainActor open func apply(_ snapshot: NSDiffableDataSourceSnapshot<SectionIdentifierType, ItemIdentifierType>, animatingDifferences: Bool = true,
                               completion: (() -> Void)? = nil) {
        // Sections whose items changed lose their outline (they become flat), as on iOS.
        var outlines: [SectionIdentifierType: NSDiffableDataSourceSectionSnapshot<ItemIdentifierType>] = [:]
        for id in snapshot.sectionIdentifiers {
            if let outline = _sectionSnapshots[id], outline.visibleItems == snapshot.itemIdentifiers(inSection: id) { outlines[id] = outline }
        }
        _sectionSnapshots = outlines
        _apply(snapshot, animatingDifferences: animatingDifferences, completion: completion)
    }

    private func _apply(_ snapshot: NSDiffableDataSourceSnapshot<SectionIdentifierType, ItemIdentifierType>, animatingDifferences: Bool,
                        completion: (() -> Void)?) {
        let old = _snapshot
        _snapshot = snapshot
        guard let collectionView = _collectionView else { completion?(); return }
        let changes = snapshot._changes(from: old)
        // A collection view that hasn't read its counts yet would read the new snapshot's and then apply the
        // changes on top: it reloads instead, as on iOS.
        if old.numberOfSections == 0 && old.numberOfItems == 0 || !collectionView._countsValid {
            collectionView.reloadData()
        } else {
            collectionView._suppressUpdateAnimation = !animatingDifferences
            collectionView.performBatchUpdates {
                if !changes.reloadedItems.isEmpty { collectionView.reloadItems(at: changes.reloadedItems) }
                if !changes.deletedItems.isEmpty { collectionView.deleteItems(at: changes.deletedItems) }
                if !changes.deletedSections.isEmpty { collectionView.deleteSections(changes.deletedSections) }
                if !changes.insertedSections.isEmpty { collectionView.insertSections(changes.insertedSections) }
                if !changes.insertedItems.isEmpty { collectionView.insertItems(at: changes.insertedItems) }
            }
        }
        if !changes.reconfiguredItems.isEmpty { collectionView.reconfigureItems(at: changes.reconfiguredItems) }
        collectionView._suppressUpdateAnimation = false
        // Outline state (expansion, indentation) of the cells that stayed.
        for (ip, cell) in collectionView._visibleCellsByIndexPath { _applyOutlineState(to: cell, at: ip) }
        if let completion { DispatchQueue.main.async { completion() } }
    }

    @preconcurrency @MainActor open func apply(_ snapshot: NSDiffableDataSourceSnapshot<SectionIdentifierType, ItemIdentifierType>, animatingDifferences: Bool = true) async {
        apply(snapshot, animatingDifferences: animatingDifferences, completion: nil)
    }

    @preconcurrency @MainActor open func applySnapshotUsingReloadData(_ snapshot: NSDiffableDataSourceSnapshot<SectionIdentifierType, ItemIdentifierType>,
                                                      completion: (() -> Void)? = nil) {
        _snapshot = snapshot
        _sectionSnapshots = _sectionSnapshots.filter { snapshot.indexOfSection($0.key) != nil && $0.value.visibleItems == snapshot.itemIdentifiers(inSection: $0.key) }
        _collectionView?.reloadData()
        if let completion { DispatchQueue.main.async { completion() } }
    }

    @preconcurrency @MainActor open func applySnapshotUsingReloadData(_ snapshot: NSDiffableDataSourceSnapshot<SectionIdentifierType, ItemIdentifierType>) async {
        applySnapshotUsingReloadData(snapshot, completion: nil)
    }

    @preconcurrency @MainActor open func itemIdentifier(for indexPath: IndexPath) -> ItemIdentifierType? { _snapshot._item(at: indexPath) }

    @preconcurrency @MainActor open func indexPath(for itemIdentifier: ItemIdentifierType) -> IndexPath? {
        _snapshot._location(of: itemIdentifier).map { IndexPath(item: $0.item, section: $0.section) }
    }

    @preconcurrency @MainActor open func sectionIdentifier(for index: Int) -> SectionIdentifierType? {
        index >= 0 && index < _snapshot.numberOfSections ? _snapshot.sectionIdentifiers[index] : nil
    }

    @preconcurrency @MainActor open func index(for sectionIdentifier: SectionIdentifierType) -> Int? { _snapshot.indexOfSection(sectionIdentifier) }

    @preconcurrency @MainActor public func description() -> String { "<UICollectionViewDiffableDataSource: \(_snapshot.numberOfSections) sections, \(_snapshot.numberOfItems) items>" }

    // MARK: UICollectionViewDataSource

    @preconcurrency @MainActor open func numberOfSections(in collectionView: UICollectionView) -> Int { _snapshot.numberOfSections }

    @preconcurrency @MainActor open func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        section < _snapshot.numberOfSections ? _snapshot.numberOfItems(inSection: _snapshot.sectionIdentifiers[section]) : 0
    }

    @preconcurrency @MainActor open func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        guard let item = _snapshot._item(at: indexPath), let cell = _cellProvider(collectionView, indexPath, item) else {
            preconditionFailure("UIKit: UICollectionViewDiffableDataSource's cell provider returned no cell for \(indexPath)")
        }
        _applyOutlineState(to: cell, at: indexPath)
        return cell
    }

    // MARK: Outlines

    private func _outline(at ip: IndexPath) -> (section: SectionIdentifierType, item: ItemIdentifierType,
                                                 outline: NSDiffableDataSourceSectionSnapshot<ItemIdentifierType>)? {
        guard let item = _snapshot._item(at: ip), let section = sectionIdentifier(for: ip.section), let outline = _sectionSnapshots[section] else { return nil }
        return (section, item, outline)
    }

    /// Whether the item has children, and whether it's expanded, for the collection view.
    private func _outlineState(at ip: IndexPath) -> (hasChildren: Bool, isExpanded: Bool)? {
        guard let (_, item, outline) = _outline(at: ip) else { return nil }
        return (outline._hasChildren(item), outline.isExpanded(item))
    }

    /// List cells show their item's depth (indentation) and expansion (the outline disclosure's direction).
    private func _applyOutlineState(to cell: UICollectionViewCell, at ip: IndexPath) {
        guard let (_, item, outline) = _outline(at: ip) else { return }
        cell._isExpanded = outline.isExpanded(item)
        if let list = cell as? UICollectionViewListCell, !list._indentationLevelIsCustom { list._setIndentationLevel(outline.level(of: item)) }
    }

    /// Expands or collapses the item at `ip` (an outline disclosure tap); false when it can't.
    private func _toggleOutline(at ip: IndexPath) -> Bool {
        guard let (section, item, current) = _outline(at: ip) else { return false }
        var outline = current
        if outline.isExpanded(item) {
            guard sectionSnapshotHandlers.shouldCollapseItem?(item) ?? true else { return false }
            sectionSnapshotHandlers.willCollapseItem?(item)
            outline.collapse([item])
        } else {
            guard sectionSnapshotHandlers.shouldExpandItem?(item) ?? true else { return false }
            sectionSnapshotHandlers.willExpandItem?(item)
            if let provider = sectionSnapshotHandlers.snapshotForExpandingParent {
                outline.replace(childrenOf: item, using: provider(item, outline.snapshot(of: item)))
            }
            outline.expand([item])
        }
        apply(outline, to: section, animatingDifferences: true)
        return true
    }

    @preconcurrency @MainActor public var sectionSnapshotHandlers = SectionSnapshotHandlers<ItemIdentifierType>()

    /// Shows the section snapshot's visible items in `section` (adding the section at the end if it's new).
    @preconcurrency @MainActor public func apply(_ snapshot: NSDiffableDataSourceSectionSnapshot<ItemIdentifierType>, to section: SectionIdentifierType,
                                 animatingDifferences: Bool = true, completion: (() -> Void)? = nil) {
        var full = _snapshot._clearingChanges()
        full._setItems(snapshot.visibleItems, inSection: section)
        _sectionSnapshots[section] = snapshot
        _apply(full, animatingDifferences: animatingDifferences, completion: completion)
    }

    @preconcurrency @MainActor public func apply(_ snapshot: NSDiffableDataSourceSectionSnapshot<ItemIdentifierType>, to section: SectionIdentifierType,
                                 animatingDifferences: Bool = true) async {
        apply(snapshot, to: section, animatingDifferences: animatingDifferences, completion: nil)
    }

    /// The section's outline, or its items as a flat snapshot.
    @preconcurrency @MainActor public func snapshot(for section: SectionIdentifierType) -> NSDiffableDataSourceSectionSnapshot<ItemIdentifierType> {
        if let outline = _sectionSnapshots[section] { return outline }
        guard _snapshot.indexOfSection(section) != nil else { return NSDiffableDataSourceSectionSnapshot() }
        return NSDiffableDataSourceSectionSnapshot(_flat: _snapshot.itemIdentifiers(inSection: section))
    }

    // MARK: Reordering

    @preconcurrency @MainActor public var reorderingHandlers = ReorderingHandlers()

    @preconcurrency @MainActor open func collectionView(_ collectionView: UICollectionView, viewForSupplementaryElementOfKind kind: String,
                                        at indexPath: IndexPath) -> UICollectionReusableView {
        // Without a provider (or a view from it), the collection view shows nothing there.
        if let view = supplementaryViewProvider?(collectionView, kind, indexPath) { return view }
        return _optionalRequirementDefault("UICollectionViewDiffableDataSource.supplementaryViewProvider")
    }

    /// Items can move when `reorderingHandlers.canReorderItem` allows it.
    @preconcurrency @MainActor open func collectionView(_ collectionView: UICollectionView, canMoveItemAt indexPath: IndexPath) -> Bool {
        guard let can = reorderingHandlers.canReorderItem, let item = itemIdentifier(for: indexPath) else { return false }
        return can(item)
    }

    /// A finished reorder: the snapshot takes the move, and the handlers hear about it.
    @preconcurrency @MainActor open func collectionView(_ collectionView: UICollectionView, moveItemAt sourceIndexPath: IndexPath, to destinationIndexPath: IndexPath) {
        let initial = _snapshot._clearingChanges()
        var final = initial
        final._moveItem(from: sourceIndexPath, to: destinationIndexPath)
        var sections: [NSDiffableDataSourceSectionTransaction<SectionIdentifierType, ItemIdentifierType>] = []
        for s in Set([sourceIndexPath.section, destinationIndexPath.section]).sorted() {
            guard let id = sectionIdentifier(for: s) else { continue }
            let before = snapshot(for: id)
            let after = NSDiffableDataSourceSectionSnapshot(_flat: final.itemIdentifiers(inSection: id))
            sections.append(NSDiffableDataSourceSectionTransaction(sectionIdentifier: id, initialSnapshot: before, finalSnapshot: after))
        }
        let transaction = NSDiffableDataSourceTransaction(initialSnapshot: initial, finalSnapshot: final, sectionTransactions: sections)
        reorderingHandlers.willReorder?(transaction)
        _snapshot = final
        for t in sections { _sectionSnapshots[t.sectionIdentifier] = nil }
        reorderingHandlers.didReorder?(transaction)
    }
    @preconcurrency @MainActor open func indexTitles(for collectionView: UICollectionView) -> [String]? { nil }
    @preconcurrency @MainActor open func collectionView(_ collectionView: UICollectionView, indexPathForIndexTitle title: String, at index: Int) -> IndexPath {
        IndexPath(item: 0, section: index)
    }

    // MARK: @generated stubs begin UICollectionViewDiffableDataSource
    // MARK: @generated stubs end
}

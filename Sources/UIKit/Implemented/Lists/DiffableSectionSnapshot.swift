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

// MARK: - NSDiffableDataSourceSectionSnapshot

/// One section's items as a tree (an outline): root items, each with children, and which parents are
/// expanded. A collection view shows its `visibleItems`, the items whose ancestors are all expanded.
public struct NSDiffableDataSourceSectionSnapshot<ItemIdentifierType>: Sendable where ItemIdentifierType: Hashable, ItemIdentifierType: Sendable {
    private var _roots: [ItemIdentifierType] = []
    /// The roots as a set, so `contains` (checked for every item appended) doesn't scan them. Every change
    /// to `_roots` keeps it in step (not a `didSet`, which would rebuild it on each append).
    private var _rootSet = Set<ItemIdentifierType>()
    private var _children: [ItemIdentifierType: [ItemIdentifierType]] = [:]
    private var _parents: [ItemIdentifierType: ItemIdentifierType] = [:]
    private var _expanded = Set<ItemIdentifierType>()

    public init() {}

    public init(_ snapshot: NSDiffableDataSourceSectionSnapshot<ItemIdentifierType>) { self = snapshot }

    /// A flat snapshot of `items`, all roots.
    init(_flat items: [ItemIdentifierType]) {
        _roots = items
        _rootSet = Set(items)
    }

    // MARK: Reading

    /// Every item, depth first (parents before their children), expanded or not.
    public var items: [ItemIdentifierType] {
        var result: [ItemIdentifierType] = []
        func walk(_ list: [ItemIdentifierType]) { for i in list { result.append(i); walk(_children[i] ?? []) } }
        walk(_roots)
        return result
    }

    /// The items a collection view shows: those whose ancestors are all expanded.
    public var visibleItems: [ItemIdentifierType] {
        var result: [ItemIdentifierType] = []
        func walk(_ list: [ItemIdentifierType]) {
            for i in list {
                result.append(i)
                if _expanded.contains(i) { walk(_children[i] ?? []) }
            }
        }
        walk(_roots)
        return result
    }

    public var rootItems: [ItemIdentifierType] { _roots }

    public var expandedItems: [ItemIdentifierType] { items.filter { _expanded.contains($0) } }

    public func contains(_ item: ItemIdentifierType) -> Bool { _parents[item] != nil || _rootSet.contains(item) }

    public func index(of item: ItemIdentifierType) -> Int? { items.firstIndex(of: item) }

    public func isExpanded(_ item: ItemIdentifierType) -> Bool { _expanded.contains(item) }

    public func isVisible(_ item: ItemIdentifierType) -> Bool {
        guard contains(item) else { return false }
        var current = item
        while let p = _parents[current] {
            if !_expanded.contains(p) { return false }
            current = p
        }
        return true
    }

    public func level(of item: ItemIdentifierType) -> Int {
        var level = 0, current = item
        while let p = _parents[current] { level += 1; current = p }
        return level
    }

    public func parent(of child: ItemIdentifierType) -> ItemIdentifierType? { _parents[child] }

    func _hasChildren(_ item: ItemIdentifierType) -> Bool { !(_children[item] ?? []).isEmpty }

    /// The subtree under `parent` (its children as roots), or with `parent` itself as the one root.
    public func snapshot(of parent: ItemIdentifierType, includingParent: Bool = false) -> NSDiffableDataSourceSectionSnapshot<ItemIdentifierType> {
        precondition(contains(parent), "UIKit: parent item \(parent) isn't in the section snapshot")
        var result = NSDiffableDataSourceSectionSnapshot()
        if includingParent {
            result._roots = [parent]
            result._rootSet = [parent]
            result._copySubtree(of: parent, from: self)
            if _expanded.contains(parent) { result._expanded.insert(parent) }
        } else {
            result._roots = _children[parent] ?? []
            result._rootSet = Set(result._roots)
            for child in result._roots { result._copySubtree(of: child, from: self); if _expanded.contains(child) { result._expanded.insert(child) } }
        }
        return result
    }

    private mutating func _copySubtree(of item: ItemIdentifierType, from source: NSDiffableDataSourceSectionSnapshot) {
        guard let children = source._children[item], !children.isEmpty else { return }
        _children[item] = children
        for c in children {
            _parents[c] = item
            if source._expanded.contains(c) { _expanded.insert(c) }
            _copySubtree(of: c, from: source)
        }
    }

    /// The snapshot as indented lines, `+` marking expanded parents and `-` collapsed ones.
    public func visualDescription() -> String {
        var lines = ["<NSDiffableDataSourceSectionSnapshot: \(items.count) items>"]
        func walk(_ list: [ItemIdentifierType], _ depth: Int) {
            for i in list {
                let mark = _hasChildren(i) ? (_expanded.contains(i) ? "+ " : "- ") : "  "
                lines.append(String(repeating: "  ", count: depth) + mark + "\(i)")
                walk(_children[i] ?? [], depth + 1)
            }
        }
        walk(_roots, 0)
        return lines.joined(separator: "\n")
    }

    // MARK: Changing

    private func _checkNew(_ items: [ItemIdentifierType]) {
        var seen = Set<ItemIdentifierType>()
        for i in items { precondition(!contains(i) && seen.insert(i).inserted, "UIKit: item \(i) is already in the section snapshot") }
    }

    public mutating func append(_ items: [ItemIdentifierType], to parent: ItemIdentifierType? = nil) {
        _checkNew(items)
        if let parent {
            precondition(contains(parent), "UIKit: parent item \(parent) isn't in the section snapshot")
            _children[parent, default: []].append(contentsOf: items)
            for i in items { _parents[i] = parent }
        } else {
            _roots.append(contentsOf: items)
            _rootSet.formUnion(items)
        }
    }

    /// Inserts `items` as siblings of `item`, at `offset` (0 before it, 1 after it).
    private mutating func _insert(_ items: [ItemIdentifierType], at item: ItemIdentifierType, offset: Int) {
        _checkNew(items)
        if let p = _parents[item] {
            var siblings = _children[p] ?? []
            guard let i = siblings.firstIndex(of: item) else { return }
            siblings.insert(contentsOf: items, at: i + offset)
            _children[p] = siblings
            for n in items { _parents[n] = p }
        } else {
            guard let i = _roots.firstIndex(of: item) else { preconditionFailure("UIKit: item \(item) isn't in the section snapshot") }
            _roots.insert(contentsOf: items, at: i + offset)
            _rootSet.formUnion(items)
        }
    }

    public mutating func insert(_ items: [ItemIdentifierType], before item: ItemIdentifierType) { _insert(items, at: item, offset: 0) }
    public mutating func insert(_ items: [ItemIdentifierType], after item: ItemIdentifierType) { _insert(items, at: item, offset: 1) }

    private mutating func _merge(_ snapshot: NSDiffableDataSourceSectionSnapshot) {
        for (p, c) in snapshot._children { _children[p] = c }
        for (c, p) in snapshot._parents { _parents[c] = p }
        _expanded.formUnion(snapshot._expanded)
    }

    public mutating func insert(_ snapshot: NSDiffableDataSourceSectionSnapshot<ItemIdentifierType>, before item: ItemIdentifierType) {
        _insert(snapshot._roots, at: item, offset: 0)
        _merge(snapshot)
    }

    public mutating func insert(_ snapshot: NSDiffableDataSourceSectionSnapshot<ItemIdentifierType>, after item: ItemIdentifierType) {
        _insert(snapshot._roots, at: item, offset: 1)
        _merge(snapshot)
    }

    /// Deletes the items and everything under them.
    public mutating func delete(_ items: [ItemIdentifierType]) {
        for item in items where contains(item) {
            _removeSubtree(of: item)
            if let p = _parents.removeValue(forKey: item) { _children[p]?.removeAll { $0 == item } } else { _roots.removeAll { $0 == item }; _rootSet.remove(item) }
            _expanded.remove(item)
        }
    }

    private mutating func _removeSubtree(of item: ItemIdentifierType) {
        guard let children = _children.removeValue(forKey: item) else { return }
        for c in children {
            _removeSubtree(of: c)
            _parents[c] = nil
            _expanded.remove(c)
        }
    }

    public mutating func deleteAll() {
        _roots = []
        _rootSet = []
        _children = [:]
        _parents = [:]
        _expanded = []
    }

    public mutating func expand(_ items: [ItemIdentifierType]) { for i in items where contains(i) { _expanded.insert(i) } }
    public mutating func collapse(_ items: [ItemIdentifierType]) { for i in items { _expanded.remove(i) } }

    /// Replaces `parent`'s children with `snapshot`'s items.
    public mutating func replace(childrenOf parent: ItemIdentifierType, using snapshot: NSDiffableDataSourceSectionSnapshot<ItemIdentifierType>) {
        precondition(contains(parent), "UIKit: parent item \(parent) isn't in the section snapshot")
        _removeSubtree(of: parent)
        _children[parent] = snapshot._roots
        for r in snapshot._roots { _parents[r] = parent }
        _merge(snapshot)
    }
}

// MARK: - Transactions

/// A reorder's change to one section.
public struct NSDiffableDataSourceSectionTransaction<SectionIdentifierType, ItemIdentifierType>: Sendable
    where SectionIdentifierType: Hashable, SectionIdentifierType: Sendable, ItemIdentifierType: Hashable, ItemIdentifierType: Sendable {
    public let sectionIdentifier: SectionIdentifierType
    public let initialSnapshot: NSDiffableDataSourceSectionSnapshot<ItemIdentifierType>
    public let finalSnapshot: NSDiffableDataSourceSectionSnapshot<ItemIdentifierType>
    public var difference: CollectionDifference<ItemIdentifierType> { finalSnapshot.items.difference(from: initialSnapshot.items) }
}

/// A reorder's change to the data source's snapshot, passed to `ReorderingHandlers`.
public struct NSDiffableDataSourceTransaction<SectionIdentifierType, ItemIdentifierType>: Sendable
    where SectionIdentifierType: Hashable, SectionIdentifierType: Sendable, ItemIdentifierType: Hashable, ItemIdentifierType: Sendable {
    public let initialSnapshot: NSDiffableDataSourceSnapshot<SectionIdentifierType, ItemIdentifierType>
    public let finalSnapshot: NSDiffableDataSourceSnapshot<SectionIdentifierType, ItemIdentifierType>
    public let sectionTransactions: [NSDiffableDataSourceSectionTransaction<SectionIdentifierType, ItemIdentifierType>]
    public var difference: CollectionDifference<ItemIdentifierType> { finalSnapshot.itemIdentifiers.difference(from: initialSnapshot.itemIdentifiers) }
}

// MARK: - Handlers

extension UICollectionViewDiffableDataSource {
    /// What the data source asks before and tells after the user reorders items.
    public struct ReorderingHandlers {
        public var canReorderItem: ((ItemIdentifierType) -> Bool)?
        public var willReorder: ((NSDiffableDataSourceTransaction<SectionIdentifierType, ItemIdentifierType>) -> Void)?
        public var didReorder: ((NSDiffableDataSourceTransaction<SectionIdentifierType, ItemIdentifierType>) -> Void)?
        public init() {}
    }

    /// What the data source asks before and tells as the user expands or collapses outline items.
    public struct SectionSnapshotHandlers<ItemIdentifierType> where ItemIdentifierType: Hashable, ItemIdentifierType: Sendable {
        public var shouldExpandItem: ((ItemIdentifierType) -> Bool)?
        public var willExpandItem: ((ItemIdentifierType) -> Void)?
        public var shouldCollapseItem: ((ItemIdentifierType) -> Bool)?
        public var willCollapseItem: ((ItemIdentifierType) -> Void)?
        public var snapshotForExpandingParent: ((ItemIdentifierType, NSDiffableDataSourceSectionSnapshot<ItemIdentifierType>) -> NSDiffableDataSourceSectionSnapshot<ItemIdentifierType>)?
        public init() {}
    }
}

import Foundation

/// How an object or section changed in a fetched results controller.
public enum NSFetchedResultsChangeType: UInt, @unchecked Sendable {
    case insert = 1
    case delete = 2
    case move = 3
    case update = 4
}

/// A section of a fetched results controller.
public protocol NSFetchedResultsSectionInfo {
    var name: String { get }
    var indexTitle: String? { get }
    var numberOfObjects: Int { get }
    var objects: [Any]? { get }
}

/// What a fetched results controller tells about changes to its results.
///
/// Differs from iOS: the methods aren't optional requirements; each has an empty default, and the controller
/// calls all of them, the per-object ones as well as `controller(_:didChangeContentWith:)`.
public protocol NSFetchedResultsControllerDelegate: NSObjectProtocol {
    func controllerWillChangeContent(_ controller: NSFetchedResultsController<NSFetchRequestResult>)
    func controller(_ controller: NSFetchedResultsController<NSFetchRequestResult>, didChange anObject: Any, at indexPath: IndexPath?, for type: NSFetchedResultsChangeType, newIndexPath: IndexPath?)
    func controller(_ controller: NSFetchedResultsController<NSFetchRequestResult>, didChange sectionInfo: any NSFetchedResultsSectionInfo, atSectionIndex sectionIndex: Int, for type: NSFetchedResultsChangeType)
    func controllerDidChangeContent(_ controller: NSFetchedResultsController<NSFetchRequestResult>)
    func controller(_ controller: NSFetchedResultsController<NSFetchRequestResult>, didChangeContentWith diff: CollectionDifference<NSManagedObjectID>)
    func controller(_ controller: NSFetchedResultsController<NSFetchRequestResult>, sectionIndexTitleForSectionName sectionName: String) -> String?
}

extension NSFetchedResultsControllerDelegate {
    public func controllerWillChangeContent(_ controller: NSFetchedResultsController<NSFetchRequestResult>) {}
    public func controller(_ controller: NSFetchedResultsController<NSFetchRequestResult>, didChange anObject: Any, at indexPath: IndexPath?, for type: NSFetchedResultsChangeType, newIndexPath: IndexPath?) {}
    public func controller(_ controller: NSFetchedResultsController<NSFetchRequestResult>, didChange sectionInfo: any NSFetchedResultsSectionInfo, atSectionIndex sectionIndex: Int, for type: NSFetchedResultsChangeType) {}
    public func controllerDidChangeContent(_ controller: NSFetchedResultsController<NSFetchRequestResult>) {}
    public func controller(_ controller: NSFetchedResultsController<NSFetchRequestResult>, didChangeContentWith diff: CollectionDifference<NSManagedObjectID>) {}
    /// Without its own, the controller's `sectionIndexTitle(forSectionName:)`, which a subclass can override.
    public func controller(_ controller: NSFetchedResultsController<NSFetchRequestResult>, sectionIndexTitleForSectionName sectionName: String) -> String? {
        controller.sectionIndexTitle(forSectionName: sectionName)
    }
}

/// The results of a fetch request kept up to date as its context changes, grouped into sections by a key path,
/// for driving a table or collection view.
open class NSFetchedResultsController<ResultType: NSFetchRequestResult>: NSObject {
    private struct Section: NSFetchedResultsSectionInfo {
        var name: String
        var indexTitle: String?
        var items: [ResultType]
        var numberOfObjects: Int { items.count }
        var objects: [Any]? { items.map { $0 as Any } }
    }

    private let _request: NSFetchRequest<ResultType>
    private let _context: NSManagedObjectContext
    private let _sectionNameKeyPath: String?
    private let _cacheName: String?
    private var _sections: [Section]?
    private var _observer: NSObjectProtocol?

    public init(fetchRequest: NSFetchRequest<ResultType>, managedObjectContext context: NSManagedObjectContext, sectionNameKeyPath: String?, cacheName name: String?) {
        _request = fetchRequest
        _context = context
        _sectionNameKeyPath = sectionNameKeyPath
        _cacheName = name
        super.init()
    }

    deinit {
        if let _observer { NotificationCenter.default.removeObserver(_observer) }
    }

    /// Results aren't cached between launches here, so there's nothing to delete.
    open class func deleteCache(withName name: String?) {}

    open var fetchRequest: NSFetchRequest<ResultType> { _request }
    open var managedObjectContext: NSManagedObjectContext { _context }
    open var sectionNameKeyPath: String? { _sectionNameKeyPath }
    open var cacheName: String? { _cacheName }

    /// Set a delegate to hear about changes; without one the results still update.
    open weak var delegate: (any NSFetchedResultsControllerDelegate)? {
        didSet { _observe() }
    }

    open var fetchedObjects: [ResultType]? { _sections.map { $0.flatMap(\.items) } }

    open var sections: [any NSFetchedResultsSectionInfo]? { _sections }

    open var sectionIndexTitles: [String] {
        (_sections ?? []).compactMap(\.indexTitle).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
    }

    /// Runs the fetch and starts following the context's changes.
    open func performFetch() throws {
        if _request.sortDescriptors == nil {
            throw _CDErrors.store(.coreData, "A fetched results controller's request needs sort descriptors")
        }
        _sections = try _fetchSections()
        _observe()
    }

    open func object(at indexPath: IndexPath) -> ResultType {
        guard indexPath.count == 2, let sections = _sections, indexPath[0] < sections.count,
              indexPath[1] < sections[indexPath[0]].items.count else {
            preconditionFailure("No object at \(indexPath)")
        }
        return sections[indexPath[0]].items[indexPath[1]]
    }

    open func indexPath(forObject object: ResultType) -> IndexPath? {
        for (s, section) in (_sections ?? []).enumerated() {
            if let row = section.items.firstIndex(where: { $0 === object }) { return IndexPath(indexes: [s, row]) }
        }
        return nil
    }

    open func sectionIndexTitle(forSectionName sectionName: String) -> String? {
        sectionName.first.map { String($0).uppercased() }
    }

    open func section(forSectionIndexTitle title: String, at sectionIndex: Int) -> Int {
        (_sections ?? []).firstIndex { $0.indexTitle == title } ?? sectionIndex
    }

    private func _fetchSections() throws -> [Section] {
        let objects = try _context.fetch(_request)
        guard let keyPath = _sectionNameKeyPath else {
            return [Section(name: "", indexTitle: nil, items: objects)]
        }
        var sections: [Section] = []
        let path = _PredicateKeyPath.components(keyPath)
        for object in objects {
            let value = _PredicateKeyPath.value(of: object, path: path)
            let name = value.map { "\($0)" } ?? ""
            if sections.last?.name == name {
                sections[sections.count - 1].items.append(object)
            } else {
                let title: String?
                if let delegate, let controller = _erasedSelf {
                    title = delegate.controller(controller, sectionIndexTitleForSectionName: name)
                } else {
                    title = sectionIndexTitle(forSectionName: name)
                }
                sections.append(Section(name: name, indexTitle: title, items: [object]))
            }
        }
        return sections
    }

    private var _erasedSelf: NSFetchedResultsController<NSFetchRequestResult>? {
        unsafeBitCast(self, to: NSFetchedResultsController<NSFetchRequestResult>.self)
    }

    private func _observe() {
        guard _observer == nil, _sections != nil else { return }
        _observer = NotificationCenter.default.addObserver(forName: .NSManagedObjectContextObjectsDidChange, object: _context, queue: nil) { [weak self] notification in
            self?._contextDidChange(notification)
        }
    }

    private func _contextDidChange(_ notification: Notification) {
        guard let old = _sections, let new = try? _fetchSections() else { return }
        let info = notification.userInfo ?? [:]
        var changed = Set<ObjectIdentifier>()
        for key in [NSUpdatedObjectsKey, NSRefreshedObjectsKey] {
            for object in (info[key] as? Set<NSManagedObject>) ?? [] { changed.insert(ObjectIdentifier(object)) }
        }
        _sections = new
        guard let delegate, let controller = _erasedSelf else { return }
        let oldNames = old.map(\.name), newNames = new.map(\.name)
        func paths(_ sections: [Section]) -> [ObjectIdentifier: IndexPath] {
            var result: [ObjectIdentifier: IndexPath] = [:]
            for (s, section) in sections.enumerated() {
                for (r, item) in section.items.enumerated() { result[ObjectIdentifier(item)] = IndexPath(indexes: [s, r]) }
            }
            return result
        }
        let before = paths(old), after = paths(new)
        let sectionsChanged = oldNames != newNames
        let objectsChanged = before.keys.sorted { before[$0]! < before[$1]! }.map { $0 } != after.keys.sorted { after[$0]! < after[$1]! }.map { $0 }
        let updates = changed.filter { before[$0] != nil && after[$0] != nil }
        guard sectionsChanged || objectsChanged || !updates.isEmpty else { return }

        delegate.controllerWillChangeContent(controller)
        for (index, section) in old.enumerated().reversed() where !newNames.contains(section.name) {
            delegate.controller(controller, didChange: section, atSectionIndex: index, for: .delete)
        }
        for (index, section) in new.enumerated() where !oldNames.contains(section.name) {
            delegate.controller(controller, didChange: section, atSectionIndex: index, for: .insert)
        }
        let objects = Dictionary(new.flatMap(\.items).map { (ObjectIdentifier($0), $0 as Any) }, uniquingKeysWith: { a, _ in a })
            .merging(old.flatMap(\.items).map { (ObjectIdentifier($0), $0 as Any) }, uniquingKeysWith: { a, _ in a })
        for (id, path) in before.sorted(by: { $0.value > $1.value }) where after[id] == nil {
            delegate.controller(controller, didChange: objects[id]!, at: path, for: .delete, newIndexPath: nil)
        }
        for (id, path) in after.sorted(by: { $0.value < $1.value }) where before[id] == nil {
            delegate.controller(controller, didChange: objects[id]!, at: nil, for: .insert, newIndexPath: path)
        }
        let oldOrder = old.flatMap(\.items).map(ObjectIdentifier.init).filter { after[$0] != nil }
        let newOrder = new.flatMap(\.items).map(ObjectIdentifier.init).filter { before[$0] != nil }
        let moved = Set(newOrder.difference(from: oldOrder).insertions.compactMap { change -> ObjectIdentifier? in
            if case .insert(_, let element, _) = change { return element }
            return nil
        })
        for (id, path) in after.sorted(by: { $0.value < $1.value }) {
            guard let oldPath = before[id] else { continue }
            if moved.contains(id) || (sectionsChanged && oldNames[oldPath[0]] != newNames[path[0]]) {
                delegate.controller(controller, didChange: objects[id]!, at: oldPath, for: .move, newIndexPath: path)
            } else if updates.contains(id) {
                delegate.controller(controller, didChange: objects[id]!, at: oldPath, for: .update, newIndexPath: path)
            }
        }
        let oldIDs = old.flatMap(\.items).compactMap { ($0 as? NSManagedObject)?.objectID ?? ($0 as? NSManagedObjectID) }
        let newIDs = new.flatMap(\.items).compactMap { ($0 as? NSManagedObject)?.objectID ?? ($0 as? NSManagedObjectID) }
        delegate.controller(controller, didChangeContentWith: newIDs.difference(from: oldIDs))
        delegate.controllerDidChangeContent(controller)
    }
}

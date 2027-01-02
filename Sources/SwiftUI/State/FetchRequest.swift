// @FetchRequest and @SectionedFetchRequest: Core Data fetches that keep a view up to date as the context in its
// environment (`managedObjectContext`) changes.
import Combine
import CoreData
import Foundation
import UIKitFoundationShims

private struct _ManagedObjectContextKey: EnvironmentKey {
    /// A context with no store, as iOS gives a view whose environment has none: fetches find nothing.
    nonisolated(unsafe) static let fallback = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
    static var defaultValue: NSManagedObjectContext { fallback }
}

extension EnvironmentValues {
    /// The Core Data context that `@FetchRequest` and `@SectionedFetchRequest` fetch from. Set it with
    /// `.environment(\.managedObjectContext, container.viewContext)`.
    public var managedObjectContext: NSManagedObjectContext {
        get { self[_ManagedObjectContextKey.self] }
        set { self[_ManagedObjectContextKey.self] = newValue }
    }
}

// MARK: The fetch behind a property

/// What a fetch request property fetches: the request; the `SortDescriptor`s its sort descriptors were made from,
/// if they were, so they can be read back; and for a sectioned fetch, the key path that groups the results.
struct _FetchSpec<Result: NSFetchRequestResult> {
    var request: NSFetchRequest<Result>
    var sortDescriptors: [AnyHashable]?
    var sectionIdentifier: AnyKeyPath?

    /// A request for `type`'s entity, found when the request runs if no context has used the class yet.
    static func entityRequest(_ type: NSManagedObject.Type, _ sortDescriptors: [NSSortDescriptor], _ predicate: NSPredicate?) -> NSFetchRequest<Result> {
        let base = type.fetchRequest()
        let request: NSFetchRequest<Result>
        if let entity = base.entity {
            request = NSFetchRequest<Result>()
            request.entity = entity
        } else {
            request = NSFetchRequest<Result>(entityName: base.entityName ?? String(describing: type))
        }
        request.sortDescriptors = sortDescriptors
        request.predicate = predicate
        return request
    }

    static func entityRequest(_ entity: NSEntityDescription, _ sortDescriptors: [NSSortDescriptor], _ predicate: NSPredicate?) -> NSFetchRequest<Result> {
        let request = NSFetchRequest<Result>()
        request.entity = entity
        request.sortDescriptors = sortDescriptors
        request.predicate = predicate
        return request
    }

    /// A copy with these sort descriptors and predicate. The `SortDescriptor`s are kept only if `sortDescriptors`
    /// are the ones made from them.
    func with(sortDescriptors: [NSSortDescriptor], values: [AnyHashable]?, predicate: NSPredicate?) -> _FetchSpec {
        let copy = request.copy() as? NSFetchRequest<Result> ?? request
        copy.sortDescriptors = sortDescriptors
        copy.predicate = predicate
        var spec = self
        spec.request = copy
        spec.sortDescriptors = values.flatMap { $0.count == sortDescriptors.count ? $0 : nil }
        return spec
    }

    func sortDescriptorValues<Compared>(_: Compared.Type = Compared.self) -> [SortDescriptor<Compared>] {
        (sortDescriptors?.compactMap { $0.base as? SortDescriptor<Compared> }) ?? []
    }

    /// Whether `other` fetches the same, as iOS compares requests: predicates and sort descriptors made from the
    /// same format, key or `SortDescriptor` count as the same; ones made from closures only if they're the same object.
    func isSame(as other: _FetchSpec) -> Bool {
        let a = request, b = other.request
        if a === b { return sectionIdentifier == other.sectionIdentifier }
        guard a.entityName == b.entityName, a.entity === b.entity, a.fetchLimit == b.fetchLimit, a.fetchOffset == b.fetchOffset,
              a.fetchBatchSize == b.fetchBatchSize, sectionIdentifier == other.sectionIdentifier,
              Self.same(a.predicate, b.predicate) else { return false }
        if let x = sortDescriptors, let y = other.sortDescriptors { return x == y }
        let s = a.sortDescriptors ?? [], t = b.sortDescriptors ?? []
        return s.count == t.count && zip(s, t).allSatisfy { Self.same($0, $1) }
    }

    private static func same(_ a: AnyObject?, _ b: AnyObject?) -> Bool {
        switch (a, b) {
        case (nil, nil): return true
        case let (x?, y?):
            if x === y { return true }
            guard let o = _ShimOrigins.origin(of: x) else { return false }
            return o == _ShimOrigins.origin(of: y)
        default: return false
        }
    }
}

/// A sort descriptor that sorts as `descriptor` does.
func _nsSortDescriptor<Compared>(_ descriptor: SortDescriptor<Compared>) -> NSSortDescriptor {
    NSSortDescriptor(keyPath: \NSObject.self, ascending: true) { a, b in
        guard let a = a as? Compared, let b = b as? Compared else { return .orderedSame }
        return descriptor.compare(a, b)
    }
}

/// The fetch a fetch request property shows, kept by the view's node: it runs the request against the context,
/// again whenever the context's objects change, and tells the view.
@MainActor final class _FetchController<Result: NSFetchRequestResult>: ObservableObject {
    let objectWillChange = ObservableObjectPublisher()
    private(set) var spec: _FetchSpec<Result>
    /// The configuration the view last gave in its initializer.
    private var initialSpec: _FetchSpec<Result>
    private(set) var context: NSManagedObjectContext?
    private var cached: [Result]?
    nonisolated(unsafe) private var observer: NSObjectProtocol?

    init(spec: _FetchSpec<Result>) {
        self.spec = spec
        initialSpec = spec
    }

    deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
    }

    var objects: [Result] {
        if let cached { return cached }
        var fetched: [Result] = []
        if let context, spec.request.entityName != nil || spec.request.entity != nil {
            do {
                fetched = try context.fetch(spec.request)
            } catch {
                print("SwiftUI: a fetch request property's fetch failed: \(error)")
            }
        }
        cached = fetched
        return fetched
    }

    func attach(_ context: NSManagedObjectContext) {
        guard context !== self.context else { return }
        if let observer { NotificationCenter.default.removeObserver(observer) }
        self.context = context
        cached = nil
        observer = NotificationCenter.default.addObserver(forName: .NSManagedObjectContextObjectsDidChange, object: context, queue: nil) { [weak self] _ in
            Graph.onMain { self?.contextChanged() }
        }
    }

    /// The objects changed, so fetch again when they're next read. Objects also change in place, so the view
    /// updates even when the same objects would come back.
    private func contextChanged() {
        guard cached != nil else { return }
        cached = nil
        objectWillChange.send()
    }

    /// Uses `spec` from now on, fetching again.
    func setSpec(_ spec: _FetchSpec<Result>) {
        self.spec = spec
        cached = nil
        objectWillChange.send()
    }

    /// The configuration from the view's initializer, each time its parent makes the view again. As on iOS, it
    /// replaces changes made through the property only when it differs from the one the initializer gave before.
    func reinit(with spec: _FetchSpec<Result>) {
        defer { initialSpec = spec }
        guard !spec.isSame(as: initialSpec) else { return }
        setSpec(spec)
    }
}

/// A fetch request property's link to the controller its view's node keeps.
@MainActor final class _FetchBox<Result: NSFetchRequestResult> {
    let spec: _FetchSpec<Result>
    var controller: _FetchController<Result>?
    init(spec: _FetchSpec<Result>) { self.spec = spec }

    /// The node's controller, or the box's own when the property isn't in a shown view.
    var current: _FetchController<Result> {
        if let controller { return controller }
        let made = _FetchController(spec: spec)
        made.attach(EnvironmentValues().managedObjectContext)
        controller = made
        return made
    }

    func install(in node: ViewNode, key: String) {
        let controller: _FetchController<Result>
        if let stored = node.storage[key] as? _FetchController<Result> {
            controller = stored
            if self.controller !== stored { stored.reinit(with: spec) }
        } else {
            controller = self.controller ?? _FetchController(spec: spec)
            node.storage[key] = controller
        }
        self.controller = controller
        controller.attach(node.environment.managedObjectContext)
        node.watch(controller, key: key)
    }
}

// MARK: @FetchRequest

/// Fetches Core Data objects from the environment's `managedObjectContext`, and updates the view when they change.
///
///     @FetchRequest(sortDescriptors: [SortDescriptor(\.name)]) private var items: FetchedResults<Item>
///
/// Differs from iOS: changes aren't animated, as AndroidKit doesn't animate SwiftUI's changes.
@MainActor @preconcurrency @propertyWrapper
public struct FetchRequest<Result: NSFetchRequestResult>: DynamicProperty {
    /// What the request fetches, which `$property` reads and changes.
    @MainActor @preconcurrency public struct Configuration {
        public var nsSortDescriptors: [NSSortDescriptor]
        public var nsPredicate: NSPredicate?
        var sortDescriptorValues: [AnyHashable]?
    }

    let box: _FetchBox<Result>

    init(spec: _FetchSpec<Result>) { box = _FetchBox(spec: spec) }

    @available(*, unavailable, message: "Give the request to fetch")
    public init() { fatalError("FetchRequest.init()") }

    public init(entity: NSEntityDescription, sortDescriptors: [NSSortDescriptor], predicate: NSPredicate? = nil, animation: Animation? = nil) {
        self.init(spec: _FetchSpec(request: _FetchSpec.entityRequest(entity, sortDescriptors, predicate)))
    }

    public init(fetchRequest: NSFetchRequest<Result>, animation: Animation? = nil) {
        self.init(spec: _FetchSpec(request: fetchRequest))
    }

    public init(fetchRequest: NSFetchRequest<Result>, transaction: Transaction) {
        self.init(spec: _FetchSpec(request: fetchRequest))
    }

    public var wrappedValue: FetchedResults<Result> { FetchedResults(controller: box.current) }

    public var projectedValue: Binding<Configuration> {
        let controller = box.current
        return Binding(
            get: {
                Configuration(nsSortDescriptors: controller.spec.request.sortDescriptors ?? [], nsPredicate: controller.spec.request.predicate,
                              sortDescriptorValues: controller.spec.sortDescriptors)
            },
            set: {
                controller.setSpec(controller.spec.with(sortDescriptors: $0.nsSortDescriptors, values: $0.sortDescriptorValues, predicate: $0.nsPredicate))
            }
        )
    }

    public mutating func update() {}
}

extension FetchRequest: _NodeInstallable {
    func _install(in node: ViewNode, key: String) { box.install(in: node, key: key) }
}

extension FetchRequest where Result: NSManagedObject {
    /// Fetches objects of `Result`'s entity.
    public init(sortDescriptors: [NSSortDescriptor], predicate: NSPredicate? = nil, animation: Animation? = nil) {
        self.init(spec: _FetchSpec(request: _FetchSpec.entityRequest(Result.self, sortDescriptors, predicate)))
    }

    /// Fetches objects of `Result`'s entity, sorted by `sortDescriptors`.
    public init(sortDescriptors: [SortDescriptor<Result>], predicate: NSPredicate? = nil, animation: Animation? = nil) {
        let request = _FetchSpec<Result>.entityRequest(Result.self, sortDescriptors.map(_nsSortDescriptor), predicate)
        self.init(spec: _FetchSpec(request: request, sortDescriptors: sortDescriptors))
    }
}

extension FetchRequest.Configuration where Result: NSManagedObject {
    /// The sort descriptors, as `SortDescriptor`s.
    ///
    /// Differs from iOS: sort descriptors made as `NSSortDescriptor`s can't be read back as `SortDescriptor`s
    /// (Android's Foundation has no key-value coding), so then this is empty.
    public var sortDescriptors: [SortDescriptor<Result>] {
        get { (sortDescriptorValues?.compactMap { $0.base as? SortDescriptor<Result> }) ?? [] }
        set {
            nsSortDescriptors = newValue.map(_nsSortDescriptor)
            sortDescriptorValues = newValue
        }
    }
}

/// The objects a `@FetchRequest` fetched, in order. Changing its sort descriptors or predicate fetches again.
@MainActor @preconcurrency
public struct FetchedResults<Result: NSFetchRequestResult>: RandomAccessCollection {
    public typealias Element = Result
    public typealias Index = Int
    public typealias Indices = Range<Int>
    public typealias Iterator = IndexingIterator<FetchedResults<Result>>
    public typealias SubSequence = Slice<FetchedResults<Result>>

    let controller: _FetchController<Result>
    nonisolated(unsafe) private let objects: [Result]

    init(controller: _FetchController<Result>) {
        self.controller = controller
        objects = controller.objects
    }

    nonisolated public var startIndex: Int { 0 }
    public var endIndex: Int { objects.count }
    public subscript(position: Int) -> Result { objects[position] }

    public var nsSortDescriptors: [NSSortDescriptor] {
        get { controller.spec.request.sortDescriptors ?? [] }
        nonmutating set { controller.setSpec(controller.spec.with(sortDescriptors: newValue, values: nil, predicate: nsPredicate)) }
    }

    public var nsPredicate: NSPredicate? {
        get { controller.spec.request.predicate }
        nonmutating set {
            controller.setSpec(controller.spec.with(sortDescriptors: nsSortDescriptors, values: controller.spec.sortDescriptors, predicate: newValue))
        }
    }
}

extension FetchedResults where Result: NSManagedObject {
    /// The sort descriptors, as `SortDescriptor`s (see `FetchRequest.Configuration.sortDescriptors`).
    public var sortDescriptors: [SortDescriptor<Result>] {
        get { controller.spec.sortDescriptorValues() }
        nonmutating set {
            controller.setSpec(controller.spec.with(sortDescriptors: newValue.map(_nsSortDescriptor), values: newValue, predicate: nsPredicate))
        }
    }
}

// MARK: @SectionedFetchRequest

/// Fetches Core Data objects from the environment's `managedObjectContext`, grouped into sections by a key path of
/// theirs, and updates the view when they change. As on iOS, a section is a run of neighbouring objects with the
/// same identifier, so sort by it first.
///
/// Differs from iOS: changes aren't animated.
@MainActor @preconcurrency @propertyWrapper
public struct SectionedFetchRequest<SectionIdentifier: Hashable, Result: NSFetchRequestResult>: DynamicProperty {
    /// What the request fetches and how it groups the results, which `$property` reads and changes.
    public struct Configuration {
        public var sectionIdentifier: KeyPath<Result, SectionIdentifier>
        public var nsSortDescriptors: [NSSortDescriptor]
        public var nsPredicate: NSPredicate?
        var sortDescriptorValues: [AnyHashable]?
    }

    let box: _FetchBox<Result>

    init(request: NSFetchRequest<Result>, sortDescriptors: [AnyHashable]? = nil, sectionIdentifier: KeyPath<Result, SectionIdentifier>) {
        box = _FetchBox(spec: _FetchSpec(request: request, sortDescriptors: sortDescriptors, sectionIdentifier: sectionIdentifier))
    }

    @available(*, unavailable, message: "Give the request to fetch and the key path to group by")
    public init() { fatalError("SectionedFetchRequest.init()") }

    public init(entity: NSEntityDescription, sectionIdentifier: KeyPath<Result, SectionIdentifier>, sortDescriptors: [NSSortDescriptor],
                predicate: NSPredicate? = nil, animation: Animation? = nil) {
        self.init(request: _FetchSpec.entityRequest(entity, sortDescriptors, predicate), sectionIdentifier: sectionIdentifier)
    }

    public init(fetchRequest: NSFetchRequest<Result>, sectionIdentifier: KeyPath<Result, SectionIdentifier>, animation: Animation? = nil) {
        self.init(request: fetchRequest, sectionIdentifier: sectionIdentifier)
    }

    public init(fetchRequest: NSFetchRequest<Result>, sectionIdentifier: KeyPath<Result, SectionIdentifier>, transaction: Transaction) {
        self.init(request: fetchRequest, sectionIdentifier: sectionIdentifier)
    }

    public var wrappedValue: SectionedFetchResults<SectionIdentifier, Result> { SectionedFetchResults(controller: box.current) }

    public var projectedValue: Binding<Configuration> {
        let controller = box.current
        return Binding(
            get: {
                let spec = controller.spec
                return Configuration(sectionIdentifier: spec.sectionIdentifier as! KeyPath<Result, SectionIdentifier>,
                                     nsSortDescriptors: spec.request.sortDescriptors ?? [], nsPredicate: spec.request.predicate,
                                     sortDescriptorValues: spec.sortDescriptors)
            },
            set: {
                var spec = controller.spec.with(sortDescriptors: $0.nsSortDescriptors, values: $0.sortDescriptorValues, predicate: $0.nsPredicate)
                spec.sectionIdentifier = $0.sectionIdentifier
                controller.setSpec(spec)
            }
        )
    }

    public func update() {}
}

extension SectionedFetchRequest: _NodeInstallable {
    func _install(in node: ViewNode, key: String) { box.install(in: node, key: key) }
}

extension SectionedFetchRequest where Result: NSManagedObject {
    /// Fetches objects of `Result`'s entity, grouped by `sectionIdentifier`.
    public init(sectionIdentifier: KeyPath<Result, SectionIdentifier>, sortDescriptors: [NSSortDescriptor], predicate: NSPredicate? = nil,
                animation: Animation? = nil) {
        self.init(request: _FetchSpec.entityRequest(Result.self, sortDescriptors, predicate), sectionIdentifier: sectionIdentifier)
    }

    /// Fetches objects of `Result`'s entity, sorted by `sortDescriptors` and grouped by `sectionIdentifier`.
    public init(sectionIdentifier: KeyPath<Result, SectionIdentifier>, sortDescriptors: [SortDescriptor<Result>], predicate: NSPredicate? = nil,
                animation: Animation? = nil) {
        self.init(request: _FetchSpec.entityRequest(Result.self, sortDescriptors.map(_nsSortDescriptor), predicate),
                  sortDescriptors: sortDescriptors, sectionIdentifier: sectionIdentifier)
    }
}

extension SectionedFetchRequest.Configuration where Result: NSManagedObject {
    /// The sort descriptors, as `SortDescriptor`s (see `FetchRequest.Configuration.sortDescriptors`).
    public var sortDescriptors: [SortDescriptor<Result>] {
        get { (sortDescriptorValues?.compactMap { $0.base as? SortDescriptor<Result> }) ?? [] }
        set {
            nsSortDescriptors = newValue.map(_nsSortDescriptor)
            sortDescriptorValues = newValue
        }
    }
}

/// The objects a `@SectionedFetchRequest` fetched, as sections: runs of neighbouring objects with the same identifier.
@MainActor @preconcurrency
public struct SectionedFetchResults<SectionIdentifier: Hashable, Result: NSFetchRequestResult>: RandomAccessCollection {
    public typealias Element = Section
    public typealias Index = Int
    public typealias Indices = Range<Int>
    public typealias Iterator = IndexingIterator<SectionedFetchResults<SectionIdentifier, Result>>
    public typealias SubSequence = Slice<SectionedFetchResults<SectionIdentifier, Result>>

    /// One section's objects, in order.
    @MainActor @preconcurrency
    public struct Section: RandomAccessCollection, Identifiable {
        public typealias Element = Result
        public typealias Index = Int
        public typealias Indices = Range<Int>
        public typealias Iterator = IndexingIterator<SectionedFetchResults<SectionIdentifier, Result>.Section>
        public typealias SubSequence = Slice<SectionedFetchResults<SectionIdentifier, Result>.Section>
        public typealias ID = SectionIdentifier

        public let id: SectionIdentifier
        nonisolated(unsafe) let objects: [Result]

        nonisolated public var startIndex: Int { 0 }
        nonisolated public var endIndex: Int { objects.count }
        nonisolated public subscript(position: Int) -> Result { objects[position] }
    }

    let controller: _FetchController<Result>
    nonisolated(unsafe) private let sections: [Section]

    init(controller: _FetchController<Result>) {
        self.controller = controller
        let keyPath = controller.spec.sectionIdentifier as! KeyPath<Result, SectionIdentifier>
        var sections: [Section] = []
        var run: [Result] = []
        var runID: SectionIdentifier?
        for object in controller.objects {
            let id = object[keyPath: keyPath]
            if let current = runID, current != id {
                sections.append(Section(id: current, objects: run))
                run = []
            }
            runID = id
            run.append(object)
        }
        if let runID { sections.append(Section(id: runID, objects: run)) }
        self.sections = sections
    }

    nonisolated public var startIndex: Int { 0 }
    nonisolated public var endIndex: Int { sections.count }
    nonisolated public subscript(position: Int) -> Section { sections[position] }

    public var sectionIdentifier: KeyPath<Result, SectionIdentifier> {
        get { controller.spec.sectionIdentifier as! KeyPath<Result, SectionIdentifier> }
        nonmutating set {
            var spec = controller.spec
            spec.sectionIdentifier = newValue
            controller.setSpec(spec)
        }
    }

    public var nsSortDescriptors: [NSSortDescriptor] {
        get { controller.spec.request.sortDescriptors ?? [] }
        nonmutating set { controller.setSpec(controller.spec.with(sortDescriptors: newValue, values: nil, predicate: nsPredicate)) }
    }

    public var nsPredicate: NSPredicate? {
        get { controller.spec.request.predicate }
        nonmutating set {
            controller.setSpec(controller.spec.with(sortDescriptors: nsSortDescriptors, values: controller.spec.sortDescriptors, predicate: newValue))
        }
    }
}

extension SectionedFetchResults where Result: NSManagedObject {
    /// The sort descriptors, as `SortDescriptor`s (see `FetchRequest.Configuration.sortDescriptors`).
    public var sortDescriptors: [SortDescriptor<Result>] {
        get { controller.spec.sortDescriptorValues() }
        nonmutating set {
            controller.setSpec(controller.spec.with(sortDescriptors: newValue.map(_nsSortDescriptor), values: newValue, predicate: nsPredicate))
        }
    }
}

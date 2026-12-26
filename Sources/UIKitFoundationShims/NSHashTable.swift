import Foundation

// `NSHashTable`, which swift-corelibs-foundation lacks: a set of objects that can hold them weakly.

/// How an `NSHashTable` holds and compares its members (iOS's `NSPointerFunctions.Options`).
public struct NSHashTableOptions: OptionSet, Hashable, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }

    /// Holds members strongly (the default).
    public static let strongMemory = NSHashTableOptions([])
    /// Holds members weakly: a member that's deallocated leaves the table.
    public static let weakMemory = NSHashTableOptions(rawValue: 5)
    /// Compares members by identity rather than with `isEqual(_:)`.
    public static let objectPointerPersonality = NSHashTableOptions(rawValue: 512)
    /// Copies members on the way in. Kept: members are held as they are.
    public static let copyIn = NSHashTableOptions(rawValue: 1 << 16)

    public static let strongMemoryOption = strongMemory
    public static let weakMemoryOption = weakMemory
    public static let objectPointerPersonalityOption = objectPointerPersonality
    public static let copyInOption = copyIn
}

/// A set of objects, held strongly or weakly. Members are compared with `isEqual(_:)` (or by identity with
/// `.objectPointerPersonality`); with `.weakMemory` a deallocated member is gone from `count` and `allObjects`.
open class NSHashTable<ObjectType: AnyObject>: NSObject, Sequence {
    private enum Slot {
        case strong(AnyObject)
        case weak(WeakBox)

        var object: AnyObject? {
            switch self {
            case .strong(let object): return object
            case .weak(let box): return box.object
            }
        }
    }

    private final class WeakBox {
        weak var object: AnyObject?
        init(_ object: AnyObject) { self.object = object }
    }

    public let options: NSHashTableOptions
    private var slots: [Slot] = []

    public init(options: NSHashTableOptions = [], capacity initialCapacity: Int = 0) {
        self.options = options
        super.init()
        slots.reserveCapacity(initialCapacity)
    }

    public convenience override init() { self.init(options: [], capacity: 0) }

    open class func weakObjects() -> NSHashTable<ObjectType> { NSHashTable(options: .weakMemory) }

    private var isWeak: Bool { options.contains(.weakMemory) }

    private func matches(_ a: AnyObject, _ b: AnyObject) -> Bool {
        if a === b { return true }
        guard !options.contains(.objectPointerPersonality), let a = a as? NSObject, let b = b as? NSObject else { return false }
        return a.isEqual(b)
    }

    /// Drops the slots of members that have been deallocated.
    private func compact() {
        if isWeak { slots.removeAll { $0.object == nil } }
    }

    private func index(of object: AnyObject) -> Int? {
        slots.firstIndex { $0.object.map { matches($0, object) } ?? false }
    }

    open var count: Int {
        compact()
        return slots.count
    }

    open func member(_ object: ObjectType?) -> ObjectType? {
        guard let object, let i = index(of: object) else { return nil }
        return slots[i].object as? ObjectType
    }

    open func contains(_ anObject: ObjectType?) -> Bool { member(anObject) != nil }

    open func add(_ object: ObjectType?) {
        guard let object else { return }
        compact()
        let slot: Slot = isWeak ? .weak(WeakBox(object)) : .strong(object)
        if let i = index(of: object) { slots[i] = slot } else { slots.append(slot) }
    }

    open func remove(_ object: ObjectType?) {
        guard let object, let i = index(of: object) else { return }
        slots.remove(at: i)
    }

    open func removeAllObjects() { slots.removeAll() }

    open var allObjects: [ObjectType] { slots.compactMap { $0.object as? ObjectType } }

    open var anyObject: ObjectType? { allObjects.first }

    open var setRepresentation: Set<AnyHashable> {
        Set(allObjects.compactMap { $0 as? AnyHashable })
    }

    open func intersects(_ other: NSHashTable<ObjectType>) -> Bool { allObjects.contains { other.contains($0) } }

    open func isSubset(of other: NSHashTable<ObjectType>) -> Bool { allObjects.allSatisfy { other.contains($0) } }

    open func union(_ other: NSHashTable<ObjectType>) { other.allObjects.forEach { add($0) } }

    open func minus(_ other: NSHashTable<ObjectType>) { other.allObjects.forEach { remove($0) } }

    open func intersect(_ other: NSHashTable<ObjectType>) {
        for object in allObjects where !other.contains(object) { remove(object) }
    }

    open func objectEnumerator() -> NSEnumerator { _NSHashTableEnumerator(allObjects) }

    public func makeIterator() -> IndexingIterator<[ObjectType]> { allObjects.makeIterator() }
}

private final class _NSHashTableEnumerator: NSEnumerator {
    private var objects: [AnyObject]
    init(_ objects: [AnyObject]) { self.objects = objects }
    override func nextObject() -> Any? { objects.isEmpty ? nil : objects.removeFirst() }
}

import Foundation

// `NSFastEnumeration`, which swift-corelibs-foundation lacks: the protocol of the collections Objective-C's
// `for ... in` walks, which iOS API takes where any collection of objects will do (an `NSArray`, an `NSSet`, a
// `PHFetchResult`...).

/// A collection whose objects can be walked through in order. On iOS a conforming type implements
/// `countByEnumerating(with:objects:count:)`, which needs the Objective-C runtime; on Android it lists its objects
/// with `_fastEnumerationObjects()` instead. `NSArray`, `NSSet`, `NSOrderedSet`, `NSDictionary` (its keys, as on
/// iOS), `NSEnumerator` and `NSHashTable` conform, and so do the frameworks' collections that do on iOS.
public protocol NSFastEnumeration {
    /// The objects, in the order a `for ... in` loop walks them.
    func _fastEnumerationObjects() -> [Any]
}

/// Walks an `NSFastEnumeration`'s objects, as `for ... in` does in Objective-C.
public struct NSFastEnumerationIterator: IteratorProtocol {
    private var objects: [Any]
    private var index = 0

    public init(_ enumerable: any NSFastEnumeration) {
        objects = enumerable._fastEnumerationObjects()
    }

    public mutating func next() -> Any? {
        guard index < objects.count else { return nil }
        defer { index += 1 }
        return objects[index]
    }
}

extension NSArray: NSFastEnumeration {
    public func _fastEnumerationObjects() -> [Any] { (0..<count).map { object(at: $0) } }
}

extension NSSet: NSFastEnumeration {
    public func _fastEnumerationObjects() -> [Any] { allObjects }
}

extension NSOrderedSet: NSFastEnumeration {
    public func _fastEnumerationObjects() -> [Any] { (0..<count).map { object(at: $0) } }
}

extension NSDictionary: NSFastEnumeration {
    public func _fastEnumerationObjects() -> [Any] { allKeys }
}

extension NSEnumerator: NSFastEnumeration {
    /// The objects left, which walking them uses up, as on iOS.
    public func _fastEnumerationObjects() -> [Any] { allObjects }
}

extension NSHashTable: NSFastEnumeration {
    public func _fastEnumerationObjects() -> [Any] { allObjects }
}

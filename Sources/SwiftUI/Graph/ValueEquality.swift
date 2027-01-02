// Telling whether two values of unknown type are the same, when that's cheap to tell: for state writes and
// environment values, so equal values don't update the views that read them.

/// A value that can say whether it's the same as another, though it isn't `Equatable` (it holds an existential).
protocol _SameValueComparable {
    func _isSame(as other: Any) -> Bool
}

protocol _OptionalValue {
    var _wrappedAny: Any? { get }
}

extension Optional: _OptionalValue {
    var _wrappedAny: Any? { map { $0 as Any } }
}

enum SameValue {
    /// True when `a` and `b` are known to be equal: equatable values that compare equal, the same object, or plain
    /// values with the same bytes. False when it can't tell.
    static func equal(_ a: Any, _ b: Any) -> Bool {
        if let a = a as? any _OptionalValue, let b = b as? any _OptionalValue {
            switch (a._wrappedAny, b._wrappedAny) {
            case (nil, nil): return true
            case let (a?, b?): return equal(a, b)
            default: return false
            }
        }
        if let a = a as? any _SameValueComparable { return a._isSame(as: b) }
        if let a = a as? any Equatable { return equatable(a, b) }
        if type(of: a) is AnyClass, type(of: b) is AnyClass { return (a as AnyObject) === (b as AnyObject) }
        func open<T>(_ a: T) -> Bool { plain(a, b) }
        return _openExistential(a, do: open)
    }

    /// True when `a` and `b` are equal as `equal(_:_:)` tells, or are bit for bit the same value: the same
    /// references to the same objects, such as two copies of one publisher.
    static func identical<T>(_ a: T, _ b: T) -> Bool {
        if withUnsafeBytes(of: a, { ra in withUnsafeBytes(of: b) { rb in ra.elementsEqual(rb) } }) { return true }
        return equal(a, b)
    }

    /// `identical(_:_:)` for values stored as `Any`: compares the existential containers first, so copies of one
    /// boxed value (a closure, a large struct) are the same without being compared.
    static func identicalAny(_ a: Any, _ b: Any) -> Bool {
        if withUnsafeBytes(of: a, { ra in withUnsafeBytes(of: b) { rb in ra.elementsEqual(rb) } }) { return true }
        return equal(a, b)
    }

    private static func equatable<T: Equatable>(_ a: T, _ b: Any) -> Bool {
        guard let b = b as? T else { return false }
        return a == b
    }

    private static func plain<T>(_ a: T, _ b: Any) -> Bool {
        guard _isPOD(T.self), let b = b as? T else { return false }
        return withUnsafeBytes(of: a) { ra in withUnsafeBytes(of: b) { rb in ra.elementsEqual(rb) } }
    }
}

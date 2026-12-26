// `responds(to:)` and key-value coding (`value(forKey:)`, `setValue(_:forKey:)`), which every NSObject has on iOS
// through the ObjC runtime. Here they're answered from what Swift can see: selector targets' own tables, the
// selectors UIKit's classes declare, reflection for stored properties, and setters that selector targets perform.
//
// They're declared on `NSObjectProtocol` rather than `NSObject`, so a class can still declare its own
// `responds(to:)` or `value(forKey:)` (as `@SelectorTarget` does) without `override`: a method from an `NSObject`
// extension couldn't be overridden.
import Foundation

/// A class whose instances answer to selectors that aren't in a selector target's table, such as UIKit's own
/// properties. `responds(to:)` asks it.
public protocol _SelectorRespondingClass: AnyObject {
    /// The selector names (iOS's spelling, and the Swift one where they differ) instances of this class answer to.
    static var _respondedSelectorNames: Set<String> { get }
}

/// Selectors every object answers to on iOS, through `NSObject` and the Foundation protocols it adopts. Both iOS's
/// names and the ones `#Selector` gives for the Swift spelling are listed.
private let objectSelectorNames: Set<String> = [
    "class", "self", "hash", "description", "debugDescription", "superclass", "isEqual:", "isKindOfClass:",
    "isKindOf:", "isMemberOfClass:", "isMemberOf:", "respondsToSelector:", "respondsTo:", "conformsToProtocol:",
    "conformsTo:", "isProxy", "copy", "mutableCopy", "init",
]

extension NSObjectProtocol {
    /// Whether the object handles `selector`. Selector targets (`SelectorResponding`, which `@SelectorTarget`
    /// writes) say for themselves; other `SelectorPerforming` objects can't tell, and answer true. Then come the
    /// selectors UIKit's classes declare (such as cells' `contentView` getter), `NSObject`'s own, and
    /// `encode(with:)`, `copy(with:)` and `mutableCopy(with:)` for objects adopting `NSCoding`, `NSCopying` and
    /// `NSMutableCopying`.
    ///
    /// Differs from iOS: nothing else can be found by name, so for any other method this is false. Don't adopt
    /// `SelectorResponding` without writing `responds(to:)`: this method would then answer for it, and ask itself.
    public func responds(to selector: Selector) -> Bool {
        if let responding = self as? SelectorResponding {
            if responding.responds(to: selector) { return true }
        } else if self is SelectorPerforming {
            return true
        }
        return _objectResponds(self, to: selector)
    }
}

/// Whether `object` handles `selector` through something other than a selector target's own table: the selectors
/// its class declares (`_SelectorRespondingClass`), `NSObject`'s own, and the `NSCoding`, `NSCopying` and
/// `NSMutableCopying` methods. `NSObjectProtocol.responds(to:)` ends here, and so does the `responds(to:)`
/// `@SelectorTarget` writes on a class with no selector-target superclass, so both give the same answer.
public func _objectResponds(_ object: AnyObject, to selector: Selector) -> Bool {
    let name = selector.name
    if let known = type(of: object) as? _SelectorRespondingClass.Type, known._respondedSelectorNames.contains(name) {
        return true
    }
    guard object is NSObjectProtocol else { return false }
    if objectSelectorNames.contains(name) { return true }
    switch name {
    case "encodeWithCoder:", "encodeWith:": return object is NSCoding
    case "copyWithZone:", "copyWith:": return object is NSCopying
    case "mutableCopyWithZone:", "mutableCopyWith:": return object is NSMutableCopying
    default: return false
    }
}

// MARK: Key-value coding

/// Answers keys key-value coding can't find otherwise: reflection sees stored properties only, and only selector
/// targets can be set by key. Adopt it for computed properties or for keys of your own, as you'd override
/// `value(forUndefinedKey:)` and `setValue(_:forUndefinedKey:)` on iOS.
public protocol KeyValueCodingUndefinedKeys: AnyObject {
    func value(forUndefinedKey key: String) -> Any?
    func setValue(_ value: Any?, forUndefinedKey key: String)
}

/// Settings for key-value coding.
public enum KeyValueCoding {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var _undefinedKeyHandler: (_ object: Any, _ key: String) -> Void = defaultUndefinedKeyHandler

    /// Called when a key can't be read or set (where iOS raises `NSUnknownKeyException`), unless the object adopts
    /// `KeyValueCodingUndefinedKeys`. The default writes a line to standard error; set your own to log elsewhere or
    /// to stop in tests.
    public static var undefinedKeyHandler: (_ object: Any, _ key: String) -> Void {
        get { lock.lock(); defer { lock.unlock() }; return _undefinedKeyHandler }
        set { lock.lock(); defer { lock.unlock() }; _undefinedKeyHandler = newValue }
    }

    /// The handler `undefinedKeyHandler` starts as.
    public static let defaultUndefinedKeyHandler: (_ object: Any, _ key: String) -> Void = { object, key in
        FileHandle.standardError.write(Data("KeyValueCoding: \(type(of: object)) has no key \(key)\n".utf8))
    }

    /// The stored property `key` (or `_key`, or a lazy property's storage) of `value`, found by reflection in it and its superclasses, with an
    /// optional unwrapped: `.some(nil)` for a nil property, nil when there's no such property.
    static func reflectedValue(of value: Any, forKey key: String) -> Any?? {
        var mirror: Mirror? = Mirror(reflecting: value)
        while let current = mirror {
            let labels: Set<String> = [key, "_" + key, "$__lazy_storage_$_" + key]
            for child in current.children where child.label.map(labels.contains) ?? false {
                return .some(unwrapped(child.value))
            }
            mirror = current.superclassMirror
        }
        return nil
    }

    /// `value` without its optional wrapping (nil for an empty optional).
    static func unwrapped(_ value: Any) -> Any? {
        let mirror = Mirror(reflecting: value)
        guard mirror.displayStyle == .optional else { return value }
        return mirror.children.first.map { unwrapped($0.value) } ?? nil
    }

    /// The setter selector for `key`: "setTitle:" for "title".
    static func setter(forKey key: String) -> Selector {
        guard let first = key.first else { return Selector("set:") }
        return Selector("set" + first.uppercased() + key.dropFirst() + ":")
    }

    /// What Foundation's own containers give for `key`, as on iOS, where their classes implement key-value coding
    /// themselves: user defaults read the default, dictionaries the entry, and arrays each element's value. Nil
    /// (not `.some(nil)`) when `object` isn't one of them.
    static func foundationValue(of object: Any, forKey key: String) -> Any?? {
        switch object {
        case let defaults as UserDefaults: return .some(defaults.object(forKey: key))
        case let dictionary as NSDictionary: return .some(dictionary.object(forKey: key))
        case let array as NSArray:
            return .some(NSArray(array: array.map { element in value(of: element, forKey: key) ?? NSNull() }))
        default: return nil
        }
    }

    /// Sets `key` on Foundation's own containers as iOS does, and says whether `object` was one: user defaults set
    /// (or, for nil, remove) the default, mutable dictionaries the entry, and arrays the key on every element.
    static func setFoundationValue(_ value: Any?, of object: Any, forKey key: String) -> Bool {
        switch object {
        case let defaults as UserDefaults:
            if let value { defaults.set(value, forKey: key) } else { defaults.removeObject(forKey: key) }
        case let dictionary as NSMutableDictionary:
            if let value { dictionary.setObject(value, forKey: key as NSString) } else { dictionary.removeObject(forKey: key) }
        case let array as NSArray:
            for case let element as NSObjectProtocol in array { element.setValue(value, forKey: key) }
        default: return false
        }
        return true
    }

    static func value(of object: Any, forKey key: String) -> Any? {
        if let found = foundationValue(of: object, forKey: key) { return found }
        if let found = reflectedValue(of: object, forKey: key) { return found }
        if let undefined = object as? KeyValueCodingUndefinedKeys { return undefined.value(forUndefinedKey: key) }
        undefinedKeyHandler(object, key)
        return nil
    }
}

extension NSObjectProtocol {
    /// The value of the property `key`.
    ///
    /// `UserDefaults`, `NSDictionary` and `NSArray` answer as on iOS: the default, the entry, or each element's
    /// value.
    ///
    /// Differs from iOS: other objects' stored properties are found by reflection (private ones too, and `_key` for
    /// `key`), in the class and its superclasses. A lazy property reads as nil until it's first used, and a
    /// property-wrapper property gives the wrapper (such as `Published<String>`), not its value. Computed
    /// properties can't be found: adopt `KeyValueCodingUndefinedKeys` for those. Otherwise an unknown key goes to
    /// `KeyValueCoding.undefinedKeyHandler` and reads as nil.
    public func value(forKey key: String) -> Any? {
        KeyValueCoding.value(of: self, forKey: key)
    }

    /// Sets the property `key` to `value`.
    ///
    /// `UserDefaults`, `NSMutableDictionary` and `NSArray` are set as on iOS: the default, the entry, or the key on
    /// every element.
    ///
    /// Differs from iOS: otherwise only selector targets can be set, through the setter `perform(_:with:)` runs
    /// ("setTitle:" for "title"; `@SelectorTarget` writes one for each `var` with a type annotation), or objects
    /// that adopt `KeyValueCodingUndefinedKeys`. Others go to `KeyValueCoding.undefinedKeyHandler`.
    public func setValue(_ value: Any?, forKey key: String) {
        if KeyValueCoding.setFoundationValue(value, of: self, forKey: key) { return }
        let setter = KeyValueCoding.setter(forKey: key)
        if let target = self as? SelectorResponding, target.responds(to: setter) {
            target.perform(setter, with: value)
        } else if let undefined = self as? KeyValueCodingUndefinedKeys {
            undefined.setValue(value, forUndefinedKey: key)
        } else {
            KeyValueCoding.undefinedKeyHandler(self, key)
        }
    }

    /// The value at a dotted path of keys: `value(forKeyPath: "header.title")` reads `header`, then its `title`.
    /// Each step is read as `value(forKey:)` reads one; structures along the way are read by reflection too.
    public func value(forKeyPath keyPath: String) -> Any? {
        var current: Any? = self
        for key in keyPath.split(separator: ".", omittingEmptySubsequences: false).map(String.init) {
            guard let object = current else { return nil }
            current = KeyValueCoding.value(of: object, forKey: key)
        }
        return current
    }

    /// Sets the value at a dotted path of keys: every key but the last is read, and the last set on what that
    /// gives, as `setValue(_:forKey:)` sets one.
    public func setValue(_ value: Any?, forKeyPath keyPath: String) {
        var keys = keyPath.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        let last = keys.removeLast()
        let owner = keys.isEmpty ? self : self.value(forKeyPath: keys.joined(separator: "."))
        guard let object = owner as? NSObjectProtocol else {
            KeyValueCoding.undefinedKeyHandler(owner ?? self, keyPath)
            return
        }
        object.setValue(value, forKey: last)
    }
}

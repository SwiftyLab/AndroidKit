// @StateObject, @ObservedObject and @EnvironmentObject: Combine `ObservableObject`s that update the view when they
// announce a change.
import Combine

/// A binding to a property of an object, for `$object.property`.
func _objectBinding<ObjectType: AnyObject, Subject>(_ object: ObjectType, _ keyPath: ReferenceWritableKeyPath<ObjectType, Subject>) -> Binding<Subject> {
    Binding(get: { object[keyPath: keyPath] }, set: { object[keyPath: keyPath] = $0 })
}

/// An `ObservableObject` the view's node makes once, keeps while the view is shown and watches for changes.
@propertyWrapper
public struct StateObject<ObjectType: ObservableObject>: DynamicProperty {
    final class Link {
        var object: ObjectType?
    }

    let make: () -> ObjectType
    let link = Link()

    public init(wrappedValue thunk: @autoclosure @escaping () -> ObjectType) { make = thunk }

    public var wrappedValue: ObjectType {
        if let object = link.object { return object }
        let object = make()
        link.object = object
        return object
    }

    public var projectedValue: ObservedObject<ObjectType>.Wrapper { ObservedObject<ObjectType>.Wrapper(object: wrappedValue) }
}

extension StateObject: _NodeInstallable {
    func _install(in node: ViewNode, key: String) {
        if let stored = node.storage[key] as? ObjectType {
            link.object = stored
        } else {
            node.storage[key] = wrappedValue
        }
        node.watch(link.object!, key: key)
    }
}

/// An `ObservableObject` passed in from outside; the view updates when it announces a change.
@propertyWrapper @frozen
public struct ObservedObject<ObjectType: ObservableObject>: DynamicProperty {
    /// `$object.property` bindings.
    @dynamicMemberLookup @frozen
    public struct Wrapper {
        let object: ObjectType

        public subscript<Subject>(dynamicMember keyPath: ReferenceWritableKeyPath<ObjectType, Subject>) -> Binding<Subject> {
            _objectBinding(object, keyPath)
        }
    }

    public var wrappedValue: ObjectType

    public init(wrappedValue: ObjectType) { self.wrappedValue = wrappedValue }

    public init(initialValue: ObjectType) { self.wrappedValue = initialValue }

    public var projectedValue: Wrapper { Wrapper(object: wrappedValue) }
}

extension ObservedObject: _NodeInstallable {
    func _install(in node: ViewNode, key: String) { node.watch(wrappedValue, key: key) }
}

/// An `ObservableObject` from the environment, put there with `environmentObject(_:)`. Reading it when there's none
/// is a fatal error.
@propertyWrapper
public struct EnvironmentObject<ObjectType: ObservableObject>: DynamicProperty {
    /// `$object.property` bindings.
    @dynamicMemberLookup @frozen
    public struct Wrapper {
        let object: ObjectType

        public subscript<Subject>(dynamicMember keyPath: ReferenceWritableKeyPath<ObjectType, Subject>) -> Binding<Subject> {
            _objectBinding(object, keyPath)
        }
    }

    final class Link {
        var object: ObjectType?
    }

    let link = Link()

    public init() {}

    public var wrappedValue: ObjectType {
        guard let object = link.object else {
            fatalError("No ObservableObject of type \(ObjectType.self) found: put one in the environment with .environmentObject(_:)")
        }
        return object
    }

    public var projectedValue: Wrapper { Wrapper(object: wrappedValue) }
}

extension EnvironmentObject: _NodeInstallable {
    func _install(in node: ViewNode, key: String) {
        link.object = node.environment[object: ObjectType.self] as? ObjectType
        if let object = link.object { node.watch(object, key: key) }
    }
}

extension ViewNode {
    /// Updates the node when `object` announces a change; replaces the subscription if `object` is a new object.
    func watch<O: ObservableObject>(_ object: O, key: String) {
        let id = ObjectIdentifier(object)
        if let existing = subscriptions[key], existing.id == id { return }
        let cancellable = object.objectWillChange.sink { [weak self] _ in
            Graph.onMain { self?.invalidate() }
        }
        subscriptions[key] = (id, AnyCancellable(cancellable))
    }
}

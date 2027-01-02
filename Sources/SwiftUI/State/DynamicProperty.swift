// DynamicProperty: the property wrappers a view's storage lives in, and how a view's node hands them that storage.

/// A stored property of a view that the view's node keeps up to date: `@State`, `@Environment`, `@StateObject` and
/// the others. Your own property wrappers can conform to group them; AndroidKit finds the ones inside.
public protocol DynamicProperty {
    /// Called before the view's body is computed. AndroidKit doesn't call it for your own types: it can't write
    /// the changed value back into the view.
    mutating func update()
}

extension DynamicProperty {
    public mutating func update() {}
}

/// A dynamic property that needs the node it's in: storage, the environment, subscriptions.
@MainActor protocol _NodeInstallable {
    /// Connects the property to `node`, under `key`, which is the same on each update of the same view.
    func _install(in node: ViewNode, key: String)
}

/// Finds the dynamic properties in a view or modifier and installs them in `node`.
@MainActor enum DynamicProperties {
    static func install(_ value: Any, in node: ViewNode, path: String = "") {
        let mirror = Mirror(reflecting: value)
        guard mirror.displayStyle == .struct || mirror.displayStyle == .class || mirror.displayStyle == .tuple else { return }
        var index = 0
        for child in mirror.children {
            let key = path + "." + (child.label ?? "\(index)")
            index += 1
            if let property = child.value as? any _NodeInstallable {
                property._install(in: node, key: key)
            } else if child.value is any DynamicProperty {
                install(child.value, in: node, path: key)
            }
        }
    }
}

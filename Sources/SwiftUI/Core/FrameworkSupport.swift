// Hooks for AndroidKit's other frameworks that build on SwiftUI (MapKit's `Map` and its map content). They're
// public so another module can use them, and underscored because apps don't need them.

extension ForEach {
    /// An element for each item of `data`, identified by `id`, whatever `Content` is: for content types other than
    /// views, such as map content.
    public init(_data data: Data, id: @escaping (Data.Element) -> ID, content: @escaping (Data.Element) -> Content) {
        self.data = data
        self.content = content
        self.idOf = id
    }

    /// The id of one of the elements.
    public func _id(of element: Data.Element) -> ID { idOf(element) }
}

extension Text {
    /// The text as a plain string, localized, without its styling.
    @MainActor public var _plainString: String { plainString(in: EnvironmentValues()) }
}

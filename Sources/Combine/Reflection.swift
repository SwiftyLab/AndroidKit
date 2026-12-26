// What debuggers and playgrounds show for the type-erased wrappers and the built-in subscribers.

extension AnyPublisher: CustomPlaygroundDisplayConvertible {
    public var playgroundDescription: Any { description }
}

extension AnySubscriber: CustomReflectable, CustomPlaygroundDisplayConvertible {
    public var customMirror: Mirror {
        Mirror(self, children: ["combineIdentifier": combineIdentifier])
    }

    public var playgroundDescription: Any { description }
}

extension Subscribers.Sink: CustomReflectable, CustomPlaygroundDisplayConvertible {
    public final var customMirror: Mirror {
        Mirror(self, children: [])
    }

    public final var playgroundDescription: Any { description }
}

extension Subscribers.Assign: CustomReflectable, CustomPlaygroundDisplayConvertible {
    public final var customMirror: Mirror {
        Mirror(self, children: ["object": object as Any, "keyPath": keyPath])
    }

    public final var playgroundDescription: Any { description }
}

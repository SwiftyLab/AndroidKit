// What `@SelectorTarget`'s generated code calls: casting the sender to a method's parameter type, and reporting
// selectors that reach no method. Where iOS would raise "unrecognized selector", Android reports and carries on.
import Foundation

/// Settings and reports for selector dispatch.
public enum SelectorDispatch {
    /// A selector that couldn't be performed.
    public enum Failure: CustomStringConvertible {
        /// No method of `target` has this selector. iOS stops the app with "unrecognized selector".
        case unrecognized(Selector, target: AnyObject)
        /// A method has the selector, but its parameter's type doesn't fit the sender (or the sender was nil).
        case argumentMismatch(Selector, sender: Any?, target: AnyObject)
        /// The call can't be made on Android as asked; the message says what was done instead.
        case unsupported(String)

        public var description: String {
            switch self {
            case .unrecognized(let selector, let target):
                return "ObjectiveC: \(type(of: target)) doesn't respond to \(selector.name)"
            case .argumentMismatch(let selector, let sender, let target):
                let senderType = sender.map { "\(type(of: $0))" } ?? "nil"
                return "ObjectiveC: \(type(of: target)).\(selector.name) can't take a sender of type \(senderType)"
            case .unsupported(let message):
                return "ObjectiveC: \(message)"
            }
        }
    }

    private static let lock = NSLock()
    nonisolated(unsafe) private static var _failureHandler: (Failure) -> Void = defaultFailureHandler

    /// Called (on the thread that sent the selector) when a selector can't be performed. The default writes the
    /// failure's description to standard error; set your own to log it elsewhere, or to stop in tests.
    public static var failureHandler: (Failure) -> Void {
        get { lock.lock(); defer { lock.unlock() }; return _failureHandler }
        set { lock.lock(); defer { lock.unlock() }; _failureHandler = newValue }
    }

    /// The handler `failureHandler` starts as.
    public static let defaultFailureHandler: (Failure) -> Void = { failure in
        FileHandle.standardError.write(Data((failure.description + "\n").utf8))
    }

    static func report(_ failure: Failure) { failureHandler(failure) }

    /// The sender as a `T`, or nil: a plain cast, plus the conversions between `Notification` and
    /// `NSNotification` that ObjC bridging makes on iOS.
    public static func cast<T>(_ sender: Any?, to type: T.Type = T.self) -> T? {
        if let value = sender as? T { return value }
        if let note = sender as? Notification,
           let converted = NSNotification(name: note.name, object: note.object, userInfo: note.userInfo) as? T {
            return converted
        }
        if let note = sender as? NSNotification,
           let converted = Notification(name: note.name, object: note.object, userInfo: note.userInfo) as? T {
            return converted
        }
        return nil
    }
}

// MARK: Used by generated code

/// The sender cast to the type the call needs (see `SelectorDispatch.cast`). For `@SelectorTarget`'s code.
public func _selectorArgument<T>(_ sender: Any?) -> T? {
    SelectorDispatch.cast(sender, to: T.self)
}

/// The sender for an `Any` parameter: itself when there is one, an empty optional otherwise.
public func _selectorAnyArgument(_ sender: Any?) -> Any {
    if let sender { return sender }
    return sender as Any
}

public func _selectorArgumentMismatch(_ selector: Selector, sender: Any?, target: AnyObject) {
    SelectorDispatch.report(.argumentMismatch(selector, sender: sender, target: target))
}

public func _selectorNotRecognized(_ selector: Selector, sender: Any?, target: AnyObject) {
    SelectorDispatch.report(.unrecognized(selector, target: target))
}

/// Runs `body` with `target` and `argument` on the main actor, for a `@MainActor` member of a class that isn't
/// isolated. The caller must be on the main thread; the app stops otherwise. For `@SelectorTarget`'s code.
public func _selectorOnMainActor<Target, Argument>(
    _ target: Target, _ argument: Argument, _ body: @MainActor (Target, Argument) -> Void
) {
    withoutActuallyEscaping(body) { body in
        // Nothing leaves this thread: the check below makes sure it's the main one.
        let parts = UncheckedSendable(value: (target, argument, body))
        MainActor.assumeIsolated { parts.value.2(parts.value.0, parts.value.1) }
    }
}

/// A value handed to the main actor by code that has checked it's already there.
private struct UncheckedSendable<Value>: @unchecked Sendable {
    let value: Value
}

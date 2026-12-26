// CombineIdentifier: a value that tells publishers, subscribers and subscriptions apart.

/// A unique identifier for a stream participant. Identifiers made with `init()` come from a process-wide counter;
/// identifiers made from an object use its address, so they're unique while the object is alive.
public struct CombineIdentifier: Hashable, Sendable, CustomStringConvertible {
    private let rawValue: UInt64

    private static let counterLock = CombineLock()
    nonisolated(unsafe) private static var counter: UInt64 = 0

    /// Makes an identifier no other `init()` call returns.
    public init() {
        rawValue = CombineIdentifier.counterLock.withLock {
            CombineIdentifier.counter &+= 1
            return CombineIdentifier.counter
        }
    }

    /// Makes the identifier of an object, from its address.
    public init(_ object: AnyObject) {
        rawValue = UInt64(UInt(bitPattern: ObjectIdentifier(object)))
    }

    public var description: String { "0x" + String(rawValue, radix: 16) }

    public static func == (a: CombineIdentifier, b: CombineIdentifier) -> Bool { a.rawValue == b.rawValue }

    public func hash(into hasher: inout Hasher) { hasher.combine(rawValue) }
}

/// A type that can say which stream participant it is. Classes get an identifier from their address for free.
public protocol CustomCombineIdentifierConvertible {
    var combineIdentifier: CombineIdentifier { get }
}

extension CustomCombineIdentifierConvertible where Self: AnyObject {
    public var combineIdentifier: CombineIdentifier { CombineIdentifier(self) }
}

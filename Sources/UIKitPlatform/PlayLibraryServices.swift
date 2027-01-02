import Foundation

/// How a call into a Play library bridge ended.
public enum PlayLibraryOutcome: Sendable, Equatable {
    /// The bridge's answer: a JSON object.
    case succeeded([String: PlayJSON])
    case cancelled
    /// The library's error code (a `BillingResponseCode`, an `IntegrityErrorCode`, ...) and message.
    case failed(code: Int, message: String)
    /// The bridge, its library or the operation isn't in the APK.
    case unavailable(String)
}

/// A JSON value from or for a bridge.
public indirect enum PlayJSON: Sendable, Hashable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([PlayJSON])
    case object([String: PlayJSON])

    public var string: String? { if case .string(let value) = self { return value } else { return nil } }
    public var number: Double? { if case .number(let value) = self { return value } else { return nil } }
    public var int: Int? { number.flatMap { $0.isFinite ? Int(exactly: $0.rounded()) : nil } }
    public var bool: Bool? { if case .bool(let value) = self { return value } else { return nil } }
    public var array: [PlayJSON]? { if case .array(let value) = self { return value } else { return nil } }
    public var object: [String: PlayJSON]? { if case .object(let value) = self { return value } else { return nil } }

    public subscript(key: String) -> PlayJSON? { object?[key] }

    /// The value of JSON text; nil if it isn't JSON.
    public init?(text: String) {
        guard let data = text.data(using: .utf8),
              let parsed = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) else { return nil }
        self.init(foundation: parsed)
    }

    init?(foundation value: Any) {
        switch value {
        case is NSNull: self = .null
        case let number as NSNumber:
            // JSONSerialization gives booleans as NSNumber too, with a char or bool type.
            let type = String(cString: number.objCType)
            if type == "c" || type == "B" {
                self = .bool(number.boolValue)
            } else {
                self = .number(number.doubleValue)
            }
        case let text as String: self = .string(text)
        case let items as [Any]:
            var values: [PlayJSON] = []
            for item in items {
                guard let value = PlayJSON(foundation: item) else { return nil }
                values.append(value)
            }
            self = .array(values)
        case let pairs as [String: Any]:
            var values: [String: PlayJSON] = [:]
            for (key, item) in pairs {
                guard let value = PlayJSON(foundation: item) else { return nil }
                values[key] = value
            }
            self = .object(values)
        default: return nil
        }
    }

    /// The value as JSON text, with its keys sorted.
    public var text: String {
        switch self {
        case .null: return "null"
        case .bool(let value): return value ? "true" : "false"
        case .number(let value):
            if value.isFinite, value == value.rounded(), abs(value) < 1e15 { return String(Int64(value)) }
            return value.isFinite ? "\(value)" : "null"
        case .string(let value): return Self.quoted(value)
        case .array(let items): return "[" + items.map(\.text).joined(separator: ",") + "]"
        case .object(let pairs):
            return "{" + pairs.keys.sorted().map { Self.quoted($0) + ":" + pairs[$0]!.text }.joined(separator: ",") + "}"
        }
    }

    private static func quoted(_ value: String) -> String {
        var out = "\""
        for scalar in value.unicodeScalars {
            switch scalar {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            case let c where c.value < 0x20: out += String(format: "\\u%04x", c.value)
            default: out.unicodeScalars.append(scalar)
            }
        }
        return out + "\""
    }
}

extension PlayJSON: ExpressibleByStringLiteral, ExpressibleByIntegerLiteral, ExpressibleByBooleanLiteral,
    ExpressibleByArrayLiteral, ExpressibleByDictionaryLiteral, ExpressibleByFloatLiteral, ExpressibleByNilLiteral {
    public init(stringLiteral value: String) { self = .string(value) }
    public init(integerLiteral value: Int) { self = .number(Double(value)) }
    public init(floatLiteral value: Double) { self = .number(value) }
    public init(booleanLiteral value: Bool) { self = .bool(value) }
    public init(arrayLiteral elements: PlayJSON...) { self = .array(elements) }
    public init(dictionaryLiteral elements: (String, PlayJSON)...) {
        self = .object(Dictionary(elements, uniquingKeysWith: { _, last in last }))
    }
    public init(nilLiteral: ()) { self = .null }
}

/// Google's Play and Firebase libraries, through AndroidKit's bridges to them (`Android/java-play`). A bridge is in
/// the APK only when the app's Gradle dependencies have its library; without it every call is `.unavailable` and
/// the frameworks keep their defaults. Any thread.
public protocol PlayLibraryService: AnyObject, Sendable {
    /// Whether the bridge (`"Review"`, `"Billing"`, ...) is in the APK and its library can be used.
    func isAvailable(_ bridge: String) -> Bool
    /// Runs one of the bridge's operations; `completion` is called once, on any thread.
    func call(_ bridge: String, _ operation: String, arguments: [String: PlayJSON],
              completion: @escaping @Sendable (PlayLibraryOutcome) -> Void)
    /// Adds a handler for what the bridge reports without a call (a renewal, a push message), on any thread.
    func observe(_ bridge: String, _ handler: @escaping @Sendable ([String: PlayJSON]) -> Void)
}

extension PlayLibraryService {
    public func call(_ bridge: String, _ operation: String, arguments: [String: PlayJSON] = [:]) async -> PlayLibraryOutcome {
        await withCheckedContinuation { done in
            call(bridge, operation, arguments: arguments) { done.resume(returning: $0) }
        }
    }
}

/// The Play library bridges in use: a test's, or the platform's. Nil off Android.
public enum PlayLibraries {
    public static var override: (any PlayLibraryService)? {
        get { lock.withLock { storage } }
        set { lock.withLock { storage = newValue } }
    }

    public static var current: (any PlayLibraryService)? {
        override ?? (Platforms.current as? any DeviceFeatureServicesProviding)?.playLibraries
    }

    nonisolated(unsafe) private static var storage: (any PlayLibraryService)?
    private static let lock = NSLock()
}

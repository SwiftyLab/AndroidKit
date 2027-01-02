import Foundation

/// The domain of `LPError`s as `NSError`s.
public let LPErrorDomain = "LPErrorDomain"

/// Why `LPMetadataProvider` couldn't fetch a link's metadata. An `NSError` in `LPErrorDomain` casts to it.
public struct LPError: CustomNSError, Hashable, @unchecked Sendable {
    public enum Code: Int, Sendable, Equatable {
        case unknown = 1
        case metadataFetchFailed = 2
        case metadataFetchCancelled = 3
        case metadataFetchTimedOut = 4
        case metadataFetchNotAllowed = 5
    }

    public let _nsError: NSError

    public init(_ code: Code, userInfo: [String: Any] = [:]) {
        _nsError = NSError(domain: LPErrorDomain, code: code.rawValue, userInfo: userInfo)
    }

    public init(_nsError error: NSError) { _nsError = error }

    public static var errorDomain: String { LPErrorDomain }
    public var errorCode: Int { _nsError.code }
    public var errorUserInfo: [String: Any] { _nsError.userInfo }
    public var code: Code { Code(rawValue: _nsError.code) ?? .unknown }
    public var userInfo: [String: Any] { _nsError.userInfo }

    public static var unknown: Code { .unknown }
    public static var metadataFetchFailed: Code { .metadataFetchFailed }
    public static var metadataFetchCancelled: Code { .metadataFetchCancelled }
    public static var metadataFetchTimedOut: Code { .metadataFetchTimedOut }
    public static var metadataFetchNotAllowed: Code { .metadataFetchNotAllowed }

    public static func == (lhs: LPError, rhs: LPError) -> Bool { lhs._nsError.isEqual(rhs._nsError) }
    public func hash(into hasher: inout Hasher) { hasher.combine(_nsError.code) }
}

extension LPError.Code {
    /// Matches an error against a code, as in `catch LPError.Code.X` and `catch LPError.X`.
    public static func ~= (code: Self, error: any Error) -> Bool { (error as? LPError)?.code == code }
}

// What lets an NSError in the domain cast to LPError where there's no Objective-C bridging.
extension LPError: _ObjectiveCBridgeable {
    public func _bridgeToObjectiveC() -> NSError { _nsError }

    public static func _forceBridgeFromObjectiveC(_ source: NSError, result: inout LPError?) {
        result = LPError(_nsError: source)
    }

    public static func _conditionallyBridgeFromObjectiveC(_ source: NSError, result: inout LPError?) -> Bool {
        guard source.domain == LPErrorDomain else {
            result = nil
            return false
        }
        result = LPError(_nsError: source)
        return true
    }

    public static func _unconditionallyBridgeFromObjectiveC(_ source: NSError?) -> LPError {
        guard let source, source.domain == LPErrorDomain else { return LPError(.unknown) }
        return LPError(_nsError: source)
    }
}

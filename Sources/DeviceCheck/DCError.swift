import Foundation

/// The domain of `DCError`s as `NSError`s.
public let DCErrorDomain = "com.apple.devicecheck.error"

/// An error from DCDevice or DCAppAttestService. An `NSError` in `DCErrorDomain` casts to it (`as? DCError`,
/// `catch let error as DCError`), as on iOS.
public struct DCError: CustomNSError, Hashable, @unchecked Sendable {
    public enum Code: Int, Sendable, Equatable {
        case unknownSystemFailure = 0
        case featureUnsupported = 1
        case invalidInput = 2
        case invalidKey = 3
        case serverUnavailable = 4
    }

    public let _nsError: NSError

    public init(_ code: Code, userInfo: [String: Any] = [:]) {
        _nsError = NSError(domain: DCErrorDomain, code: code.rawValue, userInfo: userInfo)
    }

    public init(_nsError error: NSError) {
        _nsError = error
    }

    public static var errorDomain: String { DCErrorDomain }
    public var errorCode: Int { _nsError.code }
    public var errorUserInfo: [String: Any] { _nsError.userInfo }

    /// The code; an unknown one reads as `.unknownSystemFailure`.
    public var code: Code { Code(rawValue: _nsError.code) ?? .unknownSystemFailure }
    public var userInfo: [String: Any] { _nsError.userInfo }

    public static var unknownSystemFailure: Code { .unknownSystemFailure }
    public static var featureUnsupported: Code { .featureUnsupported }
    public static var invalidInput: Code { .invalidInput }
    public static var invalidKey: Code { .invalidKey }
    public static var serverUnavailable: Code { .serverUnavailable }

    public static func == (lhs: DCError, rhs: DCError) -> Bool { lhs._nsError.isEqual(rhs._nsError) }
    public func hash(into hasher: inout Hasher) { hasher.combine(_nsError.code) }
}

extension DCError.Code {
    /// Matches an error against a code, as in `catch DCError.Code.X` and `catch DCError.X`.
    public static func ~= (code: Self, error: any Error) -> Bool { (error as? DCError)?.code == code }
}

// What lets an NSError in the domain cast to DCError on Linux and Android, where there's no Objective-C bridging.
extension DCError: _ObjectiveCBridgeable {
    public func _bridgeToObjectiveC() -> NSError { _nsError }

    public static func _forceBridgeFromObjectiveC(_ source: NSError, result: inout DCError?) {
        result = DCError(_nsError: source)
    }

    public static func _conditionallyBridgeFromObjectiveC(_ source: NSError, result: inout DCError?) -> Bool {
        guard source.domain == DCErrorDomain else {
            result = nil
            return false
        }
        result = DCError(_nsError: source)
        return true
    }

    public static func _unconditionallyBridgeFromObjectiveC(_ source: NSError?) -> DCError {
        guard let source, source.domain == DCErrorDomain else { return DCError(.unknownSystemFailure) }
        return DCError(_nsError: source)
    }
}

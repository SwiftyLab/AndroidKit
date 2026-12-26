// SafariServices' error values and the keys Safari's web extensions use. The managers these errors come from on
// iOS (content blockers, Safari extensions, the Reading List) are Safari's own and don't exist on Android.

import Foundation

/// The domain of `SFError`s as `NSError`s.
public let SFErrorDomain = "SFErrorDomain"

/// The key of the message in what a Safari web extension's native handler receives.
public let SFExtensionMessageKey = "message"

/// The key of the browsing profile's identifier in what a Safari web extension's native handler receives.
public let SFExtensionProfileKey = "profile"

/// The domain of `SSReadingListError`s as `NSError`s.
public let SSReadingListErrorDomain = "SSReadingListErrorDomain"

/// The domain of the content blocker errors before iOS 10.
@available(*, deprecated, renamed: "SFErrorDomain")
public let SFContentBlockerErrorDomain = "SFErrorDomain"

/// The domain of `SFAuthenticationError`s as `NSError`s.
@available(*, deprecated, message: "Use ASWebAuthenticationSessionErrorDomain")
public let SFAuthenticationErrorDomain = "com.apple.SafariServices.Authentication"

/// The content blocker error codes before iOS 10.
@available(*, deprecated, message: "Use SFError.Code")
public enum SFContentBlockerErrorCode: Int, Sendable {
    case noExtensionFound = 1
    case noAttachmentFound = 2
    case loadingInterrupted = 3
}

/// Why a Safari extension or content blocker request failed. An `NSError` in `SFErrorDomain` casts to it.
public struct SFError: CustomNSError, Hashable, @unchecked Sendable {
    public enum Code: Int, Sendable, Equatable {
        case noExtensionFound = 1
        case noAttachmentFound = 2
        case loadingInterrupted = 3
        case internalError = 4
        case missingEntitlement = 5
        case maximumAttemptsExceeded = 6
    }

    public let _nsError: NSError

    public init(_ code: Code, userInfo: [String: Any] = [:]) {
        _nsError = NSError(domain: SFErrorDomain, code: code.rawValue, userInfo: userInfo)
    }

    public init(_nsError error: NSError) { _nsError = error }

    public static var errorDomain: String { SFErrorDomain }
    public var errorCode: Int { _nsError.code }
    public var errorUserInfo: [String: Any] { _nsError.userInfo }
    public var code: Code { Code(rawValue: _nsError.code) ?? .internalError }
    public var userInfo: [String: Any] { _nsError.userInfo }

    public static var noExtensionFound: Code { .noExtensionFound }
    public static var noAttachmentFound: Code { .noAttachmentFound }
    public static var loadingInterrupted: Code { .loadingInterrupted }
    public static var internalError: Code { .internalError }
    public static var missingEntitlement: Code { .missingEntitlement }
    public static var maximumAttemptsExceeded: Code { .maximumAttemptsExceeded }

    public static func == (lhs: SFError, rhs: SFError) -> Bool { lhs._nsError.isEqual(rhs._nsError) }
    public func hash(into hasher: inout Hasher) { hasher.combine(_nsError.code) }
}

extension SFError.Code {
    /// Matches an error against a code, as in `catch X.Code.y` and `catch X.y`.
    public static func ~= (code: Self, error: any Error) -> Bool { (error as? SFError)?.code == code }
}

// Lets an NSError in the domain cast to SFError where there's no Objective-C bridging.
extension SFError: _ObjectiveCBridgeable {
    public func _bridgeToObjectiveC() -> NSError { _nsError }

    public static func _forceBridgeFromObjectiveC(_ source: NSError, result: inout SFError?) {
        result = SFError(_nsError: source)
    }

    public static func _conditionallyBridgeFromObjectiveC(_ source: NSError, result: inout SFError?) -> Bool {
        guard source.domain == SFErrorDomain else {
            result = nil
            return false
        }
        result = SFError(_nsError: source)
        return true
    }

    public static func _unconditionallyBridgeFromObjectiveC(_ source: NSError?) -> SFError {
        guard let source, source.domain == SFErrorDomain else { return SFError(.internalError) }
        return SFError(_nsError: source)
    }
}
/// Why an item couldn't be added to the Reading List. An `NSError` in `SSReadingListErrorDomain` casts to it.
public struct SSReadingListError: CustomNSError, Hashable, @unchecked Sendable {
    public enum Code: Int, Sendable, Equatable {
        case urlSchemeNotAllowed = 1
    }

    public let _nsError: NSError

    public init(_ code: Code, userInfo: [String: Any] = [:]) {
        _nsError = NSError(domain: SSReadingListErrorDomain, code: code.rawValue, userInfo: userInfo)
    }

    public init(_nsError error: NSError) { _nsError = error }

    public static var errorDomain: String { SSReadingListErrorDomain }
    public var errorCode: Int { _nsError.code }
    public var errorUserInfo: [String: Any] { _nsError.userInfo }
    public var code: Code { Code(rawValue: _nsError.code) ?? .urlSchemeNotAllowed }
    public var userInfo: [String: Any] { _nsError.userInfo }

    public static var urlSchemeNotAllowed: Code { .urlSchemeNotAllowed }

    public static func == (lhs: SSReadingListError, rhs: SSReadingListError) -> Bool { lhs._nsError.isEqual(rhs._nsError) }
    public func hash(into hasher: inout Hasher) { hasher.combine(_nsError.code) }
}

extension SSReadingListError.Code {
    /// Matches an error against a code, as in `catch X.Code.y` and `catch X.y`.
    public static func ~= (code: Self, error: any Error) -> Bool { (error as? SSReadingListError)?.code == code }
}

// Lets an NSError in the domain cast to SSReadingListError where there's no Objective-C bridging.
extension SSReadingListError: _ObjectiveCBridgeable {
    public func _bridgeToObjectiveC() -> NSError { _nsError }

    public static func _forceBridgeFromObjectiveC(_ source: NSError, result: inout SSReadingListError?) {
        result = SSReadingListError(_nsError: source)
    }

    public static func _conditionallyBridgeFromObjectiveC(_ source: NSError, result: inout SSReadingListError?) -> Bool {
        guard source.domain == SSReadingListErrorDomain else {
            result = nil
            return false
        }
        result = SSReadingListError(_nsError: source)
        return true
    }

    public static func _unconditionallyBridgeFromObjectiveC(_ source: NSError?) -> SSReadingListError {
        guard let source, source.domain == SSReadingListErrorDomain else { return SSReadingListError(.urlSchemeNotAllowed) }
        return SSReadingListError(_nsError: source)
    }
}
/// Why an `SFAuthenticationSession` ended without a callback URL. An `NSError` in `SFAuthenticationErrorDomain` casts to it.
@available(*, deprecated, message: "Use ASWebAuthenticationSessionError")
public struct SFAuthenticationError: CustomNSError, Hashable, @unchecked Sendable {
    public enum Code: Int, Sendable, Equatable {
        case canceledLogin = 1
    }

    public let _nsError: NSError

    public init(_ code: Code, userInfo: [String: Any] = [:]) {
        _nsError = NSError(domain: SFAuthenticationErrorDomain, code: code.rawValue, userInfo: userInfo)
    }

    public init(_nsError error: NSError) { _nsError = error }

    public static var errorDomain: String { SFAuthenticationErrorDomain }
    public var errorCode: Int { _nsError.code }
    public var errorUserInfo: [String: Any] { _nsError.userInfo }
    public var code: Code { Code(rawValue: _nsError.code) ?? .canceledLogin }
    public var userInfo: [String: Any] { _nsError.userInfo }

    public static var canceledLogin: Code { .canceledLogin }

    public static func == (lhs: SFAuthenticationError, rhs: SFAuthenticationError) -> Bool { lhs._nsError.isEqual(rhs._nsError) }
    public func hash(into hasher: inout Hasher) { hasher.combine(_nsError.code) }
}

@available(*, deprecated, message: "Use ASWebAuthenticationSessionError")
extension SFAuthenticationError.Code {
    /// Matches an error against a code, as in `catch X.Code.y` and `catch X.y`.
    public static func ~= (code: Self, error: any Error) -> Bool { (error as? SFAuthenticationError)?.code == code }
}

// Lets an NSError in the domain cast to SFAuthenticationError where there's no Objective-C bridging.
@available(*, deprecated, message: "Use ASWebAuthenticationSessionError")
extension SFAuthenticationError: _ObjectiveCBridgeable {
    public func _bridgeToObjectiveC() -> NSError { _nsError }

    public static func _forceBridgeFromObjectiveC(_ source: NSError, result: inout SFAuthenticationError?) {
        result = SFAuthenticationError(_nsError: source)
    }

    public static func _conditionallyBridgeFromObjectiveC(_ source: NSError, result: inout SFAuthenticationError?) -> Bool {
        guard source.domain == SFAuthenticationErrorDomain else {
            result = nil
            return false
        }
        result = SFAuthenticationError(_nsError: source)
        return true
    }

    public static func _unconditionallyBridgeFromObjectiveC(_ source: NSError?) -> SFAuthenticationError {
        guard let source, source.domain == SFAuthenticationErrorDomain else { return SFAuthenticationError(.canceledLogin) }
        return SFAuthenticationError(_nsError: source)
    }
}

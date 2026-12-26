import Foundation

// The PassKit error types, as on iOS: structs over an `NSError` in their domain, which cast back to them.

/// The domain of `PKPaymentError`s as `NSError`s.
public let PKPaymentErrorDomain: String = "PKPaymentErrorDomain"

/// An error about a payment request's details: a contact, an address or a coupon code, for the payment sheet to show.
public struct PKPaymentError: CustomNSError, Hashable, @unchecked Sendable {
    public enum Code: Int, Sendable, Equatable {
        case unknownError = -1
        case shippingContactInvalidError = 1
        case billingContactInvalidError = 2
        case shippingAddressUnserviceableError = 3
        case couponCodeInvalidError = 4
        case couponCodeExpiredError = 5
    }

    public let _nsError: NSError

    public init(_ code: Code, userInfo: [String: Any] = [:]) {
        _nsError = NSError(domain: PKPaymentErrorDomain, code: code.rawValue, userInfo: userInfo)
    }

    public init(_nsError error: NSError) { _nsError = error }

    public static var errorDomain: String { PKPaymentErrorDomain }
    public var errorCode: Int { _nsError.code }
    public var errorUserInfo: [String: Any] { _nsError.userInfo }
    /// The code; one it doesn't know reads as `.unknownError`.
    public var code: Code { Code(rawValue: _nsError.code) ?? .unknownError }
    public var userInfo: [String: Any] { _nsError.userInfo }

    public static var unknownError: Code { .unknownError }
    public static var shippingContactInvalidError: Code { .shippingContactInvalidError }
    public static var billingContactInvalidError: Code { .billingContactInvalidError }
    public static var shippingAddressUnserviceableError: Code { .shippingAddressUnserviceableError }
    public static var couponCodeInvalidError: Code { .couponCodeInvalidError }
    public static var couponCodeExpiredError: Code { .couponCodeExpiredError }

    public static func == (lhs: PKPaymentError, rhs: PKPaymentError) -> Bool { lhs._nsError.isEqual(rhs._nsError) }
    public func hash(into hasher: inout Hasher) { hasher.combine(_nsError.code) }
}

extension PKPaymentError.Code {
    /// Matches an error against a code, as in `catch PKPaymentError.Code.X` and `catch PKPaymentError.X`.
    public static func ~= (match: Self, error: any Error) -> Bool { (error as? PKPaymentError)?.code == match }
}

// Lets an NSError in the domain cast to PKPaymentError without Objective-C bridging.
extension PKPaymentError: _ObjectiveCBridgeable {
    public func _bridgeToObjectiveC() -> NSError { _nsError }

    public static func _forceBridgeFromObjectiveC(_ source: NSError, result: inout PKPaymentError?) {
        result = PKPaymentError(_nsError: source)
    }

    public static func _conditionallyBridgeFromObjectiveC(_ source: NSError, result: inout PKPaymentError?) -> Bool {
        guard source.domain == PKPaymentErrorDomain else {
            result = nil
            return false
        }
        result = PKPaymentError(_nsError: source)
        return true
    }

    public static func _unconditionallyBridgeFromObjectiveC(_ source: NSError?) -> PKPaymentError {
        guard let source, source.domain == PKPaymentErrorDomain else { return PKPaymentError(.unknownError) }
        return PKPaymentError(_nsError: source)
    }
}

/// The domain of `PKPassKitError`s as `NSError`s.
public let PKPassKitErrorDomain: String = "PKPassKitErrorDomain"

/// An error reading or adding a pass.
public struct PKPassKitError: CustomNSError, Hashable, @unchecked Sendable {
    public enum Code: Int, Sendable, Equatable {
        case unknownError = -1
        case invalidDataError = 1
        case unsupportedVersionError = 2
        case invalidSignature = 3
        case notEntitledError = 4
    }

    public let _nsError: NSError

    public init(_ code: Code, userInfo: [String: Any] = [:]) {
        _nsError = NSError(domain: PKPassKitErrorDomain, code: code.rawValue, userInfo: userInfo)
    }

    public init(_nsError error: NSError) { _nsError = error }

    public static var errorDomain: String { PKPassKitErrorDomain }
    public var errorCode: Int { _nsError.code }
    public var errorUserInfo: [String: Any] { _nsError.userInfo }
    /// The code; one it doesn't know reads as `.unknownError`.
    public var code: Code { Code(rawValue: _nsError.code) ?? .unknownError }
    public var userInfo: [String: Any] { _nsError.userInfo }

    public static var unknownError: Code { .unknownError }
    public static var invalidDataError: Code { .invalidDataError }
    public static var unsupportedVersionError: Code { .unsupportedVersionError }
    public static var invalidSignature: Code { .invalidSignature }
    public static var notEntitledError: Code { .notEntitledError }

    public static func == (lhs: PKPassKitError, rhs: PKPassKitError) -> Bool { lhs._nsError.isEqual(rhs._nsError) }
    public func hash(into hasher: inout Hasher) { hasher.combine(_nsError.code) }
}

extension PKPassKitError.Code {
    /// Matches an error against a code, as in `catch PKPassKitError.Code.X` and `catch PKPassKitError.X`.
    public static func ~= (match: Self, error: any Error) -> Bool { (error as? PKPassKitError)?.code == match }
}

// Lets an NSError in the domain cast to PKPassKitError without Objective-C bridging.
extension PKPassKitError: _ObjectiveCBridgeable {
    public func _bridgeToObjectiveC() -> NSError { _nsError }

    public static func _forceBridgeFromObjectiveC(_ source: NSError, result: inout PKPassKitError?) {
        result = PKPassKitError(_nsError: source)
    }

    public static func _conditionallyBridgeFromObjectiveC(_ source: NSError, result: inout PKPassKitError?) -> Bool {
        guard source.domain == PKPassKitErrorDomain else {
            result = nil
            return false
        }
        result = PKPassKitError(_nsError: source)
        return true
    }

    public static func _unconditionallyBridgeFromObjectiveC(_ source: NSError?) -> PKPassKitError {
        guard let source, source.domain == PKPassKitErrorDomain else { return PKPassKitError(.unknownError) }
        return PKPassKitError(_nsError: source)
    }
}

/// The domain of `PKDisbursementError`s as `NSError`s.
public let PKDisbursementErrorDomain: String = "PKDisbursementErrorDomain"

/// An error about a disbursement request: the card or the recipient.
public struct PKDisbursementError: CustomNSError, Hashable, @unchecked Sendable {
    public enum Code: Int, Sendable, Equatable {
        case unknownError = -1
        case unsupportedCardError = 1
        case recipientContactInvalidError = 2
    }

    public let _nsError: NSError

    public init(_ code: Code, userInfo: [String: Any] = [:]) {
        _nsError = NSError(domain: PKDisbursementErrorDomain, code: code.rawValue, userInfo: userInfo)
    }

    public init(_nsError error: NSError) { _nsError = error }

    public static var errorDomain: String { PKDisbursementErrorDomain }
    public var errorCode: Int { _nsError.code }
    public var errorUserInfo: [String: Any] { _nsError.userInfo }
    /// The code; one it doesn't know reads as `.unknownError`.
    public var code: Code { Code(rawValue: _nsError.code) ?? .unknownError }
    public var userInfo: [String: Any] { _nsError.userInfo }

    public static var unknownError: Code { .unknownError }
    public static var unsupportedCardError: Code { .unsupportedCardError }
    public static var recipientContactInvalidError: Code { .recipientContactInvalidError }

    public static func == (lhs: PKDisbursementError, rhs: PKDisbursementError) -> Bool { lhs._nsError.isEqual(rhs._nsError) }
    public func hash(into hasher: inout Hasher) { hasher.combine(_nsError.code) }
}

extension PKDisbursementError.Code {
    /// Matches an error against a code, as in `catch PKDisbursementError.Code.X` and `catch PKDisbursementError.X`.
    public static func ~= (match: Self, error: any Error) -> Bool { (error as? PKDisbursementError)?.code == match }
}

// Lets an NSError in the domain cast to PKDisbursementError without Objective-C bridging.
extension PKDisbursementError: _ObjectiveCBridgeable {
    public func _bridgeToObjectiveC() -> NSError { _nsError }

    public static func _forceBridgeFromObjectiveC(_ source: NSError, result: inout PKDisbursementError?) {
        result = PKDisbursementError(_nsError: source)
    }

    public static func _conditionallyBridgeFromObjectiveC(_ source: NSError, result: inout PKDisbursementError?) -> Bool {
        guard source.domain == PKDisbursementErrorDomain else {
            result = nil
            return false
        }
        result = PKDisbursementError(_nsError: source)
        return true
    }

    public static func _unconditionallyBridgeFromObjectiveC(_ source: NSError?) -> PKDisbursementError {
        guard let source, source.domain == PKDisbursementErrorDomain else { return PKDisbursementError(.unknownError) }
        return PKDisbursementError(_nsError: source)
    }
}

/// The keys of a `PKPaymentError`'s user info.
public struct PKPaymentErrorKey: RawRepresentable, Hashable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }

    /// The `PKContactField` the error is about.
    public static let contactFieldUserInfoKey = PKPaymentErrorKey(rawValue: "PKPaymentErrorContactField")
    /// The `CNPostalAddress` key (`CNPostalAddressStreetKey`, ...) the error is about.
    public static let postalAddressUserInfoKey = PKPaymentErrorKey(rawValue: "PKPaymentErrorPostalAddress")
}

/// The keys of a `PKDisbursementError`'s user info.
public struct PKDisbursementErrorKey: RawRepresentable, Hashable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }

    /// The `PKContactField` of the recipient the error is about.
    public static let contactFieldUserInfoKey = PKDisbursementErrorKey(rawValue: "PKDisbursementErrorContactField")
}

func _paymentError(_ code: PKPaymentError.Code, _ description: String?, _ info: [String: Any] = [:]) -> any Error {
    var userInfo = info
    if let description { userInfo[NSLocalizedDescriptionKey] = description }
    return PKPaymentError(code, userInfo: userInfo)
}

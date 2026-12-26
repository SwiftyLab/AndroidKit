import CryptoKit
import Foundation

/// A JSON Web Signature in its three parts, as the store signs transactions, renewal info and the app transaction.
/// Store providers make one with `es256(payload:privateKey:keyID:)` or from a compact string they get from their
/// store, and attach it with the types' `signed(_:)`; `VerificationResult`'s `jwsRepresentation`, `headerData`,
/// `payloadData` and `signature` read it.
public struct JSONWebSignature: Hashable, Sendable {
    public var headerData: Data
    public var payloadData: Data
    public var signatureData: Data

    public init(headerData: Data = Data(), payloadData: Data = Data(), signatureData: Data = Data()) {
        self.headerData = headerData
        self.payloadData = payloadData
        self.signatureData = signatureData
    }

    /// Splits a compact JWS, `header.payload.signature` in base64url.
    public init(compactRepresentation: String) throws {
        let parts = compactRepresentation.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3, let header = Data(base64URLEncoded: String(parts[0])),
              let payload = Data(base64URLEncoded: String(parts[1])), let signature = Data(base64URLEncoded: String(parts[2])) else {
            throw VerificationResult<Data>.VerificationError.invalidEncoding
        }
        self.init(headerData: header, payloadData: payload, signatureData: signature)
    }

    /// `header.payload.signature`, each in base64url; empty when nothing is signed.
    public var compactRepresentation: String {
        guard !headerData.isEmpty || !payloadData.isEmpty else { return "" }
        return [headerData, payloadData, signatureData].map { $0.base64URLEncodedString() }.joined(separator: ".")
    }

    /// What the signature covers: the encoded header and payload joined by a dot.
    public var signedData: Data {
        Data("\(headerData.base64URLEncodedString()).\(payloadData.base64URLEncodedString())".utf8)
    }

    /// Signs `payload` with ES256 (P-256 and SHA-256).
    public static func es256(payload: Data, privateKey: P256.Signing.PrivateKey, keyID: String? = nil) throws -> JSONWebSignature {
        var header: [String: String] = ["alg": "ES256", "typ": "JWT"]
        if let keyID { header["kid"] = keyID }
        var jws = JSONWebSignature(headerData: try JSONSerialization.data(withJSONObject: header, options: [.sortedKeys]),
                                   payloadData: payload)
        jws.signatureData = try privateKey.signature(for: jws.signedData).rawRepresentation
        return jws
    }

    /// Whether the signature is a valid ES256 signature of the header and payload by `publicKey`.
    public func isValidSignature(for publicKey: P256.Signing.PublicKey) -> Bool {
        guard let signature = try? P256.Signing.ECDSASignature(rawRepresentation: signatureData) else { return false }
        return publicKey.isValidSignature(signature, for: signedData)
    }

    var ecdsaSignature: P256.Signing.ECDSASignature {
        if let raw = try? P256.Signing.ECDSASignature(rawRepresentation: signatureData) { return raw }
        if let der = try? P256.Signing.ECDSASignature(derRepresentation: signatureData) { return der }
        // Nothing signed: r and s of one, which parses but verifies nothing.
        var one = Data(count: 64)
        one[31] = 1
        one[63] = 1
        return try! P256.Signing.ECDSASignature(rawRepresentation: one)
    }
}

extension Data {
    init?(base64URLEncoded string: String) {
        var text = string.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while text.count % 4 != 0 { text += "=" }
        self.init(base64Encoded: text)
    }

    func base64URLEncodedString() -> String {
        base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

/// The outcome of checking the store's signature on a value.
@frozen public enum VerificationResult<SignedType> {
    case unverified(SignedType, VerificationResult<SignedType>.VerificationError)
    case verified(SignedType)

    /// The value, or the verification error when the signature didn't check out.
    public var payloadValue: SignedType {
        get throws {
            switch self {
            case .verified(let value): return value
            case .unverified(_, let error): throw error
            }
        }
    }

    /// The value, whether or not its signature checked out.
    public var unsafePayloadValue: SignedType {
        switch self {
        case .verified(let value), .unverified(let value, _): value
        }
    }
}

extension VerificationResult {
    /// Why a signature didn't check out.
    public enum VerificationError: Error {
        case revokedCertificate
        case invalidCertificateChain
        case invalidDeviceVerification
        case invalidEncoding
        case invalidSignature
        case missingRequiredProperties
    }
}

extension VerificationResult: Equatable where SignedType: Equatable {}
extension VerificationResult: Hashable where SignedType: Hashable {}

extension VerificationResult: CustomDebugStringConvertible where SignedType: CustomDebugStringConvertible {
    public var debugDescription: String {
        switch self {
        case .verified(let value): "verified: \(value.debugDescription)"
        case .unverified(let value, let error): "unverified (\(error)): \(value.debugDescription)"
        }
    }
}

extension VerificationResult: Sendable where SignedType: Sendable {}

extension VerificationResult.VerificationError: Equatable {}
extension VerificationResult.VerificationError: Hashable {}

extension VerificationResult.VerificationError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .revokedCertificate: "The signing certificate was revoked."
        case .invalidCertificateChain: "The certificate chain isn't valid."
        case .invalidDeviceVerification: "The value wasn't signed for this device."
        case .invalidEncoding: "The signed value couldn't be decoded."
        case .invalidSignature: "The signature doesn't match the value."
        case .missingRequiredProperties: "The signed value lacks required properties."
        }
    }

    public var failureReason: String? { errorDescription }
    public var recoverySuggestion: String? { "Don't grant content for an unverified value." }
}

/// A value the store signs.
protocol StoreSignedValue {
    var signature: JSONWebSignature { get }
    var signedDate: Date { get }
    var deviceVerification: Data { get }
    var deviceVerificationNonce: UUID { get }
}

extension VerificationResult where SignedType == AppTransaction {
    public var jwsRepresentation: String { unsafePayloadValue.signature.compactRepresentation }
    public var headerData: Data { unsafePayloadValue.signature.headerData }
    public var payloadData: Data { unsafePayloadValue.signature.payloadData }
    public var signatureData: Data { unsafePayloadValue.signature.signatureData }
    public var signature: P256.Signing.ECDSASignature { unsafePayloadValue.signature.ecdsaSignature }
    public var signedData: Data { unsafePayloadValue.signature.signedData }
    public var signedDate: Date { unsafePayloadValue.signedDate }
    public var deviceVerification: Data { unsafePayloadValue.deviceVerification }
    public var deviceVerificationNonce: UUID { unsafePayloadValue.deviceVerificationNonce }
}

extension VerificationResult where SignedType == Transaction {
    public var jwsRepresentation: String { unsafePayloadValue.signature.compactRepresentation }
    public var headerData: Data { unsafePayloadValue.signature.headerData }
    public var payloadData: Data { unsafePayloadValue.signature.payloadData }
    public var signatureData: Data { unsafePayloadValue.signature.signatureData }
    public var signature: P256.Signing.ECDSASignature { unsafePayloadValue.signature.ecdsaSignature }
    public var signedData: Data { unsafePayloadValue.signature.signedData }
    public var signedDate: Date { unsafePayloadValue.signedDate }
    public var deviceVerification: Data { unsafePayloadValue.deviceVerification }
    public var deviceVerificationNonce: UUID { unsafePayloadValue.deviceVerificationNonce }
}

extension VerificationResult where SignedType == Product.SubscriptionInfo.RenewalInfo {
    public var jwsRepresentation: String { unsafePayloadValue.signature.compactRepresentation }
    public var headerData: Data { unsafePayloadValue.signature.headerData }
    public var payloadData: Data { unsafePayloadValue.signature.payloadData }
    public var signatureData: Data { unsafePayloadValue.signature.signatureData }
    public var signature: P256.Signing.ECDSASignature { unsafePayloadValue.signature.ecdsaSignature }
    public var signedData: Data { unsafePayloadValue.signature.signedData }
    public var signedDate: Date { unsafePayloadValue.signedDate }
    public var deviceVerification: Data { unsafePayloadValue.deviceVerification }
    public var deviceVerificationNonce: UUID { unsafePayloadValue.deviceVerificationNonce }
}

extension VerificationResult {
    /// Signs `value` with `key` and wraps it as verified, for store providers that sign their own values.
    static func signing(_ value: SignedType, payload: Data, with key: P256.Signing.PrivateKey,
                        attach: (SignedType, JSONWebSignature) -> SignedType) -> VerificationResult<SignedType> {
        guard let jws = try? JSONWebSignature.es256(payload: payload, privateKey: key) else {
            return .unverified(value, .invalidSignature)
        }
        return .verified(attach(value, jws))
    }
}

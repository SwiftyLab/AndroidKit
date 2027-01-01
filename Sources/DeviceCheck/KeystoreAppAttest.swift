import Crypto
import Foundation
import Security

/// Where App Attest's keys are made and used: the Android Keystore, or a stand-in.
package protocol AttestationKeystore: Sendable {
    /// Whether keys can be made at all.
    var isAvailable: Bool { get }
    /// Makes a P-256 signing key under `alias` whose attestation carries `challenge`, and returns its X9.63 public key
    /// and its DER certificate chain, leaf first.
    func generate(alias: String, challenge: Data) throws -> (publicKey: Data, certificates: [Data])
    func contains(alias: String) -> Bool
    /// A DER ECDSA signature over `digest` (a SHA-256) with the key under `alias`.
    func sign(alias: String, digest: Data) throws -> Data
}

/// The Android Keystore, through Security. Off Android it's unavailable.
struct AndroidAttestationKeystore: AttestationKeystore {
    var isAvailable: Bool { SecureHardwareKeys.isAvailable }

    func generate(alias: String, challenge: Data) throws -> (publicKey: Data, certificates: [Data]) {
        let key = try SecureHardwareKeys.generate(for: .signing, attestationChallenge: challenge, alias: alias)
        do {
            return (key.publicX963, try SecureHardwareKeys.certificateChain(alias: alias))
        } catch {
            SecureHardwareKeys.delete(alias: alias)
            throw error
        }
    }

    func contains(alias: String) -> Bool { (try? SecureHardwareKeys.publicKey(alias: alias)) != nil }

    func sign(alias: String, digest: Data) throws -> Data { try SecureHardwareKeys.sign(alias: alias, digest: digest) }
}

/// App Attest on Android Keystore key attestation, the default `DCAppAttestService.provider`. It needs no Play
/// library: the Keystore's attestation is Android's own, and chains to Google's hardware attestation root.
///
/// - `generateKey()` returns a new key ID (32 random bytes, base64). The key itself is made when it's attested, as
///   Android puts the challenge in the key's certificate when it makes the key.
/// - `attestKey(_:clientDataHash:)` makes the key in the Keystore (StrongBox where the device has one) with
///   `clientDataHash` as the attestation challenge, and returns a CBOR attestation object in WebAuthn's
///   `android-key` format: `fmt`, `attStmt` (`alg` -7, `sig`, `x5c` the Keystore's chain) and `authData` (the
///   SHA-256 of the app's package name, flags, a zero counter, and the credential: the key ID and the COSE public
///   key). `sig` is ECDSA with SHA-256 over `authData` followed by `clientDataHash`. A key is attested once.
/// - `generateAssertion(_:clientDataHash:)` returns CBOR `signature` and `authenticatorData` (the package name's
///   hash, flags, and a counter that goes up by one each time), signed the same way.
///
/// A server checks these as a WebAuthn `android-key` attestation and assertion, not as Apple's.
public final class KeystoreAppAttestProvider: AppAttestProvider, @unchecked Sendable {
    private let keystore: any AttestationKeystore
    private let defaults: UserDefaults
    private let appID: @Sendable () -> String
    private let lock = NSLock()

    public convenience init() {
        self.init(keystore: AndroidAttestationKeystore(), defaults: .standard,
                  appID: { Bundle.main.bundleIdentifier ?? ProcessInfo.processInfo.processName })
    }

    /// `defaults` keeps which key IDs were made and each key's counter; `appID` is what `authData` starts with the
    /// hash of.
    package init(keystore: any AttestationKeystore, defaults: UserDefaults, appID: @escaping @Sendable () -> String) {
        self.keystore = keystore
        self.defaults = defaults
        self.appID = appID
    }

    public var isSupported: Bool { keystore.isAvailable }

    public func generateKey() async throws -> String {
        guard isSupported else { throw DCError(.featureUnsupported) }
        var generator = SystemRandomNumberGenerator()
        let raw = Data((0..<32).map { _ in UInt8.random(in: .min ... .max, using: &generator) })
        let keyId = raw.base64EncodedString()
        lock.withLock { defaults.set(0, forKey: Self.counterKey(raw)) }
        return keyId
    }

    public func attestKey(_ keyId: String, clientDataHash: Data) async throws -> Data {
        guard isSupported else { throw DCError(.featureUnsupported) }
        let raw = try knownKey(keyId)
        let alias = Self.alias(raw)
        guard !keystore.contains(alias: alias) else { throw DCError(.invalidKey) }
        let made: (publicKey: Data, certificates: [Data])
        do {
            made = try keystore.generate(alias: alias, challenge: clientDataHash)
        } catch {
            throw DCError(.unknownSystemFailure, userInfo: [NSUnderlyingErrorKey: error as NSError])
        }
        guard made.publicKey.count == 65, made.publicKey.first == 4 else { throw DCError(.unknownSystemFailure) }
        let coseKey = CBOR.map([
            (.int(1), .int(2)), (.int(3), .int(-7)), (.int(-1), .int(1)),
            (.int(-2), .bytes(made.publicKey.subdata(in: 1..<33))), (.int(-3), .bytes(made.publicKey.subdata(in: 33..<65))),
        ])
        var authData = rpIDHash + Data([0x40]) + Self.bigEndian(0)
        authData += Data(count: 16) + Data([0, UInt8(raw.count)]) + raw + coseKey.encoded
        let signature = try sign(alias: alias, authData + clientDataHash)
        return CBOR.map([
            (.text("fmt"), .text("android-key")),
            (.text("attStmt"), .map([
                (.text("alg"), .int(-7)), (.text("sig"), .bytes(signature)),
                (.text("x5c"), .array(made.certificates.map { .bytes($0) })),
            ])),
            (.text("authData"), .bytes(authData)),
        ]).encoded
    }

    public func generateAssertion(_ keyId: String, clientDataHash: Data) async throws -> Data {
        guard isSupported else { throw DCError(.featureUnsupported) }
        let raw = try knownKey(keyId)
        let alias = Self.alias(raw)
        guard keystore.contains(alias: alias) else { throw DCError(.invalidKey) }
        let counter: UInt32 = lock.withLock {
            let next = UInt32(truncatingIfNeeded: defaults.integer(forKey: Self.counterKey(raw)) + 1)
            defaults.set(Int(next), forKey: Self.counterKey(raw))
            return next
        }
        let authenticatorData = rpIDHash + Data([0]) + Self.bigEndian(counter)
        let signature = try sign(alias: alias, authenticatorData + clientDataHash)
        return CBOR.map([(.text("signature"), .bytes(signature)), (.text("authenticatorData"), .bytes(authenticatorData))]).encoded
    }

    /// The raw key ID, for one `generateKey()` made; otherwise `invalidKey`.
    private func knownKey(_ keyId: String) throws -> Data {
        guard let raw = Data(base64Encoded: keyId), raw.count == 32,
              lock.withLock({ defaults.object(forKey: Self.counterKey(raw)) != nil }) else {
            throw DCError(.invalidKey)
        }
        return raw
    }

    private func sign(alias: String, _ message: Data) throws -> Data {
        do {
            return try keystore.sign(alias: alias, digest: Data(SHA256.hash(data: message)))
        } catch {
            throw DCError(.unknownSystemFailure, userInfo: [NSUnderlyingErrorKey: error as NSError])
        }
    }

    private var rpIDHash: Data { Data(SHA256.hash(data: Data(appID().utf8))) }

    private static func hex(_ raw: Data) -> String { raw.map { String(format: "%02x", $0) }.joined() }
    private static func alias(_ raw: Data) -> String { "androidkit.appattest." + hex(raw) }
    private static func counterKey(_ raw: Data) -> String { "androidkit.appattest.counter." + hex(raw) }
    private static func bigEndian(_ value: UInt32) -> Data { withUnsafeBytes(of: value.bigEndian) { Data($0) } }
}

/// Just enough CBOR (RFC 8949) for App Attest's objects: integers, byte and text strings, arrays and maps, with
/// the shortest lengths.
enum CBOR {
    case int(Int)
    case bytes(Data)
    case text(String)
    case array([CBOR])
    case map([(CBOR, CBOR)])

    var encoded: Data {
        switch self {
        case .int(let value) where value >= 0: return Self.head(0, UInt64(value))
        case .int(let value): return Self.head(1, UInt64(-1 - value))
        case .bytes(let data): return Self.head(2, UInt64(data.count)) + data
        case .text(let text): return Self.head(3, UInt64(text.utf8.count)) + Data(text.utf8)
        case .array(let items): return items.reduce(Self.head(4, UInt64(items.count))) { $0 + $1.encoded }
        case .map(let pairs): return pairs.reduce(Self.head(5, UInt64(pairs.count))) { $0 + $1.0.encoded + $1.1.encoded }
        }
    }

    private static func head(_ major: UInt8, _ value: UInt64) -> Data {
        let type = major << 5
        switch value {
        case ..<24: return Data([type | UInt8(value)])
        case ..<0x100: return Data([type | 24, UInt8(value)])
        case ..<0x10000: return Data([type | 25]) + withUnsafeBytes(of: UInt16(value).bigEndian) { Data($0) }
        case ..<0x1_0000_0000: return Data([type | 26]) + withUnsafeBytes(of: UInt32(value).bigEndian) { Data($0) }
        default: return Data([type | 27]) + withUnsafeBytes(of: value.bigEndian) { Data($0) }
        }
    }
}

import Crypto
@testable import DeviceCheck
import Foundation
import Testing

/// The Android Keystore as a test sets it: software P-256 keys, a made-up certificate chain, and the challenge each
/// key was made with.
private final class SoftwareKeystore: AttestationKeystore, @unchecked Sendable {
    private let lock = NSLock()
    private var keys: [String: P256.Signing.PrivateKey] = [:]
    private var challenges: [String: Data] = [:]
    let available: Bool
    static let chain = [Data("leaf certificate".utf8), Data("intermediate certificate".utf8)]

    init(available: Bool = true) { self.available = available }

    var isAvailable: Bool { available }

    func generate(alias: String, challenge: Data) throws -> (publicKey: Data, certificates: [Data]) {
        let key = P256.Signing.PrivateKey()
        lock.withLock {
            keys[alias] = key
            challenges[alias] = challenge
        }
        return (key.publicKey.x963Representation, Self.chain)
    }

    func contains(alias: String) -> Bool { lock.withLock { keys[alias] != nil } }

    func sign(alias: String, digest: Data) throws -> Data {
        guard let key = lock.withLock({ keys[alias] }) else { throw CocoaError(.fileNoSuchFile) }
        return try key.signature(for: DigestOverride(digest)).derRepresentation
    }

    var onlyChallenge: Data? { lock.withLock { challenges.count == 1 ? challenges.values.first : nil } }
}

/// A SHA-256 that's already been computed, as the Keystore's `NONEwithECDSA` signs.
private struct DigestOverride: Digest {
    static let byteCount = 32
    let bytes: [UInt8]
    init(_ data: Data) { bytes = Array(data) }
    func withUnsafeBytes<R>(_ body: (UnsafeRawBufferPointer) throws -> R) rethrows -> R { try bytes.withUnsafeBytes(body) }
    func makeIterator() -> Array<UInt8>.Iterator { bytes.makeIterator() }
    var description: String { "digest" }
}

/// A decoded CBOR value: what a server reads from an attestation or assertion.
private indirect enum Decoded: Equatable {
    case int(Int), bytes(Data), text(String), array([Decoded]), map([Decoded: Decoded])

    subscript(key: String) -> Decoded? { if case .map(let pairs) = self { return pairs[.text(key)] } else { return nil } }
    subscript(key: Int) -> Decoded? { if case .map(let pairs) = self { return pairs[.int(key)] } else { return nil } }
    var data: Data? { if case .bytes(let data) = self { return data } else { return nil } }

    static func read(_ data: Data) throws -> Decoded {
        var bytes = Array(data)[...]
        let value = try read(&bytes)
        guard bytes.isEmpty else { throw CocoaError(.coderReadCorrupt) }
        return value
    }

    private static func read(_ bytes: inout ArraySlice<UInt8>) throws -> Decoded {
        guard let first = bytes.popFirst() else { throw CocoaError(.coderReadCorrupt) }
        let info = first & 0x1f
        var value = UInt64(info)
        if info >= 24 {
            let count = 1 << Int(info - 24)
            guard info <= 27, bytes.count >= count else { throw CocoaError(.coderReadCorrupt) }
            value = bytes.prefix(count).reduce(0) { $0 << 8 | UInt64($1) }
            bytes = bytes.dropFirst(count)
        }
        let length = Int(value)
        switch first >> 5 {
        case 0: return .int(length)
        case 1: return .int(-1 - length)
        case 2, 3:
            guard bytes.count >= length else { throw CocoaError(.coderReadCorrupt) }
            let content = Data(bytes.prefix(length))
            bytes = bytes.dropFirst(length)
            return first >> 5 == 2 ? .bytes(content) : .text(String(decoding: content, as: UTF8.self))
        case 4: return .array(try (0..<length).map { _ in try read(&bytes) })
        case 5:
            var pairs: [Decoded: Decoded] = [:]
            for _ in 0..<length {
                let key = try read(&bytes)
                pairs[key] = try read(&bytes)
            }
            return .map(pairs)
        default: throw CocoaError(.coderReadCorrupt)
        }
    }
}

extension Decoded: Hashable {}

@Suite struct KeystoreAppAttestTests {
    private let appID = "com.example.attesting"
    private let clientDataHash = Data(SHA256.hash(data: Data("challenge from the server".utf8)))

    private func provider(_ keystore: SoftwareKeystore, defaults: UserDefaults) -> KeystoreAppAttestProvider {
        let appID = appID
        return KeystoreAppAttestProvider(keystore: keystore, defaults: defaults, appID: { appID })
    }

    private func withDefaults(_ body: (UserDefaults) async throws -> Void) async throws {
        let suite = "KeystoreAppAttestTests." + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        try await body(defaults)
    }

    private func verify(_ signature: Data?, of message: Data, with publicKey: P256.Signing.PublicKey) throws -> Bool {
        let signature = try P256.Signing.ECDSASignature(derRepresentation: try #require(signature))
        return publicKey.isValidSignature(signature, for: message)
    }

    @Test func anAttestationCarriesTheKeystoresProofOfTheKeyAndTheChallenge() async throws {
        try await withDefaults { defaults in
            let keystore = SoftwareKeystore()
            let attest = provider(keystore, defaults: defaults)
            #expect(attest.isSupported)
            let keyId = try await attest.generateKey()
            let rawId = try #require(Data(base64Encoded: keyId))
            #expect(rawId.count == 32)

            let object = try Decoded.read(try await attest.attestKey(keyId, clientDataHash: clientDataHash))
            #expect(object["fmt"] == .text("android-key"))
            #expect(keystore.onlyChallenge == clientDataHash)
            let statement = try #require(object["attStmt"])
            #expect(statement["alg"] == .int(-7))
            #expect(statement["x5c"] == .array(SoftwareKeystore.chain.map { .bytes($0) }))

            let authData = try #require(object["authData"]?.data)
            #expect(authData.prefix(32) == Data(SHA256.hash(data: Data(appID.utf8))))
            #expect(authData[32] == 0x40)
            #expect(authData.subdata(in: 33..<37) == Data([0, 0, 0, 0]))
            #expect(authData.subdata(in: 37..<53) == Data(count: 16))
            #expect(authData.subdata(in: 53..<55) == Data([0, 32]))
            #expect(authData.subdata(in: 55..<87) == rawId)
            let coseKey = try Decoded.read(authData.subdata(in: 87..<authData.count))
            #expect(coseKey[1] == .int(2) && coseKey[3] == .int(-7) && coseKey[-1] == .int(1))
            let x963 = Data([4]) + (try #require(coseKey[-2]?.data)) + (try #require(coseKey[-3]?.data))
            let publicKey = try P256.Signing.PublicKey(x963Representation: x963)
            #expect(try verify(statement["sig"]?.data, of: authData + clientDataHash, with: publicKey))
        }
    }

    @Test func assertionsAreSignedWithTheAttestedKeyAndCountUp() async throws {
        try await withDefaults { defaults in
            let attest = provider(SoftwareKeystore(), defaults: defaults)
            let keyId = try await attest.generateKey()
            let object = try Decoded.read(try await attest.attestKey(keyId, clientDataHash: clientDataHash))
            let authData = try #require(object["authData"]?.data)
            let coseKey = try Decoded.read(authData.subdata(in: 87..<authData.count))
            let publicKey = try P256.Signing.PublicKey(
                x963Representation: Data([4]) + (try #require(coseKey[-2]?.data)) + (try #require(coseKey[-3]?.data)))

            for expected: UInt8 in [1, 2] {
                let request = Data(SHA256.hash(data: Data("request \(expected)".utf8)))
                let assertion = try Decoded.read(try await attest.generateAssertion(keyId, clientDataHash: request))
                let authenticatorData = try #require(assertion["authenticatorData"]?.data)
                #expect(authenticatorData.count == 37)
                #expect(authenticatorData.prefix(32) == authData.prefix(32))
                #expect(authenticatorData.suffix(4) == Data([0, 0, 0, expected]))
                #expect(try verify(assertion["signature"]?.data, of: authenticatorData + request, with: publicKey))
            }
        }
    }

    @Test func theCounterOutlivesTheProvider() async throws {
        try await withDefaults { defaults in
            let keystore = SoftwareKeystore()
            let keyId = try await provider(keystore, defaults: defaults).generateKey()
            _ = try await provider(keystore, defaults: defaults).attestKey(keyId, clientDataHash: clientDataHash)
            _ = try await provider(keystore, defaults: defaults).generateAssertion(keyId, clientDataHash: clientDataHash)
            let second = try Decoded.read(try await provider(keystore, defaults: defaults)
                .generateAssertion(keyId, clientDataHash: clientDataHash))
            #expect(second["authenticatorData"]?.data?.suffix(4) == Data([0, 0, 0, 2]))
        }
    }

    @Test func aKeyIsAttestedOnce() async throws {
        try await withDefaults { defaults in
            let attest = provider(SoftwareKeystore(), defaults: defaults)
            let keyId = try await attest.generateKey()
            _ = try await attest.attestKey(keyId, clientDataHash: clientDataHash)
            await #expect(throws: DCError(.invalidKey)) { try await attest.attestKey(keyId, clientDataHash: clientDataHash) }
        }
    }

    @Test func keysItDidntMakeOrAttestAreInvalid() async throws {
        try await withDefaults { defaults in
            let attest = provider(SoftwareKeystore(), defaults: defaults)
            let madeUp = Data(repeating: 7, count: 32).base64EncodedString()
            await #expect(throws: DCError(.invalidKey)) { try await attest.attestKey(madeUp, clientDataHash: clientDataHash) }
            await #expect(throws: DCError(.invalidKey)) { try await attest.attestKey("not base64", clientDataHash: clientDataHash) }
            let unattested = try await attest.generateKey()
            await #expect(throws: DCError(.invalidKey)) {
                try await attest.generateAssertion(unattested, clientDataHash: clientDataHash)
            }
        }
    }

    @Test func withoutAKeystoreAppAttestIsUnsupported() async throws {
        try await withDefaults { defaults in
            let attest = provider(SoftwareKeystore(available: false), defaults: defaults)
            #expect(!attest.isSupported)
            await #expect(throws: DCError(.featureUnsupported)) { try await attest.generateKey() }
        }
    }
}

extension DeviceCheckTests {
    @Test func appAttestUsesTheKeystoreByDefault() {
        #expect(DCAppAttestService.provider is KeystoreAppAttestProvider)
        #expect(DCDevice.provider is PlayIntegrityDeviceCheckProvider)
    }
}

import Foundation

/// What answers DCDevice on Android: a device attestation service, such as Play Integrity. AndroidKit has none
/// built in (Play Integrity needs Google Play services' library), so the default, `UnsupportedDeviceCheckProvider`,
/// reports the feature unsupported. App Attest is answered by `KeystoreAppAttestProvider`, on the Android
/// Keystore's key attestation. Set `DCDevice.provider` or `DCAppAttestService.provider` to use another service.
/// Your server must verify the tokens, attestations and assertions it makes, which differ from Apple's.
public protocol DeviceCheckProvider: AnyObject, Sendable {
    var isSupported: Bool { get }
    /// A token identifying the device to your server.
    func generateToken() async throws -> Data
}

/// What answers DCAppAttestService: key generation, key attestation and assertions.
public protocol AppAttestProvider: AnyObject, Sendable {
    var isSupported: Bool { get }
    func generateKey() async throws -> String
    func attestKey(_ keyId: String, clientDataHash: Data) async throws -> Data
    func generateAssertion(_ keyId: String, clientDataHash: Data) async throws -> Data
}

/// DCDevice's default: no device check service. `isSupported` is false and every call throws
/// `DCError.featureUnsupported`.
public final class UnsupportedDeviceCheckProvider: DeviceCheckProvider, AppAttestProvider {
    public init() {}
    public var isSupported: Bool { false }
    public func generateToken() async throws -> Data { throw DCError(.featureUnsupported) }
    public func generateKey() async throws -> String { throw DCError(.featureUnsupported) }
    public func attestKey(_ keyId: String, clientDataHash: Data) async throws -> Data { throw DCError(.featureUnsupported) }
    public func generateAssertion(_ keyId: String, clientDataHash: Data) async throws -> Data { throw DCError(.featureUnsupported) }
}

/// A value read and written under a lock.
final class Locked<Value>: @unchecked Sendable {
    private var value: Value
    private let lock = NSLock()
    init(_ value: Value) { self.value = value }
    var wrapped: Value {
        get { lock.withLock { value } }
        set { lock.withLock { value = newValue } }
    }
}

/// Runs an async call and hands its result to a completion handler, as the callback forms of the API do.
func complete<T: Sendable>(_ completion: @escaping @Sendable (T?, (any Error)?) -> Void, _ body: @escaping @Sendable () async throws -> T) {
    Task {
        do { completion(try await body(), nil) } catch { completion(nil, error) }
    }
}

/// A token that identifies the device to your server, from the `DeviceCheckProvider` installed.
open class DCDevice: NSObject, @unchecked Sendable {
    public static let current = DCDevice()

    /// The device check service. AndroidKit only: Android has no built-in one.
    public static var provider: any DeviceCheckProvider {
        get { storage.wrapped }
        set { storage.wrapped = newValue }
    }
    private static let storage = Locked<any DeviceCheckProvider>(UnsupportedDeviceCheckProvider())

    open var isSupported: Bool { Self.provider.isSupported }

    /// Calls `completion` on another thread with the token, or with `DCError.featureUnsupported` when there's
    /// no provider.
    open func generateToken(completionHandler completion: @escaping @Sendable (Data?, (any Error)?) -> Void) {
        let provider = Self.provider
        complete(completion) { try await provider.generateToken() }
    }

    open func generateToken() async throws -> Data {
        try await Self.provider.generateToken()
    }
}

/// App Attest's keys, attestations and assertions, from the `AppAttestProvider` installed.
open class DCAppAttestService: NSObject, @unchecked Sendable {
    public static let shared = DCAppAttestService()

    /// The attestation service. AndroidKit only: `KeystoreAppAttestProvider` by default.
    public static var provider: any AppAttestProvider {
        get { storage.wrapped }
        set { storage.wrapped = newValue }
    }
    private static let storage = Locked<any AppAttestProvider>(KeystoreAppAttestProvider())

    open var isSupported: Bool { Self.provider.isSupported }

    open func generateKey(completionHandler: @escaping @Sendable (String?, (any Error)?) -> Void) {
        let provider = Self.provider
        complete(completionHandler) { try await provider.generateKey() }
    }

    open func generateKey() async throws -> String {
        try await Self.provider.generateKey()
    }

    open func attestKey(_ keyId: String, clientDataHash: Data, completionHandler: @escaping @Sendable (Data?, (any Error)?) -> Void) {
        let provider = Self.provider
        complete(completionHandler) { try await provider.attestKey(keyId, clientDataHash: clientDataHash) }
    }

    open func attestKey(_ keyId: String, clientDataHash: Data) async throws -> Data {
        try await Self.provider.attestKey(keyId, clientDataHash: clientDataHash)
    }

    open func generateAssertion(_ keyId: String, clientDataHash: Data, completionHandler: @escaping @Sendable (Data?, (any Error)?) -> Void) {
        let provider = Self.provider
        complete(completionHandler) { try await provider.generateAssertion(keyId, clientDataHash: clientDataHash) }
    }

    open func generateAssertion(_ keyId: String, clientDataHash: Data) async throws -> Data {
        try await Self.provider.generateAssertion(keyId, clientDataHash: clientDataHash)
    }
}

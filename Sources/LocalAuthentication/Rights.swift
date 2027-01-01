// Rights: an authorization that the user grants by authenticating (LARight), and rights kept across launches with
// a Keystore key and a secret (LARightStore, LAPersistedRight). The prompt is LAContext's; a persisted right's
// record is a keychain item, and its key a P-256 key in the Android Keystore.

import Foundation
import Security
import UIKitPlatform

/// What the user must authenticate with to authorize a right when it needs biometry and they can't use it.
open class LABiometryFallbackRequirement: NSObject, @unchecked Sendable {
    let allowsPasscode: Bool

    init(allowsPasscode: Bool) {
        self.allowsPasscode = allowsPasscode
        super.init()
    }

    private static let none = LABiometryFallbackRequirement(allowsPasscode: false)
    private static let passcode = LABiometryFallbackRequirement(allowsPasscode: true)

    /// No fallback: biometry only.
    open class var `default`: LABiometryFallbackRequirement { none }
    /// The screen lock's PIN, pattern or password.
    open class var devicePasscode: LABiometryFallbackRequirement { passcode }
}

/// What the user must authenticate with to authorize a right.
open class LAAuthenticationRequirement: NSObject, @unchecked Sendable {
    let mode: LAAuthenticationMode
    /// Whether the right is bound to the biometrics enrolled when it's made.
    let bindsToEnrolledSet: Bool

    init(mode: LAAuthenticationMode, bindsToEnrolledSet: Bool = false) {
        self.mode = mode
        self.bindsToEnrolledSet = bindsToEnrolledSet
        super.init()
    }

    /// A biometric or the screen lock.
    open class var `default`: LAAuthenticationRequirement { LAAuthenticationRequirement(mode: .biometricsOrPasscode) }
    /// A strong biometric.
    open class var biometry: LAAuthenticationRequirement { LAAuthenticationRequirement(mode: .biometrics) }
    /// A strong biometric of those enrolled now: the right can't be authorized once the set changes.
    open class var biometryCurrentSet: LAAuthenticationRequirement {
        LAAuthenticationRequirement(mode: .biometrics, bindsToEnrolledSet: true)
    }

    /// A strong biometric, or `fallback`.
    @discardableResult
    open class func biometry(fallback: LABiometryFallbackRequirement) -> Self {
        let made = LAAuthenticationRequirement(mode: fallback.allowsPasscode ? .biometricsOrPasscode : .biometrics)
        guard let typed = made as? Self else {
            fatalError("LocalAuthentication: biometry(fallback:) makes LAAuthenticationRequirement, not a subclass")
        }
        return typed
    }

    var rawMode: Int {
        switch mode {
        case .biometrics: bindsToEnrolledSet ? 2 : 1
        case .biometricsOrPasscode: 0
        case .passcode: 3
        }
    }

    convenience init?(rawMode: Int) {
        switch rawMode {
        case 0: self.init(mode: .biometricsOrPasscode)
        case 1: self.init(mode: .biometrics)
        case 2: self.init(mode: .biometrics, bindsToEnrolledSet: true)
        case 3: self.init(mode: .passcode)
        default: return nil
        }
    }
}

/// An authorization the user grants by authenticating, held until `deauthorize()` or until the right is released.
open class LARight: NSObject, @unchecked Sendable {
    let requirement: LAAuthenticationRequirement
    let authenticator: LAAuthenticator
    private let lock = NSLock()
    private var current: LARight.State = .notAuthorized
    private var context: LAContext?
    private var customTag = 0
    /// The enrolled biometrics a `biometryCurrentSet` right is bound to.
    var enrolledSet: Data?

    /// A right that needs `LAAuthenticationRequirement.default`.
    public override convenience init() {
        self.init(requirement: .default)
    }

    public convenience init(requirement: LAAuthenticationRequirement) {
        self.init(requirement: requirement, authenticator: .system)
    }

    init(requirement: LAAuthenticationRequirement, authenticator: LAAuthenticator, enrolledSet: Data? = nil) {
        self.requirement = requirement
        self.authenticator = authenticator
        self.enrolledSet = requirement.bindsToEnrolledSet ? (enrolledSet ?? authenticator.enrollmentHash()) : nil
        super.init()
    }

    /// Where the right is.
    open var state: LARight.State { lock.withLock { current } }

    /// A number the app can use to tell rights apart.
    open var tag: Int {
        get { lock.withLock { customTag } }
        set { lock.withLock { customTag = newValue } }
    }

    /// Asks the user to authenticate, showing `localizedReason`, and authorizes the right if they do. The completion
    /// gets nil or the `LAError`, on a background queue.
    open func authorize(localizedReason: String, completion handler: @escaping @Sendable ((any Error)?) -> Void) {
        let (context, already) = lock.withLock { () -> (LAContext, Bool) in
            if current == .authorized, let context { return (context, true) }
            let made = LAContext(authenticator: authenticator)
            context = made
            current = .authorizing
            return (made, false)
        }
        if already { return DispatchQueue.global().async { handler(nil) } }
        if let failure = enrolledSetFailure() {
            lock.withLock { current = .notAuthorized }
            return DispatchQueue.global().async { handler(failure) }
        }
        context.evaluate(requirement.mode, reason: localizedReason, measuringDomainState: false) { [weak self] result in
            guard let self else { return handler(LAAuthenticator.error(.appCancel)) }
            let error: LAError? = self.lock.withLock {
                switch result {
                case .success:
                    self.current = .authorized
                    return nil
                case .failure(let error):
                    self.current = .notAuthorized
                    self.context = nil
                    return error
                }
            }
            DispatchQueue.global().async { handler(error) }
        }
    }

    open func authorize(localizedReason: String) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            authorize(localizedReason: localizedReason) { error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume() }
            }
        }
    }

    /// Whether the right could be authorized now; the completion gets nil or the `LAError` that would stop it.
    open func checkCanAuthorize(completion handler: @escaping @Sendable ((any Error)?) -> Void) {
        let failure = enrolledSetFailure() ?? authenticator.failure(requirement.mode).map(LAAuthenticator.error)
        DispatchQueue.global().async { handler(failure) }
    }

    open func checkCanAuthorize() async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            checkCanAuthorize { error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume() }
            }
        }
    }

    /// Takes the authorization back; a prompt still showing is dismissed.
    open func deauthorize(completion handler: @escaping @Sendable () -> Void) {
        let context = lock.withLock { () -> LAContext? in
            defer {
                self.context = nil
                current = .notAuthorized
            }
            return self.context
        }
        context?.invalidate()
        DispatchQueue.global().async { handler() }
    }

    open func deauthorize() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            deauthorize { continuation.resume() }
        }
    }

    /// For a `biometryCurrentSet` right, the error once the enrolled biometrics changed.
    private func enrolledSetFailure() -> LAError? {
        guard requirement.bindsToEnrolledSet else { return nil }
        guard let enrolledSet, authenticator.enrollmentHash() == enrolledSet else {
            return LAError(.biometryNotEnrolled, userInfo: [NSLocalizedDescriptionKey: "The enrolled biometrics changed."])
        }
        return nil
    }

    /// Throws unless `right` is there and authorized.
    static func requireAuthorized(_ right: LARight?) throws {
        guard right?.state == .authorized else {
            throw LAError(.authenticationFailed, userInfo: [NSLocalizedDescriptionKey: "The right isn't authorized."])
        }
    }
}

extension LARight {
    /// Where a right is.
    public enum State: Int, Sendable, Equatable, Hashable {
        case unknown = 0
        case authorizing = 1
        case authorized = 2
        case notAuthorized = 3
    }
}

// MARK: Persisted rights

/// A right kept in `LARightStore`, with a private key and a secret that can be used while it's authorized.
open class LAPersistedRight: LARight, @unchecked Sendable {
    let identifier: String
    private var privateKey: LAPrivateKey!
    private var storedSecret: LASecret!

    init(identifier: String, requirement: LAAuthenticationRequirement, authenticator: LAAuthenticator, enrolledSet: Data?,
         key: SecKey, secret: Data?) {
        self.identifier = identifier
        super.init(requirement: requirement, authenticator: authenticator, enrolledSet: enrolledSet)
        privateKey = LAPrivateKey(key: key, right: self)
        storedSecret = LASecret(data: secret, right: self)
    }

    /// The right's P-256 key, in the Android Keystore.
    open var key: LAPrivateKey { privateKey }
    /// The secret saved with the right.
    open var secret: LASecret { storedSecret }
}

/// Data saved with a persisted right, readable while the right is authorized.
open class LASecret: NSObject, @unchecked Sendable {
    private let data: Data?
    private weak var right: LARight?

    init(data: Data?, right: LARight) {
        self.data = data
        self.right = right
        super.init()
    }

    /// The secret; fails unless the right is authorized, or with `errSecItemNotFound` when none was saved.
    open func loadData(completion handler: @escaping @Sendable (Data?, (any Error)?) -> Void) {
        let result = Result { () throws -> Data in
            try LARight.requireAuthorized(right)
            guard let data else { throw secError(errSecItemNotFound) }
            return data
        }
        DispatchQueue.global().async {
            switch result {
            case .success(let data): handler(data, nil)
            case .failure(let error): handler(nil, error)
            }
        }
    }

    /// The secret, as `loadData(completion:)` gives it.
    public var rawData: Data {
        get async throws {
            try await withCheckedThrowingContinuation { continuation in
                loadData { data, error in
                    if let data { continuation.resume(returning: data) } else { continuation.resume(throwing: error ?? secError(errSecItemNotFound)) }
                }
            }
        }
    }
}

/// A persisted right's private key: it signs, decrypts and agrees keys while the right is authorized.
open class LAPrivateKey: NSObject, @unchecked Sendable {
    let secKey: SecKey
    private weak var right: LARight?
    private lazy var publicHalf = LAPublicKey(key: SecKeyCopyPublicKey(secKey) ?? secKey)

    init(key: SecKey, right: LARight) {
        secKey = key
        self.right = right
        super.init()
    }

    /// Its public key.
    open var publicKey: LAPublicKey { publicHalf }

    open func canSign(using algorithm: SecKeyAlgorithm) -> Bool { SecKeyIsAlgorithmSupported(secKey, .sign, algorithm) }
    open func canDecrypt(using algorithm: SecKeyAlgorithm) -> Bool { SecKeyIsAlgorithmSupported(secKey, .decrypt, algorithm) }
    open func canExchangeKeys(using algorithm: SecKeyAlgorithm) -> Bool { SecKeyIsAlgorithmSupported(secKey, .keyExchange, algorithm) }

    open func sign(_ data: Data, algorithm: SecKeyAlgorithm, completion handler: @escaping @Sendable (Data?, (any Error)?) -> Void) {
        run(handler) { key, error in SecKeyCreateSignature(key, algorithm, data as CFData, error) }
    }

    open func sign(_ data: Data, algorithm: SecKeyAlgorithm) async throws -> Data {
        try await asyncData { sign(data, algorithm: algorithm, completion: $0) }
    }

    open func decrypt(_ data: Data, algorithm: SecKeyAlgorithm, completion handler: @escaping @Sendable (Data?, (any Error)?) -> Void) {
        run(handler) { key, error in SecKeyCreateDecryptedData(key, algorithm, data as CFData, error) }
    }

    open func decrypt(_ data: Data, algorithm: SecKeyAlgorithm) async throws -> Data {
        try await asyncData { decrypt(data, algorithm: algorithm, completion: $0) }
    }

    /// Agrees a key with another party's public key, given as its X9.63 bytes.
    open func exchangeKeys(publicKey: Data, algorithm: SecKeyAlgorithm, parameters: [AnyHashable: Any],
                           completion handler: @escaping @Sendable (Data?, (any Error)?) -> Void) {
        let attributes: [String: Any] = [kSecAttrKeyType: kSecAttrKeyTypeECSECPrimeRandom, kSecAttrKeyClass: kSecAttrKeyClassPublic]
        let options = parameters as CFDictionary
        run(handler) { key, error in
            guard let other = SecKeyCreateWithData(publicKey as CFData, attributes as CFDictionary, error) else { return nil }
            return SecKeyCopyKeyExchangeResult(key, algorithm, other, options, error)
        }
    }

    open func exchangeKeys(publicKey: Data, algorithm: SecKeyAlgorithm, parameters: [AnyHashable: Any]) async throws -> Data {
        nonisolated(unsafe) let parameters = parameters
        return try await asyncData { exchangeKeys(publicKey: publicKey, algorithm: algorithm, parameters: parameters, completion: $0) }
    }

    private func run(_ handler: @escaping @Sendable (Data?, (any Error)?) -> Void,
                     _ body: (SecKey, UnsafeMutablePointer<Unmanaged<CFError>?>) -> CFData?) {
        let result = Result { () throws -> Data in
            try LARight.requireAuthorized(right)
            return try keyCall(secKey, body)
        }
        DispatchQueue.global().async {
            switch result {
            case .success(let data): handler(data, nil)
            case .failure(let error): handler(nil, error)
            }
        }
    }
}

/// A persisted right's public key, which anyone may use.
open class LAPublicKey: NSObject, @unchecked Sendable {
    let secKey: SecKey

    init(key: SecKey) {
        secKey = key
        super.init()
    }

    open func canEncrypt(using algorithm: SecKeyAlgorithm) -> Bool { SecKeyIsAlgorithmSupported(secKey, .encrypt, algorithm) }
    open func canVerify(using algorithm: SecKeyAlgorithm) -> Bool { SecKeyIsAlgorithmSupported(secKey, .verify, algorithm) }

    /// Its X9.63 bytes.
    open func exportBytes(completion handler: @escaping @Sendable (Data?, (any Error)?) -> Void) {
        let result = Result { try keyCall(secKey) { key, error in SecKeyCopyExternalRepresentation(key, error) } }
        DispatchQueue.global().async { Self.finish(result, handler) }
    }

    /// Its X9.63 bytes.
    public var bytes: Data {
        get async throws { try await asyncData { exportBytes(completion: $0) } }
    }

    open func encrypt(_ data: Data, algorithm: SecKeyAlgorithm, completion handler: @escaping @Sendable (Data?, (any Error)?) -> Void) {
        let result = Result { try keyCall(secKey) { key, error in SecKeyCreateEncryptedData(key, algorithm, data as CFData, error) } }
        DispatchQueue.global().async { Self.finish(result, handler) }
    }

    open func encrypt(_ data: Data, algorithm: SecKeyAlgorithm) async throws -> Data {
        try await asyncData { encrypt(data, algorithm: algorithm, completion: $0) }
    }

    /// Checks `signature`; the completion gets nil when it's the key's, or the error (`errSecVerifyFailed`).
    open func verify(_ signedData: Data, signature: Data, algorithm: SecKeyAlgorithm,
                     completion handler: @escaping @Sendable ((any Error)?) -> Void) {
        var error: Unmanaged<CFError>?
        let valid = SecKeyVerifySignature(secKey, algorithm, signedData as CFData, signature as CFData, &error)
        let failure: (any Error)? = valid ? nil : (error?.takeRetainedValue() ?? secError(errSecVerifyFailed))
        DispatchQueue.global().async { handler(failure) }
    }

    open func verify(_ signedData: Data, signature: Data, algorithm: SecKeyAlgorithm) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            verify(signedData, signature: signature, algorithm: algorithm) { error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume() }
            }
        }
    }

    private static func finish(_ result: Result<Data, any Error>, _ handler: @Sendable (Data?, (any Error)?) -> Void) {
        switch result {
        case .success(let data): handler(data, nil)
        case .failure(let error): handler(nil, error)
        }
    }
}

/// Where persisted rights are kept: one record per identifier, and a Keystore key per right. Tests use their own.
protocol LARightRecords: Sendable {
    func load(_ identifier: String) throws -> LARightRecord?
    func save(_ record: LARightRecord) throws
    func remove(_ identifier: String) throws
    func identifiers() throws -> [String]
    /// A new P-256 key for signing, decryption and key agreement, and its alias.
    func makeKey() throws -> (alias: String, key: SecKey)
    func key(alias: String) -> SecKey?
    func deleteKey(alias: String)
}

struct LARightRecord: Codable, Equatable, Sendable {
    var identifier: String
    var requirement: Int
    var keyAlias: String
    var enrolledSet: Data?
    var secret: Data?
}

/// Rights kept across launches: each as a keychain item (a generic password of the service
/// `androidkit.localauthentication.rights`) that names its Keystore key and holds its secret.
open class LARightStore: NSObject, @unchecked Sendable {
    private let records: any LARightRecords
    private let authenticator: LAAuthenticator
    private let lock = NSLock()

    init(records: any LARightRecords, authenticator: LAAuthenticator) {
        self.records = records
        self.authenticator = authenticator
        super.init()
    }

    private static let sharedStore = LARightStore(records: KeychainRightRecords(), authenticator: .system)

    /// The app's store.
    open class var shared: LARightStore { sharedStore }

    /// The right saved under `identifier`; `errSecItemNotFound` if there's none.
    open func right(forIdentifier identifier: String, completion handler: @escaping @Sendable (LAPersistedRight?, (any Error)?) -> Void) {
        respond(handler) { [self] in
            guard let record = try records.load(identifier) else { throw secError(errSecItemNotFound) }
            return try persisted(record)
        }
    }

    open func right(forIdentifier identifier: String) async throws -> LAPersistedRight {
        try await asyncRight { right(forIdentifier: identifier, completion: $0) }
    }

    /// Saves `right` under `identifier`, with a new key; `errSecDuplicateItem` if the identifier is taken.
    open func saveRight(_ right: LARight, identifier: String, completion handler: @escaping @Sendable (LAPersistedRight?, (any Error)?) -> Void) {
        save(right, identifier: identifier, secret: nil, handler)
    }

    open func saveRight(_ right: LARight, identifier: String) async throws -> LAPersistedRight {
        try await asyncRight { saveRight(right, identifier: identifier, completion: $0) }
    }

    /// Saves `right` under `identifier` with a secret, readable through the persisted right's `secret`.
    open func saveRight(_ right: LARight, identifier: String, secret: Data,
                        completion handler: @escaping @Sendable (LAPersistedRight?, (any Error)?) -> Void) {
        save(right, identifier: identifier, secret: secret, handler)
    }

    open func saveRight(_ right: LARight, identifier: String, secret: Data) async throws -> LAPersistedRight {
        try await asyncRight { saveRight(right, identifier: identifier, secret: secret, completion: $0) }
    }

    open func removeRight(_ right: LAPersistedRight, completion handler: @escaping @Sendable ((any Error)?) -> Void) {
        removeRight(forIdentifier: right.identifier, completion: handler)
    }

    open func removeRight(_ right: LAPersistedRight) async throws {
        try await asyncVoid { removeRight(right, completion: $0) }
    }

    /// Removes the right saved under `identifier` and deletes its key; `errSecItemNotFound` if there's none.
    open func removeRight(forIdentifier identifier: String, completion handler: @escaping @Sendable ((any Error)?) -> Void) {
        respondVoid(handler) { [self] in
            guard let record = try records.load(identifier) else { throw secError(errSecItemNotFound) }
            try records.remove(identifier)
            records.deleteKey(alias: record.keyAlias)
        }
    }

    open func removeRight(forIdentifier identifier: String) async throws {
        try await asyncVoid { removeRight(forIdentifier: identifier, completion: $0) }
    }

    /// Removes every right the app saved.
    open func removeAllRights(completion handler: @escaping @Sendable ((any Error)?) -> Void) {
        respondVoid(handler) { [self] in
            for identifier in try records.identifiers() {
                if let record = try records.load(identifier) {
                    try records.remove(identifier)
                    records.deleteKey(alias: record.keyAlias)
                }
            }
        }
    }

    open func removeAllRights() async throws {
        try await asyncVoid { removeAllRights(completion: $0) }
    }

    private func save(_ right: LARight, identifier: String, secret: Data?,
                      _ handler: @escaping @Sendable (LAPersistedRight?, (any Error)?) -> Void) {
        respond(handler) { [self] in
            guard try records.load(identifier) == nil else { throw secError(errSecDuplicateItem) }
            let (alias, _) = try records.makeKey()
            let record = LARightRecord(identifier: identifier, requirement: right.requirement.rawMode, keyAlias: alias,
                                       enrolledSet: right.enrolledSet, secret: secret)
            do {
                try records.save(record)
            } catch {
                records.deleteKey(alias: alias)
                throw error
            }
            return try persisted(record)
        }
    }

    private func persisted(_ record: LARightRecord) throws -> LAPersistedRight {
        guard let requirement = LAAuthenticationRequirement(rawMode: record.requirement), let key = records.key(alias: record.keyAlias) else {
            throw secError(errSecItemNotFound)
        }
        return LAPersistedRight(identifier: record.identifier, requirement: requirement, authenticator: authenticator,
                                enrolledSet: record.enrolledSet, key: key, secret: record.secret)
    }

    /// Runs `body` under the store's lock, then calls the handler on a background queue.
    private func respond(_ handler: @escaping @Sendable (LAPersistedRight?, (any Error)?) -> Void,
                         _ body: @escaping () throws -> LAPersistedRight) {
        let result = lock.withLock { Result(catching: body) }
        DispatchQueue.global().async {
            switch result {
            case .success(let right): handler(right, nil)
            case .failure(let error): handler(nil, error)
            }
        }
    }

    private func respondVoid(_ handler: @escaping @Sendable ((any Error)?) -> Void, _ body: @escaping () throws -> Void) {
        let result = lock.withLock { Result(catching: body) }
        let error: (any Error)? = if case .failure(let error) = result { error } else { nil }
        DispatchQueue.global().async { handler(error) }
    }
}

/// The records as keychain items, and the keys in the Keystore (`SecureHardwareKeys`).
struct KeychainRightRecords: LARightRecords {
    static let service = "androidkit.localauthentication.rights"
    static let aliasPrefix = SecureHardwareKeys.aliasPrefix + "right."

    private func query(_ identifier: String?) -> [String: Any] {
        var query: [String: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: Self.service]
        if let identifier { query[kSecAttrAccount] = identifier }
        return query
    }

    func load(_ identifier: String) throws -> LARightRecord? {
        var query = query(identifier)
        query[kSecReturnData] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw secError(status) }
        guard let data = (result as? Data) ?? (result as? NSData).map({ Data(referencing: $0) }) else { return nil }
        return try JSONDecoder().decode(LARightRecord.self, from: data)
    }

    func save(_ record: LARightRecord) throws {
        var query = query(record.identifier)
        query[kSecValueData] = try JSONEncoder().encode(record)
        query[kSecAttrAccessible] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else { throw secError(status) }
    }

    func remove(_ identifier: String) throws {
        let status = SecItemDelete(query(identifier) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw secError(status) }
    }

    func identifiers() throws -> [String] {
        var query = query(nil)
        query[kSecReturnAttributes] = true
        query[kSecMatchLimit] = kSecMatchLimitAll
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return [] }
        guard status == errSecSuccess else { throw secError(status) }
        let items = (result as? [[String: Any]]) ?? []
        return items.compactMap { $0[kSecAttrAccount] as? String }
    }

    func makeKey() throws -> (alias: String, key: SecKey) {
        do {
            let made = try SecureHardwareKeys.generate(for: .signingAndKeyAgreement, aliasPrefix: Self.aliasPrefix)
            guard let key = SecureHardwareKeys.secKey(alias: made.alias) else { throw secError(errSecItemNotFound) }
            return (made.alias, key)
        } catch let failure as SecureHardwareKeys.Failure {
            throw secError(failure.status)
        }
    }

    func key(alias: String) -> SecKey? { SecureHardwareKeys.secKey(alias: alias) }

    func deleteKey(alias: String) { SecureHardwareKeys.delete(alias: alias) }
}

// MARK: Helpers

/// An error in `NSOSStatusErrorDomain`, as Security's calls report.
func secError(_ status: OSStatus) -> NSError {
    NSError(domain: NSOSStatusErrorDomain, code: Int(status))
}

/// Runs a Security call that reports failure through a `CFError` pointer.
private func keyCall(_ key: SecKey, _ body: (SecKey, UnsafeMutablePointer<Unmanaged<CFError>?>) -> CFData?) throws -> Data {
    var error: Unmanaged<CFError>?
    guard let data = body(key, &error) else { throw error?.takeRetainedValue() ?? secError(errSecParam) }
    return Data(referencing: data)
}

private func asyncData(_ start: (@escaping @Sendable (Data?, (any Error)?) -> Void) -> Void) async throws -> Data {
    try await withCheckedThrowingContinuation { continuation in
        start { data, error in
            if let data { continuation.resume(returning: data) } else { continuation.resume(throwing: error ?? secError(errSecParam)) }
        }
    }
}

private func asyncRight(_ start: (@escaping @Sendable (LAPersistedRight?, (any Error)?) -> Void) -> Void) async throws -> LAPersistedRight {
    try await withCheckedThrowingContinuation { continuation in
        start { right, error in
            if let right { continuation.resume(returning: right) } else { continuation.resume(throwing: error ?? secError(errSecItemNotFound)) }
        }
    }
}

private func asyncVoid(_ start: (@escaping @Sendable ((any Error)?) -> Void) -> Void) async throws {
    try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
        start { error in
            if let error { continuation.resume(throwing: error) } else { continuation.resume() }
        }
    }
}

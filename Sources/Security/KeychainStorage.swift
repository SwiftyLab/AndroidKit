import Crypto
import Foundation

/// Where the SecItem calls keep their items: AndroidKit's own, as iOS's keychain is part of the system.
///
/// The items live in memory once read, and every change is written back through `storage` as one encrypted blob.
/// By default, on Android, that's a file in the app's files directory, encrypted with an AES-GCM key that
/// stays in the Android Keystore (`AndroidKeystoreCipher`). Elsewhere (Linux, for tests) it's in memory only.
///
/// Set `storage` before the first SecItem call, for example to keep items in another file or to use another cipher.
/// Setting it drops the items read from the previous storage. It's safe from any thread.
public enum AndroidKeychain {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var custom: (any KeychainStorage)?

    /// The storage the SecItem calls read and write.
    public static var storage: any KeychainStorage {
        get {
            lock.lock()
            defer { lock.unlock() }
            if let custom { return custom }
            let made = makeDefaultStorage()
            custom = made
            return made
        }
        set {
            lock.lock()
            custom = newValue
            lock.unlock()
            KeychainDatabase.shared.storageChanged()
        }
    }

    /// What the default storage is on this platform.
    static func makeDefaultStorage() -> any KeychainStorage {
        #if os(Android)
        return AndroidDefaultKeychainStorage()
        #else
        return InMemoryKeychainStorage()
        #endif
    }
}

/// Why storage couldn't read or write the keychain.
public enum KeychainStorageError: Error, Equatable {
    /// The storage can't be used now; try again later. SecItem calls return `errSecNotAvailable`, and nothing is lost.
    case unavailable(String)
    /// What's stored can't be decrypted or read (for example, the key that encrypted it is gone, as after a
    /// backup is restored on another device). The keychain starts again empty, as the old items can't come back.
    case undecryptable(String)
    /// Writing failed. SecItem calls return `errSecIO` and the change isn't made.
    case writeFailed(String)
}

/// Keeps the keychain's contents: one opaque blob that's read once and written after each change.
public protocol KeychainStorage: AnyObject {
    /// The blob last saved, or nil if nothing was ever saved.
    func load() throws -> Data?
    /// Replaces the blob.
    func save(_ blob: Data) throws
}

/// Encrypts and decrypts the keychain's blob.
public protocol KeychainCipher {
    func seal(_ plaintext: Data) throws -> Data
    func open(_ sealed: Data) throws -> Data
}

/// Keeps the keychain in memory: items last until the process ends.
public final class InMemoryKeychainStorage: KeychainStorage, @unchecked Sendable {
    private let lock = NSLock()
    private var blob: Data?

    public init() {}

    public func load() throws -> Data? {
        lock.lock()
        defer { lock.unlock() }
        return blob
    }

    public func save(_ blob: Data) throws {
        lock.lock()
        self.blob = blob
        lock.unlock()
    }
}

/// Keeps the keychain in a file, encrypted by a cipher. The file is replaced atomically, so it's never half written.
public final class EncryptedFileKeychainStorage: KeychainStorage, @unchecked Sendable {
    public let url: URL
    public let cipher: any KeychainCipher

    public init(url: URL, cipher: any KeychainCipher) {
        self.url = url
        self.cipher = cipher
    }

    public func load() throws -> Data? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let sealed: Data
        do {
            sealed = try Data(contentsOf: url)
        } catch {
            throw KeychainStorageError.unavailable("can't read \(url.path): \(error)")
        }
        return try cipher.open(sealed)
    }

    public func save(_ blob: Data) throws {
        let sealed = try cipher.seal(blob)
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try sealed.write(to: url, options: .atomic)
        } catch {
            throw KeychainStorageError.writeFailed("can't write \(url.path): \(error)")
        }
    }
}

/// AES-GCM with a key the caller holds in memory (swift-crypto). It protects nothing from someone who can read the
/// process or wherever the key is kept; it's for tests, and for platforms without a key store.
public struct SoftwareKeychainCipher: KeychainCipher {
    private let key: SymmetricKey

    /// A 128-, 192- or 256-bit key.
    public init?(keyData: Data) {
        guard [16, 24, 32].contains(keyData.count) else { return nil }
        key = SymmetricKey(data: keyData)
    }

    /// A new random 256-bit key.
    public init() { key = SymmetricKey(size: .bits256) }

    public func seal(_ plaintext: Data) throws -> Data {
        do {
            guard let combined = try AES.GCM.seal(plaintext, using: key).combined else {
                throw KeychainStorageError.writeFailed("AES-GCM produced no output")
            }
            return combined
        } catch let error as KeychainStorageError {
            throw error
        } catch {
            throw KeychainStorageError.writeFailed("AES-GCM sealing failed: \(error)")
        }
    }

    public func open(_ sealed: Data) throws -> Data {
        do {
            return try AES.GCM.open(AES.GCM.SealedBox(combined: sealed), using: key)
        } catch {
            throw KeychainStorageError.undecryptable("AES-GCM opening failed: \(error)")
        }
    }
}

#if os(Android)
/// The default on Android: `<files directory>/androidkit/keychain.bin`, through `AndroidKeystoreCipher`. The files
/// directory comes from the activity, so it's looked up on first use, not when the storage is made.
final class AndroidDefaultKeychainStorage: KeychainStorage, @unchecked Sendable {
    private let lock = NSLock()
    private var file: EncryptedFileKeychainStorage?

    private func resolved() throws -> EncryptedFileKeychainStorage {
        lock.lock()
        defer { lock.unlock() }
        if let file { return file }
        guard let directory = AndroidKeystoreCipher.filesDirectory else {
            throw KeychainStorageError.unavailable("no files directory yet (the activity hasn't started)")
        }
        let url = URL(fileURLWithPath: directory).appendingPathComponent("androidkit").appendingPathComponent("keychain.bin")
        let made = EncryptedFileKeychainStorage(url: url, cipher: AndroidKeystoreCipher(alias: AndroidKeystoreCipher.defaultAlias))
        file = made
        return made
    }

    func load() throws -> Data? { try resolved().load() }
    func save(_ blob: Data) throws { try resolved().save(blob) }
}
#endif

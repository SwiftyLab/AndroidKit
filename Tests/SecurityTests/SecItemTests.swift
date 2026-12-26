import Foundation
import Security
import Testing

// The keychain is one per process, so every test runs in this one serialized suite, each on fresh storage.

/// Storage whose reads or writes fail on demand.
private final class FailingStorage: KeychainStorage, @unchecked Sendable {
    var loadError: (any Error)?
    var saveError: (any Error)?
    var blob: Data?
    func load() throws -> Data? {
        if let loadError { throw loadError }
        return blob
    }
    func save(_ blob: Data) throws {
        if let saveError { throw saveError }
        self.blob = blob
    }
}

/// A cipher that, while `failing`, can't reach its key store.
private final class FlakyCipher: KeychainCipher, @unchecked Sendable {
    let base: SoftwareKeychainCipher
    var failing = false
    init(_ base: SoftwareKeychainCipher) { self.base = base }
    func seal(_ plaintext: Data) throws -> Data {
        if failing { throw KeychainStorageError.unavailable("key store busy") }
        return try base.seal(plaintext)
    }
    func open(_ sealed: Data) throws -> Data {
        if failing { throw KeychainStorageError.unavailable("key store busy") }
        return try base.open(sealed)
    }
}

@Suite(.serialized) struct SecItemTests {
    init() { AndroidKeychain.storage = InMemoryKeychainStorage() }

    // MARK: Call shapes

    /// A `[CFString: AnyObject]` query, read through `withUnsafeMutablePointer`.
    @Test func cfStringKeyedQueries() {
        var query: [CFString: AnyObject] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: "example.service" as AnyObject,
        ]
        query[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlock
        query[kSecAttrAccessGroup] = "GROUP.example.shared" as AnyObject
        var addition = query
        addition[kSecValueData] = Data("secret".utf8) as AnyObject
        #expect(SecItemAdd(addition as CFDictionary, nil) == errSecSuccess)

        let fetch = query.merging([kSecReturnData: kCFBooleanTrue, kSecMatchLimit: kSecMatchLimitOne]) { $1 }
        var result: AnyObject?
        let status = withUnsafeMutablePointer(to: &result) { pointer in
            SecItemCopyMatching(fetch as CFDictionary, UnsafeMutablePointer(pointer))
        }
        #expect(status == noErr)
        #expect((result as? Data).map { String(decoding: $0, as: UTF8.self) } == "secret")

        let update = [kSecValueData as String: Data("changed".utf8)]
        #expect(SecItemUpdate(query as CFDictionary, update as CFDictionary) == errSecSuccess)
        #expect(SecItemDelete(query as CFDictionary) == errSecSuccess)
        #expect(SecItemDelete(query as CFDictionary) == errSecItemNotFound)
    }

    /// A `[String: AnyObject]` query with data account and generic attributes, read into a `CFTypeRef?`.
    @Test func stringKeyedQueriesWithDataAttributes() throws {
        let account = Data("example.account".utf8) as NSData
        func search() -> [String: AnyObject] {
            [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: "example.service" as NSString,
                kSecAttrAccount as String: account,
                kSecAttrGeneric as String: account,
            ]
        }
        var add = search()
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        add[kSecValueData as String] = "value-1".data(using: .utf8) as AnyObject
        #expect(SecItemAdd(add as CFDictionary, nil) == errSecSuccess)

        var query = search()
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        query[kSecReturnData as String] = kCFBooleanTrue
        var result: CFTypeRef?
        #expect(SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess)
        let data = try #require(result as? Data)
        #expect(String(data: data, encoding: .utf8) == "value-1")

        // Updating with an access group (ignored for matching) and new data.
        var changes: [String: AnyObject] = [:]
        changes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        changes[kSecValueData as String] = "value-2".data(using: .utf8) as AnyObject
        changes[kSecAttrAccessGroup as String] = "GROUP.example" as AnyObject
        #expect(SecItemUpdate(search() as CFDictionary, changes as CFDictionary) == errSecSuccess)
        result = nil
        #expect(SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess)
        #expect((result as? Data).flatMap { String(data: $0, encoding: .utf8) } == "value-2")
    }

    /// A `[String: Any]` query whose account is data finds the item, and invalid UTF-8 data reads back as data.
    @Test func anyValuedQueryAndInvalidUTF8() throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "example.service",
            kSecAttrAccount as String: Data("example.key".utf8),
        ]
        #expect(SecItemAdd(query.merging([kSecValueData as String: Data("ok".utf8)]) { $1 } as CFDictionary, nil) == errSecSuccess)
        let status = SecItemUpdate(query as CFDictionary, [kSecValueData as String: Data([0xFF])] as CFDictionary)
        #expect(status == errSecSuccess)

        var result: CFTypeRef?
        let fetch = query.merging([kSecReturnData as String: true]) { $1 }
        #expect(SecItemCopyMatching(fetch as CFDictionary, &result) == errSecSuccess)
        let data = try #require(result as? Data)
        #expect(String(data: data, encoding: .utf8) == nil)
        let error = NSError(domain: NSOSStatusErrorDomain, code: Int(errSecDecode))
        #expect(error.domain == "NSOSStatusErrorDomain" && error.code == -26275)

        // The account as a string matches the account added as data, by its bytes.
        let byString: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "example.service",
            kSecAttrAccount as String: "example.key",
        ]
        #expect(SecItemCopyMatching(byString as CFDictionary, nil) == errSecSuccess)
    }

    /// Deleting every class, as a reset does: classes that aren't stored report nothing found.
    @Test func deletingEveryClass() {
        let item: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "s", kSecAttrAccount as String: "a",
        ]
        #expect(SecItemAdd(item as CFDictionary, nil) == errSecSuccess)
        let classes = [kSecClassGenericPassword, kSecClassInternetPassword, kSecClassCertificate, kSecClassKey, kSecClassIdentity]
        var statuses: [OSStatus] = []
        classes.forEach { statuses.append(SecItemDelete([kSecClass: $0] as CFDictionary)) }
        #expect(statuses == [errSecSuccess, errSecItemNotFound, errSecItemNotFound, errSecItemNotFound, errSecItemNotFound])
        for itemClass in classes {
            _ = SecItemDelete([kSecClass as String: itemClass] as CFDictionary)
        }
        #expect(SecItemCopyMatching(item as CFDictionary, nil) == errSecItemNotFound)
    }

    // MARK: Semantics

    @Test func duplicatesAndMissingItems() {
        let item: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "s", kSecAttrAccount as String: "a",
            kSecValueData as String: Data([1]),
        ]
        #expect(SecItemAdd(item as CFDictionary, nil) == errSecSuccess)
        #expect(SecItemAdd(item as CFDictionary, nil) == errSecDuplicateItem)
        // Another account is another item; another access group isn't.
        var other = item
        other[kSecAttrAccount as String] = "b"
        #expect(SecItemAdd(other as CFDictionary, nil) == errSecSuccess)
        var grouped = item
        grouped[kSecAttrAccessGroup as String] = "GROUP.other"
        #expect(SecItemAdd(grouped as CFDictionary, nil) == errSecDuplicateItem)

        let missing: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "none"]
        var result: CFTypeRef? = Data() as NSData
        #expect(SecItemCopyMatching(missing as CFDictionary, &result) == errSecItemNotFound)
        #expect(result == nil)
        #expect(SecItemUpdate(missing as CFDictionary, [kSecValueData as String: Data()] as CFDictionary) == errSecItemNotFound)
        #expect(SecItemDelete(missing as CFDictionary) == errSecItemNotFound)
    }

    @Test func invalidParameters() {
        #expect(SecItemAdd([kSecAttrService as String: "s"] as CFDictionary, nil) == errSecParam)
        #expect(SecItemCopyMatching([:] as CFDictionary, nil) == errSecParam)
        #expect(SecItemDelete([kSecClass as String: "nope"] as CFDictionary) == errSecParam)
        let item: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "s"]
        #expect(SecItemAdd(item.merging([kSecValueData as String: "not data"]) { $1 } as CFDictionary, nil) == errSecParam)
        #expect(SecItemAdd(item as CFDictionary, nil) == errSecSuccess)
        // The update can't change the class.
        #expect(SecItemUpdate(item as CFDictionary, [kSecClass as String: kSecClassInternetPassword] as CFDictionary) == errSecParam)
        // Key data that isn't a key.
        #expect(SecItemAdd([kSecClass as String: kSecClassKey, kSecValueData as String: Data()] as CFDictionary, nil)
            == errSecParam)
        #expect(SecItemAdd(item.merging([kSecAttrAccessible as String: "bogus"]) { $1 } as CFDictionary, nil) == errSecParam)
    }

    @Test func attributesAndLimits() throws {
        for account in ["one", "two", "three"] {
            let item: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "multi",
                kSecAttrAccount as String: account, kSecAttrLabel as String: "label-\(account)",
                kSecValueData as String: Data(account.utf8),
            ]
            #expect(SecItemAdd(item as CFDictionary, nil) == errSecSuccess)
        }
        let all: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "multi",
            kSecMatchLimit as String: kSecMatchLimitAll, kSecReturnAttributes as String: true,
            kSecReturnData as String: true,
        ]
        var result: CFTypeRef?
        #expect(SecItemCopyMatching(all as CFDictionary, &result) == errSecSuccess)
        let items = try #require(result as? [[String: Any]])
        #expect(items.count == 3)
        let first = try #require(items.first)
        #expect(first[kSecAttrAccount as String] as? String == "one")
        #expect(first[kSecAttrLabel as String] as? String == "label-one")
        #expect(first[kSecAttrService as String] as? String == "multi")
        #expect(first[kSecClass as String] as? String == kSecClassGenericPassword as String)
        #expect(first[kSecAttrAccessible as String] as? String == kSecAttrAccessibleWhenUnlocked as String)
        #expect(first[kSecValueData as String] as? Data == Data("one".utf8))
        #expect(first[kSecAttrCreationDate as String] is Date)

        // Data only, all: an array of data. A number limit takes that many.
        var limited = all
        limited[kSecReturnAttributes as String] = false
        limited[kSecMatchLimit as String] = 2
        result = nil
        #expect(SecItemCopyMatching(limited as CFDictionary, &result) == errSecSuccess)
        #expect((result as? [Data])?.count == 2)

        // Attributes only, one: a dictionary.
        var one = all
        one[kSecMatchLimit as String] = kSecMatchLimitOne
        one[kSecReturnData as String] = false
        one[kSecAttrAccount as String] = "two"
        result = nil
        #expect(SecItemCopyMatching(one as CFDictionary, &result) == errSecSuccess)
        let attributes = try #require(result as? [String: Any])
        #expect(attributes[kSecAttrLabel as String] as? String == "label-two")
        #expect(attributes[kSecValueData as String] == nil)

        // Deleting by service removes all three.
        let service: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "multi"]
        #expect(SecItemDelete(service as CFDictionary) == errSecSuccess)
        #expect(SecItemCopyMatching(service as CFDictionary, nil) == errSecItemNotFound)
    }

    @Test func addReturnsWhatItsAskedFor() throws {
        let item: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: "a",
            kSecValueData as String: Data([7]), kSecReturnPersistentRef as String: true,
        ]
        var result: CFTypeRef?
        #expect(SecItemAdd(item as CFDictionary, &result) == errSecSuccess)
        let ref = try #require(result as? Data)
        let byRef: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword, kSecValuePersistentRef as String: ref,
            kSecReturnData as String: true,
        ]
        result = nil
        #expect(SecItemCopyMatching(byRef as CFDictionary, &result) == errSecSuccess)
        #expect(result as? Data == Data([7]))
        // Without kSecReturn keys, the result is nil.
        result = Data() as NSData
        let plain: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: "b"]
        #expect(SecItemAdd(plain as CFDictionary, &result) == errSecSuccess)
        #expect(result == nil)
    }

    @Test func updateThatWouldDuplicateChangesNothing() {
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "s"]
        #expect(SecItemAdd(base.merging([kSecAttrAccount as String: "a"]) { $1 } as CFDictionary, nil) == errSecSuccess)
        #expect(SecItemAdd(base.merging([kSecAttrAccount as String: "b"]) { $1 } as CFDictionary, nil) == errSecSuccess)
        let status = SecItemUpdate(base.merging([kSecAttrAccount as String: "a"]) { $1 } as CFDictionary,
                                   [kSecAttrAccount as String: "b"] as CFDictionary)
        #expect(status == errSecDuplicateItem)
        #expect(SecItemCopyMatching(base.merging([kSecAttrAccount as String: "a"]) { $1 } as CFDictionary, nil) == errSecSuccess)
    }

    @Test func internetPasswordIdentity() {
        let item: [String: Any] = [
            kSecClass as String: kSecClassInternetPassword, kSecAttrServer as String: "example.org",
            kSecAttrAccount as String: "user", kSecAttrProtocol as String: kSecAttrProtocolHTTPS,
            kSecAttrPort as String: 443, kSecValueData as String: Data("pw".utf8),
        ]
        #expect(SecItemAdd(item as CFDictionary, nil) == errSecSuccess)
        #expect(SecItemAdd(item as CFDictionary, nil) == errSecDuplicateItem)
        var otherPort = item
        otherPort[kSecAttrPort as String] = 8443
        #expect(SecItemAdd(otherPort as CFDictionary, nil) == errSecSuccess)
        let byPort: [String: Any] = [
            kSecClass as String: kSecClassInternetPassword, kSecAttrPort as String: NSNumber(value: 8443),
            kSecReturnAttributes as String: kCFBooleanTrue!,
        ]
        var result: CFTypeRef?
        #expect(SecItemCopyMatching(byPort as CFDictionary, &result) == errSecSuccess)
        #expect((result as? [String: Any])?[kSecAttrPort as String] as? Int == 8443)
    }

    @Test func synchronizableAnyAndIgnoredOptions() {
        let item: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: "a",
            kSecAttrSynchronizable as String: true, kSecUseDataProtectionKeychain as String: true,
        ]
        #expect(SecItemAdd(item as CFDictionary, nil) == errSecSuccess)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword, kSecAttrSynchronizable as String: kSecAttrSynchronizableAny,
            kSecMatchCaseInsensitive as String: true,
        ]
        #expect(SecItemCopyMatching(query as CFDictionary, nil) == errSecSuccess)
    }

    // MARK: Storage

    @Test func encryptedFilePersistsAcrossLaunches() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("SecurityTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("keychain.bin")
        let key = Data((0..<32).map { UInt8($0) })
        let cipher = try #require(SoftwareKeychainCipher(keyData: key))
        AndroidKeychain.storage = EncryptedFileKeychainStorage(url: url, cipher: cipher)
        let item: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: "persisted",
            kSecValueData as String: Data("hidden-value".utf8),
        ]
        #expect(SecItemAdd(item as CFDictionary, nil) == errSecSuccess)
        let onDisk = try Data(contentsOf: url)
        #expect(onDisk.range(of: Data("hidden-value".utf8)) == nil)
        #expect(onDisk.range(of: Data("persisted".utf8)) == nil)

        // A new storage on the same file and key, as after a relaunch, reads the item back.
        AndroidKeychain.storage = EncryptedFileKeychainStorage(url: url, cipher: try #require(SoftwareKeychainCipher(keyData: key)))
        var result: CFTypeRef?
        let fetch: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: "persisted",
            kSecReturnData as String: true,
        ]
        #expect(SecItemCopyMatching(fetch as CFDictionary, &result) == errSecSuccess)
        #expect(result as? Data == Data("hidden-value".utf8))

        // With another key (the old one is gone), the keychain starts again empty, and can be written.
        AndroidKeychain.storage = EncryptedFileKeychainStorage(url: url, cipher: SoftwareKeychainCipher())
        #expect(SecItemCopyMatching(fetch as CFDictionary, nil) == errSecItemNotFound)
        #expect(SecItemAdd(item as CFDictionary, nil) == errSecSuccess)
    }

    /// A cipher that can't reach its key for a while must not cost the stored items.
    @Test func unavailableCipherKeepsTheFile() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("SecurityTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("keychain.bin")
        let cipher = FlakyCipher(SoftwareKeychainCipher())
        AndroidKeychain.storage = EncryptedFileKeychainStorage(url: url, cipher: cipher)
        let item: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: "kept",
            kSecValueData as String: Data("v".utf8),
        ]
        #expect(SecItemAdd(item as CFDictionary, nil) == errSecSuccess)
        let saved = try Data(contentsOf: url)

        // A relaunch while the key store fails: nothing can be read or written, and the file is untouched.
        cipher.failing = true
        AndroidKeychain.storage = EncryptedFileKeychainStorage(url: url, cipher: cipher)
        let other: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: "new"]
        #expect(SecItemCopyMatching(item as CFDictionary, nil) == errSecNotAvailable)
        #expect(SecItemAdd(other as CFDictionary, nil) == errSecNotAvailable)
        #expect(try Data(contentsOf: url) == saved)

        // Once it recovers, the item is still there.
        cipher.failing = false
        #expect(SecItemCopyMatching(item as CFDictionary, nil) == errSecSuccess)
    }

    @Test func unavailableStorageAndFailedWrites() {
        let storage = FailingStorage()
        storage.loadError = KeychainStorageError.unavailable("not yet")
        AndroidKeychain.storage = storage
        let item: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: "a"]
        #expect(SecItemAdd(item as CFDictionary, nil) == errSecNotAvailable)
        #expect(SecItemCopyMatching(item as CFDictionary, nil) == errSecNotAvailable)

        // Once it's available, it reads; a write that fails leaves the items as they were.
        storage.loadError = nil
        #expect(SecItemAdd(item as CFDictionary, nil) == errSecSuccess)
        storage.saveError = KeychainStorageError.writeFailed("disk")
        #expect(SecItemDelete(item as CFDictionary) == errSecIO)
        #expect(SecItemCopyMatching(item as CFDictionary, nil) == errSecSuccess)
    }

    @Test func softwareCipherRejectsBadKeysAndTampering() throws {
        #expect(SoftwareKeychainCipher(keyData: Data(count: 5)) == nil)
        let cipher = SoftwareKeychainCipher()
        var sealed = try cipher.seal(Data("text".utf8))
        #expect(try cipher.open(sealed) == Data("text".utf8))
        sealed[sealed.count - 1] ^= 1
        #expect(throws: KeychainStorageError.self) { try cipher.open(sealed) }
    }

    // MARK: Other calls

    @Test func randomBytes() {
        var bytes = [UInt8](repeating: 0, count: 37)
        #expect(SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess)
        var again = [UInt8](repeating: 0, count: 37)
        _ = SecRandomCopyBytes(kSecRandomDefault, again.count, &again)
        #expect(bytes != again)
        var data = Data(count: 16)
        let status = data.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, 16, $0.baseAddress!) }
        #expect(status == errSecSuccess && data != Data(count: 16))
    }

    @Test func sharesCoreFoundationNamesWithCoreGraphics() {
        let sizes = coreFoundationNamesWithCoreGraphics()
        #expect(sizes.dictionary == 2 && sizes.array == 1)
    }

    @Test func errorMessages() {
        #expect(SecCopyErrorMessageString(errSecItemNotFound, nil) != nil)
        #expect(SecCopyErrorMessageString(12345, nil) == "OSStatus 12345")
    }
}

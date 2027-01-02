@_implementationOnly import CAndroidNDK
import Foundation

/// An attribute value as it's stored. Strings and data match each other by their bytes (UTF-8 for strings), as an
/// account given as data finds the item added with the same account as a string.
enum StoredValue: Codable, Equatable {
    case string(String)
    case data(Data)
    case int(Int64)
    case double(Double)
    case date(Date)

    /// The value from a dictionary, or nil if it isn't a type an attribute can have.
    init?(_ any: Any) {
        switch any {
        case let value as String: self = .string(value)
        case let value as Data: self = .data(value)
        case let value as Date: self = .date(value)
        case let value as Bool: self = .int(value ? 1 : 0)
        case let value as Int: self = .int(Int64(value))
        case let value as Int32: self = .int(Int64(value))
        case let value as Int64: self = .int(value)
        case let value as UInt32: self = .int(Int64(value))
        case let value as Double: self = value.rounded() == value && abs(value) < 9e15 ? .int(Int64(value)) : .double(value)
        case let value as NSNumber:
            let double = value.doubleValue
            self = double.rounded() == double && abs(double) < 9e15 ? .int(value.int64Value) : .double(double)
        default: return nil
        }
    }

    /// The value as it's handed back: `String`, `Data`, `NSNumber` or `Date`.
    var object: Any {
        switch self {
        case .string(let value): return value
        case .data(let value): return value
        case .int(let value): return NSNumber(value: value)
        case .double(let value): return NSNumber(value: value)
        case .date(let value): return value
        }
    }

    /// What two values compare by.
    private enum MatchKey: Equatable { case bytes([UInt8]), number(Double), date(Double) }

    private var matchKey: MatchKey {
        switch self {
        case .string(let value): return .bytes(Array(value.utf8))
        case .data(let value): return .bytes(Array(value))
        case .int(let value): return .number(Double(value))
        case .double(let value): return .number(value)
        case .date(let value): return .date(value.timeIntervalSinceReferenceDate)
        }
    }

    func matches(_ other: StoredValue) -> Bool { matchKey == other.matchKey }
}

/// One keychain item.
struct StoredItem: Codable {
    /// Its persistent reference.
    var id: UUID
    var itemClass: String
    var attributes: [String: StoredValue]
    var data: Data?
}

/// The file format: a version, so a later format can tell an older file apart.
private struct StoredKeychain: Codable {
    var version = 1
    var items: [StoredItem]
}

/// A SecItem dictionary, checked and sorted into its parts.
struct ParsedQuery {
    enum Limit { case one, all, count(Int) }

    var itemClass: String?
    var attributes: [String: StoredValue] = [:]
    var returnData = false
    var returnAttributes = false
    var returnRef = false
    var returnPersistentRef = false
    var limit = Limit.one
    var valueData: Data?
    var persistentRef: UUID?
    var hasPersistentRef = false
    /// A key, certificate or identity given as `kSecValueRef`.
    var valueRef: AnyObject?
    /// An access control that needs the user, which nothing here can ask for.
    var needsUserAuthentication = false

    /// Whether the query asks for a result. `kSecReturnRef` counts only for keys, certificates and identities:
    /// passwords have no references.
    var returnsAnything: Bool {
        returnData || returnAttributes || returnPersistentRef || (returnRef && KeychainDatabase.refClasses.contains(itemClass ?? ""))
    }

    /// Parses a dictionary; nil (`errSecParam`) when a key or value has the wrong type.
    init?(_ dictionary: CFDictionary) {
        for (rawKey, value) in dictionary {
            guard let key = rawKey.base as? String else { return nil }
            switch key {
            case kSecClass:
                guard let name = value as? String, KeychainDatabase.knownClasses.contains(name) else { return nil }
                itemClass = name
            case kSecReturnData, kSecReturnAttributes, kSecReturnRef, kSecReturnPersistentRef:
                guard let flag = ParsedQuery.bool(value) else { return nil }
                switch key {
                case kSecReturnData: returnData = flag
                case kSecReturnAttributes: returnAttributes = flag
                case kSecReturnRef: returnRef = flag
                default: returnPersistentRef = flag
                }
            case kSecMatchLimit:
                if let name = value as? String {
                    if name == kSecMatchLimitOne as String {
                        limit = .one
                    } else if name == kSecMatchLimitAll as String {
                        limit = .all
                    } else {
                        return nil
                    }
                } else if let number = value as? NSNumber ?? (value as? Int).map({ NSNumber(value: $0) }), number.intValue > 0 {
                    limit = number.intValue == 1 ? .one : .count(number.intValue)
                } else {
                    return nil
                }
            case kSecValueData:
                guard let data = value as? Data else { return nil }
                valueData = data
            case kSecValuePersistentRef:
                guard let data = value as? Data else { return nil }
                hasPersistentRef = true
                persistentRef = data.count == 16 ? data.withUnsafeBytes { UUID(uuid: $0.loadUnaligned(as: uuid_t.self)) } : nil
            case kSecValueRef:
                guard value is SecKey || value is SecCertificate || value is SecIdentity else { return nil }
                valueRef = value as AnyObject
            case kSecAttrAccessControl:
                guard let control = value as? SecAccessControl else { return nil }
                needsUserAuthentication = control.needsUser
                attributes[kSecAttrAccessible] = .string(control.protection)
            case kSecAttrSynchronizable:
                // Nothing syncs: true, false and kSecAttrSynchronizableAny all find the same items.
                continue
            case kSecAttrAccessible:
                guard let level = value as? String, KeychainDatabase.accessibilityLevels.contains(level) else { return nil }
                attributes[key] = .string(level)
            default:
                if key.hasPrefix("m_") || key.hasPrefix("u_") || key == kSecUseDataProtectionKeychain { continue }
                guard let stored = StoredValue(value) else { return nil }
                attributes[key] = stored
            }
        }
    }

    static func bool(_ value: Any) -> Bool? {
        if let flag = value as? Bool { return flag }
        if let number = value as? NSNumber { return number.boolValue }
        if let number = value as? Int { return number != 0 }
        return nil
    }
}

/// The items, the rules for matching them, and saving them through `AndroidKeychain.storage`.
final class KeychainDatabase: @unchecked Sendable {
    static let shared = KeychainDatabase()

    static let storedClasses: Set<String> = [
        kSecClassGenericPassword as String, kSecClassInternetPassword as String, kSecClassCertificate as String,
        kSecClassKey as String,
    ]
    static let knownClasses: Set<String> = storedClasses.union([kSecClassIdentity as String])
    /// The classes whose items have references (`kSecValueRef`, `kSecReturnRef`).
    static let refClasses: Set<String> = [kSecClassCertificate as String, kSecClassKey as String, kSecClassIdentity as String]
    /// A Keystore key's alias, kept for AndroidKit's own use; attributes named `androidkit.` are never returned.
    static let keystoreAliasAttribute = "androidkit.keystore-alias"
    static let accessibilityLevels: Set<String> = Set([
        kSecAttrAccessibleWhenUnlocked, kSecAttrAccessibleAfterFirstUnlock, kSecAttrAccessibleAlways,
        kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly, kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
        kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly, kSecAttrAccessibleAlwaysThisDeviceOnly,
    ].map { $0 as String })

    /// The attributes that identify an item of each class: two items can't share all of them.
    static let primaryKeys: [String: [String]] = [
        kSecClassGenericPassword as String: [kSecAttrAccount, kSecAttrService],
        kSecClassInternetPassword as String: [
            kSecAttrAccount, kSecAttrSecurityDomain, kSecAttrServer, kSecAttrProtocol, kSecAttrAuthenticationType,
            kSecAttrPort, kSecAttrPath,
        ],
        kSecClassCertificate as String: [kSecAttrCertificateType, kSecAttrIssuer, kSecAttrSerialNumber],
        kSecClassKey as String: [kSecAttrKeyClass, kSecAttrApplicationLabel, kSecAttrApplicationTag, kSecAttrKeyType, kSecAttrKeySizeInBits],
    ]

    /// Attributes stored and returned but not matched (see `kSecAttrAccessGroup`).
    static let unmatchedAttributes: Set<String> = [kSecAttrAccessGroup]

    private let lock = NSLock()
    private var items: [StoredItem]?

    func storageChanged() {
        lock.lock()
        items = nil
        lock.unlock()
    }

    // MARK: Operations

    func add(_ attributes: CFDictionary, _ result: UnsafeMutablePointer<CFTypeRef?>?) -> OSStatus {
        guard var query = ParsedQuery(attributes) else { return errSecParam }
        if query.hasPersistentRef { return errSecParam }
        if query.needsUserAuthentication { return errSecUnimplemented }
        if let identity = query.valueRef as? SecIdentity {
            guard query.itemClass == nil || query.itemClass == kSecClassIdentity as String else { return errSecParam }
            query.itemClass = kSecClassIdentity as String
            return addIdentity(identity, query, result)
        }
        // A reference without a class is of its own class.
        if query.itemClass == nil {
            if query.valueRef is SecKey { query.itemClass = kSecClassKey as String }
            if query.valueRef is SecCertificate { query.itemClass = kSecClassCertificate as String }
        }
        guard let itemClass = query.itemClass, itemClass != kSecClassIdentity as String else { return errSecParam }
        let made: StoredItem
        switch query.valueRef {
        case let key as SecKey:
            guard itemClass == kSecClassKey as String else { return errSecParam }
            made = Self.keyItem(key, query.attributes)
        case let certificate as SecCertificate:
            guard itemClass == kSecClassCertificate as String else { return errSecParam }
            made = Self.certificateItem(certificate, query.attributes)
        default:
            switch itemClass {
            case String(kSecClassCertificate):
                guard let data = query.valueData, let certificate = SecCertificateCreateWithData(nil, NSData(data: data)) else {
                    return errSecParam
                }
                made = Self.certificateItem(certificate, query.attributes)
            case String(kSecClassKey):
                let options = KeyOptions(attributes)
                guard let data = query.valueData,
                      let key = try? SecKey(externalRepresentation: data, rsa: options.isRSA ?? true, isPrivate: options.isPrivate ?? true)
                else { return errSecParam }
                made = Self.keyItem(key, query.attributes)
            default:
                made = StoredItem(id: UUID(), itemClass: itemClass, attributes: query.attributes, data: query.valueData)
            }
        }
        return insert([made], query, result)
    }

    /// Adds a key `SecKeyCreateRandomKey` made with `kSecAttrIsPermanent`.
    func addKey(_ key: SecKey, attributes: [String: Any]) -> OSStatus {
        var query = ParsedQuery([kSecClass: kSecClassKey as String] as CFDictionary)!
        for (name, value) in attributes where name != kSecAttrIsPermanent {
            if name == kSecAttrAccessControl {
                guard let control = value as? SecAccessControl else { return errSecParam }
                // A Keystore key enforces its own authentication; nothing else here can.
                if control.needsUser && !key.isKeystore { return errSecUnimplemented }
                query.attributes[kSecAttrAccessible] = .string(control.protection)
            } else if let stored = StoredValue(value) {
                query.attributes[name] = stored
            }
        }
        return insert([Self.keyItem(key, query.attributes)], query, nil)
    }

    private func addIdentity(_ identity: SecIdentity, _ query: ParsedQuery, _ result: UnsafeMutablePointer<CFTypeRef?>?) -> OSStatus {
        let certificate = Self.certificateItem(identity.certificate, query.attributes)
        let key = Self.keyItem(identity.privateKey, query.attributes.filter { $0.key == kSecAttrAccessible || $0.key == kSecAttrLabel })
        return withItems { items in
            let now = Date()
            var pair: [StoredItem] = []
            for var item in [certificate, key] {
                if items.contains(where: { Self.sameIdentity($0, item) }) { return (errSecDuplicateItem, false) }
                item.attributes[kSecAttrCreationDate] = .date(now)
                item.attributes[kSecAttrModificationDate] = .date(now)
                if item.attributes[kSecAttrAccessible] == nil {
                    item.attributes[kSecAttrAccessible] = .string(kSecAttrAccessibleWhenUnlocked as String)
                }
                pair.append(item)
            }
            items.append(contentsOf: pair)
            if let result {
                result.pointee = query.returnsAnything ? Self.identityResult([(pair[0], pair[1])], query) : nil
            }
            return (errSecSuccess, true)
        }
    }

    private func insert(_ made: [StoredItem], _ query: ParsedQuery, _ result: UnsafeMutablePointer<CFTypeRef?>?) -> OSStatus {
        withItems { items in
            let now = Date()
            var added: [StoredItem] = []
            for var item in made {
                item.attributes[kSecAttrCreationDate] = .date(now)
                item.attributes[kSecAttrModificationDate] = .date(now)
                if item.attributes[kSecAttrAccessible] == nil {
                    item.attributes[kSecAttrAccessible] = .string(kSecAttrAccessibleWhenUnlocked as String)
                }
                if items.contains(where: { Self.sameIdentity($0, item) }) { return (errSecDuplicateItem, false) }
                added.append(item)
            }
            items.append(contentsOf: added)
            if let result {
                result.pointee = query.returnsAnything ? Self.resultObject(for: added, query) : nil
            }
            return (errSecSuccess, true)
        }
    }

    /// A key's item: its external form (a Keystore key's public key, with its alias) and its attributes.
    static func keyItem(_ key: SecKey, _ given: [String: StoredValue]) -> StoredItem {
        var attributes = given
        attributes[kSecAttrKeyClass] = .string((key.isPrivate ? kSecAttrKeyClassPrivate : kSecAttrKeyClassPublic) as String)
        attributes[kSecAttrKeyType] = .string((key.isRSA ? kSecAttrKeyTypeRSA : kSecAttrKeyTypeECSECPrimeRandom) as String)
        attributes[kSecAttrKeySizeInBits] = .int(Int64(key.sizeInBits))
        attributes[kSecAttrEffectiveKeySize] = .int(Int64(key.sizeInBits))
        if attributes[kSecAttrApplicationLabel] == nil { attributes[kSecAttrApplicationLabel] = .data(key.applicationLabel) }
        attributes[kSecAttrIsPermanent] = .int(1)
        var data = key.externalRepresentation
        if case .keystore(let alias, let publicX963) = key.material {
            attributes[keystoreAliasAttribute] = .string(alias)
            attributes[kSecAttrTokenID] = .string(kSecAttrTokenIDSecureEnclave as String)
            data = publicX963
            // Kept in the keychain, the Keystore key outlives its `SecKey`.
            key.onRelease = nil
        }
        return StoredItem(id: UUID(), itemClass: kSecClassKey as String, attributes: attributes, data: data)
    }

    /// A certificate's item: its DER and the attributes iOS derives from it.
    static func certificateItem(_ certificate: SecCertificate, _ given: [String: StoredValue]) -> StoredItem {
        var attributes = given
        let parsed = certificate.parsed
        attributes[kSecAttrCertificateType] = .int(Int64(parsed.version))
        attributes[kSecAttrCertificateEncoding] = .int(3)
        attributes[kSecAttrSubject] = .data(X509Certificate.normalized(parsed.subject))
        attributes[kSecAttrIssuer] = .data(X509Certificate.normalized(parsed.issuer))
        attributes[kSecAttrSerialNumber] = .data(parsed.serial)
        attributes[kSecAttrPublicKeyHash] = .data(SecCertificateCopyKey(certificate)?.applicationLabel ?? parsed.publicKeyHash)
        if let subjectKeyID = parsed.subjectKeyID { attributes[kSecAttrSubjectKeyID] = .data(subjectKeyID) }
        if attributes[kSecAttrLabel] == nil, let summary = SecCertificateCopySubjectSummary(certificate) {
            attributes[kSecAttrLabel] = .string(summary)
        }
        return StoredItem(id: UUID(), itemClass: kSecClassCertificate as String, attributes: attributes, data: certificate.der)
    }

    func copyMatching(_ queryDictionary: CFDictionary, _ result: UnsafeMutablePointer<CFTypeRef?>?) -> OSStatus {
        guard let query = ParsedQuery(queryDictionary), query.itemClass != nil else { return errSecParam }
        result?.pointee = nil
        if query.itemClass == kSecClassIdentity as String {
            return withItems { items in
                var found = Self.identities(items, query)
                if found.isEmpty { return (errSecItemNotFound, false) }
                switch query.limit {
                case .one: found = [found[0]]
                case .count(let count): found = Array(found.prefix(count))
                case .all: break
                }
                if let result, query.returnsAnything { result.pointee = Self.identityResult(found, query) }
                return (errSecSuccess, false)
            }
        }
        return withItems { items in
            var found = items.filter { Self.matches($0, query) }
            if found.isEmpty { return (errSecItemNotFound, false) }
            switch query.limit {
            case .one: found = [found[0]]
            case .count(let count): found = Array(found.prefix(count))
            case .all: break
            }
            if let result, query.returnsAnything { result.pointee = Self.resultObject(for: found, query) }
            return (errSecSuccess, false)
        }
    }

    func update(_ queryDictionary: CFDictionary, _ changes: CFDictionary) -> OSStatus {
        guard let query = ParsedQuery(queryDictionary), query.itemClass != nil,
              let update = ParsedQuery(changes), update.itemClass == nil, !update.hasPersistentRef,
              !update.returnsAnything
        else { return errSecParam }
        return withItems { items in
            let indices = items.indices.filter { Self.matches(items[$0], query) }
            if indices.isEmpty { return (errSecItemNotFound, false) }
            var updated = items
            let now = Date()
            for index in indices {
                for (key, value) in update.attributes { updated[index].attributes[key] = value }
                updated[index].attributes[kSecAttrModificationDate] = .date(now)
                if let data = update.valueData { updated[index].data = data }
            }
            for index in indices {
                for other in updated.indices where other != index && Self.sameIdentity(updated[other], updated[index]) {
                    return (errSecDuplicateItem, false)
                }
            }
            items = updated
            return (errSecSuccess, true)
        }
    }

    func delete(_ queryDictionary: CFDictionary) -> OSStatus {
        guard let query = ParsedQuery(queryDictionary), query.itemClass != nil else { return errSecParam }
        return withItems { items in
            let removed: [StoredItem]
            if query.itemClass == kSecClassIdentity as String {
                let ids = Set(Self.identities(items, query).flatMap { [$0.0.id, $0.1.id] })
                removed = items.filter { ids.contains($0.id) }
            } else {
                removed = items.filter { Self.matches($0, query) }
            }
            if removed.isEmpty { return (errSecItemNotFound, false) }
            let ids = Set(removed.map(\.id))
            items.removeAll { ids.contains($0.id) }
            for item in removed {
                if case .string(let alias)? = item.attributes[Self.keystoreAliasAttribute] { KeystoreKeys.delete(alias: alias) }
            }
            return (errSecSuccess, true)
        }
    }

    // MARK: Matching

    static func matches(_ item: StoredItem, _ query: ParsedQuery) -> Bool {
        guard item.itemClass == query.itemClass else { return false }
        if query.hasPersistentRef && item.id != query.persistentRef { return false }
        if let ref = query.valueRef {
            switch ref {
            case let key as SecKey:
                if case .keystore(let alias, _) = key.material {
                    guard item.attributes[keystoreAliasAttribute] == .string(alias) else { return false }
                } else if item.data != key.externalRepresentation {
                    return false
                }
            case let certificate as SecCertificate:
                if item.data != certificate.der { return false }
            default:
                return false
            }
        }
        for (key, value) in query.attributes where !unmatchedAttributes.contains(key) {
            guard let stored = item.attributes[key], stored.matches(value) else { return false }
        }
        return true
    }

    /// Each certificate with the private key whose application label is the certificate's public key hash, where
    /// every attribute in the query is the certificate's or the key's.
    static func identities(_ items: [StoredItem], _ query: ParsedQuery) -> [(StoredItem, StoredItem)] {
        let keys = items.filter {
            $0.itemClass == kSecClassKey as String && $0.attributes[kSecAttrKeyClass] == .string(kSecAttrKeyClassPrivate as String)
        }
        var pairs: [(StoredItem, StoredItem)] = []
        for certificate in items where certificate.itemClass == kSecClassCertificate as String {
            guard let hash = certificate.attributes[kSecAttrPublicKeyHash],
                  let key = keys.first(where: { $0.attributes[kSecAttrApplicationLabel].map { $0.matches(hash) } ?? false })
            else { continue }
            if query.hasPersistentRef && certificate.id != query.persistentRef { continue }
            if let identity = query.valueRef as? SecIdentity, certificate.data != identity.certificate.der { continue }
            let attributesMatch = query.attributes.allSatisfy { name, value in
                unmatchedAttributes.contains(name)
                    || certificate.attributes[name].map { $0.matches(value) } == true
                    || key.attributes[name].map { $0.matches(value) } == true
            }
            if attributesMatch { pairs.append((certificate, key)) }
        }
        return pairs
    }

    static func identityResult(_ pairs: [(StoredItem, StoredItem)], _ query: ParsedQuery) -> CFTypeRef {
        let values: [AnyObject] = pairs.map { certificate, key -> AnyObject in
            var identity: SecIdentity?
            if let certificateRef = reference(certificate) as? SecCertificate, let keyRef = reference(key) as? SecKey {
                identity = SecIdentity(certificate: certificateRef, privateKey: keyRef)
            }
            let onlyRef = query.returnRef && !query.returnAttributes && !query.returnData && !query.returnPersistentRef
            if onlyRef, let identity { return identity }
            var dictionary: [String: Any] = [kSecClass: kSecClassIdentity as String]
            if query.returnAttributes {
                for (name, value) in key.attributes where !name.hasPrefix("androidkit.") { dictionary[name] = value.object }
                for (name, value) in certificate.attributes where !name.hasPrefix("androidkit.") { dictionary[name] = value.object }
            }
            if query.returnData, let data = certificate.data { dictionary[kSecValueData] = data }
            if query.returnPersistentRef { dictionary[kSecValuePersistentRef] = persistentRef(certificate) }
            if query.returnRef, let identity { dictionary[kSecValueRef] = identity }
            return dictionary as NSDictionary
        }
        if case .one = query.limit, let first = values.first { return first }
        return values as NSArray
    }

    /// The key or certificate an item holds.
    static func reference(_ item: StoredItem) -> AnyObject? {
        switch item.itemClass {
        case String(kSecClassCertificate):
            return item.data.flatMap { SecCertificateCreateWithData(nil, NSData(data: $0)) }
        case String(kSecClassKey):
            let key: SecKey?
            if case .string(let alias)? = item.attributes[keystoreAliasAttribute] {
                key = KeystoreKeys.existing(alias: alias)
            } else if let data = item.data {
                let rsa = item.attributes[kSecAttrKeyType] == .string(kSecAttrKeyTypeRSA as String)
                let isPrivate = item.attributes[kSecAttrKeyClass] == .string(kSecAttrKeyClassPrivate as String)
                key = try? SecKey(externalRepresentation: data, rsa: rsa, isPrivate: isPrivate)
            } else {
                key = nil
            }
            guard let key else { return nil }
            var attributes: [String: Any] = [kSecAttrIsPermanent: NSNumber(value: true)]
            for name in [kSecAttrLabel, kSecAttrApplicationTag, kSecAttrAccessGroup, kSecAttrIsExtractable, kSecAttrAccessible] {
                if let value = item.attributes[name] { attributes[name] = value.object }
            }
            key.extraAttributes = attributes
            return key
        default:
            return nil
        }
    }

    static func sameIdentity(_ a: StoredItem, _ b: StoredItem) -> Bool {
        guard a.itemClass == b.itemClass, let keys = primaryKeys[a.itemClass] else { return false }
        for key in keys {
            switch (a.attributes[key], b.attributes[key]) {
            case (nil, nil): continue
            case let (x?, y?) where x.matches(y): continue
            default: return false
            }
        }
        return true
    }

    // MARK: Results

    /// One value for `kSecMatchLimitOne`, otherwise an array; each value is the data, the persistent reference or
    /// a dictionary of attributes, by what the query asked for.
    static func resultObject(for items: [StoredItem], _ query: ParsedQuery) -> CFTypeRef {
        let values = items.map { value(for: $0, query) }
        if case .one = query.limit, let first = values.first { return first }
        return values as NSArray
    }

    private static func value(for item: StoredItem, _ query: ParsedQuery) -> AnyObject {
        let wantsRef = query.returnRef && refClasses.contains(item.itemClass)
        let onlyData = query.returnData && !query.returnAttributes && !query.returnPersistentRef && !wantsRef
        let onlyPersistentRef = query.returnPersistentRef && !query.returnAttributes && !query.returnData && !wantsRef
        let onlyRef = wantsRef && !query.returnAttributes && !query.returnData && !query.returnPersistentRef
        if onlyData { return (item.data ?? Data()) as NSData }
        if onlyPersistentRef { return persistentRef(item) as NSData }
        if onlyRef, let reference = reference(item) { return reference }
        var dictionary: [String: Any] = [kSecClass: item.itemClass]
        if query.returnAttributes {
            for (key, value) in item.attributes where !key.hasPrefix("androidkit.") { dictionary[key] = value.object }
        }
        if query.returnData, let data = item.data { dictionary[kSecValueData] = data }
        if query.returnPersistentRef { dictionary[kSecValuePersistentRef] = persistentRef(item) }
        if wantsRef, let reference = reference(item) { dictionary[kSecValueRef] = reference }
        return dictionary as NSDictionary
    }

    static func persistentRef(_ item: StoredItem) -> Data {
        withUnsafeBytes(of: item.id.uuid) { Data($0) }
    }

    // MARK: Loading and saving

    /// Runs `body` on the items, read first if need be. When it reports a change, the items are saved, and kept only
    /// if saving works.
    private func withItems(_ body: (inout [StoredItem]) -> (OSStatus, Bool)) -> OSStatus {
        lock.lock()
        defer { lock.unlock() }
        let storage = AndroidKeychain.storage
        if items == nil {
            switch Self.load(storage) {
            case .success(let loaded): items = loaded
            case .failure(let error): return error.status
            }
        }
        var working = items ?? []
        let (status, changed) = body(&working)
        guard status == errSecSuccess, changed else { return status }
        do {
            let blob = try JSONEncoder().encode(StoredKeychain(items: working))
            try storage.save(blob)
        } catch KeychainStorageError.unavailable(let reason) {
            log("keychain unavailable: \(reason)")
            return errSecNotAvailable
        } catch {
            log("couldn't save the keychain: \(error)")
            return errSecIO
        }
        items = working
        return status
    }

    private static func load(_ storage: any KeychainStorage) -> Result<[StoredItem], OSStatusError> {
        let blob: Data?
        do {
            blob = try storage.load()
        } catch KeychainStorageError.unavailable(let reason) {
            log("keychain unavailable: \(reason)")
            return .failure(OSStatusError(errSecNotAvailable))
        } catch {
            // The key is gone or the file is damaged: the items can't be read again, so start over.
            log("the stored keychain can't be read, starting empty: \(error)")
            return .success([])
        }
        guard let blob else { return .success([]) }
        do {
            return .success(try JSONDecoder().decode(StoredKeychain.self, from: blob).items)
        } catch {
            log("the stored keychain can't be decoded, starting empty: \(error)")
            return .success([])
        }
    }
}

struct OSStatusError: Error {
    let status: OSStatus
    init(_ status: OSStatus) { self.status = status }
}

/// Writes a warning to logcat (standard error off Android), under the tag `Security`.
func log(_ message: String) {
    auk_log(5, "Security", message)
}

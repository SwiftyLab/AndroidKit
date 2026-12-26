import CommonCrypto
import CryptoKit
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Network
import os
import Security

/// Logger and os_log both reach logcat, under the subsystem's tag and OSLog's.
enum OSLogCheck {
    static func run() {
        let logger = Logger(subsystem: "FrameworksDemo", category: "oslog")
        let secret = "hidden-value"
        logger.debug("debug line \(42)")
        logger.notice("private value is \(secret)")
        logger.warning("warning with a public value \(secret, privacy: .public)")
        os_log("os_log %{public}@ %d", log: OSLog(subsystem: "FrameworksDemo", category: "oslog"), type: .info, "formatted", 7)
        Smoke.log("oslog", .pass, "wrote debug, notice, warning and os_log lines (see the oslog category)")
    }
}

/// SHA-256 of "abc" from CryptoKit and from CommonCrypto, against the standard's test vector.
enum CryptoCheck {
    static let expected = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"

    static func run() {
        let data = Data("abc".utf8)
        let kit = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        var digest = [UInt8](repeating: 0, count: Int(CC_SHA256_DIGEST_LENGTH))
        data.withUnsafeBytes { _ = CC_SHA256($0.baseAddress, CC_LONG(data.count), &digest) }
        let common = digest.map { String(format: "%02x", $0) }.joined()
        let key = SymmetricKey(size: .bits256)
        let sealed = try? AES.GCM.seal(data, using: key)
        let opened = sealed.flatMap { try? AES.GCM.open($0, using: key) }
        if kit == expected, common == expected, opened == data {
            Smoke.log("crypto", .pass, "SHA256 \(kit.prefix(16))... from both, AES-GCM round trip")
        } else {
            Smoke.log("crypto", .fail, "CryptoKit \(kit), CommonCrypto \(common), AES-GCM \(opened == data)")
        }
    }
}

/// The current locale, calendar and preferred languages. They follow the device's language and region, as on iOS: a
/// device set to English (United States) gives en_US, US measurements and weeks from Sunday. The World region (001)
/// means the device's region didn't reach Foundation.
enum LocaleCheck {
    static func run() {
        let locale = Locale.current
        let region = locale.region?.identifier ?? "none"
        let detail = "\(locale.identifier), region \(region), \(locale.measurementSystem.identifier) units, "
            + "first weekday \(Calendar.current.firstWeekday), languages \(Locale.preferredLanguages), "
            + "dates like \(Date(timeIntervalSince1970: 86_400 * 40).formatted(date: .abbreviated, time: .omitted))"
        Smoke.log("locale", region == "001" || region == "none" ? .fail : .pass, detail)
    }
}

/// Reads the item the last launch wrote, then replaces it with one naming this launch.
enum KeychainCheck {
    static let service = "FrameworksDemo.smoke"
    static let account = "launch"

    static func run() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: CFTypeRef?
        let found = SecItemCopyMatching(query as CFDictionary, &result)
        let previous = (result as? Data).flatMap { String(data: $0, encoding: .utf8) }
        if found == errSecSuccess {
            Smoke.log("keychain", .info, "found the last launch's item: \(previous ?? "?")")
        } else if found == errSecItemNotFound {
            Smoke.log("keychain", .info, "no item from an earlier launch")
        } else {
            Smoke.log("keychain", .fail, "SecItemCopyMatching: \(found)")
            return
        }
        let base: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(base as CFDictionary)
        let value = "written \(ISO8601DateFormatter().string(from: Date()))"
        var add = base
        add[kSecValueData as String] = Data(value.utf8)
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        let added = SecItemAdd(add as CFDictionary, nil)
        var check: CFTypeRef?
        let reread = SecItemCopyMatching(query as CFDictionary, &check)
        let readBack = (check as? Data).flatMap { String(data: $0, encoding: .utf8) }
        guard added == errSecSuccess, reread == errSecSuccess, readBack == value else {
            Smoke.log("keychain", .fail, "add \(added), read \(reread), value \(readBack ?? "nil")")
            return
        }
        Smoke.log("keychain", .pass, (previous.map { "previous launch's item: \($0); " } ?? "first launch; ") + "now \(value)")
    }
}

/// The first few paths NWPathMonitor reports.
final class NetworkCheck: @unchecked Sendable {
    static let shared = NetworkCheck()
    private var monitor: NWPathMonitor?
    private let queue = DispatchQueue(label: "FrameworksDemo.network")

    func run() {
        monitor?.cancel()
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { path in
            let interfaces = path.availableInterfaces.map { "\($0.name)(\($0.type))" }.joined(separator: ",")
            let detail = "status \(path.status), interfaces [\(interfaces)], expensive \(path.isExpensive), "
                + "constrained \(path.isConstrained), IPv4 \(path.supportsIPv4), DNS \(path.supportsDNS)"
            Smoke.log("network", path.status == .satisfied ? .pass : .info, detail)
        }
        monitor.start(queue: queue)
        self.monitor = monitor
    }
}

/// A plain URLSession request, to tell a network or TLS problem from a framework's.
enum URLSessionCheck {
    static func run() {
        let url = URL(string: "https://tile.openstreetmap.org/0/0/0.png")!
        URLSession.shared.dataTask(with: url) { data, response, error in
            if let error {
                Smoke.log("urlsession", .fail, "\(url.host ?? ""): \(error.localizedDescription) (\((error as NSError).code))")
            } else {
                let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                Smoke.log("urlsession", status == 200 ? .pass : .fail, "HTTP \(status), \(data?.count ?? 0) bytes")
            }
        }.resume()
    }
}

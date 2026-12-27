import Crypto
import Dispatch
import Foundation

/// Certificates to evaluate, the policies to check them against, and the outcome. Evaluation is AndroidKit's own,
/// in Swift: it builds a chain from the leaf through the given intermediates to an anchor (the custom anchors, or
/// the system's CA certificates), checks every signature with swift-crypto, the validity dates, the CA constraints
/// and, for TLS, the host name and purpose. See docs/frameworks/security.md for what it doesn't check.
public final class SecTrust: Hashable, @unchecked Sendable {
    private let lock = NSLock()
    fileprivate var certificates: [SecCertificate]
    fileprivate var policies: [SecPolicy]
    fileprivate var customAnchors: [SecCertificate]?
    fileprivate var anchorsOnly = true
    fileprivate var verifyDate: Date?
    fileprivate var networkFetchAllowed = false
    fileprivate var ocspResponses: [Data] = []
    fileprivate var signedCertificateTimestamps: [Data] = []
    fileprivate var exceptions: Data?
    fileprivate var outcome: TrustOutcome?

    init(certificates: [SecCertificate], policies: [SecPolicy]) {
        self.certificates = certificates
        self.policies = policies
    }

    public static func == (lhs: SecTrust, rhs: SecTrust) -> Bool { lhs === rhs }
    public func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }

    fileprivate func withLock<T>(_ body: () throws -> T) rethrows -> T {
        lock.lock()
        defer { lock.unlock() }
        return try body()
    }

    /// Changing an input forgets the last outcome.
    fileprivate func change(_ body: () -> Void) {
        withLock {
            body()
            outcome = nil
        }
    }

    /// The outcome, evaluating first if nothing has been evaluated since the last change.
    fileprivate func evaluated() -> TrustOutcome {
        withLock {
            if let outcome { return outcome }
            let made = TrustEvaluator(trust: self).evaluate()
            outcome = made
            return made
        }
    }

    fileprivate var leafExceptionData: Data? {
        certificates.first.map { Data("androidkit-trust-exception:".utf8) + Data(SHA256.hash(data: $0.der)) }
    }
}

public typealias SecTrustRef = SecTrust

/// Called with the trust and its result (`SecTrustEvaluateAsync`).
public typealias SecTrustCallback = (SecTrust, SecTrustResultType) -> Void
/// Called with the trust, whether it's trusted, and why not (`SecTrustEvaluateAsyncWithError`).
public typealias SecTrustWithErrorCallback = (SecTrust, Bool, CFError?) -> Void

struct TrustOutcome {
    var result: SecTrustResultType
    var chain: [SecCertificate]
    var error: NSError?
    var date: Date
}

// MARK: Evaluation

/// The system's CA certificates: on Android, the files in the Conscrypt module's and the system's `cacerts`
/// folders; on Linux, the usual CA bundle. Read once.
enum SystemAnchors {
    static let all: [SecCertificate] = load()

    private static func load() -> [SecCertificate] {
        var certificates: [SecCertificate] = []
        var seen = Set<Data>()
        func add(_ der: Data) {
            guard !seen.contains(der), let certificate = SecCertificateCreateWithData(nil, NSData(data: der)) else { return }
            seen.insert(der)
            certificates.append(certificate)
        }
        #if os(Android)
        let folders = ["/apex/com.android.conscrypt/cacerts", "/system/etc/security/cacerts"]
        for folder in folders {
            guard let names = try? FileManager.default.contentsOfDirectory(atPath: folder) else { continue }
            for name in names.sorted() {
                guard let text = try? String(contentsOfFile: folder + "/" + name, encoding: .utf8) else { continue }
                PEM.blocks(text).forEach(add)
            }
            if !certificates.isEmpty { break }
        }
        #else
        for path in ["/etc/ssl/certs/ca-certificates.crt", "/etc/pki/tls/certs/ca-bundle.crt", "/etc/ssl/cert.pem"] {
            guard let text = try? String(contentsOfFile: path, encoding: .utf8) else { continue }
            PEM.blocks(text).forEach(add)
            if !certificates.isEmpty { break }
        }
        #endif
        return certificates
    }
}

private struct TrustFailure: Error {
    let status: OSStatus
    let message: String
    var fatal = false
}

private struct TrustEvaluator {
    let certificates: [SecCertificate]
    let policies: [SecPolicy]
    let anchors: [SecCertificate]
    let systemAnchorSet: Set<Data>
    let date: Date
    let exceptions: Data?
    let exceptionMatch: Data?

    init(trust: SecTrust) {
        certificates = trust.certificates
        policies = trust.policies
        let custom = trust.customAnchors ?? []
        let useSystem = trust.customAnchors == nil || !trust.anchorsOnly
        let system = useSystem ? SystemAnchors.all : []
        anchors = custom + system
        systemAnchorSet = Set(system.map(\.der)).subtracting(custom.map(\.der))
        date = trust.verifyDate ?? Date()
        exceptions = trust.exceptions
        exceptionMatch = trust.leafExceptionData
    }

    func evaluate() -> TrustOutcome {
        guard let leaf = certificates.first else {
            return TrustOutcome(result: .invalid, chain: [], error: secError(errSecParam, "There are no certificates."), date: date)
        }
        var chain = [leaf]
        do {
            chain = try buildChain(from: leaf)
            try check(chain)
            return TrustOutcome(result: .unspecified, chain: chain, error: nil, date: date)
        } catch let failure as TrustFailure {
            if let exceptions, exceptions == exceptionMatch {
                return TrustOutcome(result: .proceed, chain: chain, error: nil, date: date)
            }
            let error = secError(failure.status, failure.message)
            return TrustOutcome(result: failure.fatal ? .fatalTrustFailure : .recoverableTrustFailure,
                                chain: chain, error: error, date: date)
        } catch {
            return TrustOutcome(result: .otherError, chain: chain, error: secError(errSecInternalComponent, "\(error)"), date: date)
        }
    }

    /// The leaf, the intermediates that issued each certificate in turn, and the anchor that ends it.
    private func buildChain(from leaf: SecCertificate) throws -> [SecCertificate] {
        var chain = [leaf]
        let anchorSet = Set(anchors.map(\.der))
        let intermediates = certificates.dropFirst()
        while chain.count <= 10 {
            let current = chain[chain.count - 1]
            if anchorSet.contains(current.der) { return chain }
            let candidates = anchors.filter { issued(current, by: $0) } + intermediates.filter { candidate in
                !chain.contains(candidate) && issued(current, by: candidate)
            }
            guard let issuer = candidates.first(where: { signed(current, by: $0) }) else {
                if !candidates.isEmpty {
                    throw TrustFailure(status: errSecInvalidSignature,
                                       message: "“\(summary(current))” has a signature its issuer didn't make.", fatal: true)
                }
                throw TrustFailure(status: errSecNotTrusted,
                                   message: "“\(summary(current))” isn't issued by a trusted certificate.")
            }
            chain.append(issuer)
        }
        throw TrustFailure(status: errSecCreateChainFailed, message: "The certificate chain is too long.")
    }

    private func issued(_ certificate: SecCertificate, by issuer: SecCertificate) -> Bool {
        let subjectMatches = certificate.parsed.issuer.der == issuer.parsed.subject.der
            || X509Certificate.normalized(certificate.parsed.issuer) == X509Certificate.normalized(issuer.parsed.subject)
        guard subjectMatches else { return false }
        if let authority = certificate.parsed.authorityKeyID, let subjectKey = issuer.parsed.subjectKeyID {
            return authority == subjectKey
        }
        return true
    }

    private func signed(_ certificate: SecCertificate, by issuer: SecCertificate) -> Bool {
        guard let key = SecCertificateCopyKey(issuer) else { return false }
        let algorithm: KeyAlgorithm
        switch certificate.parsed.signatureAlgorithm {
        case OID.sha256WithRSA: algorithm = .rsaSignature(pss: false, .message(.sha256))
        case OID.sha384WithRSA: algorithm = .rsaSignature(pss: false, .message(.sha384))
        case OID.sha512WithRSA: algorithm = .rsaSignature(pss: false, .message(.sha512))
        case OID.ecdsaWithSHA256: algorithm = .ecdsa(raw: false, .message(.sha256))
        case OID.ecdsaWithSHA384: algorithm = .ecdsa(raw: false, .message(.sha384))
        case OID.ecdsaWithSHA512: algorithm = .ecdsa(raw: false, .message(.sha512))
        default: return false
        }
        return (try? key.verify(algorithm, certificate.parsed.tbs, certificate.parsed.signature)) ?? false
    }

    private func summary(_ certificate: SecCertificate) -> String {
        SecCertificateCopySubjectSummary(certificate) ?? "certificate"
    }

    private func check(_ chain: [SecCertificate]) throws {
        let anchoredToSystem = chain.last.map { systemAnchorSet.contains($0.der) } ?? false
        for (index, certificate) in chain.enumerated() {
            let parsed = certificate.parsed
            if date < parsed.notBefore || date > parsed.notAfter {
                throw TrustFailure(status: date < parsed.notBefore ? errSecCertificateNotValidYet : errSecCertificateExpired,
                                   message: "“\(summary(certificate))” isn't valid on \(date).")
            }
            if let unknown = parsed.extensions.first(where: { $0.critical && !X509Certificate.knownExtensions.contains($0.oid) }) {
                throw TrustFailure(status: errSecUnknownCriticalExtensionFlag,
                                   message: "“\(summary(certificate))” has a critical extension (\(unknown.oid)) that isn't understood.")
            }
            let isAnchor = index == chain.count - 1 && chain.count > 1
            if index > 0 && !isAnchor {
                guard parsed.isCA, parsed.allowsKeyUsage(bit: 5) else {
                    throw TrustFailure(status: errSecNoBasicConstraintsCA, message: "“\(summary(certificate))” isn't a CA.")
                }
                if let pathLength = parsed.pathLength, index - 1 > pathLength {
                    throw TrustFailure(status: errSecPathLengthConstraintExceeded,
                                       message: "“\(summary(certificate))” allows a shorter chain.")
                }
            }
            if index > 0, parsed.hasNameConstraints {
                throw TrustFailure(status: errSecNotTrusted,
                                   message: "“\(summary(certificate))” has name constraints, which aren't checked here.")
            }
        }
        for policy in policies {
            switch policy.kind {
            case .basic:
                break
            case .ssl(let server, let hostname):
                try checkTLS(chain, server: server, hostname: hostname, anchoredToSystem: anchoredToSystem)
            case .revocation(let flags):
                if flags & kSecRevocationRequirePositiveResponse != 0 {
                    throw TrustFailure(status: errSecIncompleteCertRevocationCheck,
                                       message: "Revocation can't be checked here, and a positive response is required.")
                }
            }
        }
    }

    private func checkTLS(_ chain: [SecCertificate], server: Bool, hostname: String?, anchoredToSystem: Bool) throws {
        let leaf = chain[0]
        let parsed = leaf.parsed
        if let usages = parsed.extendedKeyUsage {
            let wanted = server ? OID.serverAuth : OID.clientAuth
            guard usages.contains(wanted) || usages.contains(OID.anyExtendedKeyUsage) else {
                throw TrustFailure(status: errSecInvalidExtendedKeyUsage,
                                   message: "“\(summary(leaf))” isn't for a TLS \(server ? "server" : "client").")
            }
        }
        if let hostname, !hostname.isEmpty {
            guard HostnameMatch.matches(hostname, dnsNames: parsed.dnsNames, ipAddresses: parsed.ipAddresses) else {
                throw TrustFailure(status: errSecHostNameMismatch, message: "“\(summary(leaf))” isn't for \(hostname).")
            }
        }
        for certificate in chain.dropLast() {
            if case .rsaPublic(let key)? = SecCertificateCopyKey(certificate)?.material, key.keySizeInBits < 2048 {
                throw TrustFailure(status: errSecNotTrusted, message: "“\(summary(certificate))” has an RSA key under 2048 bits.")
            }
            if certificate.parsed.signatureAlgorithm == OID.sha1WithRSA {
                throw TrustFailure(status: errSecNotTrusted, message: "“\(summary(certificate))” is signed with SHA-1.")
            }
        }
        // Publicly trusted server certificates have limited lifetimes: 825 days from July 2019, 398 from September
        // 2020.
        if server, anchoredToSystem {
            let days = parsed.notAfter.timeIntervalSince(parsed.notBefore) / 86_400
            let issued = parsed.notBefore.timeIntervalSince1970
            if (issued >= 1_598_918_400 && days > 398) || (issued >= 1_561_939_200 && days > 825) {
                throw TrustFailure(status: errSecCertificateValidityPeriodTooLong,
                                   message: "“\(summary(leaf))” is valid for too long.")
            }
        }
    }
}

/// Host names against a certificate's alternative names: DNS names case-insensitively, with a wildcard only as a
/// whole leftmost label (`*.example.com` matches `a.example.com`, not `example.com` or `a.b.example.com`); IP
/// literals against IP address entries. The common name isn't used.
enum HostnameMatch {
    static func matches(_ host: String, dnsNames: [String], ipAddresses: [Data]) -> Bool {
        var name = host.lowercased()
        if name.hasSuffix(".") { name.removeLast() }
        if let address = ipBytes(name) { return ipAddresses.contains(address) }
        let labels = name.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.count >= 2, !labels.contains(where: \.isEmpty) else { return false }
        for pattern in dnsNames {
            var candidate = pattern.lowercased()
            if candidate.hasSuffix(".") { candidate.removeLast() }
            let parts = candidate.split(separator: ".", omittingEmptySubsequences: false)
            guard parts.count == labels.count else { continue }
            if parts[0] == "*" {
                guard parts.count >= 3, parts.dropFirst() == labels.dropFirst() else { continue }
                return true
            }
            if parts == labels { return true }
        }
        return false
    }

    /// The bytes of an IPv4 or IPv6 literal.
    static func ipBytes(_ text: String) -> Data? {
        let trimmed = text.hasPrefix("[") && text.hasSuffix("]") ? String(text.dropFirst().dropLast()) : text
        let parts = trimmed.split(separator: ".", omittingEmptySubsequences: false)
        if parts.count == 4, let bytes = Optional(parts.compactMap { UInt8($0) }), bytes.count == 4,
           parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isNumber) }) {
            return Data(bytes)
        }
        guard trimmed.contains(":") else { return nil }
        let halves = trimmed.components(separatedBy: "::")
        guard halves.count <= 2 else { return nil }
        func groups(_ part: String) -> [UInt16]? {
            if part.isEmpty { return [] }
            let pieces = part.split(separator: ":", omittingEmptySubsequences: false)
            var values: [UInt16] = []
            for piece in pieces {
                guard !piece.isEmpty, piece.count <= 4, let value = UInt16(piece, radix: 16) else { return nil }
                values.append(value)
            }
            return values
        }
        guard let head = groups(halves[0]) else { return nil }
        var all = head
        if halves.count == 2 {
            guard let tail = groups(halves[1]), head.count + tail.count < 8 else { return nil }
            all += Array(repeating: 0, count: 8 - head.count - tail.count) + tail
        }
        guard all.count == 8 else { return nil }
        return Data(all.flatMap { [UInt8($0 >> 8), UInt8($0 & 0xFF)] })
    }
}

// MARK: Calls

/// The type number of trusts.
public func SecTrustGetTypeID() -> CFTypeID { SecTypeID.trust }

private func makeTrust(_ certificates: Any, _ policies: Any?, _ trust: UnsafeMutablePointer<SecTrust?>) -> OSStatus {
    let list = elements(of: certificates).compactMap { $0 as? SecCertificate }
    guard !list.isEmpty else { return errSecParam }
    let rules = elements(of: policies).compactMap { $0 as? SecPolicy }
    trust.pointee = SecTrust(certificates: list, policies: rules.isEmpty ? [SecPolicyCreateBasicX509()] : rules)
    return errSecSuccess
}

/// A trust for `certificates` (one certificate, or an array with the leaf first and the intermediates after) and
/// `policies` (one, an array, or nil for the basic X.509 policy).
public func SecTrustCreateWithCertificates(_ certificates: CFTypeRef, _ policies: CFTypeRef?,
                                           _ trust: UnsafeMutablePointer<SecTrust?>) -> OSStatus {
    makeTrust(certificates, policies, trust)
}

/// The same, for an array of certificates (`[leaf, intermediate] as CFArray`).
public func SecTrustCreateWithCertificates(_ certificates: CFArray, _ policies: CFTypeRef?,
                                           _ trust: UnsafeMutablePointer<SecTrust?>) -> OSStatus {
    makeTrust(certificates, policies, trust)
}

/// The same, for arrays of certificates and policies.
@_disfavoredOverload
public func SecTrustCreateWithCertificates(_ certificates: CFArray, _ policies: CFArray?,
                                           _ trust: UnsafeMutablePointer<SecTrust?>) -> OSStatus {
    makeTrust(certificates, policies, trust)
}

/// The same, for one certificate and an array of policies.
@_disfavoredOverload
public func SecTrustCreateWithCertificates(_ certificates: CFTypeRef, _ policies: CFArray?,
                                           _ trust: UnsafeMutablePointer<SecTrust?>) -> OSStatus {
    makeTrust(certificates, policies, trust)
}

/// Replaces the policies (one, or an array).
public func SecTrustSetPolicies(_ trust: SecTrust, _ policies: CFTypeRef) -> OSStatus {
    let rules = elements(of: policies).compactMap { $0 as? SecPolicy }
    trust.change { trust.policies = rules }
    return errSecSuccess
}

/// The same, for an array of policies.
public func SecTrustSetPolicies(_ trust: SecTrust, _ policies: CFArray) -> OSStatus {
    let rules = elements(of: policies).compactMap { $0 as? SecPolicy }
    trust.change { trust.policies = rules }
    return errSecSuccess
}

/// Sets `policies` to the trust's policies.
public func SecTrustCopyPolicies(_ trust: SecTrust, _ policies: UnsafeMutablePointer<CFArray?>) -> OSStatus {
    policies.pointee = trust.withLock { trust.policies }
    return errSecSuccess
}

/// Trusts only these certificates as anchors (and, after `SecTrustSetAnchorCertificatesOnly(trust, false)`, the
/// system's too). Nil goes back to the system's.
public func SecTrustSetAnchorCertificates(_ trust: SecTrust, _ anchorCertificates: CFArray?) -> OSStatus {
    let anchors = anchorCertificates.map { elements(of: $0).compactMap { $0 as? SecCertificate } }
    trust.change {
        trust.customAnchors = anchors
        trust.anchorsOnly = true
    }
    return errSecSuccess
}

/// Whether only the custom anchors are trusted (true, the default once they're set) or the system's as well.
public func SecTrustSetAnchorCertificatesOnly(_ trust: SecTrust, _ anchorCertificatesOnly: Bool) -> OSStatus {
    trust.change { trust.anchorsOnly = anchorCertificatesOnly }
    return errSecSuccess
}

/// Sets `anchors` to the custom anchors, or nil if there are none.
public func SecTrustCopyCustomAnchorCertificates(_ trust: SecTrust, _ anchors: UnsafeMutablePointer<CFArray?>) -> OSStatus {
    anchors.pointee = trust.withLock { trust.customAnchors }
    return errSecSuccess
}

/// Evaluates as of `verifyDate` rather than now.
public func SecTrustSetVerifyDate(_ trust: SecTrust, _ verifyDate: CFDate) -> OSStatus {
    let date = Date(timeIntervalSinceReferenceDate: verifyDate.timeIntervalSinceReferenceDate)
    trust.change { trust.verifyDate = date }
    return errSecSuccess
}

/// The date evaluations use, as seconds since 2001.
public func SecTrustGetVerifyTime(_ trust: SecTrust) -> CFAbsoluteTime {
    (trust.withLock { trust.verifyDate } ?? Date()).timeIntervalSinceReferenceDate
}

/// Kept, and returned by `SecTrustGetNetworkFetchAllowed`; nothing is fetched (no missing intermediates or
/// revocation responses).
public func SecTrustSetNetworkFetchAllowed(_ trust: SecTrust, _ allowFetch: Bool) -> OSStatus {
    trust.withLock { trust.networkFetchAllowed = allowFetch }
    return errSecSuccess
}

public func SecTrustGetNetworkFetchAllowed(_ trust: SecTrust, _ allowFetch: UnsafeMutablePointer<DarwinBoolean>) -> OSStatus {
    allowFetch.pointee = DarwinBoolean(trust.withLock { trust.networkFetchAllowed })
    return errSecSuccess
}

/// Kept; stapled OCSP responses aren't checked.
public func SecTrustSetOCSPResponse(_ trust: SecTrust, _ responseData: CFTypeRef?) -> OSStatus {
    let responses = elements(of: responseData).compactMap { ($0 as? Data) ?? ($0 as? NSData).map { Data(referencing: $0) } }
    trust.withLock { trust.ocspResponses = responses }
    return errSecSuccess
}

/// Kept; certificate transparency isn't checked.
public func SecTrustSetSignedCertificateTimestamps(_ trust: SecTrust, _ sctArray: CFArray?) -> OSStatus {
    let timestamps = elements(of: sctArray).compactMap { ($0 as? Data) ?? ($0 as? NSData).map { Data(referencing: $0) } }
    trust.withLock { trust.signedCertificateTimestamps = timestamps }
    return errSecSuccess
}

/// Evaluates (if it hasn't been since the last change). Returns whether the chain is trusted; if not, sets `error`
/// to why (`NSOSStatusErrorDomain`, e.g. `errSecNotTrusted`, `errSecCertificateExpired`, `errSecHostNameMismatch`).
public func SecTrustEvaluateWithError(_ trust: SecTrust, _ error: UnsafeMutablePointer<CFError?>?) -> Bool {
    let outcome = trust.evaluated()
    let trusted = outcome.result == .unspecified || outcome.result == .proceed
    error?.pointee = trusted ? nil : outcome.error
    return trusted
}

/// Evaluates on a background queue and calls `result` on `queue`.
public func SecTrustEvaluateAsyncWithError(_ trust: SecTrust, _ queue: dispatch_queue_t,
                                           _ result: @escaping SecTrustWithErrorCallback) -> OSStatus {
    DispatchQueue.global().async {
        var failure: CFError?
        let trusted = SecTrustEvaluateWithError(trust, &failure)
        let error = failure
        queue.async { result(trust, trusted, error) }
    }
    return errSecSuccess
}

/// Evaluates and sets `result`.
@available(*, deprecated, renamed: "SecTrustEvaluateWithError")
public func SecTrustEvaluate(_ trust: SecTrust, _ result: UnsafeMutablePointer<SecTrustResultType>) -> OSStatus {
    result.pointee = trust.evaluated().result
    return errSecSuccess
}

/// Evaluates on a background queue and calls `result` on `queue` (or the background queue, for nil).
@available(*, deprecated, renamed: "SecTrustEvaluateAsyncWithError")
public func SecTrustEvaluateAsync(_ trust: SecTrust, _ queue: dispatch_queue_t?, _ result: @escaping SecTrustCallback) -> OSStatus {
    DispatchQueue.global().async {
        let outcome = trust.evaluated().result
        if let queue {
            queue.async { result(trust, outcome) }
        } else {
            result(trust, outcome)
        }
    }
    return errSecSuccess
}

/// The last evaluation's result (`.invalid` before the first).
public func SecTrustGetTrustResult(_ trust: SecTrust, _ result: UnsafeMutablePointer<SecTrustResultType>) -> OSStatus {
    result.pointee = trust.withLock { trust.outcome?.result } ?? .invalid
    return errSecSuccess
}

/// The last evaluation's result and date.
public func SecTrustCopyResult(_ trust: SecTrust) -> CFDictionary? {
    let outcome = trust.evaluated()
    return [
        kSecTrustResultValue: NSNumber(value: outcome.result.rawValue),
        kSecTrustEvaluationDate: outcome.date,
        kSecTrustRevocationChecked: NSNumber(value: false),
    ] as [AnyHashable: Any]
}

/// The evaluated chain, leaf first (evaluating if need be). When no chain to an anchor was found, as far as it got.
public func SecTrustCopyCertificateChain(_ trust: SecTrust) -> CFArray? {
    trust.evaluated().chain
}

/// How many certificates the evaluated chain has.
public func SecTrustGetCertificateCount(_ trust: SecTrust) -> CFIndex {
    trust.evaluated().chain.count
}

/// The certificate at `ix` in the evaluated chain.
@available(*, deprecated, renamed: "SecTrustCopyCertificateChain")
public func SecTrustGetCertificateAtIndex(_ trust: SecTrust, _ ix: CFIndex) -> SecCertificate? {
    let chain = trust.evaluated().chain
    return chain.indices.contains(ix) ? chain[ix] : nil
}

/// The leaf certificate's public key.
public func SecTrustCopyKey(_ trust: SecTrust) -> SecKey? {
    trust.withLock { trust.certificates.first }.flatMap(SecCertificateCopyKey)
}

@available(*, deprecated, renamed: "SecTrustCopyKey")
public func SecTrustCopyPublicKey(_ trust: SecTrust) -> SecKey? {
    SecTrustCopyKey(trust)
}

/// A title (and, for the certificate that failed, an error) for each certificate in the chain.
@available(*, deprecated, message: "Use SecTrustEvaluateWithError's error")
public func SecTrustCopyProperties(_ trust: SecTrust) -> CFArray? {
    let outcome = trust.evaluated()
    return outcome.chain.enumerated().map { index, certificate -> [AnyHashable: Any] in
        var properties: [AnyHashable: Any] = [kSecPropertyTypeTitle: SecCertificateCopySubjectSummary(certificate) ?? ""]
        if index == 0, let error = outcome.error { properties[kSecPropertyTypeError] = error.localizedDescription }
        return properties
    }
}

/// Data that makes later evaluations of this leaf certificate succeed, through `SecTrustSetExceptions`.
public func SecTrustCopyExceptions(_ trust: SecTrust) -> CFData? {
    trust.withLock { trust.leafExceptionData }.map { NSData(data: $0) }
}

/// Uses exceptions from `SecTrustCopyExceptions`; returns whether they're for this trust's leaf. Nil removes them.
public func SecTrustSetExceptions(_ trust: SecTrust, _ exceptions: CFData?) -> Bool {
    let data = exceptions.map { Data(referencing: $0) }
    var matches = false
    trust.change {
        trust.exceptions = data
        matches = data != nil && data == trust.leafExceptionData
    }
    return matches
}

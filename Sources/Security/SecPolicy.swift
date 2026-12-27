import Foundation

/// The rules a trust evaluation checks: basic X.509, TLS (with a host name), or revocation.
public final class SecPolicy: Hashable, @unchecked Sendable {
    enum Kind: Equatable {
        case basic
        case ssl(server: Bool, hostname: String?)
        case revocation(CFOptionFlags)
    }

    let kind: Kind

    init(_ kind: Kind) { self.kind = kind }

    public static func == (lhs: SecPolicy, rhs: SecPolicy) -> Bool { lhs.kind == rhs.kind }

    public func hash(into hasher: inout Hasher) {
        switch kind {
        case .basic: hasher.combine(0)
        case .ssl(let server, let hostname):
            hasher.combine(server)
            hasher.combine(hostname)
        case .revocation(let flags): hasher.combine(flags)
        }
    }

    var identifier: String {
        switch kind {
        case .basic: return kSecPolicyAppleX509Basic as String
        case .ssl: return kSecPolicyAppleSSL as String
        case .revocation: return kSecPolicyAppleRevocation as String
        }
    }
}

public typealias SecPolicyRef = SecPolicy

/// The type number of policies.
public func SecPolicyGetTypeID() -> CFTypeID { SecTypeID.policy }

/// The basic X.509 policy: a chain to a trusted anchor, valid signatures, and dates.
public func SecPolicyCreateBasicX509() -> SecPolicy { SecPolicy(.basic) }

/// The TLS policy: the basic checks, plus that the leaf is for `hostname` (when given) and for a server (or, with
/// `server` false, a client).
public func SecPolicyCreateSSL(_ server: Bool, _ hostname: CFString?) -> SecPolicy {
    SecPolicy(.ssl(server: server, hostname: hostname))
}

/// A revocation policy with `kSecRevocation` flags. Revocation isn't checked here (see docs/frameworks/security.md):
/// with `kSecRevocationRequirePositiveResponse`, evaluations that include this policy fail.
public func SecPolicyCreateRevocation(_ revocationFlags: CFOptionFlags) -> SecPolicy? {
    SecPolicy(.revocation(revocationFlags))
}

/// A policy from its identifier (`kSecPolicyAppleX509Basic`, `kSecPolicyAppleSSL` or `kSecPolicyAppleRevocation`)
/// and properties (`kSecPolicyName`, `kSecPolicyClient`, `kSecPolicyRevocationFlags`). Other identifiers give nil.
public func SecPolicyCreateWithProperties(_ policyIdentifier: CFTypeRef, _ properties: CFDictionary?) -> SecPolicy? {
    let identifier = (policyIdentifier as? String) ?? (policyIdentifier as? NSString).map { $0 as String }
    let properties = properties ?? [:]
    switch identifier {
    case String(kSecPolicyAppleX509Basic):
        return SecPolicy(.basic)
    case String(kSecPolicyAppleSSL):
        let client = properties[kSecPolicyClient].flatMap(ParsedQuery.bool) ?? false
        let name = (properties[kSecPolicyName] as? String) ?? (properties[kSecPolicyName] as? NSString).map { $0 as String }
        return SecPolicy(.ssl(server: !client, hostname: name))
    case String(kSecPolicyAppleRevocation):
        let flags = (properties[kSecPolicyRevocationFlags] as? NSNumber)?.uintValue
            ?? (properties[kSecPolicyRevocationFlags] as? UInt) ?? kSecRevocationUseAnyAvailableMethod
        return SecPolicy(.revocation(flags))
    default:
        return nil
    }
}

/// The policy's identifier and properties.
public func SecPolicyCopyProperties(_ policyRef: SecPolicy) -> CFDictionary? {
    var properties: [AnyHashable: Any] = [kSecPolicyOid: policyRef.identifier]
    switch policyRef.kind {
    case .basic:
        break
    case .ssl(let server, let hostname):
        if let hostname { properties[kSecPolicyName] = hostname }
        properties[kSecPolicyClient] = NSNumber(value: !server)
    case .revocation(let flags):
        properties[kSecPolicyRevocationFlags] = NSNumber(value: flags)
    }
    return properties
}

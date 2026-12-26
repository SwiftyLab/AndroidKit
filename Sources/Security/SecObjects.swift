import Foundation

// The object wrappers Network's TLS API passes certificates, identities and trusts in.

/// Any of the Security objects below.
public protocol OS_sec_object: NSObjectProtocol {}
/// A certificate, as an object.
public protocol OS_sec_certificate: NSObjectProtocol {}
/// An identity (a certificate with its private key), as an object.
public protocol OS_sec_identity: NSObjectProtocol {}
/// A trust, as an object.
public protocol OS_sec_trust: NSObjectProtocol {}

public typealias sec_object_t = any OS_sec_object
public typealias sec_certificate_t = any OS_sec_certificate
public typealias sec_identity_t = any OS_sec_identity
public typealias sec_trust_t = any OS_sec_trust

private final class CertificateObject: NSObject, OS_sec_object, OS_sec_certificate {
    let certificate: SecCertificate
    init(_ certificate: SecCertificate) { self.certificate = certificate }
}

private final class IdentityObject: NSObject, OS_sec_object, OS_sec_identity {
    let identity: SecIdentity
    let certificates: [SecCertificate]
    init(_ identity: SecIdentity, certificates: [SecCertificate]) {
        self.identity = identity
        self.certificates = certificates
    }
}

private final class TrustObject: NSObject, OS_sec_object, OS_sec_trust {
    let trust: SecTrust
    init(_ trust: SecTrust) { self.trust = trust }
}

/// A certificate object for `certificate`.
public func sec_certificate_create(_ certificate: SecCertificate) -> sec_certificate_t? {
    CertificateObject(certificate)
}

/// The certificate inside a certificate object.
public func sec_certificate_copy_ref(_ certificate: sec_certificate_t) -> Unmanaged<SecCertificate> {
    // Every sec_certificate_t comes from sec_certificate_create.
    Unmanaged.passRetained((certificate as! CertificateObject).certificate)
}

/// An identity object for `identity`, with its certificate as the chain.
public func sec_identity_create(_ identity: SecIdentity) -> sec_identity_t? {
    IdentityObject(identity, certificates: [identity.certificate])
}

/// An identity object for `identity`, with `certificates` (leaf first) as the chain it presents.
public func sec_identity_create_with_certificates(_ identity: SecIdentity, _ certificates: CFArray) -> sec_identity_t? {
    let chain = elements(of: certificates).compactMap { $0 as? SecCertificate }
    return IdentityObject(identity, certificates: chain.isEmpty ? [identity.certificate] : chain)
}

/// The identity inside an identity object.
public func sec_identity_copy_ref(_ identity: sec_identity_t) -> Unmanaged<SecIdentity>? {
    (identity as? IdentityObject).map { Unmanaged.passRetained($0.identity) }
}

/// Calls `handler` with each certificate of the identity's chain; false if it has none.
public func sec_identity_access_certificates(_ identity: sec_identity_t, _ handler: @escaping (sec_certificate_t) -> Void) -> Bool {
    guard let object = identity as? IdentityObject, !object.certificates.isEmpty else { return false }
    object.certificates.forEach { handler(CertificateObject($0)) }
    return true
}

/// A trust object for `trust`.
public func sec_trust_create(_ trust: SecTrust) -> sec_trust_t? {
    TrustObject(trust)
}

/// The trust inside a trust object.
public func sec_trust_copy_ref(_ trust: sec_trust_t) -> Unmanaged<SecTrust> {
    // Every sec_trust_t comes from sec_trust_create.
    Unmanaged.passRetained((trust as! TrustObject).trust)
}

/// Retains a Security object given as a pointer (`Unmanaged.toOpaque()`), and returns it.
public func sec_retain(_ obj: UnsafeMutableRawPointer!) -> UnsafeMutableRawPointer! {
    guard let obj else { return nil }
    _ = Unmanaged<AnyObject>.fromOpaque(obj).retain()
    return obj
}

/// Releases a Security object given as a pointer.
public func sec_release(_ obj: UnsafeMutableRawPointer!) {
    guard let obj else { return }
    Unmanaged<AnyObject>.fromOpaque(obj).release()
}

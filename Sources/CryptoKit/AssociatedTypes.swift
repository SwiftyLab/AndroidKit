import Crypto

// The associated types swift-crypto's types bind by inference, spelled out as iOS's CryptoKit declares them, so
// code that names them (`SHA256Digest.Iterator`, `P256.KeyAgreement.PrivateKey.PublicKey`) builds here too.

extension SHA256Digest {
    public typealias Element = UInt8
    public typealias Iterator = Array<UInt8>.Iterator
}

extension SHA384Digest {
    public typealias Element = UInt8
    public typealias Iterator = Array<UInt8>.Iterator
}

extension SHA512Digest {
    public typealias Element = UInt8
    public typealias Iterator = Array<UInt8>.Iterator
}

extension SHA3_256Digest {
    public typealias Element = UInt8
    public typealias Iterator = Array<UInt8>.Iterator
}

extension SHA3_384Digest {
    public typealias Element = UInt8
    public typealias Iterator = Array<UInt8>.Iterator
}

extension SHA3_512Digest {
    public typealias Element = UInt8
    public typealias Iterator = Array<UInt8>.Iterator
}

extension Insecure.SHA1Digest {
    public typealias Element = UInt8
    public typealias Iterator = Array<UInt8>.Iterator
}

extension Insecure.MD5Digest {
    public typealias Element = UInt8
    public typealias Iterator = Array<UInt8>.Iterator
}

extension HashedAuthenticationCode {
    public typealias Element = UInt8
    public typealias Iterator = Array<UInt8>.Iterator
}

extension AES.GCM.Nonce {
    public typealias Element = UInt8
    public typealias Iterator = Array<UInt8>.Iterator
}

extension ChaChaPoly.Nonce {
    public typealias Element = UInt8
    public typealias Iterator = Array<UInt8>.Iterator
}

extension Curve25519.KeyAgreement.PrivateKey {
    public typealias PublicKey = Curve25519.KeyAgreement.PublicKey
}

extension P256.KeyAgreement.PrivateKey {
    public typealias PublicKey = P256.KeyAgreement.PublicKey
}

extension P384.KeyAgreement.PrivateKey {
    public typealias PublicKey = P384.KeyAgreement.PublicKey
}

extension P521.KeyAgreement.PrivateKey {
    public typealias PublicKey = P521.KeyAgreement.PublicKey
}

extension XWingMLKEM768X25519.PrivateKey {
    public typealias PublicKey = XWingMLKEM768X25519.PublicKey
}

extension MLKEM768.PrivateKey {
    public typealias PublicKey = MLKEM768.PublicKey
}

extension MLKEM1024.PrivateKey {
    public typealias PublicKey = MLKEM1024.PublicKey
}

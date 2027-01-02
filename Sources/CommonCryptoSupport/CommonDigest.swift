// CommonCrypto's one-shot digests, HMAC and random bytes, the C functions CommonCrypto.h declares, on swift-crypto.
import Crypto

/// Hashes `length` bytes at `data` with `H` into `md` and returns `md`.
private func digest<H: HashFunction>(_: H.Type, _ data: UnsafeRawPointer?, _ length: UInt32, _ md: UnsafeMutablePointer<UInt8>?) -> UnsafeMutablePointer<UInt8>? {
    guard let md else { return nil }
    let bytes = UnsafeRawBufferPointer(start: length == 0 ? nil : data, count: Int(length))
    let result = H.hash(data: bytes)
    result.withUnsafeBytes { UnsafeMutableRawPointer(md).copyMemory(from: $0.baseAddress!, byteCount: $0.count) }
    return md
}

@_cdecl("CC_MD5")
public func _androidkit_CC_MD5(_ data: UnsafeRawPointer?, _ len: UInt32, _ md: UnsafeMutablePointer<UInt8>?) -> UnsafeMutablePointer<UInt8>? {
    digest(Insecure.MD5.self, data, len, md)
}

@_cdecl("CC_SHA1")
public func _androidkit_CC_SHA1(_ data: UnsafeRawPointer?, _ len: UInt32, _ md: UnsafeMutablePointer<UInt8>?) -> UnsafeMutablePointer<UInt8>? {
    digest(Insecure.SHA1.self, data, len, md)
}

@_cdecl("CC_SHA256")
public func _androidkit_CC_SHA256(_ data: UnsafeRawPointer?, _ len: UInt32, _ md: UnsafeMutablePointer<UInt8>?) -> UnsafeMutablePointer<UInt8>? {
    digest(SHA256.self, data, len, md)
}

@_cdecl("CC_SHA384")
public func _androidkit_CC_SHA384(_ data: UnsafeRawPointer?, _ len: UInt32, _ md: UnsafeMutablePointer<UInt8>?) -> UnsafeMutablePointer<UInt8>? {
    digest(SHA384.self, data, len, md)
}

@_cdecl("CC_SHA512")
public func _androidkit_CC_SHA512(_ data: UnsafeRawPointer?, _ len: UInt32, _ md: UnsafeMutablePointer<UInt8>?) -> UnsafeMutablePointer<UInt8>? {
    digest(SHA512.self, data, len, md)
}

@_cdecl("CCHmac")
public func _androidkit_CCHmac(
    _ algorithm: UInt32, _ key: UnsafeRawPointer?, _ keyLength: Int,
    _ data: UnsafeRawPointer?, _ dataLength: Int, _ macOut: UnsafeMutableRawPointer?
) {
    guard let macOut else { return }
    let keyBytes = UnsafeRawBufferPointer(start: keyLength == 0 ? nil : key, count: keyLength)
    let dataBytes = UnsafeRawBufferPointer(start: dataLength == 0 ? nil : data, count: dataLength)
    func write<H: HashFunction>(_: H.Type) {
        let mac = HMAC<H>.authenticationCode(for: dataBytes, using: SymmetricKey(data: keyBytes))
        mac.withUnsafeBytes { macOut.copyMemory(from: $0.baseAddress!, byteCount: $0.count) }
    }
    // kCCHmacAlgSHA1, MD5, SHA256, SHA384 and SHA512; swift-crypto has no SHA-224, so kCCHmacAlgSHA224 writes nothing.
    switch algorithm {
    case 0: write(Insecure.SHA1.self)
    case 1: write(Insecure.MD5.self)
    case 2: write(SHA256.self)
    case 3: write(SHA384.self)
    case 4: write(SHA512.self)
    default: break
    }
}

@_cdecl("CCRandomGenerateBytes")
public func _androidkit_CCRandomGenerateBytes(_ bytes: UnsafeMutableRawPointer?, _ count: Int) -> Int32 {
    guard count > 0 else { return CCStatusCode.success }
    guard let bytes else { return CCStatusCode.paramError }
    var generator = SystemRandomNumberGenerator()
    let buffer = UnsafeMutableRawBufferPointer(start: bytes, count: count)
    for index in buffer.indices { buffer[index] = generator.next() }
    return CCStatusCode.success
}

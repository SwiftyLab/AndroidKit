// CryptoKit's span-based API (RawSpan, MutableRawSpan and OutputRawSpan), which swift-crypto 4 doesn't have. Each
// call copies through swift-crypto's buffer-pointer and Data API: same results, one extra copy.
import Foundation
import Crypto

/// Copies a span's bytes, so they can go through swift-crypto's `DataProtocol` API.
@inline(__always)
private func array(_ span: RawSpan) -> [UInt8] {
    span.withUnsafeBytes { [UInt8]($0) }
}

/// Copies an optional span's bytes.
private func array(_ span: RawSpan?) -> [UInt8]? {
    switch span {
    case .some(let bytes): return bytes.withUnsafeBytes { [UInt8]($0) }
    case .none: return nil
    }
}

/// Appends bytes to an output span; false if it doesn't have room for all of them.
private func append<C: Collection<UInt8>>(_ bytes: C, to output: inout OutputRawSpan) -> Bool {
    guard output.freeCapacity >= bytes.count else { return false }
    output.withUnsafeMutableBytes { buffer, initialized in
        let rest = UnsafeMutableRawBufferPointer(rebasing: buffer[initialized...])
        rest.copyBytes(from: bytes)
        initialized += bytes.count
    }
    return true
}

/// Writes `bytes` over a mutable span of the same length.
private func overwrite<C: Collection<UInt8>>(_ span: inout MutableRawSpan, with bytes: C) {
    span.withUnsafeMutableBytes { buffer in
        precondition(buffer.count == bytes.count, "the output isn't the size of the input")
        buffer.copyBytes(from: bytes)
    }
}

// MARK: Hashes and MACs

extension HashFunction {
    /// Adds the span's bytes to the hash.
    public mutating func update(bytes: RawSpan) {
        bytes.withUnsafeBytes { update(bufferPointer: $0) }
    }

    /// The digest of the span's bytes.
    public static func hash(bytes: RawSpan) -> Self.Digest {
        var hasher = Self()
        hasher.update(bytes: bytes)
        return hasher.finalize()
    }
}

extension HMAC {
    /// Adds the span's bytes to the code being computed.
    public mutating func update(bytes: RawSpan) {
        update(data: array(bytes))
    }

    /// The authentication code of the span's bytes.
    public static func authenticationCode(for data: RawSpan, using key: SymmetricKey) -> HMAC<H>.MAC {
        authenticationCode(for: array(data), using: key)
    }
}

extension HKDF {
    /// Derives as many bytes as the output has room for, and appends them to it.
    public static func deriveKey(inputKeyMaterial: SymmetricKey, salt: RawSpan? = nil, info: RawSpan? = nil,
                                 output outputKey: inout OutputRawSpan) {
        let count = outputKey.freeCapacity
        guard count > 0 else { return }
        let saltBytes = array(salt) ?? []
        let infoBytes = array(info) ?? []
        let key = deriveKey(inputKeyMaterial: inputKeyMaterial, salt: saltBytes, info: infoBytes, outputByteCount: count)
        key.withUnsafeBytes { _ = append($0, to: &outputKey) }
    }

    /// The pseudorandom key for the input key material and salt.
    public static func extract(inputKeyMaterial: SymmetricKey, salt: RawSpan?) -> HashedAuthenticationCode<H> {
        extract(inputKeyMaterial: inputKeyMaterial, salt: array(salt))
    }

    /// Expands a pseudorandom key into as many bytes as the output has room for, and appends them to it.
    public static func expand(pseudoRandomKey prk: RawSpan, info: RawSpan?, into output: inout OutputRawSpan) {
        let count = output.freeCapacity
        guard count > 0 else { return }
        let key = expand(pseudoRandomKey: array(prk), info: array(info), outputByteCount: count)
        key.withUnsafeBytes { _ = append($0, to: &output) }
    }
}

// MARK: Keys

extension SymmetricKey {
    /// The key's bytes. A key keeps them in memory of its own, which lives as long as the key does.
    public var bytes: RawSpan {
        @_lifetime(borrow self)
        get {
            // swift-crypto keeps a key's bytes in a heap buffer that the key holds, so the address is stable while
            // the key is borrowed.
            let buffer = withUnsafeBytes { $0 }
            let span = RawSpan(_unsafeBytes: buffer)
            return _overrideLifetime(span, borrowing: self)
        }
    }

    /// A key with a copy of the span's bytes.
    public init(copying bytes: RawSpan) {
        self = bytes.withUnsafeBytes { SymmetricKey(data: $0) }
    }

    /// A key with a copy of the span's bytes, which are then set to zero.
    public init(copyingWithZeroing bytes: inout MutableRawSpan) {
        self = bytes.withUnsafeMutableBytes { buffer in
            let key = SymmetricKey(data: UnsafeRawBufferPointer(buffer))
            if let base = buffer.baseAddress { memset(base, 0, buffer.count) }
            return key
        }
    }

    /// A key of the given size whose bytes the callback writes. The callback must fill the whole output.
    public init<E>(size: SymmetricKeySize, initializingWith callback: (inout OutputRawSpan) throws(E) -> Void) throws(E) where E: Error {
        let count = size.bitCount / 8
        let buffer = UnsafeMutableRawBufferPointer.allocate(byteCount: count, alignment: 1)
        defer {
            if let base = buffer.baseAddress { memset(base, 0, count) }
            buffer.deallocate()
        }
        var output = OutputRawSpan(buffer: buffer, initializedCount: 0)
        try callback(&output)
        let written = output.finalize(for: buffer)
        precondition(written == count, "the callback wrote \(written) of the key's \(count) bytes")
        self.init(data: UnsafeRawBufferPointer(buffer))
    }
}

// MARK: Nonces

extension AES.GCM.Nonce {
    /// A nonce with a copy of the span's bytes; throws if there are fewer than 12.
    public init(copying bytes: RawSpan) throws {
        try self.init(data: array(bytes))
    }

    /// The nonce's bytes, for the duration of the access.
    public var bytes: RawSpan {
        _read {
            let copy = withUnsafeBytes { [UInt8]($0) }
            yield _overrideLifetime(copy.span.bytes, borrowing: self)
        }
    }

    /// The number of bytes in the nonce.
    public var count: Int { withUnsafeBytes { $0.count } }
}

extension ChaChaPoly.Nonce {
    /// A nonce with a copy of the span's bytes; throws unless there are 12.
    public init(copying bytes: RawSpan) throws {
        try self.init(data: array(bytes))
    }

    /// The nonce's bytes, for the duration of the access.
    public var bytes: RawSpan {
        _read {
            let copy = withUnsafeBytes { [UInt8]($0) }
            yield _overrideLifetime(copy.span.bytes, borrowing: self)
        }
    }

    /// The number of bytes in the nonce.
    public var count: Int { withUnsafeBytes { $0.count } }
}

// MARK: In-place encryption

/// The tag size of AES-GCM and ChaCha20-Poly1305.
private let tagByteCount = 16

extension AES.GCM {
    /// Encrypts the message where it is and appends the 16-byte authentication tag to `tag`.
    public static func seal(inPlace message: inout MutableRawSpan, using key: SymmetricKey, nonce: AES.GCM.Nonce,
                            authenticating authenticatedData: RawSpan? = nil, tag: inout OutputRawSpan) throws {
        guard tag.freeCapacity >= tagByteCount else { throw CryptoKitError.incorrectParameterSize }
        let plaintext = message.withUnsafeBytes { [UInt8]($0) }
        let box = try seal(plaintext, using: key, nonce: nonce, authenticating: array(authenticatedData) ?? [])
        overwrite(&message, with: box.ciphertext)
        _ = append(box.tag, to: &tag)
    }

    /// Checks the tag and decrypts the message where it is. On failure the message is left as it was.
    public static func open(inPlace message: inout MutableRawSpan, using key: SymmetricKey, nonce: AES.GCM.Nonce,
                            authenticating authenticatedData: RawSpan? = nil, tag: RawSpan) throws {
        let ciphertext = message.withUnsafeBytes { [UInt8]($0) }
        let box = try SealedBox(nonce: nonce, ciphertext: ciphertext, tag: array(tag))
        let plaintext = try open(box, using: key, authenticating: array(authenticatedData) ?? [])
        overwrite(&message, with: plaintext)
    }
}

extension ChaChaPoly {
    /// Encrypts the message where it is and appends the 16-byte authentication tag to `tag`.
    public static func seal(inPlace message: inout MutableRawSpan, using key: SymmetricKey, nonce: ChaChaPoly.Nonce,
                            authenticating authenticatedData: RawSpan? = nil, tag: inout OutputRawSpan) throws {
        guard tag.freeCapacity >= tagByteCount else { throw CryptoKitError.incorrectParameterSize }
        let plaintext = message.withUnsafeBytes { [UInt8]($0) }
        let box = try seal(plaintext, using: key, nonce: nonce, authenticating: array(authenticatedData) ?? [])
        overwrite(&message, with: box.ciphertext)
        _ = append(box.tag, to: &tag)
    }

    /// Checks the tag and decrypts the message where it is. On failure the message is left as it was.
    public static func open(inPlace message: inout MutableRawSpan, using key: SymmetricKey, nonce: ChaChaPoly.Nonce,
                            authenticating authenticatedData: RawSpan? = nil, tag: RawSpan) throws {
        let ciphertext = message.withUnsafeBytes { [UInt8]($0) }
        let box = try SealedBox(nonce: nonce, ciphertext: ciphertext, tag: array(tag))
        let plaintext = try open(box, using: key, authenticating: array(authenticatedData) ?? [])
        overwrite(&message, with: plaintext)
    }
}

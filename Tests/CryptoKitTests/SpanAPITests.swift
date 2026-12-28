import Foundation
import Testing
import CryptoKit

// The span-based API and the one-time KEM keys that AndroidKit's CryptoKit module adds to swift-crypto.

/// Runs `body` with an output span of `capacity` bytes and returns what it wrote.
private func written(capacity: Int, _ body: (inout OutputRawSpan) throws -> Void) rethrows -> [UInt8] {
    let buffer = UnsafeMutableRawBufferPointer.allocate(byteCount: capacity, alignment: 1)
    defer { buffer.deallocate() }
    var output = OutputRawSpan(buffer: buffer, initializedCount: 0)
    try body(&output)
    let count = output.finalize(for: buffer)
    return [UInt8](UnsafeRawBufferPointer(rebasing: buffer[..<count]))
}

private let message = Array("The quick brown fox jumps over the lazy dog".utf8)

@Suite struct SpanHashingTests {
    @Test func hashOfBytesMatchesHashOfData() {
        #expect(SHA256.hash(bytes: message.span.bytes) == SHA256.hash(data: message))
        #expect(SHA512.hash(bytes: message.span.bytes) == SHA512.hash(data: message))
        var hasher = SHA384()
        let head = Array(message[..<10]), tail = Array(message[10...])
        hasher.update(bytes: head.span.bytes)
        hasher.update(bytes: tail.span.bytes)
        #expect(hasher.finalize() == SHA384.hash(data: message))
    }

    @Test func hmacOverSpans() {
        let key = SymmetricKey(data: Array("key".utf8))
        var mac = HMAC<SHA256>(key: key)
        mac.update(bytes: message.span.bytes)
        let code = mac.finalize()
        #expect(code == HMAC<SHA256>.authenticationCode(for: message, using: key))
        #expect(HMAC<SHA256>.authenticationCode(for: message.span.bytes, using: key) == code)
        // RFC 2104 example key "key" over the pangram.
        #expect(code.map { String(format: "%02x", $0) }.joined() == "f7bc83f430538424b13298e6aa6fb143ef4d59a14946175997479dbc2d1a3cd8")
    }

    @Test func hkdfIntoOutputSpan() {
        let ikm = SymmetricKey(data: [UInt8](repeating: 0x0b, count: 22))
        let salt: [UInt8] = Array(0x00...0x0c)
        let info: [UInt8] = Array(0xf0...0xf9)
        let expected = HKDF<SHA256>.deriveKey(inputKeyMaterial: ikm, salt: salt, info: info, outputByteCount: 42)
        let derived = written(capacity: 42) {
            HKDF<SHA256>.deriveKey(inputKeyMaterial: ikm, salt: salt.span.bytes, info: info.span.bytes, output: &$0)
        }
        #expect(SymmetricKey(data: derived) == expected)
        // RFC 5869 test case 1.
        #expect(derived.prefix(4) == [0x3c, 0xb2, 0x5f, 0x25])

        let prk = HKDF<SHA256>.extract(inputKeyMaterial: ikm, salt: salt.span.bytes)
        #expect(prk == HKDF<SHA256>.extract(inputKeyMaterial: ikm, salt: salt))
        let expanded = Array(prk).withUnsafeBufferPointer { prkBytes in
            written(capacity: 42) { HKDF<SHA256>.expand(pseudoRandomKey: RawSpan(_unsafeElements: prkBytes), info: info.span.bytes, into: &$0) }
        }
        #expect(expanded == derived)
    }
}

@Suite struct SpanKeyTests {
    @Test func symmetricKeyFromAndToSpans() throws {
        let raw: [UInt8] = Array(0..<32)
        let key = SymmetricKey(copying: raw.span.bytes)
        #expect(key == SymmetricKey(data: raw))
        #expect(key.bytes.byteCount == 32)
        #expect(key.bytes.withUnsafeBytes { Array($0) } == raw)
    }

    @Test func copyingWithZeroingClearsTheSource() {
        var raw: [UInt8] = Array(1...16)
        var span = raw.mutableSpan
        var bytes = span.mutableBytes
        let key = SymmetricKey(copyingWithZeroing: &bytes)
        #expect(key == SymmetricKey(data: Array<UInt8>(1...16)))
        #expect(raw == [UInt8](repeating: 0, count: 16))
    }

    @Test func keyInitializedByCallback() throws {
        let key = SymmetricKey(size: .bits128) { output in
            for i in 0..<16 { output.append(UInt8(i * 3), as: UInt8.self) }
        }
        #expect(key.bitCount == 128)
        #expect(key.withUnsafeBytes { Array($0) } == (0..<16).map { UInt8($0 * 3) })
    }

    @Test func noncesFromSpans() throws {
        let raw: [UInt8] = Array(100..<112)
        let gcm = try AES.GCM.Nonce(copying: raw.span.bytes)
        #expect(gcm.count == 12)
        #expect(gcm.bytes.withUnsafeBytes { Array($0) } == raw)
        #expect(Array(gcm) == raw)
        let chacha = try ChaChaPoly.Nonce(copying: raw.span.bytes)
        #expect(chacha.count == 12)
        #expect(chacha.bytes.byteCount == 12)
        let short = Array(raw[..<8])
        #expect(throws: (any Error).self) { try AES.GCM.Nonce(copying: short.span.bytes) }
        #expect(AES.GCM.Nonce().count == 12)
    }
}

@Suite struct InPlaceSealingTests {
    @Test func aesGCMInPlaceRoundTripsAndMatchesSealedBox() throws {
        let key = SymmetricKey(size: .bits256)
        let nonce = AES.GCM.Nonce()
        let aad = Array("header".utf8)
        var buffer = message
        var tag: [UInt8] = []
        do {
            var span = buffer.mutableSpan
            var bytes = span.mutableBytes
            tag = try written(capacity: 16) {
                try AES.GCM.seal(inPlace: &bytes, using: key, nonce: nonce, authenticating: aad.span.bytes, tag: &$0)
            }
        }
        #expect(buffer != message && buffer.count == message.count && tag.count == 16)

        // The usual API opens what the in-place one sealed.
        let box = try AES.GCM.SealedBox(nonce: nonce, ciphertext: buffer, tag: tag)
        #expect(try AES.GCM.open(box, using: key, authenticating: aad) == Data(message))

        do {
            var span = buffer.mutableSpan
            var bytes = span.mutableBytes
            try AES.GCM.open(inPlace: &bytes, using: key, nonce: nonce, authenticating: aad.span.bytes, tag: tag.span.bytes)
        }
        #expect(buffer == message)
    }

    @Test func wrongTagLeavesTheMessage() throws {
        let key = SymmetricKey(size: .bits256)
        let nonce = ChaChaPoly.Nonce()
        var buffer = message
        let tag: [UInt8]
        do {
            var span = buffer.mutableSpan
            var bytes = span.mutableBytes
            tag = try written(capacity: 16) { try ChaChaPoly.seal(inPlace: &bytes, using: key, nonce: nonce, tag: &$0) }
        }
        let sealed = buffer
        var bad = tag
        bad[0] ^= 1
        // swift-crypto reports BoringSSL's error code here, not `.authenticationFailure`.
        #expect(throws: CryptoKitError.self) {
            var span = buffer.mutableSpan
            var bytes = span.mutableBytes
            try ChaChaPoly.open(inPlace: &bytes, using: key, nonce: nonce, tag: bad.span.bytes)
        }
        #expect(buffer == sealed)
        do {
            var span = buffer.mutableSpan
            var bytes = span.mutableBytes
            try ChaChaPoly.open(inPlace: &bytes, using: key, nonce: nonce, tag: tag.span.bytes)
        }
        #expect(buffer == message)
    }

    @Test func tooSmallTagOutputThrows() {
        var buffer = message
        #expect(throws: CryptoKitError.incorrectParameterSize) {
            var span = buffer.mutableSpan
            var bytes = span.mutableBytes
            _ = try written(capacity: 8) {
                try AES.GCM.seal(inPlace: &bytes, using: SymmetricKey(size: .bits128), nonce: AES.GCM.Nonce(), tag: &$0)
            }
        }
    }
}

@Suite struct OneTimeKeyTests {
    @Test func initializedOneTimeKeyRoundTripsASharedSecret() throws {
        let key = try MLKEM1024.OneTimePrivateKey()
        let result = try key.publicKey.encapsulate()
        let recovered = try key.decapsulate(result.encapsulated)
        #expect(recovered == result.sharedSecret)
    }

    @Test func mlkem768OneTimeKeyDecapsulatesOnce() throws {
        let key = try MLKEM768.OneTimePrivateKey()
        let result = try key.publicKey.encapsulate()
        let secret = try key.decapsulate(result.encapsulated)
        #expect(secret == result.sharedSecret)
    }

    @Test func mlkem1024AndXWingOneTimeKeys() throws {
        let mlkem = try MLKEM1024.OneTimePrivateKey.generate()
        let r1 = try mlkem.publicKey.encapsulate()
        #expect(try mlkem.decapsulate(r1.encapsulated) == r1.sharedSecret)

        let xwing = try XWingMLKEM768X25519.OneTimePrivateKey.generate()
        let r2 = try xwing.publicKey.encapsulate()
        #expect(try xwing.decapsulate(r2.encapsulated) == r2.sharedSecret)
    }

    @Test func genericOverTheProtocol() throws {
        func roundTrip<K: KEMOneTimePrivateKey & ~Copyable>(_: K.Type) throws -> Bool {
            let key = try K.generate()
            let result = try key.publicKey.encapsulate()
            return try key.decapsulate(result.encapsulated) == result.sharedSecret
        }
        #expect(try roundTrip(MLKEM768.OneTimePrivateKey.self))
        #expect(try roundTrip(XWingMLKEM768X25519.OneTimePrivateKey.self))
    }
}

@Suite struct InferredMemberTests {
    // iOS's interface spells these out; swift-crypto gets them from conformances. Both compile the same way.
    @Test func memberTypesAndConformances() {
        let _: AES.GCM.Nonce.Element.Type = UInt8.self
        let _: ChaChaPoly.Nonce.Iterator.Type = Array<UInt8>.Iterator.self
        let _: SHA256Digest.Element.Type = UInt8.self
        let _: Insecure.MD5Digest.Iterator.Type = Array<UInt8>.Iterator.self
        let _: HashedAuthenticationCode<SHA256>.Element.Type = UInt8.self
        let _: P256.KeyAgreement.PrivateKey.PublicKey.Type = P256.KeyAgreement.PublicKey.self
        let _: Curve25519.KeyAgreement.PrivateKey.PublicKey.Type = Curve25519.KeyAgreement.PublicKey.self
        let _: MLKEM768.PrivateKey.PublicKey.Type = MLKEM768.PublicKey.self
        let _: XWingMLKEM768X25519.PrivateKey.PublicKey.Type = XWingMLKEM768X25519.PublicKey.self
        #expect(HPKE.AEAD.allCases.count >= 3 && HPKE.KDF.allCases.count >= 3 && !HPKE.KEM.allCases.isEmpty)
        #expect(Set([CryptoKitError.incorrectKeySize, .incorrectKeySize, .authenticationFailure]).count == 2)
        #expect(KEM.Errors.invalidSeed == .invalidSeed && HPKE.Errors.expectedPSK.hashValue == HPKE.Errors.expectedPSK.hashValue)
        #expect(CryptoKitASN1Error.invalidPEMDocument != .invalidFieldIdentifier)
    }

    @Test func noSecureEnclave() {
        #expect(!SecureEnclave.isAvailable)
    }
}

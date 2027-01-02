// CommonCrypto's C API, called from Swift the way iOS code calls it: AES against NIST SP 800-38A's vectors, padding
// and its errors, digests and HMAC against their standards' examples.
import CommonCrypto
import Foundation
import Testing

private func bytes(_ hex: String) -> [UInt8] {
    var result: [UInt8] = []
    var index = hex.startIndex
    while index < hex.endIndex {
        let next = hex.index(index, offsetBy: 2)
        result.append(UInt8(hex[index..<next], radix: 16)!)
        index = next
    }
    return result
}

private func hex(_ bytes: [UInt8]) -> String { bytes.map { String(format: "%02x", $0) }.joined() }

/// CCCrypt over arrays: the status and the output, cut to the length written.
private func crypt(
    _ op: Int, options: Int, key: [UInt8], iv: [UInt8]?, _ input: [UInt8], outputRoom: Int? = nil
) -> (status: CCCryptorStatus, output: [UInt8], moved: Int) {
    var output = [UInt8](repeating: 0, count: outputRoom ?? input.count + kCCBlockSizeAES128)
    var moved = 0
    let room = output.count
    let status = output.withUnsafeMutableBytes { out in
        CCCrypt(
            CCOperation(op), CCAlgorithm(kCCAlgorithmAES), CCOptions(options),
            key, key.count, iv, input, input.count, out.baseAddress, room, &moved
        )
    }
    return (status, Array(output.prefix(status == kCCSuccess ? moved : 0)), moved)
}

// NIST SP 800-38A, appendix F: the four plaintext blocks every example uses, and the keys.
private let plaintext = bytes(
    "6bc1bee22e409f96e93d7e117393172a" + "ae2d8a571e03ac9c9eb76fac45af8e51"
    + "30c81c46a35ce411e5fbc1191a0a52ef" + "f69f2445df4f9b17ad2b417be66c3710"
)
private let key128 = bytes("2b7e151628aed2a6abf7158809cf4f3c")
private let key192 = bytes("8e73b0f7da0e6452c810f32b809079e562f8ead2522c6b7b")
private let key256 = bytes("603deb1015ca71be2b73aef0857d77811f352c073b6108d72d9810a30914dff4")
private let cbcIV = bytes("000102030405060708090a0b0c0d0e0f")

@Suite struct CommonCryptorTests {
    @Test(arguments: [
        // F.1.1 and F.1.5
        (key128, "3ad77bb40d7a3660a89ecaf32466ef97f5d3d58503b9699de785895a96fdbaaf43b1cd7f598ece23881b00e3ed0306887b0c785e27e8ad3f8223207104725dd4"),
        (key256, "f3eed1bdb5d2a03c064b5a7e3db181f8591ccb10d410ed26dc5ba74a31362870b6ed21b99ca6f4f9f153e7b1beafed1d23304b7a39f9f3ff067d8d8f9e24ecc7"),
    ])
    func ecbMatchesNIST(key: [UInt8], expected: String) {
        let encrypted = crypt(kCCEncrypt, options: kCCOptionECBMode, key: key, iv: nil, plaintext)
        #expect(encrypted.status == kCCSuccess)
        #expect(hex(encrypted.output) == expected)
        let decrypted = crypt(kCCDecrypt, options: kCCOptionECBMode, key: key, iv: nil, encrypted.output)
        #expect(decrypted.output == plaintext)
    }

    @Test(arguments: [
        // F.2.1, F.2.3 and F.2.5
        (key128, "7649abac8119b246cee98e9b12e9197d5086cb9b507219ee95db113a917678b273bed6b8e3c1743b7116e69e222295163ff1caa1681fac09120eca307586e1a7"),
        (key192, "4f021db243bc633d7178183a9fa071e8b4d9ada9ad7dedf4e5e738763f69145a571b242012fb7ae07fa9baac3df102e008b0e27988598881d920a9e64f5615cd"),
        (key256, "f58c4c04d6e5f1ba779eabfb5f7bfbd69cfc4e967edb808d679f777bc6702c7d39f23369a9d9bacfa530e26304231461b2eb05e2c39be9fcda6c19078c6a9d1b"),
    ])
    func cbcMatchesNIST(key: [UInt8], expected: String) {
        let encrypted = crypt(kCCEncrypt, options: 0, key: key, iv: cbcIV, plaintext)
        #expect(encrypted.status == kCCSuccess)
        #expect(hex(encrypted.output) == expected)
        let decrypted = crypt(kCCDecrypt, options: 0, key: key, iv: cbcIV, encrypted.output)
        #expect(decrypted.output == plaintext)
    }

    /// AES-256 in CBC mode with a zero IV (a null `iv`) and PKCS #7 padding: a whole block of input gets a whole
    /// block of padding, which is the encryption of 16 bytes of 0x10 chained after the first block.
    @Test func cbcWithZeroIVAndPadding() {
        let block = Array(plaintext.prefix(16))
        let padded = crypt(kCCEncrypt, options: kCCOptionPKCS7Padding, key: key256, iv: nil, block)
        #expect(padded.status == kCCSuccess)
        #expect(padded.output.count == 32)

        let zeroIV = [UInt8](repeating: 0, count: 16)
        let unpadded = crypt(kCCEncrypt, options: 0, key: key256, iv: zeroIV, block + [UInt8](repeating: 16, count: 16))
        #expect(padded.output == unpadded.output)
        // The first block is plain ECB of the plaintext, as the IV is zero.
        #expect(hex(Array(padded.output.prefix(16))) == "f3eed1bdb5d2a03c064b5a7e3db181f8")

        let decrypted = crypt(kCCDecrypt, options: kCCOptionPKCS7Padding, key: key256, iv: nil, padded.output)
        #expect(decrypted.status == kCCSuccess)
        #expect(decrypted.output == block)
    }

    @Test(arguments: [0, 1, 15, 17, 100])
    func paddedRoundTrip(length: Int) {
        let message = (0..<length).map { UInt8(truncatingIfNeeded: $0 * 7) }
        let encrypted = crypt(kCCEncrypt, options: kCCOptionPKCS7Padding, key: key128, iv: cbcIV, message)
        #expect(encrypted.status == kCCSuccess)
        #expect(encrypted.output.count == (length / 16 + 1) * 16)
        let decrypted = crypt(kCCDecrypt, options: kCCOptionPKCS7Padding, key: key128, iv: cbcIV, encrypted.output)
        #expect(decrypted.output == message)
    }

    /// The call shape iOS code uses: raw pointers, a key buffer, `Int` constants converted to CommonCrypto's types.
    @Test func pointerCallShape() {
        let message = Data("attack at dawn".utf8)
        let key = Data(repeating: 0x41, count: kCCKeySizeAES256)
        let bufferSize = message.count + kCCBlockSizeAES128
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: bufferSize)
        defer { buffer.deallocate() }
        var moved: size_t = 0
        let status = key.withUnsafeBytes { keyBytes in
            message.withUnsafeBytes { messageBytes in
                withUnsafeMutablePointer(to: &moved) {
                    CCCrypt(
                        CCOperation(kCCEncrypt), CCAlgorithm(kCCAlgorithmAES128), CCOptions(kCCOptionPKCS7Padding),
                        keyBytes.baseAddress, kCCKeySizeAES256, nil, messageBytes.baseAddress, message.count,
                        buffer, bufferSize, UnsafeMutablePointer($0)
                    )
                }
            }
        }
        #expect(status == kCCSuccess)
        #expect(moved == 16)
    }

    @Test func keyBufferClearedWithBzero() {
        // The usual call shape: a fixed-size key buffer zeroed with bzero, then filled from a string.
        var keyBuffer = [CChar](repeating: 1, count: kCCKeySizeAES256 + 1)
        bzero(&keyBuffer, keyBuffer.count)
        #expect(keyBuffer.allSatisfy { $0 == 0 })
        var copied = [UInt8](repeating: 0, count: 4)
        bcopy([1, 2, 3, 4] as [UInt8], &copied, 4)
        #expect(copied == [1, 2, 3, 4])
    }

    @Test func inPlace() {
        var data = plaintext
        var moved = 0
        let count = data.count
        let status = data.withUnsafeMutableBytes { buffer in
            CCCrypt(
                CCOperation(kCCEncrypt), CCAlgorithm(kCCAlgorithmAES), CCOptions(kCCOptionECBMode), key128, key128.count,
                nil, buffer.baseAddress, count, buffer.baseAddress, count, &moved
            )
        }
        #expect(status == kCCSuccess)
        #expect(hex(Array(data.prefix(16))) == "3ad77bb40d7a3660a89ecaf32466ef97")
    }

    @Test func errors() {
        // A buffer too small says how much is needed.
        let small = crypt(kCCEncrypt, options: kCCOptionPKCS7Padding, key: key128, iv: nil, plaintext, outputRoom: 16)
        #expect(small.status == CCCryptorStatus(kCCBufferTooSmall))
        #expect(small.moved == 80)
        // Without padding the input must be whole blocks.
        #expect(crypt(kCCEncrypt, options: 0, key: key128, iv: nil, [1, 2, 3]).status == CCCryptorStatus(kCCAlignmentError))
        #expect(crypt(kCCDecrypt, options: kCCOptionPKCS7Padding, key: key128, iv: nil, [1, 2, 3]).status == CCCryptorStatus(kCCAlignmentError))
        // Bad key sizes, algorithms and padding.
        #expect(crypt(kCCEncrypt, options: 0, key: [1, 2, 3], iv: nil, plaintext).status == CCCryptorStatus(kCCKeySizeError))
        var moved = 0
        var out = [UInt8](repeating: 0, count: 64)
        let des = CCCrypt(CCOperation(kCCEncrypt), CCAlgorithm(kCCAlgorithmDES), 0, key128, 8, nil, plaintext, 16, &out, 64, &moved)
        #expect(des == CCCryptorStatus(kCCUnimplemented))
        let garbage = crypt(kCCDecrypt, options: kCCOptionPKCS7Padding, key: key128, iv: nil, plaintext)
        #expect(garbage.status == CCCryptorStatus(kCCDecodeError))
        // Decrypting nothing finds no padding; without padding there's simply nothing to do.
        let empty = crypt(kCCDecrypt, options: kCCOptionPKCS7Padding, key: key128, iv: nil, [])
        #expect(empty.status == CCCryptorStatus(kCCDecodeError))
        #expect(empty.moved == 0)
        for op in [kCCEncrypt, kCCDecrypt] {
            let nothing = crypt(op, options: 0, key: key128, iv: nil, [])
            #expect(nothing.status == CCCryptorStatus(kCCSuccess))
            #expect(nothing.moved == 0)
        }
    }
}

@Suite struct CommonDigestTests {
    private func run(_ length: Int32, _ body: (UnsafePointer<CChar>, CC_LONG, UnsafeMutablePointer<UInt8>) -> Void) -> String {
        var digest = [UInt8](repeating: 0, count: Int(length))
        "abc".withCString { body($0, 3, &digest) }
        return hex(digest)
    }

    @Test func digestsOfABC() {
        #expect(run(CC_MD5_DIGEST_LENGTH) { _ = CC_MD5($0, $1, $2) } == "900150983cd24fb0d6963f7d28e17f72")
        #expect(run(CC_SHA1_DIGEST_LENGTH) { _ = CC_SHA1($0, $1, $2) } == "a9993e364706816aba3e25717850c26c9cd0d89d")
        #expect(run(CC_SHA256_DIGEST_LENGTH) { _ = CC_SHA256($0, $1, $2) }
            == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        #expect(run(CC_SHA512_DIGEST_LENGTH) { _ = CC_SHA512($0, $1, $2) }.hasPrefix("ddaf35a193617aba"))
        #expect(run(CC_SHA384_DIGEST_LENGTH) { _ = CC_SHA384($0, $1, $2) }.hasPrefix("cb00753f45a35e8b"))
    }

    @Test func digestOfData() {
        let data = Data("abc".utf8)
        var digest = [UInt8](repeating: 0, count: Int(CC_SHA256_DIGEST_LENGTH))
        data.withUnsafeBytes { _ = CC_SHA256($0.baseAddress, CC_LONG(data.count), &digest) }
        #expect(hex(digest).hasPrefix("ba7816bf"))
    }

    /// RFC 4231, test case 2.
    @Test func hmacSHA256() {
        let key = Array("Jefe".utf8)
        let message = Array("what do ya want for nothing?".utf8)
        var mac = [UInt8](repeating: 0, count: Int(CC_SHA256_DIGEST_LENGTH))
        CCHmac(CCHmacAlgorithm(kCCHmacAlgSHA256), key, key.count, message, message.count, &mac)
        #expect(hex(mac) == "5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843")
    }

    @Test func randomBytes() {
        var first = [UInt8](repeating: 0, count: 32)
        var second = [UInt8](repeating: 0, count: 32)
        #expect(CCRandomGenerateBytes(&first, 32) == kCCSuccess)
        #expect(CCRandomGenerateBytes(&second, 32) == kCCSuccess)
        #expect(first != second)
    }
}

// lint-allow: description: digests and authentication codes describe themselves in CryptoKit's format.
import Dispatch
import Foundation
import Testing
import CryptoKit

// Tests for the CryptoKit hashing subset against published test vectors: the FIPS 180 examples, the RFC 1321
// MD5 suite, and the HMAC vectors of RFC 4231 (SHA-2) and RFC 2202 (SHA-1, MD5).

private func hex<S: Sequence>(_ bytes: S) -> String where S.Element == UInt8 {
    bytes.map { String(format: "%02x", $0) }.joined()
}

private enum Messages {
    static let abc = Array("abc".utf8)
    static let bits448 = Array("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq".utf8)
    static let bits896 = Array(
        ("abcdefghbcdefghicdefghijdefghijkefghijklfghijklmghijklmnhijklmno"
            + "ijklmnopjklmnopqklmnopqrlmnopqrsmnopqrstnopqrstu").utf8)
    static let millionA = [UInt8](repeating: UInt8(ascii: "a"), count: 1_000_000)
}

/// The digest of `message` fed in pieces cut at `splits` (sorted offsets).
private func chunkedDigest<H: HashFunction>(_: H.Type, _ message: [UInt8], splits: [Int]) -> H.Digest {
    var hasher = H()
    var start = 0
    for end in splits + [message.count] {
        hasher.update(data: message[start..<end])
        start = end
    }
    return hasher.finalize()
}

@Suite struct SHA2Tests {
    @Test func sha256Vectors() {
        #expect(hex(SHA256.hash(data: [UInt8]())) == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
        #expect(hex(SHA256.hash(data: Messages.abc)) == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        #expect(hex(SHA256.hash(data: Messages.bits448)) == "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1")
        #expect(hex(SHA256.hash(data: Messages.bits896)) == "cf5b16a778af8380036ce59e7b0492370b249b11e8f07a51afac45037afee9d1")
        #expect(hex(SHA256.hash(data: Messages.millionA)) == "cdc76e5c9914fb9281a1c7e284d73e67f1809a48a497200e046d39ccc7112cd0")
    }

    @Test func sha384Vectors() {
        #expect(hex(SHA384.hash(data: [UInt8]())) == "38b060a751ac96384cd9327eb1b1e36a21fdb71114be07434c0cc7bf63f6e1da274edebfe76f65fbd51ad2f14898b95b")
        #expect(hex(SHA384.hash(data: Messages.abc)) == "cb00753f45a35e8bb5a03d699ac65007272c32ab0eded1631a8b605a43ff5bed8086072ba1e7cc2358baeca134c825a7")
        #expect(hex(SHA384.hash(data: Messages.bits448)) == "3391fdddfc8dc7393707a65b1b4709397cf8b1d162af05abfe8f450de5f36bc6b0455a8520bc4e6f5fe95b1fe3c8452b")
        #expect(hex(SHA384.hash(data: Messages.bits896)) == "09330c33f71147e83d192fc782cd1b4753111b173b3b05d22fa08086e3b0f712fcc7c71a557e2db966c3e9fa91746039")
        #expect(hex(SHA384.hash(data: Messages.millionA)) == "9d0e1809716474cb086e834e310a4a1ced149e9c00f248527972cec5704c2a5b07b8b3dc38ecc4ebae97ddd87f3d8985")
    }

    @Test func sha512Vectors() {
        #expect(hex(SHA512.hash(data: [UInt8]())) == "cf83e1357eefb8bdf1542850d66d8007d620e4050b5715dc83f4a921d36ce9ce47d0d13c5d85f2b0ff8318d2877eec2f63b931bd47417a81a538327af927da3e")
        #expect(hex(SHA512.hash(data: Messages.abc)) == "ddaf35a193617abacc417349ae20413112e6fa4e89a97ea20a9eeee64b55d39a2192992a274fc1a836ba3c23a3feebbd454d4423643ce80e2a9ac94fa54ca49f")
        #expect(hex(SHA512.hash(data: Messages.bits448)) == "204a8fc6dda82f0a0ced7beb8e08a41657c16ef468b228a8279be331a703c33596fd15c13b1b07f9aa1d3bea57789ca031ad85c7a71dd70354ec631238ca3445")
        #expect(hex(SHA512.hash(data: Messages.bits896)) == "8e959b75dae313da8cf4f72814fc143f8f7779c6eb9f7fa17299aeadb6889018501d289e4900f7e4331b99dec4b5433ac7d329eeb6dd26545e96e55b874be909")
        #expect(hex(SHA512.hash(data: Messages.millionA)) == "e718483d0ce769644e2e42c7bc15b4638e1f98b13b2044285632a803afa973ebde0ff244877ea60a4cb0432ce577c31beb009c5c2c49aa2e4eadb217ad8cc09b")
    }

    @Test func sizes() {
        #expect(SHA256.byteCount == 32 && SHA256.blockByteCount == 64)
        #expect(SHA384.byteCount == 48 && SHA384.blockByteCount == 128)
        #expect(SHA512.byteCount == 64 && SHA512.blockByteCount == 128)
        #expect(Insecure.SHA1.byteCount == 20 && Insecure.SHA1.blockByteCount == 64)
        #expect(Insecure.MD5.byteCount == 16 && Insecure.MD5.blockByteCount == 64)
        #expect(Array(SHA256.hash(data: Messages.abc)).count == SHA256.Digest.byteCount)
        #expect(Array(SHA512.hash(data: Messages.abc)).count == 64)
    }
}

@Suite struct InsecureHashTests {
    @Test func sha1Vectors() {
        #expect(hex(Insecure.SHA1.hash(data: [UInt8]())) == "da39a3ee5e6b4b0d3255bfef95601890afd80709")
        #expect(hex(Insecure.SHA1.hash(data: Messages.abc)) == "a9993e364706816aba3e25717850c26c9cd0d89d")
        #expect(hex(Insecure.SHA1.hash(data: Messages.bits448)) == "84983e441c3bd26ebaae4aa1f95129e5e54670f1")
        #expect(hex(Insecure.SHA1.hash(data: Messages.bits896)) == "a49b2446a02c645bf419f995b67091253a04a259")
        #expect(hex(Insecure.SHA1.hash(data: Messages.millionA)) == "34aa973cd4c4daa4f61eeb2bdbad27316534016f")
    }

    @Test func md5Suite() {
        let suite: [(String, String)] = [
            ("", "d41d8cd98f00b204e9800998ecf8427e"),
            ("a", "0cc175b9c0f1b6a831c399e269772661"),
            ("abc", "900150983cd24fb0d6963f7d28e17f72"),
            ("message digest", "f96b697d7cb7938d525a2f31aaf161d0"),
            ("abcdefghijklmnopqrstuvwxyz", "c3fcd3d76192e4007dfb496cca67e13b"),
            ("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789", "d174ab98d277d9f5a5611c2c9f419d9f"),
            (String(repeating: "1234567890", count: 8), "57edf4a22be3c955ac49da2e2107b67a"),
        ]
        for (message, expected) in suite {
            #expect(hex(Insecure.MD5.hash(data: Data(message.utf8))) == expected, "MD5(\"\(message)\")")
        }
        #expect(hex(Insecure.MD5.hash(data: Messages.millionA)) == "7707d6ae4e027c70eea2a935c2296f21")
    }
}

@Suite struct IncrementalHashingTests {
    /// 300 bytes cover several 64- and 128-byte blocks and every padding case near a block's end.
    static let message: [UInt8] = (0..<300).map { UInt8(truncatingIfNeeded: $0 &* 31 &+ 7) }

    private func checkAllSplits<H: HashFunction>(_ type: H.Type) {
        let message = Self.message
        let whole = H.hash(data: message)
        for split in 0...message.count {
            #expect(chunkedDigest(type, message, splits: [split]) == whole, "\(H.self) split at \(split)")
        }
        for a in stride(from: 0, through: message.count, by: 7) {
            for b in stride(from: a, through: message.count, by: 13) {
                #expect(chunkedDigest(type, message, splits: [a, b]) == whole, "\(H.self) splits at \(a), \(b)")
            }
        }
        // One byte at a time.
        #expect(chunkedDigest(type, message, splits: Array(1..<message.count)) == whole)
    }

    @Test func chunkedMatchesOneShot() {
        checkAllSplits(SHA256.self)
        checkAllSplits(SHA384.self)
        checkAllSplits(SHA512.self)
        checkAllSplits(Insecure.SHA1.self)
        checkAllSplits(Insecure.MD5.self)
    }

    @Test func everyLengthAroundBlockBoundaries() {
        // Message lengths 0...260 one-shot versus split in half, catching padding mistakes at each length.
        for length in 0...260 {
            let message = Array(Self.message.prefix(length))
            #expect(chunkedDigest(SHA256.self, message, splits: [length / 2]) == SHA256.hash(data: message))
            #expect(chunkedDigest(SHA512.self, message, splits: [length / 3]) == SHA512.hash(data: message))
        }
    }

    @Test func bufferPointerAndDataAgree() {
        let message = Self.message
        var whole = SHA256()
        message.withUnsafeBytes { whole.update(bufferPointer: $0) }
        let viaPointer = whole.finalize()
        #expect(viaPointer == SHA256.hash(data: Data(message)))
        var hasher = SHA256()
        message.withUnsafeBytes { hasher.update(bufferPointer: UnsafeRawBufferPointer(rebasing: $0[..<100])) }
        hasher.update(data: Data(message[100...]))
        #expect(hasher.finalize() == viaPointer)
    }

    @Test func discontiguousData() {
        // DispatchData can have several regions; hashing it must cover each in order.
        let first = Array(Self.message[..<70]), second = Array(Self.message[70...])
        var data = DispatchData.empty
        first.withUnsafeBytes { data.append($0) }
        second.withUnsafeBytes { data.append($0) }
        #expect(SHA256.hash(data: data) == SHA256.hash(data: Self.message))
    }

    @Test func copiesForkAndFinalizeDoesNotConsume() {
        var hasher = SHA256()
        hasher.update(data: Array("ab".utf8))
        var fork = hasher
        hasher.update(data: Array("c".utf8))
        fork.update(data: Array("x".utf8))
        #expect(hasher.finalize() == SHA256.hash(data: Messages.abc))
        #expect(fork.finalize() == SHA256.hash(data: Array("abx".utf8)))
        // Finalizing twice, or then feeding more, continues from the same state.
        #expect(hasher.finalize() == hasher.finalize())
        hasher.update(data: Array("d".utf8))
        #expect(hasher.finalize() == SHA256.hash(data: Array("abcd".utf8)))
    }
}

@Suite struct DigestTests {
    @Test func descriptionFormat() {
        #expect(SHA256.hash(data: Messages.abc).description
            == "SHA256 digest: ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        #expect(SHA384.hash(data: [UInt8]()).description.hasPrefix("SHA384 digest: 38b060a7"))
        #expect(SHA512.hash(data: [UInt8]()).description.hasPrefix("SHA512 digest: cf83e135"))
        #expect(Insecure.SHA1.hash(data: Messages.abc).description == "SHA1 digest: a9993e364706816aba3e25717850c26c9cd0d89d")
        #expect(Insecure.MD5.hash(data: Messages.abc).description == "MD5 digest: 900150983cd24fb0d6963f7d28e17f72")
        #expect("\(Insecure.MD5.hash(data: [UInt8]()))" == "MD5 digest: d41d8cd98f00b204e9800998ecf8427e")
    }

    @Test func dataRoundTripAndHex() {
        let digest = SHA256.hash(data: Data("abc".utf8))
        let data = Data(digest)
        #expect(data.count == 32)
        #expect(data.map { String(format: "%02x", $0) }.joined()
            == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        #expect(digest.withUnsafeBytes { Data($0) } == data)
        #expect(digest == data)
        #expect(!(digest == data.dropLast()))
        #expect(Array(digest) == Array(data))
    }

    @Test func equalityAndHashing() {
        let a = SHA256.hash(data: Messages.abc), b = SHA256.hash(data: Messages.abc)
        let c = SHA256.hash(data: Messages.bits448)
        #expect(a == b)
        #expect(a != c)
        #expect(Set([a, b, c]).count == 2)
        #expect(a.hashValue == b.hashValue)
    }
}

@Suite struct HMACTests {
    static let rfc4231: [(key: [UInt8], data: [UInt8], sha256: String, sha384: String, sha512: String)] = [
        // Case 1
        ([UInt8](repeating: 0x0b, count: 20), Array("Hi There".utf8),
         "b0344c61d8db38535ca8afceaf0bf12b881dc200c9833da726e9376c2e32cff7",
         "afd03944d84895626b0825f4ab46907f15f9dadbe4101ec682aa034c7cebc59cfaea9ea9076ede7f4af152e8b2fa9cb6",
         "87aa7cdea5ef619d4ff0b4241a1d6cb02379f4e2ce4ec2787ad0b30545e17cdedaa833b7d6b8a702038b274eaea3f4e4be9d914eeb61f1702e696c203a126854"),
        // Case 2
        (Array("Jefe".utf8), Array("what do ya want for nothing?".utf8),
         "5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843",
         "af45d2e376484031617f78d2b58a6b1b9c7ef464f5a01b47e42ec3736322445e8e2240ca5e69e2c78b3239ecfab21649",
         "164b7a7bfcf819e2e395fbe73b56e0a387bd64222e831fd610270cd7ea2505549758bf75c05a994a6d034f65f8f0e6fdcaeab1a34d4a6b4b636e070a38bce737"),
        // Case 3
        ([UInt8](repeating: 0xaa, count: 20), [UInt8](repeating: 0xdd, count: 50),
         "773ea91e36800e46854db8ebd09181a72959098b3ef8c122d9635514ced565fe",
         "88062608d3e6ad8a0aa2ace014c8a86f0aa635d947ac9febe83ef4e55966144b2a5ab39dc13814b94e3ab6e101a34f27",
         "fa73b0089d56a284efb0f0756c890be9b1b5dbdd8ee81a3655f83e33b2279d39bf3e848279a722c806b485a47e67c807b946a337bee8942674278859e13292fb"),
        // Case 4
        (Array(1...25), [UInt8](repeating: 0xcd, count: 50),
         "82558a389a443c0ea4cc819899f2083a85f0faa3e578f8077a2e3ff46729665b",
         "3e8a69b7783c25851933ab6290af6ca77a9981480850009cc5577c6e1f573b4e6801dd23c4a7d679ccf8a386c674cffb",
         "b0ba465637458c6990e5a8c5f61d4af7e576d97ff94b872de76f8050361ee3dba91ca5c11aa25eb4d679275cc5788063a5f19741120c4f2de2adebeb10a298dd"),
        // Case 5
        ([UInt8](repeating: 0x0c, count: 20), Array("Test With Truncation".utf8),
         "a3b6167473100ee06e0c796c2955552bfa6f7c0a6a8aef8b93f860aab0cd20c5",
         "3abf34c3503b2a23a46efc619baef897f4c8e42c934ce55ccbae9740fcbc1af4ca62269e2a37cd88ba926341efe4aeea",
         "415fad6271580a531d4179bc891d87a650188707922a4fbb36663a1eb16da008711c5b50ddd0fc235084eb9d3364a1454fb2ef67cd1d29fe6773068ea266e96b"),
        // Case 6
        ([UInt8](repeating: 0xaa, count: 131), Array("Test Using Larger Than Block-Size Key - Hash Key First".utf8),
         "60e431591ee0b67f0d8a26aacbf5b77f8e0bc6213728c5140546040f0ee37f54",
         "4ece084485813e9088d2c63a041bc5b44f9ef1012a2b588f3cd11f05033ac4c60c2ef6ab4030fe8296248df163f44952",
         "80b24263c7c1a3ebb71493c1dd7be8b49b46d1f41b4aeec1121b013783f8f3526b56d037e05f2598bd0fd2215d6a1e5295e64f73f63f0aec8b915a985d786598"),
        // Case 7
        ([UInt8](repeating: 0xaa, count: 131), Array("This is a test using a larger than block-size key and a larger than block-size data. The key needs to be hashed before being used by the HMAC algorithm.".utf8),
         "9b09ffa71b942fcb27635fbcd5b0e944bfdc63644f0713938a7f51535c3a35e2",
         "6617178e941f020d351e2f254e8fd32c602420feb0b8fb9adccebb82461e99c5a678cc31e799176d3860e6110c46523e",
         "e37b6a775dc87dbaa4dfa9f96e5e3ffddebd71f8867289865df5a32d20cdc944b6022cac3c4982b10d5eeb55c3e4de15134676fb6de0446065c97440fa8c6a58"),
    ]
    static let rfc2202SHA1: [(key: [UInt8], data: [UInt8], mac: String)] = [
        ([UInt8](repeating: 0x0b, count: 20), Array("Hi There".utf8), "b617318655057264e28bc0b6fb378c8ef146be00"),
        (Array("Jefe".utf8), Array("what do ya want for nothing?".utf8), "effcdf6ae5eb2fa2d27416d5f184df9c259a7c79"),
        ([UInt8](repeating: 0xaa, count: 20), [UInt8](repeating: 0xdd, count: 50), "125d7342b9ac11cd91a39af48aa17b4f63f175d3"),
        (Array(1...25), [UInt8](repeating: 0xcd, count: 50), "4c9007f4026250c6bc8414f9bf50c86c2d7235da"),
        ([UInt8](repeating: 0x0c, count: 20), Array("Test With Truncation".utf8), "4c1a03424b55e07fe7f27be1d58bb9324a9a5a04"),
        ([UInt8](repeating: 0xaa, count: 80), Array("Test Using Larger Than Block-Size Key - Hash Key First".utf8), "aa4ae5e15272d00e95705637ce8a3b55ed402112"),
        ([UInt8](repeating: 0xaa, count: 80), Array("Test Using Larger Than Block-Size Key and Larger Than One Block-Size Data".utf8), "e8e99d0f45237d786d6bbaa7965c7808bbff1a91"),
    ]
    static let rfc2202MD5: [(key: [UInt8], data: [UInt8], mac: String)] = [
        ([UInt8](repeating: 0x0b, count: 16), Array("Hi There".utf8), "9294727a3638bb1c13f48ef8158bfc9d"),
        (Array("Jefe".utf8), Array("what do ya want for nothing?".utf8), "750c783e6ab0b503eaa86e310a5db738"),
        ([UInt8](repeating: 0xaa, count: 16), [UInt8](repeating: 0xdd, count: 50), "56be34521d144c88dbb8c733f0e8b3f6"),
        (Array(1...25), [UInt8](repeating: 0xcd, count: 50), "697eaf0aca3a3aea3a75164746ffaa79"),
        ([UInt8](repeating: 0x0c, count: 16), Array("Test With Truncation".utf8), "56461ef2342edc00f9bab995690efd4c"),
        ([UInt8](repeating: 0xaa, count: 80), Array("Test Using Larger Than Block-Size Key - Hash Key First".utf8), "6b1ab7fe4bd7bf8f0b62e6ce61b9d0cd"),
        ([UInt8](repeating: 0xaa, count: 80), Array("Test Using Larger Than Block-Size Key and Larger Than One Block-Size Data".utf8), "6f630fad67cda0ee1fb1f562db3aa53e"),
    ]

    @Test func rfc4231SHA2() {
        for (index, vector) in Self.rfc4231.enumerated() {
            let key = SymmetricKey(data: vector.key)
            let case_ = "RFC 4231 case \(index + 1)"
            #expect(hex(HMAC<SHA256>.authenticationCode(for: vector.data, using: key)) == vector.sha256, "\(case_)")
            #expect(hex(HMAC<SHA384>.authenticationCode(for: vector.data, using: key)) == vector.sha384, "\(case_)")
            #expect(hex(HMAC<SHA512>.authenticationCode(for: vector.data, using: key)) == vector.sha512, "\(case_)")
        }
    }

    @Test func rfc2202SHA1AndMD5() {
        for vector in Self.rfc2202SHA1 {
            let key = SymmetricKey(data: vector.key)
            #expect(hex(HMAC<Insecure.SHA1>.authenticationCode(for: vector.data, using: key)) == vector.mac)
        }
        for vector in Self.rfc2202MD5 {
            let key = SymmetricKey(data: vector.key)
            #expect(hex(HMAC<Insecure.MD5>.authenticationCode(for: vector.data, using: key)) == vector.mac)
        }
    }

    @Test func incrementalAndCopies() {
        let vector = Self.rfc4231[6]
        let key = SymmetricKey(data: vector.key)
        let oneShot = HMAC<SHA256>.authenticationCode(for: vector.data, using: key)
        for split in stride(from: 0, through: vector.data.count, by: 5) {
            var hmac = HMAC<SHA256>(key: key)
            hmac.update(data: vector.data[..<split])
            var fork = hmac
            hmac.update(data: vector.data[split...])
            #expect(hmac.finalize() == oneShot)
            fork.update(data: Array("other".utf8))
            #expect(fork.finalize() != oneShot)
        }
        #expect(vector.data.withUnsafeBytes {
            HMAC<SHA256>.isValidAuthenticationCode(oneShot, authenticating: $0, using: key)
        })
    }

    @Test func validation() {
        let key = SymmetricKey(data: Array("Jefe".utf8))
        let message = Data("what do ya want for nothing?".utf8)
        let mac = HMAC<SHA256>.authenticationCode(for: message, using: key)
        #expect(HMAC<SHA256>.isValidAuthenticationCode(mac, authenticating: message, using: key))
        #expect(!HMAC<SHA256>.isValidAuthenticationCode(mac, authenticating: Data("tampered".utf8), using: key))
        #expect(!HMAC<SHA256>.isValidAuthenticationCode(mac, authenticating: message, using: SymmetricKey(size: .bits256)))
        #expect(HMAC<SHA256>.isValidAuthenticationCode(Data(mac), authenticating: message, using: key))
        #expect(!HMAC<SHA256>.isValidAuthenticationCode(Data(mac).dropLast(), authenticating: message, using: key))
        var flipped = Data(mac)
        flipped[31] ^= 1
        #expect(!HMAC<SHA256>.isValidAuthenticationCode(flipped, authenticating: message, using: key))
        #expect(message.withUnsafeBytes { HMAC<SHA256>.isValidAuthenticationCode(mac, authenticating: $0, using: key) })
    }

    @Test func codeProperties() {
        let key = SymmetricKey(data: Array("Jefe".utf8))
        let mac = HMAC<SHA256>.authenticationCode(for: Array("what do ya want for nothing?".utf8), using: key)
        #expect(mac.byteCount == 32)
        #expect(Data(mac).count == 32)
        #expect(mac.description == "HMAC with SHA256: 5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843")
        #expect(Set([mac, mac]).count == 1)
        #expect(HMAC<Insecure.MD5>.authenticationCode(for: [UInt8](), using: key).byteCount == 16)
    }
}

@Suite struct SymmetricKeyTests {
    @Test func sizes() {
        #expect(SymmetricKeySize.bits128.bitCount == 128)
        #expect(SymmetricKeySize.bits192.bitCount == 192)
        #expect(SymmetricKeySize.bits256.bitCount == 256)
        #expect(SymmetricKeySize(bitCount: 72).bitCount == 72)
        #expect(SymmetricKey(size: .bits128).bitCount == 128)
        #expect(SymmetricKey(size: .bits192).withUnsafeBytes { $0.count } == 24)
        #expect(SymmetricKey(size: SymmetricKeySize(bitCount: 40)).bitCount == 40)
    }

    @Test func randomKeysDiffer() {
        let keys = (0..<8).map { _ in SymmetricKey(size: .bits256) }
        for i in keys.indices {
            for j in keys.indices where j > i { #expect(keys[i] != keys[j]) }
        }
    }

    @Test func dataKeysKeepTheirBytes() {
        let bytes: [UInt8] = Array(1...20)
        let key = SymmetricKey(data: bytes)
        #expect(key.bitCount == 160)
        #expect(key.withUnsafeBytes { Array($0) } == bytes)
        #expect(key == SymmetricKey(data: Data(bytes)))
        #expect(key != SymmetricKey(data: Array(bytes.dropLast())))
    }
}

// Regression tests: the module's types are Sendable, and authentication codes compare against raw bytes,
// as on iOS.
@Suite struct ConcurrencyAndComparisonTests {
    private static func requireSendable<T: Sendable>(_: T.Type) {}

    @Test func typesAreSendable() {
        Self.requireSendable(SHA256.self)
        Self.requireSendable(SHA384.self)
        Self.requireSendable(SHA512.self)
        Self.requireSendable(Insecure.SHA1.self)
        Self.requireSendable(Insecure.MD5.self)
        Self.requireSendable(SHA256Digest.self)
        Self.requireSendable(SHA384Digest.self)
        Self.requireSendable(SHA512Digest.self)
        Self.requireSendable(Insecure.SHA1Digest.self)
        Self.requireSendable(Insecure.MD5Digest.self)
        Self.requireSendable(HMAC<SHA256>.self)
        Self.requireSendable(HashedAuthenticationCode<SHA256>.self)
    }

    private static func genericDigestIsSendable<H: HashFunction>(_: H.Type) {
        requireSendable(H.self)
        requireSendable(H.Digest.self)
    }

    @Test func genericHashTypesAreSendable() {
        Self.genericDigestIsSendable(SHA512.self)
    }

    @Test func digestAndCodeCrossTasks() async {
        let digest = SHA256.hash(data: Messages.abc)
        let mac = HMAC<SHA256>.authenticationCode(for: Messages.abc, using: SymmetricKey(data: [1, 2, 3]))
        let (sentDigest, sentMac) = await Task.detached { (digest, mac) }.value
        #expect(sentDigest == digest)
        #expect(sentMac == mac)
    }

    @Test func codeEqualsBytes() {
        let key = SymmetricKey(data: Array("key".utf8))
        let mac = HMAC<SHA256>.authenticationCode(for: Messages.abc, using: key)
        #expect(mac == Data(mac))
        #expect(mac == Array(mac))
        var altered = Array(mac)
        altered[altered.count - 1] ^= 1
        #expect(!(mac == altered))
        #expect(!(mac == Array(mac).dropLast()))
    }

    private struct FixedCode: MessageAuthenticationCode {
        var bytes: [UInt8]
        var byteCount: Int { bytes.count }
        func withUnsafeBytes<R>(_ body: (UnsafeRawBufferPointer) throws -> R) rethrows -> R {
            try bytes.withUnsafeBytes(body)
        }
        func hash(into hasher: inout Hasher) { hasher.combine(bytes) }
    }

    @Test func customCodeGetsDefaults() {
        let code = FixedCode(bytes: [0xde, 0xad, 0xbe, 0xef])
        #expect(code == FixedCode(bytes: [0xde, 0xad, 0xbe, 0xef]))
        #expect(code != FixedCode(bytes: [0xde, 0xad, 0xbe, 0xee]))
        #expect(code == Data([0xde, 0xad, 0xbe, 0xef]))
        #expect(Array(code) == [0xde, 0xad, 0xbe, 0xef])
        #expect(code.description.hasSuffix("deadbeef"))
    }
}

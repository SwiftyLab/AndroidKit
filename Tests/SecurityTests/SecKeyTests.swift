// lint-allow: platform: Android Keystore keys need Java, which the adb shell test process lacks; it checks the error instead.
import Crypto
import Foundation
import Security
import Testing

/// Keys made, used and exported through the SecKey calls, without the keychain.
@Suite struct SecKeyTests {
    private func makeKey(_ type: NSString, bits: Int) throws -> SecKey {
        let parameters: [String: Any] = [kSecAttrKeyType as String: type, kSecAttrKeySizeInBits as String: bits]
        var error: Unmanaged<CFError>?
        let key = SecKeyCreateRandomKey(parameters as CFDictionary, &error)
        #expect(error == nil)
        return try #require(key)
    }

    private func sign(_ key: SecKey, _ algorithm: SecKeyAlgorithm, _ data: Data) throws -> Data {
        var error: Unmanaged<CFError>?
        let signature = SecKeyCreateSignature(key, algorithm, data as CFData, &error)
        #expect(error == nil, "\(algorithm.rawValue)")
        return try #require(signature) as Data
    }

    private func verify(_ key: SecKey, _ algorithm: SecKeyAlgorithm, _ data: Data, _ signature: Data) -> Bool {
        var error: Unmanaged<CFError>?
        return SecKeyVerifySignature(key, algorithm, data as CFData, signature as CFData, &error)
    }

    @Test func ecKeysOnEveryCurve() throws {
        for (bits, length) in [(256, 65), (384, 97), (521, 133)] {
            let key = try makeKey(kSecAttrKeyTypeECSECPrimeRandom, bits: bits)
            let publicKey = try #require(SecKeyCopyPublicKey(key))
            var error: Unmanaged<CFError>?
            let external = try #require(SecKeyCopyExternalRepresentation(publicKey, &error)) as Data
            #expect(external.count == length)
            #expect(external.first == 4)
            let privateExternal = try #require(SecKeyCopyExternalRepresentation(key, &error)) as Data
            #expect(privateExternal.count == length + (bits + 7) / 8)
            let attributes = try #require(SecKeyCopyAttributes(key))
            #expect(attributes[kSecAttrKeySizeInBits] as? NSNumber == NSNumber(value: bits))
            #expect(attributes[kSecAttrKeyClass] as? String == kSecAttrKeyClassPrivate as String)
            #expect(attributes[kSecAttrKeyType] as? String == kSecAttrKeyTypeECSECPrimeRandom as String)
            #expect(SecKeyGetBlockSize(key) == (bits + 7) / 8)
        }
    }

    @Test func ecdsaSignaturesInBothFormats() throws {
        let key = try makeKey(kSecAttrKeyTypeECSECPrimeRandom, bits: 256)
        let publicKey = try #require(SecKeyCopyPublicKey(key))
        let message = Data("a message to sign".utf8)
        let der = try sign(key, .ecdsaSignatureMessageX962SHA256, message)
        #expect(verify(publicKey, .ecdsaSignatureMessageX962SHA256, message, der))
        #expect(verify(key, .ecdsaSignatureMessageX962SHA256, message, der))
        #expect(!verify(publicKey, .ecdsaSignatureMessageX962SHA256, Data("another".utf8), der))
        // swift-crypto reads the same signature, so it's a standard one.
        let external = try #require(SecKeyCopyExternalRepresentation(publicKey, nil)) as Data
        let cryptoKey = try P256.Signing.PublicKey(x963Representation: external)
        #expect(cryptoKey.isValidSignature(try P256.Signing.ECDSASignature(derRepresentation: der), for: message))

        let raw = try sign(key, .ecdsaSignatureMessageRFC4754SHA256, message)
        #expect(raw.count == 64)
        #expect(verify(publicKey, .ecdsaSignatureMessageRFC4754SHA256, message, raw))

        // Digest algorithms take the digest itself.
        let digest = Data(SHA256.hash(data: message))
        let overDigest = try sign(key, .ecdsaSignatureDigestX962SHA256, digest)
        #expect(verify(publicKey, .ecdsaSignatureMessageX962SHA256, message, overDigest))
        let anyDigest = try sign(key, .ecdsaSignatureDigestX962, digest)
        #expect(verify(publicKey, .ecdsaSignatureDigestX962SHA256, digest, anyDigest))
        for algorithm: SecKeyAlgorithm in [.ecdsaSignatureMessageX962SHA1, .ecdsaSignatureMessageX962SHA384, .ecdsaSignatureMessageX962SHA512] {
            #expect(verify(publicKey, algorithm, message, try sign(key, algorithm, message)), "\(algorithm.rawValue)")
        }
    }

    @Test func rsaSignaturesAndEncryption() throws {
        let key = try makeKey(kSecAttrKeyTypeRSA, bits: 2048)
        let publicKey = try #require(SecKeyCopyPublicKey(key))
        #expect(SecKeyGetBlockSize(key) == 256)
        let message = Data("signed with RSA".utf8)
        for algorithm: SecKeyAlgorithm in [
            .rsaSignatureMessagePKCS1v15SHA256, .rsaSignatureMessagePKCS1v15SHA1, .rsaSignatureMessagePKCS1v15SHA512,
            .rsaSignatureMessagePSSSHA256, .rsaSignatureMessagePSSSHA384,
        ] {
            let signature = try sign(key, algorithm, message)
            #expect(signature.count == 256)
            #expect(verify(publicKey, algorithm, message, signature), "\(algorithm.rawValue)")
            #expect(!verify(publicKey, algorithm, message + Data([0]), signature))
        }
        let digestSignature = try sign(key, .rsaSignatureDigestPKCS1v15SHA256, Data(SHA256.hash(data: message)))
        #expect(verify(publicKey, .rsaSignatureMessagePKCS1v15SHA256, message, digestSignature))

        for algorithm: SecKeyAlgorithm in [.rsaEncryptionOAEPSHA256, .rsaEncryptionOAEPSHA1, .rsaEncryptionPKCS1] {
            var error: Unmanaged<CFError>?
            let ciphertext = try #require(SecKeyCreateEncryptedData(publicKey, algorithm, Data("secret".utf8) as CFData, &error))
            #expect((ciphertext as Data).count == 256)
            let plaintext = SecKeyCreateDecryptedData(key, algorithm, ciphertext, &error)
            #expect(plaintext.map { String(decoding: $0 as Data, as: UTF8.self) } == "secret", "\(algorithm.rawValue)")
        }
        // The external form is PKCS #1, which swift-crypto reads back.
        let external = try #require(SecKeyCopyExternalRepresentation(publicKey, nil)) as Data
        let restored = try #require(SecKeyCreateWithData(external as CFData, [
            kSecAttrKeyType as String: kSecAttrKeyTypeRSA, kSecAttrKeyClass as String: kSecAttrKeyClassPublic,
        ] as CFDictionary, nil))
        #expect(restored == publicKey)
        #expect(verify(restored, .rsaSignatureMessagePKCS1v15SHA256, message, try sign(key, .rsaSignatureMessagePKCS1v15SHA256, message)))
    }

    @Test func eciesRoundTrips() throws {
        let key = try makeKey(kSecAttrKeyTypeECSECPrimeRandom, bits: 256)
        let publicKey = try #require(SecKeyCopyPublicKey(key))
        let plaintext = Data("for the private key's eyes".utf8)
        for algorithm: SecKeyAlgorithm in [
            .eciesEncryptionStandardX963SHA256AESGCM, .eciesEncryptionCofactorX963SHA256AESGCM,
            .eciesEncryptionStandardVariableIVX963SHA256AESGCM, .eciesEncryptionCofactorVariableIVX963SHA384AESGCM,
            .eciesEncryptionStandardX963SHA1AESGCM,
        ] {
            var error: Unmanaged<CFError>?
            let ciphertext = try #require(SecKeyCreateEncryptedData(publicKey, algorithm, plaintext as CFData, &error)) as Data
            // The ephemeral public key, the ciphertext, then the 16-byte tag.
            #expect(ciphertext.count == 65 + plaintext.count + 16)
            #expect(ciphertext.first == 4)
            let opened = SecKeyCreateDecryptedData(key, algorithm, ciphertext as CFData, &error)
            #expect(opened as Data? == plaintext, "\(algorithm.rawValue)")
            var tampered = ciphertext
            tampered[tampered.count - 1] ^= 1
            #expect(SecKeyCreateDecryptedData(key, algorithm, tampered as CFData, &error) == nil)
            #expect(error != nil)
        }
    }

    @Test func keyExchange() throws {
        let alice = try makeKey(kSecAttrKeyTypeECSECPrimeRandom, bits: 384)
        let bob = try makeKey(kSecAttrKeyTypeECSECPrimeRandom, bits: 384)
        let alicePublic = try #require(SecKeyCopyPublicKey(alice))
        let bobPublic = try #require(SecKeyCopyPublicKey(bob))
        let one = SecKeyCopyKeyExchangeResult(alice, .ecdhKeyExchangeStandard, bobPublic, [:] as CFDictionary, nil) as Data?
        let two = SecKeyCopyKeyExchangeResult(bob, .ecdhKeyExchangeStandard, alicePublic, [:] as CFDictionary, nil) as Data?
        #expect(one != nil && one == two)
        #expect(one?.count == 48)

        let parameters: [String: Any] = [
            SecKeyKeyExchangeParameter.requestedSize.rawValue: 40,
            SecKeyKeyExchangeParameter.sharedInfo.rawValue: Data("info".utf8),
        ]
        let derived = try #require(SecKeyCopyKeyExchangeResult(alice, .ecdhKeyExchangeStandardX963SHA256, bobPublic,
                                                               parameters as CFDictionary, nil)) as Data
        #expect(derived.count == 40)
        // The same as swift-crypto's X9.63 derivation over the same agreement.
        let aliceKey = try P384.KeyAgreement.PrivateKey(x963Representation: try #require(SecKeyCopyExternalRepresentation(alice, nil)) as Data)
        let bobKey = try P384.KeyAgreement.PublicKey(x963Representation: try #require(SecKeyCopyExternalRepresentation(bobPublic, nil)) as Data)
        let expected = try aliceKey.sharedSecretFromKeyAgreement(with: bobKey)
            .x963DerivedSymmetricKey(using: SHA256.self, sharedInfo: Data("info".utf8), outputByteCount: 40)
        #expect(expected.withUnsafeBytes { Data($0) } == derived)

        var error: Unmanaged<CFError>?
        #expect(SecKeyCopyKeyExchangeResult(alice, .ecdhKeyExchangeStandardX963SHA256, bobPublic, [:] as CFDictionary, &error) == nil)
        #expect(error != nil)
    }

    @Test func externalFormsRoundTrip() throws {
        let privateData = TestCertificates.leafKey
        var error: Unmanaged<CFError>?
        let key = try #require(SecKeyCreateWithData(privateData as CFData, [
            kSecAttrKeyType as String: kSecAttrKeyTypeEC, kSecAttrKeyClass as String: kSecAttrKeyClassPrivate,
            kSecAttrKeySizeInBits as String: 256,
        ] as CFDictionary, &error))
        #expect(SecKeyCopyExternalRepresentation(key, nil) as Data? == privateData)
        #expect(SecKeyCopyExternalRepresentation(try #require(SecKeyCopyPublicKey(key)), nil) as Data? == privateData.prefix(65))
        // Wrong sizes and data are refused.
        #expect(SecKeyCreateWithData(Data([4, 1, 2]) as CFData, [
            kSecAttrKeyType as String: kSecAttrKeyTypeEC, kSecAttrKeyClass as String: kSecAttrKeyClassPublic,
        ] as CFDictionary, &error) == nil)
        #expect(error.map { $0.takeRetainedValue().domain } == NSOSStatusErrorDomain)
        #expect(SecKeyCreateWithData(privateData as CFData, [:] as CFDictionary, nil) == nil)
    }

    @Test func supportedAlgorithms() throws {
        let ec = try makeKey(kSecAttrKeyTypeECSECPrimeRandom, bits: 256)
        let ecPublic = try #require(SecKeyCopyPublicKey(ec))
        #expect(SecKeyIsAlgorithmSupported(ec, .sign, .ecdsaSignatureMessageX962SHA256))
        #expect(!SecKeyIsAlgorithmSupported(ecPublic, .sign, .ecdsaSignatureMessageX962SHA256))
        #expect(SecKeyIsAlgorithmSupported(ecPublic, .verify, .ecdsaSignatureMessageX962SHA256))
        #expect(SecKeyIsAlgorithmSupported(ecPublic, .encrypt, .eciesEncryptionStandardX963SHA256AESGCM))
        #expect(SecKeyIsAlgorithmSupported(ec, .keyExchange, .ecdhKeyExchangeCofactorX963SHA512))
        #expect(!SecKeyIsAlgorithmSupported(ec, .sign, .rsaSignatureMessagePKCS1v15SHA256))
        // SHA-224 and raw RSA aren't here.
        #expect(!SecKeyIsAlgorithmSupported(ec, .sign, .ecdsaSignatureMessageX962SHA224))
        let rsa = try makeKey(kSecAttrKeyTypeRSA, bits: 1024)
        #expect(!SecKeyIsAlgorithmSupported(rsa, .sign, .rsaSignatureRaw))
        #expect(!SecKeyIsAlgorithmSupported(rsa, .decrypt, .rsaEncryptionOAEPSHA512))
        #expect(SecKeyIsAlgorithmSupported(rsa, .decrypt, .rsaEncryptionOAEPSHA256))
        var error: Unmanaged<CFError>?
        #expect(SecKeyCreateSignature(rsa, .rsaSignatureRaw, Data([1]) as CFData, &error) == nil)
        #expect(error.map { $0.takeRetainedValue().code } == Int(errSecUnimplemented))
    }

    @Test func invalidParameters() {
        var error: Unmanaged<CFError>?
        #expect(SecKeyCreateRandomKey([kSecAttrKeySizeInBits as String: 256] as CFDictionary, &error) == nil)
        #expect(error != nil)
        #expect(SecKeyCreateRandomKey([
            kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom, kSecAttrKeySizeInBits as String: 192,
        ] as CFDictionary, nil) == nil)
        #expect(SecKeyCreateRandomKey([
            kSecAttrKeyType as String: kSecAttrKeyTypeRSA, kSecAttrKeySizeInBits as String: 512,
        ] as CFDictionary, nil) == nil)
    }

    @Test func nonExtractableKeys() throws {
        let key = try #require(SecKeyCreateRandomKey([
            kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom,
            kSecPrivateKeyAttrs as String: [kSecAttrIsExtractable as String: false, kSecAttrLabel as String: "kept in"],
        ] as CFDictionary, nil))
        var error: Unmanaged<CFError>?
        #expect(SecKeyCopyExternalRepresentation(key, &error) == nil)
        #expect(error != nil)
        let attributes = try #require(SecKeyCopyAttributes(key))
        #expect(attributes[kSecAttrLabel] as? String == "kept in")
        #expect(attributes[kSecValueData] == nil)
        // The public half still exports.
        #expect(SecKeyCopyExternalRepresentation(try #require(SecKeyCopyPublicKey(key)), nil) != nil)
    }

    @Test func secureHardwareNeedsAndroid() {
        var error: Unmanaged<CFError>?
        let key = SecKeyCreateRandomKey([
            kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom, kSecAttrKeySizeInBits as String: 256,
            kSecAttrTokenID as String: kSecAttrTokenIDSecureEnclave,
        ] as CFDictionary, &error)
        #if ANDROIDKIT_ADB_SHELL
        #expect(key == nil)
        #expect(error.map { $0.takeRetainedValue().code } == Int(errSecParam))
        #elseif os(Android)
        #expect(key != nil)
        #else
        #expect(key == nil)
        #expect(error.map { $0.takeRetainedValue().code } == Int(errSecUnimplemented))
        #endif
    }

    @available(*, deprecated)
    @Test func olderKeyCalls() throws {
        var publicKey: SecKey?
        var privateKey: SecKey?
        #expect(SecKeyGeneratePair([kSecAttrKeyType as String: kSecAttrKeyTypeRSA, kSecAttrKeySizeInBits as String: 1024] as CFDictionary,
                                   &publicKey, &privateKey) == errSecSuccess)
        let rsa = try #require(privateKey)
        let rsaPublic = try #require(publicKey)
        let digest = [UInt8](SHA256.hash(data: Data("old".utf8)))
        var signature = [UInt8](repeating: 0, count: 128)
        var length = signature.count
        #expect(SecKeyRawSign(rsa, .PKCS1SHA256, digest, digest.count, &signature, &length) == errSecSuccess)
        #expect(length == 128)
        #expect(SecKeyRawVerify(rsaPublic, .PKCS1SHA256, digest, digest.count, signature, length) == errSecSuccess)
        signature[0] ^= 1
        #expect(SecKeyRawVerify(rsaPublic, .PKCS1SHA256, digest, digest.count, signature, length) == errSecVerifyFailed)

        let plain = [UInt8]("plain".utf8)
        var cipher = [UInt8](repeating: 0, count: 128)
        var cipherLength = cipher.count
        #expect(SecKeyEncrypt(rsaPublic, .PKCS1, plain, plain.count, &cipher, &cipherLength) == errSecSuccess)
        var opened = [UInt8](repeating: 0, count: 128)
        var openedLength = opened.count
        #expect(SecKeyDecrypt(rsa, .PKCS1, cipher, cipherLength, &opened, &openedLength) == errSecSuccess)
        #expect(Array(opened.prefix(openedLength)) == plain)
        var small = [UInt8](repeating: 0, count: 4)
        var smallLength = small.count
        #expect(SecKeyEncrypt(rsaPublic, .PKCS1, plain, plain.count, &small, &smallLength) == errSecBufferTooSmall)
    }
}

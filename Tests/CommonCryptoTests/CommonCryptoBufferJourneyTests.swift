import CommonCrypto
import Testing

@Suite struct CommonCryptoBufferJourneyTests {
    @Test(arguments: [kCCKeySizeAES128, kCCKeySizeAES192, kCCKeySizeAES256])
    func emptyMessageRoundTripsWithExactlyOneBlockOfPadding(keySize: Int) throws {
        let key = [UInt8](repeating: 0x23, count: keySize)
        let iv = [UInt8](repeating: 0x42, count: kCCBlockSizeAES128)
        let algorithm = CCAlgorithm(kCCAlgorithmAES)
        let padding = CCOptions(kCCOptionPKCS7Padding)
        var moved = -1

        let sizeRequest = CCCrypt(CCOperation(kCCEncrypt), algorithm, padding, key, key.count, iv,
                                  nil, 0, nil, kCCBlockSizeAES128, &moved)
        #expect(sizeRequest == CCCryptorStatus(kCCBufferTooSmall))
        try #require(moved == kCCBlockSizeAES128)

        var padded = [UInt8](repeating: 0, count: moved)
        let written = CCCrypt(CCOperation(kCCEncrypt), algorithm, padding, key, key.count, iv,
                              nil, 0, &padded, kCCBlockSizeAES128, &moved)
        try #require(written == CCCryptorStatus(kCCSuccess) && moved == padded.count)

        var recovered = [UInt8](repeating: 0xA5, count: kCCBlockSizeAES128)
        let read = CCCrypt(CCOperation(kCCDecrypt), algorithm, padding, key, key.count, iv,
                           padded, padded.count, &recovered, kCCBlockSizeAES128, &moved)
        #expect(read == CCCryptorStatus(kCCSuccess))
        #expect(moved == 0 && recovered.allSatisfy { $0 == 0xA5 })
    }

    @Test(arguments: [kCCEncrypt, kCCDecrypt])
    func missingBuffersAreAcceptedOnlyForZeroLengthOperations(operation: Int) {
        let key = [UInt8](repeating: 0x37, count: kCCKeySizeAES128)
        let algorithm = CCAlgorithm(kCCAlgorithmAES)
        var moved = -1
        let empty = CCCrypt(CCOperation(operation), algorithm, 0, key, key.count, nil, nil, 0, nil, 0, &moved)
        #expect(empty == CCCryptorStatus(kCCSuccess) && moved == 0)

        var out = [UInt8](repeating: 0x9C, count: kCCBlockSizeAES128)
        moved = -1
        let missingSource = CCCrypt(CCOperation(operation), algorithm, 0, key, key.count, nil,
                                    nil, kCCBlockSizeAES128, &out, kCCBlockSizeAES128, &moved)
        #expect(missingSource == CCCryptorStatus(kCCParamError) && moved == 0)
        #expect(out.allSatisfy { $0 == 0x9C })

        let missingDestination = CCCrypt(CCOperation(operation), algorithm, 0, key, key.count, nil,
                                         out, out.count, nil, kCCBlockSizeAES128, &moved)
        #expect(missingDestination == CCCryptorStatus(kCCBufferTooSmall) && moved == out.count)
    }
}

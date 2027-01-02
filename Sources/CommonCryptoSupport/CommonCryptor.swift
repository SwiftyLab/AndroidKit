// `CCCrypt`, the C function CommonCrypto.h declares, on swift-crypto: AES in CBC mode through `AES._CBC`, and in
// ECB mode block by block through `AES.permute`. Padding is handled here, so the errors match CommonCrypto's.
import Crypto
import _CryptoExtras

// The constants CommonCrypto.h declares, repeated here: this module mustn't import the C module, whose functions it
// defines.
enum CCStatusCode {
    static let success: Int32 = 0
    static let paramError: Int32 = -4300
    static let bufferTooSmall: Int32 = -4301
    static let alignmentError: Int32 = -4303
    static let decodeError: Int32 = -4304
    static let unimplemented: Int32 = -4305
    static let rngFailure: Int32 = -4307
    static let unspecifiedError: Int32 = -4308
    static let keySizeError: Int32 = -4310
}

private let blockSize = 16
private let optionPKCS7Padding: UInt32 = 0x0001
private let optionECBMode: UInt32 = 0x0002

@_cdecl("CCCrypt")
public func _androidkit_CCCrypt(
    _ op: UInt32, _ alg: UInt32, _ options: UInt32,
    _ key: UnsafeRawPointer?, _ keyLength: Int, _ iv: UnsafeRawPointer?,
    _ dataIn: UnsafeRawPointer?, _ dataInLength: Int,
    _ dataOut: UnsafeMutableRawPointer?, _ dataOutAvailable: Int, _ dataOutMoved: UnsafeMutablePointer<Int>?
) -> Int32 {
    dataOutMoved?.pointee = 0
    guard op == 0 || op == 1 else { return CCStatusCode.paramError }
    // kCCAlgorithmAES (and AES128, the same value) is the only one implemented.
    guard alg == 0 else { return CCStatusCode.unimplemented }
    guard options & ~(optionPKCS7Padding | optionECBMode) == 0 else { return CCStatusCode.paramError }
    guard let key, [16, 24, 32].contains(keyLength) else { return CCStatusCode.keySizeError }
    guard dataInLength >= 0, dataIn != nil || dataInLength == 0 else { return CCStatusCode.paramError }

    let encrypting = op == 0
    let padding = options & optionPKCS7Padding != 0
    let ecb = options & optionECBMode != 0
    let input = dataIn.map { Array(UnsafeRawBufferPointer(start: $0, count: dataInLength)) } ?? []

    // Encrypting with padding always adds 1 to 16 bytes; otherwise the input must be whole blocks.
    let needed: Int
    if encrypting && padding {
        needed = (input.count / blockSize + 1) * blockSize
    } else {
        guard input.count % blockSize == 0 else { return CCStatusCode.alignmentError }
        needed = input.count
    }
    guard dataOutAvailable >= needed, dataOut != nil || needed == 0 else {
        dataOutMoved?.pointee = needed
        return CCStatusCode.bufferTooSmall
    }

    // Nothing to encrypt or decrypt (swift-crypto refuses empty input). Decrypting nothing finds no padding.
    if input.isEmpty && !(encrypting && padding) {
        return padding ? CCStatusCode.decodeError : CCStatusCode.success
    }

    let symmetricKey = SymmetricKey(data: UnsafeRawBufferPointer(start: key, count: keyLength))
    let ivBytes = iv.map { Array(UnsafeRawBufferPointer(start: $0, count: blockSize)) } ?? Array(repeating: 0, count: blockSize)
    var output: [UInt8]
    do {
        if encrypting {
            var plaintext = input
            if padding {
                let pad = needed - input.count
                plaintext += Array(repeating: UInt8(pad), count: pad)
            }
            output = try ecb ? ecbPermute(plaintext, key: symmetricKey, encrypting: true)
                : Array(AES._CBC.encrypt(plaintext, using: symmetricKey, iv: AES._CBC.IV(ivBytes: ivBytes), noPadding: true))
        } else {
            output = try ecb ? ecbPermute(input, key: symmetricKey, encrypting: false)
                : Array(AES._CBC.decrypt(input, using: symmetricKey, iv: AES._CBC.IV(ivBytes: ivBytes), noPadding: true))
            if padding {
                guard let pad = output.last, (1...blockSize).contains(Int(pad)), Int(pad) <= output.count,
                      output.suffix(Int(pad)).allSatisfy({ $0 == pad })
                else { return CCStatusCode.decodeError }
                output.removeLast(Int(pad))
            }
        }
    } catch {
        return CCStatusCode.unspecifiedError
    }
    if let dataOut, !output.isEmpty {
        output.withUnsafeBytes { dataOut.copyMemory(from: $0.baseAddress!, byteCount: $0.count) }
    }
    dataOutMoved?.pointee = output.count
    return CCStatusCode.success
}

/// Each 16-byte block of `data` encrypted (or decrypted) on its own: ECB mode.
private func ecbPermute(_ data: [UInt8], key: SymmetricKey, encrypting: Bool) throws -> [UInt8] {
    var output = data
    for start in stride(from: 0, to: data.count, by: blockSize) {
        var block = Array(data[start..<start + blockSize])
        if encrypting {
            try AES.permute(&block, key: key)
        } else {
            try AES.inversePermute(&block, key: key)
        }
        output.replaceSubrange(start..<start + blockSize, with: block)
    }
    return output
}

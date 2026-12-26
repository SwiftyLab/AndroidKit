// One-shot symmetric encryption: `CCCrypt` with AES, in CBC (the default) or ECB mode, with or without PKCS #7
// padding.
#ifndef ANDROIDKIT_COMMONCRYPTOR_H
#define ANDROIDKIT_COMMONCRYPTOR_H

#include <stddef.h>
#include <stdint.h>
#include <CommonCrypto/CommonCryptoError.h>

#ifdef __cplusplus
extern "C" {
#endif

/// Whether `CCCrypt` encrypts or decrypts.
typedef uint32_t CCOperation;
enum {
    kCCEncrypt = 0,
    kCCDecrypt,
};

/// The cipher. Only AES is implemented; the others return `kCCUnimplemented`.
typedef uint32_t CCAlgorithm;
enum {
    kCCAlgorithmAES128 = 0,
    kCCAlgorithmAES = 0,
    kCCAlgorithmDES,
    kCCAlgorithm3DES,
    kCCAlgorithmCAST,
    kCCAlgorithmRC4,
    kCCAlgorithmRC2,
    kCCAlgorithmBlowfish,
};

/// Flags: PKCS #7 padding, and ECB instead of CBC.
typedef uint32_t CCOptions;
enum {
    kCCOptionPKCS7Padding = 0x0001,
    kCCOptionECBMode = 0x0002,
};

/// Key sizes in bytes.
enum {
    kCCKeySizeAES128 = 16,
    kCCKeySizeAES192 = 24,
    kCCKeySizeAES256 = 32,
    kCCKeySizeDES = 8,
    kCCKeySize3DES = 24,
    kCCKeySizeMinCAST = 5,
    kCCKeySizeMaxCAST = 16,
    kCCKeySizeMinRC4 = 1,
    kCCKeySizeMaxRC4 = 512,
    kCCKeySizeMinRC2 = 1,
    kCCKeySizeMaxRC2 = 128,
    kCCKeySizeMinBlowfish = 8,
    kCCKeySizeMaxBlowfish = 56,
};

/// Block sizes in bytes.
enum {
    kCCBlockSizeAES128 = 16,
    kCCBlockSizeDES = 8,
    kCCBlockSize3DES = 8,
    kCCBlockSizeCAST = 8,
    kCCBlockSizeRC2 = 8,
    kCCBlockSizeBlowfish = 8,
};

/// Encrypts or decrypts `dataInLength` bytes at `dataIn` with `key` into `dataOut`, which has room for
/// `dataOutAvailable` bytes, and writes the number of bytes produced to `dataOutMoved`.
///
/// `iv` is CBC's 16-byte initialization vector; null means all zeros, and ECB ignores it. Encrypting with
/// `kCCOptionPKCS7Padding` produces up to one block more than the input; without it, the input must be a whole
/// number of blocks. When `dataOut` is too small, returns `kCCBufferTooSmall` with the size needed in
/// `dataOutMoved`. `dataIn` and `dataOut` may be the same buffer.
CCCryptorStatus CCCrypt(CCOperation op, CCAlgorithm alg, CCOptions options,
                        const void *key, size_t keyLength, const void *iv,
                        const void *dataIn, size_t dataInLength,
                        void *dataOut, size_t dataOutAvailable, size_t *dataOutMoved);

#ifdef __cplusplus
}
#endif

#endif

// One-shot HMAC.
#ifndef ANDROIDKIT_COMMONHMAC_H
#define ANDROIDKIT_COMMONHMAC_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/// The hash HMAC uses. `kCCHmacAlgSHA224` is declared for source compatibility but not implemented: `CCHmac`
/// writes nothing for it.
typedef uint32_t CCHmacAlgorithm;
enum {
    kCCHmacAlgSHA1,
    kCCHmacAlgMD5,
    kCCHmacAlgSHA256,
    kCCHmacAlgSHA384,
    kCCHmacAlgSHA512,
    kCCHmacAlgSHA224,
};

/// Computes the HMAC of `dataLength` bytes at `data` with the `keyLength`-byte `key` into `macOut`, which needs
/// room for the hash's digest length (`CC_SHA256_DIGEST_LENGTH` and so on). An unknown or unimplemented algorithm
/// writes nothing.
void CCHmac(CCHmacAlgorithm algorithm, const void *key, size_t keyLength,
            const void *data, size_t dataLength, void *macOut);

#ifdef __cplusplus
}
#endif

#endif

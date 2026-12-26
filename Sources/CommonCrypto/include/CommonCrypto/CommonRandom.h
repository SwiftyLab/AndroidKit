// Random bytes from the system's secure generator.
#ifndef ANDROIDKIT_COMMONRANDOM_H
#define ANDROIDKIT_COMMONRANDOM_H

#include <stddef.h>
#include <CommonCrypto/CommonCryptoError.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef CCCryptorStatus CCRNGStatus;

/// Fills `count` bytes at `bytes` with cryptographically secure random bytes.
CCRNGStatus CCRandomGenerateBytes(void *bytes, size_t count);

#ifdef __cplusplus
}
#endif

#endif

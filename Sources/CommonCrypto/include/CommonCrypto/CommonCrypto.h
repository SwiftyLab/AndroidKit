// CommonCrypto's C interface, as apps call it on iOS: `import CommonCrypto` in Swift, or
// `#include <CommonCrypto/CommonCrypto.h>` in C. The functions are implemented in Swift on swift-crypto
// (Sources/CommonCryptoSupport); see docs/frameworks/c-libraries.md, "CommonCrypto", for what's covered.
#ifndef ANDROIDKIT_COMMONCRYPTO_H
#define ANDROIDKIT_COMMONCRYPTO_H

#include <CommonCrypto/CommonCryptoError.h>
#include <CommonCrypto/CommonCryptor.h>
#include <CommonCrypto/CommonDigest.h>
#include <CommonCrypto/CommonHMAC.h>
#include <CommonCrypto/CommonRandom.h>

#if defined(__ANDROID__)
// Code that calls CommonCrypto often clears its key buffers with bzero (or copies with bcopy), which come with
// Darwin on iOS. Android's C library defines them as function-like macros, which Swift can't call, so here they're
// functions. Each does what the macro does.
#include <strings.h>
#undef bzero
#undef bcopy
static inline __attribute__((always_inline)) void bzero(void *_Nonnull b, size_t len) {
    __builtin_memset(b, 0, len);
}
static inline __attribute__((always_inline)) void bcopy(const void *_Nonnull src, void *_Nonnull dst, size_t len) {
    __builtin_memmove(dst, src, len);
}
#endif

#endif

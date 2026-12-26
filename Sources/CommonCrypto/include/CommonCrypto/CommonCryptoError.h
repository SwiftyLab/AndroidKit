// The status codes CommonCrypto's functions return. The values are iOS's, so code comparing against them, or
// against numbers it logged on iOS, keeps working.
#ifndef ANDROIDKIT_COMMONCRYPTOERROR_H
#define ANDROIDKIT_COMMONCRYPTOERROR_H

#include <stdint.h>

/// A CommonCrypto result: `kCCSuccess` or one of the errors below.
typedef int32_t CCStatus;
typedef int32_t CCCryptorStatus;

enum {
    kCCSuccess = 0,
    /// An argument is missing or out of range (an unknown operation, a null pointer with a length).
    kCCParamError = -4300,
    /// The output buffer is too small; the length needed is written to `dataOutMoved`.
    kCCBufferTooSmall = -4301,
    kCCMemoryFailure = -4302,
    /// The input isn't a whole number of blocks, where the mode needs that.
    kCCAlignmentError = -4303,
    /// The decrypted data doesn't end in valid PKCS #7 padding.
    kCCDecodeError = -4304,
    /// The algorithm or option isn't supported here.
    kCCUnimplemented = -4305,
    kCCOverflow = -4306,
    kCCRNGFailure = -4307,
    kCCUnspecifiedError = -4308,
    kCCCallSequenceError = -4309,
    /// The key isn't a length the algorithm takes.
    kCCKeySizeError = -4310,
    kCCInvalidKey = -4311,
};

#endif

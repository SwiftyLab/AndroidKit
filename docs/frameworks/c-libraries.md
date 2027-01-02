[AndroidKit](../../README.md) / [Other frameworks](README.md)

# CommonCrypto, zlib and Compression

The C libraries apps import: CommonCrypto's digests and ciphers on swift-crypto, zlib, and Compression over it.

On this page:

- [CommonCrypto](#commoncrypto)
- [zlib](#zlib)
- [Compression](#compression)

## CommonCrypto

`import CommonCrypto` gives CommonCrypto's C API, as a C module whose functions are written in Swift on
[swift-crypto](https://github.com/apple/swift-crypto) ([Sources/CommonCryptoSupport](../../Sources/CommonCryptoSupport)), so
iOS code that calls it with raw pointers compiles unchanged:

<details>
<summary>More about CommonCrypto</summary>

- `CCCrypt` with AES (`kCCAlgorithmAES`, `kCCAlgorithmAES128`) and 128-, 192- or 256-bit keys, in CBC mode (the
  default; a null IV is all zeros) through `AES._CBC`, or ECB (`kCCOptionECBMode`) through swift-crypto's AES block
  function, with or without `kCCOptionPKCS7Padding`. The status codes are iOS's: `kCCBufferTooSmall` (with the size
  needed in `dataOutMoved`), `kCCAlignmentError`, `kCCDecodeError` for bad padding
  (and for decrypting nothing with padding), `kCCKeySizeError`.
- `CC_MD5`, `CC_SHA1`, `CC_SHA256`, `CC_SHA384` and `CC_SHA512`, with their `_DIGEST_LENGTH` constants.
- `CCHmac` with SHA-1, MD5, SHA-256, SHA-384 and SHA-512, and `CCRandomGenerateBytes`.
- On Android, `bzero` and `bcopy`, which code calling CommonCrypto often uses on its key buffers and which come with
  Darwin on iOS. Android's C library defines them as function-like macros that Swift can't call, so the CommonCrypto
  header declares them as inline functions. On Linux they're glibc's.

It's a C module rather than a Swift one so that swift-crypto's own `#if canImport(CommonCrypto)` can't see it in the
shared build folder, which would make swift-crypto call it (see [CryptoKit](cryptokit.md)'s limits for the same
problem).

</details>

<details>
<summary>Limits (6 items)</summary>

- **AES only.** DES, 3DES, CAST, RC4, RC2 and Blowfish return `kCCUnimplemented`.
- **One-shot calls only.** There's no `CCCryptorCreate` / `CCCryptorUpdate` / `CCCryptorFinal`, no incremental
  digests (`CC_SHA256_Init` and the like), no `CCHmacInit`, no key derivation (`CCKeyDerivationPBKDF`) and no GCM or
  CTR modes. Use CryptoKit for those.
- **No SHA-224.** swift-crypto lacks it: there's no `CC_SHA224`, and `CCHmac` with `kCCHmacAlgSHA224` writes nothing.
- **Copies.** Input and output are copied through Swift arrays, so `CCCrypt` uses about twice the data's size in
  memory; `dataIn` and `dataOut` can be the same buffer.
- **`bzero` and `bcopy` come with `import CommonCrypto`** on Android, not with `import Foundation`: a file that
  calls them without importing CommonCrypto still doesn't compile there.
- **Edge statuses** (a null key, an unknown option bit) are this module's choice and may differ from iOS's.

</details>

## zlib

`import zlib` gives the C library's API (`compress2`, `uncompress`, `deflate`, `inflate` with `z_stream`, `crc32`,
`adler32`, `Bytef`, `Z_OK` and the rest), as on iOS. On Android the module re-exports the Android SDK's `zlib` module,
over the NDK's libz; on Linux it re-exports the system's zlib through the `CZlib` module map, which needs the zlib
headers (`zlib1g-dev` on Debian and Ubuntu).

<details>
<summary>Limits (1 items)</summary>

- **The library's version is the platform's**, not iOS's (`zlibVersion()` differs), and the module is the C API only.
  Apple's `Compression` C API is the `Compression` product (see [Compression](#compression)).

</details>

## Compression

`import Compression` gives Apple's C API with the names, types and raw values Swift sees on iOS:
`compression_algorithm` and its `COMPRESSION_*` constants, the buffer calls (`compression_encode_buffer`,
`compression_decode_buffer` and their scratch sizes) and the stream calls (`compression_stream`,
`compression_stream_init`, `compression_stream_process` with `COMPRESSION_STREAM_FINALIZE`,
`compression_stream_destroy`, and the `COMPRESSION_STATUS_*` results), so the usual loop over a fixed output buffer
compiles and runs unchanged. Their results are discardable, as C functions' are in Swift, so
`defer { compression_stream_destroy(&stream) }` builds without a warning. `COMPRESSION_ZLIB` is raw DEFLATE (RFC 1951, no zlib header or checksum), as on iOS,
written and read with the platform's zlib at iOS's level 5, so data compressed on either platform decompresses on
the other.

<details>
<summary>More about Compression</summary>

The Swift API is there too: `Algorithm` (`.zlib`, `.lzfse`, …, with the C constants as raw values),
`FilterOperation`, `FilterError`, `OutputFilter` (data written to it in any pieces comes out of its closure in
chunks of up to `bufferCapacity` bytes, then `nil` when it's finalized, by `finalize()` or by writing `nil` or empty
data) and `InputFilter` (reads its input from a closure and hands out `readData(ofLength:)` pieces, `nil` at the end).
They run on the stream calls. Writing after `finalize()` throws `FilterError.invalidState`, and input that isn't valid
or stops short throws `FilterError.invalidData`.

</details>

<details>
<summary>Limits (4 items)</summary>

- **Only `COMPRESSION_ZLIB` works.** LZFSE, LZ4 (and `COMPRESSION_LZ4_RAW`), LZMA, Brotli, LZBITMAP, and iOS 27's
  buffer-only `COMPRESSION_LZRAVEN` and `COMPRESSION_LZMESH` are Apple's own formats or need libraries Android
  doesn't ship: `compression_stream_init` returns `COMPRESSION_STATUS_ERROR` for them and the buffer calls return 0,
  as iOS does for an algorithm it doesn't know, and making a filter with them throws `FilterError.invalidState`.
- **`NSData.compressed(using:)` and `decompressed(using:)`** (Foundation's) aren't provided.
- **The scratch buffers aren't used.** The scratch sizes are 0 and zlib allocates its own state, so a buffer call
  allocates memory where iOS's wouldn't.
- **The encoder's output isn't byte-for-byte iOS's**, though it's valid DEFLATE at the same level.

</details>

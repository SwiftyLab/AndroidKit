// `import zlib`, as on iOS: the C library's API (`deflate`, `inflate`, `crc32`, `Bytef`, `Z_OK`, ...). Android's
// Swift SDK has a `zlib` module of the NDK's libz already, which this one re-exports; on Linux it re-exports the
// system's zlib through CZlib.
#if os(Android)
@_exported import zlib
#else
@_exported import CZlib
#endif

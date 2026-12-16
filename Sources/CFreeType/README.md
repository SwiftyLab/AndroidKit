# CFreeType

FreeType 2.15.0 (https://freetype.org), vendored: `include/` and the `src/` modules Android's fonts need
(TrueType, CFF, CID, smooth rendering, autofit). Licensed under the FreeType License (`FTL.TXT`), see
`LICENSE.TXT`. Changes: `include/freetype/config/ftmodule.h` lists only those modules, `ftoption.h` turns off zlib (no gzip module); the `dlg` logging headers, only used with `FT_DEBUG_LOGGING`, are left out; `unity/` wraps each
module's source for SwiftPM, which compiles every `.c` under a target (so `freetype/src` is excluded).

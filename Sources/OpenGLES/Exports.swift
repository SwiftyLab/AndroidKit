// iOS's OpenGLES brings Foundation, and the GL calls and types (its ES2 and ES3 submodules). Here the calls and
// types come from the NDK's GLES 3.0 and EGL headers on Android; elsewhere (Linux, for host tests) only the GL
// scalar types exist (GLTypes.swift).

#if os(Android)
@_exported import CGLES
#endif
@_exported import Foundation

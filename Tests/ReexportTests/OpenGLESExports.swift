import OpenGLES

// This file imports only OpenGLES: Foundation's names below come through its re-exports, as on iOS. It doesn't import
// Testing (see ReexportTests.swift).

/// Values built with Foundation's types and the EAGL and GL types, through `import OpenGLES`.
func foundationThroughOpenGLES() -> [String] {
    var major: UInt32 = 0
    var minor: UInt32 = 0
    EAGLGetVersion(&major, &minor)
    let width: GLsizei = 2
    return [
        String(describing: Date(timeIntervalSince1970: 0).timeIntervalSince1970),
        URL(string: "https://example.com/a")!.lastPathComponent,
        String(major),
        String(width),
    ]
}

import GLKit

// This file imports only GLKit: Foundation's, Core Foundation's, UIKit's and OpenGLES's names below come through its
// re-exports, as on iOS. It doesn't import Testing (see ReexportTests.swift).

/// Values built with Foundation's types and GLKit's math, through `import GLKit`.
func foundationThroughGLKit() -> [String] {
    let stack = GLKMatrixStackCreate(kCFAllocatorDefault)!.takeRetainedValue()
    GLKMatrixStackTranslate(stack, 1, 2, 3)
    return [
        String(describing: Date(timeIntervalSince1970: 0).timeIntervalSince1970),
        URL(string: "https://example.com/a")!.lastPathComponent,
        NSLocalizedString("greeting", value: "Hello", comment: ""),
        String(Data([1, 2, 3]).count),
        String(UUID(uuidString: "00000000-0000-0000-0000-000000000000") != nil),
        String(describing: CGPoint(x: 1, y: 2).x),
        String(GLKMatrixStackGetMatrix4(stack).m32),
        String(describing: UIView(frame: .zero).bounds.width),
        String(EAGLRenderingAPI.openGLES3.rawValue),
    ]
}

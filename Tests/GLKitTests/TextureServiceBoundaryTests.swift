@testable import GLKit
import Testing
import UIKitPlatform

#if os(Android)
@Suite(.serialized, .sharedState) @MainActor struct TextureServiceBoundaryTests {
    @Test func partiallyTransparentTexturesAndUnknownFogSelectUsablePrograms() throws {
        let original = EAGLContext.current()
        defer { EAGLContext.setCurrent(original) }
        let context = try #require(EAGLContext(api: .openGLES3))
        try #require(EAGLContext.setCurrent(context))
        let image = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).image { renderer in
            renderer.cgContext.setFillColor(CGColor(red: 1, green: 0.5, blue: 0, alpha: 0.5))
            renderer.cgContext.fill(CGRect(x: 0, y: 0, width: 2, height: 4))
        }
        let source = try #require(image.cgImage)
        let texture = try GLKTextureLoader.texture(with: source, options: nil)
        var name = texture.name
        defer { glDeleteTextures(1, &name) }
        #expect(texture.alphaState == .nonPremultiplied)
        let effect = GLKBaseEffect()
        effect.texture2d0.name = texture.name
        effect.fog.enabled = 1
        func program(for mode: GLint) -> GLint {
            effect.fog.mode = mode
            effect.prepareToDraw()
            var program: GLint = 0
            glGetIntegerv(GLenum(GL_CURRENT_PROGRAM), &program)
            return program
        }
        let exponential = program(for: GLKFogMode.exp.rawValue)
        #expect(exponential > 0)
        #expect(program(for: -1) == exponential)
        #expect(glGetError() == GLenum(GL_NO_ERROR))
    }
}
#endif

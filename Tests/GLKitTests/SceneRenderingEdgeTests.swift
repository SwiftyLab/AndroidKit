@testable import GLKit
import Testing
import UIKitPlatform

@MainActor @Suite(.serialized, .sharedState) struct SceneRenderingEdgeTests {
    @Test func missingContextReturnsTransparentPixelsAtDrawableScale() throws {
        let view = GLKView(frame: CGRect(x: 0, y: 0, width: 5, height: 3))
        view.contentScaleFactor = 2
        let image = try #require(view.snapshot.cgImage)
        #expect(image.width == 10 && image.height == 6)
        #expect(image.bitmap.pixels.allSatisfy { $0 == 0 })
    }

    @Test func columnMajorStorageMatchesTheRotationBlock() {
        let rotation = GLKMatrix2([0, 1, -1, 0])
        let affine = GLKMatrix3Make(0, 1, 0, -1, 0, 0, 4, 7, 1)
        #expect(NSStringFromGLKMatrix2(rotation) == NSStringFromGLKMatrix2(GLKMatrix3GetMatrix2(affine)))
        #expect(rotation.m01 == 1 && rotation.m10 == -1)
    }

    #if os(Android)
    @Test func lightingAndTextureChangesSelectAndReuseAProgram() throws {
        let previous = EAGLContext.current()
        defer { EAGLContext.setCurrent(previous) }
        let context = try #require(EAGLContext(api: .openGLES3))
        try #require(EAGLContext.setCurrent(context))
        var texture: GLuint = 0
        glGenTextures(1, &texture)
        defer { glDeleteTextures(1, &texture) }
        glBindTexture(GLenum(GL_TEXTURE_2D), texture)
        let material = GLKBaseEffect()
        material.texture2d1.name = texture
        material.fog.enabled = 1
        material.light1.enabled = 1
        material.material.shininess = 6
        func program() -> GLint {
            material.prepareToDraw()
            var program: GLint = 0
            glGetIntegerv(GLenum(GL_CURRENT_PROGRAM), &program)
            return program
        }
        let vertex = program()
        #expect(vertex > 0)
        material.lightingType = .perPixel
        let pixel = program()
        #expect(pixel > 0 && pixel != vertex)
        material.lightingType = .perVertex
        material.material.shininess = 12
        #expect(program() == vertex)
        #expect(glGetError() == GLenum(GL_NO_ERROR))
    }
    #endif
}

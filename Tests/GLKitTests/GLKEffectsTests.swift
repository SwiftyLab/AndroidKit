@testable import GLKit
import Testing

// The effects' properties and the shaders their features make; drawing needs an Android GL context.
@Suite struct GLKEffectsTests {
    @Test func propertiesStartAtTheFixedFunctionDefaults() {
        let effect = GLKBaseEffect()
        #expect(effect.useConstantColor == GLboolean(1) && effect.colorMaterialEnabled == GLboolean(0))
        #expect(effect.lightingType == .perVertex)
        #expect(effect.light0.enabled == GLboolean(0) && effect.light0.spotCutoff == 180)
        #expect(effect.light0.position.z == 1 && effect.light0.position.w == 0)
        #expect(effect.material.diffuseColor.x == Float(0.8) && effect.material.ambientColor.x == Float(0.2))
        #expect(effect.texture2d0.enabled == GLboolean(1) && effect.texture2d0.name == 0)
        #expect(effect.fog.mode == GLKFogMode.exp.rawValue && effect.fog.end == 1)
        let reflection = GLKReflectionMapEffect()
        #expect(reflection.textureCubeMap.target == .targetCubeMap)
        // Without a GL context, preparing draws nothing and doesn't stop.
        effect.prepareToDraw()
        GLKSkyboxEffect().prepareToDraw()
    }

    @Test func theNormalMatrixIsTheInverseTranspose() {
        let transform = GLKEffectPropertyTransform()
        transform.modelviewMatrix = GLKMatrix4MakeScale(2, 4, 8)
        let n = transform.normalMatrix
        #expect(abs(n.m00 - 0.5) < 1e-6 && abs(n.m11 - 0.25) < 1e-6 && abs(n.m22 - 0.125) < 1e-6)
        transform.modelviewMatrix = GLKMatrix4MakeScale(0, 1, 1)
        #expect(transform.normalMatrix.m00 == 1)
    }

    @Test func featuresMakeDistinctShaders() {
        var plain = _GLKShaderFeatures()
        var lit = plain
        lit.lights = [true, false, true]
        lit.perPixel = true
        lit.twoSided = true
        var textured = plain
        textured.textures = [(0, .modulate), (1, .decal)]
        textured.fog = .linear
        #expect(Set([plain.key, lit.key, textured.key]).count == 3)
        #expect(plain.vertexShader.contains("u_mv") && !plain.fragmentShader.contains("glkLight"))
        #expect(lit.fragmentShader.contains("glkLight") && lit.fragmentShader.contains("u_lPos2") && !lit.fragmentShader.contains("u_lPos1"))
        #expect(textured.fragmentShader.contains("u_tex0") && textured.fragmentShader.contains("u_tex1"))
        #expect(textured.fragmentShader.contains("u_fogEnd"))
        plain.reflection = true
        #expect(plain.fragmentShader.contains("u_cube"))
    }
}

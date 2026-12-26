// GLKit's effects over OpenGL ES: `GLKBaseEffect` (up to three lights, a material, two textures and fog),
// `GLKReflectionMapEffect` (a base effect with a cube-map reflection) and `GLKSkyboxEffect`. Each effect writes GLSL
// ES 1.00 shaders for the features that are on and keeps one program per combination; `prepareToDraw()` makes the
// right program current and sets its uniforms from the properties. The vertex attributes are GLKit's
// (`GLKVertexAttrib`): position, normal, color and two texture coordinates. Off Android there's no GL, so the
// properties keep their values and `prepareToDraw()` and `draw()` do nothing.
import Foundation
import OpenGLES

/// An effect that sets up GL to draw with it.
public protocol GLKNamedEffect {
    func prepareToDraw()
}

// MARK: Properties

/// The matrices an effect draws with. The normal matrix is the inverse transpose of the model-view matrix's upper
/// 3x3.
open class GLKEffectPropertyTransform: GLKEffectProperty {
    open var modelviewMatrix: GLKMatrix4 = GLKMatrix4Identity
    open var projectionMatrix: GLKMatrix4 = GLKMatrix4Identity

    open var normalMatrix: GLKMatrix3 {
        var invertible = false
        let n = GLKMatrix3InvertAndTranspose(GLKMatrix4GetMatrix3(modelviewMatrix), &invertible)
        return invertible ? n : GLKMatrix3Identity
    }
}

/// One of a base effect's lights. Its position (and a spot light's direction) is taken through its own `transform`'s
/// model-view matrix into eye coordinates when the effect is prepared. A `w` of 0 makes a directional light.
open class GLKEffectPropertyLight: GLKEffectProperty {
    open var enabled: GLboolean = GLboolean(0)
    open var position: GLKVector4 = GLKVector4Make(0, 0, 1, 0)
    open var ambientColor: GLKVector4 = GLKVector4Make(0, 0, 0, 1)
    open var diffuseColor: GLKVector4 = GLKVector4Make(1, 1, 1, 1)
    open var specularColor: GLKVector4 = GLKVector4Make(1, 1, 1, 1)
    open var spotDirection: GLKVector3 = GLKVector3Make(0, 0, -1)
    open var spotExponent: GLfloat = 0
    /// In degrees: 180 is a point light, 0 to 90 a spot light.
    open var spotCutoff: GLfloat = 180
    open var constantAttenuation: GLfloat = 1
    open var linearAttenuation: GLfloat = 0
    open var quadraticAttenuation: GLfloat = 0
    open var transform = GLKEffectPropertyTransform()
}

/// How a base effect's surfaces reflect light.
open class GLKEffectPropertyMaterial: GLKEffectProperty {
    open var ambientColor: GLKVector4 = GLKVector4Make(0.2, 0.2, 0.2, 1)
    open var diffuseColor: GLKVector4 = GLKVector4Make(0.8, 0.8, 0.8, 1)
    open var specularColor: GLKVector4 = GLKVector4Make(0, 0, 0, 1)
    open var emissiveColor: GLKVector4 = GLKVector4Make(0, 0, 0, 1)
    open var shininess: GLfloat = 0
}

/// A texture an effect samples. It's used when it's enabled and `name` isn't 0.
open class GLKEffectPropertyTexture: GLKEffectProperty {
    open var enabled: GLboolean = GLboolean(1)
    open var name: GLuint = 0
    open var target: GLKTextureTarget = .target2D
    open var envMode: GLKTextureEnvMode = .modulate
}

/// Fog: the color is mixed toward `color` with the distance from the eye, by `mode` (`GLKFogMode`'s raw value).
open class GLKEffectPropertyFog: GLKEffectProperty {
    open var enabled: GLboolean = GLboolean(0)
    open var mode: GLint = GLKFogMode.exp.rawValue
    open var color: GLKVector4 = GLKVector4Make(0, 0, 0, 0)
    open var density: GLfloat = 1
    open var start: GLfloat = 0
    open var end: GLfloat = 1
}

// MARK: Effects

/// OpenGL ES 1's fixed-function lighting and texturing as shaders.
open class GLKBaseEffect: NSObject, GLKNamedEffect {
    open var colorMaterialEnabled: GLboolean = GLboolean(0)
    open var lightModelTwoSided: GLboolean = GLboolean(0)
    open var useConstantColor: GLboolean = GLboolean(1)
    open var constantColor: GLKVector4 = GLKVector4Make(1, 1, 1, 1)
    open var lightModelAmbientColor: GLKVector4 = GLKVector4Make(0.2, 0.2, 0.2, 1)
    open var lightingType: GLKLightingType = .perVertex
    open var label: String?
    open private(set) var transform = GLKEffectPropertyTransform()
    open private(set) var light0 = GLKEffectPropertyLight()
    open private(set) var light1 = GLKEffectPropertyLight()
    open private(set) var light2 = GLKEffectPropertyLight()
    open private(set) var material = GLKEffectPropertyMaterial()
    open private(set) var texture2d0 = GLKEffectPropertyTexture()
    open private(set) var texture2d1 = GLKEffectPropertyTexture()
    open private(set) var fog = GLKEffectPropertyFog()
    /// The order the textures are applied in; nil applies `texture2d0`, then `texture2d1`.
    open var textureOrder: [GLKEffectPropertyTexture]?

    let programs = _GLKProgramCache()

    public override init() { super.init() }

    /// Makes the effect's program current and sets its uniforms. Call it after changing properties and before drawing.
    open func prepareToDraw() {
        _prepare(reflection: nil)
    }

    func _prepare(reflection: (texture: GLKEffectPropertyTexture, matrix: GLKMatrix3)?) {
        let lights = [light0, light1, light2]
        let lit = lights.contains { $0.enabled != 0 }
        let order = (textureOrder ?? [texture2d0, texture2d1]).filter { $0 === texture2d0 || $0 === texture2d1 }
        let textures = order.filter { $0.enabled != 0 && $0.name != 0 }
        let reflects = reflection.map { $0.texture.enabled != 0 && $0.texture.name != 0 } ?? false
        var features = _GLKShaderFeatures()
        features.lights = lit ? lights.map { $0.enabled != 0 } : [false, false, false]
        features.perPixel = lit && lightingType == .perPixel
        features.colorMaterial = colorMaterialEnabled != 0
        features.vertexColor = !lit && useConstantColor == 0
        features.twoSided = lightModelTwoSided != 0
        features.textures = textures.map { ($0 === texture2d0 ? 0 : 1, $0.envMode) }
        features.fog = fog.enabled != 0 ? (GLKFogMode(rawValue: fog.mode) ?? .exp) : nil
        features.reflection = reflects
        guard let program = programs.program(for: features.key, vertex: features.vertexShader, fragment: features.fragmentShader)
        else { return }
        program.use()
        program.set("u_mv", transform.modelviewMatrix)
        program.set("u_proj", transform.projectionMatrix)
        program.set("u_nm", transform.normalMatrix)
        program.set("u_constant", constantColor)
        if lit {
            program.set("u_matAmbient", material.ambientColor)
            program.set("u_matDiffuse", material.diffuseColor)
            program.set("u_matSpecular", material.specularColor)
            program.set("u_matEmissive", material.emissiveColor)
            program.set("u_shininess", material.shininess)
            program.set("u_sceneAmbient", lightModelAmbientColor)
            for (i, light) in lights.enumerated() where light.enabled != 0 {
                let mv = light.transform.modelviewMatrix
                program.set("u_lPos\(i)", GLKMatrix4MultiplyVector4(mv, light.position))
                let d = light.spotDirection
                let n = light.transform.normalMatrix
                program.set("u_lSpotDir\(i)", GLKVector3Make(n.m00 * d.x + n.m10 * d.y + n.m20 * d.z,
                                                             n.m01 * d.x + n.m11 * d.y + n.m21 * d.z,
                                                             n.m02 * d.x + n.m12 * d.y + n.m22 * d.z))
                program.set("u_lAmb\(i)", light.ambientColor)
                program.set("u_lDif\(i)", light.diffuseColor)
                program.set("u_lSpec\(i)", light.specularColor)
                program.set("u_lSpotExp\(i)", light.spotExponent)
                let spotCos: GLfloat = light.spotCutoff >= 180 ? -2 : GLfloat(cos(Double(light.spotCutoff) * Double.pi / 180))
                program.set("u_lSpotCos\(i)", spotCos)
                program.set("u_lAtt\(i)", GLKVector3Make(light.constantAttenuation, light.linearAttenuation,
                                                         light.quadraticAttenuation))
            }
        }
        var unit: GLint = 0
        for texture in textures {
            let index = texture === texture2d0 ? 0 : 1
            program.bindTexture("u_tex\(index)", unit: unit, target: GLenum(GLKTextureTarget.target2D.rawValue), name: texture.name)
            unit += 1
        }
        if features.fog != nil {
            program.set("u_fogColor", fog.color)
            program.set("u_fogDensity", fog.density)
            program.set("u_fogStart", fog.start)
            program.set("u_fogEnd", fog.end == fog.start ? fog.start + 1 : fog.end)
        }
        if let reflection, reflects {
            program.bindTexture("u_cube", unit: unit, target: GLenum(GLKTextureTarget.targetCubeMap.rawValue),
                                name: reflection.texture.name)
            program.set("u_reflMatrix", reflection.matrix)
        }
    }
}

/// A base effect whose surfaces also reflect a cube map: the reflection of the eye direction about the normal,
/// turned by `matrix`, picks the cube map's color, which multiplies the effect's color.
open class GLKReflectionMapEffect: GLKBaseEffect {
    open private(set) var textureCubeMap: GLKEffectPropertyTexture = {
        let t = GLKEffectPropertyTexture()
        t.target = .targetCubeMap
        return t
    }()
    open var matrix: GLKMatrix3 = GLKMatrix3Identity

    open override func prepareToDraw() {
        _prepare(reflection: (textureCubeMap, matrix))
    }
}

/// A cube around the viewer with a cube map on its inside faces. `prepareToDraw()` sets it up and `draw()` draws it.
open class GLKSkyboxEffect: NSObject, GLKNamedEffect {
    open var center: GLKVector3 = GLKVector3Make(0, 0, 0)
    open var xSize: GLfloat = 1
    open var ySize: GLfloat = 1
    open var zSize: GLfloat = 1
    open var label: String?
    open private(set) var transform = GLKEffectPropertyTransform()
    open private(set) var textureCubeMap: GLKEffectPropertyTexture = {
        let t = GLKEffectPropertyTexture()
        t.target = .targetCubeMap
        return t
    }()

    let programs = _GLKProgramCache()
    private var buffers: (vertices: GLuint, indices: GLuint)?

    public override init() { super.init() }

    open func prepareToDraw() {
        guard let program = programs.program(for: "skybox", vertex: _GLKShaderFeatures.skyboxVertex,
                                             fragment: _GLKShaderFeatures.skyboxFragment) else { return }
        program.use()
        program.set("u_mv", transform.modelviewMatrix)
        program.set("u_proj", transform.projectionMatrix)
        program.set("u_center", center)
        program.set("u_size", GLKVector3Make(xSize, ySize, zSize))
        program.bindTexture("u_cube", unit: 0, target: GLenum(GLKTextureTarget.targetCubeMap.rawValue), name: textureCubeMap.name)
    }

    /// Draws the cube with the program `prepareToDraw()` made current. Uses vertex attribute 0 (position), which it
    /// leaves disabled.
    open func draw() {
        #if os(Android)
        if buffers == nil {
            // The cube's corners, and its 12 triangles wound to face inward.
            let corners: [GLfloat] = [-0.5, -0.5, -0.5, 0.5, -0.5, -0.5, 0.5, 0.5, -0.5, -0.5, 0.5, -0.5,
                                      -0.5, -0.5, 0.5, 0.5, -0.5, 0.5, 0.5, 0.5, 0.5, -0.5, 0.5, 0.5]
            let triangles: [GLushort] = [0, 2, 1, 0, 3, 2, 4, 5, 6, 4, 6, 7, 0, 1, 5, 0, 5, 4,
                                         3, 6, 2, 3, 7, 6, 0, 4, 7, 0, 7, 3, 1, 2, 6, 1, 6, 5]
            var names: [GLuint] = [0, 0]
            glGenBuffers(2, &names)
            glBindBuffer(GLenum(GL_ARRAY_BUFFER), names[0])
            corners.withUnsafeBytes { glBufferData(GLenum(GL_ARRAY_BUFFER), $0.count, $0.baseAddress, GLenum(GL_STATIC_DRAW)) }
            glBindBuffer(GLenum(GL_ELEMENT_ARRAY_BUFFER), names[1])
            triangles.withUnsafeBytes {
                glBufferData(GLenum(GL_ELEMENT_ARRAY_BUFFER), $0.count, $0.baseAddress, GLenum(GL_STATIC_DRAW))
            }
            buffers = (names[0], names[1])
        }
        guard let buffers else { return }
        var previousArray: GLint = 0, previousElements: GLint = 0
        glGetIntegerv(GLenum(GL_ARRAY_BUFFER_BINDING), &previousArray)
        glGetIntegerv(GLenum(GL_ELEMENT_ARRAY_BUFFER_BINDING), &previousElements)
        glBindBuffer(GLenum(GL_ARRAY_BUFFER), buffers.vertices)
        glBindBuffer(GLenum(GL_ELEMENT_ARRAY_BUFFER), buffers.indices)
        let position = GLuint(GLKVertexAttrib.position.rawValue)
        glEnableVertexAttribArray(position)
        glVertexAttribPointer(position, 3, GLenum(GL_FLOAT), GLboolean(GL_FALSE), 0, nil)
        glDrawElements(GLenum(GL_TRIANGLES), 36, GLenum(GL_UNSIGNED_SHORT), nil)
        glDisableVertexAttribArray(position)
        glBindBuffer(GLenum(GL_ARRAY_BUFFER), GLuint(previousArray))
        glBindBuffer(GLenum(GL_ELEMENT_ARRAY_BUFFER), GLuint(previousElements))
        #endif
    }
}

// MARK: Shaders

/// What a base effect's shaders do, and their GLSL.
struct _GLKShaderFeatures {
    var lights = [false, false, false]
    var perPixel = false
    var colorMaterial = false
    var vertexColor = false
    var twoSided = false
    /// Texture index (0 or 1) and how it's combined, in the order they're applied.
    var textures: [(index: Int, mode: GLKTextureEnvMode)] = []
    var fog: GLKFogMode?
    var reflection = false

    var lit: Bool { lights.contains(true) }

    var key: String {
        "l\(lights.map { $0 ? "1" : "0" }.joined())p\(perPixel)c\(colorMaterial)v\(vertexColor)t\(twoSided)"
            + "x\(textures.map { "\($0.index)\($0.mode.rawValue)" }.joined())f\(fog?.rawValue ?? -1)r\(reflection)"
    }

    private var lightingFunction: String {
        var body = """
        uniform vec4 u_matAmbient; uniform vec4 u_matDiffuse; uniform vec4 u_matSpecular; uniform vec4 u_matEmissive;
        uniform float u_shininess; uniform vec4 u_sceneAmbient;

        """
        for i in 0..<3 where lights[i] {
            body += """
            uniform vec4 u_lPos\(i); uniform vec3 u_lSpotDir\(i); uniform vec4 u_lAmb\(i); uniform vec4 u_lDif\(i);
            uniform vec4 u_lSpec\(i); uniform float u_lSpotExp\(i); uniform float u_lSpotCos\(i); uniform vec3 u_lAtt\(i);

            """
        }
        body += """
        vec4 glkLight(vec3 p, vec3 n, vec4 vertexColor) {
          vec4 amb = \(colorMaterial ? "vertexColor" : "u_matAmbient");
          vec4 dif = \(colorMaterial ? "vertexColor" : "u_matDiffuse");
          vec3 c = u_matEmissive.rgb + amb.rgb * u_sceneAmbient.rgb;
          vec3 L; float att; float nl; float sp;

        """
        for i in 0..<3 where lights[i] {
            body += """
              att = 1.0;
              if (u_lPos\(i).w == 0.0) { L = normalize(u_lPos\(i).xyz); } else {
                vec3 d = u_lPos\(i).xyz / u_lPos\(i).w - p; float dist = length(d); L = d / max(dist, 0.00001);
                att = 1.0 / max(u_lAtt\(i).x + u_lAtt\(i).y * dist + u_lAtt\(i).z * dist * dist, 0.00001);
                if (u_lSpotCos\(i) > -1.5) {
                  float s = dot(-L, normalize(u_lSpotDir\(i)));
                  att *= s < u_lSpotCos\(i) ? 0.0 : pow(max(s, 0.0), u_lSpotExp\(i));
                }
              }
              nl = max(dot(n, L), 0.0);
              sp = nl > 0.0 ? pow(max(dot(n, normalize(L + vec3(0.0, 0.0, 1.0))), 0.0), max(u_shininess, 0.0001)) : 0.0;
              c += att * (amb.rgb * u_lAmb\(i).rgb + nl * dif.rgb * u_lDif\(i).rgb + sp * u_matSpecular.rgb * u_lSpec\(i).rgb);

            """
        }
        body += "  return vec4(c, dif.a);\n}\n"
        return body
    }

    var vertexShader: String {
        var s = """
        attribute vec4 a_position; attribute vec3 a_normal; attribute vec4 a_color;
        attribute vec2 a_tex0; attribute vec2 a_tex1;
        uniform mat4 u_mv; uniform mat4 u_proj; uniform mat3 u_nm; uniform vec4 u_constant;
        varying vec4 v_color; varying vec2 v_tex0; varying vec2 v_tex1; varying vec3 v_eye; varying vec3 v_normal;

        """
        if lit && !perPixel { s += lightingFunction }
        s += """
        void main() {
          vec4 eye = u_mv * a_position;
          v_eye = eye.xyz;
          v_normal = normalize(u_nm * a_normal);
          v_tex0 = a_tex0; v_tex1 = a_tex1;

        """
        if lit && !perPixel {
            s += twoSided ? "  v_color = glkLight(v_eye, v_normal.z < 0.0 ? -v_normal : v_normal, a_color);\n"
                : "  v_color = glkLight(v_eye, v_normal, a_color);\n"
        } else if lit {
            s += "  v_color = a_color;\n"
        } else {
            s += vertexColor ? "  v_color = a_color;\n" : "  v_color = u_constant;\n"
        }
        s += "  gl_Position = u_proj * eye;\n}\n"
        return s
    }

    var fragmentShader: String {
        var s = """
        precision mediump float;
        varying vec4 v_color; varying vec2 v_tex0; varying vec2 v_tex1; varying vec3 v_eye; varying vec3 v_normal;
        uniform sampler2D u_tex0; uniform sampler2D u_tex1;

        """
        if fog != nil { s += "uniform vec4 u_fogColor; uniform float u_fogDensity; uniform float u_fogStart; uniform float u_fogEnd;\n" }
        if reflection { s += "uniform samplerCube u_cube; uniform mat3 u_reflMatrix;\n" }
        if lit && perPixel { s += lightingFunction }
        s += "void main() {\n"
        if lit && perPixel {
            s += "  vec3 n = normalize(v_normal);\n"
            if twoSided { s += "  if (!gl_FrontFacing) n = -n;\n" }
            s += "  vec4 c = glkLight(v_eye, n, v_color);\n"
        } else {
            s += "  vec4 c = v_color;\n"
        }
        for texture in textures {
            s += "  { vec4 t = texture2D(u_tex\(texture.index), v_tex\(texture.index));\n"
            switch texture.mode {
            case .replace: s += "    c = t; }\n"
            case .modulate: s += "    c = c * t; }\n"
            case .decal: s += "    c = vec4(mix(c.rgb, t.rgb, t.a), c.a); }\n"
            }
        }
        if reflection {
            s += "  { vec3 r = u_reflMatrix * reflect(normalize(v_eye), normalize(v_normal));\n"
            s += "    c = vec4(c.rgb * textureCube(u_cube, r).rgb, c.a); }\n"
        }
        if let fog {
            s += "  { float z = length(v_eye); float f;\n"
            switch fog {
            case .linear: s += "    f = (u_fogEnd - z) / (u_fogEnd - u_fogStart);\n"
            case .exp: s += "    f = exp(-u_fogDensity * z);\n"
            case .exp2: s += "    f = exp(-(u_fogDensity * z) * (u_fogDensity * z));\n"
            }
            s += "    c = vec4(mix(u_fogColor.rgb, c.rgb, clamp(f, 0.0, 1.0)), c.a); }\n"
        }
        s += "  gl_FragColor = c;\n}\n"
        return s
    }

    static let skyboxVertex = """
    attribute vec3 a_position;
    uniform mat4 u_mv; uniform mat4 u_proj; uniform vec3 u_center; uniform vec3 u_size;
    varying vec3 v_dir;
    void main() {
      v_dir = a_position;
      gl_Position = u_proj * u_mv * vec4(u_center + a_position * u_size, 1.0);
    }

    """

    static let skyboxFragment = """
    precision mediump float;
    uniform samplerCube u_cube;
    varying vec3 v_dir;
    void main() { gl_FragColor = textureCube(u_cube, v_dir); }

    """
}

// MARK: Programs

/// An effect's linked programs, by feature combination, for the context they were made in.
final class _GLKProgramCache {
    private var programs: [String: _GLKProgram] = [:]
    #if os(Android)
    private var context: EGLContext?
    #endif

    func program(for key: String, vertex: String, fragment: String) -> _GLKProgram? {
        #if os(Android)
        guard let current = eglGetCurrentContext() else { return nil }
        if context != current {
            programs.removeAll()
            context = current
        }
        if let program = programs[key] { return program }
        guard let program = _GLKProgram(vertex: vertex, fragment: fragment) else { return nil }
        programs[key] = program
        return program
        #else
        return nil
        #endif
    }
}

/// A linked program and its uniforms' locations.
final class _GLKProgram {
    let name: GLuint
    private var locations: [String: GLint] = [:]

    init?(vertex: String, fragment: String) {
        #if os(Android)
        func compile(_ type: Int32, _ source: String) -> GLuint? {
            let shader = glCreateShader(GLenum(type))
            source.withCString { text in
                var pointer: UnsafePointer<GLchar>? = text
                glShaderSource(shader, 1, &pointer, nil)
            }
            glCompileShader(shader)
            var ok: GLint = 0
            glGetShaderiv(shader, GLenum(GL_COMPILE_STATUS), &ok)
            if ok == 0 {
                glDeleteShader(shader)
                return nil
            }
            return shader
        }
        guard let vs = compile(GL_VERTEX_SHADER, vertex), let fs = compile(GL_FRAGMENT_SHADER, fragment) else { return nil }
        let program = glCreateProgram()
        glAttachShader(program, vs)
        glAttachShader(program, fs)
        for (attribute, index) in [("a_position", GLKVertexAttrib.position), ("a_normal", .normal), ("a_color", .color),
                                   ("a_tex0", .texCoord0), ("a_tex1", .texCoord1)] {
            glBindAttribLocation(program, GLuint(index.rawValue), attribute)
        }
        glLinkProgram(program)
        glDeleteShader(vs)
        glDeleteShader(fs)
        var linked: GLint = 0
        glGetProgramiv(program, GLenum(GL_LINK_STATUS), &linked)
        guard linked != 0 else {
            glDeleteProgram(program)
            return nil
        }
        name = program
        #else
        return nil
        #endif
    }

    func use() {
        #if os(Android)
        glUseProgram(name)
        #endif
    }

    private func location(_ uniform: String) -> GLint {
        if let known = locations[uniform] { return known }
        #if os(Android)
        let found = glGetUniformLocation(name, uniform)
        #else
        let found: GLint = -1
        #endif
        locations[uniform] = found
        return found
    }

    func set(_ uniform: String, _ value: GLfloat) {
        #if os(Android)
        let at = location(uniform)
        if at >= 0 { glUniform1f(at, value) }
        #endif
    }

    func set(_ uniform: String, _ value: GLKVector3) {
        #if os(Android)
        let at = location(uniform)
        if at >= 0 { glUniform3f(at, value.x, value.y, value.z) }
        #endif
    }

    func set(_ uniform: String, _ value: GLKVector4) {
        #if os(Android)
        let at = location(uniform)
        if at >= 0 { glUniform4f(at, value.x, value.y, value.z, value.w) }
        #endif
    }

    func set(_ uniform: String, _ value: GLKMatrix3) {
        #if os(Android)
        let at = location(uniform)
        guard at >= 0 else { return }
        var m = value.m
        withUnsafeBytes(of: &m) { glUniformMatrix3fv(at, 1, GLboolean(GL_FALSE), $0.bindMemory(to: GLfloat.self).baseAddress) }
        #endif
    }

    func set(_ uniform: String, _ value: GLKMatrix4) {
        #if os(Android)
        let at = location(uniform)
        guard at >= 0 else { return }
        var m = value.m
        withUnsafeBytes(of: &m) { glUniformMatrix4fv(at, 1, GLboolean(GL_FALSE), $0.bindMemory(to: GLfloat.self).baseAddress) }
        #endif
    }

    /// Binds a texture to a unit and points the sampler at it.
    func bindTexture(_ uniform: String, unit: GLint, target: GLenum, name texture: GLuint) {
        #if os(Android)
        glActiveTexture(GLenum(GL_TEXTURE0) + GLenum(unit))
        glBindTexture(target, texture)
        let at = location(uniform)
        if at >= 0 { glUniform1i(at, unit) }
        glActiveTexture(GLenum(GL_TEXTURE0))
        #endif
    }
}

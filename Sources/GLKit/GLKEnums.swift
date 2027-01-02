import OpenGLES

// GLKit's enums over GL's scalar types, with iOS's raw values.

public enum GLKViewDrawableColorFormat: GLint, Sendable {
    case RGBA8888 = 0
    case RGB565 = 1
    case SRGBA8888 = 2
}

public enum GLKViewDrawableDepthFormat: GLint, Sendable {
    case formatNone = 0
    case format16 = 1
    case format24 = 2
}

public enum GLKViewDrawableStencilFormat: GLint, Sendable {
    case formatNone = 0
    case format8 = 1
}

public enum GLKViewDrawableMultisample: GLint, Sendable {
    case multisampleNone = 0
    case multisample4X = 1
}

public enum GLKTextureInfoAlphaState: GLint, Sendable {
    case none = 0
    case nonPremultiplied = 1
    case premultiplied = 2
}

public enum GLKTextureInfoOrigin: GLint, Sendable {
    case unknown = 0
    case topLeft = 1
    case bottomLeft = 2
}

/// A texture's target: `GL_TEXTURE_2D` or `GL_TEXTURE_CUBE_MAP`.
public enum GLKTextureTarget: GLenum, Sendable {
    case target2D = 0x0DE1
    case targetCubeMap = 0x8513
    case targetCt = 2
}

public enum GLKTextureEnvMode: GLint, Sendable {
    case replace = 0
    case modulate = 1
    case decal = 2
}

public enum GLKFogMode: GLint, Sendable {
    case exp = 0
    case exp2 = 1
    case linear = 2
}

public enum GLKLightingType: GLint, Sendable {
    case perVertex = 0
    case perPixel = 1
}

/// The vertex attribute indexes GLKit's effects read: bind a program's attributes to them.
public enum GLKVertexAttrib: GLint, Sendable {
    case position = 0
    case normal = 1
    case color = 2
    case texCoord0 = 3
    case texCoord1 = 4
}

// The texture loader's option keys and errors' domain and keys, with iOS's values.
public let GLKTextureLoaderApplyPremultiplication = "GLKTextureLoaderApplyPremultiplication"
public let GLKTextureLoaderGenerateMipmaps = "GLKTextureLoaderGenerateMipmaps"
public let GLKTextureLoaderOriginBottomLeft = "GLKTextureLoaderOriginBottomLeft"
public let GLKTextureLoaderGrayscaleAsAlpha = "GLKTextureLoaderGrayscaleAsAlpha"
public let GLKTextureLoaderSRGB = "GLKTextureLoaderSRGB"
public let GLKTextureLoaderErrorDomain = "GLKTextureLoaderErrorDomain"
public let GLKTextureLoaderErrorKey = "GLKTextureLoaderErrorKey"
public let GLKTextureLoaderGLErrorKey = "GLKTextureLoaderGLErrorKey"

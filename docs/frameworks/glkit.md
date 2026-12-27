[AndroidKit](../../README.md) / [Other frameworks](README.md)

# GLKit

`import GLKit` gives GLKit's math, which is plain Swift and works the same on Android: `GLKVector2`, `GLKVector3`,
`GLKVector4`, `GLKMatrix2`, `GLKMatrix3`, `GLKMatrix4` and `GLKQuaternion` with their named fields (`x`, `r`, `s`,
`m00`, `m30`, ...) over the same storage (`v`, `m`, `q`), and all their functions: arithmetic, dot and cross
products, normalizing, interpolation, matrices made from rows, columns, quaternions, rotations, scales, translations,
perspective, frustum, orthographic and look-at projections, inverses, products with vectors and vector arrays,
`GLKMathProject` and `GLKMathUnproject`, `GLKQuaternionSlerp`, the `NSStringFromGLK...` descriptions,
`GLKMathDegreesToRadians` and `GLKMathRadiansToDegrees`. `GLKMatrixStack` (`GLKMatrixStackCreate`, push, pop,
load, multiply, translate, scale, rotate and the inverse and normal matrices of the top) builds transforms for a
scene's hierarchy. Matrices are column-major, as on iOS.

<details>
<summary>More about GLKit</summary>

It also draws with OpenGL ES, on the `OpenGLES` module, which GLKit re-exports as on iOS. `EAGLContext(api:)` and
`EAGLContext(api:sharegroup:)` make an EGL context (`.openGLES2` or `.openGLES3`; contexts in one `EAGLSharegroup`
share textures and buffers), `EAGLContext.setCurrent(_:)` makes it current on the thread, and the `gl...` calls and
`GL_...` constants are the NDK's OpenGL ES 3.0 ones. `GLKView` draws into its own framebuffer in the context
(the color, depth, stencil and 4x multisample formats it's asked for), calls `draw(_:)` or its delegate's
`glkView(_:drawIn:)` with the framebuffer bound, and shows the result in a `TextureView` that AndroidKit keeps
over the view on screen, as it does a web view or a video ([GLSurfaceBridge.java](../../Android/java/com/soumyamahunt/androidkit/GLSurfaceBridge.java)).
`display()`, `setNeedsDisplay()` (when `enableSetNeedsDisplay` is on), `bindDrawable()`, `deleteDrawable()`,
`drawableWidth` and `drawableHeight` (in pixels, by `contentScaleFactor`) and `snapshot` (the drawing read back as a
`UIImage`) work as on iOS. `GLKViewController` makes a `GLKView` its view and its delegate, and while it's on screen
runs a `CADisplayLink` at `framesPerSecond` (`preferredFramesPerSecond` rounded to a divisor of the screen's rate):
each frame calls its delegate's `glkViewControllerUpdate(_:)` (or the subclass's `update()`) and then displays the
view, with `isPaused`, `framesDisplayed`, the `timeSince...` intervals and `pauseOnWillResignActive` and
`resumeOnDidBecomeActive`. `GLKTextureLoader` loads files, URLs, asset names, data and `CGImage`s (and six faces as a
cube map) into 2D textures in the current context, or in a sharegroup's with the completion-handler and async
calls, with the `GLKTextureLoaderGenerateMipmaps`, `GLKTextureLoaderOriginBottomLeft`,
`GLKTextureLoaderApplyPremultiplication` and `GLKTextureLoaderSRGB` options, and `GLKTextureInfo` describes the
result.

The effects draw OpenGL ES 1's fixed-function look with shaders AndroidKit writes. `GLKBaseEffect`'s
`prepareToDraw()` makes the program for what's switched on current in the current context and sets its uniforms:
`transform` (model-view, projection and the derived normal matrix), up to three lights (`light0`...`light2`:
directional, point and spot lights with attenuation, each placed by its own `transform`), lit per vertex or per pixel
(`lightingType`), `material` or the vertex color (`colorMaterialEnabled`), `lightModelAmbientColor`,
`lightModelTwoSided`, the constant or vertex color when unlit (`useConstantColor`, `constantColor`), the two 2D
textures (`texture2d0`, `texture2d1`, in `textureOrder`, each replacing, modulating or decaling) and `fog` (exp, exp2
or linear). Draw with the vertex attributes at the `GLKVertexAttrib` indexes (position, normal, color, tex coord 0
and 1). `GLKReflectionMapEffect` adds a cube map (`textureCubeMap`, turned by `matrix`) reflected about the normal,
and `GLKSkyboxEffect` draws a cube map around `center` at `xSize`, `ySize` and `zSize` with its own vertex buffers
(`draw()` after `prepareToDraw()`).

</details>

<details>
<summary>Limits (7 items)</summary>

- **The view is drawn over UIKit, not in it.** A `GLKView`'s drawing is a separate Android view placed over the
  UIKit window where the `GLKView` is, like a web view: UIKit views on top of it are hidden under it, it isn't
  clipped by a scroll view or rounded corners, it doesn't take part in `CALayer` transforms, opacity or animations,
  and touches go to UIKit below it as usual. It's only there while the view is in a window, visible and not hidden.
  On Linux hosts there's no OpenGL ES: contexts are made with nothing behind them, nothing is drawn, the texture
  loader throws `invalidEAGLContext`, and `snapshot` is a transparent image of the view's size.
- **No OpenGL ES 1.** `EAGLContext(api: .openGLES1)` returns nil (Android's EGL may not have a fixed-function
  context, and iOS's `ES1` calls aren't in the module). The calls are OpenGL ES 3.0's: Apple's extensions
  (`glRenderbufferStorage` with an `EAGLDrawable`, `CAEAGLLayer`, `presentRenderbuffer(_:)`, `APPLE_` calls) aren't
  there, as `GLKView` makes and shows its framebuffer itself.
- **The effects are shaders, not ES 1's pipeline.** Each combination of features compiles its own GLSL ES 1.00
  program the first time it's prepared, kept per EGL context, so the first draw of a new combination takes longer.
  Their colors follow ES 1's equations but needn't match iOS to the bit (lighting is in floats, per vertex or per
  pixel as asked). `prepareToDraw()` does nothing when no context is current (and on Linux hosts). An effect
  binds its own program and textures: units 0 and up for the textures it uses, in order, then the cube map. The
  skybox draws with vertex attribute 0, which it leaves disabled, restores the buffer bindings, and makes its cube's
  buffers in the context of its first `draw()`, so draw each skybox in one context (or contexts of one sharegroup). The ModelIO meshes (`GLKMesh`, `GLKMeshBuffer`, `GLKMeshBufferAllocator`, `GLKSubmesh`,
  `GLKVertexAttributeParametersFromModelIO` and the ModelIO types they take) are unavailable on Android, as there's no
  ModelIO: using them is a compile error that says so.
- **Texture loading** decodes with `UIImage`, so it reads the formats Android decodes (PNG, JPEG, WebP and the
  others, but no PVRTC or KTX files). `GLKTextureLoaderGrayscaleAsAlpha` is ignored, every texture is RGBA, and the textures are
  unpremultiplied unless `GLKTextureLoaderApplyPremultiplication` is on. The sharegroup calls load on the main
  thread, then call the handler on the queue given (the main queue for nil).
- **The math types are Swift structs**, not imported C unions: the named fields are computed properties over the
  tuple storage, and the types have no other initializers than `init()` and the storage one (`init(v:)`,
  `init(m:)`, `init(q:)`, and `GLKMatrix2`'s `init(m2:)`). They're not SIMD-accelerated.
- **`GLKMatrixStack` is a Swift class**, not a Core Foundation type: `GLKMatrixStackCreate` ignores the allocator
  and returns it retained, as on iOS (`takeRetainedValue()` it), and `GLKMatrixStackGetTypeID()` is AndroidKit's
  own number.
- **The `NSStringFromGLK...` descriptions** print the components with `%f` in braces, a matrix by columns
  (`{{m00, m01}, {m10, m11}}`); they aren't guaranteed to match iOS's text.

</details>

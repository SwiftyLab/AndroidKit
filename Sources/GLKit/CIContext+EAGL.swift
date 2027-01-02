import CoreImage
import OpenGLES

// Core Image's OpenGL ES contexts. On iOS they're Core Image's own API; here they're in GLKit, which brings both Core
// Image (through UIKit) and OpenGLES, so that Core Image doesn't depend on OpenGLES.

extension CIContext {
    /// A context for an OpenGL ES context. Rendering stays on the CPU, so this is `init(options:)`: put the rendered
    /// `CGImage` into the GL context with `GLKTextureLoader`.
    public convenience init(eaglContext: EAGLContext) { self.init(options: nil) }

    /// A context for an OpenGL ES context, with options. Rendering stays on the CPU, as for `init(eaglContext:)`.
    public convenience init(eaglContext: EAGLContext, options: [CIContextOption: Any]? = nil) {
        self.init(options: options)
    }
}

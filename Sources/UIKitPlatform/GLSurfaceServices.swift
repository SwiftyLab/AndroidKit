// The surfaces GLKit's views draw OpenGL ES into. AndroidKit draws UIKit into the activity's one surface, so a
// GLKView's drawing goes to an Android `TextureView` in a panel window over UIKit's window, kept at the view's
// frame as web views and video players are. On Android, AndroidKit's `GLSurfaceBridge` Java helper provides them
// (AndroidJNIServices' `JNIGLSurfaces`); without it, or in tests, a GLKView still draws into its own framebuffer
// (for `snapshot`) but shows nothing.

import Foundation

/// A `TextureView` in a panel window over UIKit's window, at a frame UIKit keeps it at. It starts hidden, and takes
/// no touches: they reach UIKit's views under it.
public protocol GLSurfaceHandle: AnyObject {
    /// The frame in the window's pixels.
    func setFrame(x: Int, y: Int, width: Int, height: Int)
    func setVisible(_ visible: Bool)
    /// Called on the main thread with the surface's `ANativeWindow` once it exists, and with nil just before it
    /// goes away (when the view leaves the screen): the window stays valid until that call returns.
    var onSurface: ((UnsafeMutableRawPointer?) -> Void)? { get set }
    /// Called on the main thread when the surface's size in pixels changes.
    var onResize: ((Int, Int) -> Void)? { get set }
    /// Removes the view and releases its surface (calling `onSurface(nil)` first if it had one).
    func destroy()
}

/// Makes the surfaces, on the main thread.
public protocol GLSurfaceServices: AnyObject {
    /// A new surface, or nil without the Java helper.
    func makeSurface() -> (any GLSurfaceHandle)?
}

/// A platform with GL surfaces. `NDKPlatform` adopts it.
public protocol GLSurfaceServicesProviding: AnyObject {
    var glSurfaceServices: (any GLSurfaceServices)? { get }
}

/// Surfaces that take precedence over the platform's, e.g. fakes in tests.
public enum GLSurfaceServicesOverride {
    nonisolated(unsafe) public static var surfaces: (any GLSurfaceServices)?
}

/// Where GLKit finds the surfaces.
public enum GLSurfacePlatform {
    public static var current: (any GLSurfaceServices)? {
        GLSurfaceServicesOverride.surfaces ?? (Platforms.current as? any GLSurfaceServicesProviding)?.glSurfaceServices
    }
}

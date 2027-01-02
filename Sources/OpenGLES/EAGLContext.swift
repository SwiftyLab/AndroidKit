import Foundation
#if os(Android)
import CGLES
#endif

/// The OpenGL ES version a context renders with.
public enum EAGLRenderingAPI: UInt, Sendable {
    /// OpenGL ES 1.1's fixed-function pipeline. Android has it, but AndroidKit links only OpenGL ES 2 and 3's calls,
    /// so making a context with it fails (`EAGLContext(api:)` returns nil), as on an iOS device without the API.
    case openGLES1 = 1
    case openGLES2 = 2
    case openGLES3 = 3
}

/// The contexts that share textures, buffers, programs and the other GL objects.
open class EAGLSharegroup: NSObject {
    open var debugLabel: String?
    #if os(Android)
    /// The group's first context, the one later contexts share with.
    weak var _first: EAGLContext?
    #endif

    public override init() { super.init() }
}

/// A rendering context: the GL state and the objects it owns, made current on a thread to issue GL calls.
///
/// On Android it's an EGL context on the default display, with a 1x1 pixel-buffer surface so it can be made current
/// without a view; GLKit's views draw into their own framebuffers and show them in their window surfaces. Elsewhere
/// (Linux, for host tests) there is no GL: contexts are made, and can be made current, but nothing renders.
open class EAGLContext: NSObject {
    /// The version it renders with.
    open private(set) var api: EAGLRenderingAPI
    /// The group it shares GL objects with.
    open private(set) var sharegroup: EAGLSharegroup
    open var debugLabel: String?
    /// Kept for the API: EGL contexts have no multithreaded mode, and GL calls run on the calling thread.
    open var isMultiThreaded = false

    #if os(Android)
    /// The EGL context and its pixel-buffer surface.
    @_spi(AndroidKit) public private(set) var _eglContext: EGLContext?
    private var _pbuffer: EGLSurface?
    /// The surface the context was last made current with (its pixel buffer, or a view's window surface).
    @_spi(AndroidKit) public private(set) var _boundSurface: EGLSurface?
    #endif

    public convenience init?(api: EAGLRenderingAPI) {
        self.init(api: api, sharegroup: EAGLSharegroup())
    }

    public init?(api: EAGLRenderingAPI, sharegroup: EAGLSharegroup) {
        guard api != .openGLES1 else { return nil }
        self.api = api
        self.sharegroup = sharegroup
        super.init()
        #if os(Android)
        guard let display = _EGL.display, let config = _EGL.config(api: api) else { return nil }
        let share = sharegroup._first?._eglContext
        let attributes: [EGLint] = [EGLint(EGL_CONTEXT_CLIENT_VERSION), EGLint(api.rawValue), EGLint(EGL_NONE)]
        guard let made = eglCreateContext(display, config, share, attributes) else {
            _EGL.log("eglCreateContext")
            return nil
        }
        _eglContext = made
        let pbufferAttributes: [EGLint] = [EGLint(EGL_WIDTH), 1, EGLint(EGL_HEIGHT), 1, EGLint(EGL_NONE)]
        _pbuffer = eglCreatePbufferSurface(display, config, pbufferAttributes)
        if sharegroup._first == nil { sharegroup._first = self }
        #endif
    }

    deinit {
        #if os(Android)
        guard let display = _EGL.display else { return }
        if eglGetCurrentContext() == _eglContext {
            eglMakeCurrent(display, nil, nil, nil)
        }
        if let _pbuffer { eglDestroySurface(display, _pbuffer) }
        if let _eglContext { eglDestroyContext(display, _eglContext) }
        #endif
    }

    // MARK: The current context

    private static let currentKey = "AndroidKit.EAGLContext.current"

    /// Makes the context current on the calling thread (nil: none). False when it couldn't be.
    @discardableResult
    open class func setCurrent(_ context: EAGLContext?) -> Bool {
        #if os(Android)
        if let context {
            guard context._makeCurrent(surface: nil) else { return false }
        } else if let display = _EGL.display {
            eglMakeCurrent(display, nil, nil, nil)
        }
        #endif
        _setCurrentObject(context)
        return true
    }

    /// The context current on the calling thread.
    open class func current() -> EAGLContext? {
        Thread.current.threadDictionary[currentKey] as? EAGLContext
    }

    private static func _setCurrentObject(_ context: EAGLContext?) {
        Thread.current.threadDictionary[currentKey] = context
    }

    #if os(Android)
    /// Makes the context current on the calling thread with a window surface (GLKView's), or with its own pixel
    /// buffer when `surface` is nil, and records it as the thread's current context.
    @_spi(AndroidKit) @discardableResult public func _makeCurrent(surface: EGLSurface?) -> Bool {
        guard let display = _EGL.display, let _eglContext else { return false }
        let target = surface ?? _pbuffer
        if eglGetCurrentContext() == _eglContext, eglGetCurrentSurface(EGLint(EGL_DRAW)) == target {
            EAGLContext._setCurrentObject(self)
            return true
        }
        guard eglMakeCurrent(display, target, target, _eglContext) == EGLBoolean(EGL_TRUE) else {
            _EGL.log("eglMakeCurrent")
            return false
        }
        _boundSurface = target
        EAGLContext._setCurrentObject(self)
        return true
    }

    /// A window surface for an `ANativeWindow`, with the context's configuration.
    @_spi(AndroidKit) public func _makeWindowSurface(_ window: UnsafeMutableRawPointer) -> EGLSurface? {
        guard let display = _EGL.display, let config = _EGL.config(api: api) else { return nil }
        let made = eglCreateWindowSurface(display, config, OpaquePointer(window), nil)
        if made == nil { _EGL.log("eglCreateWindowSurface") }
        return made
    }

    /// Destroys a window surface `_makeWindowSurface` made, unbinding it first if it's current.
    @_spi(AndroidKit) public func _destroyWindowSurface(_ surface: EGLSurface) {
        guard let display = _EGL.display else { return }
        if eglGetCurrentSurface(EGLint(EGL_DRAW)) == surface {
            _ = _makeCurrent(surface: nil)
        }
        if _boundSurface == surface { _boundSurface = nil }
        eglDestroySurface(display, surface)
    }

    /// Shows what was drawn into a window surface.
    @_spi(AndroidKit) @discardableResult public func _present(_ surface: EGLSurface) -> Bool {
        guard let display = _EGL.display else { return false }
        return eglSwapBuffers(display, surface) == EGLBoolean(EGL_TRUE)
    }

    /// A window surface's size in pixels.
    @_spi(AndroidKit) public func _size(of surface: EGLSurface) -> (width: Int, height: Int) {
        guard let display = _EGL.display else { return (0, 0) }
        var w: EGLint = 0, h: EGLint = 0
        eglQuerySurface(display, surface, EGLint(EGL_WIDTH), &w)
        eglQuerySurface(display, surface, EGLint(EGL_HEIGHT), &h)
        return (Int(w), Int(h))
    }
    #endif
}

/// The EAGL version: 3.0, the OpenGL ES version AndroidKit's contexts reach.
public func EAGLGetVersion(_ major: UnsafeMutablePointer<UInt32>!, _ minor: UnsafeMutablePointer<UInt32>!) {
    major?.pointee = 3
    minor?.pointee = 0
}

#if os(Android)
/// EGL's display and the configurations contexts and their surfaces share: 8-bit RGBA, no depth or stencil (GLKit's
/// views keep those in their own framebuffers), for windows and pixel buffers.
enum _EGL {
    nonisolated(unsafe) static let display: EGLDisplay? = {
        guard let display = eglGetDisplay(nil), eglInitialize(display, nil, nil) == EGLBoolean(EGL_TRUE) else {
            log("eglInitialize")
            return nil
        }
        return display
    }()

    nonisolated(unsafe) private static var configs: [UInt: EGLConfig] = [:]
    private static let lock = NSLock()

    static func config(api: EAGLRenderingAPI) -> EGLConfig? {
        lock.lock(); defer { lock.unlock() }
        if let made = configs[api.rawValue] { return made }
        guard let display else { return nil }
        let renderable = api == .openGLES3 ? EGL_OPENGL_ES3_BIT : EGL_OPENGL_ES2_BIT
        let attributes: [EGLint] = [
            EGLint(EGL_RENDERABLE_TYPE), EGLint(renderable),
            EGLint(EGL_SURFACE_TYPE), EGLint(EGL_WINDOW_BIT | EGL_PBUFFER_BIT),
            EGLint(EGL_RED_SIZE), 8, EGLint(EGL_GREEN_SIZE), 8, EGLint(EGL_BLUE_SIZE), 8, EGLint(EGL_ALPHA_SIZE), 8,
            EGLint(EGL_NONE),
        ]
        var count: EGLint = 0
        guard eglChooseConfig(display, attributes, nil, 0, &count) == EGLBoolean(EGL_TRUE), count > 0 else {
            log("eglChooseConfig")
            return nil
        }
        var found = [EGLConfig?](repeating: nil, count: Int(count))
        let capacity = count
        eglChooseConfig(display, attributes, &found, capacity, &count)
        // The smallest config with exactly 8 bits a channel: the list is sorted with deeper buffers first.
        func value(_ config: EGLConfig, _ attribute: Int32) -> EGLint {
            var v: EGLint = 0
            eglGetConfigAttrib(display, config, EGLint(attribute), &v)
            return v
        }
        let candidates = found.prefix(Int(count)).compactMap { $0 }
        let exact = candidates.first {
            value($0, EGL_RED_SIZE) == 8 && value($0, EGL_GREEN_SIZE) == 8 && value($0, EGL_BLUE_SIZE) == 8 && value($0, EGL_ALPHA_SIZE) == 8
        }
        guard let chosen = exact ?? candidates.first else { return nil }
        configs[api.rawValue] = chosen
        return chosen
    }

    static func log(_ call: String) {
        let error = eglGetError()
        FileHandle.standardError.write(Data("OpenGLES: \(call) failed (EGL error 0x\(String(error, radix: 16)))\n".utf8))
    }
}
#endif

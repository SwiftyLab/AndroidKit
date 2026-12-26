import Foundation
@_spi(AndroidKit) import OpenGLES
import UIKit
import UIKitPlatform
#if os(Android)
import CGLES
import Rasterizer
#endif

/// What draws a GLKView's contents.
@preconcurrency @MainActor public protocol GLKViewDelegate: NSObjectProtocol {
    /// Draws with OpenGL ES into the view's framebuffer, which is bound, with the view's context current.
    func glkView(_ view: GLKView, drawIn rect: CGRect)
}

/// A view that draws with OpenGL ES: its framebuffer (color, and the depth and stencil buffers it's asked for) is
/// drawn into by `draw(_:)` or the delegate's `glkView(_:drawIn:)`, with its context current, whenever it displays.
///
/// AndroidKit draws UIKit into one surface, so the drawing is shown in an Android `TextureView` in a panel window
/// kept over the view's frame (as web views and videos are): it's shown while the view is in a window, not hidden or
/// transparent, and not covered by a presented view controller, and it's always above UIKit's drawing. Touches
/// reach the view as usual. Without AndroidKit's `GLSurfaceBridge` in the APK, or off Android, the view still
/// draws into its framebuffer (`snapshot` works on Android) but shows nothing.
@preconcurrency @MainActor open class GLKView: UIView {
    /// Draws the contents when the view has no `draw(_:)` override.
    open weak var delegate: (any GLKViewDelegate)?

    /// The context the view draws with. Setting another one deletes the framebuffer, which the next display makes
    /// again in the new context.
    open var context: EAGLContext! {
        didSet {
            guard oldValue !== context else { return }
            _releaseGL(context: oldValue)
            if _surface == nil { _attachSurfaceIfNeeded() } else { _surfaceChanged(_window) }
            setNeedsDisplay()
        }
    }

    open var drawableColorFormat: GLKViewDrawableColorFormat = .RGBA8888 { didSet { if oldValue != drawableColorFormat { deleteDrawable() } } }
    open var drawableDepthFormat: GLKViewDrawableDepthFormat = .formatNone { didSet { if oldValue != drawableDepthFormat { deleteDrawable() } } }
    open var drawableStencilFormat: GLKViewDrawableStencilFormat = .formatNone { didSet { if oldValue != drawableStencilFormat { deleteDrawable() } } }
    open var drawableMultisample: GLKViewDrawableMultisample = .multisampleNone { didSet { if oldValue != drawableMultisample { deleteDrawable() } } }

    /// Whether `setNeedsDisplay()` (and a change of size or of surface) makes the view display at the next frame.
    /// When false, the view displays only when `display()` is called (GLKViewController does, every frame).
    open var enableSetNeedsDisplay = true

    /// The framebuffer's width in pixels: the bounds in points times `contentScaleFactor`.
    open var drawableWidth: Int { Int((bounds.width * contentScaleFactor).rounded()) }
    /// The framebuffer's height in pixels.
    open var drawableHeight: Int { Int((bounds.height * contentScaleFactor).rounded()) }

    private var _surface: (any GLSurfaceHandle)?
    private var _window: UnsafeMutableRawPointer?
    private var _placementTimer: DispatchSourceTimer?
    private var _lastFrame: (Int, Int, Int, Int)?
    private var _lastVisible: Bool?
    private var _lastSize: CGSize = .zero
    #if os(Android)
    private var _gl = _GLKFramebuffers()
    private var _windowSurface: EGLSurface?
    #endif

    public init(frame: CGRect, context: EAGLContext) {
        self.context = context
        super.init(frame: frame)
        _setUp()
    }

    public override init(frame: CGRect) {
        super.init(frame: frame)
        _setUp()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        _setUp()
    }

    private func _setUp() {
        contentScaleFactor = UIScreen.main.scale
    }

    deinit {
        _placementTimer?.cancel()
        let surface = _surface
        #if os(Android)
        let gl = _gl, windowSurface = _windowSurface, context = context
        #endif
        let cleanUp = {
            #if os(Android)
            if let context {
                if let windowSurface { context._destroyWindowSurface(windowSurface) }
                _GLKFramebuffers.delete(gl, in: context)
            }
            #endif
            surface?.destroy()
        }
        if Thread.isMainThread { cleanUp() } else {
            nonisolated(unsafe) let work = cleanUp
            DispatchQueue.main.async { work() }
        }
    }

    // MARK: Drawing

    /// Draws the contents; the default calls the delegate's `glkView(_:drawIn:)`. Override it instead of setting a
    /// delegate. Called by `display()`, with the framebuffer bound and the context current: draw with OpenGL ES,
    /// not Core Graphics.
    open override func draw(_ rect: CGRect) {
        delegate?.glkView(self, drawIn: rect)
    }

    /// Draws now: makes the context current, binds the framebuffer, calls `draw(_:)`, and shows the result.
    open func display() {
        guard context != nil, drawableWidth > 0, drawableHeight > 0 else { return }
        #if os(Android)
        guard context._makeCurrent(surface: _windowSurface) else { return }
        bindDrawable()
        draw(bounds)
        _present()
        #else
        draw(bounds)
        #endif
    }

    /// Binds the framebuffer for drawing, making it first if needed, and sets the viewport to fill it.
    open func bindDrawable() {
        #if os(Android)
        guard context != nil, drawableWidth > 0, drawableHeight > 0 else { return }
        _gl.ensure(width: drawableWidth, height: drawableHeight, color: drawableColorFormat, depth: drawableDepthFormat,
                   stencil: drawableStencilFormat, multisample: drawableMultisample)
        glBindFramebuffer(GLenum(GL_FRAMEBUFFER), _gl.drawFramebuffer)
        glViewport(0, 0, GLsizei(_gl.width), GLsizei(_gl.height))
        #endif
    }

    /// Deletes the framebuffer and its buffers; the next display or `bindDrawable()` makes them again.
    open func deleteDrawable() {
        #if os(Android)
        guard let context, _gl.drawFramebuffer != 0 else { return }
        _GLKFramebuffers.delete(_gl, in: context)
        _gl = _GLKFramebuffers()
        #endif
    }

    /// The view's contents drawn now, as an image of `drawableWidth` by `drawableHeight` pixels at the view's scale.
    /// Off Android, where nothing renders, it's a transparent image of that size.
    open var snapshot: UIImage {
        let width = drawableWidth, height = drawableHeight
        guard width > 0, height > 0 else { return UIImage() }
        #if os(Android)
        if context != nil, context._makeCurrent(surface: _windowSurface) {
            bindDrawable()
            draw(bounds)
            if let image = _gl.readPixels() {
                _present()
                return UIImage(cgImage: image, scale: contentScaleFactor, orientation: .up)
            }
        }
        #endif
        let format = UIGraphicsImageRendererFormat()
        format.scale = contentScaleFactor
        return UIGraphicsImageRenderer(size: bounds.size, format: format).image { _ in }
    }

    #if os(Android)
    /// Resolves the multisampled framebuffer and copies it into the window surface, if there is one.
    private func _present() {
        _gl.resolve()
        guard let _windowSurface, let context else { return }
        let size = context._size(of: _windowSurface)
        guard size.width > 0, size.height > 0 else { return }
        glBindFramebuffer(GLenum(GL_READ_FRAMEBUFFER), _gl.readFramebuffer)
        glBindFramebuffer(GLenum(GL_DRAW_FRAMEBUFFER), 0)
        let same = size.width == _gl.width && size.height == _gl.height
        glBlitFramebuffer(0, 0, GLint(_gl.width), GLint(_gl.height), 0, 0, GLint(size.width), GLint(size.height),
                          GLbitfield(GL_COLOR_BUFFER_BIT), GLenum(same ? GL_NEAREST : GL_LINEAR))
        context._present(_windowSurface)
        glBindFramebuffer(GLenum(GL_FRAMEBUFFER), _gl.drawFramebuffer)
    }
    #endif

    /// The framebuffer and window surface made in `old`, released in it.
    private func _releaseGL(context old: EAGLContext?) {
        #if os(Android)
        guard let old else { return }
        if let _windowSurface { old._destroyWindowSurface(_windowSurface) }
        _windowSurface = nil
        _GLKFramebuffers.delete(_gl, in: old)
        _gl = _GLKFramebuffers()
        #endif
    }

    // MARK: Displaying with UIKit

    /// UIKit's display pass: the view displays (through OpenGL ES, never Core Graphics) when it was asked to.
    open override func display(_ layer: CALayer) {
        guard layer === self.layer else { return super.display(layer) }
        display()
    }

    open override func setNeedsDisplay() {
        guard enableSetNeedsDisplay else { return }
        super.setNeedsDisplay()
    }

    open override func setNeedsDisplay(_ rect: CGRect) {
        guard enableSetNeedsDisplay else { return }
        super.setNeedsDisplay(rect)
    }

    open override func layoutSubviews() {
        super.layoutSubviews()
        if bounds.size != _lastSize {
            _lastSize = bounds.size
            setNeedsDisplay()
        }
        _syncPlacement()
    }

    open override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            _attachSurfaceIfNeeded()
            _startTracking()
        } else {
            _placementTimer?.cancel()
            _placementTimer = nil
        }
        _syncPlacement()
    }

    // MARK: The Android surface

    private func _attachSurfaceIfNeeded() {
        guard _surface == nil, context != nil, window != nil, let made = GLSurfacePlatform.current?.makeSurface() else { return }
        _surface = made
        _lastFrame = nil
        _lastVisible = nil
        made.onSurface = { [weak self] window in
            MainActor.assumeIsolated { self?._surfaceChanged(window) }
        }
        made.onResize = { [weak self] _, _ in
            MainActor.assumeIsolated { self?.setNeedsDisplay() }
        }
    }

    private func _surfaceChanged(_ window: UnsafeMutableRawPointer?) {
        #if os(Android)
        if let _windowSurface, let context { context._destroyWindowSurface(_windowSurface) }
        _windowSurface = nil
        if let window, let context { _windowSurface = context._makeWindowSurface(window) }
        #endif
        _window = window
        if window != nil { setNeedsDisplay() }
    }

    private func _startTracking() {
        guard _placementTimer == nil else { return }
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now(), repeating: .milliseconds(50))
        timer.setEventHandler { [weak self] in MainActor.assumeIsolated { self?._syncPlacement() } }
        timer.resume()
        _placementTimer = timer
    }

    /// Whether the view can be seen: in a window, not hidden or transparent up the tree, and not under a presented
    /// view controller.
    var _isShown: Bool {
        guard let window, !isHidden, alpha > 0.01 else { return false }
        var v: UIView? = superview
        while let ancestor = v {
            if ancestor.isHidden || ancestor.alpha <= 0.01 { return false }
            v = ancestor.superview
        }
        var top = window.rootViewController
        while let presented = top?.presentedViewController, !presented.isBeingDismissed { top = presented }
        if let top, top !== window.rootViewController, let topView = top.viewIfLoaded, !isDescendant(of: topView) { return false }
        return true
    }

    /// Moves the panel to the view's frame in the window's pixels, and shows or hides it.
    private func _syncPlacement() {
        guard let _surface else { return }
        let shown = _isShown
        if shown {
            let scale = window?.screen.scale ?? UIScreen.main.scale
            let r = convert(bounds, to: nil)
            let frame = (Int((r.minX * scale).rounded()), Int((r.minY * scale).rounded()),
                         Int((r.width * scale).rounded()), Int((r.height * scale).rounded()))
            if _lastFrame.map({ $0 != frame }) ?? true {
                _lastFrame = frame
                _surface.setFrame(x: frame.0, y: frame.1, width: frame.2, height: frame.3)
            }
        }
        if _lastVisible != shown {
            _lastVisible = shown
            _surface.setVisible(shown)
        }
    }
}

#if os(Android)
/// A GLKView's framebuffers: the one drawn into (multisampled when asked), and, when it is, the single-sampled one
/// it resolves into, which is copied to the window and read for snapshots.
struct _GLKFramebuffers {
    var drawFramebuffer: GLuint = 0
    var color: GLuint = 0
    var depthStencil: GLuint = 0
    var resolveFramebuffer: GLuint = 0
    var resolveColor: GLuint = 0
    var width = 0
    var height = 0
    var formats: (GLint, GLint, GLint, GLint) = (0, 0, 0, 0)

    var readFramebuffer: GLuint { resolveFramebuffer != 0 ? resolveFramebuffer : drawFramebuffer }

    mutating func ensure(width: Int, height: Int, color colorFormat: GLKViewDrawableColorFormat, depth: GLKViewDrawableDepthFormat,
                         stencil: GLKViewDrawableStencilFormat, multisample: GLKViewDrawableMultisample) {
        let wanted = (colorFormat.rawValue, depth.rawValue, stencil.rawValue, multisample.rawValue)
        if drawFramebuffer != 0, self.width == width, self.height == height, formats == wanted { return }
        Self.deleteCurrent(self)
        self = _GLKFramebuffers()
        self.width = width
        self.height = height
        formats = wanted
        let internalColor: GLenum
        switch colorFormat {
        case .RGB565: internalColor = GLenum(GL_RGB565)
        case .SRGBA8888: internalColor = GLenum(GL_SRGB8_ALPHA8)
        default: internalColor = GLenum(GL_RGBA8)
        }
        let samples: GLsizei = multisample == .multisample4X ? 4 : 0
        let w = GLsizei(width), h = GLsizei(height)

        func storage(_ format: GLenum, samples: GLsizei) -> GLuint {
            var buffer: GLuint = 0
            glGenRenderbuffers(1, &buffer)
            glBindRenderbuffer(GLenum(GL_RENDERBUFFER), buffer)
            if samples > 0 {
                glRenderbufferStorageMultisample(GLenum(GL_RENDERBUFFER), samples, format, w, h)
            } else {
                glRenderbufferStorage(GLenum(GL_RENDERBUFFER), format, w, h)
            }
            return buffer
        }

        glGenFramebuffers(1, &drawFramebuffer)
        glBindFramebuffer(GLenum(GL_FRAMEBUFFER), drawFramebuffer)
        color = storage(internalColor, samples: samples)
        glFramebufferRenderbuffer(GLenum(GL_FRAMEBUFFER), GLenum(GL_COLOR_ATTACHMENT0), GLenum(GL_RENDERBUFFER), color)
        if stencil == .format8 {
            // OpenGL ES has no 16-bit depth with stencil: a stencil buffer comes with 24-bit depth.
            depthStencil = storage(GLenum(GL_DEPTH24_STENCIL8), samples: samples)
            glFramebufferRenderbuffer(GLenum(GL_FRAMEBUFFER), GLenum(GL_DEPTH_STENCIL_ATTACHMENT), GLenum(GL_RENDERBUFFER), depthStencil)
        } else if depth != .formatNone {
            depthStencil = storage(GLenum(depth == .format16 ? GL_DEPTH_COMPONENT16 : GL_DEPTH_COMPONENT24), samples: samples)
            glFramebufferRenderbuffer(GLenum(GL_FRAMEBUFFER), GLenum(GL_DEPTH_ATTACHMENT), GLenum(GL_RENDERBUFFER), depthStencil)
        }
        Self.check("GLKView's framebuffer")
        if samples > 0 {
            glGenFramebuffers(1, &resolveFramebuffer)
            glBindFramebuffer(GLenum(GL_FRAMEBUFFER), resolveFramebuffer)
            resolveColor = storage(internalColor, samples: 0)
            glFramebufferRenderbuffer(GLenum(GL_FRAMEBUFFER), GLenum(GL_COLOR_ATTACHMENT0), GLenum(GL_RENDERBUFFER), resolveColor)
            Self.check("GLKView's resolve framebuffer")
        }
        glBindFramebuffer(GLenum(GL_FRAMEBUFFER), drawFramebuffer)
    }

    private static func check(_ what: String) {
        let status = glCheckFramebufferStatus(GLenum(GL_FRAMEBUFFER))
        if status != GLenum(GL_FRAMEBUFFER_COMPLETE) {
            FileHandle.standardError.write(Data("GLKit: \(what) is incomplete (0x\(String(status, radix: 16)))\n".utf8))
        }
    }

    /// Resolves the multisampled framebuffer into the single-sampled one.
    func resolve() {
        guard resolveFramebuffer != 0 else { return }
        glBindFramebuffer(GLenum(GL_READ_FRAMEBUFFER), drawFramebuffer)
        glBindFramebuffer(GLenum(GL_DRAW_FRAMEBUFFER), resolveFramebuffer)
        glBlitFramebuffer(0, 0, GLint(width), GLint(height), 0, 0, GLint(width), GLint(height),
                          GLbitfield(GL_COLOR_BUFFER_BIT), GLenum(GL_NEAREST))
        glBindFramebuffer(GLenum(GL_FRAMEBUFFER), drawFramebuffer)
    }

    /// The drawing as an image, top row first.
    func readPixels() -> CGImage? {
        guard drawFramebuffer != 0, width > 0, height > 0 else { return nil }
        resolve()
        glBindFramebuffer(GLenum(GL_READ_FRAMEBUFFER), readFramebuffer)
        let rowBytes = width * 4
        var pixels = [UInt8](repeating: 0, count: rowBytes * height)
        glPixelStorei(GLenum(GL_PACK_ALIGNMENT), 1)
        glReadPixels(0, 0, GLsizei(width), GLsizei(height), GLenum(GL_RGBA), GLenum(GL_UNSIGNED_BYTE), &pixels)
        glBindFramebuffer(GLenum(GL_FRAMEBUFFER), drawFramebuffer)
        // GL's rows start at the bottom.
        var bitmap = Rasterizer.Bitmap(width: width, height: height)
        for row in 0..<height {
            let from = (height - 1 - row) * rowBytes
            bitmap.pixels.replaceSubrange(row * rowBytes..<(row + 1) * rowBytes, with: pixels[from..<from + rowBytes])
        }
        return CGImage(bitmap: bitmap)
    }

    /// Deletes the buffers, with whatever context is current.
    static func deleteCurrent(_ buffers: _GLKFramebuffers) {
        var names = [buffers.drawFramebuffer, buffers.resolveFramebuffer].filter { $0 != 0 }
        if !names.isEmpty { glDeleteFramebuffers(GLsizei(names.count), &names) }
        var buffersToDelete = [buffers.color, buffers.depthStencil, buffers.resolveColor].filter { $0 != 0 }
        if !buffersToDelete.isEmpty { glDeleteRenderbuffers(GLsizei(buffersToDelete.count), &buffersToDelete) }
    }

    /// Deletes the buffers in `context`, then makes the thread's earlier context current again.
    static func delete(_ buffers: _GLKFramebuffers, in context: EAGLContext) {
        guard buffers.drawFramebuffer != 0 else { return }
        let previous = EAGLContext.current()
        guard context._makeCurrent(surface: context._boundSurface) else { return }
        deleteCurrent(buffers)
        if let previous, previous !== context { previous._makeCurrent(surface: previous._boundSurface) }
    }
}
#endif

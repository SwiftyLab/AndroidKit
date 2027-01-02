// OpenGL ES textures as images and render destinations. Core Image renders on the CPU here, so a texture's pixels are
// read back through a framebuffer (`glReadPixels`) and a render is uploaded with `glTexSubImage2D`, in the EGL context
// current on the calling thread (an `EAGLContext` made current, or a GLKView's while it draws). Core Image doesn't link
// OpenGL ES: the calls are looked up in the system's libraries the first time a texture is used, and without them (or
// off Android) there is no current context.
import Foundation
import CoreGraphics
#if canImport(Android)
import Android
#endif

/// The few OpenGL ES 2 calls Core Image makes, from the system's libraries.
struct _GLCalls {
    typealias GenOrDelete = @convention(c) (Int32, UnsafeMutablePointer<UInt32>?) -> Void
    typealias Bind = @convention(c) (UInt32, UInt32) -> Void
    typealias Attach = @convention(c) (UInt32, UInt32, UInt32, UInt32, Int32) -> Void
    typealias Status = @convention(c) (UInt32) -> UInt32
    typealias GetInteger = @convention(c) (UInt32, UnsafeMutablePointer<Int32>?) -> Void
    typealias ReadPixels = @convention(c) (Int32, Int32, Int32, Int32, UInt32, UInt32, UnsafeMutableRawPointer?) -> Void
    typealias TexSubImage = @convention(c) (UInt32, Int32, Int32, Int32, Int32, Int32, UInt32, UInt32, UnsafeRawPointer?) -> Void
    typealias PixelStore = @convention(c) (UInt32, Int32) -> Void
    typealias CurrentContext = @convention(c) () -> UnsafeMutableRawPointer?

    let genFramebuffers: GenOrDelete
    let deleteFramebuffers: GenOrDelete
    let bindFramebuffer: Bind
    let bindTexture: Bind
    let framebufferTexture2D: Attach
    let checkFramebufferStatus: Status
    let getIntegerv: GetInteger
    let readPixels: ReadPixels
    let texSubImage2D: TexSubImage
    let pixelStorei: PixelStore
    let currentContext: CurrentContext

    static let framebuffer: UInt32 = 0x8D40, colorAttachment0: UInt32 = 0x8CE0, framebufferComplete: UInt32 = 0x8CD5
    static let framebufferBinding: UInt32 = 0x8CA6, textureBinding2D: UInt32 = 0x8069, texture2D: UInt32 = 0x0DE1
    static let rgba: UInt32 = 0x1908, unsignedByte: UInt32 = 0x1401
    static let packAlignment: UInt32 = 0x0D05, unpackAlignment: UInt32 = 0x0CF5

    /// The calls, if the system has OpenGL ES.
    static let shared: _GLCalls? = load()

    private static func load() -> _GLCalls? {
        #if os(Android)
        guard let gl = dlopen("libGLESv2.so", RTLD_NOW), let egl = dlopen("libEGL.so", RTLD_NOW) else { return nil }
        func symbol<T>(_ library: UnsafeMutableRawPointer, _ name: String, as: T.Type) -> T? {
            guard let pointer = dlsym(library, name) else { return nil }
            return unsafeBitCast(pointer, to: T.self)
        }
        guard let gen = symbol(gl, "glGenFramebuffers", as: GenOrDelete.self),
              let delete = symbol(gl, "glDeleteFramebuffers", as: GenOrDelete.self),
              let bindFramebuffer = symbol(gl, "glBindFramebuffer", as: Bind.self),
              let bindTexture = symbol(gl, "glBindTexture", as: Bind.self),
              let attach = symbol(gl, "glFramebufferTexture2D", as: Attach.self),
              let status = symbol(gl, "glCheckFramebufferStatus", as: Status.self),
              let getIntegerv = symbol(gl, "glGetIntegerv", as: GetInteger.self),
              let readPixels = symbol(gl, "glReadPixels", as: ReadPixels.self),
              let texSubImage = symbol(gl, "glTexSubImage2D", as: TexSubImage.self),
              let pixelStorei = symbol(gl, "glPixelStorei", as: PixelStore.self),
              let current = symbol(egl, "eglGetCurrentContext", as: CurrentContext.self)
        else { return nil }
        return _GLCalls(genFramebuffers: gen, deleteFramebuffers: delete, bindFramebuffer: bindFramebuffer, bindTexture: bindTexture,
                        framebufferTexture2D: attach, checkFramebufferStatus: status, getIntegerv: getIntegerv, readPixels: readPixels,
                        texSubImage2D: texSubImage, pixelStorei: pixelStorei, currentContext: current)
        #else
        return nil
        #endif
    }

    /// The calls, while a context is current on this thread.
    static var current: _GLCalls? {
        guard let calls = shared, calls.currentContext() != nil else { return nil }
        return calls
    }

    /// Reads a 2D texture's pixels as RGBA, 8 bits each, bottom row first (GL's order). False when the texture can't
    /// be read (it isn't a color-renderable texture of at least that size).
    func read(texture: UInt32, width: Int, height: Int, into pixels: UnsafeMutableRawPointer) -> Bool {
        var previous: Int32 = 0
        getIntegerv(Self.framebufferBinding, &previous)
        var framebuffer: UInt32 = 0
        genFramebuffers(1, &framebuffer)
        bindFramebuffer(Self.framebuffer, framebuffer)
        framebufferTexture2D(Self.framebuffer, Self.colorAttachment0, Self.texture2D, texture, 0)
        let complete = checkFramebufferStatus(Self.framebuffer) == Self.framebufferComplete
        if complete {
            pixelStorei(Self.packAlignment, 1)
            readPixels(0, 0, Int32(width), Int32(height), Self.rgba, Self.unsignedByte, pixels)
        }
        bindFramebuffer(Self.framebuffer, UInt32(bitPattern: previous))
        deleteFramebuffers(1, &framebuffer)
        return complete
    }

    /// Writes RGBA pixels, 8 bits each and bottom row first, into the texture's level 0 from its origin.
    func write(texture: UInt32, target: UInt32, width: Int, height: Int, from pixels: UnsafeRawPointer) {
        var previous: Int32 = 0
        getIntegerv(Self.textureBinding2D, &previous)
        bindTexture(target, texture)
        pixelStorei(Self.unpackAlignment, 1)
        texSubImage2D(target, 0, 0, 0, Int32(width), Int32(height), Self.rgba, Self.unsignedByte, pixels)
        bindTexture(target, UInt32(bitPattern: previous))
    }
}

extension CIImage {
    /// An image of an OpenGL ES texture's pixels, read now from the context current on this thread. With `flipped`,
    /// the texture's first row is the image's top; otherwise it's the bottom, as GL draws. The pixels are taken as
    /// premultiplied RGBA. Without a current context, or when the texture can't be read, the image is clear, of `size`.
    public convenience init(texture name: UInt32, size: CGSize, flipped: Bool, colorSpace: CGColorSpace?) {
        let w = max(0, Int(size.width)), h = max(0, Int(size.height))
        let rowBytes = w * 4
        var pixels = Data(count: rowBytes * h)
        let read = pixels.withUnsafeMutableBytes { raw -> Bool in
            guard let base = raw.baseAddress, w > 0, h > 0, let gl = _GLCalls.current else { return false }
            return gl.read(texture: name, width: w, height: h, into: base)
        }
        guard read else {
            self.init(bitmapData: Data(count: rowBytes * h), bytesPerRow: rowBytes, size: CGSize(width: w, height: h), format: .RGBA8,
                      colorSpace: colorSpace)
            return
        }
        // GL reads the bottom row first; the bitmap starts with the image's top row.
        if !flipped {
            pixels.withUnsafeMutableBytes { raw in
                if let base = raw.baseAddress { CIContext.reverseRows(base, bytesPerRow: rowBytes, height: h) }
            }
        }
        self.init(bitmapData: pixels, bytesPerRow: rowBytes, size: CGSize(width: w, height: h), format: .RGBA8, colorSpace: colorSpace)
    }
}

extension CIRenderDestination {
    /// An OpenGL ES texture to render into, in the context current on the thread that renders: the texture must have
    /// storage of at least `width` by `height` (`glTexImage2D`). Renders write premultiplied RGBA, 8 bits each,
    /// bottom row first as GL reads it (top row first with `isFlipped`). Rendering throws without a current context.
    public convenience init(glTexture texture: UInt32, target: UInt32, width: Int, height: Int) {
        let bytesPerRow = max(0, width) * 4
        let data = UnsafeMutableRawPointer.allocate(byteCount: max(1, bytesPerRow * max(0, height)), alignment: 16)
        data.initializeMemory(as: UInt8.self, repeating: 0, count: max(1, bytesPerRow * max(0, height)))
        self.init(bitmapData: data, width: width, height: height, bytesPerRow: bytesPerRow, format: .RGBA8)
        _glTexture = (texture, target, data)
    }
}

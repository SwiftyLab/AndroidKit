import Foundation
@_spi(AndroidKit) import OpenGLES
import UIKit
#if os(Android)
import CGLES
import Rasterizer
#endif

/// The errors GLKTextureLoader throws, in `GLKTextureLoaderErrorDomain`.
public struct GLKTextureLoaderError: Error, Hashable, CustomNSError, Sendable {
    public enum Code: GLuint, Sendable, Hashable {
        case fileOrURLNotFound = 0
        case invalidNSData = 1
        case invalidCGImage = 2
        case unknownPathType = 3
        case unknownFileType = 4
        case pvrAtlasUnsupported = 5
        case cubeMapInvalidNumFiles = 6
        case compressedTextureUpload = 7
        case uncompressedTextureUpload = 8
        case unsupportedCubeMapDimensions = 9
        case unsupportedBitDepth = 10
        case unsupportedPVRFormat = 11
        case dataPreprocessingFailure = 12
        case mipmapUnsupported = 13
        case unsupportedOrientation = 14
        case reorientationFailure = 15
        case alphaPremultiplicationFailure = 16
        case invalidEAGLContext = 17
        case incompatibleFormatSRGB = 18
        case unsupportedTextureTarget = 19
    }

    public let code: Code
    nonisolated(unsafe) private let _userInfo: [String: Any]

    public init(_ code: Code, userInfo: [String: Any] = [:]) {
        self.code = code
        _userInfo = userInfo
    }

    public var userInfo: [String: Any] { _userInfo }
    public static var errorDomain: String { GLKTextureLoaderErrorDomain }
    public var errorCode: Int { Int(code.rawValue) }
    public var errorUserInfo: [String: Any] { _userInfo }

    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.code == rhs.code }
    public func hash(into hasher: inout Hasher) { hasher.combine(code) }

    public static var fileOrURLNotFound: Code { .fileOrURLNotFound }
    public static var invalidNSData: Code { .invalidNSData }
    public static var invalidCGImage: Code { .invalidCGImage }
    public static var unknownPathType: Code { .unknownPathType }
    public static var unknownFileType: Code { .unknownFileType }
    public static var pvrAtlasUnsupported: Code { .pvrAtlasUnsupported }
    public static var cubeMapInvalidNumFiles: Code { .cubeMapInvalidNumFiles }
    public static var compressedTextureUpload: Code { .compressedTextureUpload }
    public static var uncompressedTextureUpload: Code { .uncompressedTextureUpload }
    public static var unsupportedCubeMapDimensions: Code { .unsupportedCubeMapDimensions }
    public static var unsupportedBitDepth: Code { .unsupportedBitDepth }
    public static var unsupportedPVRFormat: Code { .unsupportedPVRFormat }
    public static var dataPreprocessingFailure: Code { .dataPreprocessingFailure }
    public static var mipmapUnsupported: Code { .mipmapUnsupported }
    public static var unsupportedOrientation: Code { .unsupportedOrientation }
    public static var reorientationFailure: Code { .reorientationFailure }
    public static var alphaPremultiplicationFailure: Code { .alphaPremultiplicationFailure }
    public static var invalidEAGLContext: Code { .invalidEAGLContext }
    public static var incompatibleFormatSRGB: Code { .incompatibleFormatSRGB }
    public static var unsupportedTextureTarget: Code { .unsupportedTextureTarget }
}

extension GLKTextureLoaderError.Code {
    /// Matches an error thrown with this code, for `catch GLKTextureLoaderError.fileOrURLNotFound`.
    public static func ~= (match: Self, error: any Error) -> Bool {
        (error as? GLKTextureLoaderError)?.code == match
    }
}

/// A texture GLKTextureLoader made: its GL name and target, and what it holds.
open class GLKTextureInfo: NSObject, NSCopying {
    open private(set) var name: GLuint
    open private(set) var target: GLenum
    open private(set) var width: GLuint
    open private(set) var height: GLuint
    /// 0: the loader makes 2D textures and cube maps only.
    open private(set) var depth: GLuint = 0
    open private(set) var alphaState: GLKTextureInfoAlphaState
    open private(set) var textureOrigin: GLKTextureInfoOrigin
    open private(set) var containsMipmaps: Bool
    /// The mipmap levels, the base one included (the name is iOS's).
    open private(set) var mimapLevelCount: GLuint
    /// 0: the loader makes no array textures.
    open private(set) var arrayLength: GLuint = 0

    init(name: GLuint, target: GLenum, width: GLuint, height: GLuint, alphaState: GLKTextureInfoAlphaState,
         textureOrigin: GLKTextureInfoOrigin, containsMipmaps: Bool, mipmapLevels: GLuint) {
        self.name = name
        self.target = target
        self.width = width
        self.height = height
        self.alphaState = alphaState
        self.textureOrigin = textureOrigin
        self.containsMipmaps = containsMipmaps
        mimapLevelCount = mipmapLevels
        super.init()
    }

    open func copy(with zone: NSZone? = nil) -> Any { self }
}

public typealias GLKTextureLoaderCallback = (GLKTextureInfo?, (any Error)?) -> Void

/// Loads images into OpenGL ES textures: PNG, JPEG, WebP and the other formats Android decodes, from files, URLs,
/// data, CGImages and the app's images, as 2D textures or cube maps. The class methods load into the current
/// context; a loader made with a sharegroup loads on the main thread, in a context of that group, and calls back on
/// the queue given.
open class GLKTextureLoader: NSObject {
    private let sharegroup: EAGLSharegroup
    private var context: EAGLContext?

    public init(sharegroup: EAGLSharegroup) {
        self.sharegroup = sharegroup
        super.init()
    }

    // MARK: Into the current context

    open class func texture(withContentsOfFile path: String, options: [String: NSNumber]? = nil) throws -> GLKTextureInfo {
        try _texture(try _image(file: path), options: options)
    }

    open class func texture(withContentsOf url: URL, options: [String: NSNumber]? = nil) throws -> GLKTextureInfo {
        try _texture(try _image(url: url), options: options)
    }

    open class func texture(withName name: String, scaleFactor: CGFloat, bundle: Bundle?, options: [String: NSNumber]? = nil) throws -> GLKTextureInfo {
        try _texture(try _image(named: name, bundle: bundle), options: options)
    }

    open class func texture(withContentsOf data: Data, options: [String: NSNumber]? = nil) throws -> GLKTextureInfo {
        try _texture(try _image(data: data), options: options)
    }

    open class func texture(with cgImage: CGImage, options: [String: NSNumber]? = nil) throws -> GLKTextureInfo {
        try _texture(cgImage, options: options)
    }

    /// Six files, in the order +X, -X, +Y, -Y, +Z, -Z (paths as `String`s or file `URL`s).
    open class func cubeMap(withContentsOfFiles paths: [Any], options: [String: NSNumber]? = nil) throws -> GLKTextureInfo {
        guard paths.count == 6 else { throw GLKTextureLoaderError(.cubeMapInvalidNumFiles) }
        let faces = try paths.map { path -> CGImage in
            if let url = path as? URL { return try _image(url: url) }
            if let string = path as? String { return try _image(file: string) }
            throw GLKTextureLoaderError(.unknownPathType)
        }
        return try _cubeMap(faces, options: options)
    }

    /// One image holding the six faces, stacked from top to bottom in the order +X, -X, +Y, -Y, +Z, -Z.
    open class func cubeMap(withContentsOfFile path: String, options: [String: NSNumber]? = nil) throws -> GLKTextureInfo {
        try _cubeMap(try _faces(of: try _image(file: path)), options: options)
    }

    open class func cubeMap(withContentsOf url: URL, options: [String: NSNumber]? = nil) throws -> GLKTextureInfo {
        try _cubeMap(try _faces(of: try _image(url: url)), options: options)
    }

    // MARK: In the loader's sharegroup

    open func texture(withContentsOfFile path: String, options: [String: NSNumber]? = nil, queue: dispatch_queue_t?,
                      completionHandler block: @escaping @Sendable (GLKTextureInfo?, (any Error)?) -> Void) {
        _load(queue: queue, block) { try GLKTextureLoader.texture(withContentsOfFile: path, options: options) }
    }

    open func texture(withContentsOfFile path: String, options: [String: NSNumber]? = nil, queue: dispatch_queue_t?) async throws -> GLKTextureInfo {
        try await _load(queue: queue) { try GLKTextureLoader.texture(withContentsOfFile: path, options: options) }
    }

    open func texture(withContentsOf url: URL, options: [String: NSNumber]? = nil, queue: dispatch_queue_t?,
                      completionHandler block: @escaping @Sendable (GLKTextureInfo?, (any Error)?) -> Void) {
        _load(queue: queue, block) { try GLKTextureLoader.texture(withContentsOf: url, options: options) }
    }

    open func texture(withContentsOf url: URL, options: [String: NSNumber]? = nil, queue: dispatch_queue_t?) async throws -> GLKTextureInfo {
        try await _load(queue: queue) { try GLKTextureLoader.texture(withContentsOf: url, options: options) }
    }

    open func texture(withName name: String, scaleFactor: CGFloat, bundle: Bundle?, options: [String: NSNumber]? = nil, queue: dispatch_queue_t?,
                      completionHandler block: @escaping @Sendable (GLKTextureInfo?, (any Error)?) -> Void) {
        nonisolated(unsafe) let bundle = bundle
        _load(queue: queue, block) { try GLKTextureLoader.texture(withName: name, scaleFactor: scaleFactor, bundle: bundle, options: options) }
    }

    open func texture(withName name: String, scaleFactor: CGFloat, bundle: Bundle?, options: [String: NSNumber]? = nil,
                      queue: dispatch_queue_t?) async throws -> GLKTextureInfo {
        nonisolated(unsafe) let bundle = bundle
        return try await _load(queue: queue) { try GLKTextureLoader.texture(withName: name, scaleFactor: scaleFactor, bundle: bundle, options: options) }
    }

    open func texture(withContentsOf data: Data, options: [String: NSNumber]? = nil, queue: dispatch_queue_t?,
                      completionHandler block: @escaping @Sendable (GLKTextureInfo?, (any Error)?) -> Void) {
        _load(queue: queue, block) { try GLKTextureLoader.texture(withContentsOf: data, options: options) }
    }

    open func texture(withContentsOf data: Data, options: [String: NSNumber]? = nil, queue: dispatch_queue_t?) async throws -> GLKTextureInfo {
        try await _load(queue: queue) { try GLKTextureLoader.texture(withContentsOf: data, options: options) }
    }

    open func texture(with cgImage: CGImage, options: [String: NSNumber]? = nil, queue: dispatch_queue_t?,
                      completionHandler block: @escaping @Sendable (GLKTextureInfo?, (any Error)?) -> Void) {
        _load(queue: queue, block) { try GLKTextureLoader.texture(with: cgImage, options: options) }
    }

    open func texture(with cgImage: CGImage, options: [String: NSNumber]? = nil, queue: dispatch_queue_t?) async throws -> GLKTextureInfo {
        try await _load(queue: queue) { try GLKTextureLoader.texture(with: cgImage, options: options) }
    }

    open func cubeMap(withContentsOfFiles paths: [Any], options: [String: NSNumber]? = nil, queue: dispatch_queue_t?,
                      completionHandler block: @escaping @Sendable (GLKTextureInfo?, (any Error)?) -> Void) {
        nonisolated(unsafe) let paths = paths
        _load(queue: queue, block) { try GLKTextureLoader.cubeMap(withContentsOfFiles: paths, options: options) }
    }

    open func cubeMap(withContentsOfFiles paths: [Any], options: [String: NSNumber]? = nil, queue: dispatch_queue_t?) async throws -> GLKTextureInfo {
        nonisolated(unsafe) let paths = paths
        return try await _load(queue: queue) { try GLKTextureLoader.cubeMap(withContentsOfFiles: paths, options: options) }
    }

    open func cubeMap(withContentsOfFile path: String, options: [String: NSNumber]? = nil, queue: dispatch_queue_t?,
                      completionHandler block: @escaping @Sendable (GLKTextureInfo?, (any Error)?) -> Void) {
        _load(queue: queue, block) { try GLKTextureLoader.cubeMap(withContentsOfFile: path, options: options) }
    }

    open func cubeMap(withContentsOfFile path: String, options: [String: NSNumber]? = nil, queue: dispatch_queue_t?) async throws -> GLKTextureInfo {
        try await _load(queue: queue) { try GLKTextureLoader.cubeMap(withContentsOfFile: path, options: options) }
    }

    open func cubeMap(withContentsOf url: URL, options: [String: NSNumber]? = nil, queue: dispatch_queue_t?,
                      completionHandler block: @escaping @Sendable (GLKTextureInfo?, (any Error)?) -> Void) {
        _load(queue: queue, block) { try GLKTextureLoader.cubeMap(withContentsOf: url, options: options) }
    }

    open func cubeMap(withContentsOf url: URL, options: [String: NSNumber]? = nil, queue: dispatch_queue_t?) async throws -> GLKTextureInfo {
        try await _load(queue: queue) { try GLKTextureLoader.cubeMap(withContentsOf: url, options: options) }
    }

    /// Runs `work` on the main thread in a context of the loader's sharegroup (making the thread's current context
    /// current again after), then calls `block` on `queue` (the main queue when nil).
    private func _load(queue: DispatchQueue?, _ block: @escaping @Sendable (GLKTextureInfo?, (any Error)?) -> Void,
                       _ work: @escaping () throws -> GLKTextureInfo) {
        nonisolated(unsafe) let work = work
        nonisolated(unsafe) let loader = self
        DispatchQueue.main.async {
            var info: GLKTextureInfo?
            var failure: (any Error)?
            do { info = try loader._inSharegroup(work) } catch { failure = error }
            nonisolated(unsafe) let result = info
            let error = failure
            (queue ?? .main).async { block(result, error) }
        }
    }

    private func _load(queue: DispatchQueue?, _ work: @escaping () throws -> GLKTextureInfo) async throws -> GLKTextureInfo {
        nonisolated(unsafe) var info: GLKTextureInfo?
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            _load(queue: queue, { result, error in
                if let error { continuation.resume(throwing: error) } else {
                    info = result
                    continuation.resume()
                }
            }, work)
        }
        guard let info else { throw GLKTextureLoaderError(.invalidEAGLContext) }
        return info
    }

    private func _inSharegroup(_ work: () throws -> GLKTextureInfo) throws -> GLKTextureInfo {
        if context == nil { context = EAGLContext(api: .openGLES3, sharegroup: sharegroup) ?? EAGLContext(api: .openGLES2, sharegroup: sharegroup) }
        guard let context else { throw GLKTextureLoaderError(.invalidEAGLContext) }
        let previous = EAGLContext.current()
        guard EAGLContext.setCurrent(context) else { throw GLKTextureLoaderError(.invalidEAGLContext) }
        defer {
            #if os(Android)
            // Other contexts of the group see the texture once the upload has finished.
            glFinish()
            if let previous { previous._makeCurrent(surface: previous._boundSurface) } else { EAGLContext.setCurrent(nil) }
            #else
            EAGLContext.setCurrent(previous)
            #endif
        }
        return try work()
    }

    // MARK: Images

    private static func _image(file path: String) throws -> CGImage {
        guard FileManager.default.fileExists(atPath: path) else { throw GLKTextureLoaderError(.fileOrURLNotFound) }
        guard let image = UIImage(contentsOfFile: path)?.cgImage else { throw GLKTextureLoaderError(.unknownFileType) }
        return image
    }

    private static func _image(url: URL) throws -> CGImage {
        guard url.isFileURL else {
            guard let data = try? Data(contentsOf: url) else { throw GLKTextureLoaderError(.fileOrURLNotFound) }
            return try _image(data: data)
        }
        return try _image(file: url.path)
    }

    private static func _image(data: Data) throws -> CGImage {
        guard let image = UIImage(data: data)?.cgImage else { throw GLKTextureLoaderError(.invalidNSData) }
        return image
    }

    private static func _image(named name: String, bundle: Bundle?) throws -> CGImage {
        guard let image = UIImage(named: name, in: bundle, compatibleWith: nil)?.cgImage else { throw GLKTextureLoaderError(.fileOrURLNotFound) }
        return image
    }

    /// The six faces of an image that stacks them vertically.
    private static func _faces(of image: CGImage) throws -> [CGImage] {
        let side = image.width
        guard side > 0, image.height == side * 6 else { throw GLKTextureLoaderError(.unsupportedCubeMapDimensions) }
        return try (0..<6).map { i in
            guard let face = image.cropping(to: CGRect(x: 0, y: i * side, width: side, height: side)) else {
                throw GLKTextureLoaderError(.dataPreprocessingFailure)
            }
            return face
        }
    }

    private struct _Options {
        var premultiply = false
        var mipmaps = false
        var bottomLeft = false
        var sRGB = false

        init(_ options: [String: NSNumber]?) {
            premultiply = options?[GLKTextureLoaderApplyPremultiplication]?.boolValue ?? false
            mipmaps = options?[GLKTextureLoaderGenerateMipmaps]?.boolValue ?? false
            bottomLeft = options?[GLKTextureLoaderOriginBottomLeft]?.boolValue ?? false
            sRGB = options?[GLKTextureLoaderSRGB]?.boolValue ?? false
        }
    }

    // MARK: Uploading

    private static func _texture(_ image: CGImage, options: [String: NSNumber]?) throws -> GLKTextureInfo {
        let o = _Options(options)
        guard EAGLContext.current() != nil else { throw GLKTextureLoaderError(.invalidEAGLContext) }
        #if os(Android)
        var name: GLuint = 0
        glGenTextures(1, &name)
        glBindTexture(GLenum(GL_TEXTURE_2D), name)
        let (pixels, alpha) = _pixels(image, o)
        _upload(GLenum(GL_TEXTURE_2D), pixels, width: image.width, height: image.height, o)
        let levels = _finish(GLenum(GL_TEXTURE_2D), width: image.width, height: image.height, o)
        return GLKTextureInfo(name: name, target: GLenum(GL_TEXTURE_2D), width: GLuint(image.width), height: GLuint(image.height),
                              alphaState: alpha, textureOrigin: o.bottomLeft ? .bottomLeft : .topLeft,
                              containsMipmaps: levels > 1, mipmapLevels: levels)
        #else
        throw GLKTextureLoaderError(.invalidEAGLContext)
        #endif
    }

    private static func _cubeMap(_ faces: [CGImage], options: [String: NSNumber]?) throws -> GLKTextureInfo {
        let o = _Options(options)
        guard let side = faces.first?.width, side > 0, faces.allSatisfy({ $0.width == side && $0.height == side }) else {
            throw GLKTextureLoaderError(.unsupportedCubeMapDimensions)
        }
        guard EAGLContext.current() != nil else { throw GLKTextureLoaderError(.invalidEAGLContext) }
        #if os(Android)
        var name: GLuint = 0
        glGenTextures(1, &name)
        glBindTexture(GLenum(GL_TEXTURE_CUBE_MAP), name)
        var alpha = GLKTextureInfoAlphaState.none
        for (i, face) in faces.enumerated() {
            let (pixels, faceAlpha) = _pixels(face, o)
            if faceAlpha != .none { alpha = faceAlpha }
            _upload(GLenum(GL_TEXTURE_CUBE_MAP_POSITIVE_X) + GLenum(i), pixels, width: side, height: side, o)
        }
        let levels = _finish(GLenum(GL_TEXTURE_CUBE_MAP), width: side, height: side, o)
        return GLKTextureInfo(name: name, target: GLenum(GL_TEXTURE_CUBE_MAP), width: GLuint(side), height: GLuint(side),
                              alphaState: alpha, textureOrigin: o.bottomLeft ? .bottomLeft : .topLeft,
                              containsMipmaps: levels > 1, mipmapLevels: levels)
        #else
        throw GLKTextureLoaderError(.invalidEAGLContext)
        #endif
    }

    #if os(Android)
    /// The image's RGBA rows, top first (bottom first for `bottomLeft`), premultiplied only when asked: CGImages
    /// hold premultiplied pixels, which iOS's loader hands over as they're stored, unpremultiplied.
    private static func _pixels(_ image: CGImage, _ o: _Options) -> ([UInt8], GLKTextureInfoAlphaState) {
        let w = image.width, h = image.height, row = w * 4
        let source = image.bitmap.pixels
        var out = [UInt8](repeating: 0, count: row * h)
        var hasAlpha = false
        for y in 0..<h {
            let from = y * row
            let to = (o.bottomLeft ? h - 1 - y : y) * row
            for x in stride(from: 0, to: row, by: 4) {
                let a = source[from + x + 3]
                if a != 255 { hasAlpha = true }
                if o.premultiply || a == 255 || a == 0 {
                    out[to + x] = source[from + x]
                    out[to + x + 1] = source[from + x + 1]
                    out[to + x + 2] = source[from + x + 2]
                } else {
                    let scale = 255 / Double(a)
                    out[to + x] = UInt8(min(255, (Double(source[from + x]) * scale).rounded()))
                    out[to + x + 1] = UInt8(min(255, (Double(source[from + x + 1]) * scale).rounded()))
                    out[to + x + 2] = UInt8(min(255, (Double(source[from + x + 2]) * scale).rounded()))
                }
                out[to + x + 3] = a
            }
        }
        return (out, hasAlpha ? (o.premultiply ? .premultiplied : .nonPremultiplied) : .none)
    }

    private static func _upload(_ target: GLenum, _ pixels: [UInt8], width: Int, height: Int, _ o: _Options) {
        glPixelStorei(GLenum(GL_UNPACK_ALIGNMENT), 1)
        let internalFormat = o.sRGB ? GL_SRGB8_ALPHA8 : GL_RGBA
        pixels.withUnsafeBytes {
            glTexImage2D(target, 0, GLint(internalFormat), GLsizei(width), GLsizei(height), 0, GLenum(GL_RGBA), GLenum(GL_UNSIGNED_BYTE), $0.baseAddress)
        }
    }

    /// Sets the filters (and makes the mipmaps when asked); the mipmap level count.
    private static func _finish(_ target: GLenum, width: Int, height: Int, _ o: _Options) -> GLuint {
        var levels: GLuint = 1
        if o.mipmaps {
            glGenerateMipmap(target)
            var size = max(width, height)
            while size > 1 { size /= 2; levels += 1 }
        }
        glTexParameteri(target, GLenum(GL_TEXTURE_MIN_FILTER), o.mipmaps ? GL_LINEAR_MIPMAP_LINEAR : GL_LINEAR)
        glTexParameteri(target, GLenum(GL_TEXTURE_MAG_FILTER), GL_LINEAR)
        glTexParameteri(target, GLenum(GL_TEXTURE_WRAP_S), GL_CLAMP_TO_EDGE)
        glTexParameteri(target, GLenum(GL_TEXTURE_WRAP_T), GL_CLAMP_TO_EDGE)
        return levels
    }
    #endif
}

// Render destinations and tasks, drawing into a Core Graphics context, and the file formats CIContext writes
// itself. Rendering is synchronous: a task is done when `startTask` returns.
import Foundation
import CoreGraphics
import Rasterizer

/// How a destination stores alpha.
public enum CIRenderDestinationAlphaMode: UInt, @unchecked Sendable {
    case none = 0
    case premultiplied = 1
    case unpremultiplied = 2
}

/// Memory that a context renders into, with how it's written.
open class CIRenderDestination: NSObject, @unchecked Sendable {
    let data: UnsafeMutableRawPointer
    let bytesPerRow: Int
    let format: CIFormat
    private let _width: Int, _height: Int

    /// Pixel memory, `bytesPerRow` apart, in one of the formats `PixelLayout` knows (8-, 16-bit, half and float RGBA,
    /// their BGRA/ARGB orders, and the one- and two-channel ones).
    public init(bitmapData data: UnsafeMutableRawPointer, width: Int, height: Int, bytesPerRow: Int, format: CIFormat) {
        self.data = data
        _width = width
        _height = height
        self.bytesPerRow = bytesPerRow
        self.format = format
        super.init()
    }

    /// For `init(glTexture:target:width:height:)`: the texture, and the memory a render goes through on its way there.
    var _glTexture: (texture: UInt32, target: UInt32, buffer: UnsafeMutableRawPointer)?

    deinit { _glTexture?.buffer.deallocate() }

    open var width: Int { _width }
    open var height: Int { _height }
    open var alphaMode: CIRenderDestinationAlphaMode = .premultiplied
    /// With `isFlipped`, the first row in memory is the bottom one (Core Image's y-up order); otherwise it's the top.
    open var isFlipped = false
    /// Kept for the API: there's no dithering.
    open var isDithered = false
    /// Whether values are kept in 0...1. Integer formats are always clamped.
    open var isClamped = true
    /// Kept for the API: colors are always sRGB.
    open var colorSpace: CGColorSpace? = CGColorSpace(name: CGColorSpace.sRGB)
    /// When set, rendered pixels are blended over what the memory already holds.
    open var blendKernel: CIBlendKernel?
    open var blendsInDestinationColorSpace = false
    /// Kept for the API: no traces are written.
    open var captureTraceURL: URL?
}

/// What a finished render did.
open class CIRenderInfo: NSObject, @unchecked Sendable {
    private let executionTime: TimeInterval, passes: Int, pixels: Int

    init(executionTime: TimeInterval, passCount: Int, pixelsProcessed: Int) {
        self.executionTime = executionTime
        passes = passCount
        pixels = pixelsProcessed
        super.init()
    }

    open var kernelExecutionTime: TimeInterval { executionTime }
    /// 0: nothing is compiled.
    open var kernelCompileTime: TimeInterval { 0 }
    open var passCount: Int { passes }
    open var pixelsProcessed: Int { pixels }
}

/// A render, already finished here (or only planned, from `estimateRender`).
open class CIRenderTask: NSObject, @unchecked Sendable {
    private let info: CIRenderInfo
    private let planned: (passes: Int, pixels: Int, memory: Int)

    init(info: CIRenderInfo, passes: Int, pixels: Int, memory: Int) {
        self.info = info
        planned = (passes, pixels, memory)
        super.init()
    }

    open var plannedPixelsProcessed: Int { planned.pixels }
    /// 0: each pixel is written once.
    open var plannedPixelsOverdrawn: Int { 0 }
    open var plannedPassCount: Int { planned.passes }
    open var plannedPeakMemory: Int { planned.memory }

    /// Returns at once: the render finished before the task was returned.
    open func waitUntilCompleted() throws -> CIRenderInfo { info }
}

extension Recipe {
    /// The number of steps the recipe renders through, for render statistics.
    var passCount: Int {
        switch self {
        case .empty, .bitmap, .color, .pixels: return 1
        case .clamp(let c, _), .crop(let c, _), .transform(let c, _, _), .blur(let c, _), .colorControls(let c, _, _, _),
             .colorMatrix(let c, _, _, _, _, _), .exposure(let c, _), .invert(let c), .sampling(let c, _), .alphaOne(let c),
             .premultiply(let c), .unpremultiply(let c), .lab(let c, _), .pointwise(let c, _), .planeOperation(let c, _, _, _):
            return c.passCount + 1
        case .generator: return 1
        case .combine(let inputs, _, _): return inputs.reduce(1) { $0 + $1.passCount }
        case .sourceOver(let a, let b), .blend(let a, let b, _): return a.passCount + b.passCount + 1
        case .processor(let node, _): return node.inputs.reduce(1) { $0 + $1.passCount }
        }
    }
}

extension CIContext {
    static func renderError(_ message: String) -> NSError {
        NSError(domain: "CIContextErrorDomain", code: -2, userInfo: [NSLocalizedDescriptionKey: message])
    }

    /// Renders `fromRect` of the image into the destination, its bottom-left corner at `atPoint` of the destination.
    func render(_ image: CIImage, from fromRect: CGRect, to destination: CIRenderDestination, at atPoint: CGPoint, clearOnly: Bool) throws -> CIRenderTask {
        guard let layout = PixelLayout(destination.format) else { throw Self.renderError("The destination's format isn't supported") }
        // A GL texture's rows go bottom first, unless the destination is flipped.
        var gl: _GLCalls?
        if destination._glTexture != nil {
            guard let current = _GLCalls.current else { throw Self.renderError("No OpenGL ES context is current on this thread") }
            gl = current
        }
        let start = Date()
        let target = PixelRect(x: 0, y: 0, width: destination.width, height: destination.height)
        // The destination's pixels, in its own coordinates (origin at the bottom left); `fromRect`'s origin lands on
        // `atPoint`.
        var plane = Plane(rect: target)
        var processed = 0
        if !clearOnly, let source = PixelRect(covering: fromRect) {
            let dx = Int(atPoint.x.rounded()) - source.x, dy = Int(atPoint.y.rounded()) - source.y
            let placed = PixelRect(x: source.x + dx, y: source.y + dy, width: source.width, height: source.height).intersection(target)
            if !placed.isEmpty {
                let rendered = image.recipe.render(PixelRect(x: placed.x - dx, y: placed.y - dy, width: placed.width, height: placed.height))
                for y in placed.y..<placed.maxY {
                    for x in placed.x..<placed.maxX { plane.set(x, y, rendered.pixel(x - dx, y - dy)) }
                }
                processed = placed.width * placed.height
            }
        }
        let topRowFirst = destination._glTexture == nil ? !destination.isFlipped : destination.isFlipped
        if let kernel = destination.blendKernel, let mode = kernel.mode, !clearOnly {
            if let gl, let texture = destination._glTexture {
                // What the texture holds now, in the destination's row order.
                _ = gl.read(texture: texture.texture, width: destination.width, height: destination.height, into: destination.data)
                if destination.isFlipped { Self.reverseRows(destination.data, bytesPerRow: destination.bytesPerRow, height: destination.height) }
            }
            let existing = Plane.read(target, from: UnsafeRawPointer(destination.data), bytesPerRow: destination.bytesPerRow,
                                      layout: layout, topRowFirst: topRowFirst)
            plane = Recipe.blend(.pixels(plane), .pixels(existing), mode).render(target)
        }
        if destination.alphaMode == .none {
            plane = plane.mapColors { c in SIMD4(c.x, c.y, c.z, 1) }
        }
        plane.write(target, to: destination.data, bytesPerRow: destination.bytesPerRow, layout: layout, topRowFirst: topRowFirst,
                    unpremultiply: destination.alphaMode == .unpremultiplied,
                    clamp: destination.isClamped || layout.scalar == .u8 || layout.scalar == .u16)
        if let gl, let texture = destination._glTexture {
            gl.write(texture: texture.texture, target: texture.target, width: destination.width, height: destination.height,
                     from: UnsafeRawPointer(destination.data))
        }
        let passes = clearOnly ? 1 : image.recipe.passCount
        let info = CIRenderInfo(executionTime: Date().timeIntervalSince(start), passCount: passes, pixelsProcessed: processed)
        return CIRenderTask(info: info, passes: passes, pixels: processed, memory: target.width * target.height * 16)
    }
}

extension CIContext {
    static func reverseRows(_ data: UnsafeMutableRawPointer, bytesPerRow: Int, height: Int) {
        guard bytesPerRow > 0, height > 1 else { return }
        let row = UnsafeMutableRawPointer.allocate(byteCount: bytesPerRow, alignment: 1)
        defer { row.deallocate() }
        for y in 0..<(height / 2) {
            let top = data + y * bytesPerRow, bottom = data + (height - 1 - y) * bytesPerRow
            row.copyMemory(from: top, byteCount: bytesPerRow)
            top.copyMemory(from: bottom, byteCount: bytesPerRow)
            bottom.copyMemory(from: row, byteCount: bytesPerRow)
        }
    }
}

extension CIContext {
    // MARK: Render destinations

    /// Renders `fromRect` of the image into the destination, placing it at `atPoint`. The render is finished when
    /// this returns.
    public func startTask(toRender image: CIImage, from fromRect: CGRect, to destination: CIRenderDestination,
                          at atPoint: CGPoint) throws -> CIRenderTask {
        try render(image, from: fromRect, to: destination, at: atPoint, clearOnly: false)
    }

    /// Renders the image over the whole destination, from the origin.
    public func startTask(toRender image: CIImage, to destination: CIRenderDestination) throws -> CIRenderTask {
        let rect = CGRect(x: 0, y: 0, width: destination.width, height: destination.height)
        return try render(image, from: rect, to: destination, at: .zero, clearOnly: false)
    }

    /// Clears the destination.
    public func startTask(toClear destination: CIRenderDestination) throws -> CIRenderTask {
        try render(CIImage(), from: .null, to: destination, at: .zero, clearOnly: true)
    }

    /// Checks that the destination can be rendered to. Nothing is compiled or cached ahead.
    public func prepareRender(_ image: CIImage, from fromRect: CGRect, to destination: CIRenderDestination, at atPoint: CGPoint) throws {
        guard PixelLayout(destination.format) != nil else { throw Self.renderError("The destination's format isn't supported") }
    }

    /// What a render would do, without rendering.
    public func estimateRender(_ image: CIImage, from fromRect: CGRect, to destination: CIRenderDestination,
                               at atPoint: CGPoint) throws -> CIRenderTask {
        try prepareRender(image, from: fromRect, to: destination, at: atPoint)
        let pixels = PixelRect(covering: fromRect).map { $0.width * $0.height } ?? 0
        let info = CIRenderInfo(executionTime: 0, passCount: 0, pixelsProcessed: 0)
        return CIRenderTask(info: info, passes: image.recipe.passCount, pixels: pixels, memory: destination.width * destination.height * 16)
    }

    // MARK: Drawing

    /// Draws `fromRect` of the image into `inRect` of the Core Graphics context the context was made with
    /// (`CIContext(cgContext:)`). Contexts made otherwise have nowhere to draw, and draw nothing.
    public func draw(_ image: CIImage, in inRect: CGRect, from fromRect: CGRect) {
        guard let cgContext, let cg = createCGImage(image, from: fromRect) else { return }
        cgContext.draw(cg, in: inRect)
    }

    /// The largest image the context reads.
    public func inputImageMaximumSize() -> CGSize { CGSize(width: 16384, height: 16384) }
    /// The largest image the context renders in one piece.
    public func outputImageMaximumSize() -> CGSize { CGSize(width: 16384, height: 16384) }

    /// The same as `createCGImage(_:from:format:colorSpace:deferred:)`: images here have no HDR statistics.
    public func createCGImage(_ image: CIImage, from fromRect: CGRect, format: CIFormat, colorSpace: CGColorSpace?,
                              deferred: Bool, calculateHDRStats: Bool) -> CGImage? {
        createCGImage(image, from: fromRect)
    }

    /// The image with its headroom measured: the brightest value over its extent, at least 1. Nil for an image of
    /// infinite extent.
    public func calculateHDRStats(for image: CIImage) -> CIImage? {
        guard let rect = PixelRect(covering: image.extent), !rect.isEmpty, rect.width * rect.height <= 1 << 26 else { return nil }
        let plane = image.recipe.render(rect)
        var peak: Float = 1
        for i in stride(from: 0, to: plane.data.count, by: 4) where plane.data[i + 3] > 0 {
            peak = max(peak, plane.data[i] / plane.data[i + 3], plane.data[i + 1] / plane.data[i + 3], plane.data[i + 2] / plane.data[i + 3])
        }
        return image.settingContentHeadroom(peak)
    }

    /// The image itself: 8-bit images have a headroom of 1.
    public func calculateHDRStats(for cgimage: CGImage) -> CGImage { cgimage }

    // MARK: Files

    /// The image as an uncompressed TIFF file: 8-bit RGBA, premultiplied (associated) alpha. Nil for an image of
    /// infinite extent.
    public func tiffRepresentation(of image: CIImage, format: CIFormat, colorSpace: CGColorSpace,
                                   options: [CIImageRepresentationOption: Any] = [:]) -> Data? {
        guard let cg = createCGImage(image, from: image.extent) else { return nil }
        return TIFF.encode(cg.bitmap)
    }

    public func writeTIFFRepresentation(of image: CIImage, to url: URL, format: CIFormat, colorSpace: CGColorSpace,
                                        options: [CIImageRepresentationOption: Any] = [:]) throws {
        guard let data = tiffRepresentation(of: image, format: format, colorSpace: colorSpace, options: options) else {
            throw Self.renderError("The image has no finite extent")
        }
        try data.write(to: url)
    }

    /// Throws: Android has no HEIF encoder that AndroidKit uses (see docs/frameworks/coreimage.md).
    public func writeHEIFRepresentation(of image: CIImage, to url: URL, format: CIFormat, colorSpace: CGColorSpace,
                                        options: [CIImageRepresentationOption: Any] = [:]) throws {
        throw Self.encodingError
    }

    /// Throws: there's no 10-bit HEIF encoder here.
    public func heif10Representation(of image: CIImage, colorSpace: CGColorSpace, options: [CIImageRepresentationOption: Any] = [:]) throws -> Data {
        throw Self.encodingError
    }

    public func writeHEIF10Representation(of image: CIImage, to url: URL, colorSpace: CGColorSpace,
                                          options: [CIImageRepresentationOption: Any] = [:]) throws {
        throw Self.encodingError
    }

    /// Throws: there's no OpenEXR encoder here.
    public func openEXRRepresentation(of image: CIImage, options: [CIImageRepresentationOption: Any] = [:]) throws -> Data {
        throw Self.encodingError
    }

    public func writeOpenEXRRepresentation(of image: CIImage, to url: URL, options: [CIImageRepresentationOption: Any] = [:]) throws {
        throw Self.encodingError
    }
}

/// A baseline TIFF writer: one strip, no compression.
enum TIFF {
    static func encode(_ bitmap: Bitmap) -> Data {
        let w = bitmap.width, h = bitmap.height
        var out = Data()
        func u16(_ v: Int) { out.append(UInt8(v & 0xff)); out.append(UInt8((v >> 8) & 0xff)) }
        func u32(_ v: Int) { u16(v & 0xffff); u16((v >> 16) & 0xffff) }
        let entries: [(tag: Int, type: Int, count: Int, value: Int)]
        let headerSize = 8, entryCount = 11
        let ifdSize = 2 + entryCount * 12 + 4
        let bitsOffset = headerSize + ifdSize
        let pixelOffset = bitsOffset + 8
        entries = [
            (256, 4, 1, w), (257, 4, 1, h), (258, 3, 4, bitsOffset), (259, 3, 1, 1), (262, 3, 1, 2),
            (273, 4, 1, pixelOffset), (277, 3, 1, 4), (278, 4, 1, h), (279, 4, 1, w * h * 4), (284, 3, 1, 1),
            (338, 3, 1, 1),
        ]
        out.append(contentsOf: [0x49, 0x49]); u16(42); u32(headerSize)
        u16(entries.count)
        for e in entries {
            u16(e.tag); u16(e.type); u32(e.count)
            if e.type == 3 && e.count == 1 { u16(e.value); u16(0) } else { u32(e.value) }
        }
        u32(0)
        for _ in 0..<4 { u16(8) }
        out.append(contentsOf: bitmap.pixels)
        return out
    }
}

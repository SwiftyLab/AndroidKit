import Foundation
import CoreGraphics
import Rasterizer
import UIKitPlatform

/// Options for a context. They're kept for the API: rendering is always in software, in sRGB.
public struct CIContextOption: RawRepresentable, Hashable, Sendable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ rawValue: String) { self.rawValue = rawValue }
    public static let workingColorSpace = CIContextOption(rawValue: "working_color_space")
    public static let workingFormat = CIContextOption(rawValue: "working_format")
    public static let outputColorSpace = CIContextOption(rawValue: "output_color_space")
    public static let useSoftwareRenderer = CIContextOption(rawValue: "software_renderer")
    public static let cacheIntermediates = CIContextOption(rawValue: "kCIContextCacheIntermediates")
    public static let priorityRequestLow = CIContextOption(rawValue: "priority_request_low")
    public static let highQualityDownsample = CIContextOption(rawValue: "high_quality_downsample")
    public static let outputPremultiplied = CIContextOption(rawValue: "output_premultiplied")
    public static let allowLowPower = CIContextOption(rawValue: "kCIContextAllowLowPower")
    public static let name = CIContextOption(rawValue: "kCIContextName")
}

/// Options for `jpegRepresentation` and the like.
public struct CIImageRepresentationOption: RawRepresentable, Hashable, Sendable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    /// JPEG quality, 0...1 (`kCGImageDestinationLossyCompressionQuality`).
    public static let lossyCompressionQuality = CIImageRepresentationOption(rawValue: "kCGImageDestinationLossyCompressionQuality")
}

/// Renders images, on the CPU (there's no GPU path here). Thread-safe, as on iOS.
open class CIContext: NSObject, @unchecked Sendable {
    public let options: [CIContextOption: Any]
    /// The Core Graphics context `draw(_:in:from:)` draws into.
    let cgContext: CGContext?

    public init(options: [CIContextOption: Any]? = nil) {
        self.options = options ?? [:]
        cgContext = nil
        super.init()
    }

    /// A context that draws into a Core Graphics context with `draw(_:in:from:)`.
    public init(cgContext cgctx: CGContext, options: [CIContextOption: Any]? = nil) {
        self.options = options ?? [:]
        cgContext = cgctx
        super.init()
    }

    public override convenience init() { self.init(options: nil) }

    open var workingColorSpace: CGColorSpace? {
        options[.workingColorSpace].map { $0 as! CGColorSpace } ?? CGColorSpace(name: CGColorSpace.sRGB)
    }
    open var workingFormat: CIFormat { .RGBA8 }

    /// Renders the part of the image inside `fromRect` (rounded out to whole pixels); nil when the rectangle is
    /// empty or infinite.
    open func createCGImage(_ image: CIImage, from fromRect: CGRect) -> CGImage? {
        guard let rect = PixelRect(covering: fromRect), !rect.isEmpty, rect.width * rect.height <= 1 << 28 else { return nil }
        return CGImage(bitmap: image.recipe.render(rect).bitmap())
    }

    open func createCGImage(_ image: CIImage, from fromRect: CGRect, format: CIFormat, colorSpace: CGColorSpace?) -> CGImage? {
        createCGImage(image, from: fromRect)
    }

    open func createCGImage(_ image: CIImage, from fromRect: CGRect, format: CIFormat, colorSpace: CGColorSpace?, deferred: Bool) -> CGImage? {
        createCGImage(image, from: fromRect)
    }

    /// Writes premultiplied RGBA (or BGRA, for `.BGRA8`) pixels of `bounds`, top row first, `rowBytes` apart.
    open func render(_ image: CIImage, toBitmap data: UnsafeMutableRawPointer, rowBytes: Int, bounds: CGRect, format: CIFormat,
                     colorSpace: CGColorSpace?) {
        guard let cg = createCGImage(image, from: bounds) else { return }
        let bitmap = cg.bitmap
        let out = data.assumingMemoryBound(to: UInt8.self)
        for y in 0..<bitmap.height {
            for x in 0..<bitmap.width {
                let s = (y * bitmap.width + x) * 4, d = y * rowBytes + x * 4
                out[d] = bitmap.pixels[format == .BGRA8 ? s + 2 : s]
                out[d + 1] = bitmap.pixels[s + 1]
                out[d + 2] = bitmap.pixels[format == .BGRA8 ? s : s + 2]
                out[d + 3] = bitmap.pixels[s + 3]
            }
        }
    }

    /// Kept for the API: nothing is cached.
    open func clearCaches() {}
    open func reclaimResources() {}

    // MARK: Files

    private func encode(_ image: CIImage, _ format: ImageFileFormat, quality: Int) -> Data? {
        guard let cg = createCGImage(image, from: image.extent) else { return nil }
        return SystemPlatforms.current?.encodeImage(cg.bitmap, format: format, quality: quality).map { Data($0) }
    }

    private static func quality(_ options: [CIImageRepresentationOption: Any]) -> Int {
        let q = (options[.lossyCompressionQuality] as? Double) ?? (options[.lossyCompressionQuality] as? CGFloat).map(Double.init)
            ?? (options[.lossyCompressionQuality] as? Float).map(Double.init) ?? 0.9
        return Int((max(0, min(1, q)) * 100).rounded())
    }

    /// The image as a JPEG file, through the system's encoder (`AndroidBitmap_compress`); nil without one.
    open func jpegRepresentation(of image: CIImage, colorSpace: CGColorSpace, options: [CIImageRepresentationOption: Any] = [:]) -> Data? {
        encode(image, .jpeg, quality: Self.quality(options))
    }

    open func pngRepresentation(of image: CIImage, format: CIFormat, colorSpace: CGColorSpace,
                                options: [CIImageRepresentationOption: Any] = [:]) -> Data? {
        encode(image, .png, quality: 100)
    }

    /// HEIF isn't encodable on Android: nil.
    open func heifRepresentation(of image: CIImage, format: CIFormat, colorSpace: CGColorSpace,
                                 options: [CIImageRepresentationOption: Any] = [:]) -> Data? { nil }

    open func writeJPEGRepresentation(of image: CIImage, to url: URL, colorSpace: CGColorSpace,
                                      options: [CIImageRepresentationOption: Any] = [:]) throws {
        guard let data = jpegRepresentation(of: image, colorSpace: colorSpace, options: options) else { throw Self.encodingError }
        try data.write(to: url)
    }

    open func writePNGRepresentation(of image: CIImage, to url: URL, format: CIFormat, colorSpace: CGColorSpace,
                                     options: [CIImageRepresentationOption: Any] = [:]) throws {
        guard let data = pngRepresentation(of: image, format: format, colorSpace: colorSpace, options: options) else { throw Self.encodingError }
        try data.write(to: url)
    }

    static var encodingError: NSError {
        NSError(domain: "CIContextErrorDomain", code: -1, userInfo: [NSLocalizedDescriptionKey: "The system has no encoder for the image"])
    }
}

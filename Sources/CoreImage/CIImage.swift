import Foundation
import CoreGraphics
import Rasterizer
import UIKitPlatform

/// The pixel formats Core Image names. Rendering here is always 8-bit RGBA; the others are accepted and treated
/// as it.
public struct CIFormat: RawRepresentable, Hashable, Sendable {
    public var rawValue: Int32
    public init(rawValue: Int32) { self.rawValue = rawValue }
    public static let ARGB8 = CIFormat(rawValue: 0x1000)
    public static let BGRA8 = CIFormat(rawValue: 0x1001)
    public static let RGBA8 = CIFormat(rawValue: 0x1002)
    public static let ABGR8 = CIFormat(rawValue: 0x1003)
    public static let RGBAh = CIFormat(rawValue: 0x1004)
    public static let RGBAf = CIFormat(rawValue: 0x1005)
    public static let A8 = CIFormat(rawValue: 0x1006)
    public static let L8 = CIFormat(rawValue: 0x1007)
}

/// Options for making an image (`CIImage(cgImage:options:)` and so on): kept for the API.
public struct CIImageOption: RawRepresentable, Hashable, Sendable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let colorSpace = CIImageOption(rawValue: "kCIImageColorSpace")
    public static let properties = CIImageOption(rawValue: "kCIImageProperties")
    public static let applyOrientationProperty = CIImageOption(rawValue: "kCIImageApplyOrientationProperty")
    public static let nearestSampling = CIImageOption(rawValue: "kCIImageNearestSampling")
}

/// An image as a recipe: a source (a bitmap or a color) and the operations on it. Nothing is computed until a
/// `CIContext` renders it. Its coordinates have the origin at the bottom left, as on iOS.
open class CIImage: NSObject, @unchecked Sendable {
    let recipe: Recipe
    private let _cgImage: CGImage?
    private let _properties: [String: Any]
    /// The headroom and average light level set with `settingContentHeadroom` and the like; nil when unknown.
    var _headroom: Float?
    var _averageLightLevel: Float?

    init(recipe: Recipe, cgImage: CGImage? = nil, properties: [String: Any] = [:]) {
        self.recipe = recipe
        _cgImage = cgImage
        _properties = properties
        super.init()
    }

    /// An empty image.
    public override convenience init() { self.init(recipe: .empty) }

    public convenience init(cgImage image: CGImage) { self.init(recipe: .bitmap(image), cgImage: image) }

    public convenience init(cgImage image: CGImage, options: [CIImageOption: Any]? = nil) {
        let properties = options?[.properties] as? [String: Any] ?? [:]
        let nearest = options?[.nearestSampling] as? Bool ?? false
        self.init(recipe: nearest ? .sampling(.bitmap(image), .nearest) : .bitmap(image), cgImage: image, properties: properties)
    }

    /// An image of infinite extent filled with the color.
    public convenience init(color: CIColor) { self.init(recipe: .color(color.premultiplied)) }

    /// An image of the bitmap's pixels: premultiplied RGBA, 8 bits per channel, `bytesPerRow` apart, top row first.
    public convenience init(bitmapData data: Data, bytesPerRow: Int, size: CGSize, format: CIFormat, colorSpace: CGColorSpace?) {
        let w = Int(size.width), h = Int(size.height)
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        data.withUnsafeBytes { raw in
            for y in 0..<h where (y + 1) * bytesPerRow <= raw.count || y * bytesPerRow + w * 4 <= raw.count {
                for x in 0..<(w * 4) { pixels[y * w * 4 + x] = raw[y * bytesPerRow + x] }
            }
        }
        if format == .BGRA8 || format == .ARGB8 {
            for i in stride(from: 0, to: pixels.count, by: 4) {
                if format == .BGRA8 { pixels.swapAt(i, i + 2) } else {
                    let a = pixels[i]
                    pixels[i] = pixels[i + 1]; pixels[i + 1] = pixels[i + 2]; pixels[i + 2] = pixels[i + 3]; pixels[i + 3] = a
                }
            }
        }
        self.init(cgImage: CGImage(bitmap: Bitmap(width: w, height: h, pixels: pixels)))
    }

    /// A PNG, JPEG, WebP or HEIF file's image, decoded by the platform (nil on a host without a decoder).
    public convenience init?(data: Data) {
        guard let bitmap = Platforms.current?.decodeImage([UInt8](data)) else { return nil }
        self.init(cgImage: CGImage(bitmap: bitmap))
    }

    public convenience init?(data: Data, options: [CIImageOption: Any]? = nil) {
        self.init(data: data)
    }

    public convenience init?(contentsOf url: URL) {
        guard let data = try? Data(contentsOf: url) else { return nil }
        self.init(data: data)
    }

    public convenience init?(contentsOf url: URL, options: [CIImageOption: Any]? = nil) {
        self.init(contentsOf: url)
    }

    public static func empty() -> CIImage { CIImage() }

    public static var black: CIImage { CIImage(color: .black) }
    public static var white: CIImage { CIImage(color: .white) }
    public static var gray: CIImage { CIImage(color: .gray) }
    public static var red: CIImage { CIImage(color: .red) }
    public static var green: CIImage { CIImage(color: .green) }
    public static var blue: CIImage { CIImage(color: .blue) }
    public static var cyan: CIImage { CIImage(color: .cyan) }
    public static var magenta: CIImage { CIImage(color: .magenta) }
    public static var yellow: CIImage { CIImage(color: .yellow) }
    public static var clear: CIImage { CIImage(color: .clear) }

    // MARK: Properties

    /// The rectangle the image covers: infinite for a color or a clamped image, null for an empty one.
    open var extent: CGRect { recipe.extent }
    /// The bitmap the image was made from, if it was made from one.
    open var cgImage: CGImage? { _cgImage }
    open var properties: [String: Any] { _properties }
    /// sRGB for an image made from a bitmap; nil for the others, as on iOS.
    open var colorSpace: CGColorSpace? { _cgImage == nil ? nil : CGColorSpace(name: CGColorSpace.sRGB) }
    open var url: URL? { nil }

    open override var description: String { "<CIImage extent \(extent)>" }

    // MARK: Making new images

    open func cropped(to rect: CGRect) -> CIImage { CIImage(recipe: .crop(recipe, rect)) }

    /// Extends the edge pixels outward forever.
    open func clampedToExtent() -> CIImage {
        let e = extent
        if e.isInfinite || e.isNull { return self }
        return CIImage(recipe: .clamp(recipe, e))
    }

    open func clamped(to rect: CGRect) -> CIImage { CIImage(recipe: .clamp(.crop(recipe, rect), rect)) }

    open func transformed(by matrix: CGAffineTransform) -> CIImage {
        matrix.isIdentity ? self : CIImage(recipe: .transform(recipe, matrix, highQuality: false))
    }

    /// With `highQualityDownsample`, shrinking averages more of the source's pixels.
    open func transformed(by matrix: CGAffineTransform, highQualityDownsample: Bool) -> CIImage {
        matrix.isIdentity ? self : CIImage(recipe: .transform(recipe, matrix, highQuality: highQualityDownsample))
    }

    /// The image turned or flipped by an EXIF orientation (1 to 8), its extent kept at the origin.
    open func oriented(forExifOrientation orientation: Int32) -> CIImage {
        let e = extent
        guard !e.isInfinite, !e.isNull, (2...8).contains(orientation) else { return self }
        return transformed(by: orientationTransform(forExifOrientation: orientation))
    }

    /// The transform `oriented(forExifOrientation:)` applies: identity for 1, an invalid value or an infinite image.
    open func orientationTransform(forExifOrientation orientation: Int32) -> CGAffineTransform {
        let e = extent
        guard !e.isInfinite, !e.isNull, (2...8).contains(orientation) else { return .identity }
        let w = e.width, h = e.height
        let t: CGAffineTransform
        switch orientation {
        case 2: t = CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: w, ty: 0)
        case 3: t = CGAffineTransform(a: -1, b: 0, c: 0, d: -1, tx: w, ty: h)
        case 4: t = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: h)
        case 5: t = CGAffineTransform(a: 0, b: -1, c: -1, d: 0, tx: h, ty: w)
        case 6: t = CGAffineTransform(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: w)
        case 7: t = CGAffineTransform(a: 0, b: 1, c: 1, d: 0, tx: 0, ty: 0)
        default: t = CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: h, ty: 0)
        }
        return CGAffineTransform(translationX: -e.minX, y: -e.minY).concatenating(t)
    }

    open func composited(over dest: CIImage) -> CIImage { CIImage(recipe: .sourceOver(recipe, dest.recipe)) }

    open func applyingGaussianBlur(sigma: Double) -> CIImage { CIImage(recipe: .blur(recipe, sigma: sigma)) }

    /// The named filter with this image as `inputImage`; the image itself for a filter Android doesn't have.
    open func applyingFilter(_ filterName: String, parameters params: [String: Any]) -> CIImage {
        guard let filter = CIFilter(name: filterName) else { return self }
        filter.setValue(self, forKey: kCIInputImageKey)
        for (key, value) in params { filter.setValue(value, forKey: key) }
        return filter.outputImage ?? self
    }

    open func applyingFilter(_ filterName: String) -> CIImage { applyingFilter(filterName, parameters: [:]) }

    open func samplingLinear() -> CIImage { CIImage(recipe: .sampling(recipe, .linear), cgImage: _cgImage, properties: _properties) }
    open func samplingNearest() -> CIImage { CIImage(recipe: .sampling(recipe, .nearest), cgImage: _cgImage, properties: _properties) }

    /// Opaque: each pixel's color unpremultiplied, with alpha 1.
    open func settingAlphaOne(in extent: CGRect) -> CIImage { CIImage(recipe: .crop(.alphaOne(recipe), extent)) }

    /// Kept for the API: nothing is cached between renders.
    open func insertingIntermediate() -> CIImage { self }
    open func insertingIntermediate(cache: Bool) -> CIImage { self }

    open func settingProperties(_ properties: [AnyHashable: Any]) -> CIImage {
        var p: [String: Any] = [:]
        for (k, v) in properties { if let key = k as? String { p[key] = v } }
        return CIImage(recipe: recipe, cgImage: _cgImage, properties: p)
    }

    /// The same image, with what's kept besides the recipe (bitmap, properties, headroom).
    private func with(_ recipe: Recipe) -> CIImage {
        let image = CIImage(recipe: recipe, cgImage: _cgImage, properties: _properties)
        image._headroom = _headroom
        image._averageLightLevel = _averageLightLevel
        return image
    }

    // MARK: Alpha and color spaces

    /// Whether every pixel inside the extent is known to be opaque.
    open var isOpaque: Bool { recipe.isOpaque }

    /// Multiplies each pixel's color by its alpha.
    open func premultiplyingAlpha() -> CIImage { CIImage(recipe: .premultiply(recipe)) }

    /// Divides each pixel's color by its alpha.
    open func unpremultiplyingAlpha() -> CIImage { CIImage(recipe: .unpremultiply(recipe)) }

    /// The colors as CIE L*a*b*: L (0...100) in red, a and b in green and blue.
    open func convertingWorkingSpaceToLab() -> CIImage { CIImage(recipe: .lab(recipe, toLab: true)) }

    /// The inverse of `convertingWorkingSpaceToLab()`.
    open func convertingLabToWorkingSpace() -> CIImage { CIImage(recipe: .lab(recipe, toLab: false)) }

    /// The image itself: colors are always taken as sRGB here (see docs/frameworks/coreimage.md).
    open func matchedToWorkingSpace(from colorSpace: CGColorSpace) -> CIImage? { self }

    /// The image itself: colors are always taken as sRGB here (see docs/frameworks/coreimage.md).
    open func matchedFromWorkingSpace(to colorSpace: CGColorSpace) -> CIImage? { self }

    /// Kept for the API: nothing is cached between renders.
    open func insertingTiledIntermediate() -> CIImage { self }

    // MARK: Dynamic range

    /// How much brighter than standard white the image goes: 1 for an image made from an 8-bit bitmap or a color,
    /// the value set with `settingContentHeadroom(_:)`, else 0 (unknown).
    open var contentHeadroom: Float {
        if let _headroom { return _headroom }
        switch recipe {
        case .bitmap, .color, .sampling(.bitmap, _): return 1
        default: return 0
        }
    }

    /// The average light level set with `settingContentAverageLightLevel(_:)`; 0 when unknown.
    open var contentAverageLightLevel: Float { _averageLightLevel ?? 0 }

    open func settingContentHeadroom(_ headroom: Float) -> CIImage {
        let image = with(recipe)
        image._headroom = headroom > 0 ? max(1, headroom) : nil
        return image
    }

    open func settingContentAverageLightLevel(_ average: Float) -> CIImage {
        let image = with(recipe)
        image._averageLightLevel = average > 0 ? average : nil
        return image
    }

    // MARK: Auto adjustment

    open func autoAdjustmentFilters() -> [CIFilter] { autoAdjustmentFilters(options: nil) }

    /// Filters that improve the image: a `CIColorControls` that stretches its contrast and centers its brightness,
    /// when that's needed. Red-eye and face-based adjustments aren't done here; `.enhance: false` returns none.
    open func autoAdjustmentFilters(options: [CIImageAutoAdjustmentOption: Any]? = nil) -> [CIFilter] {
        if (options?[.enhance] as? Bool) == false { return [] }
        let e = extent
        guard !e.isNull, !e.isInfinite, e.width >= 1, e.height >= 1 else { return [] }
        // Measure luminance on a small copy.
        let scale = min(1, 64 / max(e.width, e.height))
        let small = transformed(by: CGAffineTransform(translationX: -e.minX, y: -e.minY).scaledBy(x: scale, y: scale),
                                highQualityDownsample: true)
        guard let rect = PixelRect(covering: small.extent), !rect.isEmpty else { return [] }
        let plane = small.recipe.render(rect)
        var lumas: [Float] = []
        lumas.reserveCapacity(rect.width * rect.height)
        for i in stride(from: 0, to: plane.data.count, by: 4) where plane.data[i + 3] > 0.01 {
            let a = plane.data[i + 3]
            lumas.append((0.2126 * plane.data[i] + 0.7152 * plane.data[i + 1] + 0.0722 * plane.data[i + 2]) / a)
        }
        guard lumas.count > 4 else { return [] }
        lumas.sort()
        let low = lumas[lumas.count / 100], high = lumas[lumas.count - 1 - lumas.count / 100]
        let mean = lumas.reduce(0, +) / Float(lumas.count)
        let spread = max(0.05, high - low)
        let contrast = min(1.6, max(1, 0.9 / spread))
        let brightness = max(-0.25, min(0.25, (0.5 - mean) * 0.5))
        guard contrast > 1.02 || abs(brightness) > 0.02 else { return [] }
        guard let filter = CIFilter(name: "CIColorControls") else { return [] }
        filter.setValue(Double(contrast), forKey: kCIInputContrastKey)
        filter.setValue(Double(brightness), forKey: kCIInputBrightnessKey)
        filter.setValue(1.05, forKey: kCIInputSaturationKey)
        return [filter]
    }
}

extension Recipe {
    /// Whether every pixel inside the extent is opaque, as far as the recipe tells without rendering it.
    var isOpaque: Bool {
        switch self {
        case .empty: return false
        case .color(let c): return c.w >= 1
        case .alphaOne: return true
        case .bitmap(let cg):
            let px = cg.bitmap.pixels
            var i = 3
            while i < px.count {
                if px[i] != 255 { return false }
                i += 4
            }
            return true
        case .crop(let child, _), .clamp(let child, _), .sampling(let child, _), .colorControls(let child, _, _, _),
             .exposure(let child, _), .invert(let child), .premultiply(let child), .unpremultiply(let child), .lab(let child, _):
            return child.isOpaque
        case .sourceOver(let top, let bottom):
            return bottom.isOpaque && (top.extent.isNull || bottom.extent.contains(top.extent) || top.isOpaque)
        default:
            return false
        }
    }
}

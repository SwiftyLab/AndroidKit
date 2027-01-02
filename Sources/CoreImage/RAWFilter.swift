import Foundation
import CoreGraphics

/// A camera RAW file's image, with exposure, contrast, sharpness, scale and a linear-space filter applied.
/// The file is decoded by the platform's image decoder (on Android, DNG files on devices whose decoder reads
/// them), which already develops the sensor data; the adjustments are then made on that image. The
/// `is...Supported` properties say which ones do something here.
open class CIRAWFilter: CIFilter, @unchecked Sendable {
    private let decoded: CIImage

    private init(decoded: CIImage) {
        self.decoded = decoded
        super.init()
        name = "CIRAWFilter"
    }

    public required init?(coder: NSCoder) { return nil }

    /// Nil when the platform can't decode the data.
    public convenience init?(imageData data: Data, identifierHint: String?) {
        guard let image = CIImage(data: data) else { return nil }
        self.init(decoded: image)
    }

    /// Nil when the file can't be read or decoded.
    public convenience init?(imageURL url: URL) {
        guard let data = try? Data(contentsOf: url), let image = CIImage(data: data) else { return nil }
        self.init(decoded: image)
    }

    // MARK: What's supported

    /// No camera is listed: support depends on the device's decoder, not on a camera list.
    open class var supportedCameraModels: [String] { [] }
    open class func supportedCameraModels(with version: CIRAWDecoderVersion) -> [String] { [] }
    open var supportedDecoderVersions: [CIRAWDecoderVersion] { [.none] }
    open var decoderVersion: CIRAWDecoderVersion = .none

    /// Completes at once: there's nothing to download.
    @discardableResult
    open class func downloadAllResources(timeout: TimeInterval, completionHandler: @escaping ((any Error)?) -> Void) -> Progress {
        let progress = Progress(totalUnitCount: 1)
        progress.completedUnitCount = 1
        completionHandler(nil)
        return progress
    }

    @discardableResult
    open func downloadResources(timeout: TimeInterval, completionHandler: @escaping ((any Error)?) -> Void) -> Progress {
        Self.downloadAllResources(timeout: timeout, completionHandler: completionHandler)
    }

    open var isContrastSupported: Bool { true }
    open var isSharpnessSupported: Bool { true }
    open var isColorNoiseReductionSupported: Bool { false }
    open var isLuminanceNoiseReductionSupported: Bool { false }
    open var isDespeckleSupported: Bool { false }
    open var isDetailSupported: Bool { false }
    open var isHighlightRecoverySupported: Bool { false }
    open var isLensCorrectionSupported: Bool { false }
    open var isLocalToneMapSupported: Bool { false }
    open var isMoireReductionSupported: Bool { false }

    // MARK: The file

    /// The decoded image's size in pixels.
    open var nativeSize: CGSize { decoded.extent.size }
    /// None: the platform decoder doesn't return the file's metadata.
    open var properties: [AnyHashable: Any] { [:] }
    /// Nil: embedded previews and mattes aren't read.
    open var previewImage: CIImage? { nil }
    open var portraitEffectsMatte: CIImage? { nil }
    open var semanticSegmentationGlassesMatte: CIImage? { nil }
    open var semanticSegmentationHairMatte: CIImage? { nil }
    open var semanticSegmentationSkinMatte: CIImage? { nil }
    open var semanticSegmentationSkyMatte: CIImage? { nil }
    open var semanticSegmentationTeethMatte: CIImage? { nil }

    // MARK: Adjustments that apply

    /// Stops of exposure, added to `baselineExposure`.
    open var exposure: Float = 0
    /// 0 here: the decoder has already applied the file's baseline exposure.
    open var baselineExposure: Float = 0
    /// How much of the decoder's tone curve to keep: 1 keeps it, 0 shows the image's linear values.
    open var boostAmount: Float = 1
    /// Added to a contrast of 1.
    open var contrastAmount: Float = 0
    /// An unsharp mask's intensity.
    open var sharpnessAmount: Float = 0
    /// The output's scale: 1 for the native size.
    open var scaleFactor: Float = 1
    /// Applied to the image's linear values, between decoding and the tone curve.
    open var linearSpaceFilter: CIFilter?
    /// How the output is turned. `.up`: the platform decoder has already applied the file's own orientation.
    open var orientation: CGImagePropertyOrientation = .up

    // MARK: Kept, without an effect here

    open var boostShadowAmount: Float = 1
    open var colorNoiseReductionAmount: Float = 0
    open var luminanceNoiseReductionAmount: Float = 0
    open var despeckleAmount: Float = 0
    open var detailAmount: Float = 0
    open var moireReductionAmount: Float = 0
    open var localToneMapAmount: Float = 0
    open var extendedDynamicRangeAmount: Float = 0
    open var shadowBias: Float = 0
    open var neutralTemperature: Float = 6500
    open var neutralTint: Float = 0
    open var neutralChromaticity: CGPoint = CGPoint(x: 0.3127, y: 0.3290)
    open var neutralLocation: CGPoint = .zero
    open var isDraftModeEnabled = false
    open var isGamutMappingEnabled = true
    open var isHighlightRecoveryEnabled = false
    open var isLensCorrectionEnabled = false

    open override var outputImage: CIImage? {
        var image = decoded
        if let linearSpaceFilter, let toLinear = CIFilter(name: "CISRGBToneCurveToLinear"), let toSRGB = CIFilter(name: "CILinearToSRGBToneCurve") {
            toLinear.setValue(image, forKey: kCIInputImageKey)
            linearSpaceFilter.setValue(toLinear.outputImage, forKey: kCIInputImageKey)
            toSRGB.setValue(linearSpaceFilter.outputImage, forKey: kCIInputImageKey)
            image = toSRGB.outputImage ?? image
        }
        if boostAmount < 1, let toLinear = CIFilter(name: "CISRGBToneCurveToLinear"), let dissolve = CIFilter(name: "CIDissolveTransition") {
            toLinear.setValue(image, forKey: kCIInputImageKey)
            dissolve.setValue(toLinear.outputImage, forKey: kCIInputImageKey)
            dissolve.setValue(image, forKey: kCIInputTargetImageKey)
            dissolve.setValue(Double(max(0, boostAmount)), forKey: kCIInputTimeKey)
            image = (dissolve.outputImage ?? image).cropped(to: decoded.extent)
        }
        let ev = exposure + baselineExposure
        if ev != 0 { image = CIImage(recipe: .exposure(image.recipe, ev: ev)) }
        if contrastAmount != 0 {
            image = CIImage(recipe: .colorControls(image.recipe, saturation: 1, brightness: 0, contrast: max(0, 1 + contrastAmount)))
        }
        if sharpnessAmount > 0, let sharpen = CIFilter(name: "CIUnsharpMask") {
            sharpen.setValue(image, forKey: kCIInputImageKey)
            sharpen.setValue(Double(sharpnessAmount), forKey: kCIInputIntensityKey)
            image = sharpen.outputImage ?? image
        }
        if orientation != .up { image = image.oriented(orientation) }
        if scaleFactor > 0, scaleFactor != 1 {
            let s = CGFloat(scaleFactor)
            image = image.transformed(by: CGAffineTransform(scaleX: s, y: s), highQualityDownsample: true)
        }
        return image
    }
}

extension CIFilter {
    /// None: see `CIRAWFilter.supportedCameraModels`.
    public class func supportedRawCameraModels() -> [String]! { [] }
}

extension CIImage {
    /// The image brightened by an HDR gain map: each color is multiplied by 2^(gain × log2 `headroom`), the gain
    /// map stretched over the image. The result's `contentHeadroom` is `headroom`; it goes past 1 only into float
    /// render destinations that aren't clamped.
    public func applyingGainMap(_ gainmap: CIImage, headroom: Float) -> CIImage {
        let e = extent, g = gainmap.extent
        guard !e.isNull, !e.isInfinite, !g.isNull, !g.isInfinite, g.width > 0, g.height > 0, headroom > 1 else { return self }
        let stretched = gainmap.transformed(by: CGAffineTransform(translationX: -g.minX, y: -g.minY)
            .concatenating(CGAffineTransform(scaleX: e.width / g.width, y: e.height / g.height))
            .concatenating(CGAffineTransform(translationX: e.minX, y: e.minY)))
        let stops = log2(Double(headroom))
        func boost(_ g: Float) -> Float { Float(pow(2, Double(g) * stops)) }
        let result = CIImage(recipe: .combine([recipe, stretched.clampedToExtent().cropped(to: e).recipe], extent: e) { c in
            let gain = c[1].w > 0 ? SIMD3(c[1].x, c[1].y, c[1].z) / c[1].w : .zero
            let k = SIMD3(boost(gain.x), boost(gain.y), boost(gain.z))
            return SIMD4(SIMD3(c[0].x, c[0].y, c[0].z) * k, c[0].w)
        })
        result._headroom = headroom
        return result
    }

    /// With the gain map's `contentHeadroom` when it's set above 1, else a headroom of 4 (two stops).
    public func applyingGainMap(_ gainmap: CIImage) -> CIImage {
        applyingGainMap(gainmap, headroom: gainmap._headroom.flatMap { $0 > 1 ? $0 : nil } ?? 4)
    }
}

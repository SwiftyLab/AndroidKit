import CoreImage
import UIKit

/// Steps through the built-in filters by name: each applied to the sample picture (or rendered, for a generator).
final class CryptoImageGalleryViewController: CryptoImageStackViewController {
    private let context = CIContext()
    private let base = cryptoImageSamplePicture()
    private var pictureView: UIImageView!
    private var nameLabel: UILabel!
    private var gainLabel: UILabel!
    private var index = 0

    /// Each filter with the inputs that make it visible on the picture.
    private lazy var filters: [(String, [String: Any])] = {
        let mask = CIFilter(name: "CIRadialGradient", parameters: [kCIInputCenterKey: CIVector(x: 120, y: 75), kCIInputRadius0Key: 30.0,
                                                                   kCIInputRadius1Key: 80.0])?.outputImage ?? base
        let backdrop = CIImage(color: CIColor(red: 0.2, green: 0.3, blue: 0.9)).cropped(to: base.extent)
        return [
            ("CISepiaTone", [:]), ("CIColorMonochrome", [:]), ("CIFalseColor", [:]), ("CIHueAdjust", [kCIInputAngleKey: 2.0]),
            ("CIVibrance", [kCIInputAmountKey: 1.0]), ("CIColorPosterize", ["inputLevels": 3.0]), ("CIColorThresholdOtsu", [:]),
            ("CIToneCurve", ["inputPoint1": CIVector(x: 0.25, y: 0.1), "inputPoint3": CIVector(x: 0.75, y: 0.9)]),
            ("CIPhotoEffectNoir", [:]), ("CIPhotoEffectChrome", [:]), ("CIPhotoEffectInstant", [:]), ("CIPhotoEffectFade", [:]),
            ("CIPixellate", [kCIInputScaleKey: 10.0]), ("CIDiscBlur", [kCIInputRadiusKey: 4.0]), ("CIBoxBlur", [kCIInputRadiusKey: 5.0]),
            ("CIMedianFilter", [:]), ("CIMorphologyMaximum", [kCIInputRadiusKey: 3.0]), ("CIUnsharpMask", [kCIInputIntensityKey: 2.0]),
            ("CIConvolution3X3", [kCIInputWeightsKey: CIVector(_values: [-1, -1, -1, -1, 8, -1, -1, -1, -1])]),
            ("CIVignette", [kCIInputIntensityKey: 1.5]),
            ("CIVignetteEffect", [kCIInputCenterKey: CIVector(x: 120, y: 75), kCIInputRadiusKey: 60.0]),
            ("CIOverlayBlendMode", [kCIInputBackgroundImageKey: backdrop]), ("CIHueBlendMode", [kCIInputBackgroundImageKey: backdrop]),
            ("CIBlendWithMask", [kCIInputBackgroundImageKey: backdrop, kCIInputMaskImageKey: mask]),
            ("CIDissolveTransition", [kCIInputTargetImageKey: backdrop, kCIInputTimeKey: 0.5]),
            ("CILinearGradient", [kCIInputPoint0Key: CIVector(x: 0, y: 0), kCIInputPoint1Key: CIVector(x: 240, y: 150),
                                  kCIInputColor0Key: CIColor(red: 1, green: 0.5, blue: 0), kCIInputColor1Key: CIColor(red: 0.2, green: 0, blue: 0.6)]),
            ("CICheckerboardGenerator", [kCIInputWidthKey: 20.0]), ("CIStripesGenerator", [kCIInputWidthKey: 12.0]),
            ("CIRandomGenerator", [:]),
        ]
    }()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Filter gallery"
        header("CIFilter(name:)")
        pictureView = imageView(height: 150)
        nameLabel = resultLabel()
        _ = button("Previous filter") { [weak self] in self?.step(-1) }
        _ = button("Next filter") { [weak self] in self?.step(1) }
        header("applyingGainMap(_:headroom:)")
        gainLabel = resultLabel()
        update()
        showGainMap()
    }

    private func step(_ delta: Int) {
        index = (index + delta + filters.count) % filters.count
        update()
    }

    private func update() {
        let (name, parameters) = filters[index]
        guard let filter = CIFilter(name: name) else {
            nameLabel.text = "\(name) isn't available"
            return
        }
        let isGenerator = filter.attributes[kCIAttributeFilterCategories].flatMap { $0 as? [String] }?.contains(kCICategoryGenerator) ?? false
        if !isGenerator { filter.setValue(base, forKey: kCIInputImageKey) }
        for (key, value) in parameters { filter.setValue(value, forKey: key) }
        let start = Date()
        let output = filter.outputImage ?? base
        pictureView.image = cryptoImageRender(output, context, rect: base.extent)
        let ms = Int(Date().timeIntervalSince(start) * 1000)
        nameLabel.text = "\(CIFilter.localizedName(forFilterName: name) ?? name) (\(index + 1) of \(filters.count)), \(ms) ms\n"
            + (CIFilter.localizedDescription(forFilterName: name) ?? "")
    }

    private func showGainMap() {
        // A gain map brighter at the center, applied with two stops of headroom and read back as floats.
        let gain = CIFilter(name: "CIRadialGradient", parameters: [kCIInputCenterKey: CIVector(x: 120, y: 75), kCIInputRadius0Key: 0.0,
                                                                   kCIInputRadius1Key: 120.0])?.outputImage?.cropped(to: base.extent) ?? base
        let hdr = base.applyingGainMap(gain, headroom: 4)
        var pixel = [Float](repeating: 0, count: 4)
        pixel.withUnsafeMutableBytes { raw in
            let destination = CIRenderDestination(bitmapData: raw.baseAddress!, width: 1, height: 1, bytesPerRow: 16, format: .RGBAf)
            destination.isClamped = false
            _ = try? context.startTask(toRender: hdr, from: CGRect(x: 65, y: 75, width: 1, height: 1), to: destination, at: .zero)
        }
        gainLabel.text = String(format: "Headroom %.1f; the white circle's center reads %.2f, %.2f, %.2f (1 is SDR white)",
                                hdr.contentHeadroom, pixel[0], pixel[1], pixel[2])
    }
}

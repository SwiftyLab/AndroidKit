import CoreImage
import UIKit

/// A small picture to filter: colored bands and circles.
@MainActor func cryptoImageSamplePicture(size: CGSize = CGSize(width: 240, height: 150)) -> CIImage {
    let picture = UIGraphicsImageRenderer(size: size, format: {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return format
    }()).image { _ in
        let colors: [UIColor] = [.systemTeal, .systemIndigo, .systemPink, .systemOrange]
        for (i, color) in colors.enumerated() {
            color.setFill()
            UIRectFill(CGRect(x: CGFloat(i) * size.width / 4, y: 0, width: size.width / 4 + 1, height: size.height))
        }
        UIColor.white.setFill()
        UIBezierPath(ovalIn: CGRect(x: 30, y: 30, width: 70, height: 70)).fill()
        UIColor.systemYellow.setFill()
        UIBezierPath(ovalIn: CGRect(x: 130, y: 50, width: 80, height: 80)).fill()
    }
    guard let cg = picture.cgImage else { return CIImage.empty() }
    return CIImage(cgImage: cg)
}

/// Renders an image with a shared software context.
@MainActor func cryptoImageRender(_ image: CIImage, _ context: CIContext, rect: CGRect? = nil) -> UIImage? {
    guard let cg = context.createCGImage(image, from: rect ?? image.extent) else { return nil }
    return UIImage(cgImage: cg)
}

/// A blur and color controls on a picture, then a blend kernel with a second picture.
final class CryptoImageFiltersViewController: CryptoImageStackViewController {
    private let context = CIContext()
    private let base = cryptoImageSamplePicture()
    private let blurSlider = UISlider(), saturationSlider = UISlider()
    private var pictureView: UIImageView!
    private var blendedView: UIImageView!
    private var infoLabel: UILabel!
    private var blendLabel: UILabel!
    private var blendIndex = 0
    private var orientedView: UIImageView!
    private var orientedLabel: UILabel!
    private var orientationIndex = 0
    private let orientations: [(String, CGImagePropertyOrientation)] = [
        ("up", .up), ("right", .right), ("down", .down), ("left", .left), ("upMirrored", .upMirrored), ("leftMirrored", .leftMirrored),
    ]

    private let blends: [(String, CIBlendKernel)] = [
        ("multiply", .multiply), ("screen", .screen), ("overlay", .overlay), ("softLight", .softLight),
        ("difference", .difference), ("exclusion", .exclusion), ("colorDodge", .colorDodge), ("colorBurn", .colorBurn),
        ("hue", .hue), ("saturation", .saturation), ("color", .color), ("luminosity", .luminosity),
        ("darkerColor", .darkerColor), ("lighterColor", .lighterColor), ("sourceAtop", .sourceAtop), ("exclusiveOr", .exclusiveOr),
    ]

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Filters and blends"
        header("CIGaussianBlur and CIColorControls")
        pictureView = imageView(height: 150)
        for (slider, label, range, value) in [(blurSlider, "Blur radius", 0...12, 2), (saturationSlider, "Saturation", 0...2, 1)] as [(UISlider, String, ClosedRange<Float>, Float)] {
            let caption = UILabel()
            caption.text = label
            caption.font = .preferredFont(forTextStyle: .caption1)
            stack.addArrangedSubview(caption)
            slider.minimumValue = range.lowerBound
            slider.maximumValue = range.upperBound
            slider.value = value
            slider.addAction(UIAction { [weak self] _ in self?.updateFilters() }, for: .valueChanged)
            stack.addArrangedSubview(slider)
        }
        infoLabel = resultLabel()

        header("CIBlendKernel")
        blendedView = imageView(height: 150)
        blendLabel = resultLabel()
        _ = button("Next blend mode") { [weak self] in
            guard let self else { return }
            blendIndex = (blendIndex + 1) % blends.count
            updateBlend()
        }

        header("CGImagePropertyOrientation")
        orientedView = imageView(height: 150)
        orientedLabel = resultLabel()
        _ = button("Next orientation") { [weak self] in
            guard let self else { return }
            orientationIndex = (orientationIndex + 1) % orientations.count
            updateOrientation()
        }
        updateFilters()
        updateBlend()
        updateOrientation()
    }

    private func updateOrientation() {
        let (name, orientation) = orientations[orientationIndex]
        let turned = base.oriented(orientation)
        orientedView.image = cryptoImageRender(turned, context)
        orientedLabel.text = "oriented(.\(name)): \(Int(turned.extent.width)) × \(Int(turned.extent.height))"
    }

    private func updateFilters() {
        let start = Date()
        let blur = CIFilter(name: "CIGaussianBlur", parameters: [kCIInputImageKey: base, kCIInputRadiusKey: Double(blurSlider.value)])
        let blurred = blur?.outputImage?.cropped(to: base.extent) ?? base
        let controls = CIFilter(name: "CIColorControls", parameters: [kCIInputImageKey: blurred, kCIInputSaturationKey: Double(saturationSlider.value)])
        let output = controls?.outputImage ?? blurred
        pictureView.image = cryptoImageRender(output, context, rect: base.extent)
        let ms = Int(Date().timeIntervalSince(start) * 1000)
        let names = CIFilter.filterNames(inCategory: kCICategoryBuiltIn).compactMap { CIFilter.localizedName(forFilterName: $0) }
        infoLabel.text = String(format: "radius %.1f, saturation %.2f, rendered in %d ms\n", blurSlider.value, saturationSlider.value, ms)
            + "Built-in filters: " + names.joined(separator: ", ")
    }

    private func updateBlend() {
        let (name, kernel) = blends[blendIndex]
        // A diagonal stripe pattern over the picture, through the blend kernel.
        let stripes = CIImage(color: CIColor(red: 1, green: 0.85, blue: 0.2, alpha: 0.9)).cropped(to: CGRect(x: 0, y: 0, width: 120, height: 150))
            .composited(over: CIImage(color: CIColor(red: 0.2, green: 0.3, blue: 0.9)).cropped(to: base.extent))
        let blended = kernel.apply(foreground: stripes, background: base) ?? base
        blendedView.image = cryptoImageRender(blended, context, rect: base.extent)
        blendLabel.text = "CIBlendKernel.\(name) (\(blendIndex + 1) of \(blends.count))"
    }
}

/// A QR code of what you type, at the chosen error correction level.
final class CryptoImageQRCodeViewController: CryptoImageStackViewController {
    private let context = CIContext()
    private let field = UITextField()
    private let levels = UISegmentedControl(items: ["L", "M", "Q", "H"])
    private var codeView: UIImageView!
    private var infoLabel: UILabel!

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "QR codes"
        field.text = "https://example.com/hello"
        field.borderStyle = .roundedRect
        field.autocapitalizationType = .none
        field.addAction(UIAction { [weak self] _ in self?.update() }, for: .editingChanged)
        stack.addArrangedSubview(field)
        levels.selectedSegmentIndex = 1
        levels.addAction(UIAction { [weak self] _ in self?.update() }, for: .valueChanged)
        stack.addArrangedSubview(levels)
        codeView = imageView(height: 260)
        codeView.backgroundColor = .white
        infoLabel = resultLabel()
        update()
    }

    private func update() {
        let message = Data((field.text ?? "").utf8)
        let level = ["L", "M", "Q", "H"][max(0, levels.selectedSegmentIndex)]
        guard let filter = CIFilter(name: "CIQRCodeGenerator") else {
            infoLabel.text = "No QR code generator"
            return
        }
        filter.setValue(message, forKey: "inputMessage")
        filter.setValue(level, forKey: "inputCorrectionLevel")
        guard let code = filter.outputImage else {
            codeView.image = nil
            infoLabel.text = message.isEmpty ? "Type a message." : "The message is too long for a QR code."
            return
        }
        // One pixel a module: scale up with nearest sampling so the modules stay sharp.
        let scale = max(1, floor(240 / code.extent.width))
        let big = code.samplingNearest().transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        codeView.image = cryptoImageRender(big, context)
        let modules = Int(code.extent.width) - 2
        infoLabel.text = "\(message.count) bytes, level \(level): \(modules)×\(modules) modules (version \((modules - 17) / 4))"
    }
}

/// Quantizes each channel to a number of levels, on the CPU.
final class CryptoImagePosterize: CIImageProcessorKernel {
    override class func formatForInput(at inputIndex: Int32) -> CIFormat { .BGRA8 }
    override class var outputFormat: CIFormat { .BGRA8 }

    override class func process(with inputs: [any CIImageProcessorInput]?, arguments: [String: Any]?, output: any CIImageProcessorOutput) throws {
        guard let input = inputs?.first else { return }
        let levels = max(2, arguments?["levels"] as? Int ?? 4)
        let step = 255 / (levels - 1)
        let width = Int(output.region.width), height = Int(output.region.height)
        for y in 0..<height {
            let src = input.baseAddress.advanced(by: y * input.bytesPerRow).assumingMemoryBound(to: UInt8.self)
            let dst = output.baseAddress.advanced(by: y * output.bytesPerRow).assumingMemoryBound(to: UInt8.self)
            for x in 0..<width * 4 {
                dst[x] = x % 4 == 3 ? src[x] : UInt8(min(255, (Int(src[x]) + step / 2) / step * step))
            }
        }
    }
}

/// An image processor kernel, a render into memory with its statistics, Lab values and a TIFF file.
final class CryptoImageKernelViewController: CryptoImageStackViewController {
    private let context = CIContext()
    private let base = cryptoImageSamplePicture()
    private let levelSlider = UISlider()
    private var pictureView: UIImageView!
    private var statsLabel: UILabel!
    private var fileLabel: UILabel!

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Pixel kernels"
        header("CIImageProcessorKernel: posterize")
        pictureView = imageView(height: 150)
        levelSlider.minimumValue = 2
        levelSlider.maximumValue = 8
        levelSlider.value = 3
        levelSlider.addAction(UIAction { [weak self] _ in self?.update() }, for: .valueChanged)
        stack.addArrangedSubview(levelSlider)
        header("CIRenderDestination")
        statsLabel = resultLabel()
        header("Files")
        fileLabel = resultLabel()
        update()
    }

    private func update() {
        let levels = Int(levelSlider.value.rounded())
        do {
            let posterized = try CryptoImagePosterize.apply(withExtent: base.extent, inputs: [base], arguments: ["levels": levels])
            pictureView.image = cryptoImageRender(posterized, context)

            // Render the centre pixel into float memory, and read its color in Lab.
            var pixel = [Float](repeating: 0, count: 4)
            let center = CGRect(x: base.extent.midX, y: base.extent.midY, width: 1, height: 1)
            let task = try pixel.withUnsafeMutableBytes { raw -> CIRenderTask in
                let destination = CIRenderDestination(bitmapData: raw.baseAddress!, width: 1, height: 1, bytesPerRow: 16, format: .RGBAf)
                destination.isClamped = false
                return try context.startTask(toRender: posterized.convertingWorkingSpaceToLab(), from: center, to: destination, at: .zero)
            }
            let info = try task.waitUntilCompleted()
            statsLabel.text = String(format: "levels %d\ncentre pixel L*a*b* = %.1f, %.1f, %.1f\n", levels, pixel[0], pixel[1], pixel[2])
                + "render: \(info.passCount) passes, \(info.pixelsProcessed) pixel(s), "
                + String(format: "%.2f ms", info.kernelExecutionTime * 1000)
                + "\nopaque: \(posterized.isOpaque ? "yes" : "no"), source opaque: \(base.isOpaque ? "yes" : "no")"

            let tiff = context.tiffRepresentation(of: posterized, format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB())
            let png = context.pngRepresentation(of: posterized, format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB())
            fileLabel.text = "TIFF: \(tiff.map { "\($0.count) bytes, starts " + cryptoImageHex($0.prefix(4)) } ?? "none")\n"
                + "PNG: \(png.map { "\($0.count) bytes" } ?? "no encoder here")"
        } catch {
            statsLabel.text = "Failed: \(error)"
        }
    }
}

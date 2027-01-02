import Foundation
import Testing
import CoreGraphics
import CoreImage

// Blend kernels, image processor kernels, render destinations, accumulators, filter registration and the smaller
// value types of Core Image.

private let context = CIContext()

/// A w×h RGBA8 image (premultiplied) where pixel (x, y) from the top is `color(x, y)`.
private func image(_ w: Int, _ h: Int, _ color: (Int, Int) -> [UInt8]) -> CIImage {
    var bytes: [UInt8] = []
    for y in 0..<h { for x in 0..<w { bytes += color(x, y) } }
    return CIImage(bitmapData: Data(bytes), bytesPerRow: w * 4, size: CGSize(width: w, height: h), format: .RGBA8, colorSpace: nil)
}

private func solid(_ rgba: [UInt8], _ w: Int = 2, _ h: Int = 2) -> CIImage { image(w, h) { _, _ in rgba } }

/// The top-left pixel of the image's extent, RGBA8 premultiplied.
private func first(_ image: CIImage) -> [Int] {
    var out = [UInt8](repeating: 0, count: 4)
    let e = image.extent
    out.withUnsafeMutableBytes {
        context.render(image, toBitmap: $0.baseAddress!, rowBytes: 4, bounds: CGRect(x: e.minX, y: e.maxY - 1, width: 1, height: 1),
                       format: .RGBA8, colorSpace: nil)
    }
    return out.map(Int.init)
}

/// The top-left pixel as unclamped floats, through a float render destination.
private func floats(_ image: CIImage) -> [Float] {
    var out = [Float](repeating: 0, count: 4)
    let e = image.extent
    out.withUnsafeMutableBytes { raw in
        let destination = CIRenderDestination(bitmapData: raw.baseAddress!, width: 1, height: 1, bytesPerRow: 16, format: .RGBAf)
        destination.isClamped = false
        _ = try? context.startTask(toRender: image, from: CGRect(x: e.minX, y: e.maxY - 1, width: 1, height: 1), to: destination, at: .zero)
    }
    return out
}

private func near(_ a: [Int], _ b: [Int], _ tolerance: Int = 2) -> Bool {
    a.count == b.count && zip(a, b).allSatisfy { abs($0 - $1) <= tolerance }
}

@Suite struct BlendKernelTests {
    @Test func separableModes() {
        let fg = solid([255, 0, 0, 255]), bg = solid([128, 128, 128, 255])
        #expect(near(first(CIBlendKernel.multiply.apply(foreground: fg, background: bg)!), [128, 0, 0, 255]))
        #expect(near(first(CIBlendKernel.screen.apply(foreground: fg, background: bg)!), [255, 128, 128, 255]))
        #expect(near(first(CIBlendKernel.difference.apply(foreground: fg, background: bg)!), [127, 128, 128, 255]))
        #expect(near(first(CIBlendKernel.darken.apply(foreground: fg, background: bg)!), [128, 0, 0, 255]))
        #expect(near(first(CIBlendKernel.lighten.apply(foreground: fg, background: bg)!), [255, 128, 128, 255]))
        #expect(near(first(CIBlendKernel.subtract.apply(foreground: fg, background: bg)!), [0, 128, 128, 255]))
    }

    @Test func porterDuffModes() {
        let fg = solid([0, 0, 255, 255]), half = solid([128, 0, 0, 128])
        #expect(near(first(CIBlendKernel.sourceOver.apply(foreground: half, background: fg)!), [128, 0, 127, 255]))
        #expect(near(first(CIBlendKernel.destinationOver.apply(foreground: half, background: fg)!), [0, 0, 255, 255]))
        #expect(near(first(CIBlendKernel.sourceIn.apply(foreground: fg, background: half)!), [0, 0, 128, 128]))
        #expect(near(first(CIBlendKernel.clear.apply(foreground: fg, background: half)!), [0, 0, 0, 0]))
        #expect(near(first(CIBlendKernel.componentAdd.apply(foreground: fg, background: half)!), [128, 0, 255, 255]))
    }

    @Test func nonSeparableModesKeepTheBackgroundsLuminosity() {
        let fg = solid([255, 0, 0, 255]), bg = solid([128, 128, 128, 255])
        let colored = first(CIBlendKernel.color.apply(foreground: fg, background: bg)!)
        #expect(colored[0] > colored[1] && colored[1] == colored[2])
        let lum = { (p: [Int]) in 0.3 * Double(p[0]) + 0.59 * Double(p[1]) + 0.11 * Double(p[2]) }
        #expect(abs(lum(colored) - 128) < 3)
        #expect(near(first(CIBlendKernel.luminosity.apply(foreground: bg, background: bg)!), [128, 128, 128, 255]))
    }

    @Test func kernelsApplyThroughTheirSuperclasses() {
        let fg = solid([255, 255, 255, 255]), bg = solid([10, 20, 30, 255])
        let viaColor = CIBlendKernel.multiply.apply(extent: CGRect(x: 0, y: 0, width: 1, height: 1), arguments: [fg, bg])!
        #expect(viaColor.extent == CGRect(x: 0, y: 0, width: 1, height: 1))
        #expect(near(first(viaColor), [10, 20, 30, 255]))
        #expect(CIBlendKernel.multiply.apply(extent: .infinite, roiCallback: { _, r in r }, arguments: [fg]) == nil)
        #expect(CIBlendKernel.screen.name.contains("screen"))
        #expect(CIBlendKernel.multiply === CIBlendKernel.multiply)
    }
}

@Suite struct ImageOperationTests {
    @Test func alphaPremultiplication() {
        let half = solid([100, 50, 25, 128])
        let straight = floats(half.unpremultiplyingAlpha())
        #expect(abs(straight[0] - 100.0 / 128) < 0.01 && abs(straight[3] - 128.0 / 255) < 0.01)
        // Unpremultiplying then premultiplying gets the image back.
        #expect(near(first(half.unpremultiplyingAlpha().premultiplyingAlpha()), [100, 50, 25, 128], 1))
    }

    @Test func labRoundTrip() {
        let white = floats(solid([255, 255, 255, 255]).convertingWorkingSpaceToLab())
        #expect(abs(white[0] - 100) < 0.5 && abs(white[1]) < 0.5 && abs(white[2]) < 0.5)
        let red = floats(solid([255, 0, 0, 255]).convertingWorkingSpaceToLab())
        #expect(abs(red[0] - 53.2) < 1 && red[1] > 70 && red[2] > 60)
        let back = solid([200, 60, 30, 255]).convertingWorkingSpaceToLab().convertingLabToWorkingSpace()
        #expect(near(first(back), [200, 60, 30, 255], 2))
    }

    @Test func opacityAndColors() {
        #expect(solid([1, 2, 3, 255]).isOpaque)
        #expect(!solid([1, 2, 3, 200]).isOpaque)
        #expect(CIImage(color: .red).isOpaque && !CIImage.clear.isOpaque)
        #expect(near(first(CIImage.cyan.cropped(to: CGRect(x: 0, y: 0, width: 1, height: 1))), [0, 255, 255, 255]))
        #expect(near(first(CIImage.yellow.cropped(to: CGRect(x: 0, y: 0, width: 1, height: 1))), [255, 255, 0, 255]))
        #expect(near(first(CIImage.magenta.cropped(to: CGRect(x: 0, y: 0, width: 1, height: 1))), [255, 0, 255, 255]))
    }

    @Test func orientationTransformMatchesOriented() {
        let img = image(3, 2) { x, _ in [UInt8(x * 100), 0, 0, 255] }
        let t = img.orientationTransform(forExifOrientation: 6)
        #expect(img.extent.applying(t) == img.oriented(forExifOrientation: 6).extent)
        #expect(img.orientationTransform(forExifOrientation: 1) == .identity)
        #expect(img.oriented(forExifOrientation: 6).extent.size == CGSize(width: 2, height: 3))
    }

    @Test func headroom() {
        let img = solid([255, 255, 255, 255])
        #expect(img.contentHeadroom == 1)
        #expect(img.settingContentHeadroom(4).contentHeadroom == 4)
        #expect(img.settingContentAverageLightLevel(0.3).contentAverageLightLevel == 0.3)
        #expect(context.calculateHDRStats(for: img)?.contentHeadroom == 1)
    }

    @Test func autoAdjustmentStretchesALowContrastImage() {
        let dull = image(8, 8) { x, _ in let v = UInt8(110 + x * 4); return [v, v, v, 255] }
        let filters = dull.autoAdjustmentFilters()
        #expect(filters.count == 1)
        #expect(filters.first?.name == "CIColorControls")
        #expect(dull.autoAdjustmentFilters(options: [.enhance: false]).isEmpty)
    }
}

/// Doubles the red of each pixel, reading and writing RGBA8.
private final class DoubleRed: CIImageProcessorKernel {
    override class func process(with inputs: [any CIImageProcessorInput]?, arguments: [String: Any]?, output: any CIImageProcessorOutput) throws {
        guard let input = inputs?.first else { return }
        let w = Int(output.region.width), h = Int(output.region.height)
        let gain = arguments?["gain"] as? Int ?? 2
        for y in 0..<h {
            let src = input.baseAddress.advanced(by: y * input.bytesPerRow).assumingMemoryBound(to: UInt8.self)
            let dst = output.baseAddress.advanced(by: y * output.bytesPerRow).assumingMemoryBound(to: UInt8.self)
            for x in 0..<w {
                dst[x * 4] = UInt8(min(255, Int(src[x * 4]) * gain))
                dst[x * 4 + 1] = src[x * 4 + 1]
                dst[x * 4 + 2] = src[x * 4 + 2]
                dst[x * 4 + 3] = src[x * 4 + 3]
            }
        }
    }
}

/// Writes a constant into float outputs, for each of several outputs.
private final class Fill: CIImageProcessorKernel {
    override class var outputFormat: CIFormat { .RGBAf }
    override class func process(with inputs: [any CIImageProcessorInput]?, arguments: [String: Any]?, outputs: [any CIImageProcessorOutput]) throws {
        for (i, output) in outputs.enumerated() {
            let count = Int(output.region.width) * Int(output.region.height)
            let p = output.baseAddress.assumingMemoryBound(to: Float.self)
            for k in 0..<count { p[k * 4] = i == 0 ? 1 : 0; p[k * 4 + 1] = i == 1 ? 1 : 0; p[k * 4 + 2] = 0; p[k * 4 + 3] = 1 }
        }
    }
}

private final class Failing: CIImageProcessorKernel {
    struct Oops: Error {}
    override class func process(with inputs: [any CIImageProcessorInput]?, arguments: [String: Any]?, output: any CIImageProcessorOutput) throws {
        throw Oops()
    }
}

@Suite struct ImageProcessorKernelTests {
    @Test func processesPixelsOnTheCPU() throws {
        let input = solid([60, 10, 20, 255], 4, 4)
        let out = try DoubleRed.apply(withExtent: input.extent, inputs: [input], arguments: nil)
        #expect(out.extent == input.extent)
        #expect(first(out) == [120, 10, 20, 255])
        let tripled = try DoubleRed.apply(withExtent: input.extent, inputs: [input], arguments: ["gain": 3])
        #expect(first(tripled) == [180, 10, 20, 255])
    }

    @Test func severalOutputsInFloat() throws {
        let images = try Fill.apply(withExtents: [CIVector(cgRect: CGRect(x: 0, y: 0, width: 2, height: 2)),
                                                  CIVector(cgRect: CGRect(x: 0, y: 0, width: 3, height: 1))], inputs: nil, arguments: nil)
        #expect(images.count == 2)
        #expect(first(images[0]) == [255, 0, 0, 255])
        #expect(first(images[1]) == [0, 255, 0, 255])
        #expect(images[1].extent.width == 3)
    }

    @Test func aThrowingKernelRendersClear() throws {
        let out = try Failing.apply(withExtent: CGRect(x: 0, y: 0, width: 2, height: 2), inputs: [solid([9, 9, 9, 255])], arguments: nil)
        #expect(first(out) == [0, 0, 0, 0])
    }

    @Test func defaults() {
        #expect(CIImageProcessorKernel.roi(forInput: 0, arguments: nil, outputRect: CGRect(x: 1, y: 2, width: 3, height: 4)) == CGRect(x: 1, y: 2, width: 3, height: 4))
        #expect(CIImageProcessorKernel.synchronizeInputs && !CIImageProcessorKernel.outputIsOpaque)
        #expect(CIImageProcessorKernel.roiTileArray(forInput: 0, arguments: nil, outputRect: .zero).count == 1)
    }
}

@Suite struct RenderDestinationTests {
    @Test func rendersIntoBGRAMemory() throws {
        var memory = [UInt8](repeating: 7, count: 2 * 2 * 4)
        let task = try memory.withUnsafeMutableBytes { raw -> CIRenderTask in
            let destination = CIRenderDestination(bitmapData: raw.baseAddress!, width: 2, height: 2, bytesPerRow: 8, format: .BGRA8)
            return try context.startTask(toRender: image(2, 2) { _, y in y == 0 ? [255, 0, 0, 255] : [0, 0, 255, 255] }, to: destination)
        }
        let info = try task.waitUntilCompleted()
        #expect(info.pixelsProcessed == 4)
        // Top row red, stored as BGRA.
        #expect(Array(memory[0..<4]) == [0, 0, 255, 255])
        #expect(Array(memory[8..<12]) == [255, 0, 0, 255])
    }

    @Test func flippedUnpremultipliedAndPlaced() throws {
        var memory = [UInt8](repeating: 0, count: 3 * 3 * 4)
        try memory.withUnsafeMutableBytes { raw in
            let destination = CIRenderDestination(bitmapData: raw.baseAddress!, width: 3, height: 3, bytesPerRow: 12, format: .RGBA8)
            destination.isFlipped = true
            destination.alphaMode = .unpremultiplied
            _ = try context.startTask(toRender: solid([64, 0, 0, 128], 1, 1), from: CGRect(x: 0, y: 0, width: 1, height: 1),
                                      to: destination, at: CGPoint(x: 2, y: 0))
        }
        // Flipped: memory's first row is the bottom one; the pixel went to x = 2 there, unpremultiplied.
        #expect(near(Array(memory[8..<12]).map(Int.init), [128, 0, 0, 128]))
        #expect(memory[0..<8].allSatisfy { $0 == 0 })
    }

    @Test func blendKernelAndClear() throws {
        var memory: [UInt8] = [100, 100, 100, 255]
        try memory.withUnsafeMutableBytes { raw in
            let destination = CIRenderDestination(bitmapData: raw.baseAddress!, width: 1, height: 1, bytesPerRow: 4, format: .RGBA8)
            destination.blendKernel = .multiply
            _ = try context.startTask(toRender: solid([255, 128, 0, 255], 1, 1), to: destination)
        }
        #expect(near(memory.map(Int.init), [100, 50, 0, 255], 1))
        try memory.withUnsafeMutableBytes { raw in
            let destination = CIRenderDestination(bitmapData: raw.baseAddress!, width: 1, height: 1, bytesPerRow: 4, format: .RGBA8)
            _ = try context.startTask(toClear: destination)
        }
        #expect(memory == [0, 0, 0, 0])
    }

    @Test func floatDestinationAndEstimate() throws {
        var memory = [Float](repeating: 0, count: 4)
        let estimate = try memory.withUnsafeMutableBytes { raw -> CIRenderTask in
            let destination = CIRenderDestination(bitmapData: raw.baseAddress!, width: 1, height: 1, bytesPerRow: 16, format: .RGBAf)
            let e = try context.estimateRender(solid([255, 0, 0, 255], 1, 1), from: CGRect(x: 0, y: 0, width: 1, height: 1), to: destination, at: .zero)
            _ = try context.startTask(toRender: solid([255, 0, 0, 255], 1, 1), to: destination)
            return e
        }
        #expect(estimate.plannedPixelsProcessed == 1 && estimate.plannedPassCount >= 1)
        #expect(memory == [1, 0, 0, 1])
    }

    @Test func drawsIntoACoreGraphicsContext() throws {
        let cg = try #require(CGContext(data: nil, width: 4, height: 4, bitsPerComponent: 8, bytesPerRow: 16,
                                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let ciContext = CIContext(cgContext: cg)
        ciContext.draw(solid([0, 255, 0, 255]), in: CGRect(x: 0, y: 0, width: 4, height: 4), from: CGRect(x: 0, y: 0, width: 2, height: 2))
        let drawn = try #require(cg.makeImage())
        #expect(Array(drawn.bitmap.pixels[0..<4]) == [0, 255, 0, 255])
    }
}

@Suite struct CoreImageFileTests {
    @Test func tiffHeaderAndPixels() throws {
        let data = try #require(context.tiffRepresentation(of: solid([1, 2, 3, 255], 2, 3), format: .RGBA8,
                                                           colorSpace: CGColorSpaceCreateDeviceRGB()))
        #expect(Array(data.prefix(4)) == [0x49, 0x49, 42, 0])
        #expect(Array(data.suffix(4)) == [1, 2, 3, 255])
        #expect(data.count == 8 + 2 + 11 * 12 + 4 + 8 + 2 * 3 * 4)
        #expect(context.tiffRepresentation(of: CIImage(color: .red), format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB()) == nil)
    }

    @Test func noHEIFOrEXREncoder() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("ci-test.heic")
        #expect(throws: (any Error).self) {
            try context.writeHEIFRepresentation(of: solid([1, 2, 3, 255]), to: url, format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB())
        }
        #expect(throws: (any Error).self) { try context.openEXRRepresentation(of: solid([1, 2, 3, 255])) }
        #expect(context.inputImageMaximumSize().width >= 4096)
    }
}

@Suite struct CoreImageValueTests {
    @Test func filterShapes() {
        let shape = CIFilterShape(rect: CGRect(x: 0.5, y: 0.5, width: 10, height: 10))
        #expect(shape.extent == CGRect(x: 0, y: 0, width: 11, height: 11))
        #expect(shape.insetBy(x: 1, y: 2).extent == CGRect(x: 1, y: 2, width: 9, height: 7))
        #expect(shape.union(with: CGRect(x: 20, y: 0, width: 1, height: 1)).extent.width == 21)
        #expect(shape.intersect(with: CIFilterShape(rect: CGRect(x: 5, y: 5, width: 100, height: 100))).extent == CGRect(x: 5, y: 5, width: 6, height: 6))
        #expect(shape.transform(by: CGAffineTransform(scaleX: 2, y: 2), interior: false).extent.width == 22)
        let rotated = shape.transform(by: CGAffineTransform(rotationAngle: .pi / 4), interior: true).extent
        #expect(rotated.width > 0 && rotated.width < 11)
    }

    @Test func samplerAndAccumulator() throws {
        let img = solid([10, 20, 30, 255], 3, 3)
        let sampler = CISampler(image: img, options: [kCISamplerWrapMode: kCISamplerWrapClamp])
        #expect(sampler.extent.isInfinite)
        #expect(CISampler(image: img).definition.extent == img.extent)

        let acc = try #require(CIImageAccumulator(extent: CGRect(x: 0, y: 0, width: 3, height: 3), format: .RGBA8))
        #expect(first(acc.image()) == [0, 0, 0, 0])
        acc.setImage(img)
        #expect(first(acc.image()) == [10, 20, 30, 255])
        acc.setImage(solid([200, 0, 0, 255], 3, 3), dirtyRect: CGRect(x: 0, y: 0, width: 1, height: 1))
        #expect(first(acc.image()) == [10, 20, 30, 255])
        acc.clear()
        #expect(first(acc.image()) == [0, 0, 0, 0])
        #expect(CIImageAccumulator(extent: .infinite, format: .RGBA8) == nil)
    }

    @Test func vectorFromString() {
        let v = CIVector(string: "[1 2.5 -3]")
        #expect(v.count == 3 && v.y == 2.5 && v.z == -3)
        #expect(CIVector(string: CIVector(cgRect: CGRect(x: 1, y: 2, width: 3, height: 4)).stringRepresentation).cgRectValue == CGRect(x: 1, y: 2, width: 3, height: 4))
    }

    @Test func barcodeDescriptors() throws {
        let qr = try #require(CIQRCodeDescriptor(payload: Data([1, 2, 3]), symbolVersion: 2, maskPattern: 3, errorCorrectionLevel: .levelQ))
        #expect(qr.symbolVersion == 2 && qr.maskPattern == 3 && qr.errorCorrectionLevel == .levelQ)
        #expect(CIQRCodeDescriptor(payload: Data([1]), symbolVersion: 41, maskPattern: 0, errorCorrectionLevel: .levelL) == nil)
        #expect(CIQRCodeDescriptor.ErrorCorrectionLevel(rawValue: 72) == .levelH)
        #expect(CIAztecCodeDescriptor(payload: Data([1]), isCompact: true, layerCount: 5, dataCodewordCount: 3) == nil)
        #expect(CIAztecCodeDescriptor(payload: Data([1]), isCompact: false, layerCount: 5, dataCodewordCount: 3)?.layerCount == 5)
        #expect(CIPDF417CodeDescriptor(payload: Data([1]), isCompact: false, rowCount: 3, columnCount: 2)?.columnCount == 2)
        #expect(CIDataMatrixCodeDescriptor(payload: Data([1]), rowCount: 10, columnCount: 10, eccVersion: .v200)?.eccVersion == .v200)
        #expect(qr.isEqual(CIQRCodeDescriptor(payload: Data([1, 2, 3]), symbolVersion: 2, maskPattern: 3, errorCorrectionLevel: .levelQ)))
        #expect(NSUserActivity(activityType: "example.scan").detectedBarcodeDescriptor == nil)
    }

    @Test func constantsAndOptions() {
        #expect(kCIInputAngleKey == "inputAngle" && kCIInputCenterKey == "inputCenter")
        #expect(kCIAttributeTypeScalar == "CIAttributeTypeScalar")
        #expect(CIFeatureTypeFace != CIFeatureTypeQRCode)
        #expect(Set([CIFormat.RGBA16, .RGBAh, .RGBAf, .Lf, .R8, .LA8]).count == 6)
        #expect(CIImageOption.expandToHDR != CIImageOption.toneMapHDRtoSDR)
        #expect(CIRAWFilterOption.scaleFactor.rawValue != CIRAWFilterOption.boostAmount.rawValue)
        #expect(COREIMAGE_SUPPORTS_IOSURFACE == 0)
    }
}

/// A filter of one's own: tints the input.
private final class TintFilter: CIFilter {
    var inputImage: CIImage?
    override var outputImage: CIImage? {
        guard let inputImage else { return nil }
        return CIBlendKernel.multiply.apply(foreground: CIImage(color: CIColor(red: 1, green: 0.5, blue: 0)).cropped(to: inputImage.extent),
                                            background: inputImage)
    }
    override func setValue(_ value: Any?, forKey key: String) {
        if key == kCIInputImageKey { inputImage = value as? CIImage } else { super.setValue(value, forKey: key) }
    }
    override func value(forKey key: String) -> Any? { key == kCIInputImageKey ? inputImage : super.value(forKey: key) }
}

private struct TintConstructor: CIFilterConstructor {
    func filter(withName name: String) -> CIFilter? { TintFilter() }
}

@Suite struct FilterRegistrationTests {
    @Test func subclassAndRegisteredFilter() throws {
        let direct = TintFilter()
        direct.setValue(solid([200, 200, 200, 255]), forKey: kCIInputImageKey)
        #expect(near(first(try #require(direct.outputImage)), [200, 100, 0, 255]))

        CIFilter.registerName("ExampleTint", constructor: TintConstructor(),
                              classAttributes: [kCIAttributeFilterCategories: [kCICategoryColorEffect], kCIAttributeFilterDisplayName: "Tint",
                                                kCIAttributeDescription: "Tints orange."])
        let filter = try #require(CIFilter(name: "ExampleTint"))
        filter.setValue(solid([100, 100, 100, 255]), forKey: kCIInputImageKey)
        #expect(near(first(try #require(filter.outputImage)), [100, 50, 0, 255]))
        #expect(CIFilter.filterNames(inCategory: kCICategoryColorEffect).contains("ExampleTint"))
        #expect(!CIFilter.filterNames(inCategory: kCICategoryBuiltIn).contains("ExampleTint"))
        #expect(CIFilter.localizedName(forFilterName: "ExampleTint") == "Tint")
        #expect(CIFilter.localizedDescription(forFilterName: "ExampleTint") == "Tints orange.")
    }

    @Test func namesAndDescriptions() {
        #expect(CIFilter.localizedName(forFilterName: "CIGaussianBlur") == "Gaussian Blur")
        #expect(CIFilter.localizedName(forFilterName: "CINoSuchFilter") == nil)
        #expect(CIFilter.localizedName(forCategory: kCICategoryColorAdjustment) == "Color Adjustment")
        #expect(CIFilter.localizedDescription(forFilterName: "CIColorInvert") != nil)
        #expect(CIFilter.localizedReferenceDocumentation(forFilterName: "CIColorInvert") == nil)
        let blur = CIFilter(name: "CIGaussianBlur")!
        blur.name = "renamed"
        #expect(blur.name == "renamed")
        blur.setValue(solid([10, 10, 10, 255]), forKey: kCIInputImageKey)
        #expect(blur.outputImage != nil)
    }
}

@Suite struct QRCodeGeneratorTests {
    /// The modules of a generated code, without its one-module border: true for dark.
    private func modules(_ message: String, level: String = "M") throws -> [[Bool]] {
        let filter = try #require(CIFilter(name: "CIQRCodeGenerator"))
        filter.setValue(Data(message.utf8), forKey: "inputMessage")
        filter.setValue(level, forKey: "inputCorrectionLevel")
        let output = try #require(filter.outputImage)
        let cg = try #require(context.createCGImage(output, from: output.extent))
        let side = cg.width
        return (1..<(side - 1)).map { y in (1..<(side - 1)).map { x in cg.bitmap.pixels[(y * side + x) * 4] < 128 } }
    }

    private func gfMultiply(_ x: Int, _ y: Int) -> Int {
        var z = 0
        for i in stride(from: 7, through: 0, by: -1) {
            z = (z << 1) ^ ((z >> 7) * 0x11D)
            z ^= ((y >> i) & 1) * x
        }
        return z & 0xff
    }

    @Test func versionOneSymbolDecodes() throws {
        let grid = try modules("Hello, QR")
        #expect(grid.count == 21)
        // Finder pattern corners and the always-dark module.
        #expect(grid[0][0] && grid[0][6] && grid[6][0] && !grid[1][1] && grid[2][2])
        #expect(grid[0][20] && grid[20][0] && grid[13][8])

        // Format bits around the top-left finder: level M (00), BCH-checked.
        var format = 0
        let positions: [(Int, Int)] = (0...5).map { (8, $0) } + [(8, 7), (8, 8), (7, 8)] + (9..<15).map { (14 - $0, 8) }
        for (i, p) in positions.enumerated() where grid[p.1][p.0] { format |= 1 << i }
        format ^= 0x5412
        let data = format >> 10
        var rem = data
        for _ in 0..<10 { rem = (rem << 1) ^ ((rem >> 9) * 0x537) }
        #expect(format & 0x3ff == rem & 0x3ff)
        #expect(data >> 3 == 0)
        let mask = data & 7

        // Read the codewords back in placement order, unmasked.
        func isFunction(_ x: Int, _ y: Int) -> Bool { (x < 9 && y < 9) || (x >= 13 && y < 9) || (x < 9 && y >= 13) || x == 6 || y == 6 }
        func masked(_ x: Int, _ y: Int) -> Bool {
            switch mask {
            case 0: return (x + y) % 2 == 0
            case 1: return y % 2 == 0
            case 2: return x % 3 == 0
            case 3: return (x + y) % 3 == 0
            case 4: return (x / 3 + y / 2) % 2 == 0
            case 5: return x * y % 2 + x * y % 3 == 0
            case 6: return (x * y % 2 + x * y % 3) % 2 == 0
            default: return ((x + y) % 2 + x * y % 3) % 2 == 0
            }
        }
        var bits: [Bool] = []
        var right = 20
        while right >= 1 {
            if right == 6 { right = 5 }
            for vert in 0..<21 {
                for j in 0..<2 {
                    let x = right - j, y = (right + 1) & 2 == 0 ? 20 - vert : vert
                    if !isFunction(x, y) { bits.append(grid[y][x] != masked(x, y)) }
                }
            }
            right -= 2
        }
        let codewords = stride(from: 0, to: 26 * 8, by: 8).map { i in (0..<8).reduce(0) { $0 << 1 | (bits[i + $1] ? 1 : 0) } }
        // Byte mode, 9 bytes, then the message.
        #expect(codewords[0] >> 4 == 0b0100)
        #expect(((codewords[0] & 0xf) << 4 | codewords[1] >> 4) == 9)
        let message = (0..<9).map { i in UInt8(((codewords[1 + i] & 0xf) << 4) | (codewords[2 + i] >> 4)) }
        #expect(String(decoding: message, as: UTF8.self) == "Hello, QR")
        // Reed-Solomon: the whole codeword polynomial vanishes at the generator's roots.
        var alpha = 1
        for _ in 0..<10 {
            var value = 0
            for c in codewords { value = gfMultiply(value, alpha) ^ c }
            #expect(value == 0)
            alpha = gfMultiply(alpha, 2)
        }
    }

    @Test func versionGrowsWithTheMessageAndLevel() throws {
        #expect(try modules(String(repeating: "a", count: 20)).count == 25)
        #expect(try modules("short", level: "H").count == 21)
        #expect(try modules(String(repeating: "x", count: 200), level: "L").count >= 41)
        let filter = try #require(CIFilter(name: "CIQRCodeGenerator"))
        #expect(filter.outputImage == nil)
        #expect(!filter.inputKeys.contains(kCIInputImageKey))
        #expect(CIFilter.filterNames(inCategory: kCICategoryGenerator).contains("CIQRCodeGenerator"))
    }
}

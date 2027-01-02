// XCTest, not Swift Testing: Testing's cross-import overlay for a module named CoreImage (_Testing_CoreImage) is
// only in Apple's toolchains, so `import Testing` next to `import CoreImage` doesn't build on Linux.
import XCTest
import CoreGraphics
import CoreImage

final class CoreImageTests: XCTestCase {
    private let context = CIContext()

    /// A w×h RGBA8 image where pixel (x, y) from the top is `color(x, y)`.
    private func image(_ w: Int, _ h: Int, _ color: (Int, Int) -> [UInt8]) -> CIImage {
        var bytes: [UInt8] = []
        for y in 0..<h { for x in 0..<w { bytes += color(x, y) } }
        return CIImage(bitmapData: Data(bytes), bytesPerRow: w * 4, size: CGSize(width: w, height: h), format: .RGBA8, colorSpace: nil)
    }

    /// The rendered pixels, top row first, RGBA8 premultiplied.
    private func pixels(_ image: CIImage, _ rect: CGRect? = nil) -> [UInt8] {
        let r = rect ?? image.extent
        var out = [UInt8](repeating: 0, count: Int(r.width) * Int(r.height) * 4)
        out.withUnsafeMutableBytes { context.render(image, toBitmap: $0.baseAddress!, rowBytes: Int(r.width) * 4, bounds: r, format: .RGBA8, colorSpace: nil) }
        return out
    }

    private func pixel(_ image: CIImage, _ x: Int, _ yFromTop: Int) -> [UInt8] {
        let p = pixels(image)
        let i = (yFromTop * Int(image.extent.width) + x) * 4
        return Array(p[i..<(i + 4)])
    }

    private func near(_ a: [UInt8], _ b: [UInt8], _ tolerance: Int = 2, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(a.count, b.count, file: file, line: line)
        for (x, y) in zip(a, b) where abs(Int(x) - Int(y)) > tolerance {
            XCTFail("\(a) isn't near \(b)", file: file, line: line)
            return
        }
    }

    func testEmptyAndInfiniteExtents() {
        XCTAssertTrue(CIImage().extent.isEmpty)
        XCTAssertTrue(CIImage.empty().extent.isEmpty)
        XCTAssertTrue(CIImage(color: .red).extent.isInfinite)
        XCTAssertEqual(CIImage(color: .red).cropped(to: CGRect(x: 1, y: 2, width: 3, height: 4)).extent, CGRect(x: 1, y: 2, width: 3, height: 4))
        XCTAssertNil(context.createCGImage(CIImage(color: .red), from: .infinite))
    }

    func testBitmapRoundTripsThroughContext() throws {
        let source = image(3, 2) { x, y in [UInt8(x * 100), UInt8(y * 200), 50, 255] }
        XCTAssertEqual(source.extent, CGRect(x: 0, y: 0, width: 3, height: 2))
        let cg = try XCTUnwrap(context.createCGImage(source, from: source.extent))
        XCTAssertEqual(cg.width, 3)
        XCTAssertEqual(cg.height, 2)
        // Core Image's origin is the bottom left, but the top row of the bitmap is the top row of the CGImage.
        near(Array(cg.bitmap.pixels[0..<4]), [0, 0, 50, 255])
        near(Array(cg.bitmap.pixels[(5 * 4)..<(6 * 4)]), [200, 200, 50, 255])
        let back = CIImage(cgImage: cg)
        near(pixels(back), pixels(source))
    }

    func testCropUsesBottomLeftOrigin() {
        // The top row red, the bottom row blue.
        let source = image(2, 2) { _, y in y == 0 ? [255, 0, 0, 255] : [0, 0, 255, 255] }
        near(pixels(source.cropped(to: CGRect(x: 0, y: 0, width: 2, height: 1))), [0, 0, 255, 255, 0, 0, 255, 255])
        near(pixels(source.cropped(to: CGRect(x: 0, y: 1, width: 2, height: 1))), [255, 0, 0, 255, 255, 0, 0, 255])
    }

    func testColorAndComposite() {
        let half = CIImage(color: CIColor(red: 1, green: 1, blue: 1, alpha: 0.5)).cropped(to: CGRect(x: 0, y: 0, width: 2, height: 2))
        let black = CIImage(color: .black).cropped(to: CGRect(x: 0, y: 0, width: 4, height: 4))
        let result = half.composited(over: black)
        XCTAssertEqual(result.extent, CGRect(x: 0, y: 0, width: 4, height: 4))
        // Bottom-left 2×2 is the half white over black; the rest stays black.
        near(pixel(result, 0, 3), [128, 128, 128, 255], 3)
        near(pixel(result, 3, 0), [0, 0, 0, 255])
    }

    func testTransformScalesAndTranslates() {
        let source = image(2, 2) { _, _ in [10, 20, 30, 255] }
        let moved = source.transformed(by: CGAffineTransform(translationX: 5, y: 7))
        XCTAssertEqual(moved.extent, CGRect(x: 5, y: 7, width: 2, height: 2))
        let scaled = source.transformed(by: CGAffineTransform(scaleX: 3, y: 2))
        XCTAssertEqual(scaled.extent, CGRect(x: 0, y: 0, width: 6, height: 4))
        near(pixel(scaled, 4, 2), [10, 20, 30, 255])
    }

    func testNearestSamplingKeepsEdgesSharpWhenScaledUp() {
        // Black and white columns, scaled up 8 times: with nearest sampling every pixel stays black or white,
        // as a QR code's modules do; linear sampling blends the edges.
        let columns = image(2, 1) { x, _ in x == 0 ? [0, 0, 0, 255] : [255, 255, 255, 255] }
        let scale = CGAffineTransform(scaleX: 8, y: 8)
        let sharp = pixels(columns.samplingNearest().transformed(by: scale))
        XCTAssertTrue(stride(from: 0, to: sharp.count, by: 4).allSatisfy { sharp[$0] == 0 || sharp[$0] == 255 })
        let cropped = pixels(columns.samplingNearest().cropped(to: columns.extent).transformed(by: scale))
        XCTAssertEqual(cropped, sharp)
        let smooth = pixels(columns.transformed(by: scale))
        XCTAssertTrue(stride(from: 0, to: smooth.count, by: 4).contains { smooth[$0] != 0 && smooth[$0] != 255 })
    }

    func testHighQualityDownsampleAveragesArea() {
        // A 4×4 checkerboard of black and white, halved, is mid gray everywhere.
        let board = image(4, 4) { x, y in (x + y) % 2 == 0 ? [255, 255, 255, 255] : [0, 0, 0, 255] }
        let small = board.transformed(by: CGAffineTransform(scaleX: 0.5, y: 0.5), highQualityDownsample: true)
        XCTAssertEqual(small.extent, CGRect(x: 0, y: 0, width: 2, height: 2))
        for x in 0..<2 { for y in 0..<2 { near(pixel(small, x, y), [128, 128, 128, 255], 6) } }
    }

    func testLargeDownsamplesRenderInBandsWithoutSeams() {
        // Big enough that the source is rendered a band at a time.
        let w = 2200, h = 2200
        let source = image(w, h) { x, y in [UInt8(x * 255 / (w - 1)), UInt8(y * 255 / (h - 1)), 0, 255] }
        let small = source.transformed(by: CGAffineTransform(scaleX: 0.1, y: 0.1), highQualityDownsample: true)
        XCTAssertEqual(small.extent, CGRect(x: 0, y: 0, width: 220, height: 220))
        let p = pixels(small)
        // Red follows x and green y, smoothly across band edges.
        for row in 1..<220 {
            let above = Int(p[((row - 1) * 220 + 100) * 4 + 1]), here = Int(p[(row * 220 + 100) * 4 + 1])
            XCTAssertLessThanOrEqual(abs(here - above), 3, "row \(row)")
            XCTAssertEqual(p[(row * 220 + 110) * 4], p[(110 * 220 + 110) * 4])
        }
    }

    func testGaussianBlurSpreadsAndKeepsFlatAreas() {
        let flat = image(8, 8) { _, _ in [100, 150, 200, 255] }.clampedToExtent()
        let blurred = flat.applyingGaussianBlur(sigma: 2).cropped(to: CGRect(x: 0, y: 0, width: 8, height: 8))
        for x in [0, 4, 7] { near(pixel(blurred, x, 3), [100, 150, 200, 255]) }

        // One white pixel in black spreads to its neighbors and stays symmetric.
        let dot = image(9, 9) { x, y in x == 4 && y == 4 ? [255, 255, 255, 255] : [0, 0, 0, 255] }.clampedToExtent()
        let spread = dot.applyingGaussianBlur(sigma: 1).cropped(to: CGRect(x: 0, y: 0, width: 9, height: 9))
        let center = pixel(spread, 4, 4)[0], left = pixel(spread, 3, 4)[0], right = pixel(spread, 5, 4)[0], up = pixel(spread, 4, 3)[0]
        XCTAssertLessThan(center, 255)
        XCTAssertGreaterThan(left, 0)
        XCTAssertGreaterThan(center, left)
        XCTAssertEqual(left, right)
        XCTAssertEqual(left, up)
        // Large blurs (box passes) also stay flat on flat input.
        near(pixel(flat.applyingGaussianBlur(sigma: 12).cropped(to: CGRect(x: 0, y: 0, width: 8, height: 8)), 2, 2), [100, 150, 200, 255], 3)
    }

    func testClampedToExtentRepeatsEdges() {
        let source = image(2, 1) { x, _ in x == 0 ? [255, 0, 0, 255] : [0, 255, 0, 255] }
        let clamped = source.clampedToExtent()
        XCTAssertTrue(clamped.extent.isInfinite)
        let wide = clamped.cropped(to: CGRect(x: -2, y: 0, width: 6, height: 1))
        near(pixel(wide, 0, 0), [255, 0, 0, 255])
        near(pixel(wide, 5, 0), [0, 255, 0, 255])
    }

    func testColorControlsSaturationAndBrightness() throws {
        let red = image(1, 1) { _, _ in [200, 40, 40, 255] }
        let gray = red.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 0])
        let p = pixel(gray, 0, 0)
        XCTAssertEqual(p[0], p[1])
        XCTAssertEqual(p[1], p[2])
        let filter = try XCTUnwrap(CIFilter(name: "CIColorControls"))
        filter.setValue(red, forKey: kCIInputImageKey)
        filter.setValue(0.2, forKey: kCIInputBrightnessKey)
        let brighter = pixel(try XCTUnwrap(filter.outputImage), 0, 0)
        XCTAssertGreaterThan(brighter[1], 40)
        XCTAssertTrue(filter.inputKeys.contains(kCIInputSaturationKey))
        XCTAssertEqual(filter.name, "CIColorControls")
        XCTAssertNil(CIFilter(name: "CINoSuchFilter"))
        XCTAssertTrue(CIFilter.filterNames(inCategory: kCICategoryColorAdjustment).contains("CIColorControls"))
    }

    func testInvertExposureAndMatrix() throws {
        let source = image(1, 1) { _, _ in [255, 128, 0, 255] }
        near(pixel(source.applyingFilter("CIColorInvert"), 0, 0), [0, 127, 255, 255])
        let darker = pixel(source.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: -1]), 0, 0)
        XCTAssertLessThan(darker[0], 255)
        XCTAssertLessThan(darker[1], 128)
        let swap = source.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: 0, y: 0, z: 1, w: 0),
            "inputBVector": CIVector(x: 1, y: 0, z: 0, w: 0),
        ])
        near(pixel(swap, 0, 0), [0, 128, 255, 255])
        let mono = pixel(source.applyingFilter("CIPhotoEffectMono"), 0, 0)
        XCTAssertEqual(mono[0], mono[2])
    }

    func testFilterOutputsForGeneratorsAndTransforms() throws {
        let generator = try XCTUnwrap(CIFilter(name: "CIConstantColorGenerator"))
        generator.setValue(CIColor.blue, forKey: kCIInputColorKey)
        let blue = try XCTUnwrap(generator.outputImage)
        XCTAssertTrue(blue.extent.isInfinite)
        near(pixel(blue.cropped(to: CGRect(x: 0, y: 0, width: 1, height: 1)), 0, 0), [0, 0, 255, 255])

        let source = image(4, 4) { _, _ in [9, 9, 9, 255] }
        let crop = try XCTUnwrap(CIFilter(name: "CICrop", parameters: [kCIInputImageKey: source, "inputRectangle": CIVector(x: 1, y: 1, z: 2, w: 2)]))
        XCTAssertEqual(crop.outputImage?.extent, CGRect(x: 1, y: 1, width: 2, height: 2))
        let lanczos = source.applyingFilter("CILanczosScaleTransform", parameters: [kCIInputScaleKey: 0.5, kCIInputAspectRatioKey: 1])
        XCTAssertEqual(lanczos.extent.size, CGSize(width: 2, height: 2))
    }

    func testOrientationAndAlphaOne() {
        // Left column red, right column green; orientation 2 mirrors it.
        let source = image(2, 1) { x, _ in x == 0 ? [255, 0, 0, 255] : [0, 255, 0, 255] }
        let mirrored = source.oriented(forExifOrientation: 2)
        XCTAssertEqual(mirrored.extent.size, CGSize(width: 2, height: 1))
        near(pixel(mirrored, 0, 0), [0, 255, 0, 255])
        let rotated = image(2, 1) { _, _ in [1, 2, 3, 255] }.oriented(forExifOrientation: 6)
        XCTAssertEqual(rotated.extent.size, CGSize(width: 1, height: 2))

        let clear = image(1, 1) { _, _ in [0, 0, 0, 0] }
        XCTAssertEqual(pixel(clear.settingAlphaOne(in: clear.extent), 0, 0)[3], 255)
    }

    func testColors() {
        let c = CIColor(red: 0.25, green: 0.5, blue: 0.75, alpha: 1)
        XCTAssertEqual(c.red, 0.25)
        XCTAssertEqual(c.numberOfComponents, 4)
        XCTAssertEqual(CIColor(string: c.stringRepresentation).blue, 0.75)
        XCTAssertEqual(CIColor(cgColor: CGColor(red: 0.2, green: 0.5, blue: 0.1, alpha: 1)).green, 0.5, accuracy: 0.001)
        let v = CIVector(x: 1, y: 2, z: 3, w: 4)
        XCTAssertEqual(v.count, 4)
        XCTAssertEqual(v.cgRectValue, CGRect(x: 1, y: 2, width: 3, height: 4))
    }

    func testRepresentationsWithoutASystemEncoder() {
        // HEIF is never available, and an infinite image has nothing to encode.
        let source = image(2, 2) { _, _ in [1, 2, 3, 255] }
        XCTAssertNil(context.heifRepresentation(of: source, format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB()))
        XCTAssertNil(context.jpegRepresentation(of: CIImage(color: .red), colorSpace: CGColorSpaceCreateDeviceRGB()))
    }
}

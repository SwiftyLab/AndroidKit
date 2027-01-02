import Foundation
import Testing
import CoreGraphics
import CoreImage
import Rasterizer
import UIKitPlatform

// The filters beyond the basic set, CIRAWFilter and gain maps.

private let context = CIContext()

private func image(_ w: Int, _ h: Int, _ color: (Int, Int) -> [UInt8]) -> CIImage {
    var bytes: [UInt8] = []
    for y in 0..<h { for x in 0..<w { bytes += color(x, y) } }
    return CIImage(bitmapData: Data(bytes), bytesPerRow: w * 4, size: CGSize(width: w, height: h), format: .RGBA8, colorSpace: nil)
}

private func solid(_ rgba: [UInt8], _ w: Int = 4, _ h: Int = 4) -> CIImage { image(w, h) { _, _ in rgba } }

/// The pixel at (x, y) counted from the image's top-left corner, RGBA8 premultiplied.
private func pixel(_ image: CIImage, _ x: Int = 0, _ y: Int = 0, in extent: CGRect? = nil) -> [Int] {
    var out = [UInt8](repeating: 0, count: 4)
    let e = extent ?? image.extent
    out.withUnsafeMutableBytes {
        context.render(image, toBitmap: $0.baseAddress!, rowBytes: 4,
                       bounds: CGRect(x: e.minX + CGFloat(x), y: e.maxY - 1 - CGFloat(y), width: 1, height: 1), format: .RGBA8, colorSpace: nil)
    }
    return out.map(Int.init)
}

private func near(_ a: [Int], _ b: [Int], _ tolerance: Int = 3) -> Bool {
    a.count == b.count && zip(a, b).allSatisfy { abs($0 - $1) <= tolerance }
}

private func apply(_ name: String, _ input: CIImage?, _ params: [String: Any] = [:]) throws -> CIImage {
    let filter = try #require(CIFilter(name: name))
    if let input { filter.setValue(input, forKey: kCIInputImageKey) }
    for (k, v) in params { filter.setValue(v, forKey: k) }
    return try #require(filter.outputImage)
}

@Suite struct ColorEffectFilterTests {
    @Test func sepiaMonochromeAndFalseColor() throws {
        let gray = solid([128, 128, 128, 255])
        let sepia = pixel(try apply("CISepiaTone", gray))
        #expect(sepia[0] > sepia[1] && sepia[1] > sepia[2])
        #expect(near(pixel(try apply("CISepiaTone", gray, [kCIInputIntensityKey: 0.0])), [128, 128, 128, 255]))
        #expect(near(pixel(try apply("CIColorMonochrome", solid([255, 255, 255, 255]), [kCIInputColorKey: CIColor(red: 1, green: 0, blue: 0)])), [255, 0, 0, 255]))
        let falseColor = try apply("CIFalseColor", solid([0, 0, 0, 255]), [kCIInputColor0Key: CIColor(red: 0, green: 0, blue: 1), kCIInputColor1Key: CIColor.white])
        #expect(near(pixel(falseColor), [0, 0, 255, 255]))
    }

    @Test func hueGammaClampAndPolynomial() throws {
        let red = solid([255, 0, 0, 255])
        // A third of a turn takes red to green.
        #expect(near(pixel(try apply("CIHueAdjust", red, [kCIInputAngleKey: 2 * Double.pi / 3])), [0, 255, 0, 255]))
        #expect(near(pixel(try apply("CIGammaAdjust", solid([64, 64, 64, 255]), ["inputPower": 0.5])), [128, 128, 128, 255]))
        let clamped = try apply("CIColorClamp", solid([255, 10, 128, 255]), ["inputMinComponents": CIVector(x: 0.2, y: 0.2, z: 0, w: 0),
                                                                             "inputMaxComponents": CIVector(x: 0.8, y: 1, z: 1, w: 1)])
        #expect(near(pixel(clamped), [204, 51, 128, 255]))
        let poly = try apply("CIColorPolynomial", solid([128, 128, 128, 255]), ["inputRedCoefficients": CIVector(x: 1, y: 0, z: 0, w: 0)])
        #expect(near(pixel(poly), [255, 128, 128, 255]))
    }

    @Test func thresholdsPosterizeAndComponents() throws {
        let color = solid([200, 100, 30, 255])
        #expect(pixel(try apply("CIColorThreshold", color, [kCIInputThresholdKey: 0.5])) == [255, 0, 0, 255])
        #expect(near(pixel(try apply("CIColorPosterize", solid([100, 100, 100, 255]), ["inputLevels": 2.0])), [0, 0, 0, 255]))
        #expect(pixel(try apply("CIMaximumComponent", color)) == [200, 200, 200, 255])
        #expect(pixel(try apply("CIMinimumComponent", color)) == [30, 30, 30, 255])
        #expect(near(pixel(try apply("CIMaskToAlpha", solid([255, 255, 255, 255]))), [255, 255, 255, 255]))
        #expect(pixel(try apply("CIMaskToAlpha", solid([0, 0, 0, 255])))[3] == 0)
        let halves = image(4, 1) { x, _ in x < 2 ? [20, 20, 20, 255] : [230, 230, 230, 255] }
        let otsu = try apply("CIColorThresholdOtsu", halves)
        #expect(pixel(otsu, 0) == [0, 0, 0, 255])
        #expect(pixel(otsu, 3) == [255, 255, 255, 255])
    }

    @Test func toneCurvesAndCube() throws {
        let mid = solid([128, 128, 128, 255])
        let linear = try apply("CISRGBToneCurveToLinear", mid)
        #expect(near(pixel(linear), [55, 55, 55, 255]))
        #expect(near(pixel(try apply("CILinearToSRGBToneCurve", linear)), [128, 128, 128, 255]))
        let curve = try apply("CIToneCurve", mid, ["inputPoint2": CIVector(x: 0.5, y: 1)])
        #expect(near(pixel(curve), [255, 255, 255, 255], 4))
        // A 2×2×2 cube that swaps red and blue.
        var cube: [Float] = []
        for b in 0..<2 { for g in 0..<2 { for r in 0..<2 { cube += [Float(b), Float(g), Float(r), 1] } } }
        let data = cube.withUnsafeBytes { Data($0) }
        let swapped = try apply("CIColorCube", solid([255, 0, 0, 255]), ["inputCubeDimension": 2, "inputCubeData": data])
        #expect(near(pixel(swapped), [0, 0, 255, 255]))
        let noir = pixel(try apply("CIPhotoEffectNoir", solid([255, 0, 0, 255])))
        #expect(noir[0] == noir[1] && noir[1] == noir[2])
    }
}

@Suite struct GeneratorFilterTests {
    @Test func gradientsCheckerboardAndStripes() throws {
        let linear = try apply("CILinearGradient", nil, [kCIInputPoint0Key: CIVector(x: 0, y: 0), kCIInputPoint1Key: CIVector(x: 10, y: 0)])
        #expect(linear.extent.isInfinite)
        let strip = CGRect(x: 0, y: 0, width: 10, height: 1)
        #expect(pixel(linear, 0, in: strip)[0] > 230)
        #expect(pixel(linear, 9, in: strip)[0] < 25)
        let radial = try apply("CIRadialGradient", nil, [kCIInputCenterKey: CIVector(x: 0, y: 0), kCIInputRadius0Key: 0.0, kCIInputRadius1Key: 10.0])
        #expect(pixel(radial, 0, in: strip)[0] > 230)
        #expect(pixel(radial, 9, in: strip)[0] < 40)
        let board = try apply("CICheckerboardGenerator", nil, [kCIInputCenterKey: CIVector(x: 0, y: 0), kCIInputWidthKey: 2.0])
        let square = CGRect(x: 0, y: 0, width: 4, height: 4)
        #expect(pixel(board, 0, 3, in: square) == [255, 255, 255, 255])
        #expect(pixel(board, 2, 3, in: square) == [0, 0, 0, 255])
        #expect(pixel(board, 2, 1, in: square) == [255, 255, 255, 255])
        let stripes = try apply("CIStripesGenerator", nil, [kCIInputCenterKey: CIVector(x: 0, y: 0), kCIInputWidthKey: 2.0])
        #expect(pixel(stripes, 1, 0, in: square) == [255, 255, 255, 255])
        #expect(pixel(stripes, 3, 2, in: square) == [0, 0, 0, 255])
    }

    @Test func randomIsStable() throws {
        let noise = try apply("CIRandomGenerator", nil)
        let square = CGRect(x: 0, y: 0, width: 4, height: 4)
        #expect(pixel(noise, 1, 1, in: square) == pixel(noise, 1, 1, in: square))
        #expect(pixel(noise, 1, 1, in: square) != pixel(noise, 2, 1, in: square))
    }
}

@Suite struct NeighborhoodFilterTests {
    /// 5×5 black with a white center pixel.
    private var dot: CIImage { image(5, 5) { x, y in x == 2 && y == 2 ? [255, 255, 255, 255] : [0, 0, 0, 255] } }

    @Test func blursSpreadADot() throws {
        let box = try apply("CIBoxBlur", dot, [kCIInputRadiusKey: 1.0])
        #expect(box.extent == dot.extent.insetBy(dx: -1, dy: -1))
        #expect(near(pixel(box, 3, 3), [28, 28, 28, 255]))
        let disc = try apply("CIDiscBlur", dot, [kCIInputRadiusKey: 1.0])
        #expect(pixel(disc, 3, 3)[0] > 0)
        #expect(pixel(try apply("CIMedianFilter", dot), 2, 2) == [0, 0, 0, 255])
        #expect(pixel(try apply("CIMorphologyMaximum", dot, [kCIInputRadiusKey: 1.0]), 2, 3) == [255, 255, 255, 255])
        #expect(pixel(try apply("CIMorphologyMinimum", solid([255, 255, 255, 255], 5, 5), [kCIInputRadiusKey: 1.0]), 0, 0)[3] == 0)
    }

    @Test func sharpeningAndConvolution() throws {
        let sharpened = try apply("CIUnsharpMask", dot, [kCIInputRadiusKey: 1.0, kCIInputIntensityKey: 1.0])
        #expect(pixel(sharpened, 2, 2) == [255, 255, 255, 255])
        let weights = CIVector(_values: [0, 0, 0, 1, 0, 0, 0, 0, 0])
        // Each pixel takes its left neighbor's color.
        let shifted = try apply("CIConvolution3X3", dot, [kCIInputWeightsKey: weights])
        #expect(pixel(shifted, 3, 2) == [255, 255, 255, 255])
        #expect(pixel(shifted, 2, 2) == [0, 0, 0, 255])
        // A flat area stays as it is.
        let flat = try apply("CISharpenLuminance", solid([100, 100, 100, 255], 30, 30))
        #expect(pixel(flat, 15, 15) == [100, 100, 100, 255])
    }

    @Test func pixellateAndVignette() throws {
        let gradient = image(4, 4) { x, _ in [UInt8(x * 60), 0, 0, 255] }
        let cells = try apply("CIPixellate", gradient, [kCIInputCenterKey: CIVector(x: 0, y: 0), kCIInputScaleKey: 2.0])
        #expect(pixel(cells, 0, 0) == pixel(cells, 1, 0))
        #expect(pixel(cells, 2, 0) == pixel(cells, 3, 0))
        let white = solid([255, 255, 255, 255], 9, 9)
        let vignette = try apply("CIVignette", white, [kCIInputIntensityKey: 1.0])
        #expect(pixel(vignette, 4, 4)[0] > pixel(vignette, 0, 0)[0])
        let effect = try apply("CIVignetteEffect", white, [kCIInputCenterKey: CIVector(x: 4.5, y: 4.5), kCIInputRadiusKey: 2.0, "inputFalloff": 0.0])
        #expect(pixel(effect, 4, 4) == [255, 255, 255, 255])
        #expect(pixel(effect, 0, 0) == [0, 0, 0, 255])
    }
}

@Suite struct CompositingFilterTests {
    @Test func blendModesByName() throws {
        let fg = solid([255, 0, 0, 255]), bg = solid([128, 128, 128, 255])
        #expect(near(pixel(try apply("CIMultiplyBlendMode", fg, [kCIInputBackgroundImageKey: bg])), [128, 0, 0, 255]))
        #expect(near(pixel(try apply("CIScreenBlendMode", fg, [kCIInputBackgroundImageKey: bg])), [255, 128, 128, 255]))
        #expect(near(pixel(try apply("CIAdditionCompositing", fg, [kCIInputBackgroundImageKey: bg])), [255, 128, 128, 255]))
        #expect(near(pixel(try apply("CIMinimumCompositing", fg, [kCIInputBackgroundImageKey: bg])), [128, 0, 0, 255]))
        #expect(CIFilter.filterNames(inCategory: kCICategoryCompositeOperation).contains("CILuminosityBlendMode"))
        #expect(CIFilter.localizedDescription(forFilterName: "CIColorDodgeBlendMode")?.contains("color dodge") == true)
    }

    @Test func masksDissolveAndDifference() throws {
        let fg = solid([255, 0, 0, 255]), bg = solid([0, 0, 255, 255])
        let mask = image(4, 1) { x, _ in x < 2 ? [255, 255, 255, 255] : [0, 0, 0, 255] }
        let masked = try apply("CIBlendWithMask", fg, [kCIInputBackgroundImageKey: bg, kCIInputMaskImageKey: mask])
        #expect(pixel(masked, 0, 3) == [255, 0, 0, 255])
        #expect(pixel(masked, 3, 3) == [0, 0, 255, 255])
        let alphaMasked = try apply("CIBlendWithAlphaMask", fg, [kCIInputBackgroundImageKey: bg, kCIInputMaskImageKey: solid([0, 0, 0, 0])])
        #expect(pixel(alphaMasked) == [0, 0, 255, 255])
        let half = try apply("CIDissolveTransition", fg, [kCIInputTargetImageKey: bg, kCIInputTimeKey: 0.5])
        #expect(near(pixel(half), [128, 0, 128, 255]))
        let difference = try apply("CIColorAbsoluteDifference", solid([200, 50, 0, 255]), ["inputImage2": solid([50, 100, 0, 255])])
        #expect(near(pixel(difference), [150, 50, 0, 255]))
    }
}

@Suite(.serialized) struct RAWFilterTests {
    @Test func decodesThroughThePlatformAndAdjusts() throws {
        let saved = Platforms.current
        let platform = HeadlessPlatform()
        let gray = Bitmap(width: 2, height: 2, pixels: Array([[UInt8]](repeating: [64, 64, 64, 255], count: 4).joined()))
        platform.imageDecoder = { bytes in bytes == [0xD, 0xA, 0x6] ? gray : nil }
        Platforms.current = platform
        defer { Platforms.current = saved }

        let raw = try #require(CIRAWFilter(imageData: Data([0xD, 0xA, 0x6]), identifierHint: "com.adobe.raw-image"))
        #expect(raw.nativeSize == CGSize(width: 2, height: 2))
        #expect(raw.isContrastSupported && raw.isSharpnessSupported && !raw.isMoireReductionSupported)
        #expect(raw.supportedDecoderVersions == [.none])
        #expect(CIRAWFilter.supportedCameraModels.isEmpty)
        #expect(CIFilter.supportedRawCameraModels() == [])
        #expect(near(pixel(try #require(raw.outputImage)), [64, 64, 64, 255]))
        raw.exposure = 1
        #expect(near(pixel(try #require(raw.outputImage)), [128, 128, 128, 255]))
        raw.scaleFactor = 0.5
        #expect(raw.outputImage?.extent == CGRect(x: 0, y: 0, width: 1, height: 1))
        var done = false
        raw.downloadResources(timeout: 1) { error in done = error == nil }
        #expect(done)
    }

    @Test func gainMapsBrightenIntoFloatDestinations() throws {
        let sdr = solid([64, 64, 64, 255], 2, 2)
        let gain = solid([255, 255, 255, 255], 1, 1)
        let hdr = sdr.applyingGainMap(gain, headroom: 4)
        #expect(hdr.contentHeadroom == 4)
        #expect(hdr.extent == sdr.extent)
        var out = [Float](repeating: 0, count: 4)
        out.withUnsafeMutableBytes { raw in
            let destination = CIRenderDestination(bitmapData: raw.baseAddress!, width: 1, height: 1, bytesPerRow: 16, format: .RGBAf)
            destination.isClamped = false
            _ = try? context.startTask(toRender: hdr, from: CGRect(x: 0, y: 0, width: 1, height: 1), to: destination, at: .zero)
        }
        #expect(abs(out[0] - Float(64) / 255 * 4) < 0.02)
        #expect(sdr.applyingGainMap(solid([0, 0, 0, 255], 1, 1)).contentHeadroom == 4)
    }
}

extension RAWFilterTests {
    @Test func missingLinearFilterOutputPreservesTheDecodedPhoto() async throws {
        try await _SharedStateLock.run {
            let saved = Platforms.current
            let platform = HeadlessPlatform()
            platform.imageDecoder = { _ in Bitmap(width: 1, height: 1, pixels: [80, 112, 144, 255]) }
            Platforms.current = platform
            defer { Platforms.current = saved }
            let raw = try #require(CIRAWFilter(imageData: Data([7]), identifierHint: nil))
            let original = try #require(raw.outputImage)
            let incomplete = CIFilter()
            raw.linearSpaceFilter = incomplete
            let preserved = try #require(raw.outputImage)
            #expect(incomplete.value(forKey: kCIInputImageKey) is CIImage)
            #expect(incomplete.outputImage == nil)
            #expect(pixel(preserved) == pixel(original))
            raw.exposure = 1
            let brighter = try #require(raw.outputImage)
            #expect(pixel(brighter)[0] > pixel(original)[0])
        }
    }
}

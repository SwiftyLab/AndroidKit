import Foundation
import Testing
import CoreGraphics
@testable import CoreImage

private struct PreviewConstructor: CIFilterConstructor {
    func filter(withName name: String) -> CIFilter? { CIFilter(name: "CIColorInvert") }
}

private final class TileCopy: CIImageProcessorKernel {
    override class func process(with inputs: [any CIImageProcessorInput]?, arguments: [String: Any]?,
                                output: any CIImageProcessorOutput) throws {
        guard let input = inputs?.first else { return }
        guard input.roiTileCount == 1, input.roiTileIndex == 0, input.region == output.region,
              input.format == .RGBA8, output.format == .RGBA8 else { return }
        for row in 0..<Int(output.region.height) {
            output.baseAddress.advanced(by: row * output.bytesPerRow).copyMemory(
                from: input.baseAddress.advanced(by: row * input.bytesPerRow), byteCount: Int(output.region.width) * 4)
        }
    }
}

@Suite struct ImagePipelineTests {
    private let bounds = CGRect(x: 0, y: 0, width: 2, height: 2)

    private func pixel(_ image: CIImage, x: Int = 0, y: Int = 0) -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: 4)
        bytes.withUnsafeMutableBytes {
            CIContext().render(image, toBitmap: $0.baseAddress!, rowBytes: 4,
                               bounds: CGRect(x: x, y: y, width: 1, height: 1), format: .RGBA8, colorSpace: nil)
        }
        return bytes
    }

    @Test func customFilterExposesItsCatalogEntryAndTransformsTheInput() throws {
        let name = "CIRGBPreview"
        let reference = URL(fileURLWithPath: "/filters/preview.html")
        CIFilter.registerName(name, constructor: PreviewConstructor(),
                              classAttributes: [kCIAttributeReferenceDocumentation: reference])
        let preview = try #require(CIFilter(name: name, parameters: nil))
        #expect(CIFilter.filterNames(inCategory: nil).contains(name))
        #expect(!CIFilter.filterNames(inCategory: kCICategoryBuiltIn).contains(name))
        #expect(CIFilter.localizedReferenceDocumentation(forFilterName: name) == reference)
        #expect(preview.attributes[kCIAttributeFilterCategories] as? [String] == [])
        #expect(preview.attributes[kCIAttributeFilterDisplayName] as? String == "RGB Preview")
        preview.setValue(CIImage.red.cropped(to: bounds), forKey: kCIInputImageKey)
        let result = try #require(preview.outputImage)
        #expect(pixel(result) == [0, 255, 255, 255])
        let placeholder = CIFilter()
        placeholder.setValue(0.3, forKey: kCIInputAmountKey)
        placeholder.setDefaults()
        #expect(placeholder.number(kCIInputAmountKey) == 0)
        #expect(placeholder.attributes[kCIAttributeFilterDisplayName] != nil)
        #expect(result.applyingFilter("CIQRCodeGenerator") === result)
    }

    @Test func missingParametersResolveToNeutralCorrectionAndDefaultChannels() throws {
        let input = CIImage(color: CIColor(red: 0.6, green: 0.4, blue: 0.2)).cropped(to: bounds)
        let corrections = input
            .applyingFilter("CIVibrance", parameters: [kCIInputAmountKey: "invalid"])
            .applyingFilter("CIWhitePointAdjust", parameters: [kCIInputColorKey: "invalid"])
            .applyingFilter("CIToneCurve", parameters: ["inputPoint2": "invalid"])
            .applyingFilter("CIConvolution3X3", parameters: [kCIInputWeightsKey: "invalid"])
        #expect(pixel(corrections) == pixel(input))
        let stronger = input.applyingFilter("CIVibrance", parameters: [kCIInputAmountKey: 1.0])
        #expect(pixel(stronger)[0] > pixel(input)[0])
        #expect(pixel(stronger)[2] < pixel(input)[2])
        let channels = input.applyingFilter("CIColorMatrix", parameters: ["inputRVector": "invalid"])
        #expect(pixel(channels) == [0, 102, 51, 255])
        let generator = try #require(CIFilter(name: "CIConstantColorGenerator"))
        generator.setValue(nil, forKey: kCIInputColorKey)
        let black = try #require(generator.outputImage)
        #expect(pixel(black) == [0, 0, 0, 255])
        #expect(input.contentAverageLightLevel == 0)
        #expect(CIContext().workingColorSpace != nil)
    }

    @Test func transformsAndChannelMasksRespectTheBackgroundExtent() {
        let paper = CIImage.white.cropped(to: bounds)
        let shape = CIImage.red.cropped(to: CGRect(x: 0, y: 0, width: 1, height: 1))
        let shifted = shape.applyingFilter("CIAffineTransform", parameters: [
            kCIInputTransformKey: CGAffineTransform(translationX: 1, y: 1)
        ])
        let result = shifted.applyingFilter("CISourceOverCompositing", parameters: [kCIInputBackgroundImageKey: paper])
        #expect(result.extent == bounds && result.isOpaque)
        #expect(pixel(result, x: 1, y: 1) == [255, 0, 0, 255])
        #expect(pixel(result) == [255, 255, 255, 255])
        #expect(paper.composited(over: shape).isOpaque)
        let mask = CIImage.red.cropped(to: bounds)
        let selected = paper.applyingFilter("CIBlendWithRedMask", parameters: [kCIInputMaskImageKey: mask])
        let excluded = paper.applyingFilter("CIBlendWithBlueMask", parameters: [kCIInputMaskImageKey: mask])
        #expect(pixel(selected) == [255, 255, 255, 255])
        #expect(pixel(excluded) == [0, 0, 0, 0])
        let faded = paper.applyingFilter("CIDissolveTransition", parameters: [kCIInputTimeKey: 1.0])
        #expect(pixel(faded) == [0, 0, 0, 0])
    }

    @Test func gradientCrossesTheMidpointAndSurvivesSingleTileProcessing() throws {
        let generator = try #require(CIFilter(name: "CISmoothLinearGradient"))
        generator.setValue(CIVector(x: 0, y: 0), forKey: kCIInputPoint0Key)
        generator.setValue(CIVector(x: 2, y: 0), forKey: kCIInputPoint1Key)
        let gradient = try #require(generator.outputImage).cropped(to: bounds)
        let output = try TileCopy.apply(withExtent: bounds, inputs: [gradient], arguments: nil)
        #expect(pixel(output)[0] > pixel(output, x: 1)[0])
        #expect(pixel(output, x: 1, y: 1) == pixel(gradient, x: 1, y: 1))
        let empty = try TileCopy.apply(withExtent: bounds, inputs: nil, arguments: nil)
        #expect(pixel(empty) == [0, 0, 0, 0])
    }

    @Test func readbackReversesWholeRowsIncludingPadding() {
        var bytes: [UInt8] = [1, 2, 0, 3, 4, 0, 5, 6, 0]
        bytes.withUnsafeMutableBytes { CIContext.reverseRows($0.baseAddress!, bytesPerRow: 3, height: 3) }
        #expect(bytes == [5, 6, 0, 3, 4, 0, 1, 2, 0])
        let face = CIFaceFeature(bounds: bounds, parts: .init())
        #expect(!face.hasLeftEyePosition && face.leftEyePosition == .zero)
        #expect(!face.hasRightEyePosition && face.rightEyePosition == .zero)
        #expect(!face.hasMouthPosition && face.mouthPosition == .zero)
    }

    @Test func largeCodeRecoversVersionAndMessageWithDamagedVersionModules() throws {
        let message = String(repeating: "parcel-67/", count: 15)
        let symbol = try #require(QRCode.encode(Array(message.utf8), level: .high))
        let size = symbol.size
        let version = (size - 17) / 4
        try #require(version >= 7)
        var cells = symbol.modules
        for column in (size - 11)..<(size - 8) {
            cells[column].toggle()
            cells[column * size].toggle()
        }
        let measured = QRCode.readVersion(size: size) { x, y in cells[y * size + x] }
        #expect(measured == version)
        let decoded = try #require(QRCode.decode(size: size) { x, y in cells[y * size + x] })
        #expect(decoded.message == message && decoded.version == version)
        let filter = try #require(CIFilter(name: "CIQRCodeGenerator"))
        filter.setValue(Data(message.utf8), forKey: "inputMessage")
        filter.setValue(nil, forKey: "inputCorrectionLevel")
        let medium = try #require(filter.outputImage)
        #expect(medium.extent.width < CGFloat(size + 2))
    }
}

private final class WideComponentCopy: CIImageProcessorKernel {
    override class func formatForInput(at inputIndex: Int32) -> CIFormat { .RGBA16 }
    override class var outputFormat: CIFormat { .RGBA16 }

    override class func process(with inputs: [any CIImageProcessorInput]?, arguments: [String: Any]?,
                                output: any CIImageProcessorOutput) throws {
        guard let input = inputs?.first, input.format == .RGBA16, output.format == .RGBA16 else { return }
        let width = Int(output.region.width) * 8
        for y in 0..<Int(output.region.height) {
            output.baseAddress.advanced(by: y * output.bytesPerRow).copyMemory(
                from: input.baseAddress.advanced(by: y * input.bytesPerRow), byteCount: width)
        }
    }
}

extension ImagePipelineTests {
    @Test func wideComponentKernelKeepsChannelOrderAndClampsOverexposedValues() throws {
        let image = CIImage(color: CIColor(red: 1.5, green: 0.25, blue: 0, alpha: 1)).cropped(to: bounds)
        let result = try WideComponentCopy.apply(withExtent: bounds, inputs: [image], arguments: nil)
        #expect(pixel(result, x: 1, y: 1) == [255, 64, 0, 255])
        #expect(CIImage.empty().applyingGaussianBlur(sigma: 2).extent.isNull)
        #expect(CIImage.red.applyingGaussianBlur(sigma: 2).extent.isInfinite)
        #expect(result.applyingGaussianBlur(sigma: 2).extent == bounds.insetBy(dx: -6, dy: -6))
    }

    @Test func missingFilterImplementationPreservesTheArchiveNameWithoutInventingInputs() throws {
        let archive = NSKeyedArchiver(requiringSecureCoding: true)
        archive.encode("CIArchivedPreview", forKey: "name")
        archive.finishEncoding()
        let decoder = try NSKeyedUnarchiver(forReadingFrom: archive.encodedData)
        defer { decoder.finishDecoding() }
        let recovered = try #require(CIFilter(coder: decoder))
        #expect(recovered.name == "CIArchivedPreview")
        #expect(recovered.inputKeys.isEmpty)
        #expect(recovered.outputImage == nil)
    }

    @Test func byteSegmentsHonorAnExplicitQRCharacterSetBeforeTryingLatinOne() {
        // Byte mode, four bytes of Latin-1, followed by the terminator.
        let unlabeled: [UInt8] = [0x40, 0x44, 0x36, 0x16, 0x6e, 0x90]
        let latin: [UInt8] = [0x70, 0x34, 0x04, 0x43, 0x61, 0x66, 0xe9, 0]
        let forcedUTF8: [UInt8] = [0x71, 0xa4, 0x04, 0x43, 0x61, 0x66, 0xe9, 0]
        #expect(QRCode.Segments.text(unlabeled, version: 1) == "Café")
        #expect(QRCode.Segments.text(latin, version: 1) == "Café")
        #expect(QRCode.Segments.text(forcedUTF8, version: 1) == nil)
    }
}

import CoreGraphics
@testable import CoreImage
import Foundation
import Rasterizer
import Testing
import UIKitPlatform

private struct EncoderScope: TestTrait, TestScoping {
    func provideScope(for test: Test, testCase: Test.Case?, performing function: @Sendable () async throws -> Void) async throws {
        guard testCase != nil else { return try await function() }
        try await _SharedStateLock.run(function)
    }
}

private extension Trait where Self == EncoderScope {
    static var sharedState: Self { Self() }
}

private final class PreviewEncoder: SystemPlatform {
    var system: (any SystemService)? { nil }
    var appearance = SystemAppearance()
    var filesDirectory: String? { nil }
    func encodeImage(_ bitmap: Bitmap, format: ImageFileFormat, quality: Int) -> [UInt8]? {
        guard bitmap.width == 3, bitmap.height == 1 else { return nil }
        let marker: UInt8
        switch format {
        case .png: marker = 1
        case .jpeg: marker = 2
        @unknown default: return nil
        }
        return [marker, UInt8(quality)] + Array(bitmap.pixels.prefix(4))
    }
}

private final class ForegroundTile: CIImageProcessorKernel {
    override class func roiTileArray(forInput inputIndex: Int32, arguments: [String: Any]?, outputRect: CGRect) -> [CIVector] {
        inputIndex == 0 ? [CIVector(cgRect: outputRect)] : []
    }

    override class func process(with inputs: [any CIImageProcessorInput]?, arguments: [String: Any]?,
                                output: any CIImageProcessorOutput) throws {
        guard let inputs, inputs.count == 2, inputs[1].region.isEmpty, inputs[0].region == output.region,
              inputs[0].format == .RGBA8, output.format == .RGBA8 else { return }
        let source = inputs[0]
        for row in 0..<Int(output.region.height) {
            output.baseAddress.advanced(by: row * output.bytesPerRow).copyMemory(
                from: source.baseAddress.advanced(by: row * source.bytesPerRow), byteCount: Int(output.region.width) * 4)
        }
    }
}

private final class RegionRecordingKernel: CIColorKernel, @unchecked Sendable {
    private(set) var requested: [CGRect] = []
    override func apply(extent: CGRect, roiCallback callback: @escaping CIKernelROICallback, arguments args: [Any]) -> CIImage? {
        requested = args.indices.map { callback(Int32($0), extent) }
        return super.apply(extent: extent, roiCallback: callback, arguments: args)
    }
}

@Suite struct TileRenderAndEncodingTests {
    @Test(.sharedState) func encodingReceivesTheRenderedPixelsAndRoundedCompressionQuality() throws {
        let previous = SystemPlatforms.override
        SystemPlatforms.override = PreviewEncoder()
        defer { SystemPlatforms.override = previous }
        let region = CGRect(x: 0, y: 0, width: 3, height: 1)
        let input = CIImage.red.cropped(to: region).applyingFilter("CIColorInvert")
        let context = CIContext()
        let space = CGColorSpaceCreateDeviceRGB()
        let jpeg = context.jpegRepresentation(of: input, colorSpace: space, options: [.lossyCompressionQuality: Float(0.736)])
        #expect(jpeg == Data([2, 74, 0, 255, 255, 255]))
        let output = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: output) }
        try context.writeJPEGRepresentation(of: input, to: output, colorSpace: space, options: [.lossyCompressionQuality: CGFloat(1.4)])
        #expect(try Data(contentsOf: output) == Data([2, 100, 0, 255, 255, 255]))
        try context.writePNGRepresentation(of: input, to: output, format: .RGBA8, colorSpace: space)
        #expect(try Data(contentsOf: output) == Data([1, 100, 0, 255, 255, 255]))
    }

    @Test func unusedInputRequestsNoTilesAndTheDestinationCanForceOpaquePixels() throws {
        let bounds = CGRect(x: 0, y: 0, width: 1, height: 2)
        // The second row omits its unused trailing padding.
        let bytes = Data([32, 0, 0, 64, 0, 0, 0, 0, 0, 0, 128, 128])
        let image = CIImage(bitmapData: bytes, bytesPerRow: 8, size: bounds.size, format: .RGBA8, colorSpace: nil)
        let processed = try ForegroundTile.apply(withExtent: bounds, inputs: [image, .white], arguments: nil)
        let context = CIContext()
        var buffer = [UInt8](repeating: 0, count: 8)
        try buffer.withUnsafeMutableBytes { raw in
            let destination = CIRenderDestination(bitmapData: raw.baseAddress!, width: 1, height: 2, bytesPerRow: 4, format: .RGBA8)
            destination.alphaMode = .none
            let estimate = try context.estimateRender(processed, from: .null, to: destination, at: .zero)
            #expect(estimate.plannedPixelsProcessed == 0)
            #expect(estimate.plannedPassCount == 3)
            let task = try context.startTask(toRender: processed, to: destination)
            let info = try task.waitUntilCompleted()
            #expect(info.passCount == estimate.plannedPassCount)
            #expect(info.pixelsProcessed == 2)
        }
        #expect(buffer == [32, 0, 0, 255, 0, 0, 128, 255])
    }

    @Test func colorKernelsForwardTheRequestedRegionToBothBlendInputs() throws {
        let region = CGRect(x: 3, y: 1, width: 2, height: 3)
        let kernel = RegionRecordingKernel(mode: .sourceOver)
        let blended = try #require(kernel.apply(extent: region, arguments: [CIImage.red, CIImage.blue]))
        #expect(kernel.requested == [region, region])
        #expect(blended.extent == region)
        let rendered = try #require(CIContext().createCGImage(blended, from: region))
        #expect(Array(rendered.bitmap.pixels.prefix(4)) == [255, 0, 0, 255])
        let missing = RegionRecordingKernel(mode: nil)
        #expect(missing.name.isEmpty)
        #expect(missing.apply(extent: region, arguments: [CIImage.red, CIImage.blue]) == nil)
    }

    @Test func balancedContrastSkipsCorrectionAndUnboundedImagesCannotBeEncoded() {
        let row: [UInt8] = [0, 0, 0, 255, 255, 255, 255, 255]
        let data = Data(Array(repeating: row, count: 4).joined())
        let image = CIImage(bitmapData: data, bytesPerRow: 8, size: CGSize(width: 2, height: 4), format: .RGBA8, colorSpace: nil)
        #expect(image.autoAdjustmentFilters().isEmpty)
        let context = CIContext()
        for quality: Any in [CGFloat(0.7), Float(0.4)] {
            let result = context.jpegRepresentation(of: .red, colorSpace: CGColorSpaceCreateDeviceRGB(),
                                                    options: [.lossyCompressionQuality: quality])
            #expect(result == nil)
        }
    }
}

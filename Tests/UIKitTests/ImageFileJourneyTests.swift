import Foundation
import Testing
import CoreGraphics
import CoreImage
import Rasterizer
import UIKitPlatform

extension SharedStateTests {
@MainActor @Suite struct ImageFileJourneyTests {
    @Test func decodeAdjustFilterAndExportTheSameFile() throws {
        let previous = Platforms.current
        let platform = HeadlessPlatform()
        let marker = Data([0x11, 0x7e, 0x29])
        platform.imageDecoder = { bytes in
            guard bytes == Array(marker) else { return nil }
            return Bitmap(width: 2, height: 2, pixels: Array(repeating: [UInt8(64), 64, 64, 255], count: 4).flatMap { $0 })
        }
        Platforms.current = platform
        defer { Platforms.current = previous }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("input.raw")
        try marker.write(to: url)
        let source = try #require(CIImage(contentsOf: url))
        let decoded = try #require(CIImage(contentsOf: url, options: [:]))
        let fromData = try #require(CIImage(data: marker, options: [:]))
        #expect(source.extent == decoded.extent)
        #expect(decoded.extent == fromData.extent)
        let raw = try #require(CIRAWFilter(imageURL: url))
        #expect(raw.nativeSize == source.extent.size)
        #expect(CIRAWFilter.supportedCameraModels(with: raw.decoderVersion).isEmpty)
        #expect(!raw.isColorNoiseReductionSupported && !raw.isLuminanceNoiseReductionSupported)
        #expect(!raw.isDespeckleSupported && !raw.isDetailSupported && !raw.isHighlightRecoverySupported)
        #expect(!raw.isLensCorrectionSupported && !raw.isLocalToneMapSupported)
        #expect(raw.properties.isEmpty && raw.previewImage == nil)
        #expect(raw.portraitEffectsMatte == nil)
        #expect(raw.semanticSegmentationGlassesMatte == nil && raw.semanticSegmentationHairMatte == nil)
        #expect(raw.semanticSegmentationSkinMatte == nil && raw.semanticSegmentationSkyMatte == nil)
        #expect(raw.semanticSegmentationTeethMatte == nil)
        raw.exposure = 1
        let adjusted = try #require(raw.outputImage)
        let name = "CIColorInvert"
        #expect(CIFilter.filterNames(inCategories: [kCICategoryBuiltIn]).contains(name))
        let filter = try #require(CIFilter(name: name, withInputParameters: [kCIInputImageKey: adjusted]))
        #expect(filter.attributes[kCIAttributeFilterName] as? String == name)
        #expect(filter.outputKeys.contains(kCIOutputImageKey))
        filter.setDefaults()
        #expect(filter.value(forKey: kCIInputImageKey) as? CIImage === adjusted)
        let output = try #require(filter.outputImage)
        let context = CIContext()
        let image = try #require(context.createCGImage(output, from: source.extent))
        #expect(abs(Int(image.bitmap.pixels[0]) - 127) <= 1)
        let space = CGColorSpaceCreateDeviceRGB()
        let tiff = folder.appendingPathComponent("output.tiff")
        try context.writeTIFFRepresentation(of: output, to: tiff, format: .RGBA8, colorSpace: space)
        #expect(try Data(contentsOf: tiff) == context.tiffRepresentation(of: output, format: .RGBA8, colorSpace: space))
        let unavailable = folder.appendingPathComponent("unavailable")
        #expect(context.pngRepresentation(of: output, format: .RGBA8, colorSpace: space) == nil)
        #expect(throws: (any Error).self) { try context.writePNGRepresentation(of: output, to: unavailable, format: .RGBA8, colorSpace: space) }
        #expect(throws: (any Error).self) { try context.writeJPEGRepresentation(of: output, to: unavailable, colorSpace: space) }
        #expect(throws: (any Error).self) { try context.heif10Representation(of: output, colorSpace: space) }
        #expect(throws: (any Error).self) { try context.writeHEIF10Representation(of: output, to: unavailable, colorSpace: space) }
        #expect(throws: (any Error).self) { try context.writeOpenEXRRepresentation(of: output, to: unavailable) }
        #expect(!FileManager.default.fileExists(atPath: unavailable.path))
    }
}
}

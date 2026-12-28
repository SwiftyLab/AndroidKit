import Foundation
import Rasterizer
import Testing
@testable import UIKit
import UIKitPlatform

extension SharedStateTests {
    @MainActor @Suite(.serialized) struct DrawingAndImageAssetTests {
        private final class RecordingEncoder: SystemPlatform {
            var system: (any SystemService)? { nil }
            var appearance = SystemAppearance()
            var filesDirectory: String? { nil }
            var qualities = [Int]()
            var bitmaps = [Bitmap]()
            func encodeImage(_ bitmap: Bitmap, format: ImageFileFormat, quality: Int) -> [UInt8]? {
                guard case .jpeg = format else { return nil }
                qualities.append(quality)
                bitmaps.append(bitmap)
                return [0xff, 0xd8, UInt8(clamping: quality), 0xff, 0xd9]
            }
        }

        @Test func exportClampsQualityAndPreservesTheRenderedPixelsAtDeviceScale() throws {
            let encoder = RecordingEncoder()
            let saved = SystemPlatforms.override
            SystemPlatforms.override = encoder
            defer { SystemPlatforms.override = saved }
            let format = UIGraphicsImageRendererFormat()
            format.scale = 2
            let renderer = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 5), format: format)
            for (input, quality) in [(CGFloat(-0.25), 0), (CGFloat(0.666), 67), (CGFloat(1.75), 100)] {
                let encoded = renderer.jpegData(withCompressionQuality: input) { context in
                    context.cgContext.setFillColor(UIColor.red.cgColor)
                    context.fill(format.bounds)
                }
                #expect(encoded == Data([0xff, 0xd8, UInt8(quality), 0xff, 0xd9]))
                let bitmap = try #require(encoder.bitmaps.last)
                #expect(bitmap.width == 16 && bitmap.height == 10)
                #expect(Array(bitmap.pixels.prefix(4)) == [255, 0, 0, 255])
            }
            #expect(encoder.qualities == [0, 67, 100])
            let fallback = renderer.pngData { $0.fill(format.bounds) }
            #expect(Array(fallback.prefix(8)) == [137, 80, 78, 71, 13, 10, 26, 10])
        }

        private final class GenericRenderer: UIGraphicsImageRenderer {
            override var format: UIGraphicsRendererFormat { UIGraphicsRendererFormat() }
        }

        @Test func untypedGraphicsContextUsesOnePixelPerPointAndEmptyBoundsSkipDrawing() throws {
            let renderer = UIGraphicsRenderer(bounds: CGRect(x: 0, y: 0, width: 14, height: 7))
            try renderer.runDrawingActions { context in
                let capture = UIGraphicsImageRendererContext(_cgContext: context.cgContext, format: context.format)
                context.cgContext.setFillColor(UIColor.blue.cgColor)
                capture.fill(context.format.bounds)
                let image = capture.currentImage
                #expect(image.scale == 1 && image.size == context.format.bounds.size)
                #expect(image.cgImage?.bitmap.pixels.contains(255) == true)
            }
            let generic = GenericRenderer(size: CGSize(width: 14, height: 7))
            let data = generic.pngData { _ in Issue.record("An empty format cannot draw") }
            #expect(data.isEmpty)
        }

        @Test func replacingAndUnregisteringTraitlessArtworkClearsTheAsset() throws {
            let asset = UIImageAsset()
            let first = UIImage.Configuration()
            let second = first.withTraitCollection(nil)
            #expect(Set([first, second]).count == 1)
            let renderer = UIGraphicsImageRenderer(size: CGSize(width: 12, height: 10))
            let image = renderer.image { $0.fill($0.format.bounds) }
            let replacement = renderer.image { $0.stroke($0.format.bounds) }
            asset.register(image, with: first)
            let resolved = asset.image(with: second)
            #expect(resolved.cgImage === image.cgImage && resolved.imageAsset === asset)
            asset.register(replacement, with: second)
            #expect(asset.image(with: first).cgImage === replacement.cgImage)
            asset.unregisterImage(with: first)
            let unavailable = asset.image(with: first)
            #expect(unavailable.cgImage == nil)
            #expect(unavailable.isEqual(unavailable))
            #expect(!unavailable.isEqual(UIImage()))
            #expect(Set([unavailable, unavailable]).count == 1)
        }

        private final class RedEndpoint: UIColor, @unchecked Sendable {
            override func getHue(_ hue: UnsafeMutablePointer<CGFloat>?, saturation: UnsafeMutablePointer<CGFloat>?,
                                 brightness: UnsafeMutablePointer<CGFloat>?, alpha: UnsafeMutablePointer<CGFloat>?) -> Bool {
                let success = super.getHue(hue, saturation: saturation, brightness: brightness, alpha: alpha)
                hue?.pointee = 1
                return success
            }
        }

        @Test func oppositeEndsOfTheHueScaleHaveTheSameSpokenName() {
            let red = RedEndpoint(red: 1, green: 0, blue: 0, alpha: 1)
            #expect(red.accessibilityName == UIColor.red.accessibilityName)
            #expect(red.accessibilityName.contains("red"))
        }
    }
}

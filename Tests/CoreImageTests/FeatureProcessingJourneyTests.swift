import Foundation
import Testing
import CoreGraphics
@testable import CoreImage

private struct MessageSymbol: CIFilterProtocol {
    let generator: CIFilter
    var outputImage: CIImage? { generator.outputImage }
}

@Suite struct FeatureProcessingJourneyTests {
    @Test func restoredGeneratorProducesAReadableCodeWithOrderedCorners() throws {
        let generator = try #require(CIFilter(name: "CIQRCodeGenerator"))
        let archive = NSKeyedArchiver(requiringSecureCoding: true)
        generator.encode(with: archive)
        CIBarcodeDescriptor().encode(with: archive)
        archive.finishEncoding()
        let decoder = try NSKeyedUnarchiver(forReadingFrom: archive.encodedData)
        defer { decoder.finishDecoding() }
        #expect(CIFilter.supportsSecureCoding && CIBarcodeDescriptor.supportsSecureCoding)
        let decoded = try #require(CIFilter(coder: decoder))
        #expect(CIRAWFilter(coder: decoder) == nil)
        #expect(CIBarcodeDescriptor(coder: decoder) != nil)
        #expect(decoded.name == generator.name)
        let symbol = MessageSymbol(generator: decoded)
        #expect(MessageSymbol.customAttributes() == nil)
        decoded.setValue(Data("ticket-87".utf8), forKey: "inputMessage")
        let image = try #require(symbol.outputImage)
        let enlarged = image.transformed(by: CGAffineTransform(scaleX: 6, y: 6))
        let page = CIImage(color: .white).cropped(to: enlarged.extent.insetBy(dx: -24, dy: -24))
        let detector = try #require(CIDetector(ofType: CIDetectorTypeQRCode, context: nil,
                                               options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]))
        let features = detector.features(in: enlarged.composited(over: page))
        let code = try #require(features.first as? CIQRCodeFeature)
        #expect(code.messageString == "ticket-87")
        #expect(code.bottomRight.x > code.bottomLeft.x && code.bottomRight.y < code.topRight.y)
        #expect(page.extent.contains(code.bounds))
    }

    @Test func textLinesKeepTheCornersOfTheirPerspectiveCrop() throws {
        let quad = Quad(topLeft: CGPoint(x: 1, y: 12), topRight: CGPoint(x: 20, y: 10),
                        bottomLeft: CGPoint(x: 2, y: 1), bottomRight: CGPoint(x: 19, y: 2))
        let frame = CIRectangleFeature(quad: quad)
        let line = CITextFeature(quad: quad, subFeatures: nil)
        let block = CITextFeature(quad: quad, subFeatures: [line])
        let recovered = try #require(block.subFeatures?.first as? CITextFeature)
        #expect(recovered.type == CIFeatureTypeText && frame.type == CIFeatureTypeRectangle)
        #expect(recovered.subFeatures == nil)
        #expect(frame.topLeft == quad.topLeft && frame.topRight == quad.topRight)
        #expect(frame.bottomLeft == quad.bottomLeft && frame.bottomRight == quad.bottomRight)
        #expect(recovered.topLeft == frame.topLeft && recovered.topRight == frame.topRight)
        #expect(recovered.bottomLeft == frame.bottomLeft && recovered.bottomRight == frame.bottomRight)
        #expect(frame.bounds == CGRect(x: 1, y: 1, width: 19, height: 11))
        #expect(recovered.bounds == frame.bounds)
        let page = CIFilterShape(rect: CGRect(x: 0, y: 0, width: 16, height: 16))
        let clipped = page.intersect(with: recovered.bounds)
        #expect(clipped.extent == CGRect(x: 1, y: 1, width: 15, height: 11))
        let crop = CIImage.red.cropped(to: clipped.extent)
        let result = try #require(CIContext().createCGImage(crop, from: crop.extent))
        #expect(result.width == 15 && result.height == 11)
    }

    @Test func trackingDistinguishesMissingMetadataFromAZeroAngle() {
        let box = CGRect(x: 0, y: 0, width: 10, height: 12)
        let first = CIFaceFeature(bounds: box, parts: .init())
        #expect(!first.hasTrackingID && first.trackingID == 0)
        #expect(!first.hasTrackingFrameCount && first.trackingFrameCount == 0)
        #expect(!first.hasFaceAngle && first.faceAngle == 0)
        let tracked = CIFaceFeature(bounds: box, parts: .init(trackingID: 17, trackingFrameCount: 4,
                                                            faceAngle: 0, leftEyeClosed: true))
        #expect(tracked.hasTrackingID && tracked.trackingID == 17)
        #expect(tracked.hasTrackingFrameCount && tracked.trackingFrameCount == 4)
        #expect(tracked.hasFaceAngle && tracked.faceAngle == 0)
        #expect(tracked.leftEyeClosed && !tracked.rightEyeClosed)
    }

    @Test func tiledAndMultipleDefaultOutputsRenderTransparentOnTheCPU() throws {
        #expect(COREIMAGE_SUPPORTS_OPENGLES == 0 && UNIFIED_CORE_IMAGE == 1)
        #expect(CIDynamicRangeOption(rawValue: "constrainedHigh") == .constrainedHigh)
        let tiles = [CGRect(x: 0, y: 0, width: 2, height: 2), CGRect(x: 2, y: 0, width: 3, height: 2)]
        let vectors = tiles.map { CIVector(cgRect: $0) }
        let region = tiles[0].union(tiles[1])
        let image = CIImage.blue.cropped(to: region)
        let tiled = try CIImageProcessorKernel.apply(tiledExtent: vectors, inputs: [image], arguments: nil)
        let pieces = try CIImageProcessorKernel.apply(withExtents: vectors, inputs: [image], arguments: nil)
        #expect(tiled.extent == region && pieces.map(\.extent) == tiles)
        let context = CIContext()
        for output in pieces + [tiled] {
            let bitmap = try #require(context.createCGImage(output, from: output.extent))
            #expect(bitmap.bitmap.pixels.allSatisfy { $0 == 0 })
        }
        let warp = CIWarpKernel(mode: nil)
        #expect(warp.apply(extent: region, roiCallback: { _, rect in rect }, image: image, arguments: []) == nil)
        let overlay = CIKernel(mode: .sourceOver)
        overlay.setROISelector("regionOfInterest:forRect:")
        let composite = try #require(overlay.apply(extent: region, roiCallback: { _, rect in rect },
                                                   arguments: [tiled, image]))
        let rendered = try #require(context.createCGImage(composite, from: region))
        #expect(Array(rendered.bitmap.pixels.prefix(4)) == [0, 0, 255, 255])
    }
}

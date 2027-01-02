import Foundation
import Testing
import CoreGraphics

@Suite struct BitmapDrawingJourneyTests {
    private let bounds = CGRect(x: 0, y: 0, width: 32, height: 24)
    private let rgb = CGColorSpaceCreateDeviceRGB()
    private let gray = CGColorSpaceCreateDeviceGray()
    private let format = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)

    private func canvas() throws -> CGContext {
        try #require(CGContext(data: nil, width: 32, height: 24, bitsPerComponent: 8, bytesPerRow: 128,
                               space: rgb, bitmapInfo: format))
    }

    @Test func userAndDeviceCoordinatesRoundTripAcrossSavedGraphicsState() throws {
        let context = try canvas()
        context.saveGState()
        context.translateBy(x: 3, y: 2)
        context.scaleBy(x: 2, y: 4)
        let rect = CGRect(x: 2, y: 1, width: 5, height: 2)
        #expect(context.convertToUserSpace(context.convertToDeviceSpace(rect.origin)) == rect.origin)
        #expect(context.convertToUserSpace(context.convertToDeviceSpace(rect.size)) == rect.size)
        #expect(context.convertToUserSpace(context.convertToDeviceSpace(rect)) == rect)
        context.setShouldAntialias(false)
        context.setAllowsAntialiasing(false)
        context.interpolationQuality = .high
        context.textMatrix = CGAffineTransform(1, 0, 0, 1, 8, 12)
        context.setTextDrawingMode(.fillStroke)
        #expect(context.interpolationQuality == .high)
        #expect(context.textPosition == CGPoint(x: 8, y: 12))
        context.restoreGState()
        #expect(context.textPosition == .zero)
        #expect(context.convertToDeviceSpace(CGPoint.zero) == CGPoint(x: 0, y: 24))
    }

    @Test func colorConversionGradientAndClippingSurviveRendering() throws {
        let red = CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)
        let sample = try #require(CGColor(colorSpace: rgb, components: [1, 0, 0, 1]))
        let mono = try #require(sample.converted(to: gray, intent: .perceptual, options: nil))
        #expect(Set([rgb, gray, CGColorSpaceCreateDeviceRGB()]).count == 2)
        #expect(Set([red, sample, mono]).count == 2)
        #expect(red.numberOfComponents == rgb.numberOfComponents + 1)
        #expect(mono.numberOfComponents == gray.numberOfComponents + 1)
        #expect(abs(mono.rgba.r - 0.299) < 0.0001)
        let context = try canvas()
        context.clip(to: [CGRect(x: 0, y: 4, width: 32, height: 16)])
        #expect(context.boundingBoxOfClipPath.height == 16)
        let gradient = CGGradient(colors: [red, .white, .black])
        #expect(gradient.locations == [0, 0.5, 1])
        context.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 32, y: 0), options: [])
        context.resetClip()
        #expect(context.boundingBoxOfClipPath == bounds)
        context.clear(CGRect(x: 12, y: 0, width: 8, height: 24))
        context.flush()
        context.synchronize()
        let image = try #require(context.makeImage())
        #expect(context.bytesPerRow == image.bytesPerRow)
        #expect(image.bytesPerRow == 128)
        #expect(context.bitsPerPixel == image.bitsPerPixel)
        #expect(context.bitsPerComponent == image.bitsPerComponent)
        #expect(context.colorSpace == image.colorSpace)
        #expect(image.bitmapInfo == format)
        #expect(image.bitmap.pixels[3] == 0)
        #expect(image.bitmap.pixels[12 * 128 + 3] == 255)
        #expect(image.bitmap.pixels[12 * 128 + 16 * 4 + 3] == 0)
        let other = try #require(context.makeImage())
        #expect(Set([image, image, other]).count == 2)
    }

    @Test func curvedOutlineCopiesAndDrawsWithoutMutatingItsOriginalPath() throws {
        let context = try canvas()
        context.setFillColorSpace(rgb)
        context.setStrokeColorSpace(gray)
        context.setFillColor([1, 0, 0, 1])
        context.setStrokeColor([0.5, 1])
        context.addLines(between: [CGPoint(x: 1, y: 1), CGPoint(x: 10, y: 1)])
        context.addCurve(to: CGPoint(x: 20, y: 10), control1: CGPoint(x: 18, y: 1), control2: CGPoint(x: 20, y: 6))
        context.addQuadCurve(to: CGPoint(x: 10, y: 20), control: CGPoint(x: 20, y: 20))
        context.addArc(tangent1End: CGPoint(x: 1, y: 20), tangent2End: CGPoint(x: 1, y: 1), radius: 3)
        #expect(!context.isPathEmpty)
        let path = try #require(context.path)
        #expect(path.currentPoint == context.currentPointOfPath)
        #expect(path.boundingBox == context.boundingBoxOfPath)
        let offset = try #require(path.copy(using: [CGAffineTransform(translationX: 2, y: 3)]))
        #expect(offset.boundingBox == path.boundingBox.offsetBy(dx: 2, dy: 3))
        #expect(Set([path, path, offset]).count == 2)
        context.closePath()
        context.drawPath(using: .eoFillStroke)
        #expect(context.isPathEmpty)
        #expect(try #require(context.makeImage()).bitmap.pixels.contains(255))
    }

    @Test func bitmapAndLayerBackingsReplayColoredPrimitives() throws {
        let context = try canvas()
        let layer = try #require(CGLayer(context, size: bounds.size, auxiliaryInfo: nil))
        #expect(Set([layer, layer]).count == 1)
        #expect(CGLayer.typeID != 0)
        let backing = try #require(layer.context)
        backing.setFillColor(gray: 1, alpha: 1)
        backing.fill([bounds])
        backing.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
        backing.fill(CGRect(x: 4, y: 4, width: 24, height: 16))
        backing.setStrokeColor(gray: 0, alpha: 1)
        backing.stroke(bounds.insetBy(dx: 2, dy: 2), width: 1)
        backing.setShadow(offset: CGSize(width: 1, height: 1), blur: 1)
        backing.setStrokeColor(red: 0, green: 0, blue: 1, alpha: 1)
        backing.strokeLineSegments(between: [CGPoint(x: 5, y: 8), CGPoint(x: 27, y: 8)])
        context.draw(layer, at: .zero)
        let image = try #require(context.makeImage())
        let second = try canvas()
        second.draw(image, in: bounds, byTiling: true)
        let replay = try #require(second.makeImage())
        #expect(replay.bitmap.pixels == image.bitmap.pixels)
        #expect(Set(replay.bitmap.pixels).count > 1)
    }
}

extension BitmapDrawingJourneyTests {
    @Test func pathCoordinatesAndBooleanFlagsSurviveTheCBridge() {
        let flags: [DarwinBoolean] = [true, false, DarwinBoolean(true)]
        #expect(Set(flags).count == 2)
        #expect(flags.map { Bool($0) } == [true, false, true])
        let vector = CGVector(dx: Double(3.5), dy: Double(-1.25))
        var point = CGPoint(x: vector.dx, y: vector.dy)
        withUnsafeMutablePointer(to: &point) { address in
            let line = CGPathElement(type: .addLineToPoint, points: address)
            #expect(line.type == .addLineToPoint)
            #expect(line.points.pointee.applying(CGAffineTransform()) == CGPoint(x: 3.5, y: -1.25))
        }
        let encoded: NSString = "caf%C3%A9%2Fwest%20room"
        let preserved: NSString = "/"
        #expect(CFURLCreateStringByReplacingPercentEscapes(nil, encoded, preserved) == "café%2Fwest room")
    }
}

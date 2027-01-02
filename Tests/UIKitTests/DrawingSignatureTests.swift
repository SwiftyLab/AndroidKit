import CoreImage
import Foundation
import QuartzCore
import Rasterizer
import Testing
@testable import UIKit

/// Drawing types written with the same signatures as on iOS.
@Suite struct DrawingSignatureTests {
    @Test func pathElementsArriveThroughTheBlockAndTheFunction() {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 1, y: 2))
        path.addLine(to: CGPoint(x: 3, y: 4))
        path.addQuadCurve(to: CGPoint(x: 5, y: 6), control: CGPoint(x: 7, y: 8))
        path.closeSubpath()

        var seen: [(CGPathElementType, CGPoint)] = []
        path.applyWithBlock { element in
            seen.append((element.pointee.type, element.pointee.points[0]))
        }
        #expect(seen.map(\.0) == [.moveToPoint, .addLineToPoint, .addQuadCurveToPoint, .closeSubpath])
        #expect(seen[0].1 == CGPoint(x: 1, y: 2))
        #expect(seen[2].1 == CGPoint(x: 7, y: 8))

        var count = 0
        withUnsafeMutablePointer(to: &count) { counter in
            path.apply(info: counter) { info, _ in
                info!.assumingMemoryBound(to: Int.self).pointee += 1
            }
        }
        #expect(count == 4)
    }

    @Test func aLayerDrawsBackIntoAnotherContext() throws {
        let target = try #require(CGContext(data: nil, width: 20, height: 20, bitsPerComponent: 8, bytesPerRow: 80,
                                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: 0))
        let layer = try #require(CGLayer(target, size: CGSize(width: 10, height: 10), auxiliaryInfo: nil))
        #expect(layer.size == CGSize(width: 10, height: 10))
        let drawing = try #require(layer.context)
        drawing.setFillColor(UIColor.red.cgColor)
        drawing.fill(CGRect(x: 0, y: 0, width: 10, height: 10))
        target.draw(layer, at: CGPoint(x: 0, y: 0))
        let bitmap = try #require(target.makeImage()).bitmap
        let inked = (0..<(20 * 20)).filter { bitmap.pixels[$0 * 4 + 3] > 0 }.count
        #expect(inked == 100)
        #expect(CGLayer(target, size: .zero, auxiliaryInfo: nil) == nil)
        #expect(layer == layer)
    }

    @Test func colorSpaceModelIsATopLevelType() {
        let model: CGColorSpaceModel = CGColorSpaceCreateDeviceRGB().model
        #expect(model == .rgb)
        #expect(CGColorSpaceModel.XYZ.rawValue == 7)
    }

    @Test func layerContentsFormatIsTyped() {
        let layer = CALayer()
        #expect(layer.contentsFormat == .RGBA8Uint)
        layer.contentsFormat = .RGBA16Float
        #expect(layer.contentsFormat.rawValue == "RGBAh")
    }

    @Test func colorComponentsArePointed() {
        let color = CIColor(red: 0.1, green: 0.2, blue: 0.3, alpha: 0.4)
        let components: UnsafePointer<CGFloat> = color.components
        #expect(color.numberOfComponents == 4)
        #expect((0..<4).map { components[$0] } == [0.1, 0.2, 0.3, 0.4])
    }
}

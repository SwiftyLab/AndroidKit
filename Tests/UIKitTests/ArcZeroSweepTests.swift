import CoreGraphics
import Foundation
import Testing

@Suite struct ArcZeroSweepTests {
    @Test(arguments: [true, false])
    func zeroSweepLeavesTheDefaultRGBBitmapUntouched(clockwise: Bool) throws {
        let canvas = try #require(CGContext(data: nil, width: 16, height: 16, bitsPerComponent: 8,
                                            bytesPerRow: 64, space: nil, bitmapInfo: CGBitmapInfo(rawValue: 0)))
        let center = CGPoint(x: 8, y: 8)
        let path = CGMutablePath()
        path.addArc(center: center, radius: 5, startAngle: 0, endAngle: 0, clockwise: clockwise)
        #expect(path.currentPoint == CGPoint(x: 13, y: 8))
        #expect(path.boundingBox.size == .zero)
        canvas.setFillColor(CGColor.white)
        canvas.addPath(path)
        canvas.fillPath()
        let empty = try #require(canvas.makeImage())
        #expect(empty.bitmap.pixels.allSatisfy { $0 == 0 })
        path.addArc(center: center, radius: 5, startAngle: 0, endAngle: 2 * .pi, clockwise: clockwise)
        canvas.addPath(path)
        canvas.fillPath()
        let full = try #require(canvas.makeImage())
        #expect(full.bitmap.pixels.contains(255))
    }
}

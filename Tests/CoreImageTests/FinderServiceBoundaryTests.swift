@testable import CoreImage
import Testing

@Suite struct FinderServiceBoundaryTests {
    @Test func adjacentScansOfUnequalWidthMergeIntoOneFinderCandidate() throws {
        // Two neighboring scan lines through a skewed finder. Each has a matching
        // vertical cross-check, with a different center and module pitch.
        let side = 64
        var pixels = [UInt8](repeating: 255, count: side * side)
        for (center, pitch) in [(30, 4), (31, 6)] {
            for offset in 0..<(7 * pitch) {
                let band = offset / pitch
                guard band != 1 && band != 5 else { continue }
                let point = center - 7 * pitch / 2 + offset
                pixels[center * side + point] = 0
                pixels[point * side + center] = 0
            }
        }
        let image = BinaryImage(global: pixels, width: side, height: side)
        var finder = FinderPatternFinder(image: image)
        let centers = finder.find()
        let center = try #require(centers.first)
        #expect(centers.count == 1 && center.count == 2)
        #expect(center.x == 30.5 && center.y == 30.5)
        #expect(center.moduleSize == 5)
        #expect(QRLocator.find(in: image, maximumCount: 1).isEmpty)
    }
}

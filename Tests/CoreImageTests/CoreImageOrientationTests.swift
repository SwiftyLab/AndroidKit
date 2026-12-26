import Foundation
import Testing
import CoreGraphics
import CoreImage

// Orientation in Image I/O's type and the RAW filter's orientation (GL textures are in GLTextureTests).
@Suite struct CoreImageOrientationTests {
    private let tall = CIImage(color: CIColor(red: 1, green: 0, blue: 0)).cropped(to: CGRect(x: 0, y: 0, width: 2, height: 3))

    @Test func orientationsMatchTheirEXIFValues() {
        #expect(CGImagePropertyOrientation.up.rawValue == 1 && CGImagePropertyOrientation.left.rawValue == 8)
        #expect(CGImagePropertyOrientation.rightMirrored.rawValue == 7)
        for value in UInt32(1)...8 {
            let orientation = CGImagePropertyOrientation(rawValue: value)!
            #expect(tall.oriented(orientation).extent == tall.oriented(forExifOrientation: Int32(value)).extent)
            #expect(tall.orientationTransform(for: orientation) == tall.orientationTransform(forExifOrientation: Int32(value)))
        }
        #expect(tall.oriented(.right).extent.size == CGSize(width: 3, height: 2))
        #expect(tall.oriented(.up).extent == tall.extent)
    }
}

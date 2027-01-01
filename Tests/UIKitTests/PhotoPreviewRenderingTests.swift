import Foundation
import Testing
import Rasterizer
@testable import UIKit

/// A large photo drawn into a small preview, the way an app shows a camera photo with marks over it: a renderer
/// format of scale 1 and a context scaled down before the photo is drawn at its own size.
@MainActor @Suite struct PhotoPreviewRenderingTests {
    private func pixel(_ image: CGImage, _ x: Int, _ y: Int) -> (Int, Int, Int, Int) {
        let i = (y * image.bitmap.width + x) * 4
        let p = image.bitmap.pixels
        return (Int(p[i]), Int(p[i + 1]), Int(p[i + 2]), Int(p[i + 3]))
    }

    /// A white 3200 × 2400 photo with a red square at (2000, 1200), 400 points a side.
    private func photo() throws -> CGImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 3200, height: 2400), format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 3200, height: 2400))
            UIColor.red.setFill()
            context.fill(CGRect(x: 2000, y: 1200, width: 400, height: 400))
        }
        return try #require(image.cgImage)
    }

    @Test func aScaleOneFormatMakesOnePixelAPoint() throws {
        let format = UIGraphicsImageRendererFormat.preferred()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 160, height: 120), format: format).image { _ in }
        #expect(image.scale == 1)
        #expect(image.cgImage?.width == 160 && image.cgImage?.height == 120)
    }

    @Test func aScaledContextDrawsTheWholePhotoIntoThePreview() throws {
        let photo = try photo()
        let shrink: CGFloat = 0.5
        let format = UIGraphicsImageRendererFormat.preferred()
        format.scale = 1
        let preview = UIGraphicsImageRenderer(size: CGSize(width: 3200 * shrink, height: 2400 * shrink), format: format).image { context in
            context.cgContext.scaleBy(x: shrink, y: shrink)
            UIImage(cgImage: photo).draw(in: CGRect(x: 0, y: 0, width: 3200, height: 2400))
            // A mark drawn in the photo's coordinates lands on the same spot of the preview.
            UIColor.blue.setFill()
            context.fill(CGRect(x: 200, y: 200, width: 200, height: 200))
        }
        let image = try #require(preview.cgImage)
        #expect(image.width == 1600 && image.height == 1200)
        let red = pixel(image, 1100, 700), white = pixel(image, 400, 900), blue = pixel(image, 150, 150)
        #expect(red.0 > 200 && red.1 < 50 && red.2 < 50)
        #expect(white.0 > 200 && white.1 > 200 && white.2 > 200)
        #expect(blue.2 > 200 && blue.0 < 50)
        // The photo's edges reach the preview's: nothing of it is cut off or left undrawn.
        #expect(pixel(image, 1599, 1199).3 == 255 && pixel(image, 0, 0).3 == 255)
    }
}

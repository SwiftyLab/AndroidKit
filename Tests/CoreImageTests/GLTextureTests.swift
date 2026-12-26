import Foundation
import Testing
import CoreGraphics
import CoreImage

// OpenGL ES textures as images and destinations. The host has no GL context, so these check what happens without
// one; the round trip through a texture runs in HelloUIKit's Core Image textures demo on a device.

@Suite struct GLTextureTests {
    @Test func aTextureWithoutAContextIsAClearImageOfItsSize() throws {
        let image = CIImage(texture: 7, size: CGSize(width: 3, height: 2), flipped: false, colorSpace: nil)
        #expect(image.extent == CGRect(x: 0, y: 0, width: 3, height: 2))
        let cg = try #require(CIContext().createCGImage(image, from: image.extent))
        #expect(cg.width == 3 && cg.height == 2)
        var pixel = [UInt8](repeating: 9, count: 4)
        try pixel.withUnsafeMutableBytes { raw in
            let destination = CIRenderDestination(bitmapData: raw.baseAddress!, width: 1, height: 1, bytesPerRow: 4, format: .RGBA8)
            _ = try CIContext().startTask(toRender: image, to: destination)
        }
        #expect(pixel == [0, 0, 0, 0])
    }

    @Test func aTextureDestinationKeepsItsSizeAndNeedsAContext() {
        let destination = CIRenderDestination(glTexture: 5, target: 0x0DE1, width: 8, height: 4)
        #expect(destination.width == 8)
        #expect(destination.height == 4)
        #expect(throws: (any Error).self) { try CIContext().startTask(toRender: CIImage(color: .red), to: destination) }
        #expect(throws: (any Error).self) { try CIContext().startTask(toClear: destination) }
    }
}

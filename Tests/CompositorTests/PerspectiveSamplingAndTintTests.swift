@testable import Compositor
import Rasterizer
import Testing

@Suite struct PerspectiveSamplingAndTintTests {
    @Test func perspectiveSamplesBilinearTexelsAndRejectsEmptyImages() {
        var transform = Matrix4.identity
        transform.m[3] = 0.001
        var checker = Bitmap(width: 2, height: 2)
        checker.pixels = [255, 0, 0, 255, 0, 0, 255, 255, 0, 0, 255, 255, 255, 0, 0, 255]
        func draw(_ bitmap: Bitmap) -> Bitmap {
            let item = DrawItem(transform: transform, rect: SIMD4(0, 0, 9, 9),
                                color: Color(r: 1, g: 1, b: 1, a: 1),
                                fill: .texture(Texture(id: 3, version: 1, bitmap: bitmap), uv: SIMD4(0, 0, 1, 1)))
            var result = Bitmap(width: 9, height: 9)
            SoftwareRenderer().render([item], into: &result, clear: .clear)
            return result
        }
        let bitmap = draw(checker)
        let middle = bitmap.color(x: 4, y: 4)
        #expect(abs(middle.r - 0.5) < 0.01 && abs(middle.b - 0.5) < 0.01 && middle.a == 1)
        #expect(bitmap.color(x: 1, y: 1).r == 1 && bitmap.color(x: 7, y: 1).b == 1)
        #expect(draw(Bitmap(width: 1, height: 0)).pixels.allSatisfy { $0 == 0 })
    }

    @Test func tintAndZeroRadiusDesaturationAreComposedInOrder() {
        var layer = RenderNode()
        layer.bounds = SIMD4(0, 0, 16, 16)
        layer.backgroundColor = Color(r: 1, g: 1, b: 1, a: 1)
        layer.colorMultiplier = SIMD4(0, 1, 0, 1)
        var overlay = RenderNode()
        overlay.bounds = SIMD4(0, 0, 8, 16)
        overlay.backdrop = .init(radius: 0, saturation: 0)
        layer.children = [overlay]
        let items = DrawList.make(layer, scale: 1, viewport: SIMD2(16, 16))
        #expect(items.count == 2)
        var result = Bitmap(width: 16, height: 16)
        SoftwareRenderer().render(items, into: &result, clear: .clear)
        let left = result.color(x: 3, y: 5)
        let right = result.color(x: 12, y: 5)
        #expect(left.r == left.g && left.g == left.b && left.g > 0)
        #expect(right.g == 1 && right.r == 0 && right.b == 0)
    }
}

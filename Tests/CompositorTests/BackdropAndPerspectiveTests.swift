import Foundation
import Rasterizer
import Testing
@testable import Compositor

/// The software renderer's backdrop blur (behind visual effect views) and its perspective quads (3D flips).
@Suite struct BackdropAndPerspectiveTests {
    private func pixel(_ b: Bitmap, _ x: Int, _ y: Int) -> (r: Int, g: Int, b: Int, a: Int) {
        let i = (y * b.width + x) * 4
        return (Int(b.pixels[i]), Int(b.pixels[i + 1]), Int(b.pixels[i + 2]), Int(b.pixels[i + 3]))
    }

    /// Black left half, white right half, then a backdrop over the middle: the edge gets soft inside it and
    /// stays sharp outside it.
    @Test func backdropBlursWhatsUnderItOnly() {
        let items: [DrawItem] = [
            DrawItem(transform: .identity, rect: SIMD4(0, 0, 50, 60), color: Color(r: 0, g: 0, b: 0, a: 1)),
            DrawItem(transform: .identity, rect: SIMD4(50, 0, 50, 60), color: Color(r: 1, g: 1, b: 1, a: 1)),
            DrawItem(transform: .identity, rect: SIMD4(20, 20, 60, 20), color: Color(r: 0, g: 0, b: 0, a: 1),
                     fill: .backdrop(sigma: 6, saturation: 1)),
        ]
        var bitmap = Bitmap(width: 100, height: 60)
        SoftwareRenderer().render(items, into: &bitmap, clear: .clear)
        // Inside: just left of the edge is no longer black, just right no longer white.
        #expect(pixel(bitmap, 47, 30).r > 40)
        #expect(pixel(bitmap, 52, 30).r < 215)
        // The blur is monotonic across the edge.
        #expect(pixel(bitmap, 45, 30).r < pixel(bitmap, 55, 30).r)
        // Outside (above the backdrop): still sharp.
        #expect(pixel(bitmap, 47, 5).r == 0)
        #expect(pixel(bitmap, 52, 5).r == 255)
    }

    /// Saturation 0 turns the backdrop gray.
    @Test func backdropSaturationDesaturates() {
        let items: [DrawItem] = [
            DrawItem(transform: .identity, rect: SIMD4(0, 0, 40, 40), color: Color(r: 1, g: 0, b: 0, a: 1)),
            DrawItem(transform: .identity, rect: SIMD4(0, 0, 40, 40), color: Color(r: 0, g: 0, b: 0, a: 1),
                     fill: .backdrop(sigma: 1, saturation: 0)),
        ]
        var bitmap = Bitmap(width: 40, height: 40)
        SoftwareRenderer().render(items, into: &bitmap, clear: .clear)
        let p = pixel(bitmap, 20, 20)
        #expect(abs(p.r - p.g) < 6 && abs(p.g - p.b) < 6)
        #expect(p.r > 20)
    }

    /// A quad turned about the vertical axis with perspective: narrower than the flat one and a trapezoid
    /// (one side taller than the other).
    @Test func perspectiveQuadIsATrapezoid() {
        let angle: Float = 0.8
        let c = cosf(angle), s = sinf(angle)
        // Rotation about y, perspective m34 = -1/200, around the quad's center (50, 50).
        let rotation = Matrix4(SIMD16(c, 0, -s, 0, 0, 1, 0, 0, s, 0, c, 0, 0, 0, 0, 1))
        var perspective = Matrix4.identity
        perspective.m[11] = -1 / 200
        let m = Matrix4.translation(-50, -50).concat(rotation).concat(perspective).concat(.translation(50, 50))
        let items = [DrawItem(transform: m, rect: SIMD4(10, 10, 80, 80), color: Color(r: 1, g: 1, b: 1, a: 1))]
        var bitmap = Bitmap(width: 100, height: 100)
        SoftwareRenderer().render(items, into: &bitmap, clear: .clear)
        func column(_ x: Int) -> Int { (0..<100).filter { pixel(bitmap, x, $0).a > 128 }.count }
        let covered = (0..<100).filter { column($0) > 0 }
        let left = covered.first ?? 0, right = covered.last ?? 0
        #expect(right - left < 70)
        #expect(right - left > 20)
        #expect(abs(column(left + 2) - column(right - 2)) > 4)
    }
}

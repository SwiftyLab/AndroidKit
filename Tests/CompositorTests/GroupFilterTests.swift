import Foundation
import Rasterizer
import Testing
@testable import Compositor

/// Layers with filters and isolated groups: drawn into an image of their own, filtered, then composited.
@Suite struct GroupFilterTests {
    private func pixel(_ b: Bitmap, _ x: Int, _ y: Int) -> SIMD4<Int> {
        let i = (y * b.width + x) * 4
        return SIMD4(Int(b.pixels[i]), Int(b.pixels[i + 1]), Int(b.pixels[i + 2]), Int(b.pixels[i + 3]))
    }

    private func node(_ rect: SIMD4<Float>, _ color: Color) -> RenderNode {
        var n = RenderNode()
        n.bounds = SIMD4(0, 0, rect.z, rect.w)
        n.transform = .translation(rect.x, rect.y)
        n.backgroundColor = color
        return n
    }

    private func draw(_ root: RenderNode, size: Int, scale: Float = 1) -> Bitmap {
        let items = DrawList.make(root, scale: scale, viewport: SIMD2(Float(size), Float(size)))
        var bitmap = Bitmap(width: size, height: size)
        SoftwareRenderer().render(items, into: &bitmap, clear: .clear)
        return bitmap
    }

    /// The gray, straight color (0.5, 0.25, 1) at half opacity, premultiplied.
    private let color = Color(straightR: 0.5, g: 0.25, b: 1, a: 0.5)

    @Test func colorMatrixMapsStraightColorsAndKeepsAlpha() {
        var square = node(SIMD4(0, 0, 10, 10), color)
        // Brightness 0.25, then inverting: (0.75, 0.5, 1.25 → 1) → (0.25, 0.5, 0).
        square.filters = [.colorMatrix(ColorMatrix(offset: SIMD4(0.25, 0.25, 0.25, 0))),
                          .colorMatrix(ColorMatrix(r: SIMD4(-1, 0, 0, 0), g: SIMD4(0, -1, 0, 0), b: SIMD4(0, 0, -1, 0), offset: SIMD4(1, 1, 1, 0)))]
        let p = pixel(draw(square, size: 10), 5, 5)
        #expect(p == SIMD4(32, 64, 0, 128))
    }

    @Test func colorMatrixLeavesClearPixelsClear() {
        var outer = RenderNode()
        outer.bounds = SIMD4(0, 0, 20, 20)
        outer.children = [node(SIMD4(0, 0, 4, 4), .white)]
        outer.filters = [.colorMatrix(ColorMatrix(offset: SIMD4(0.5, 0.5, 0.5, 0)))]
        let b = draw(outer, size: 20)
        #expect(pixel(b, 10, 10) == .zero)
        #expect(pixel(b, 2, 2) == SIMD4(255, 255, 255, 255))
    }

    @Test func groupOpacityAppliesAfterTheFilter() {
        var square = node(SIMD4(0, 0, 10, 10), .black)
        square.opacity = 0.5
        square.filters = [.colorMatrix(ColorMatrix(offset: SIMD4(1, 1, 1, 0)))]
        #expect(pixel(draw(square, size: 10), 5, 5) == SIMD4(128, 128, 128, 128))
    }

    /// The edge of a blurred square follows the Gaussian's integral, in device pixels: radius 3 points at scale 2
    /// is a standard deviation of 6 pixels.
    @Test func blurIsAGaussianInDevicePixels() {
        var square = node(SIMD4(20, 20, 40, 40), .black)
        square.filters = [.blur(radius: 3, opaque: false)]
        let b = draw(square, size: 100, scale: 2)
        // The square covers device pixels 40..<120 across, and is clipped to the 100-pixel viewport.
        func phi(_ z: Double) -> Double { 0.5 * (1 + erf(z / 2.0.squareRoot())) }
        for x in 30..<52 {
            let d = Double(x) + 0.5 - 40
            let expected = Int((phi(d / 6) * 255).rounded())
            let middle = pixel(b, x, 80).w
            #expect(abs(middle - expected) <= 2, "x \(x): \(middle), expected \(expected)")
        }
        #expect(pixel(b, 80, 80).w == 255)
        #expect(pixel(b, 10, 80).w == 0)
    }

    /// Wide blurs run on a smaller copy and come out within a few levels of the exact Gaussian.
    @Test func wideBlurStaysCloseToTheGaussian() {
        var square = node(SIMD4(60, 60, 80, 80), .black)
        square.filters = [.blur(radius: 20, opaque: false)]
        let b = draw(square, size: 200)
        func phi(_ z: Double) -> Double { 0.5 * (1 + erf(z / 2.0.squareRoot())) }
        for x in stride(from: 20, to: 100, by: 5) {
            let d = Double(x) + 0.5 - 60
            let vertical = phi(40 / 20) - phi(-40 / 20)
            let expected = Int(((phi(d / 20) - phi((d - 80) / 20)) * vertical * 255).rounded())
            #expect(abs(pixel(b, x, 100).w - expected) <= 4, "x \(x)")
        }
    }

    /// An opaque blur keeps to the layer's bounds, repeats the edge there and is opaque.
    @Test func opaqueBlurRepeatsTheEdgeInsideTheBounds() {
        var layer = node(SIMD4(10, 10, 40, 40), .black)
        layer.children = [node(SIMD4(20, 0, 20, 40), .white)]
        layer.filters = [.blur(radius: 4, opaque: true)]
        let b = draw(layer, size: 60)
        #expect(pixel(b, 5, 30).w == 0)
        #expect(pixel(b, 55, 30).w == 0)
        // The black edge stays black; the white edge white.
        #expect(pixel(b, 10, 30) == SIMD4(0, 0, 0, 255))
        #expect(pixel(b, 49, 30) == SIMD4(255, 255, 255, 255))
        // Half way across the edge between them.
        #expect(abs(pixel(b, 29, 30).x - 115) <= 3 && abs(pixel(b, 30, 30).x - 140) <= 3)
        #expect(pixel(b, 30, 10).w == 255)
    }

    /// A parent's rounded clip cuts the blurred drawing after it's blurred.
    @Test func blurredGroupIsClippedByItsParent() {
        var parent = RenderNode()
        parent.bounds = SIMD4(0, 0, 40, 40)
        parent.transform = .translation(10, 10)
        parent.masksToBounds = true
        var child = node(SIMD4(0, 0, 40, 40), .white)
        child.filters = [.blur(radius: 2, opaque: false)]
        parent.children = [child]
        let b = draw(parent, size: 60)
        #expect(pixel(b, 8, 30).w == 0)
        // Inside, near the edge, the blur has let some white go.
        let edge = pixel(b, 10, 30).w
        #expect(edge > 100 && edge < 200)
    }

    /// Opacity on an isolated group fades the flattened drawing: overlapping children don't show through each other.
    @Test func isolatedGroupFadesAsOne() {
        func stack(isolated: Bool) -> RenderNode {
            var n = RenderNode()
            n.bounds = SIMD4(0, 0, 20, 20)
            n.opacity = 0.5
            n.isolatesGroup = isolated
            n.children = [node(SIMD4(0, 0, 12, 20), Color(r: 1, g: 0, b: 0, a: 1)), node(SIMD4(8, 0, 12, 20), Color(r: 1, g: 0, b: 0, a: 1))]
            return n
        }
        #expect(abs(pixel(draw(stack(isolated: false), size: 20), 10, 10).w - 191) <= 1)
        #expect(pixel(draw(stack(isolated: true), size: 20), 10, 10) == SIMD4(128, 0, 0, 128))
        #expect(pixel(draw(stack(isolated: true), size: 20), 2, 10) == SIMD4(128, 0, 0, 128))
    }

    /// Groups inside groups: each is filtered before its parent's filter.
    @Test func nestedGroupsFilterInsideOut() {
        var inner = node(SIMD4(0, 0, 10, 10), Color(r: 1, g: 0, b: 0, a: 1))
        // Red to its luminance gray, then inverted by the outer group.
        inner.filters = [.colorMatrix(ColorMatrix(r: SIMD4(0.2126, 0.7152, 0.0722, 0), g: SIMD4(0.2126, 0.7152, 0.0722, 0),
                                                  b: SIMD4(0.2126, 0.7152, 0.0722, 0)))]
        var outer = RenderNode()
        outer.bounds = SIMD4(0, 0, 10, 10)
        outer.children = [inner]
        outer.filters = [.colorMatrix(ColorMatrix(r: SIMD4(-1, 0, 0, 0), g: SIMD4(0, -1, 0, 0), b: SIMD4(0, 0, -1, 0), offset: SIMD4(1, 1, 1, 0)))]
        #expect(pixel(draw(outer, size: 10), 5, 5) == SIMD4(201, 201, 201, 255))
    }

    /// Filters that change nothing (a blur of radius 0, a zero brightness) draw the layer directly, as does an isolated
    /// group at full opacity.
    @Test func filtersThatChangeNothingDrawDirectly() throws {
        var square = node(SIMD4(0, 0, 10, 10), .black)
        square.filters = [.blur(radius: 0, opaque: false), .colorMatrix(.identity)]
        let item = try #require(DrawList.make(square, scale: 1, viewport: SIMD2(20, 20)).first)
        guard case .color = item.fill else { Issue.record("drawn as \(item.fill)"); return }
        square.filters = []
        square.isolatesGroup = true
        let isolated = try #require(DrawList.make(square, scale: 1, viewport: SIMD2(20, 20)).first)
        guard case .color = isolated.fill else { Issue.record("drawn as \(isolated.fill)"); return }
    }

    /// The draw list carries the group as one item with the group's items inside, moved to the group's image.
    @Test func drawListNestsTheGroupsItems() throws {
        var square = node(SIMD4(30, 20, 10, 10), .black)
        square.filters = [.blur(radius: 2, opaque: false)]
        let items = DrawList.make(square, scale: 1, viewport: SIMD2(100, 100))
        let item = try #require(items.first)
        guard case .group(let group) = item.fill else { Issue.record("not a group"); return }
        // The blur reaches 3 sigma past the square.
        #expect(group.width == 22 && group.height == 22)
        #expect(item.transform.apply(0, 0) == SIMD2(24, 14))
        #expect(group.items.first?.transform.apply(0, 0) == SIMD2(6, 6))
        #expect(group.filters == [.blur(sigma: 2, opaque: false)])
    }
}

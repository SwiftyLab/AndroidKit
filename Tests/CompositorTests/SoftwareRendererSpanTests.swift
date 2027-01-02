import Rasterizer
import Testing
@testable import Compositor

/// `SoftwareRenderer` skips the shape math in each row's interior run; that has to give exactly the
/// pixels the full per-pixel computation gives.
@Suite struct SoftwareRendererSpanTests {
    private func render(_ items: [DrawItem], spans: Bool, width: Int = 120, height: Int = 90) -> Bitmap {
        var renderer = SoftwareRenderer()
        renderer.usesSpans = spans
        var bitmap = Bitmap(width: width, height: height)
        renderer.render(items, into: &bitmap, clear: Color(r: 0.9, g: 0.9, b: 0.9, a: 1))
        return bitmap
    }

    private func checker(_ w: Int, _ h: Int) -> Texture {
        var b = Bitmap(width: w, height: h)
        for y in 0..<h {
            for x in 0..<w {
                let i = (y * w + x) * 4
                let on = (x / 2 + y / 2) % 2 == 0
                b.pixels[i] = on ? 200 : 20; b.pixels[i + 1] = UInt8(x * 255 / max(1, w - 1)); b.pixels[i + 2] = 90
                b.pixels[i + 3] = on ? 255 : 128
                b.pixels[i] = min(b.pixels[i], b.pixels[i + 3]); b.pixels[i + 1] = min(b.pixels[i + 1], b.pixels[i + 3])
                b.pixels[i + 2] = min(b.pixels[i + 2], b.pixels[i + 3])
            }
        }
        return Texture(id: 1, version: 1, bitmap: b)
    }

    @Test func spansMatchThePerPixelResult() {
        let scale = Matrix4.scale(2.625, 2.625)
        let items: [DrawItem] = [
            // Opaque and translucent fills, rounded, under a translated and scaled transform.
            DrawItem(transform: scale, rect: SIMD4(0, 0, 45, 34), color: Color(r: 1, g: 1, b: 1, a: 1)),
            DrawItem(transform: Matrix4.translation(3.3, 4.7).concat(scale), rect: SIMD4(1, 2, 30, 20),
                     radii: SIMD4(6, 2, 9, 0), color: Color(r: 0, g: 0.3, b: 0.6, a: 0.6)),
            // A border ring, a shadow and a texture, clipped by a rounded clip.
            DrawItem(transform: scale, rect: SIMD4(4, 4, 30, 22), radii: SIMD4(repeating: 5),
                     color: Color(r: 0.5, g: 0, b: 0, a: 1), borderWidth: 2.5,
                     clip: Clip(rect: SIMD4(10.2, 12.8, 100.5, 70.3), radius: 9)),
            DrawItem(transform: Matrix4.translation(0.4, 0.6).concat(scale), rect: SIMD4(10, 8, 20, 12),
                     radii: SIMD4(repeating: 4), color: Color(r: 0, g: 0, b: 0, a: 0.3), fill: .shadow(sigma: 2)),
            DrawItem(transform: scale, rect: SIMD4(12, 10, 18, 14), radii: SIMD4(repeating: 3), color: Color(r: 1, g: 1, b: 1, a: 1),
                     fill: .texture(checker(13, 9), uv: SIMD4(0, 0, 1, 1)), clip: Clip(rect: SIMD4(0, 30.5, 120, 90), radius: 0)),
            // Mirrored: the local x runs right to left.
            DrawItem(transform: Matrix4.scale(-2, 2).concat(Matrix4.translation(110, 0)), rect: SIMD4(2, 30, 20, 10),
                     radii: SIMD4(repeating: 3), color: Color(r: 0.2, g: 0.8, b: 0.2, a: 0.9)),
            // Wider than its rounding: no interior at all.
            DrawItem(transform: scale, rect: SIMD4(40, 2, 3, 3), radii: SIMD4(repeating: 1.5), color: Color(r: 0, g: 0, b: 1, a: 1)),
        ]
        let fast = render(items, spans: true), slow = render(items, spans: false)
        let differing = (0..<(fast.pixels.count / 4)).filter { i in
            (0..<4).contains { fast.pixels[i * 4 + $0] != slow.pixels[i * 4 + $0] }
        }
        #expect(differing.isEmpty, "\(differing.count) pixels differ, first at \(differing.first.map { ($0 % 120, $0 / 120) } as Any)")
    }

    @Test func rotatedItemsStillDraw() {
        // Rotation takes the per-pixel path throughout.
        let angle: Float = 0.3
        var m = Matrix4.scale(1, 1)
        m[0, 0] = cosApprox(angle); m[0, 1] = sinApprox(angle); m[1, 0] = -sinApprox(angle); m[1, 1] = cosApprox(angle)
        let item = DrawItem(transform: m.concat(Matrix4.translation(40, 10)), rect: SIMD4(0, 0, 40, 30), color: Color(r: 1, g: 0, b: 0, a: 1))
        let fast = render([item], spans: true), slow = render([item], spans: false)
        #expect(fast.pixels == slow.pixels)
        #expect(fast.color(x: 54, y: 30).r > 0.99)
    }

    @Test func shadowProfileMatchesTheExactFalloff() {
        for sigma: Float in [0.5, 3, 16, 40] {
            let profile = ShadowProfile(sigma: sigma)
            var worst: Float = 0
            var d = -8 * sigma
            while d < 8 * sigma {
                worst = max(worst, abs(profile.coverage(d) - SDF.blurredCoverage(d, sigma: sigma)))
                d += sigma / 37
            }
            #expect(worst < 1e-4, "sigma \(sigma): off by \(worst)")
        }
    }

    private func sinApprox(_ x: Float) -> Float { x - x * x * x / 6 + x * x * x * x * x / 120 }
    private func cosApprox(_ x: Float) -> Float { 1 - x * x / 2 + x * x * x * x / 24 }
}

/// The software renderer's shortcuts (constant-coverage rows beside a shape's middle, texel-for-pixel
/// textures, skipping the clear under an opaque background) give the pixels the full computation gives.
@Suite struct SoftwareRendererShortcutTests {
    private func render(_ items: [DrawItem], spans: Bool, into start: Bitmap? = nil, width: Int = 160, height: Int = 120) -> Bitmap {
        var renderer = SoftwareRenderer()
        renderer.usesSpans = spans
        var bitmap = start ?? Bitmap(width: width, height: height)
        renderer.render(items, into: &bitmap, clear: Color(r: 0.9, g: 0.9, b: 0.9, a: 1))
        return bitmap
    }

    private func gradient(_ w: Int, _ h: Int) -> Texture {
        var b = Bitmap(width: w, height: h)
        for y in 0..<h {
            for x in 0..<w {
                let i = (y * w + x) * 4, a = UInt8((x * 37 + y * 11) % 256)
                b.pixels[i] = UInt8(x * 255 / max(1, w - 1)) & a; b.pixels[i + 1] = UInt8(y * 255 / max(1, h - 1)) & a
                b.pixels[i + 2] = a / 2; b.pixels[i + 3] = a
            }
        }
        return Texture(id: 2, version: 1, bitmap: b)
    }

    @Test func shadowsAndRoundedShapesMatchThePerPixelResult() {
        let scale = Matrix4.scale(2.625, 2.625)
        let items: [DrawItem] = [
            DrawItem(transform: Matrix4.translation(0.3, 0.7).concat(scale), rect: SIMD4(8, 6, 40, 26), radii: SIMD4(9, 3, 9, 0),
                     color: Color(r: 0, g: 0, b: 0, a: 0.3), fill: .shadow(sigma: 3)),
            DrawItem(transform: scale, rect: SIMD4(8, 6, 40, 26), radii: SIMD4(9, 3, 9, 0), color: Color(r: 0.1, g: 0.4, b: 0.9, a: 1)),
            DrawItem(transform: scale, rect: SIMD4(10, 30, 44, 10), radii: SIMD4(repeating: 4), color: Color(r: 0.5, g: 0.2, b: 0, a: 0.7),
                     clip: Clip(rect: SIMD4(20.5, 70.2, 140.6, 118), radius: 6)),
            DrawItem(transform: Matrix4.scale(-2, 2).concat(Matrix4.translation(150, 0)), rect: SIMD4(5, 2, 30, 12),
                     radii: SIMD4(6, 1, 2, 5), color: Color(r: 0, g: 0, b: 0, a: 0.5), fill: .shadow(sigma: 2.5)),
            DrawItem(transform: scale, rect: SIMD4(2, 2, 56, 40), radii: SIMD4(repeating: 8), color: Color(r: 0, g: 0.5, b: 0, a: 1),
                     borderWidth: 1.5),
        ]
        let fast = render(items, spans: true), slow = render(items, spans: false)
        let differing = (0..<(fast.pixels.count / 4)).filter { i in (0..<4).contains { fast.pixels[i * 4 + $0] != slow.pixels[i * 4 + $0] } }
        #expect(differing.isEmpty, "\(differing.count) pixels differ, first at \(differing.first.map { ($0 % 160, $0 / 160) } as Any)")
    }

    @Test func texelForPixelTexturesCopyTheirTexels() {
        let texture = gradient(40, 30)
        // At 1:1 on whole pixels the texels come through as they are (over an opaque white background).
        let item = DrawItem(transform: Matrix4.translation(17, 9), rect: SIMD4(0, 0, 40, 30), color: Color(r: 1, g: 1, b: 1, a: 1),
                            fill: .texture(texture, uv: SIMD4(0, 0, 1, 1)))
        let background = DrawItem(transform: Matrix4.scale(1, 1), rect: SIMD4(0, 0, 160, 120), color: Color(r: 1, g: 1, b: 1, a: 1))
        let out = render([background, item], spans: true)
        for (x, y) in [(0, 0), (39, 29), (13, 7), (25, 21)] {
            let t = texture.bitmap.color(x: x, y: y), o = out.color(x: x + 17, y: y + 9)
            let expected = t.r + (1 - t.a)
            #expect(abs(o.r - expected) <= 1.0 / 255 + 1e-6, "texel \(x), \(y)")
        }
        #expect(render([background, item], spans: true).pixels == render([background, item], spans: false).pixels)
        // Half a pixel off the grid it's filtered, the same way in both paths.
        var shifted = item
        shifted.transform = Matrix4.translation(17.5, 9.25)
        #expect(render([background, shifted], spans: true).pixels == render([background, shifted], spans: false).pixels)
    }

    @Test func emptyTexturesDrawNothing() {
        let empty = Texture(id: 3, version: 1, bitmap: Bitmap(width: 0, height: 0))
        let item = DrawItem(transform: Matrix4.scale(2, 2), rect: SIMD4(10, 10, 30, 20), color: Color(r: 1, g: 1, b: 1, a: 1),
                            fill: .texture(empty, uv: SIMD4(0, 0, 1, 1)))
        #expect(render([item], spans: true).pixels == render([], spans: true).pixels)
    }

    @Test func anOpaqueBackgroundReplacesTheClear() {
        let background = DrawItem(transform: Matrix4.scale(2, 2), rect: SIMD4(0, 0, 80, 60), color: Color(r: 0.2, g: 0.3, b: 0.4, a: 1))
        var stale = Bitmap(width: 160, height: 120)
        for i in stale.pixels.indices { stale.pixels[i] = UInt8(i % 251) }
        #expect(render([background], spans: true, into: stale).pixels == render([background], spans: true).pixels)
        // A translucent or partial one doesn't: the clear shows through.
        var translucent = background
        translucent.color = Color(r: 0.1, g: 0.1, b: 0.1, a: 0.5)
        #expect(!SoftwareRenderer.coversOpaquely(translucent, stale))
        var partial = background
        partial.rect = SIMD4(0, 0, 79.5, 60)
        #expect(!SoftwareRenderer.coversOpaquely(partial, stale))
        #expect(SoftwareRenderer.coversOpaquely(background, stale))
    }
}

/// A shadow that excludes its shape (glass's) draws only outside the layer that casts it, so a translucent layer
/// doesn't show it through itself; an ordinary one still does, as Core Animation's does.
@Suite struct ShadowKnockoutTests {
    private func render(excludesShape: Bool) -> (items: [DrawItem], bitmap: Bitmap) {
        var layer = RenderNode()
        layer.transform = .translation(20, 20)
        layer.bounds = SIMD4(0, 0, 80, 30)
        layer.cornerRadius = 15
        layer.backgroundColor = Color(r: 0.24, g: 0.24, b: 0.24, a: 0.24)
        layer.shadow = RenderNode.Shadow(color: Color(r: 0, g: 0, b: 0, a: 0.5), radius: 8, offset: SIMD2(0, 2),
                                         rect: SIMD4(0, 0, 80, 30), cornerRadius: 15, excludesShape: excludesShape)
        var root = RenderNode()
        root.bounds = SIMD4(0, 0, 120, 70)
        root.children = [layer]
        let items = DrawList.make(root, scale: 1, viewport: SIMD2(120, 70))
        var bitmap = Bitmap(width: 120, height: 70)
        SoftwareRenderer().render(items, into: &bitmap, clear: Color(r: 1, g: 1, b: 1, a: 1))
        return (items, bitmap)
    }

    @Test func excludedShapeStaysClearInside() {
        let (items, bitmap) = render(excludesShape: true)
        let shadow = items.first { if case .shadow = $0.fill { true } else { false } }
        #expect(shadow?.knockout == SIMD2(0, -2))
        for (x, y) in [(60, 35), (30, 35), (90, 35), (60, 23), (60, 47)] {
            #expect(bitmap.color(x: x, y: y).r > 0.99, "(\(x), \(y)): \(bitmap.color(x: x, y: y))")
        }
        // Below the shape, the shadow.
        #expect(bitmap.color(x: 60, y: 53).r < 0.95)
    }

    @Test func ordinaryShadowShowsThroughATranslucentLayer() {
        let (items, bitmap) = render(excludesShape: false)
        #expect(items.allSatisfy { $0.knockout == nil })
        #expect(bitmap.color(x: 60, y: 35).r < 0.8)
    }

    @Test func perspectiveKnockoutMatchesTheFlatOne() {
        // Through the projective path (a perspective transform that's the identity on the plane).
        var m = Matrix4.translation(20, 20)
        m[0, 3] = 1e-6
        let item = DrawItem(transform: m, rect: SIMD4(0, 2, 80, 30), radii: SIMD4(repeating: 15),
                            color: Color(r: 0, g: 0, b: 0, a: 0.5), fill: .shadow(sigma: 4), knockout: SIMD2(0, -2))
        var bitmap = Bitmap(width: 120, height: 70)
        SoftwareRenderer().render([item], into: &bitmap, clear: Color(r: 1, g: 1, b: 1, a: 1))
        #expect(bitmap.color(x: 60, y: 35).r > 0.99)
        #expect(bitmap.color(x: 60, y: 53).r < 0.95)
    }
}

import Testing
@testable import Rasterizer

@Suite struct CoverageTests {
    @Test func reflectedPillClipsSeparableBlendModes() {
        let transform = Transform(a: -2, b: 0, c: 0, d: 2, tx: 40, ty: 0)
        #expect(transform.scale == 2)
        let path = Path.roundedRect(x: 0, y: 0, width: 20, height: 10, radius: 100)
        let mask = Coverage.mask(path: path.transformed(transform), rule: .nonZero, width: 40, height: 20)
        let background = Color(r: 1, g: 0, b: 1, a: 1)
        let foreground = Color(r: 0, g: 1, b: 1, a: 1)
        let blue = Color(r: 0, g: 0, b: 1, a: 1)
        let samples: [(BlendMode, Color)] = [(.multiply, blue), (.darken, blue), (.screen, .white), (.lighten, .white)]
        for (mode, expected) in samples {
            var bitmap = Bitmap(width: 40, height: 20)
            bitmap.clear(to: background)
            bitmap.fill(mask: mask, color: foreground, blend: mode)
            #expect(bitmap.color(x: 0, y: 0) == background)
            #expect(bitmap.color(x: 1, y: 10) == expected)
            #expect(bitmap.color(x: 20, y: 10) == expected)
        }
    }

    @Test func pixelAlignedRectIsFullyCovered() {
        let mask = Coverage.mask(path: .rect(x: 2, y: 2, width: 4, height: 3), rule: .nonZero, width: 10, height: 10)
        #expect(mask[x: 2, y: 2] == 1)
        #expect(mask[x: 5, y: 4] == 1)
        #expect(mask[x: 6, y: 4] == 0)
        #expect(mask[x: 1, y: 2] == 0)
        #expect(mask[x: 2, y: 5] == 0)
        #expect(mask.minY == 2 && mask.maxY == 4)
    }

    @Test func halfPixelEdgesGiveHalfCoverage() {
        let mask = Coverage.mask(path: .rect(x: 1.5, y: 0, width: 2, height: 1), rule: .nonZero, width: 5, height: 1)
        #expect(abs(mask[x: 1, y: 0] - 0.5) < 0.01)
        #expect(mask[x: 2, y: 0] == 1)
        #expect(abs(mask[x: 3, y: 0] - 0.5) < 0.01)
    }

    @Test func evenOddLeavesHoleNonZeroFillsIt() {
        var path = Path.rect(x: 0, y: 0, width: 10, height: 10)
        path.elements += Path.rect(x: 3, y: 3, width: 4, height: 4).elements
        let evenOdd = Coverage.mask(path: path, rule: .evenOdd, width: 10, height: 10)
        let nonZero = Coverage.mask(path: path, rule: .nonZero, width: 10, height: 10)
        #expect(evenOdd[x: 5, y: 5] == 0)
        #expect(nonZero[x: 5, y: 5] == 1)
        #expect(evenOdd[x: 1, y: 1] == 1)
    }

    @Test func circleAreaMatches() {
        let mask = Coverage.mask(path: .ellipse(x: 10, y: 10, width: 40, height: 40), rule: .nonZero, width: 60, height: 60)
        let area = mask.values.reduce(0, +)
        #expect(abs(area - Float.pi * 400) / (Float.pi * 400) < 0.01)
    }
}

@Suite struct StrokeTests {
    @Test func horizontalLineStrokeCoversItsWidth() {
        var path = Path()
        path.move(to: Point(2, 5)); path.line(to: Point(18, 5))
        let polys = Stroker.polygons(for: path, style: StrokeStyle(width: 2))
        let mask = Coverage.mask(polygons: polys, rule: .nonZero, width: 20, height: 10)
        #expect(mask[x: 10, y: 4] == 1)
        #expect(mask[x: 10, y: 5] == 1)
        #expect(mask[x: 10, y: 3] == 0)
        #expect(mask[x: 10, y: 6] == 0)
        #expect(mask[x: 1, y: 4] == 0)
    }

    @Test func squareCapsExtendTheLine() {
        var path = Path()
        path.move(to: Point(4, 5)); path.line(to: Point(10, 5))
        let mask = Coverage.mask(polygons: Stroker.polygons(for: path, style: StrokeStyle(width: 2, cap: .square)),
                                 rule: .nonZero, width: 20, height: 10)
        #expect(mask[x: 3, y: 4] == 1)
        #expect(mask[x: 10, y: 4] == 1)
    }

    @Test func dashesLeaveGaps() {
        var path = Path()
        path.move(to: Point(0, 5)); path.line(to: Point(20, 5))
        let style = StrokeStyle(width: 2, dashes: [4, 4])
        let mask = Coverage.mask(polygons: Stroker.polygons(for: path, style: style), rule: .nonZero, width: 20, height: 10)
        #expect(mask[x: 1, y: 4] == 1)
        #expect(mask[x: 5, y: 4] == 0)
        #expect(mask[x: 9, y: 4] == 1)
    }
}

@Suite struct BitmapTests {
    @Test func sourceOverBlendsPremultiplied() {
        var bitmap = Bitmap(width: 2, height: 1)
        bitmap.clear(to: .white)
        let mask = CoverageMask(width: 2, height: 1, fill: 1)
        bitmap.fill(mask: mask, color: Color(straightR: 1, g: 0, b: 0, a: 0.5))
        let c = bitmap.color(x: 0, y: 0)
        #expect(abs(c.r - 1) < 0.01 && abs(c.g - 0.5) < 0.01 && abs(c.b - 0.5) < 0.01 && c.a == 1)
    }

    @Test func drawImageScalesIt() {
        var src = Bitmap(width: 1, height: 1)
        src.clear(to: Color(r: 0, g: 0, b: 1, a: 1))
        var dst = Bitmap(width: 4, height: 4)
        dst.draw(src, transform: Transform(a: 2, b: 0, c: 0, d: 2, tx: 1, ty: 1), smooth: false)
        #expect(dst.color(x: 1, y: 1).b == 1)
        #expect(dst.color(x: 2, y: 2).b == 1)
        #expect(dst.color(x: 0, y: 0).a == 0)
        #expect(dst.color(x: 3, y: 3).a == 0)
    }

    @Test func trigMatchesWithinTolerance() {
        for i in 0..<64 {
            let x = Float(i) * 0.2 - 6
            #expect(abs(Stroker.cos(x) - Float(_cos(Double(x)))) < 1e-3)
        }
    }
}

private func _cos(_ x: Double) -> Double {
    // Reference cosine via Taylor series with range reduction in Double precision.
    var t = x.truncatingRemainder(dividingBy: 2 * Double.pi)
    if t < 0 { t += 2 * Double.pi }
    var sum = 1.0, term = 1.0
    for n in 1..<30 { term *= -t * t / Double((2 * n - 1) * (2 * n)); sum += term }
    return sum
}

/// A 4×4 transform in Core Animation's convention: points are row vectors, `p' = p × M`, so `a.concat(b)`
/// applies `a` first. Stored row-major (`m11, m12, …, m44`), which is also the column-major layout GLSL
/// reads as `Mᵀ`, so a shader computes `p'` as `M * vec4(p, 1)`.
public struct Matrix4: Equatable, Sendable {
    public var m: SIMD16<Float>

    public init(_ m: SIMD16<Float>) { self.m = m }

    public static let identity = Matrix4(SIMD16(1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1))

    public static func translation(_ x: Float, _ y: Float, _ z: Float = 0) -> Matrix4 {
        Matrix4(SIMD16(1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, x, y, z, 1))
    }

    public static func scale(_ x: Float, _ y: Float, _ z: Float = 1) -> Matrix4 {
        Matrix4(SIMD16(x, 0, 0, 0, 0, y, 0, 0, 0, 0, z, 0, 0, 0, 0, 1))
    }

    public subscript(row: Int, column: Int) -> Float {
        get { m[row * 4 + column] }
        set { m[row * 4 + column] = newValue }
    }

    /// `self` then `other`.
    public func concat(_ other: Matrix4) -> Matrix4 {
        var r = Matrix4(SIMD16(repeating: 0))
        for i in 0..<4 {
            for j in 0..<4 {
                var s: Float = 0
                for k in 0..<4 { s += self[i, k] * other[k, j] }
                r[i, j] = s
            }
        }
        return r
    }

    /// Maps a point in the plane z = 0, with the perspective divide.
    public func apply(_ x: Float, _ y: Float) -> SIMD2<Float> {
        let px = x * m[0] + y * m[4] + m[12]
        let py = x * m[1] + y * m[5] + m[13]
        let pw = x * m[3] + y * m[7] + m[15]
        return pw == 0 || pw == 1 ? SIMD2(px, py) : SIMD2(px / pw, py / pw)
    }

    /// Whether the transform maps z = 0 to the screen without perspective, so 2D math applies.
    public var isAffine2D: Bool { m[3] == 0 && m[7] == 0 && m[15] == 1 }

    /// The inverse of the 2D affine part (`m11 m12 m21 m22 m41 m42`), or nil if it's singular.
    public func inverseAffine2D() -> (a: Float, b: Float, c: Float, d: Float, tx: Float, ty: Float)? {
        let a = m[0], b = m[1], c = m[4], d = m[5], tx = m[12], ty = m[13]
        let det = a * d - b * c
        guard det != 0, det.isFinite else { return nil }
        let ia = d / det, ib = -b / det, ic = -c / det, id = a / det
        return (ia, ib, ic, id, -(tx * ia + ty * ic), -(tx * ib + ty * id))
    }

    /// The axis-aligned bounds of a rectangle after the transform.
    public func bounds(of rect: SIMD4<Float>) -> SIMD4<Float> {
        let corners = [apply(rect.x, rect.y), apply(rect.x + rect.z, rect.y),
                       apply(rect.x, rect.y + rect.w), apply(rect.x + rect.z, rect.y + rect.w)]
        var lo = corners[0], hi = corners[0]
        for c in corners.dropFirst() { lo = pointwiseMin(lo, c); hi = pointwiseMax(hi, c) }
        return SIMD4(lo.x, lo.y, hi.x, hi.y)
    }

    /// Roughly how many device units one local unit covers, for antialiasing widths.
    public var approximateScale: Float {
        let det = abs(m[0] * m[5] - m[1] * m[4])
        return det > 0 ? det.squareRoot() : 1
    }

    /// Whether it only scales and translates, so rectangles stay axis-aligned.
    public var isAxisAligned: Bool { isAffine2D && m[1] == 0 && m[4] == 0 }
}

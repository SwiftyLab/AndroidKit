import CoreGraphics
import Foundation

/// A 3D transform split into parts that interpolate the way Core Animation animates `transform`: translation,
/// scale, skew and perspective linearly, and the rotation as a quaternion along the shortest arc (the
/// decomposition the CSS Transforms spec gives, which has the same matrix layout as `CATransform3D`).
struct _DecomposedTransform: Equatable {
    var translation: SIMD3<Double> = .zero
    var scale: SIMD3<Double> = SIMD3(1, 1, 1)
    /// xy, xz, yz.
    var skew: SIMD3<Double> = .zero
    var perspective: SIMD4<Double> = SIMD4(0, 0, 0, 1)
    /// x, y, z, w.
    var quaternion: SIMD4<Double> = SIMD4(0, 0, 0, 1)

    typealias M = [[Double]]

    static func matrix(_ t: CATransform3D) -> M {
        [[Double(t.m11), Double(t.m12), Double(t.m13), Double(t.m14)],
         [Double(t.m21), Double(t.m22), Double(t.m23), Double(t.m24)],
         [Double(t.m31), Double(t.m32), Double(t.m33), Double(t.m34)],
         [Double(t.m41), Double(t.m42), Double(t.m43), Double(t.m44)]]
    }

    static func transform(_ m: M) -> CATransform3D {
        func c(_ i: Int, _ j: Int) -> CGFloat { CGFloat(m[i][j]) }
        return CATransform3D(m11: c(0, 0), m12: c(0, 1), m13: c(0, 2), m14: c(0, 3),
                             m21: c(1, 0), m22: c(1, 1), m23: c(1, 2), m24: c(1, 3),
                             m31: c(2, 0), m32: c(2, 1), m33: c(2, 2), m34: c(2, 3),
                             m41: c(3, 0), m42: c(3, 1), m43: c(3, 2), m44: c(3, 3))
    }

    static func multiply(_ a: M, _ b: M) -> M {
        var r = M(repeating: [0, 0, 0, 0], count: 4)
        for i in 0..<4 { for j in 0..<4 { r[i][j] = (0..<4).reduce(0) { $0 + a[i][$1] * b[$1][j] } } }
        return r
    }

    static func determinant3(_ m: M) -> Double {
        m[0][0] * (m[1][1] * m[2][2] - m[1][2] * m[2][1])
            - m[0][1] * (m[1][0] * m[2][2] - m[1][2] * m[2][0])
            + m[0][2] * (m[1][0] * m[2][1] - m[1][1] * m[2][0])
    }

    /// Nil for a singular transform (zero scale), which then interpolates element by element.
    init?(_ t: CATransform3D) {
        var m = Self.matrix(t)
        guard m[3][3] != 0 else { return nil }
        for i in 0..<4 { for j in 0..<4 { m[i][j] /= m[3][3] } }
        var p = m
        for i in 0..<3 { p[i][3] = 0 }
        p[3][3] = 1
        guard abs(Self.determinant3(p)) > 1e-12 else { return nil }
        if m[0][3] != 0 || m[1][3] != 0 || m[2][3] != 0 {
            // Solve rhs = perspective × P (row vector), i.e. perspective = rhs × P⁻¹.
            let rhs = SIMD4(m[0][3], m[1][3], m[2][3], m[3][3])
            let inv = CATransform3DInvert(Self.transform(p))
            let im = Self.matrix(inv)
            var out = SIMD4<Double>.zero
            for j in 0..<4 { out[j] = (0..<4).reduce(0) { $0 + rhs[$1] * im[$1][j] } }
            perspective = out
        }
        translation = SIMD3(m[3][0], m[3][1], m[3][2])
        var row = (0..<3).map { SIMD3(m[$0][0], m[$0][1], m[$0][2]) }
        func length(_ v: SIMD3<Double>) -> Double { (v * v).sum().squareRoot() }
        func dot(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> Double { (a * b).sum() }
        func cross(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> SIMD3<Double> {
            SIMD3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
        }
        scale.x = length(row[0]); row[0] /= scale.x
        skew.x = dot(row[0], row[1]); row[1] -= row[0] * skew.x
        scale.y = length(row[1]); row[1] /= scale.y; skew.x /= scale.y
        skew.y = dot(row[0], row[2]); row[2] -= row[0] * skew.y
        skew.z = dot(row[1], row[2]); row[2] -= row[1] * skew.z
        scale.z = length(row[2])
        guard scale.z > 1e-12 else { return nil }
        row[2] /= scale.z; skew.y /= scale.z; skew.z /= scale.z
        if dot(row[0], cross(row[1], row[2])) < 0 {
            scale *= -1
            for i in 0..<3 { row[i] *= -1 }
        }
        var q = SIMD4(0.5 * max(1 + row[0].x - row[1].y - row[2].z, 0).squareRoot(),
                      0.5 * max(1 - row[0].x + row[1].y - row[2].z, 0).squareRoot(),
                      0.5 * max(1 - row[0].x - row[1].y + row[2].z, 0).squareRoot(),
                      0.5 * max(1 + row[0].x + row[1].y + row[2].z, 0).squareRoot())
        if row[2].y > row[1].z { q.x = -q.x }
        if row[0].z > row[2].x { q.y = -q.y }
        if row[1].x > row[0].y { q.z = -q.z }
        quaternion = q
    }

    init() {}

    var transform: CATransform3D {
        var m: M = [[1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 1, 0], [0, 0, 0, 1]]
        for i in 0..<4 { m[i][3] = perspective[i] }
        for i in 0..<4 { for j in 0..<3 { m[3][i] += translation[j] * m[j][i] } }
        let x = quaternion.x, y = quaternion.y, z = quaternion.z, w = quaternion.w
        // Row-vector form (the transpose of the spec's column form), so rows stay rows.
        var r: M = [[1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 1, 0], [0, 0, 0, 1]]
        r[0][0] = 1 - 2 * (y * y + z * z); r[0][1] = 2 * (x * y + z * w); r[0][2] = 2 * (x * z - y * w)
        r[1][0] = 2 * (x * y - z * w); r[1][1] = 1 - 2 * (x * x + z * z); r[1][2] = 2 * (y * z + x * w)
        r[2][0] = 2 * (x * z + y * w); r[2][1] = 2 * (y * z - x * w); r[2][2] = 1 - 2 * (x * x + y * y)
        m = Self.multiply(r, m)
        var t: M = [[1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 1, 0], [0, 0, 0, 1]]
        if skew.z != 0 { t[2][1] = skew.z; m = Self.multiply(t, m) }
        if skew.y != 0 { t[2][1] = 0; t[2][0] = skew.y; m = Self.multiply(t, m) }
        if skew.x != 0 { t[2][0] = 0; t[1][0] = skew.x; m = Self.multiply(t, m) }
        for i in 0..<3 { for j in 0..<4 { m[i][j] *= scale[i] } }
        return Self.transform(m)
    }

    func interpolated(to b: _DecomposedTransform, _ t: Double) -> _DecomposedTransform {
        var r = _DecomposedTransform()
        r.translation = translation + (b.translation - translation) * t
        r.scale = scale + (b.scale - scale) * t
        r.skew = skew + (b.skew - skew) * t
        r.perspective = perspective + (b.perspective - perspective) * t
        // Spherical, along the shorter arc; past the ends (springs) the angle keeps going.
        var q2 = b.quaternion
        var d = (quaternion * q2).sum()
        if d < 0 { q2 = -q2; d = -d }
        d = min(d, 1)
        if d > 0.99999 {
            let q = quaternion + (q2 - quaternion) * t
            r.quaternion = q / max((q * q).sum().squareRoot(), 1e-12)
        } else {
            let theta = acos(d)
            let s = sin(theta)
            r.quaternion = quaternion * (sin((1 - t) * theta) / s) + q2 * (sin(t * theta) / s)
        }
        return r
    }
}

/// Core Animation's interpolation of transforms: decomposed when both ends decompose, else element-wise.
func _interpolateTransform(_ a: CATransform3D, _ b: CATransform3D, _ t: CGFloat) -> CATransform3D {
    if t == 0 { return a }
    if t == 1 { return b }
    if let da = _DecomposedTransform(a), let db = _DecomposedTransform(b) {
        return da.interpolated(to: db, Double(t)).transform
    }
    func mix(_ x: CGFloat, _ y: CGFloat) -> CGFloat { x + (y - x) * t }
    var r = a
    r.m11 = mix(a.m11, b.m11); r.m12 = mix(a.m12, b.m12); r.m13 = mix(a.m13, b.m13); r.m14 = mix(a.m14, b.m14)
    r.m21 = mix(a.m21, b.m21); r.m22 = mix(a.m22, b.m22); r.m23 = mix(a.m23, b.m23); r.m24 = mix(a.m24, b.m24)
    r.m31 = mix(a.m31, b.m31); r.m32 = mix(a.m32, b.m32); r.m33 = mix(a.m33, b.m33); r.m34 = mix(a.m34, b.m34)
    r.m41 = mix(a.m41, b.m41); r.m42 = mix(a.m42, b.m42); r.m43 = mix(a.m43, b.m43); r.m44 = mix(a.m44, b.m44)
    return r
}

// MARK: - Transform key paths

/// The parts of a transform `transform.rotation.z`, `transform.scale.x`, `transform.translation` and so on
/// read and write. Core Animation keeps them as separate values; here they're read from the matrix (assumed
/// to be translate · rotate · scale, as those key paths build) and written back by rebuilding it.
struct _TransformComponents {
    struct V3 { var x: CGFloat, y: CGFloat, z: CGFloat; init(_ x: CGFloat, _ y: CGFloat, _ z: CGFloat) { self.x = x; self.y = y; self.z = z } }
    var translation = V3(0, 0, 0)
    var scale = V3(1, 1, 1)
    var rotation = V3(0, 0, 0)

    init(_ t: CATransform3D) {
        translation = V3(t.m41, t.m42, t.m43)
        let sx = (t.m11 * t.m11 + t.m12 * t.m12 + t.m13 * t.m13).squareRoot()
        let sy = (t.m21 * t.m21 + t.m22 * t.m22 + t.m23 * t.m23).squareRoot()
        let sz = (t.m31 * t.m31 + t.m32 * t.m32 + t.m33 * t.m33).squareRoot()
        scale = V3(sx, sy, sz)
        // Euler angles of the rotation (applied x, then y, then z), from the scale-free 3×3.
        let r11 = sx == 0 ? 1 : t.m11 / sx, r12 = sx == 0 ? 0 : t.m12 / sx, r13 = sx == 0 ? 0 : t.m13 / sx
        let r23 = sy == 0 ? 0 : t.m23 / sy, r33 = sz == 0 ? 1 : t.m33 / sz
        let ry = asin(max(-1, min(1, -r13)))
        let rz = atan2(r12, r11)
        let rx = atan2(r23, r33)
        rotation = V3(rx, ry, rz)
    }

    var transform: CATransform3D {
        var t = CATransform3DMakeScale(scale.x, scale.y, scale.z)
        if rotation.x != 0 { t = CATransform3DConcat(t, CATransform3DMakeRotation(rotation.x, 1, 0, 0)) }
        if rotation.y != 0 { t = CATransform3DConcat(t, CATransform3DMakeRotation(rotation.y, 0, 1, 0)) }
        if rotation.z != 0 { t = CATransform3DConcat(t, CATransform3DMakeRotation(rotation.z, 0, 0, 1)) }
        return CATransform3DConcat(t, CATransform3DMakeTranslation(translation.x, translation.y, translation.z))
    }

    func value(_ sub: String) -> Any? {
        switch sub {
        case "rotation", "rotation.z": return rotation.z
        case "rotation.x": return rotation.x
        case "rotation.y": return rotation.y
        case "scale": return (scale.x + scale.y + scale.z) / 3
        case "scale.x": return scale.x
        case "scale.y": return scale.y
        case "scale.z": return scale.z
        case "translation": return CGSize(width: translation.x, height: translation.y)
        case "translation.x": return translation.x
        case "translation.y": return translation.y
        case "translation.z": return translation.z
        default: return nil
        }
    }

    mutating func set(_ sub: String, _ v: Any?) {
        if sub == "translation" {
            if let s = v as? CGSize { translation.x = s.width; translation.y = s.height }
            else if let p = _cgPoint(v) { translation.x = p.x; translation.y = p.y }
            return
        }
        guard let x = _cgScalar(v) else { return }
        switch sub {
        case "rotation", "rotation.z": rotation.z = x
        case "rotation.x": rotation.x = x
        case "rotation.y": rotation.y = x
        case "scale": scale = V3(x, x, x)
        case "scale.x": scale.x = x
        case "scale.y": scale.y = x
        case "scale.z": scale.z = x
        case "translation.x": translation.x = x
        case "translation.y": translation.y = x
        case "translation.z": translation.z = x
        default: break
        }
    }
}

// Material's tonal-spot color scheme: the light and dark color of each Material role, made from one brand color.
//
// Ported from material-color-utilities (https://github.com/material-foundation/material-color-utilities, commit
// e7dd2e6b54aa20d9a820aa11598a020e04ff9aa1), with changes: only the hue of a color, the HCT solver and the tonal-spot
// scheme at standard contrast are here, with the library's default 2021 spec, and the solver's table of channel
// boundaries is computed. The colors are the same as the library's. Its notice:
//
// Copyright 2023 Google LLC
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//      http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

import Foundation

/// The tonal-spot scheme of a source color, as 0xAARRGGBB by Material role name.
enum _TonalSpotScheme {
    /// A palette's chroma, and how far its hue is turned from the source color's.
    private enum Palette {
        case primary, secondary, tertiary, neutral, neutralVariant, error

        func color(sourceHue: Double, tone: Double) -> UInt32 {
            switch self {
            case .primary: return _HCT.color(hue: sourceHue, chroma: 36, tone: tone)
            case .secondary: return _HCT.color(hue: sourceHue, chroma: 16, tone: tone)
            case .tertiary: return _HCT.color(hue: sourceHue + 60, chroma: 24, tone: tone)
            case .neutral: return _HCT.color(hue: sourceHue, chroma: 6, tone: tone)
            case .neutralVariant: return _HCT.color(hue: sourceHue, chroma: 8, tone: tone)
            case .error: return _HCT.color(hue: 25, chroma: 84, tone: tone)
            }
        }
    }

    /// Each role's palette, and its tone (0 black to 100 white) in the light and dark appearances. The library also
    /// moves tones apart that have too little contrast, which none of these do at standard contrast.
    private static let tones: [(role: String, palette: Palette, light: Double, dark: Double)] = [
        ("primary", .primary, 40, 80), ("onPrimary", .primary, 100, 20),
        ("primaryContainer", .primary, 90, 30), ("onPrimaryContainer", .primary, 30, 90),
        ("secondary", .secondary, 40, 80), ("onSecondary", .secondary, 100, 20),
        ("secondaryContainer", .secondary, 90, 30), ("onSecondaryContainer", .secondary, 30, 90),
        ("tertiary", .tertiary, 40, 80), ("onTertiary", .tertiary, 100, 20),
        ("tertiaryContainer", .tertiary, 90, 30), ("onTertiaryContainer", .tertiary, 30, 90),
        ("error", .error, 40, 80), ("onError", .error, 100, 20),
        ("errorContainer", .error, 90, 30), ("onErrorContainer", .error, 30, 90),
        ("background", .neutral, 98, 6), ("onBackground", .neutral, 10, 90),
        ("surface", .neutral, 98, 6), ("onSurface", .neutral, 10, 90),
        ("surfaceVariant", .neutralVariant, 90, 30), ("onSurfaceVariant", .neutralVariant, 30, 80),
        ("surfaceDim", .neutral, 87, 6), ("surfaceBright", .neutral, 98, 24),
        ("surfaceContainerLowest", .neutral, 100, 4), ("surfaceContainerLow", .neutral, 96, 10),
        ("surfaceContainer", .neutral, 94, 12), ("surfaceContainerHigh", .neutral, 92, 17),
        ("surfaceContainerHighest", .neutral, 90, 22), ("surfaceTint", .primary, 40, 80),
        ("outline", .neutralVariant, 50, 60), ("outlineVariant", .neutralVariant, 80, 30),
        ("inverseSurface", .neutral, 20, 90), ("inverseOnSurface", .neutral, 95, 20),
        ("inversePrimary", .primary, 80, 40), ("scrim", .neutral, 0, 0), ("shadow", .neutral, 0, 0),
    ]

    static func colors(source: UInt32) -> [String: (light: UInt32, dark: UInt32)] {
        let hue = _HCT.hue(of: source)
        return Dictionary(uniqueKeysWithValues: tones.map {
            ($0.role, ($0.palette.color(sourceHue: hue, tone: $0.light), $0.palette.color(sourceHue: hue, tone: $0.dark)))
        })
    }
}

/// HCT, Material's color space: the hue and chroma of CAM16, and the tone (L*) of CIELAB.
enum _HCT {
    private typealias Vector = SIMD3<Double>

    private static func dot(_ a: Vector, _ b: Vector) -> Double { a.x * b.x + a.y * b.y + a.z * b.z }

    private static func multiply(_ v: Vector, _ m: (Vector, Vector, Vector)) -> Vector {
        Vector(dot(v, m.0), dot(v, m.1), dot(v, m.2))
    }

    // MARK: sRGB and CIELAB. Linear channels and Y go from 0 to 100.

    private static let yFromLinear = Vector(0.2126, 0.7152, 0.0722)

    private static func linearized(_ channel: Double) -> Double {
        let c = channel / 255
        return (c <= 0.040449936 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)) * 100
    }

    private static func delinearized(_ linear: Double) -> Double {
        let c = linear / 100
        return (c <= 0.0031308 ? c * 12.92 : 1.055 * pow(c, 1 / 2.4) - 0.055) * 255
    }

    private static func argb(_ linear: Vector) -> UInt32 {
        func channel(_ value: Double) -> UInt32 { UInt32(min(max(delinearized(value).rounded(), 0), 255)) }
        return 0xFF00_0000 | channel(linear.x) << 16 | channel(linear.y) << 8 | channel(linear.z)
    }

    private static func y(tone: Double) -> Double {
        let f = (tone + 16) / 116, cube = f * f * f
        return 100 * (cube > 216.0 / 24389 ? cube : (116 * f - 16) / (24389.0 / 27))
    }

    // MARK: CAM16, in the library's standard viewing conditions

    private struct Viewing {
        let n, aw, nbb, c, nc, fl, z: Double
        let rgbD: Vector

        init() {
            let luminance = 200 / Double.pi * y(tone: 50) / 100
            let white = multiply(Vector(95.047, 100, 108.883), coneFromXYZ)
            (c, nc) = (0.69, 1)
            let d = 1 - 1 / 3.6 * exp((-luminance - 42) / 92)
            rgbD = d * (100 / white) + 1 - d
            let k = 1 / (5 * luminance + 1), k4 = k * k * k * k, k4F = 1 - k4
            fl = k4 * luminance + 0.1 * k4F * k4F * pow(5 * luminance, 1.0 / 3)
            n = y(tone: 50) / 100
            z = 1.48 + n.squareRoot()
            nbb = 0.725 / pow(n, 0.2)
            let a = adapted(fl * rgbD * white / 100)
            aw = (40 * a.x + 20 * a.y + a.z) / 20 * nbb
        }
    }
    private static let viewing = Viewing()

    private static let coneFromXYZ = (
        Vector(0.401288, 0.650173, -0.051461), Vector(-0.250268, 1.204414, 0.045854), Vector(-0.002079, 0.048952, 0.953127)
    )
    private static let xyzFromLinear = (
        Vector(0.41233895, 0.35762064, 0.18051042), yFromLinear, Vector(0.01932141, 0.11916382, 0.95034478)
    )
    /// From linear RGB to cone responses scaled by the viewing conditions, and back.
    private static let scaledConeFromLinear = (
        Vector(0.001200833568784504, 0.002389694492170889, 0.0002795742885861124),
        Vector(0.0005891086651375999, 0.0029785502573438758, 0.0003270666104008398),
        Vector(0.00010146692491640572, 0.0005364214359186694, 0.0032979401770712076)
    )
    private static let linearFromScaledCone = (
        Vector(1373.2198709594231, -1100.4251190754821, -7.278681089101213),
        Vector(-271.815969077903, 559.6580465940733, -32.46047482791194),
        Vector(1.9622899599665666, -57.173814538844006, 308.7233197812385)
    )

    private static func adapted(_ cone: Vector) -> Vector {
        func adapt(_ value: Double) -> Double {
            let f = pow(abs(value), 0.42)
            return (value < 0 ? -400 : 400) * f / (f + 27.13)
        }
        return Vector(adapt(cone.x), adapt(cone.y), adapt(cone.z))
    }

    private static func unadapted(_ cone: Vector) -> Vector {
        func invert(_ value: Double) -> Double {
            let base = max(0, 27.13 * abs(value) / (400 - abs(value)))
            return (value < 0 ? -1 : 1) * pow(base, 1 / 0.42)
        }
        return Vector(invert(cone.x), invert(cone.y), invert(cone.z))
    }

    /// The hue of adapted cone responses, in radians.
    private static func hue(adapted a: Vector) -> Double {
        atan2((a.x + a.y - 2 * a.z) / 9, (11 * a.x - 12 * a.y + a.z) / 11)
    }

    /// The hue of a 0xAARRGGBB color, in degrees.
    static func hue(of color: UInt32) -> Double {
        let linear = Vector(linearized(Double(color >> 16 & 255)), linearized(Double(color >> 8 & 255)), linearized(Double(color & 255)))
        let cone = viewing.rgbD * multiply(multiply(linear, xyzFromLinear), coneFromXYZ)
        let degrees = hue(adapted: adapted(viewing.fl * cone / 100)) * 180 / .pi
        return degrees < 0 ? degrees + 360 : degrees
    }

    // MARK: The solver

    /// The 0xFFRRGGBB color of this hue (in degrees) and tone, with the chroma or the most of it sRGB has.
    static func color(hue: Double, chroma: Double, tone: Double) -> UInt32 {
        let y = y(tone: tone)
        if chroma < 0.0001 || tone < 0.0001 || tone > 99.9999 { return argb(Vector(repeating: y)) }
        let hue = hue.truncatingRemainder(dividingBy: 360) / 180 * .pi
        return argb(exact(hue: hue, chroma: chroma, y: y) ?? limit(hue: hue, y: y))
    }

    /// The linear RGB color with exactly this chroma, or nil when sRGB doesn't have it. Newton's method on CAM16's J.
    private static func exact(hue: Double, chroma: Double, y: Double) -> Vector? {
        let v = viewing
        var j = y.squareRoot() * 11
        let tInner = 1 / pow(1.64 - pow(0.29, v.n), 0.73)
        let p1 = 0.25 * (cos(hue + 2) + 3.8) * (50000.0 / 13) * v.nc * v.nbb
        let (sine, cosine) = (sin(hue), cos(hue))
        for round in 0..<5 {
            let normalized = j / 100
            let alpha = j == 0 ? 0 : chroma / normalized.squareRoot()
            let t = pow(alpha * tInner, 1 / 0.9)
            let p2 = v.aw * pow(normalized, 1 / v.c / v.z) / v.nbb
            let gamma = 23 * (p2 + 0.305) * t / (23 * p1 + 11 * t * cosine + 108 * t * sine)
            let (a, b) = (gamma * cosine, gamma * sine)
            let cone = Vector(460 * p2 + 451 * a + 288 * b, 460 * p2 - 891 * a - 261 * b, 460 * p2 - 220 * a - 6300 * b) / 1403
            let linear = multiply(unadapted(cone), linearFromScaledCone)
            guard linear.min() >= 0 else { return nil }
            let found = dot(yFromLinear, linear)
            guard found > 0 else { return nil }
            if round == 4 || abs(found - y) < 0.002 { return linear.max() > 100.01 ? nil : linear }
            j -= (found - y) * j / (2 * found)
        }
        return nil
    }

    /// The linear RGB color of this hue and Y on the surface of the RGB cube, which has the most chroma.
    private static func limit(hue target: Double, y: Double) -> Vector {
        var (left, right) = edge(hue: target, y: y)
        var leftHue = hue(linear: left)
        for axis in 0..<3 where left[axis] != right[axis] {
            // The channel's 8-bit values on either side, halved down to neighbours.
            let rising = left[axis] < right[axis]
            func below(_ value: Double) -> Int { Int((delinearized(value) - 0.5).rounded(.down)) }
            func above(_ value: Double) -> Int { Int((delinearized(value) - 0.5).rounded(.up)) }
            var leftPlane = rising ? below(left[axis]) : above(left[axis])
            var rightPlane = rising ? above(right[axis]) : below(right[axis])
            for _ in 0..<8 where abs(rightPlane - leftPlane) > 1 {
                let plane = (leftPlane + rightPlane) >> 1
                let t = (linearized(Double(plane) + 0.5) - left[axis]) / (right[axis] - left[axis])
                let middle = left + (right - left) * t, middleHue = hue(linear: middle)
                if inCyclicOrder(leftHue, target, middleHue) {
                    (right, rightPlane) = (middle, plane)
                } else {
                    (left, leftHue, leftPlane) = (middle, middleHue, plane)
                }
            }
        }
        return (left + right) / 2
    }

    /// The side, of the polygon where the plane of this Y cuts the RGB cube, that has the hue.
    private static func edge(hue target: Double, y: Double) -> (Vector, Vector) {
        var ends: (left: Vector, right: Vector)?
        var leftHue = 0.0, rightHue = 0.0, uncut = true
        for n in 0..<12 {
            guard let corner = corner(n, y: y) else { continue }
            let cornerHue = hue(linear: corner)
            guard ends != nil else {
                ends = (corner, corner)
                (leftHue, rightHue) = (cornerHue, cornerHue)
                continue
            }
            guard uncut || inCyclicOrder(leftHue, cornerHue, rightHue) else { continue }
            uncut = false
            if inCyclicOrder(leftHue, target, cornerHue) {
                ends?.right = corner
                rightHue = cornerHue
            } else {
                ends?.left = corner
                leftHue = cornerHue
            }
        }
        return ends ?? (Vector(repeating: y), Vector(repeating: y))
    }

    /// Where the plane of this Y meets the cube's `n`th edge (of 12), if it does.
    private static func corner(_ n: Int, y: Double) -> Vector? {
        let axis = n / 4, (second, third) = ((axis + 1) % 3, (axis + 2) % 3)
        let a = n % 4 <= 1 ? 0.0 : 100.0, b = n % 2 == 0 ? 0.0 : 100.0
        var corner = Vector()
        // The library's order of edges: the first coordinate is G, B, R and the second B, R, G.
        (corner[second], corner[third]) = (a, b)
        corner[axis] = (y - dot(corner, yFromLinear)) / yFromLinear[axis]
        return 0...100 ~= corner[axis] ? corner : nil
    }

    private static func hue(linear: Vector) -> Double { hue(adapted: adapted(multiply(linear, scaledConeFromLinear))) }

    private static func inCyclicOrder(_ a: Double, _ b: Double, _ c: Double) -> Bool {
        func positive(_ angle: Double) -> Double { (angle + 8 * .pi).truncatingRemainder(dividingBy: 2 * .pi) }
        return positive(b - a) < positive(c - a)
    }
}

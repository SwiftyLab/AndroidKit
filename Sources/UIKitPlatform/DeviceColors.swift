import Foundation

/// Which Android color resources give each Material role its value, for `SystemService.deviceColors()`.
///
/// - API 34 has a resource for each role (`system_primary_light`, `system_primary_dark`, …).
/// - API 31 to 33 have only tonal palettes (`system_accent1_600`, …), so the roles take the tones that androidx's
///   `dynamicLightColorScheme31` and `dynamicDarkColorScheme31` (material3's DynamicTonalPalette.android.kt) give
///   them. Surfaces come from `system_neutral2`. There's no error palette, so the error roles are left out.
public enum DeviceColorRoles {
    /// The colors for the API level, with each resource's 0xAARRGGBB value from `color` (nil when the device lacks
    /// it, which leaves its roles out). Nil below API 31, or when the device has no primary color.
    public static func colors(apiLevel: Int, color: (_ resource: String) -> UInt32?) -> DeviceColors? {
        guard apiLevel >= 31 else { return nil }
        var colors = apiLevel >= 34 ? fromRoles(color) : fromPalettes(color)
        guard let light = colors.light["primary"], let dark = colors.dark["primary"] else { return nil }
        colors.light["surfaceTint"] = light
        colors.dark["surfaceTint"] = dark
        for role in ["scrim", "shadow"] {
            colors.light[role] = 0xFF00_0000
            colors.dark[role] = 0xFF00_0000
        }
        return colors
    }

    // MARK: Role resources (API 34)

    /// The roles with a resource of their own.
    private static let resourceRoles = [
        "primary", "onPrimary", "primaryContainer", "onPrimaryContainer",
        "secondary", "onSecondary", "secondaryContainer", "onSecondaryContainer",
        "tertiary", "onTertiary", "tertiaryContainer", "onTertiaryContainer",
        "error", "onError", "errorContainer", "onErrorContainer",
        "background", "onBackground", "surface", "onSurface", "surfaceVariant", "onSurfaceVariant",
        "surfaceDim", "surfaceBright", "surfaceContainerLowest", "surfaceContainerLow", "surfaceContainer",
        "surfaceContainerHigh", "surfaceContainerHighest", "outline", "outlineVariant",
    ]

    private static func fromRoles(_ color: (String) -> UInt32?) -> DeviceColors {
        var colors = DeviceColors()
        for role in resourceRoles {
            let name = "system_" + snakeCase(role)
            colors.light[role] = color(name + "_light")
            colors.dark[role] = color(name + "_dark")
        }
        // The inverse roles are the other appearance's colors.
        for (inverse, role) in [("inverseSurface", "surface"), ("inverseOnSurface", "onSurface"), ("inversePrimary", "primary")] {
            colors.light[inverse] = colors.dark[role]
            colors.dark[inverse] = colors.light[role]
        }
        return colors
    }

    /// `onPrimaryContainer` → `on_primary_container`.
    static func snakeCase(_ role: String) -> String {
        role.reduce(into: "") { $0 += $1.isUppercase ? "_" + $1.lowercased() : String($1) }
    }

    // MARK: Palettes (API 31 to 33)

    /// Each role's palette, and its tone (0 black to 100 white) in the light and dark appearances.
    private static let tones: [(role: String, palette: String, light: Int, dark: Int)] = {
        var tones: [(role: String, palette: String, light: Int, dark: Int)] = []
        for (role, palette) in [("primary", "accent1"), ("secondary", "accent2"), ("tertiary", "accent3")] {
            let name = role.prefix(1).uppercased() + role.dropFirst()
            tones += [(role, palette, 40, 80), ("on\(name)", palette, 100, 20), ("\(role)Container", palette, 90, 30),
                      ("on\(name)Container", palette, 10, 90)]
        }
        tones.append(("inversePrimary", "accent1", 80, 40))
        let neutral: [(String, Int, Int)] = [
            ("background", 98, 6), ("onBackground", 10, 90), ("surface", 98, 6), ("onSurface", 10, 90),
            ("surfaceVariant", 90, 30), ("onSurfaceVariant", 30, 80), ("surfaceDim", 87, 6), ("surfaceBright", 98, 24),
            ("surfaceContainerLowest", 100, 4), ("surfaceContainerLow", 96, 10), ("surfaceContainer", 94, 12),
            ("surfaceContainerHigh", 92, 17), ("surfaceContainerHighest", 90, 22),
            ("outline", 50, 60), ("outlineVariant", 80, 30), ("inverseSurface", 20, 90), ("inverseOnSurface", 95, 20),
        ]
        return tones + neutral.map { ($0.0, "neutral2", $0.1, $0.2) }
    }()

    private static func fromPalettes(_ color: (String) -> UInt32?) -> DeviceColors {
        var colors = DeviceColors()
        // Several roles share a tone.
        var read: [String: UInt32?] = [:]
        func shade(_ palette: String, _ shade: Int) -> UInt32? {
            let name = "system_\(palette)_\(shade)"
            if let known = read[name] { return known }
            let value = color(name)
            read[name] = .some(value)
            return value
        }
        func value(_ palette: String, _ tone: Int) -> UInt32? {
            // Shade N is tone 100 - N / 10.
            if tone % 10 == 0 || tone == 95 || tone == 99 { return shade(palette, (100 - tone) * 10) }
            return shade(palette, 600).map { withTone($0, Double(tone)) }
        }
        for entry in tones {
            colors.light[entry.role] = value(entry.palette, entry.light)
            colors.dark[entry.role] = value(entry.palette, entry.dark)
        }
        return colors
    }

    // MARK: Tones

    /// The color at another tone (CIE L*), with its a* and b* kept: how a palette's missing tones come from its
    /// shade 600. androidx keeps CAM16's hue and chroma instead, which is nearly the same for colors this gray.
    static func withTone(_ argb: UInt32, _ tone: Double) -> UInt32 {
        func linear(_ shift: UInt32) -> Double {
            let c = Double(argb >> shift & 0xFF) / 255
            return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        func f(_ t: Double) -> Double { t > 216.0 / 24389 ? cbrt(t) : (24389.0 / 27 * t + 16) / 116 }
        func inverse(_ t: Double) -> Double { t * t * t > 216.0 / 24389 ? t * t * t : (116 * t - 16) * 27 / 24389 }
        func encoded(_ c: Double) -> UInt32 {
            let c = min(max(c, 0), 1)
            return UInt32(((c <= 0.0031308 ? c * 12.92 : 1.055 * pow(c, 1 / 2.4) - 0.055) * 255).rounded())
        }
        // sRGB's matrices and white point (D65).
        let r = linear(16), g = linear(8), b = linear(0), white = (x: 0.95047, z: 1.08883)
        let fx = f((0.4124564 * r + 0.3575761 * g + 0.1804375 * b) / white.x)
        let fy = f(0.2126729 * r + 0.7151522 * g + 0.0721750 * b)
        let fz = f((0.0193339 * r + 0.1191920 * g + 0.9503041 * b) / white.z)
        let newY = (tone + 16) / 116
        let x = inverse(newY + fx - fy) * white.x, y = inverse(newY), z = inverse(newY + fz - fy) * white.z
        let red = encoded(3.2404542 * x - 1.5371385 * y - 0.4985314 * z)
        let green = encoded(-0.9692660 * x + 1.8760108 * y + 0.0415560 * z)
        let blue = encoded(0.0556434 * x - 0.2040259 * y + 1.0572252 * z)
        return argb & 0xFF00_0000 | red << 16 | green << 8 | blue
    }
}

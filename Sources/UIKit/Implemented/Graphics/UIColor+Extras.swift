import Foundation
import CoreGraphics
import CoreImage
import UIKitFoundationShims
import UIKitPlatform

// Asset catalog colors, pattern colors, color names for VoiceOver, and the links between UIKit's colors and
// images and Core Image's.

/// Color sets in the app's asset catalogs (`<Catalog>.xcassets/<name>.colorset/Contents.json`).
enum _ColorAssets {
    struct ColorSet {
        var any: UIColor
        var dark: UIColor?
        var highContrast: UIColor?
        var highContrastDark: UIColor?

        func resolved(_ traits: UITraitCollection) -> UIColor {
            let isDark = traits.userInterfaceStyle == .dark, high = traits.accessibilityContrast == .high
            if high, isDark, let c = highContrastDark { return c }
            if high, !isDark, let c = highContrast { return c }
            if isDark, let c = dark { return c }
            return any
        }
    }

    /// Parsed color sets by name; `UIColor(named:)` may run on any thread, so `lock` guards it.
    nonisolated(unsafe) static var cache: [String: ColorSet] = [:]
    static let lock = NSLock()

    static func load(named name: String) -> ColorSet? {
        lock.lock(); defer { lock.unlock() }
        if let hit = cache[name] { return hit }
        guard let platform = Platforms.current else { return nil }
        let catalogs = (platform.asset(named: "xcassets.txt").map { String(decoding: $0, as: UTF8.self) }?
            .split(whereSeparator: \.isNewline).map(String.init) ?? []) + ["Assets.xcassets"]
        for catalog in catalogs {
            guard let json = platform.asset(named: "\(catalog)/\(name).colorset/Contents.json"),
                  let set = parse(json) else { continue }
            cache[name] = set
            return set
        }
        return nil
    }

    static func parse(_ json: [UInt8]) -> ColorSet? {
        guard let object = try? JSONSerialization.jsonObject(with: Data(json)) as? [String: Any],
              let colors = object["colors"] as? [[String: Any]] else { return nil }
        var set: ColorSet?
        var dark: UIColor?, high: UIColor?, highDark: UIColor?
        for entry in colors {
            guard let spec = entry["color"] as? [String: Any], let color = color(spec) else { continue }
            let appearances = entry["appearances"] as? [[String: Any]] ?? []
            func has(_ appearance: String, _ value: String) -> Bool {
                appearances.contains { ($0["appearance"] as? String) == appearance && ($0["value"] as? String) == value }
            }
            let isDark = has("luminosity", "dark"), isHigh = has("contrast", "high")
            if isDark && isHigh {
                highDark = color
            } else if isDark {
                dark = color
            } else if isHigh {
                high = color
            } else if set == nil {
                set = ColorSet(any: color)
            }
        }
        guard var result = set ?? dark.map({ ColorSet(any: $0) }) else { return nil }
        result.dark = dark
        result.highContrast = high
        result.highContrastDark = highDark
        return result
    }

    /// `{"color-space": "srgb", "components": {"red": "0.5", "green": "0x80", "blue": "128", "alpha": "1"}}`, or
    /// `"white"` for gray, or a `"platform"` system color name.
    static func color(_ spec: [String: Any]) -> UIColor? {
        if spec["platform"] != nil, let name = spec["reference"] as? String { return systemColor(name) }
        guard let components = spec["components"] as? [String: Any] else { return nil }
        func value(_ key: String) -> CGFloat? {
            guard let raw = components[key] else { return nil }
            if let n = raw as? NSNumber { return CGFloat(n.doubleValue) }
            guard let text = (raw as? String)?.trimmingCharacters(in: .whitespaces) else { return nil }
            if text.lowercased().hasPrefix("0x"), let i = Int(text.dropFirst(2), radix: 16) { return CGFloat(i) / 255 }
            guard let d = Double(text) else { return nil }
            // Integers above 1 are 0-255 values; "1" is 1.0.
            return !text.contains(".") && d > 1 ? CGFloat(d) / 255 : CGFloat(d)
        }
        let alpha = value("alpha") ?? 1
        if let white = value("white") { return UIColor(white: white, alpha: alpha) }
        guard let r = value("red"), let g = value("green"), let b = value("blue") else { return nil }
        if (spec["color-space"] as? String)?.lowercased() == "display-p3" {
            return UIColor(displayP3Red: r, green: g, blue: b, alpha: alpha)
        }
        return UIColor(red: r, green: g, blue: b, alpha: alpha)
    }

    static func systemColor(_ name: String) -> UIColor? {
        switch name {
        case "systemBlueColor": return .systemBlue
        case "systemRedColor": return .systemRed
        case "systemGreenColor": return .systemGreen
        case "systemOrangeColor": return .systemOrange
        case "systemYellowColor": return .systemYellow
        case "systemPinkColor": return .systemPink
        case "systemPurpleColor": return .systemPurple
        case "systemTealColor": return .systemTeal
        case "systemIndigoColor": return .systemIndigo
        case "systemGrayColor": return .systemGray
        case "labelColor": return .label
        case "secondaryLabelColor": return .secondaryLabel
        case "systemBackgroundColor": return .systemBackground
        case "secondarySystemBackgroundColor": return .secondarySystemBackground
        case "separatorColor": return .separator
        default: return nil
        }
    }
}

/// A pattern image's average color, for `UIColor(patternImage:)`.
enum _PatternAverage {
    static func average(of image: UIImage) -> (r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat) {
        guard let cg = image.cgImage else { return (0, 0, 0, 0) }
        let bitmap = cg.bitmap
        let count = bitmap.width * bitmap.height
        guard count > 0 else { return (0, 0, 0, 0) }
        // Premultiplied RGBA: sum, then unpremultiply the mean. Large images are sampled.
        let step = max(1, count / 65_536)
        var r = 0.0, g = 0.0, b = 0.0, a = 0.0, n = 0.0
        var i = 0
        while i < count {
            let p = i * 4
            r += Double(bitmap.pixels[p]); g += Double(bitmap.pixels[p + 1]); b += Double(bitmap.pixels[p + 2]); a += Double(bitmap.pixels[p + 3])
            n += 1
            i += step
        }
        guard a > 0 else { return (0, 0, 0, 0) }
        return (CGFloat(r / a), CGFloat(g / a), CGFloat(b / a), CGFloat(a / n / 255))
    }
}

/// Names a color as iOS's `accessibilityName` does: lightness, saturation and hue ("dark vibrant blue").
enum _ColorNames {
    static func name(for color: UIColor) -> String {
        var h: CGFloat = 0, s: CGFloat = 0, v: CGFloat = 0, a: CGFloat = 0
        color.getHue(&h, saturation: &s, brightness: &v, alpha: &a)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        let lightness = (max(r, g, b) + min(r, g, b)) / 2
        if s < 0.1 || v < 0.08 {
            if v < 0.08 || lightness < 0.12 { return "black" }
            if lightness > 0.92 { return "white" }
            if lightness < 0.35 { return "dark gray" }
            if lightness > 0.7 { return "light gray" }
            return "gray"
        }
        let hues: [(CGFloat, String)] = [
            (15, "red"), (45, "orange"), (70, "yellow"), (160, "green"), (195, "cyan"), (255, "blue"),
            (290, "purple"), (335, "pink"), (360, "red"),
        ]
        let degrees = h * 360
        var hue = hues.first { degrees < $0.0 }?.1 ?? "red"
        if hue == "orange", v < 0.65 { hue = "brown" }
        var words: [String] = []
        if lightness < 0.3 { words.append("dark") } else if lightness > 0.75 { words.append("light") }
        if s > 0.75, v > 0.6 { words.append("vibrant") } else if s < 0.35 { words.append("grayish") }
        words.append(hue)
        return words.joined(separator: " ")
    }
}

extension CIColor {
    /// The color's components now (a dynamic color resolved for the current traits), in sRGB.
    public convenience init(color: UIColor) {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        _ = color.resolvedColor(with: UITraitCollection.current).getRed(&r, green: &g, blue: &b, alpha: &a)
        self.init(red: r, green: g, blue: b, alpha: a)
    }
}

extension CIImage {
    /// The image's bitmap, as it's stored (its orientation isn't applied, as on iOS); nil for an image without one.
    public convenience init?(image: UIImage) {
        guard let cg = image.cgImage else { return nil }
        self.init(cgImage: cg)
    }

    public convenience init?(image: UIImage, options: [CIImageOption: Any]? = nil) {
        guard let cg = image.cgImage else { return nil }
        self.init(cgImage: cg, options: options)
    }
}

/// The context `UIImage(ciImage:)` renders with.
enum _CoreImageRendering {
    static let context = CIContext()

    static func render(_ image: CIImage) -> CGImage? {
        if let cg = image.cgImage, image.extent == CGRect(x: 0, y: 0, width: cg.width, height: cg.height) { return cg }
        return context.createCGImage(image, from: image.extent)
    }
}

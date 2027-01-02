import Foundation

/// The kind of colour space, with the same raw values as on iOS.
public enum CGColorSpaceModel: Int32, Sendable { case unknown = -1, monochrome = 0, rgb = 1, cmyk = 2, lab = 3, deviceN = 4, indexed = 5, pattern = 6, XYZ = 7 }

public final class CGColorSpace: @unchecked Sendable, Hashable {
    /// The older spelling of ``CGColorSpaceModel``, kept so existing code still builds.
    public typealias Model = CGColorSpaceModel

    public let name: CFString?
    public let model: CGColorSpaceModel

    public init?(name: CFString) {
        self.name = name
        model = (name as String).lowercased().contains("gray") ? .monochrome : .rgb
    }
    init(model: Model, name: String) { self.name = name as CFString; self.model = model }

    public var numberOfComponents: Int { model == .monochrome ? 1 : 3 }

    public static let sRGB: CFString = "kCGColorSpaceSRGB" as CFString
    public static let displayP3: CFString = "kCGColorSpaceDisplayP3" as CFString
    public static let extendedSRGB: CFString = "kCGColorSpaceExtendedSRGB" as CFString
    public static let linearSRGB: CFString = "kCGColorSpaceLinearSRGB" as CFString
    public static let genericGrayGamma2_2: CFString = "kCGColorSpaceGenericGrayGamma2_2" as CFString
    public static let extendedGray: CFString = "kCGColorSpaceExtendedGray" as CFString

    public static func == (a: CGColorSpace, b: CGColorSpace) -> Bool { a.model == b.model && (a.name as String?) == (b.name as String?) }
    public func hash(into h: inout Hasher) { h.combine(model); h.combine(name as String?) }

    static let deviceRGB = CGColorSpace(model: .rgb, name: "kCGColorSpaceDeviceRGB")
    static let deviceGray = CGColorSpace(model: .monochrome, name: "kCGColorSpaceDeviceGray")
}

public func CGColorSpaceCreateDeviceRGB() -> CGColorSpace { .deviceRGB }
public func CGColorSpaceCreateDeviceGray() -> CGColorSpace { .deviceGray }

/// A color: components in its color space (straight, not premultiplied), then alpha.
public final class CGColor: @unchecked Sendable, Hashable, CustomStringConvertible {
    public let colorSpace: CGColorSpace?
    public let components: [CGFloat]?

    public init(red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) {
        colorSpace = .deviceRGB
        components = [red, green, blue, alpha]
    }
    public init(gray: CGFloat, alpha: CGFloat) {
        colorSpace = .deviceGray
        components = [gray, alpha]
    }
    public convenience init(srgbRed red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) {
        self.init(red: red, green: green, blue: blue, alpha: alpha)
    }
    public init?(colorSpace space: CGColorSpace, components: UnsafePointer<CGFloat>) {
        colorSpace = space
        self.components = Array(UnsafeBufferPointer(start: components, count: space.numberOfComponents + 1))
    }

    public static let black = CGColor(gray: 0, alpha: 1)
    public static let white = CGColor(gray: 1, alpha: 1)
    public static let clear = CGColor(gray: 0, alpha: 0)

    public var numberOfComponents: Int { components?.count ?? 0 }
    public var alpha: CGFloat { components?.last ?? 1 }

    public func copy(alpha: CGFloat) -> CGColor? {
        let rgba = self.rgba
        return CGColor(red: rgba.r, green: rgba.g, blue: rgba.b, alpha: alpha)
    }
    public func converted(to space: CGColorSpace, intent: CGColorRenderingIntent, options: CFDictionary?) -> CGColor? {
        let c = rgba
        return space.model == .monochrome ? CGColor(gray: 0.299 * c.r + 0.587 * c.g + 0.114 * c.b, alpha: c.a) : CGColor(red: c.r, green: c.g, blue: c.b, alpha: c.a)
    }

    /// Straight RGBA, whatever the color space.
    public var rgba: (r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat) {
        guard let c = components else { return (0, 0, 0, 1) }
        switch c.count {
        case 2: return (c[0], c[0], c[0], c[1])
        case 4...: return (c[0], c[1], c[2], c[3])
        case 3: return (c[0], c[1], c[2], 1)
        case 1: return (c[0], c[0], c[0], 1)
        default: return (0, 0, 0, 1)
        }
    }

    public static func == (a: CGColor, b: CGColor) -> Bool { a.components == b.components && a.colorSpace == b.colorSpace }
    public func hash(into h: inout Hasher) { h.combine(components) }
    public var description: String { "CGColor(\(components ?? []))" }
}

public enum CGColorRenderingIntent: Int32, Sendable {
    case defaultIntent = 0, absoluteColorimetric, relativeColorimetric, perceptual, saturation
}

public final class CGGradient: @unchecked Sendable {
    public let colors: [CGColor]
    public let locations: [CGFloat]

    public init?(colorsSpace space: CGColorSpace?, colors: CFArray, locations: UnsafePointer<CGFloat>?) {
        let list = (colors as? [CGColor]) ?? []
        guard !list.isEmpty else { return nil }
        self.colors = list
        if let locations {
            self.locations = Array(UnsafeBufferPointer(start: locations, count: list.count))
        } else {
            self.locations = list.count == 1 ? [0] : (0..<list.count).map { CGFloat($0) / CGFloat(list.count - 1) }
        }
    }

    public init(colors: [CGColor], locations: [CGFloat]? = nil) {
        self.colors = colors
        self.locations = locations ?? (colors.count == 1 ? [0] : (0..<colors.count).map { CGFloat($0) / CGFloat(colors.count - 1) })
    }

    /// Straight RGBA at `t` in `0...1`.
    func color(at t: CGFloat) -> (r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat) {
        guard let first = locations.first, t > first else { return colors[0].rgba }
        for i in 1..<locations.count where t <= locations[i] {
            let span = locations[i] - locations[i - 1]
            let f = span > 0 ? (t - locations[i - 1]) / span : 0
            let a = colors[i - 1].rgba, b = colors[i].rgba
            return (a.r + (b.r - a.r) * f, a.g + (b.g - a.g) * f, a.b + (b.b - a.b) * f, a.a + (b.a - a.a) * f)
        }
        return colors[colors.count - 1].rgba
    }
}

public struct CGGradientDrawingOptions: OptionSet, Sendable {
    public let rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }
    public static let drawsBeforeStartLocation = CGGradientDrawingOptions(rawValue: 1)
    public static let drawsAfterEndLocation = CGGradientDrawingOptions(rawValue: 2)
}

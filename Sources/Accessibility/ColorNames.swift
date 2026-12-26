import Foundation
import CoreGraphics

/// A short English name for a color, such as "dark blue" or "light gray", for an accessibility label: the nearest hue
/// with a lightness word, or a gray's name.
public func AXNameFromColor(_ color: CGColor) -> String {
    let c = color.components ?? []
    let (r, g, b): (Double, Double, Double)
    if c.count >= 3 {
        (r, g, b) = (Double(c[0]), Double(c[1]), Double(c[2]))
    } else if let white = c.first {
        (r, g, b) = (Double(white), Double(white), Double(white))
    } else {
        return "black"
    }
    let maxC = max(r, g, b), minC = min(r, g, b)
    let lightness = (maxC + minC) / 2
    let delta = maxC - minC
    let saturation = delta == 0 ? 0 : delta / (1 - abs(2 * lightness - 1))
    if saturation < 0.15 || delta < 0.06 {
        switch lightness {
        case ..<0.12: return "black"
        case ..<0.35: return "dark gray"
        case ..<0.65: return "gray"
        case ..<0.9: return "light gray"
        default: return "white"
        }
    }
    var hue: Double
    if maxC == r {
        hue = ((g - b) / delta).truncatingRemainder(dividingBy: 6)
    } else if maxC == g {
        hue = (b - r) / delta + 2
    } else {
        hue = (r - g) / delta + 4
    }
    hue *= 60
    if hue < 0 { hue += 360 }
    let name: String
    switch hue {
    case ..<15, 345...: name = lightness < 0.35 && saturation < 0.7 ? "brown" : "red"
    case ..<40: name = lightness < 0.4 ? "brown" : "orange"
    case ..<65: name = "yellow"
    case ..<160: name = "green"
    case ..<200: name = "cyan"
    case ..<255: name = "blue"
    case ..<290: name = "purple"
    default: name = "pink"
    }
    switch lightness {
    case ..<0.3: return name == "brown" ? name : "dark \(name)"
    case 0.75...: return "light \(name)"
    default: return name
    }
}

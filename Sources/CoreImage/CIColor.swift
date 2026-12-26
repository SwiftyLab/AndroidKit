import Foundation
import CoreGraphics

/// A color for Core Image: red, green, blue and alpha in 0...1 (not premultiplied), in sRGB.
open class CIColor: NSObject, @unchecked Sendable {
    public let red: CGFloat
    public let green: CGFloat
    public let blue: CGFloat
    public let alpha: CGFloat
    /// The four components, kept for `components`, which hands out a pointer as on iOS.
    private let storage: UnsafeMutablePointer<CGFloat>

    public init(red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
        storage = .allocate(capacity: 4)
        storage.initialize(from: [red, green, blue, alpha], count: 4)
        super.init()
    }

    deinit { storage.deallocate() }

    public convenience init(red: CGFloat, green: CGFloat, blue: CGFloat) {
        self.init(red: red, green: green, blue: blue, alpha: 1)
    }

    public convenience init?(red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat, colorSpace: CGColorSpace) {
        self.init(red: red, green: green, blue: blue, alpha: alpha)
    }

    public convenience init?(red: CGFloat, green: CGFloat, blue: CGFloat, colorSpace: CGColorSpace) {
        self.init(red: red, green: green, blue: blue, alpha: 1)
    }

    /// A gray color's components are repeated, so it becomes the same gray in RGB.
    public convenience init(cgColor c: CGColor) {
        let v = c.components ?? [0, 0, 0, 1]
        switch v.count {
        case 2: self.init(red: v[0], green: v[0], blue: v[0], alpha: v[1])
        case 4...: self.init(red: v[0], green: v[1], blue: v[2], alpha: v[3])
        case 3: self.init(red: v[0], green: v[1], blue: v[2], alpha: 1)
        default: self.init(red: 0, green: 0, blue: 0, alpha: 1)
        }
    }

    /// Space-separated components, as `stringRepresentation` writes them: "r g b" or "r g b a", optionally
    /// in brackets.
    public convenience init(string representation: String) {
        let cleaned = representation.trimmingCharacters(in: CharacterSet(charactersIn: "[] \t\n"))
        let v = cleaned.split(whereSeparator: { $0 == " " || $0 == "," }).compactMap { Double($0) }.map { CGFloat($0) }
        self.init(red: v.count > 0 ? v[0] : 0, green: v.count > 1 ? v[1] : 0, blue: v.count > 2 ? v[2] : 0, alpha: v.count > 3 ? v[3] : 1)
    }

    public var numberOfComponents: Int { 4 }
    /// Red, green, blue and alpha (`numberOfComponents` of them), valid as long as the color is.
    public var components: UnsafePointer<CGFloat> { UnsafePointer(storage) }
    public var colorSpace: CGColorSpace { CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB() }
    public var stringRepresentation: String {
        func f(_ v: CGFloat) -> String {
            let d = Double(v)
            return d == d.rounded() ? String(Int(d)) : String(d)
        }
        return [red, green, blue, alpha].map(f).joined(separator: " ")
    }

    open override var description: String { "CIColor(\(stringRepresentation))" }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? CIColor else { return false }
        return red == other.red && green == other.green && blue == other.blue && alpha == other.alpha
    }

    open override var hash: Int {
        var h = Hasher()
        for c in [red, green, blue, alpha] { h.combine(c) }
        return h.finalize()
    }

    public static let black = CIColor(red: 0, green: 0, blue: 0)
    public static let white = CIColor(red: 1, green: 1, blue: 1)
    public static let gray = CIColor(red: 0.5, green: 0.5, blue: 0.5)
    public static let red = CIColor(red: 1, green: 0, blue: 0)
    public static let green = CIColor(red: 0, green: 1, blue: 0)
    public static let blue = CIColor(red: 0, green: 0, blue: 1)
    public static let cyan = CIColor(red: 0, green: 1, blue: 1)
    public static let magenta = CIColor(red: 1, green: 0, blue: 1)
    public static let yellow = CIColor(red: 1, green: 1, blue: 0)
    public static let clear = CIColor(red: 0, green: 0, blue: 0, alpha: 0)

    /// Premultiplied, for drawing.
    var premultiplied: SIMD4<Float> {
        let a = Float(max(0, min(1, alpha)))
        return SIMD4(Float(red) * a, Float(green) * a, Float(blue) * a, a)
    }
}

/// A vector of numbers, which filters take for points, rectangles and the like.
open class CIVector: NSObject, @unchecked Sendable {
    private let values: [CGFloat]

    public init(values: UnsafePointer<CGFloat>, count: Int) {
        self.values = Array(UnsafeBufferPointer(start: values, count: count))
        super.init()
    }

    public init(_values: [CGFloat]) {
        values = _values
        super.init()
    }

    public convenience init(x: CGFloat) { self.init(_values: [x]) }
    public convenience init(x: CGFloat, y: CGFloat) { self.init(_values: [x, y]) }
    public convenience init(x: CGFloat, y: CGFloat, z: CGFloat) { self.init(_values: [x, y, z]) }
    public convenience init(x: CGFloat, y: CGFloat, z: CGFloat, w: CGFloat) { self.init(_values: [x, y, z, w]) }
    public convenience init(cgPoint p: CGPoint) { self.init(_values: [p.x, p.y]) }
    /// x, y, width and height.
    public convenience init(cgRect r: CGRect) { self.init(_values: [r.origin.x, r.origin.y, r.size.width, r.size.height]) }
    public convenience init(cgAffineTransform t: CGAffineTransform) { self.init(_values: [t.a, t.b, t.c, t.d, t.tx, t.ty]) }

    public var count: Int { values.count }
    public func value(at index: Int) -> CGFloat { index < values.count ? values[index] : 0 }
    public var x: CGFloat { value(at: 0) }
    public var y: CGFloat { value(at: 1) }
    public var z: CGFloat { value(at: 2) }
    public var w: CGFloat { value(at: 3) }
    public var cgPointValue: CGPoint { CGPoint(x: x, y: y) }
    public var cgRectValue: CGRect { CGRect(x: x, y: y, width: z, height: w) }
    public var cgAffineTransformValue: CGAffineTransform {
        CGAffineTransform(a: value(at: 0), b: value(at: 1), c: value(at: 2), d: value(at: 3), tx: value(at: 4), ty: value(at: 5))
    }
    public var stringRepresentation: String { "[" + values.map { "\(Double($0))" }.joined(separator: " ") + "]" }

    open override func isEqual(_ object: Any?) -> Bool { (object as? CIVector)?.values == values }
    open override var hash: Int { values.hashValue }
}

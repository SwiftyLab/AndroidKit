import Foundation
import CoreGraphics
import QuartzCore
import UIKitFoundationShims
import FoundationNetworking
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport

// UIKit's geometry value types and what Foundation adds for them on iOS: string forms
// (`NSCoder.string(for:)`, as `NSStringFromCGRect` writes them), keyed coding, `NSValue` boxes, Codable
// conformances (an unkeyed list of the fields, as on iOS) and `NSIndexPath`'s row and section.

// MARK: String forms

/// iOS writes each number with `%.17g` (so 0.1 reads "0.10000000000000001") and reads back the numbers in
/// order, ignoring braces and commas; missing numbers are 0.
enum _GeometryStrings {
    static func number(_ value: CGFloat) -> String { String(format: "%.17g", Double(value)) }

    static func pair(_ a: CGFloat, _ b: CGFloat) -> String { "{\(number(a)), \(number(b))}" }

    static func quad(_ a: CGFloat, _ b: CGFloat, _ c: CGFloat, _ d: CGFloat) -> String {
        "{\(number(a)), \(number(b)), \(number(c)), \(number(d))}"
    }

    /// The first `count` numbers in the string, padded with zeros.
    static func numbers(_ string: String, count: Int) -> [CGFloat] {
        var result: [CGFloat] = []
        var token = ""
        func flush() {
            if !token.isEmpty, let value = Double(token) { result.append(CGFloat(value)) }
            token = ""
        }
        for ch in string {
            if ch.isNumber || ch == "." || ch == "-" || ch == "+" || ch == "e" || ch == "E" {
                // A sign starts a new number unless it follows an exponent.
                if (ch == "-" || ch == "+"), !token.isEmpty, token.last != "e", token.last != "E" { flush() }
                token.append(ch)
            } else {
                flush()
            }
            if result.count == count { break }
        }
        flush()
        while result.count < count { result.append(0) }
        return Array(result.prefix(count))
    }
}

extension NSCoder {
    @discardableResult public class func string(for point: CGPoint) -> String { _GeometryStrings.pair(point.x, point.y) }
    @discardableResult public class func string(for vector: CGVector) -> String { _GeometryStrings.pair(vector.dx, vector.dy) }
    @discardableResult public class func string(for size: CGSize) -> String { _GeometryStrings.pair(size.width, size.height) }
    @discardableResult public class func string(for rect: CGRect) -> String {
        "{\(string(for: rect.origin)), \(string(for: rect.size))}"
    }
    @discardableResult public class func string(for transform: CGAffineTransform) -> String {
        let n = [transform.a, transform.b, transform.c, transform.d, transform.tx, transform.ty].map(_GeometryStrings.number)
        return "[" + n.joined(separator: ", ") + "]"
    }
    @discardableResult public class func string(for insets: UIEdgeInsets) -> String {
        _GeometryStrings.quad(insets.top, insets.left, insets.bottom, insets.right)
    }
    @discardableResult public class func string(for insets: NSDirectionalEdgeInsets) -> String {
        _GeometryStrings.quad(insets.top, insets.leading, insets.bottom, insets.trailing)
    }
    @discardableResult public class func string(for offset: UIOffset) -> String { _GeometryStrings.pair(offset.horizontal, offset.vertical) }

    @discardableResult public class func cgPoint(for string: String) -> CGPoint {
        let n = _GeometryStrings.numbers(string, count: 2)
        return CGPoint(x: n[0], y: n[1])
    }
    @discardableResult public class func cgVector(for string: String) -> CGVector {
        let n = _GeometryStrings.numbers(string, count: 2)
        return CGVector(dx: n[0], dy: n[1])
    }
    @discardableResult public class func cgSize(for string: String) -> CGSize {
        let n = _GeometryStrings.numbers(string, count: 2)
        return CGSize(width: n[0], height: n[1])
    }
    @discardableResult public class func cgRect(for string: String) -> CGRect {
        let n = _GeometryStrings.numbers(string, count: 4)
        return CGRect(x: n[0], y: n[1], width: n[2], height: n[3])
    }
    @discardableResult public class func cgAffineTransform(for string: String) -> CGAffineTransform {
        let n = _GeometryStrings.numbers(string, count: 6)
        return CGAffineTransform(a: n[0], b: n[1], c: n[2], d: n[3], tx: n[4], ty: n[5])
    }
    @discardableResult public class func uiEdgeInsets(for string: String) -> UIEdgeInsets {
        let n = _GeometryStrings.numbers(string, count: 4)
        return UIEdgeInsets(top: n[0], left: n[1], bottom: n[2], right: n[3])
    }
    @discardableResult public class func nsDirectionalEdgeInsets(for string: String) -> NSDirectionalEdgeInsets {
        let n = _GeometryStrings.numbers(string, count: 4)
        return NSDirectionalEdgeInsets(top: n[0], leading: n[1], bottom: n[2], trailing: n[3])
    }
    @discardableResult public class func uiOffset(for string: String) -> UIOffset {
        let n = _GeometryStrings.numbers(string, count: 2)
        return UIOffset(horizontal: n[0], vertical: n[1])
    }

    // MARK: Keyed coding
    // As on iOS, each value is archived as its string form. Foundation's own `encode(_:forKey:)` for points,
    // sizes and rects does the same, so `decodeCGPoint(forKey:)` reads either.

    public func encode(_ vector: CGVector, forKey key: String) { encode(NSString(string: NSCoder.string(for: vector)), forKey: key) }
    public func encode(_ transform: CGAffineTransform, forKey key: String) { encode(NSString(string: NSCoder.string(for: transform)), forKey: key) }
    public func encode(_ insets: UIEdgeInsets, forKey key: String) { encode(NSString(string: NSCoder.string(for: insets)), forKey: key) }
    public func encode(_ insets: NSDirectionalEdgeInsets, forKey key: String) { encode(NSString(string: NSCoder.string(for: insets)), forKey: key) }
    public func encode(_ offset: UIOffset, forKey key: String) { encode(NSString(string: NSCoder.string(for: offset)), forKey: key) }

    private func _decodedString(forKey key: String) -> String? {
        let object = decodeObject(forKey: key)
        if let s = object as? String { return s }
        return (object as? NSString).map { String(describing: $0) }
    }

    @discardableResult public func decodeCGPoint(forKey key: String) -> CGPoint { _decodedString(forKey: key).map(NSCoder.cgPoint(for:)) ?? .zero }
    @discardableResult public func decodeCGVector(forKey key: String) -> CGVector { _decodedString(forKey: key).map(NSCoder.cgVector(for:)) ?? CGVector() }
    @discardableResult public func decodeCGSize(forKey key: String) -> CGSize { _decodedString(forKey: key).map(NSCoder.cgSize(for:)) ?? .zero }
    @discardableResult public func decodeCGRect(forKey key: String) -> CGRect { _decodedString(forKey: key).map(NSCoder.cgRect(for:)) ?? .zero }
    @discardableResult public func decodeCGAffineTransform(forKey key: String) -> CGAffineTransform {
        _decodedString(forKey: key).map(NSCoder.cgAffineTransform(for:)) ?? .identity
    }
    @discardableResult public func decodeUIEdgeInsets(forKey key: String) -> UIEdgeInsets { _decodedString(forKey: key).map(NSCoder.uiEdgeInsets(for:)) ?? .zero }
    @discardableResult public func decodeDirectionalEdgeInsets(forKey key: String) -> NSDirectionalEdgeInsets {
        _decodedString(forKey: key).map(NSCoder.nsDirectionalEdgeInsets(for:)) ?? .zero
    }
    @discardableResult public func decodeUIOffset(forKey key: String) -> UIOffset { _decodedString(forKey: key).map(NSCoder.uiOffset(for:)) ?? .zero }
}

// MARK: NSValue boxes
// The fields are stored as on iOS, so a box read back as another type of the same layout gives the same
// numbers (`directionalEdgeInsetsValue` of an edge-insets box reads left as leading, as iOS's `getValue` does).

extension NSValue {
    public convenience init(uiEdgeInsets insets: UIEdgeInsets) {
        self.init(edgeInsets: NSEdgeInsets(top: insets.top, left: insets.left, bottom: insets.bottom, right: insets.right))
    }
    public convenience init(directionalEdgeInsets insets: NSDirectionalEdgeInsets) {
        self.init(edgeInsets: NSEdgeInsets(top: insets.top, left: insets.leading, bottom: insets.bottom, right: insets.trailing))
    }
    public convenience init(uiOffset insets: UIOffset) { self.init(point: CGPoint(x: insets.horizontal, y: insets.vertical)) }
    public convenience init(cgVector vector: CGVector) { self.init(point: CGPoint(x: vector.dx, y: vector.dy)) }
    public convenience init(cgAffineTransform transform: CGAffineTransform) {
        // Android's NSValue boxes no custom structs: a rect holds a, b, c and d, and a side table the
        // translation.
        self.init(rect: CGRect(x: transform.a, y: transform.b, width: transform.c, height: transform.d))
        _TransformTranslations.set(self, CGPoint(x: transform.tx, y: transform.ty))
    }

    public var uiEdgeInsetsValue: UIEdgeInsets {
        let e = edgeInsetsValue
        return UIEdgeInsets(top: e.top, left: e.left, bottom: e.bottom, right: e.right)
    }
    public var directionalEdgeInsetsValue: NSDirectionalEdgeInsets {
        let e = edgeInsetsValue
        return NSDirectionalEdgeInsets(top: e.top, leading: e.left, bottom: e.bottom, trailing: e.right)
    }
    public var uiOffsetValue: UIOffset {
        let p = pointValue
        return UIOffset(horizontal: p.x, vertical: p.y)
    }
    public var cgVectorValue: CGVector {
        let p = pointValue
        return CGVector(dx: p.x, dy: p.y)
    }
    public var cgAffineTransformValue: CGAffineTransform {
        let r = rectValue, t = _TransformTranslations.get(self)
        return CGAffineTransform(a: r.origin.x, b: r.origin.y, c: r.size.width, d: r.size.height, tx: t.x, ty: t.y)
    }
}

/// The translations of NSValues boxing affine transforms, by box.
enum _TransformTranslations {
    final class Entry {
        weak var box: NSValue?
        let translation: CGPoint
        init(_ box: NSValue, _ translation: CGPoint) {
            self.box = box
            self.translation = translation
        }
    }
    nonisolated(unsafe) static var entries: [ObjectIdentifier: Entry] = [:]
    static let lock = NSLock()

    static func set(_ box: NSValue, _ translation: CGPoint) {
        lock.lock(); defer { lock.unlock() }
        if entries.count > 64 { entries = entries.filter { $0.value.box != nil } }
        entries[ObjectIdentifier(box)] = Entry(box, translation)
    }

    static func get(_ box: NSValue) -> CGPoint {
        lock.lock(); defer { lock.unlock() }
        guard let entry = entries[ObjectIdentifier(box)], entry.box === box else { return .zero }
        return entry.translation
    }
}

// MARK: NSIndexPath

extension NSIndexPath {
    public convenience init(item: Int, section: Int) { self.init(indexes: [section, item], length: 2) }
    public convenience init(row: Int, section: Int) { self.init(indexes: [section, row], length: 2) }
    public var section: Int { length > 0 ? index(atPosition: 0) : NSNotFound }
    public var row: Int { length > 1 ? index(atPosition: 1) : NSNotFound }
    public var item: Int { length > 1 ? index(atPosition: 1) : NSNotFound }
}

// MARK: Codable

extension UIEdgeInsets: Codable {
    public func encode(to encoder: any Encoder) throws {
        var c = encoder.unkeyedContainer()
        try c.encode(top); try c.encode(left); try c.encode(bottom); try c.encode(right)
    }
    public init(from decoder: any Decoder) throws {
        var c = try decoder.unkeyedContainer()
        self.init(top: try c.decode(CGFloat.self), left: try c.decode(CGFloat.self),
                  bottom: try c.decode(CGFloat.self), right: try c.decode(CGFloat.self))
    }
}

extension NSDirectionalEdgeInsets: Codable {
    public func encode(to encoder: any Encoder) throws {
        var c = encoder.unkeyedContainer()
        try c.encode(top); try c.encode(leading); try c.encode(bottom); try c.encode(trailing)
    }
    public init(from decoder: any Decoder) throws {
        var c = try decoder.unkeyedContainer()
        self.init(top: try c.decode(CGFloat.self), leading: try c.decode(CGFloat.self),
                  bottom: try c.decode(CGFloat.self), trailing: try c.decode(CGFloat.self))
    }
}

extension UIOffset: Codable {
    public func encode(to encoder: any Encoder) throws {
        var c = encoder.unkeyedContainer()
        try c.encode(horizontal); try c.encode(vertical)
    }
    public init(from decoder: any Decoder) throws {
        var c = try decoder.unkeyedContainer()
        self.init(horizontal: try c.decode(CGFloat.self), vertical: try c.decode(CGFloat.self))
    }
}

extension UIFloatRange: Codable {
    /// Both ends infinite: `UIFloatRangeInfinite`.
    public static var infinite: UIFloatRange { UIFloatRange(minimum: -.infinity, maximum: .infinity, isInfinite: true) }

    public init(minimum: CGFloat, maximum: CGFloat) {
        self.init(minimum: minimum, maximum: maximum, isInfinite: minimum == -.infinity && maximum == .infinity)
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.unkeyedContainer()
        try c.encode(minimum); try c.encode(maximum)
    }
    public init(from decoder: any Decoder) throws {
        var c = try decoder.unkeyedContainer()
        self.init(minimum: try c.decode(CGFloat.self), maximum: try c.decode(CGFloat.self))
    }
}

public func UIOffsetEqualToOffset(_ offset1: UIOffset, _ offset2: UIOffset) -> Bool { offset1 == offset2 }
public func UIFloatRangeIsEqualToRange(_ range: UIFloatRange, _ otherRange: UIFloatRange) -> Bool {
    range.minimum == otherRange.minimum && range.maximum == otherRange.maximum
}
/// The shortest keep-alive interval iOS accepted (deprecated VoIP keep-alive handlers): 600 seconds.
public var UIMinimumKeepAliveTimeout: TimeInterval { 600 }

// MARK: Raw-value arithmetic
// Swift's newtype wrappers (`UIWindow.Level`, `UIFont.Weight`, `UIFont.Width`) add and compare by raw value.

extension UIWindow.Level: Comparable {
    public static func + (lhs: Self, rhs: Self.RawValue) -> Self { Self(rawValue: lhs.rawValue + rhs) }
    public static func + (lhs: Self.RawValue, rhs: Self) -> Self { Self(rawValue: lhs + rhs.rawValue) }
    public static func += (lhs: inout Self, rhs: Self.RawValue) { lhs = lhs + rhs }
    public static func - (lhs: Self, rhs: Self) -> Self.RawValue { lhs.rawValue - rhs.rawValue }
    public static func - (lhs: Self, rhs: Self.RawValue) -> Self { Self(rawValue: lhs.rawValue - rhs) }
    public static func -= (lhs: inout Self, rhs: Self.RawValue) { lhs = lhs - rhs }
    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}

extension UIFont.Weight {
    public static func + (lhs: Self, rhs: Self.RawValue) -> Self { Self(rawValue: lhs.rawValue + rhs) }
    public static func + (lhs: Self.RawValue, rhs: Self) -> Self { Self(rawValue: lhs + rhs.rawValue) }
    public static func += (lhs: inout Self, rhs: Self.RawValue) { lhs = lhs + rhs }
    public static func - (lhs: Self, rhs: Self) -> Self.RawValue { lhs.rawValue - rhs.rawValue }
    public static func - (lhs: Self, rhs: Self.RawValue) -> Self { Self(rawValue: lhs.rawValue - rhs) }
    public static func -= (lhs: inout Self, rhs: Self.RawValue) { lhs = lhs - rhs }

    /// The symbol weight nearest this font weight, as SF Symbols pair them.
    @discardableResult public func symbolWeight() -> UIImage.SymbolWeight {
        let table: [(UIFont.Weight, UIImage.SymbolWeight)] = [
            (.ultraLight, .ultraLight), (.thin, .thin), (.light, .light), (.regular, .regular), (.medium, .medium),
            (.semibold, .semibold), (.bold, .bold), (.heavy, .heavy), (.black, .black),
        ]
        return table.min { abs($0.0.rawValue - rawValue) < abs($1.0.rawValue - rawValue) }!.1
    }
}

extension UIFont.Width {
    public static func + (lhs: Self, rhs: Self.RawValue) -> Self { Self(rawValue: lhs.rawValue + rhs) }
    public static func + (lhs: Self.RawValue, rhs: Self) -> Self { Self(rawValue: lhs + rhs.rawValue) }
    public static func += (lhs: inout Self, rhs: Self.RawValue) { lhs = lhs + rhs }
    public static func - (lhs: Self, rhs: Self) -> Self.RawValue { lhs.rawValue - rhs.rawValue }
    public static func - (lhs: Self, rhs: Self.RawValue) -> Self { Self(rawValue: lhs.rawValue - rhs) }
    public static func -= (lhs: inout Self, rhs: Self.RawValue) { lhs = lhs - rhs }
}

extension UIFont.TextStyle {
    /// The metrics that scale fonts and values of this style with the content size category.
    public var metrics: UIFontMetrics { UIFontMetrics(forTextStyle: self) }
}

extension UITouch.TouchType {
    /// The older name of `.pencil`: a stylus, Android's `TOOL_TYPE_STYLUS`.
    public static var stylus: UITouch.TouchType { .pencil }
}

extension UIEvent.ButtonMask {
    /// The mask for a mouse button by number: 1 is the primary button, 2 the secondary.
    @discardableResult public static func button(_ buttonNumber: Int) -> UIEvent.ButtonMask {
        guard buttonNumber >= 1, buttonNumber <= 64 else { return [] }
        return UIEvent.ButtonMask(rawValue: 1 << (buttonNumber - 1))
    }
}

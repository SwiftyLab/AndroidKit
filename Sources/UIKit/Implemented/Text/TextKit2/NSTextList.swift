import Foundation
import FoundationNetworking
import CoreGraphics
import QuartzCore
import UIKitFoundationShims
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport

/// A list's marker style and numbering. TextKit 1 draws its paragraphs' markers and `NSTextListElement` its
/// items' markers from it.
open class NSTextList: NSObject {
    let _markerFormat: NSTextList.MarkerFormat
    let _options: NSTextList.Options
    var _startingItemNumber: Int

    public init(markerFormat: NSTextList.MarkerFormat, options: NSTextList.Options = [], startingItemNumber: Int) {
        _markerFormat = markerFormat
        _options = options
        _startingItemNumber = startingItemNumber
        super.init()
    }

    public convenience init(markerFormat: NSTextList.MarkerFormat, options: Int) {
        self.init(markerFormat: markerFormat, options: NSTextList.Options(rawValue: UInt(max(options, 0))), startingItemNumber: 1)
    }

    public override convenience init() { self.init(markerFormat: .disc, options: 0) }

    /// Archives aren't read on Android: decoding fails.
    public required init?(coder: NSCoder) { return nil }

    /// Whether TextKit puts list markers into the text: no, as by default on iOS. It draws them in the
    /// paragraph's indent (an `NSTextListElement`'s own attributed string has its marker either way).
    open class var includesTextListMarkers: Bool { false }

    open var markerFormat: NSTextList.MarkerFormat { _markerFormat }
    open var listOptions: NSTextList.Options { _options }
    open var startingItemNumber: Int {
        get { _startingItemNumber }
        set { _startingItemNumber = newValue }
    }

    /// Whether the markers count (numbers, letters, roman numerals) rather than repeat a bullet.
    open var isOrdered: Bool {
        Self._ordinalFormats.contains { _markerFormat.rawValue.contains("{\($0)}") }
    }

    /// The marker for item `itemNumber`: the format with its `{…}` placeholder replaced, e.g. `{decimal}.`
    /// gives `"3."` and `.disc` gives `"•"`.
    open func marker(forItemNumber itemNumber: Int) -> String {
        var result = _markerFormat.rawValue
        for (name, value) in Self._bullets { result = result.replacingOccurrences(of: "{\(name)}", with: value) }
        for name in Self._ordinalFormats where result.contains("{\(name)}") {
            result = result.replacingOccurrences(of: "{\(name)}", with: Self.ordinal(itemNumber, name))
        }
        return result
    }

    static let _bullets: [(String, String)] = [
        ("box", "\u{25AB}"), ("check", "\u{2713}"), ("circle", "\u{25E6}"), ("diamond", "\u{25C6}"),
        ("disc", "\u{2022}"), ("hyphen", "\u{2043}"), ("square", "\u{25AA}"),
    ]
    static let _ordinalFormats = ["decimal", "lower-alpha", "upper-alpha", "lower-latin", "upper-latin", "lower-roman",
                                  "upper-roman", "lower-hexadecimal", "upper-hexadecimal", "octal"]

    static func ordinal(_ n: Int, _ format: String) -> String {
        switch format {
        case "decimal": return String(n)
        case "octal": return String(n, radix: 8)
        case "lower-hexadecimal": return String(n, radix: 16)
        case "upper-hexadecimal": return String(n, radix: 16).uppercased()
        case "lower-roman": return roman(n).lowercased()
        case "upper-roman": return roman(n)
        case "lower-alpha", "lower-latin": return alpha(n)
        default: return alpha(n).uppercased()
        }
    }

    /// 1 → a, 26 → z, 27 → aa, as list markers count.
    static func alpha(_ n: Int) -> String {
        guard n > 0 else { return String(n) }
        var n = n, s = ""
        while n > 0 {
            n -= 1
            s = String(UnicodeScalar(UInt8(97 + n % 26))) + s
            n /= 26
        }
        return s
    }

    static func roman(_ n: Int) -> String {
        guard n > 0, n < 4000 else { return String(n) }
        let table: [(Int, String)] = [(1000, "M"), (900, "CM"), (500, "D"), (400, "CD"), (100, "C"), (90, "XC"),
                                      (50, "L"), (40, "XL"), (10, "X"), (9, "IX"), (5, "V"), (4, "IV"), (1, "I")]
        var n = n, s = ""
        for (value, numeral) in table { while n >= value { s += numeral; n -= value } }
        return s
    }

    // MARK: @generated stubs begin NSTextList
    // MARK: @generated stubs end
}

import Foundation
import CoreGraphics
import QuartzCore
import UIKitFoundationShims
import CoreImage
import FoundationNetworking
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport

/// sRGB colors with straight (non-premultiplied) alpha, plus dynamic colors that resolve against a
/// trait collection. System colors use iOS's light and dark values.
///
/// Sendable, as on iOS: a color doesn't change once made (`withProminence(_:)` and the like return copies).
open class UIColor: NSObject, @unchecked Sendable {
    /// Keeps CoreFoundation from mistaking this object for a CF type: see `_cfSwiftObjectHeader`.
    private let _cfHeader = _cfSwiftObjectHeader
    let _r: CGFloat, _g: CGFloat, _b: CGFloat, _a: CGFloat
    let _provider: ((UITraitCollection) -> UIColor)?
    /// HDR brightness as a multiple of SDR white (1 for standard colors), and the color's prominence.
    var _linearExposure: CGFloat = 1
    var _prominence: UIColor.Prominence = .primary

    public init(red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) {
        _r = red; _g = green; _b = blue; _a = min(max(alpha, 0), 1)
        _provider = nil
        super.init()
    }

    public init(white: CGFloat, alpha: CGFloat) {
        _r = white; _g = white; _b = white; _a = min(max(alpha, 0), 1)
        _provider = nil
        super.init()
    }

    public init(hue: CGFloat, saturation: CGFloat, brightness: CGFloat, alpha: CGFloat) {
        let h = (hue - hue.rounded(.down)) * 6, s = min(max(saturation, 0), 1), v = min(max(brightness, 0), 1)
        let i = Int(h) % 6, f = h - CGFloat(Int(h))
        let p = v * (1 - s), q = v * (1 - s * f), t = v * (1 - s * (1 - f))
        let rgb: (CGFloat, CGFloat, CGFloat)
        switch i {
        case 0: rgb = (v, t, p)
        case 1: rgb = (q, v, p)
        case 2: rgb = (p, v, t)
        case 3: rgb = (p, q, v)
        case 4: rgb = (t, p, v)
        default: rgb = (v, p, q)
        }
        _r = rgb.0; _g = rgb.1; _b = rgb.2; _a = min(max(alpha, 0), 1)
        _provider = nil
        super.init()
    }

    /// Display P3 converted to sRGB (linear-light matrix, values may leave 0...1 as extended sRGB).
    public init(displayP3Red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) {
        func lin(_ c: CGFloat) -> CGFloat { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        func enc(_ c: CGFloat) -> CGFloat { c <= 0.0031308 ? 12.92 * c : 1.055 * pow(max(c, 0), 1 / 2.4) - 0.055 }
        let r = lin(displayP3Red), g = lin(green), b = lin(blue)
        _r = enc(1.2249 * r - 0.2247 * g + 0.0 * b)
        _g = enc(-0.0420 * r + 1.0419 * g + 0.0 * b)
        _b = enc(-0.0197 * r - 0.0786 * g + 1.0979 * b)
        _a = min(max(alpha, 0), 1)
        _provider = nil
        super.init()
    }

    public init(cgColor: CGColor) {
        let c = cgColor.rgba
        _r = c.r; _g = c.g; _b = c.b; _a = c.a
        _provider = nil
        super.init()
    }

    public init(dynamicProvider: @escaping (UITraitCollection) -> UIColor) {
        _r = 0; _g = 0; _b = 0; _a = 0
        _provider = dynamicProvider
        super.init()
    }

    public override init() {
        _r = 0; _g = 0; _b = 0; _a = 0
        _provider = nil
        super.init()
    }

    // MARK: Resolution

    open func resolvedColor(with traitCollection: UITraitCollection) -> UIColor {
        guard let _provider else { return self }
        return _provider(traitCollection).resolvedColor(with: traitCollection)
    }

    /// The color for the current traits, as plain components.
    var _resolved: UIColor { _provider == nil ? self : resolvedColor(with: UITraitCollection.current) }

    open var cgColor: CGColor {
        let c = _resolved
        return CGColor(red: c._r, green: c._g, blue: c._b, alpha: c._a)
    }

    open func withAlphaComponent(_ alpha: CGFloat) -> UIColor {
        if _provider != nil { return UIColor(dynamicProvider: { [self] in self.resolvedColor(with: $0).withAlphaComponent(alpha) }) }
        return UIColor(red: _r, green: _g, blue: _b, alpha: alpha)
    }

    @discardableResult
    open func getRed(_ red: UnsafeMutablePointer<CGFloat>?, green: UnsafeMutablePointer<CGFloat>?, blue: UnsafeMutablePointer<CGFloat>?, alpha: UnsafeMutablePointer<CGFloat>?) -> Bool {
        let c = _resolved
        red?.pointee = c._r; green?.pointee = c._g; blue?.pointee = c._b; alpha?.pointee = c._a
        return true
    }

    @discardableResult
    open func getWhite(_ white: UnsafeMutablePointer<CGFloat>?, alpha: UnsafeMutablePointer<CGFloat>?) -> Bool {
        let c = _resolved
        white?.pointee = 0.2126 * c._r + 0.7152 * c._g + 0.0722 * c._b
        alpha?.pointee = c._a
        return true
    }

    @discardableResult
    open func getHue(_ hue: UnsafeMutablePointer<CGFloat>?, saturation: UnsafeMutablePointer<CGFloat>?, brightness: UnsafeMutablePointer<CGFloat>?, alpha: UnsafeMutablePointer<CGFloat>?) -> Bool {
        let c = _resolved
        let mx = max(c._r, c._g, c._b), mn = min(c._r, c._g, c._b), d = mx - mn
        var h: CGFloat = 0
        if d > 0 {
            if mx == c._r { h = (c._g - c._b) / d + (c._g < c._b ? 6 : 0) }
            else if mx == c._g { h = (c._b - c._r) / d + 2 }
            else { h = (c._r - c._g) / d + 4 }
            h /= 6
        }
        hue?.pointee = h
        saturation?.pointee = mx == 0 ? 0 : d / mx
        brightness?.pointee = mx
        alpha?.pointee = c._a
        return true
    }

    // MARK: Drawing

    open func set() { setFill(); setStroke() }
    open func setFill() { UIGraphicsGetCurrentContext()?.setFillColor(cgColor) }
    open func setStroke() { UIGraphicsGetCurrentContext()?.setStrokeColor(cgColor) }

    // MARK: NSObject

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? UIColor else { return false }
        if self === other { return true }
        if _provider != nil || other._provider != nil { return false }
        return _r == other._r && _g == other._g && _b == other._b && _a == other._a
    }

    open override var hash: Int {
        var h = Hasher()
        if _provider != nil { h.combine(ObjectIdentifier(self)) } else { h.combine(_r); h.combine(_g); h.combine(_b); h.combine(_a) }
        return h.finalize()
    }

    open override var description: String {
        if _provider != nil { return "<UIColor dynamic>" }
        return "UIExtendedSRGBColorSpace \(_r) \(_g) \(_b) \(_a)"
    }

    // MARK: Fixed colors

    // Each named color is one instance, as on iOS: dynamic colors compare by identity.
    open class var black: UIColor { _namedBlack }
    private static let _namedBlack = UIColor(white: 0, alpha: 1)
    open class var darkGray: UIColor { _namedDarkGray }
    private static let _namedDarkGray = UIColor(white: 1.0 / 3.0, alpha: 1)
    open class var lightGray: UIColor { _namedLightGray }
    private static let _namedLightGray = UIColor(white: 2.0 / 3.0, alpha: 1)
    open class var white: UIColor { _namedWhite }
    private static let _namedWhite = UIColor(white: 1, alpha: 1)
    open class var gray: UIColor { _namedGray }
    private static let _namedGray = UIColor(white: 0.5, alpha: 1)
    open class var red: UIColor { _namedRed }
    private static let _namedRed = UIColor(red: 1, green: 0, blue: 0, alpha: 1)
    open class var green: UIColor { _namedGreen }
    private static let _namedGreen = UIColor(red: 0, green: 1, blue: 0, alpha: 1)
    open class var blue: UIColor { _namedBlue }
    private static let _namedBlue = UIColor(red: 0, green: 0, blue: 1, alpha: 1)
    open class var cyan: UIColor { _namedCyan }
    private static let _namedCyan = UIColor(red: 0, green: 1, blue: 1, alpha: 1)
    open class var yellow: UIColor { _namedYellow }
    private static let _namedYellow = UIColor(red: 1, green: 1, blue: 0, alpha: 1)
    open class var magenta: UIColor { _namedMagenta }
    private static let _namedMagenta = UIColor(red: 1, green: 0, blue: 1, alpha: 1)
    open class var orange: UIColor { _namedOrange }
    private static let _namedOrange = UIColor(red: 1, green: 0.5, blue: 0, alpha: 1)
    open class var purple: UIColor { _namedPurple }
    private static let _namedPurple = UIColor(red: 0.5, green: 0, blue: 0.5, alpha: 1)
    open class var brown: UIColor { _namedBrown }
    private static let _namedBrown = UIColor(red: 0.6, green: 0.4, blue: 0.2, alpha: 1)
    open class var clear: UIColor { _namedClear }
    private static let _namedClear = UIColor(white: 0, alpha: 0)
    open class var lightText: UIColor { _namedLightText }
    private static let _namedLightText = UIColor(white: 1, alpha: 0.6)
    open class var darkText: UIColor { _namedDarkText }
    private static let _namedDarkText = UIColor(white: 0, alpha: 1)

    // MARK: System colors (light, dark)

    /// `elevated` is the dark color on elevated levels (sheets, popovers), where backgrounds are a step lighter.
    static func _system(_ light: (Int, Int, Int, CGFloat), _ dark: (Int, Int, Int, CGFloat), elevated: (Int, Int, Int, CGFloat)? = nil) -> UIColor {
        func make(_ c: (Int, Int, Int, CGFloat)) -> UIColor {
            UIColor(red: CGFloat(c.0) / 255, green: CGFloat(c.1) / 255, blue: CGFloat(c.2) / 255, alpha: c.3)
        }
        let l = make(light), d = make(dark)
        guard let elevated else { return UIColor(dynamicProvider: { $0.userInterfaceStyle == .dark ? d : l }) }
        let e = make(elevated)
        return UIColor(dynamicProvider: { $0.userInterfaceStyle != .dark ? l : $0.userInterfaceLevel == .elevated ? e : d })
    }

    open class var systemBlue: UIColor { _namedSystemBlue }
    private static let _namedSystemBlue = _system((0, 122, 255, 1), (10, 132, 255, 1))
    open class var systemRed: UIColor { _namedSystemRed }
    private static let _namedSystemRed = _system((255, 59, 48, 1), (255, 69, 58, 1))
    open class var systemGreen: UIColor { _namedSystemGreen }
    private static let _namedSystemGreen = _system((52, 199, 89, 1), (48, 209, 88, 1))
    open class var systemOrange: UIColor { _namedSystemOrange }
    private static let _namedSystemOrange = _system((255, 149, 0, 1), (255, 159, 10, 1))
    open class var systemYellow: UIColor { _namedSystemYellow }
    private static let _namedSystemYellow = _system((255, 204, 0, 1), (255, 214, 10, 1))
    open class var systemPink: UIColor { _namedSystemPink }
    private static let _namedSystemPink = _system((255, 45, 85, 1), (255, 55, 95, 1))
    open class var systemPurple: UIColor { _namedSystemPurple }
    private static let _namedSystemPurple = _system((175, 82, 222, 1), (191, 90, 242, 1))
    open class var systemTeal: UIColor { _namedSystemTeal }
    private static let _namedSystemTeal = _system((48, 176, 199, 1), (64, 200, 224, 1))
    open class var systemIndigo: UIColor { _namedSystemIndigo }
    private static let _namedSystemIndigo = _system((88, 86, 214, 1), (94, 92, 230, 1))
    open class var systemBrown: UIColor { _namedSystemBrown }
    private static let _namedSystemBrown = _system((162, 132, 94, 1), (172, 142, 104, 1))
    open class var systemMint: UIColor { _namedSystemMint }
    private static let _namedSystemMint = _system((0, 199, 190, 1), (99, 230, 226, 1))
    open class var systemCyan: UIColor { _namedSystemCyan }
    private static let _namedSystemCyan = _system((50, 173, 230, 1), (100, 210, 255, 1))
    open class var systemGray: UIColor { _namedSystemGray }
    private static let _namedSystemGray = _system((142, 142, 147, 1), (142, 142, 147, 1))
    open class var systemGray2: UIColor { _namedSystemGray2 }
    private static let _namedSystemGray2 = _system((174, 174, 178, 1), (99, 99, 102, 1))
    open class var systemGray3: UIColor { _namedSystemGray3 }
    private static let _namedSystemGray3 = _system((199, 199, 204, 1), (72, 72, 74, 1))
    open class var systemGray4: UIColor { _namedSystemGray4 }
    private static let _namedSystemGray4 = _system((209, 209, 214, 1), (58, 58, 60, 1))
    open class var systemGray5: UIColor { _namedSystemGray5 }
    private static let _namedSystemGray5 = _system((229, 229, 234, 1), (44, 44, 46, 1))
    open class var systemGray6: UIColor { _namedSystemGray6 }
    private static let _namedSystemGray6 = _system((242, 242, 247, 1), (28, 28, 30, 1))

    // Semantic colors, from the theme (Theme/UITheme.swift).

    open class var tintColor: UIColor { _tintColor }
    /// One object, so that controls can tell the theme's tint from an app's.
    private static let _tintColor = _themed(\.primary)
    open class var link: UIColor { _namedLink }
    private static let _namedLink = _themed(\.link)

    open class var label: UIColor { _namedLabel }
    private static let _namedLabel = _themed(\.label)
    open class var secondaryLabel: UIColor { _namedSecondaryLabel }
    private static let _namedSecondaryLabel = _themed(\.secondaryLabel)
    open class var tertiaryLabel: UIColor { _namedTertiaryLabel }
    private static let _namedTertiaryLabel = _themed(\.tertiaryLabel)
    open class var quaternaryLabel: UIColor { _namedQuaternaryLabel }
    private static let _namedQuaternaryLabel = _themed(\.quaternaryLabel)
    open class var placeholderText: UIColor { _namedPlaceholderText }
    private static let _namedPlaceholderText = _themed(\.placeholderText)

    open class var systemBackground: UIColor { _namedSystemBackground }
    private static let _namedSystemBackground = _themed(\.systemBackground)
    open class var secondarySystemBackground: UIColor { _namedSecondarySystemBackground }
    private static let _namedSecondarySystemBackground = _themed(\.secondarySystemBackground)
    open class var tertiarySystemBackground: UIColor { _namedTertiarySystemBackground }
    private static let _namedTertiarySystemBackground = _themed(\.tertiarySystemBackground)
    open class var systemGroupedBackground: UIColor { _namedSystemGroupedBackground }
    private static let _namedSystemGroupedBackground = _themed(\.systemGroupedBackground)
    open class var secondarySystemGroupedBackground: UIColor { _namedSecondarySystemGroupedBackground }
    private static let _namedSecondarySystemGroupedBackground = _themed(\.secondarySystemGroupedBackground)
    open class var tertiarySystemGroupedBackground: UIColor { _namedTertiarySystemGroupedBackground }
    private static let _namedTertiarySystemGroupedBackground = _themed(\.tertiarySystemGroupedBackground)
    open class var groupTableViewBackground: UIColor { systemGroupedBackground }

    open class var systemFill: UIColor { _namedSystemFill }
    private static let _namedSystemFill = _themed(\.systemFill)
    open class var secondarySystemFill: UIColor { _namedSecondarySystemFill }
    private static let _namedSecondarySystemFill = _themed(\.secondarySystemFill)
    open class var tertiarySystemFill: UIColor { _namedTertiarySystemFill }
    private static let _namedTertiarySystemFill = _themed(\.tertiarySystemFill)
    open class var quaternarySystemFill: UIColor { _namedQuaternarySystemFill }
    private static let _namedQuaternarySystemFill = _themed(\.quaternarySystemFill)

    open class var separator: UIColor { _namedSeparator }
    private static let _namedSeparator = _themed(\.separator)
    open class var opaqueSeparator: UIColor { _namedOpaqueSeparator }
    private static let _namedOpaqueSeparator = _themed(\.opaqueSeparator)

    // MARK: HDR, prominence, archives, assets (UIColor+Extras.swift)

    /// An HDR color `exposure` stops above SDR white. The display shows SDR, so it draws as the SDR color.
    public convenience init(red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat, exposure: CGFloat) {
        self.init(red: red, green: green, blue: blue, alpha: alpha, linearExposure: pow(2, max(0, exposure)))
    }

    public init(red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat, linearExposure: CGFloat) {
        _r = red; _g = green; _b = blue; _a = min(max(alpha, 0), 1)
        _provider = nil
        _linearExposure = max(1, linearExposure)
        super.init()
    }

    /// Decodes the components a keyed archive stores (`UIRed`, `UIGreen`, `UIBlue`, `UIAlpha`); nil otherwise.
    public required init?(coder: NSCoder) {
        guard coder.allowsKeyedCoding, coder.containsValue(forKey: "UIRed") else { return nil }
        _r = CGFloat(coder.decodeDouble(forKey: "UIRed"))
        _g = CGFloat(coder.decodeDouble(forKey: "UIGreen"))
        _b = CGFloat(coder.decodeDouble(forKey: "UIBlue"))
        _a = coder.containsValue(forKey: "UIAlpha") ? CGFloat(coder.decodeDouble(forKey: "UIAlpha")) : 1
        _provider = nil
        super.init()
    }

    /// The CIColor's components, in sRGB.
    public convenience init(ciColor: CIColor) {
        self.init(red: ciColor.red, green: ciColor.green, blue: ciColor.blue, alpha: ciColor.alpha)
    }

    /// A color set from the app's asset catalogs (`<Catalog>.xcassets/<name>.colorset`), with its dark
    /// appearance if it has one.
    public convenience init?(named name: String) {
        self.init(named: name, in: nil, compatibleWith: nil)
    }

    public convenience init?(named name: String, in bundle: Bundle?, compatibleWith traitCollection: UITraitCollection?) {
        guard let set = _ColorAssets.load(named: name) else { return nil }
        if let traitCollection {
            let c = set.resolved(traitCollection)
            self.init(red: c._r, green: c._g, blue: c._b, alpha: c._a)
        } else if set.dark == nil {
            self.init(red: set.any._r, green: set.any._g, blue: set.any._b, alpha: set.any._a)
        } else {
            self.init(dynamicProvider: set.resolved)
        }
    }

    /// The pattern drawn as its average color: fills here are solid colors.
    public convenience init(patternImage image: UIImage) {
        let c = _PatternAverage.average(of: image)
        self.init(red: c.r, green: c.g, blue: c.b, alpha: c.a)
    }

    public convenience init(resource: ColorResource) {
        if let set = _ColorAssets.load(named: resource.name) {
            self.init(dynamicProvider: set.resolved)
        } else {
            self.init(white: 0, alpha: 0)
        }
    }

    open var linearExposure: CGFloat { _resolved._linearExposure }
    open var standardDynamicRange: UIColor {
        if _provider != nil { return UIColor(dynamicProvider: { [self] in self.resolvedColor(with: $0).standardDynamicRange }) }
        return UIColor(red: _r, green: _g, blue: _b, alpha: _a)
    }
    @discardableResult open func applyingContentHeadroom(_ contentHeadroom: CGFloat) -> UIColor {
        if _provider != nil { return UIColor(dynamicProvider: { [self] in self.resolvedColor(with: $0).applyingContentHeadroom(contentHeadroom) }) }
        return UIColor(red: _r, green: _g, blue: _b, alpha: _a, linearExposure: min(_linearExposure, max(1, contentHeadroom)))
    }

    open var prominence: UIColor.Prominence { _prominence }
    /// Stored with the color; it draws the same here.
    @discardableResult open func withProminence(_ prominence: UIColor.Prominence) -> UIColor {
        let copy = _provider.map { p in UIColor(dynamicProvider: p) } ?? UIColor(red: _r, green: _g, blue: _b, alpha: _a, linearExposure: _linearExposure)
        copy._prominence = prominence
        return copy
    }

    open var ciColor: CIColor { CIColor(color: self) }

    /// A description of the color for VoiceOver: "dark vibrant blue", "light gray".
    open var accessibilityName: String { _ColorNames.name(for: _resolved) }

    // MARK: @generated stubs begin UIColor
    // MARK: @generated stubs end
}

extension UIColor {
    /// Straight-alpha sRGB components for the current traits.
    var _components: (r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat) {
        let c = _resolved
        return (c._r, c._g, c._b, c._a)
    }
}

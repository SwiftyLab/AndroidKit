// Font: a text style or a specific font, resolved to a UIFont for the environment's text size.
import UIKit

/// A font: one of the text styles (scaled with the user's text size), a system font of a size, or a named font.
public struct Font: Hashable, Sendable {
    enum Base: Hashable, Sendable {
        case style(TextStyle, design: Design?, weight: Weight?)
        case system(size: CGFloat, weight: Weight?, design: Design?)
        case custom(name: String, size: CGFloat, relativeTo: TextStyle?)
        case platform(PlatformFont)
    }

    /// A UIFont, compared by identity.
    struct PlatformFont: Hashable, @unchecked Sendable {
        let font: UIFont
        static func == (lhs: Self, rhs: Self) -> Bool { lhs.font.isEqual(rhs.font) }
        func hash(into hasher: inout Hasher) { hasher.combine(font.pointSize) }
    }

    var base: Base
    var weight: Weight?
    var isItalic = false
    var isMonospacedDigit = false
    var isMonospaced = false
    var isBold = false
    var smallCapsStyle: SmallCaps = []
    var pointSizeOverride: CGFloat?
    var scaleFactor: CGFloat = 1
    var leadingStyle: Leading = .standard
    var widthStyle: Width = .standard

    /// The small-caps variants a font asks for.
    struct SmallCaps: OptionSet, Hashable, Sendable {
        let rawValue: Int
        static let lowercase = SmallCaps(rawValue: 1)
        static let uppercase = SmallCaps(rawValue: 2)
    }

    init(base: Base) { self.base = base }

    /// The font of a UIKit font.
    public init(_ font: UIFont) { base = .platform(PlatformFont(font: font)) }

    /// A system font of a text style, scaled with the user's text size.
    public static func system(_ style: TextStyle, design: Design? = nil, weight: Weight? = nil) -> Font {
        Font(base: .style(style, design: design, weight: weight))
    }

    /// A system font of a fixed size.
    public static func system(size: CGFloat, weight: Weight? = nil, design: Design? = nil) -> Font {
        Font(base: .system(size: size, weight: weight, design: design))
    }

    /// A named font, scaled with the user's text size like `.body`.
    public static func custom(_ name: String, size: CGFloat) -> Font { Font(base: .custom(name: name, size: size, relativeTo: .body)) }

    /// A named font, scaled like `textStyle`.
    public static func custom(_ name: String, size: CGFloat, relativeTo textStyle: TextStyle) -> Font {
        Font(base: .custom(name: name, size: size, relativeTo: textStyle))
    }

    /// A named font of a fixed size.
    public static func custom(_ name: String, fixedSize: CGFloat) -> Font { Font(base: .custom(name: name, size: fixedSize, relativeTo: nil)) }

    public static let largeTitle = Font.system(.largeTitle)
    public static let title = Font.system(.title)
    public static let title2 = Font.system(.title2)
    public static let title3 = Font.system(.title3)
    public static let headline = Font.system(.headline)
    public static let subheadline = Font.system(.subheadline)
    public static let body = Font.system(.body)
    public static let callout = Font.system(.callout)
    public static let footnote = Font.system(.footnote)
    public static let caption = Font.system(.caption)
    public static let caption2 = Font.system(.caption2)

    public func weight(_ weight: Weight) -> Font {
        var font = self
        font.weight = weight
        return font
    }

    public func bold() -> Font { bold(true) }

    public func italic() -> Font { italic(true) }

    public func monospacedDigit() -> Font {
        var font = self
        font.isMonospacedDigit = true
        return font
    }

    public func monospaced() -> Font { monospaced(true) }

    /// Small capitals for lowercase and uppercase letters. Android's typeface has no small-caps variant, so the
    /// font is drawn as it is; `resolve(in:)` reports the request.
    public func smallCaps() -> Font { smallCaps(true) }
    public func lowercaseSmallCaps() -> Font { lowercaseSmallCaps(true) }
    public func uppercaseSmallCaps() -> Font { uppercaseSmallCaps(true) }

    /// Tighter or looser line spacing; AndroidKit's text uses the font's own, and `resolve(in:)` reports it.
    public func leading(_ leading: Leading) -> Font {
        var font = self
        font.leadingStyle = leading
        return font
    }

    /// A wider or narrower variant; Android's system typeface has one width, and `resolve(in:)` reports it.
    public func width(_ width: Width) -> Font {
        var font = self
        font.widthStyle = width
        return font
    }

    /// A text style: a role for text, sized by the user's text size setting.
    public enum TextStyle: CaseIterable, Hashable, Sendable {
        case largeTitle, title, title2, title3, headline, subheadline, body, callout, footnote, caption, caption2, extraLargeTitle, extraLargeTitle2

        var uiTextStyle: UIFont.TextStyle {
            switch self {
            case .largeTitle, .extraLargeTitle, .extraLargeTitle2: .largeTitle
            case .title: .title1
            case .title2: .title2
            case .title3: .title3
            case .headline: .headline
            case .subheadline: .subheadline
            case .body: .body
            case .callout: .callout
            case .footnote: .footnote
            case .caption: .caption1
            case .caption2: .caption2
            }
        }
    }

    /// A font weight.
    public struct Weight: Hashable, Sendable {
        let value: CGFloat
        public static let ultraLight = Weight(value: -0.8)
        public static let thin = Weight(value: -0.6)
        public static let light = Weight(value: -0.4)
        public static let regular = Weight(value: 0)
        public static let medium = Weight(value: 0.23)
        public static let semibold = Weight(value: 0.3)
        public static let bold = Weight(value: 0.4)
        public static let heavy = Weight(value: 0.56)
        public static let black = Weight(value: 0.62)

        var uiWeight: UIFont.Weight { UIFont.Weight(rawValue: value) }
    }

    /// A font design. Android has one system typeface, so every design uses it, except monospaced.
    public enum Design: Hashable, Sendable {
        case `default`, serif, rounded, monospaced
    }

    /// Line spacing variants; AndroidKit uses the font's own.
    public enum Leading: Hashable, Sendable {
        case standard, tight, loose
    }

    /// Width variants; AndroidKit uses the font's own.
    public struct Width: Hashable, Sendable {
        public var value: CGFloat
        public init(_ value: CGFloat) { self.value = value }
        public static let compressed = Width(-0.3)
        public static let condensed = Width(-0.2)
        public static let standard = Width(0)
        public static let expanded = Width(0.2)
    }

    /// The font for `traits` (the text size comes from their content size category).
    func uiFont(compatibleWith traits: UITraitCollection?) -> UIFont {
        var font: UIFont
        var weight = self.weight
        switch base {
        case let .style(style, design, styleWeight):
            font = UIFont.preferredFont(forTextStyle: style.uiTextStyle, compatibleWith: traits)
            if weight == nil { weight = styleWeight }
            if design == .monospaced { font = UIFont.monospacedSystemFont(ofSize: font.pointSize, weight: (weight ?? (isBold ? .bold : .regular)).uiWeight) }
        case let .system(size, systemWeight, design):
            let w = (weight ?? systemWeight ?? .regular).uiWeight
            font = design == .monospaced ? UIFont.monospacedSystemFont(ofSize: size, weight: w) : UIFont.systemFont(ofSize: size, weight: w)
            weight = nil
        case let .custom(name, size, relativeTo):
            let base = UIFont(name: name, size: size) ?? UIFont.systemFont(ofSize: size)
            if let relativeTo {
                font = UIFontMetrics(forTextStyle: relativeTo.uiTextStyle).scaledFont(for: base, compatibleWith: traits)
            } else {
                font = base
            }
        case let .platform(platform):
            font = platform.font
        }
        if let weight {
            switch base {
            case .style, .system:
                font = UIFont.systemFont(ofSize: font.pointSize, weight: weight.uiWeight)
            case .custom, .platform:
                // Keep the family: only bold is a trait a named font can take.
                if weight.value >= Weight.semibold.value,
                   let descriptor = font.fontDescriptor.withSymbolicTraits(font.fontDescriptor.symbolicTraits.union(.traitBold)) {
                    font = UIFont(descriptor: descriptor, size: font.pointSize)
                }
            }
        }
        if let pointSizeOverride { font = font.withSize(pointSizeOverride) }
        if scaleFactor != 1 { font = font.withSize(font.pointSize * scaleFactor) }
        if isBold, weight == nil, !font.fontDescriptor.symbolicTraits.contains(.traitBold) {
            switch base {
            case .style, .system: font = UIFont.systemFont(ofSize: font.pointSize, weight: Weight.bold.uiWeight)
            case .custom, .platform:
                if let descriptor = font.fontDescriptor.withSymbolicTraits(font.fontDescriptor.symbolicTraits.union(.traitBold)) {
                    font = UIFont(descriptor: descriptor, size: font.pointSize)
                }
            }
        }
        if isMonospaced { font = UIFont.monospacedSystemFont(ofSize: font.pointSize, weight: (weight ?? (isBold ? .bold : .regular)).uiWeight) }
        if isMonospacedDigit { font = UIFont.monospacedDigitSystemFont(ofSize: font.pointSize, weight: (weight ?? (isBold ? .bold : .regular)).uiWeight) }
        if isItalic, let descriptor = font.fontDescriptor.withSymbolicTraits(font.fontDescriptor.symbolicTraits.union(.traitItalic)) {
            font = UIFont(descriptor: descriptor, size: font.pointSize)
        }
        return font
    }
}

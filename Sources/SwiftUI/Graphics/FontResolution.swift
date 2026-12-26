// Font modifiers that take a flag, sizes and scaling, and resolving a font to its concrete traits.
import Foundation
import UIKit

extension Font {
    /// The body font, which text uses when nothing sets another.
    public static var `default`: Font { .body }

    /// A text style's font in a design.
    @available(*, deprecated, message: "use system(_:design:weight:)")
    @_disfavoredOverload
    public static func system(_ style: Font.TextStyle, design: Font.Design = .default) -> Font {
        Font(base: .style(style, design: design, weight: nil))
    }

    public func bold(_ isActive: Bool) -> Font {
        var font = self
        font.isBold = isActive
        return font
    }

    public func italic(_ isActive: Bool) -> Font {
        var font = self
        font.isItalic = isActive
        return font
    }

    public func monospaced(_ isActive: Bool) -> Font {
        var font = self
        font.isMonospaced = isActive
        return font
    }

    public func smallCaps(_ isActive: Bool) -> Font {
        var font = self
        if isActive { font.smallCapsStyle = [.lowercase, .uppercase] } else { font.smallCapsStyle = [] }
        return font
    }

    public func lowercaseSmallCaps(_ isActive: Bool) -> Font {
        var font = self
        if isActive { font.smallCapsStyle.insert(.lowercase) } else { font.smallCapsStyle.remove(.lowercase) }
        return font
    }

    public func uppercaseSmallCaps(_ isActive: Bool) -> Font {
        var font = self
        if isActive { font.smallCapsStyle.insert(.uppercase) } else { font.smallCapsStyle.remove(.uppercase) }
        return font
    }

    /// The font at `size` points, keeping its other traits.
    public func pointSize(_ size: CGFloat) -> Font {
        var font = self
        font.pointSizeOverride = size
        font.scaleFactor = 1
        return font
    }

    /// The font at `factor` times its size.
    public func scaled(by factor: CGFloat) -> Font {
        var font = self
        font.scaleFactor *= factor
        return font
    }

    /// What a font needs from the environment to resolve: the text size, appearance and legibility weight.
    public struct Context: Hashable, Sendable, CustomDebugStringConvertible {
        var dynamicTypeSize: DynamicTypeSize
        var legibilityWeight: LegibilityWeight?

        public static func == (a: Font.Context, b: Font.Context) -> Bool {
            a.dynamicTypeSize == b.dynamicTypeSize && a.legibilityWeight == b.legibilityWeight
        }

        public func hash(into hasher: inout Hasher) {
            hasher.combine(dynamicTypeSize)
            hasher.combine(legibilityWeight)
        }

        public var debugDescription: String { "Font.Context(dynamicTypeSize: \(dynamicTypeSize))" }

        var traits: UITraitCollection {
            var traits = UITraitCollection(preferredContentSizeCategory: dynamicTypeSize.category)
            if legibilityWeight == .bold {
                traits = UITraitCollection(traitsFrom: [traits, UITraitCollection(legibilityWeight: .bold)])
            }
            return traits
        }
    }

    /// A font's concrete traits once resolved for a context.
    public struct Resolved: Hashable, Sendable {
        let uiFont: UIFont
        public let pointSize: CGFloat
        public let weight: Font.Weight
        public let width: Font.Width
        public let leading: Font.Leading
        public let isBold: Bool
        public let isItalic: Bool
        public let isMonospaced: Bool
        public let isLowercaseSmallCaps: Bool
        public let isUppercaseSmallCaps: Bool

        /// Whether both lowercase and uppercase letters are small capitals.
        public var isSmallCaps: Bool { isLowercaseSmallCaps && isUppercaseSmallCaps }

        public static func == (lhs: Font.Resolved, rhs: Font.Resolved) -> Bool {
            lhs.uiFont.isEqual(rhs.uiFont) && lhs.pointSize == rhs.pointSize && lhs.weight == rhs.weight && lhs.width == rhs.width
                && lhs.leading == rhs.leading && lhs.isBold == rhs.isBold && lhs.isItalic == rhs.isItalic
                && lhs.isMonospaced == rhs.isMonospaced && lhs.isLowercaseSmallCaps == rhs.isLowercaseSmallCaps
                && lhs.isUppercaseSmallCaps == rhs.isUppercaseSmallCaps
        }

        public func hash(into hasher: inout Hasher) {
            hasher.combine(pointSize)
            hasher.combine(weight)
            hasher.combine(isBold)
            hasher.combine(isItalic)
            hasher.combine(isMonospaced)
        }
    }

    /// The font's size, weight and traits for `context`.
    public func resolve(in context: Font.Context) -> Font.Resolved {
        let font = uiFont(compatibleWith: context.traits)
        let traits = font.fontDescriptor.symbolicTraits
        var weight = self.weight ?? (isBold ? .bold : nil)
        if weight == nil {
            switch base {
            case .style(let style, _, let styleWeight): weight = styleWeight ?? (style == .headline ? .semibold : .regular)
            case .system(_, let systemWeight, _): weight = systemWeight ?? .regular
            case .custom, .platform: weight = traits.contains(.traitBold) ? .bold : .regular
            }
        }
        var monospaced = isMonospaced
        if case .style(_, .monospaced?, _) = base { monospaced = true }
        if case .system(_, _, .monospaced?) = base { monospaced = true }
        let resolvedWeight = weight ?? .regular
        return Resolved(uiFont: font, pointSize: font.pointSize, weight: resolvedWeight, width: widthStyle, leading: leadingStyle,
                        isBold: isBold || resolvedWeight.value >= Weight.semibold.value || traits.contains(.traitBold),
                        isItalic: isItalic || traits.contains(.traitItalic), isMonospaced: monospaced,
                        isLowercaseSmallCaps: smallCapsStyle.contains(.lowercase),
                        isUppercaseSmallCaps: smallCapsStyle.contains(.uppercase))
    }
}

extension Font.TextStyle: Codable {
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(String(describing: self))
    }

    public init(from decoder: any Decoder) throws {
        let name = try decoder.singleValueContainer().decode(String.self)
        guard let style = Font.TextStyle.allCases.first(where: { String(describing: $0) == name }) else {
            throw DecodingError.dataCorrupted(DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "unknown text style \(name)"))
        }
        self = style
    }
}

extension EnvironmentValues {
    /// What fonts resolve with in this environment: its text size and legibility weight.
    public var fontResolutionContext: Font.Context {
        Font.Context(dynamicTypeSize: dynamicTypeSize, legibilityWeight: legibilityWeight)
    }
}

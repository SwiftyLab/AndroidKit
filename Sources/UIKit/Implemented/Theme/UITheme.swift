import Foundation
import CoreGraphics

/// The look UIKit gives an app: the colors behind `UIColor.label`, `.systemBackground` and the other semantic
/// colors, the default tint, the sizes of text styles, the shapes, sizes and colors of controls, and how
/// they move.
///
/// Set `UITheme.current` at any time to restyle the app, or `traitOverrides.theme` to restyle one view or view
/// controller and what's inside it. To make a theme, copy one and change its values:
///
///     var theme = UITheme.iOS
///     theme.name = "Brand"
///     theme.colors.primary = UITheme.Color(.systemGreen)
///     UITheme.current = theme
///
/// What the app sets itself (`tintColor`, `backgroundColor`, a font) and `appearance()` values win over the
/// theme. The colors named after a hue (`systemBlue`, `systemRed`, …) are the same in every theme.
///
/// This type isn't part of Apple's UIKit: wrap its uses in `#if os(Android)` in code shared with iOS.
public struct UITheme: Sendable, Hashable, Codable, CustomStringConvertible {
    struct Values: Sendable, Hashable, Codable {
        var name: String
        var colors: Colors
        var typography: Typography
        var shapes: Shapes
        var controls: Controls
        var motion: Motion
    }

    /// Shared until changed, so a theme is one pointer: every trait collection holds one, and every semantic color
    /// reads it.
    private final class Box: Sendable {
        let values: Values
        init(_ values: Values) { self.values = values }
    }
    private var box: Box

    init(_ values: Values) { box = Box(values) }

    private func with(_ change: (inout Values) -> Void) -> Box {
        var values = box.values
        change(&values)
        return Box(values)
    }

    var _values: Values { box.values }

    /// One color for the traits, without copying the rest.
    func _color(_ color: KeyPath<Colors, Color>, with traits: UITraitCollection) -> UIColor {
        box.values.colors[keyPath: color].resolved(with: traits)
    }

    /// One component's style, without copying the rest.
    package func _control<Style>(_ style: KeyPath<Controls, Style>) -> Style { box.values.controls[keyPath: style] }

    /// One part of the motion, without copying the rest.
    func _motion<Value>(_ motion: KeyPath<Motion, Value>) -> Value { box.values.motion[keyPath: motion] }

    /// Names the theme in descriptions and logs.
    public var name: String { get { box.values.name } set { box = with { $0.name = newValue } } }
    public var colors: Colors { get { box.values.colors } set { box = with { $0.colors = newValue } } }
    public var typography: Typography { get { box.values.typography } set { box = with { $0.typography = newValue } } }
    /// The corner radii that components share.
    public var shapes: Shapes { get { box.values.shapes } set { box = with { $0.shapes = newValue } } }
    /// The sizes, shapes and colors of the standard controls.
    public var controls: Controls { get { box.values.controls } set { box = with { $0.controls = newValue } } }

    /// How UIKit's own changes, transitions and scrolling move.
    public var motion: Motion { get { box.values.motion } set { box = with { $0.motion = newValue } } }

    public static func == (a: UITheme, b: UITheme) -> Bool { a.box === b.box || a.box.values == b.box.values }
    public func hash(into hasher: inout Hasher) { hasher.combine(box.values) }
    /// Reads what `encode(to:)` writes, or changes to a theme, which name their `base` (see ThemeFile.swift).
    public init(from decoder: Decoder) throws { try self.init(from: decoder, needsBase: true) }
    public func encode(to encoder: Encoder) throws { try box.values.encode(to: encoder) }
    public var description: String { "UITheme(\(name))" }

    /// The theme with its own colors on every device, for one that otherwise follows the device's colors, as `.material`
    /// and the presets of `UIKitThemes` do.
    public func withoutDeviceColors() -> UITheme {
        guard colors._followsDevice else { return self }
        var theme = self
        theme.colors = colors._withEach { $0 = $0.mapValues { $0.withoutRole() } }
        return theme
    }

    /// `Build.MANUFACTURER`, or nothing when it isn't known.
    package static var _deviceManufacturer: String { _SystemEnvironment.service?.device.manufacturer ?? "" }

    // MARK: The app's theme

    /// The theme of apps that don't choose one.
    static var _default: UITheme { .material }
    private static let _current = _Locked<UITheme>(_default)

    /// The app's theme: the one packaged with it (`assets/AndroidKit/theme.json`), or else `.material`. Setting it restyles
    /// what's on screen before the next frame. Read it on any thread; set off the main thread, it reaches the screen once
    /// the main thread is free.
    public static var current: UITheme {
        get { _current.value }
        set { _choose(newValue, unlessChosen: false) }
    }

    /// Sets `current`, or with `unlessChosen` only if nothing has chosen a theme before.
    static func _choose(_ theme: UITheme, unlessChosen: Bool) {
        let isSet = _source.withLock { source in
            if unlessChosen, case .chosen = source { return false }
            source = .chosen
            _current.value = theme
            return true
        }
        guard isSet else { return }
        if _MainQueue.isCurrent {
            MainActor.assumeIsolated { _screenLookDidChange() }
        } else {
            DispatchQueue.main.async { _screenLookDidChange() }
        }
    }

    /// Gives the screen the current theme and device colors, and tells everything that inherits its traits, as a text
    /// size change does.
    @MainActor static func _screenLookDidChange() {
        // Read here on the main thread, the device's colors are there for drawing on other threads.
        if current.colors._followsDevice { _SystemEnvironment.readDeviceColors() }
        let screen = UIScreen.main, previous = screen.traitCollection
        screen._update(screen._display)
        guard screen.traitCollection._differs(from: previous) else { return }
        _ContentSizeCategoryAdjusters.update()
        for window in UIApplication._shared?._windows ?? [] { window._setNeedsLayoutRecursively() }
        _TraitChanges.notify(from: previous)
    }
}

// MARK: - Colors

extension UITheme {
    /// Material's color roles, numbered from 0. In JSON they go by name.
    package enum Role: Int, Sendable, Codable, CaseIterable {
        case primary, onPrimary, primaryContainer, onPrimaryContainer
        case secondary, onSecondary, secondaryContainer, onSecondaryContainer
        case tertiary, onTertiary, tertiaryContainer, onTertiaryContainer
        case error, onError, errorContainer, onErrorContainer
        case background, onBackground
        case surface, onSurface, surfaceVariant, onSurfaceVariant, surfaceDim, surfaceBright
        case surfaceContainerLowest, surfaceContainerLow, surfaceContainer, surfaceContainerHigh, surfaceContainerHighest, surfaceTint
        case outline, outlineVariant
        case inverseSurface, inverseOnSurface, inversePrimary
        case scrim, shadow

        /// The key in `DeviceColors`: `onPrimary`.
        var name: String { String(describing: self) }

        package init(from decoder: Decoder) throws {
            let name = try decoder.singleValueContainer().decode(String.self)
            guard let role = Role.allCases.first(where: { $0.name == name }) else {
                throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "No color role \(name)"))
            }
            self = role
        }

        package func encode(to encoder: Encoder) throws {
            var container = encoder.singleValueContainer()
            try container.encode(name)
        }
    }

    /// A color with its light and dark appearances.
    ///
    /// The colors of `UITheme.material` follow the device's own colors (Android 12 and later): where the device has a
    /// color for their Material role, it replaces theirs. Colors made from a `UIColor` are the same on every device.
    public struct Color: Sendable, Hashable, Codable {
        struct Components: Sendable, Hashable, Codable {
            var red, green, blue, alpha: CGFloat
            /// The device color that replaces red, green and blue where the device has it.
            var role: Role?

            init(_ color: UIColor) {
                (red, green, blue, alpha) = (color._r, color._g, color._b, color._a)
            }
            /// Red, green and blue from 0 to 255, alpha from 0 to 1.
            init(_ c: (Int, Int, Int, CGFloat)) {
                (red, green, blue, alpha) = (CGFloat(c.0) / 255, CGFloat(c.1) / 255, CGFloat(c.2) / 255, c.3)
            }
            /// An opaque 0xRRGGBB color.
            init(rgb: UInt32, role: Role? = nil) {
                (red, green, blue) = Self.channels(rgb)
                alpha = 1
                self.role = role
            }

            private static func channels(_ rgb: UInt32) -> (CGFloat, CGFloat, CGFloat) {
                (CGFloat(rgb >> 16 & 255) / 255, CGFloat(rgb >> 8 & 255) / 255, CGFloat(rgb & 255) / 255)
            }

            func color(isDark: Bool) -> UIColor {
                var (red, green, blue) = (red, green, blue)
                if let role, let rgb = _SystemEnvironment.deviceColor(role, isDark: isDark) {
                    (red, green, blue) = Self.channels(rgb)
                }
                return UIColor(red: red, green: green, blue: blue, alpha: alpha)
            }
        }
        var light: Components
        var dark: Components
        /// The dark color on elevated levels (sheets, popovers), where it differs.
        var elevatedDark: Components?

        /// `color` in each appearance: the same in all of them unless it's a dynamic color.
        public init(_ color: UIColor) {
            func resolved(_ style: UIUserInterfaceStyle, _ level: UIUserInterfaceLevel) -> Components {
                Components(color.resolvedColor(with: UITraitCollection {
                    $0.userInterfaceStyle = style
                    $0.userInterfaceLevel = level
                }))
            }
            light = resolved(.light, .base)
            dark = resolved(.dark, .base)
            let elevated = resolved(.dark, .elevated)
            elevatedDark = elevated == dark ? nil : elevated
        }

        /// `light` and `dark` for the two appearances, and `elevatedDark` for dark sheets and popovers.
        public init(light: UIColor, dark: UIColor, elevatedDark: UIColor? = nil) {
            self.light = Color(light).light
            self.dark = Color(dark).dark
            self.elevatedDark = elevatedDark.map { Color($0).dark }
        }

        init(_ light: (Int, Int, Int, CGFloat), _ dark: (Int, Int, Int, CGFloat), elevated: (Int, Int, Int, CGFloat)? = nil) {
            self.light = Components(light)
            self.dark = Components(dark)
            elevatedDark = elevated.map { Components($0) }
        }

        init(light: Components, dark: Components, elevatedDark: Components? = nil) {
            (self.light, self.dark, self.elevatedDark) = (light, dark, elevatedDark)
        }

        /// The color with another opacity in each appearance. It follows the device's colors if this one does.
        public func withAlphaComponent(_ alpha: CGFloat) -> Color {
            var color = self
            color.light.alpha = alpha
            color.dark.alpha = alpha
            color.elevatedDark?.alpha = alpha
            return color
        }

        /// The same color, with other values for where the device has none of its own. Opacities stay.
        package func _withBaseline(light: UInt32, dark: UInt32) -> Color {
            var color = self
            func change(_ components: inout Components, to rgb: UInt32) {
                let alpha = components.alpha
                components = Components(rgb: rgb, role: components.role)
                components.alpha = alpha
            }
            change(&color.light, to: light)
            change(&color.dark, to: dark)
            if elevatedDark != nil { change(&color.elevatedDark!, to: dark) }
            return color
        }

        /// The color without what makes it follow the device's colors.
        func withoutRole() -> Color {
            var color = self
            color.light.role = nil
            color.dark.role = nil
            color.elevatedDark?.role = nil
            return color
        }

        /// The color for the traits' appearance and level.
        public func resolved(with traits: UITraitCollection) -> UIColor {
            guard traits.userInterfaceStyle == .dark else { return light.color(isDark: false) }
            return (traits.userInterfaceLevel == .elevated ? elevatedDark ?? dark : dark).color(isDark: true)
        }
    }

    /// The colors behind UIKit's semantic colors, each with the name of the `UIColor` it gives its value to, and
    /// Material's color roles. `primary` is in both.
    public struct Colors: Sendable, Hashable, Codable {
        /// The default tint of views, and `UIColor.tintColor`.
        public var primary: Color
        public var link: Color

        public var label: Color
        public var secondaryLabel: Color
        public var tertiaryLabel: Color
        public var quaternaryLabel: Color
        public var placeholderText: Color

        public var systemBackground: Color
        public var secondarySystemBackground: Color
        public var tertiarySystemBackground: Color
        public var systemGroupedBackground: Color
        public var secondarySystemGroupedBackground: Color
        public var tertiarySystemGroupedBackground: Color

        public var systemFill: Color
        public var secondarySystemFill: Color
        public var tertiarySystemFill: Color
        public var quaternarySystemFill: Color

        public var separator: Color
        public var opaqueSeparator: Color

        // Material's roles (https://m3.material.io/styles/color/roles). "On" colors are for what's on top of the
        // color they name.

        public var onPrimary: Color
        public var primaryContainer: Color
        public var onPrimaryContainer: Color

        public var secondary: Color
        public var onSecondary: Color
        public var secondaryContainer: Color
        public var onSecondaryContainer: Color

        public var tertiary: Color
        public var onTertiary: Color
        public var tertiaryContainer: Color
        public var onTertiaryContainer: Color

        public var error: Color
        public var onError: Color
        public var errorContainer: Color
        public var onErrorContainer: Color

        public var background: Color
        public var onBackground: Color

        public var surface: Color
        public var onSurface: Color
        public var surfaceVariant: Color
        public var onSurfaceVariant: Color
        public var surfaceDim: Color
        public var surfaceBright: Color

        public var surfaceContainerLowest: Color
        public var surfaceContainerLow: Color
        public var surfaceContainer: Color
        public var surfaceContainerHigh: Color
        public var surfaceContainerHighest: Color
        public var surfaceTint: Color

        public var outline: Color
        public var outlineVariant: Color

        public var inverseSurface: Color
        public var inverseOnSurface: Color
        public var inversePrimary: Color

        public var scrim: Color
        public var shadow: Color
    }
}

extension UITheme.Colors {
    /// Whether any of the colors is the device's where it has one.
    var _followsDevice: Bool {
        Mirror(reflecting: self).children.contains {
            guard let color = $0.value as? UITheme.Color else { return false }
            return color.light.role != nil || color.dark.role != nil || color.elevatedDark?.role != nil
        }
    }

    /// The colors by their properties' names, as in JSON.
    func _withEach(_ change: (inout [String: UITheme.Color]) -> Void) -> Self {
        guard let json = try? JSONEncoder().encode(self),
              var colors = try? JSONDecoder().decode([String: UITheme.Color].self, from: json) else { return self }
        change(&colors)
        return (try? JSONDecoder().decode(Self.self, from: JSONEncoder().encode(colors))) ?? self
    }
}

extension UIColor {
    /// A color that follows the theme of the traits it's resolved with.
    static func _themed(_ color: KeyPath<UITheme.Colors, UITheme.Color>) -> UIColor {
        UIColor(dynamicProvider: { $0.theme._color(color, with: $0) })
    }
}

// MARK: - Typography

extension UITheme {
    /// The sizes and weights of text.
    public struct Typography: Sendable, Hashable, Codable {
        /// A text style's size at the default text size, which the user's setting scales, and its weight.
        public struct Style: Sendable, Hashable, Codable {
            public var size: CGFloat
            private var rawWeight: CGFloat
            public var weight: UIFont.Weight {
                get { UIFont.Weight(rawValue: rawWeight) }
                set { rawWeight = newValue.rawValue }
            }

            public init(size: CGFloat, weight: UIFont.Weight = .regular) {
                self.size = size
                rawWeight = weight.rawValue
            }

            /// The sizes a theme file can give. Text can't be laid out at any size that JSON can hold.
            static func isSize(_ size: CGFloat) -> Bool { size > 0 && size <= 1000 }

            public init(from decoder: Decoder) throws {
                let container = try decoder.container(keyedBy: CodingKeys.self)
                size = try container.decode(CGFloat.self, forKey: .size)
                rawWeight = try container.decode(CGFloat.self, forKey: .rawWeight)
                guard Self.isSize(size) else {
                    throw DecodingError.dataCorruptedError(forKey: .size, in: container, debugDescription: "A text size is above 0 and at most 1000")
                }
                guard abs(rawWeight) <= 1 else {
                    throw DecodingError.dataCorruptedError(forKey: .rawWeight, in: container, debugDescription: "A weight is from -1 to 1")
                }
            }

            private enum CodingKeys: String, CodingKey { case size, rawWeight = "weight" }
        }

        /// By the text style's raw value.
        private var styles: [String: Style]

        public init(styles: [UIFont.TextStyle: Style]) {
            self.styles = Dictionary(uniqueKeysWithValues: styles.map { ($0.key.rawValue, $0.value) })
        }

        /// A text style the theme doesn't have reads as `.body`.
        public subscript(style: UIFont.TextStyle) -> Style {
            get { styles[style.rawValue] ?? styles[UIFont.TextStyle.body.rawValue] ?? Style(size: 17) }
            set { styles[style.rawValue] = newValue }
        }
    }
}

// MARK: - The theme trait

/// The theme of a view, view controller or scene, inherited like any other trait: from `UITheme.current` unless
/// `traitOverrides.theme` sets one on the way down.
public struct UITraitTheme: UITraitDefinition {
    public static var defaultValue: UITheme { .current }
    public static var affectsColorAppearance: Bool { true }
    public static var identifier: String { "AndroidKit.Theme" }
    public static var name: String { "theme" }
}

/// Counts the changes of the device's colors, so that what's drawn with them is drawn again. The themes themselves
/// don't change. It's in the traits only once the colors have changed, which UIKit looks for after something used them.
struct _UITraitDeviceColors: UITraitDefinition {
    static var defaultValue: Int { 0 }
    static var affectsColorAppearance: Bool { true }
    static var identifier: String { "AndroidKit.DeviceColors" }
    static var name: String { "deviceColors" }
}

extension UITraitCollection {
    public var theme: UITheme { _get(UITraitTheme.self) }
}

extension UIMutableTraits {
    public var theme: UITheme { get { self[UITraitTheme.self] } set { self[UITraitTheme.self] = newValue } }
}

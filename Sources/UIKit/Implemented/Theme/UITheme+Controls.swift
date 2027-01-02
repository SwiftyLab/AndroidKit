import Foundation
import CoreGraphics

// The component styles of a theme: what controls read for their sizes, corners, colors and structure. Each has one
// struct in `UITheme.Controls`, and a control reads its own with `traitCollection.theme._control(\.slider)`.

// MARK: - Corners

extension UITheme {
    /// The corner radii that components share, from small to large.
    public struct Shapes: Sendable, Hashable, Codable {
        public var extraSmall: CGFloat
        public var small: CGFloat
        public var medium: CGFloat
        public var large: CGFloat
        public var extraLarge: CGFloat

        /// The corner's radius for something of this size.
        public func radius(_ corner: Corner, for size: CGSize) -> CGFloat {
            switch corner {
            case .none: return 0
            case .extraSmall: return extraSmall
            case .small: return small
            case .medium: return medium
            case .large: return large
            case .extraLarge: return extraLarge
            case .full: return max(0, min(size.width, size.height) / 2)
            case .radius(let radius): return radius
            }
        }
    }

    /// The corners of a component's part: one of the theme's `shapes`, fully rounded, or a radius of its own. In JSON
    /// it's the name or the radius.
    public enum Corner: Sendable, Hashable, Codable {
        case none, extraSmall, small, medium, large, extraLarge
        /// Half the part's shorter side.
        case full
        case radius(CGFloat)

        private static let named: [(String, Corner)] = [
            ("none", .none), ("extraSmall", .extraSmall), ("small", .small), ("medium", .medium), ("large", .large),
            ("extraLarge", .extraLarge), ("full", .full),
        ]

        public init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let radius = try? container.decode(CGFloat.self) { self = .radius(radius); return }
            let name = try container.decode(String.self)
            guard let corner = Self.named.first(where: { $0.0 == name })?.1 else {
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "No corner \(name)")
            }
            self = corner
        }

        public func encode(to encoder: Encoder) throws {
            var container = encoder.singleValueContainer()
            if case .radius(let radius) = self { return try container.encode(radius) }
            try container.encode(Self.named.first { $0.1 == self }!.0)
        }
    }
}

// MARK: - Colors

extension UITheme {
    /// The color of a component's part: one of the theme's `colors`, the view's tint, or a color of its own. Parts that
    /// name a theme color follow it when a copy of the theme changes it, and follow the device's colors as it does.
    ///
    ///     theme.controls.switch.onTrack.normal = .init(\.tertiary)
    ///
    /// In JSON it's the color's name (`"tertiary"`, `"tint"`), a color (`"#RRGGBB"`, or an object with `light` and
    /// `dark`), or `{ "color": "onSurface", "opacity": 0.38 }`.
    public struct StyleColor: Sendable, Hashable, Codable {
        private enum Source: Hashable, Sendable {
            case tint
            case named(String)
            /// Boxed, as styles have many of these and controls copy them.
            indirect case color(Color)
        }
        private var source: Source
        /// Multiplies the color's own opacity.
        public var opacity: CGFloat = 1

        private init(_ source: Source, opacity: CGFloat = 1) { (self.source, self.opacity) = (source, opacity) }

        /// The view's `tintColor`, which is the theme's `primary` unless the app sets one.
        public static let tint = StyleColor(.tint)
        /// A color of the theme: `.init(\.primary)`.
        public init(_ color: KeyPath<Colors, Color>, opacity: CGFloat = 1) {
            self.init(.named(Colors._named.first { $0.value == color }?.key ?? "primary"), opacity: opacity)
        }
        /// The same color in every theme.
        public init(_ color: Color) { self.init(.color(color)) }

        package func resolved(with traits: UITraitCollection, tint: UIColor? = nil) -> UIColor {
            let color: UIColor
            switch source {
            case .tint: color = (tint ?? .tintColor).resolvedColor(with: traits)
            case .named(let name): color = traits.theme._color(Colors._named[name] ?? \.primary, with: traits)
            case .color(let own): color = own.resolved(with: traits)
            }
            return opacity == 1 ? color : color.withAlphaComponent(color._a * opacity)
        }

        /// The color as a `UIColor` that follows the traits it's resolved with. Not for the view's own tint.
        var dynamic: UIColor { self == .tint ? .tintColor : UIColor(dynamicProvider: { resolved(with: $0) }) }

        private init?(string: String) {
            if string == "tint" {
                self = .tint
            } else if Colors._named[string] != nil {
                self.init(.named(string))
            } else if let color = Color.Components(hex: string) {
                self.init(Color(light: color, dark: color))
            } else {
                return nil
            }
        }

        private enum CodingKeys: String, CodingKey { case color, opacity }

        public init(from decoder: Decoder) throws {
            func fail() -> DecodingError { .dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Not a color")) }
            if let string = try? decoder.singleValueContainer().decode(String.self) {
                guard let color = StyleColor(string: string) else { throw fail() }
                self = color
                return
            }
            let changes = try _ThemeChanges(decoder)
            if changes.contains("color") {
                self = try decoder.container(keyedBy: CodingKeys.self).decode(StyleColor.self, forKey: .color)
            } else {
                guard let light = changes.color("light"), let dark = changes.color("dark") else { throw fail() }
                self.init(Color(light: light, dark: dark, elevatedDark: changes.color("elevatedDark")))
            }
            opacity *= changes.value("opacity", CGFloat.self, expected: "a number") ?? 1
        }

        public func encode(to encoder: Encoder) throws {
            if opacity != 1 {
                var container = encoder.container(keyedBy: CodingKeys.self)
                try container.encode(StyleColor(source), forKey: .color)
                return try container.encode(opacity, forKey: .opacity)
            }
            var container = encoder.singleValueContainer()
            switch source {
            case .tint: try container.encode("tint")
            case .named(let name): try container.encode(name)
            case .color(let color): try container.encode(color)
            }
        }
    }

    /// A part's color in each state of its control. A state without one has the `normal` color.
    public struct StateColor: Sendable, Hashable, Codable {
        public var normal: StyleColor
        public var hovered: StyleColor?
        public var focused: StyleColor?
        public var pressed: StyleColor?
        public var disabled: StyleColor?

        public init(_ normal: StyleColor, hovered: StyleColor? = nil, focused: StyleColor? = nil, pressed: StyleColor? = nil,
                    disabled: StyleColor? = nil) {
            (self.normal, self.hovered, self.focused, self.pressed, self.disabled) = (normal, hovered, focused, pressed, disabled)
        }

        subscript(state: _InteractionState) -> StyleColor {
            switch state {
            case .normal: return normal
            case .hovered: return hovered ?? normal
            case .focused: return focused ?? normal
            case .pressed: return pressed ?? normal
            case .disabled: return disabled ?? normal
            }
        }

        /// The color for a state. `own`, what the app or `appearance()` set, wins over the theme's; while disabled it
        /// takes the opacity of the theme's disabled color.
        func resolved(_ state: _InteractionState, own: UIColor? = nil, tint: UIColor? = nil, with traits: UITraitCollection) -> UIColor {
            let themed = self[state]
            guard let own = own?.resolvedColor(with: traits) else { return themed.resolved(with: traits, tint: tint) }
            guard state == .disabled, disabled != nil else { return own }
            return own.withAlphaComponent(own._a * themed.opacity)
        }
    }

    /// What a control's colors and state layer show: the strongest of its states.
    enum _InteractionState { case normal, hovered, focused, pressed, disabled }
}

extension UITheme.Colors {
    /// Every color by its property's name.
    nonisolated(unsafe) static let _named: [String: KeyPath<UITheme.Colors, UITheme.Color>] = [
        "primary": \.primary, "link": \.link,
        "label": \.label, "secondaryLabel": \.secondaryLabel, "tertiaryLabel": \.tertiaryLabel,
        "quaternaryLabel": \.quaternaryLabel, "placeholderText": \.placeholderText,
        "systemBackground": \.systemBackground, "secondarySystemBackground": \.secondarySystemBackground,
        "tertiarySystemBackground": \.tertiarySystemBackground, "systemGroupedBackground": \.systemGroupedBackground,
        "secondarySystemGroupedBackground": \.secondarySystemGroupedBackground,
        "tertiarySystemGroupedBackground": \.tertiarySystemGroupedBackground,
        "systemFill": \.systemFill, "secondarySystemFill": \.secondarySystemFill, "tertiarySystemFill": \.tertiarySystemFill,
        "quaternarySystemFill": \.quaternarySystemFill, "separator": \.separator, "opaqueSeparator": \.opaqueSeparator,
        "onPrimary": \.onPrimary, "primaryContainer": \.primaryContainer, "onPrimaryContainer": \.onPrimaryContainer,
        "secondary": \.secondary, "onSecondary": \.onSecondary, "secondaryContainer": \.secondaryContainer,
        "onSecondaryContainer": \.onSecondaryContainer,
        "tertiary": \.tertiary, "onTertiary": \.onTertiary, "tertiaryContainer": \.tertiaryContainer,
        "onTertiaryContainer": \.onTertiaryContainer,
        "error": \.error, "onError": \.onError, "errorContainer": \.errorContainer, "onErrorContainer": \.onErrorContainer,
        "background": \.background, "onBackground": \.onBackground, "surface": \.surface, "onSurface": \.onSurface,
        "surfaceVariant": \.surfaceVariant, "onSurfaceVariant": \.onSurfaceVariant, "surfaceDim": \.surfaceDim,
        "surfaceBright": \.surfaceBright, "surfaceContainerLowest": \.surfaceContainerLowest,
        "surfaceContainerLow": \.surfaceContainerLow, "surfaceContainer": \.surfaceContainer,
        "surfaceContainerHigh": \.surfaceContainerHigh, "surfaceContainerHighest": \.surfaceContainerHighest,
        "surfaceTint": \.surfaceTint, "outline": \.outline, "outlineVariant": \.outlineVariant,
        "inverseSurface": \.inverseSurface, "inverseOnSurface": \.inverseOnSurface, "inversePrimary": \.inversePrimary,
        "scrim": \.scrim, "shadow": \.shadow,
    ]
}

// MARK: - Components

extension UITheme {
    /// A shadow straight below a component. No `opacity`, no shadow.
    public struct Shadow: Sendable, Hashable, Codable {
        public var opacity: CGFloat
        public var offset: CGFloat
        public var radius: CGFloat
        static let none = Shadow(opacity: 0, offset: 0, radius: 0)

        @MainActor func apply(to layer: CALayer) {
            layer.shadowColor = UIColor.black.cgColor
            layer.shadowOpacity = Float(opacity)
            layer.shadowOffset = CGSize(width: 0, height: offset)
            layer.shadowRadius = radius
        }
    }

    /// The opacities of the layer that controls show over themselves in a state. Zeros for no such layer: iOS's controls
    /// change their own opacity instead.
    public struct StateLayer: Sendable, Hashable, Codable {
        public var hovered: CGFloat
        public var focused: CGFloat
        public var pressed: CGFloat
        static let none = StateLayer(hovered: 0, focused: 0, pressed: 0)
    }

    /// The spinning indicator of activity indicators and refresh controls.
    public enum Spinner: String, Sendable, Hashable, Codable {
        /// iOS's fading spokes, turned one at a time.
        case spokes
        /// Material's arc, which turns while it grows and shrinks.
        case ring
    }

    /// The styles of the standard controls. Lengths are in points.
    public struct Controls: Sendable, Hashable, Codable {
        /// Shared by every control with a state layer.
        public var stateLayer: StateLayer
        /// Controls smaller than this take touches around them, up to this width and height. Their layout stays.
        public var minimumTouchTarget: CGFloat
        /// Of the tint behind selected text.
        public var textSelectionOpacity: CGFloat
        public var button: Button
        public var segmentedControl: SegmentedControl
        public var stepper: Stepper
        public var textField: TextField
        public var `switch`: Switch
        public var slider: Slider
        public var progress: Progress
        public var activityIndicator: ActivityIndicator
        public var pageControl: PageControl
        public var refreshControl: RefreshControl
        // In UITheme+Bars.swift.
        public var navigationBar: NavigationBar
        public var toolbar: Toolbar
        public var tabBar: TabBar
        public var searchBar: SearchBar
        // In UITheme+Lists.swift.
        public var list: List
        // In UITheme+Overlays.swift.
        public var scrim: Scrim
        public var alert: Alert
        public var actionSheet: ActionSheet
        public var menu: Menu
        public var editMenu: EditMenu
        public var sheet: Sheet
        public var popover: Popover
        public var picker: Picker
        public var calendar: Calendar
        public var compactDatePicker: CompactDatePicker
        public var searchToken: SearchToken
        /// `UIGlassEffect` and the glass button styles drawn as a surface of the theme. Without, they're iOS 26's glass.
        public var glass: GlassSurface? = nil
    }
}

extension UITheme.Controls {
    /// What a theme without glass draws for it: a `UIVisualEffectView` with a `UIGlassEffect` is this surface in its
    /// corners, with no blur or rim, and the glass button styles are the theme's other buttons, by their palette.
    public struct GlassSurface: Sendable, Hashable, Codable {
        /// For `.regular` and `.clear` glass. Glass with a `tintColor` is that color.
        public var background: UITheme.StyleColor
        public var clearBackground: UITheme.StyleColor
        public var shadow: UITheme.Shadow
    }
}

extension UITheme.Controls {
    /// `UIButton`.
    public struct Button: Sendable, Hashable, Codable {
        /// By the configuration's `buttonSize`. Configurations have `.medium` unless the app chooses another.
        public var mini: ButtonSize
        public var small: ButtonSize
        public var medium: ButtonSize
        public var large: ButtonSize
        /// The configuration's `cornerStyle` `.small`, `.medium` and `.large`.
        public var smallCorner: UITheme.Corner
        public var mediumCorner: UITheme.Corner
        public var largeCorner: UITheme.Corner
        /// Colors for configurations. Without them they're shades of the tint, as on iOS.
        public var palette: ButtonPalette?
        /// The titles of `.system` buttons without a configuration. They don't follow the text size, as on iOS.
        public var title: UITheme.Typography.Style
        /// How far the state layer of those buttons reaches past the title's sides. It takes no room in layouts.
        public var titleOutset: CGFloat
        /// The `.close` button's glyph and, with a color, the disc behind it.
        public var closeSize: CGFloat
        public var close: UITheme.StyleColor
        public var closeDisc: UITheme.StyleColor?
        /// The info and add buttons' glyphs.
        public var glyphSize: CGFloat

        func size(_ size: UIButton.Configuration.Size) -> ButtonSize {
            switch size {
            case .mini: return mini
            case .small: return small
            case .large: return large
            default: return medium
            }
        }
    }

    /// A configured button's measurements in one of its sizes. Insets, image padding and corners that the app sets win.
    public struct ButtonSize: Sendable, Hashable, Codable {
        /// The smallest height, unless the app sets `contentInsets`.
        public var height: CGFloat
        public var verticalPadding: CGFloat
        public var horizontalPadding: CGFloat
        /// The horizontal padding of buttons without a background.
        public var plainPadding: CGFloat
        /// Between the image and the title.
        public var imagePadding: CGFloat
        public var corner: UITheme.Corner
        /// The corners while pressed or selected, if they change.
        public var pressedCorner: UITheme.Corner?
        public var selectedCorner: UITheme.Corner?
        /// The title's size and weight, or else a text style that goes with the button's size, as on iOS.
        public var title: UITheme.Typography.Style?
    }

    /// The colors of configured buttons.
    public struct ButtonPalette: Sendable, Hashable, Codable {
        /// `.filled()`, `.borderedProminent()` and the prominent glass styles.
        public var filled: ButtonColors
        /// `.tinted()`, `.gray()`, `.bordered()`, `.borderedTinted()` and the other glass styles.
        public var tonal: ButtonColors
        /// `.plain()` and `.borderless()` with a stroke around their background.
        public var outlined: ButtonColors
        /// `.plain()` and `.borderless()`.
        public var plain: ButtonColors
        /// Filled and tonal buttons with the `.destructive` role. Without a background, their title has the first's
        /// `container` color.
        public var destructive: ButtonColors
        public var destructiveTonal: ButtonColors
    }

    public struct ButtonColors: Sendable, Hashable, Codable {
        public var container: UITheme.StateColor?
        public var content: UITheme.StateColor
        public var selectedContainer: UITheme.StyleColor?
        public var selectedContent: UITheme.StyleColor?
        public var outline: UITheme.StateColor?
    }

    /// Buttons side by side, joined by a small gap: the segments of a segmented control or the halves of a stepper.
    public struct ConnectedButtons: Sendable, Hashable, Codable {
        public var gap: CGFloat
        /// The corners beside other buttons.
        public var innerCorner: UITheme.Corner
        public var pressedInnerCorner: UITheme.Corner
    }

    /// `UISegmentedControl`.
    public struct SegmentedControl: Sendable, Hashable, Codable {
        public var height: CGFloat
        /// On either side of a segment's title.
        public var padding: CGFloat
        /// A button for each segment. Without it, the segments share one track that a selection slides in.
        public var buttons: ConnectedButtons?
        public var title: UITheme.Typography.Style
        public var selectedTitle: UITheme.Typography.Style
        /// The track, or the segments that aren't selected.
        public var track: UITheme.StateColor
        public var trackCorner: UITheme.Corner
        public var selection: UITheme.StateColor
        public var selectionCorner: UITheme.Corner
        public var content: UITheme.StateColor
        public var selectedContent: UITheme.StateColor
        /// The sliding selection's.
        public var disabledSelectionOpacity: CGFloat
        /// Whether a thin divider separates two segments that aren't selected (nil: yes). iOS 26 draws none.
        public var showsDividers: Bool?
    }

    /// `UIStepper`.
    public struct Stepper: Sendable, Hashable, Codable {
        public var size: CGSize
        /// A button for each half. Without it, they share one track with a line between them.
        public var buttons: ConnectedButtons?
        public var track: UITheme.StateColor
        public var trackCorner: UITheme.Corner
        public var content: UITheme.StateColor
        public var disabledTrackOpacity: CGFloat
    }

    /// `UITextField` with the `.roundedRect` border style. Its other styles are the same in every theme, but for the
    /// clear button.
    public struct TextField: Sendable, Hashable, Codable {
        /// The smallest intrinsic height. A frame or constraint can make the field shorter.
        public var height: CGFloat
        public var padding: CGFloat
        public var corner: UITheme.Corner
        public var background: UITheme.StateColor
        /// No width for a line of one pixel.
        public var outlineWidth: CGFloat
        public var focusedOutlineWidth: CGFloat
        /// `focused` is while editing.
        public var outline: UITheme.StateColor
        /// The text's and placeholder's while disabled.
        public var disabledContentOpacity: CGFloat
        public var clearButtonSize: CGFloat
        /// From the clear button to the field's end.
        public var clearButtonPadding: CGFloat
        public var clearButton: UITheme.StateColor
        /// The disc behind the clear button's cross.
        public var clearButtonDisc: UITheme.StateColor?
    }

    /// `UISwitch`.
    public struct Switch: Sendable, Hashable, Codable {
        public enum Press: String, Sendable, Hashable, Codable {
            /// The pressed thumb reaches further toward the middle, from the same margin.
            case stretch
            /// The pressed thumb grows around its center, which stays half the switch's height from the end.
            case grow
        }
        public var size: CGSize
        public var onThumbSize: CGSize
        public var offThumbSize: CGSize
        public var pressedThumbSize: CGSize
        public var press: Press
        public var corner: UITheme.Corner
        public var outlineWidth: CGFloat
        public var stateLayerSize: CGFloat

        public var onTrack: UITheme.StateColor
        public var offTrack: UITheme.StateColor
        public var onThumb: UITheme.StateColor
        public var offThumb: UITheme.StateColor
        /// Only while off.
        public var outline: UITheme.StateColor
        public var thumbShadow: UITheme.Shadow
        /// The parts' opacity while disabled, on top of their disabled colors.
        public var disabledTrackOpacity: CGFloat
        public var disabledThumbOpacity: CGFloat
    }

    /// `UISlider`.
    public struct Slider: Sendable, Hashable, Codable {
        public var height: CGFloat
        public var trackHeight: CGFloat
        public var trackCorner: UITheme.Corner
        /// The track's corners beside the thumb, where there's a gap.
        public var trackInsideCorner: UITheme.Corner
        public var thumbSize: CGSize
        public var pressedThumbWidth: CGFloat
        public var thumbCorner: UITheme.Corner
        /// The space between the thumb and the track on either side. Without any, the thumb covers the track.
        public var thumbGap: CGFloat
        /// The dot at the track's end. No size, no dot.
        public var stopSize: CGFloat
        public var tickSize: CGFloat

        public var minimumTrack: UITheme.StateColor
        public var maximumTrack: UITheme.StateColor
        public var thumb: UITheme.StateColor
        /// Ticks on the filled part of the track, and on the rest, which the dot at its end is like.
        public var minimumTick: UITheme.StateColor
        public var maximumTick: UITheme.StateColor
        public var thumbShadow: UITheme.Shadow
        public var disabledTrackOpacity: CGFloat
        public var disabledThumbOpacity: CGFloat
    }

    /// `UIProgressView`.
    public struct Progress: Sendable, Hashable, Codable {
        public var height: CGFloat
        /// The `.default` style's. The `.bar` style is square.
        public var corner: UITheme.Corner
        /// The space between the filled part and the rest of the track. Without any, the filled part is over the track.
        public var gap: CGFloat
        /// The dot at the track's end. No size, no dot.
        public var stopSize: CGFloat
        public var bar: UITheme.StyleColor
        public var track: UITheme.StyleColor
    }

    /// `UIActivityIndicatorView`.
    public struct ActivityIndicator: Sendable, Hashable, Codable {
        public var spinner: UITheme.Spinner
        public var mediumSize: CGFloat
        public var largeSize: CGFloat
        /// The ring's; spokes have a width that goes with their length.
        public var mediumStroke: CGFloat
        public var largeStroke: CGFloat
        public var color: UITheme.StyleColor
    }

    /// `UIPageControl`.
    public struct PageControl: Sendable, Hashable, Codable {
        public var dotSize: CGFloat
        public var spacing: CGFloat
        /// Before the first dot and after the last.
        public var padding: CGFloat
        public var height: CGFloat
        public var currentDot: UITheme.StateColor
        public var dot: UITheme.StateColor
        public var background: UITheme.StyleColor
        public var disabledOpacity: CGFloat
    }

    /// `UIRefreshControl`.
    public struct RefreshControl: Sendable, Hashable, Codable {
        public var spinner: UITheme.Spinner
        public var spinnerSize: CGFloat
        /// The ring's.
        public var stroke: CGFloat
        /// The disc behind the spinner. No size, no disc.
        public var containerSize: CGFloat
        public var containerShadow: UITheme.Shadow
        /// The room above the content while refreshing.
        public var height: CGFloat
        /// How far the content is pulled to refresh.
        public var threshold: CGFloat
        public var color: UITheme.StyleColor
        public var container: UITheme.StyleColor
    }
}

extension UITheme.Typography.Style {
    /// The font at this size, whatever the user's text size: bars keep their heights, as on iOS.
    package var _font: UIFont { .systemFont(ofSize: size, weight: weight) }
}

// MARK: - Theme files

extension UITheme.Shapes: _CodableThemePart {}
extension UITheme.StateColor: _CodableThemePart {}
extension UITheme.Shadow: _CodableThemePart {}
extension UITheme.StateLayer: _CodableThemePart {}
extension UITheme.Controls: _CodableThemePart {}
extension UITheme.Controls.Button: _CodableThemePart {}
extension UITheme.Controls.GlassSurface: _CodableThemePart {}
extension UITheme.Controls.ButtonSize: _CodableThemePart {}
extension UITheme.Controls.ButtonPalette: _CodableThemePart {}
extension UITheme.Controls.ButtonColors: _CodableThemePart {}
extension UITheme.Controls.ConnectedButtons: _CodableThemePart {}
extension UITheme.Controls.SegmentedControl: _CodableThemePart {}
extension UITheme.Controls.Stepper: _CodableThemePart {}
extension UITheme.Controls.TextField: _CodableThemePart {}
extension UITheme.Controls.Switch: _CodableThemePart {}
extension UITheme.Controls.Slider: _CodableThemePart {}
extension UITheme.Controls.Progress: _CodableThemePart {}
extension UITheme.Controls.ActivityIndicator: _CodableThemePart {}
extension UITheme.Controls.PageControl: _CodableThemePart {}
extension UITheme.Controls.RefreshControl: _CodableThemePart {}

/// A part of a theme whose keys in a file are its properties' names, with the values their types encode as. Parts in it
/// take changes themselves, so a file only has what differs.
protocol _CodableThemePart: _ThemePart, Codable {}

extension _CodableThemePart {
    mutating func apply(_ changes: _ThemeChanges) {
        let properties = Mirror(reflecting: self).children.reduce(into: [String: Any]()) { $0[$1.label ?? ""] = $1.value }
        changes.rejectKeys(except: properties.keys.sorted())
        guard let data = try? JSONEncoder().encode(self), var values = try? JSONDecoder().decode([String: _JSON].self, from: data) else { return }
        for key in changes.keys {
            guard let property = properties[key] else { continue }
            let value: _JSON?
            let nested = property is any _CodableThemePart && !changes.isString(key) ? changes.object(key) : nil
            let isOneColor = property is UITheme.StateColor && ["color", "light", "dark"].contains { nested?.contains($0) == true }
            if var part = property as? any _CodableThemePart, !changes.isString(key), !isOneColor {
                guard let nested else { continue }
                part.apply(nested)
                value = _JSON(encoding: part)
            } else if var style = property as? UITheme.Typography.Style {
                guard let nested = changes.object(key) else { continue }
                style.apply(nested)
                value = _JSON(encoding: style)
            } else if property is UITheme.StateColor {
                // One color for every state but disabled: `"thumb": "primary"`.
                let color = changes.value(key, UITheme.StyleColor.self, expected: "a color")
                value = color.flatMap { _JSON(encoding: UITheme.StateColor($0, disabled: (property as? UITheme.StateColor)?.disabled)) }
                if value == nil { continue }
            } else {
                value = changes.value(key, _JSON.self, expected: "a value")
            }
            var changed = values
            changed[key] = value
            guard let data = try? JSONEncoder().encode(changed), let part = try? JSONDecoder().decode(Self.self, from: data),
                  UITheme._hasSafeNumbers(part) else {
                changes.reject(key, "isn't a value that it can have")
                continue
            }
            (self, values) = (part, changed)
        }
    }
}

extension UITheme {
    /// Whether every length in a style can be drawn and every opacity is from 0 to 1. JSON can hold any number.
    static func _hasSafeNumbers(_ value: Any, upTo limit: CGFloat = 1000) -> Bool {
        if let number = value as? CGFloat { return number >= 0 && number <= limit }
        // These check their own.
        if value is Color || value is Typography.Style || value is Animation { return true }
        return Mirror(reflecting: value).children.allSatisfy { child in
            let isOpacity = value is StateLayer || child.label?.lowercased().hasSuffix("opacity") == true
            return _hasSafeNumbers(child.value, upTo: isOpacity ? 1 : 1000)
        }
    }
}

/// Any JSON value.
enum _JSON: Codable {
    case string(String), number(Double), bool(Bool), array([_JSON]), object([String: _JSON])

    init?(encoding value: some Encodable) {
        guard let data = try? JSONEncoder().encode(value), let json = try? JSONDecoder().decode(_JSON.self, from: data) else { return nil }
        self = json
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let value = try? container.decode(String.self) { self = .string(value) }
        else if let value = try? container.decode(Bool.self) { self = .bool(value) }
        else if let value = try? container.decode(Double.self) { self = .number(value) }
        else if let value = try? container.decode([_JSON].self) { self = .array(value) }
        else { self = .object(try container.decode([String: _JSON].self)) }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let value): try container.encode(value)
        case .number(let value): try container.encode(value)
        case .bool(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        }
    }
}

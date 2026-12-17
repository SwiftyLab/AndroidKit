import Foundation
import CoreGraphics

extension UITheme {
    /// The look of Material 3, in the device's own colors (Android 12 and later) or else Material's baseline colors.
    ///
    /// A copy with some colors changed still follows the device for the rest.
    public static let material = UITheme(Values(
        name: "Material",
        colors: Colors { role in
            let (light, dark) = materialBaseline[role] ?? (0, 0)
            return (.init(rgb: light, role: role), .init(rgb: dark, role: role))
        },
        typography: materialTypography,
        shapes: .material,
        controls: .material,
        motion: .material
    ))

    /// The look of Material 3 in colors made from a brand color, with Material's tonal-spot scheme. These colors are
    /// the same on every device. Of a dynamic color, the light appearance counts.
    ///
    /// The theme's `primary` has the brand color's hue, and the lightness and colorfulness Material gives it.
    public static func material(seed: UIColor) -> UITheme {
        let color = Color(seed).light
        func channel(_ value: CGFloat) -> UInt32 { UInt32((min(max(value, 0), 1) * 255).rounded()) }
        let source = channel(color.red) << 16 | channel(color.green) << 8 | channel(color.blue)
        let scheme = _TonalSpotScheme.colors(source: source)
        let hex = String(source, radix: 16, uppercase: true)
        return UITheme(Values(
            name: "Material #" + String(repeating: "0", count: 6 - hex.count) + hex,
            colors: Colors { role in
                let (light, dark) = scheme[role.name] ?? (0, 0)
                return (.init(rgb: light), .init(rgb: dark))
            },
            typography: materialTypography,
            shapes: .material,
            controls: .material,
        motion: .material
        ))
    }

    /// `.material` with another baseline: `colors`, and for the roles that aren't in it, Material's scheme for the color
    /// `seed`. It follows the device's colors as `.material` does.
    ///
    /// UIKit's backgrounds and labels take the roles `.material` gives them, except that dark grouped backgrounds are the
    /// surface, with surfaceContainer cards on it: the phone makers' own dark lists are cards on black.
    package static func _preset(name: String, seed: UInt32, colors: [Role: (light: UInt32, dark: UInt32)]) -> UITheme {
        let scheme = _TonalSpotScheme.colors(source: seed)
        func color(_ role: Role) -> (light: Color.Components, dark: Color.Components) {
            let (light, dark) = colors[role] ?? scheme[role.name] ?? (0, 0)
            return (.init(rgb: light, role: role), .init(rgb: dark, role: role))
        }
        var theme = UITheme(Values(name: name, colors: Colors(scheme: color), typography: materialTypography,
                                   shapes: .material, controls: .material, motion: .material))
        theme.colors.systemGroupedBackground.dark = color(.surface).dark
        theme.colors.systemGroupedBackground.elevatedDark = color(.surfaceContainerLow).dark
        theme.colors.secondarySystemGroupedBackground.dark = color(.surfaceContainer).dark
        theme.colors.secondarySystemGroupedBackground.elevatedDark = color(.surfaceContainerHigh).dark
        return theme
    }

    /// The baseline scheme's light and dark colors, from androidx material3's generated ColorLightTokens and
    /// ColorDarkTokens (version v0_210) and PaletteTokens (version 41.1.19). They have no shadow, which is black.
    private static let materialBaseline: [Role: (light: UInt32, dark: UInt32)] = [
        .primary: (0x6750A4, 0xD0BCFF),
        .onPrimary: (0xFFFFFF, 0x381E72),
        .primaryContainer: (0xEADDFF, 0x4F378B),
        .onPrimaryContainer: (0x21005D, 0xEADDFF),
        .secondary: (0x625B71, 0xCCC2DC),
        .onSecondary: (0xFFFFFF, 0x332D41),
        .secondaryContainer: (0xE8DEF8, 0x4A4458),
        .onSecondaryContainer: (0x1D192B, 0xE8DEF8),
        .tertiary: (0x7D5260, 0xEFB8C8),
        .onTertiary: (0xFFFFFF, 0x492532),
        .tertiaryContainer: (0xFFD8E4, 0x633B48),
        .onTertiaryContainer: (0x31111D, 0xFFD8E4),
        .error: (0xB3261E, 0xF2B8B5),
        .onError: (0xFFFFFF, 0x601410),
        .errorContainer: (0xF9DEDC, 0x8C1D18),
        .onErrorContainer: (0x410E0B, 0xF9DEDC),
        .background: (0xFEF7FF, 0x141218),
        .onBackground: (0x1D1B20, 0xE6E0E9),
        .surface: (0xFEF7FF, 0x141218),
        .onSurface: (0x1D1B20, 0xE6E0E9),
        .surfaceVariant: (0xE7E0EC, 0x49454F),
        .onSurfaceVariant: (0x49454F, 0xCAC4D0),
        .surfaceDim: (0xDED8E1, 0x141218),
        .surfaceBright: (0xFEF7FF, 0x3B383E),
        .surfaceContainerLowest: (0xFFFFFF, 0x0F0D13),
        .surfaceContainerLow: (0xF7F2FA, 0x1D1B20),
        .surfaceContainer: (0xF3EDF7, 0x211F26),
        .surfaceContainerHigh: (0xECE6F0, 0x2B2930),
        .surfaceContainerHighest: (0xE6E0E9, 0x36343B),
        .surfaceTint: (0x6750A4, 0xD0BCFF),
        .outline: (0x79747E, 0x938F99),
        .outlineVariant: (0xCAC4D0, 0x49454F),
        .inverseSurface: (0x322F35, 0xE6E0E9),
        .inverseOnSurface: (0xF5EFF7, 0x322F35),
        .inversePrimary: (0xD0BCFF, 0x6750A4),
        .scrim: (0x000000, 0x000000),
        .shadow: (0x000000, 0x000000),
    ]

    /// UIKit's text styles in Material's type scale, from androidx material3's generated TypeScaleTokens (version
    /// 41.1.19). Sizes keep UIKit's order, and styles that Material has no size between share one.
    ///
    ///     UIKit              iOS              Material
    ///     extraLargeTitle    36 bold          displaySmallEmphasized     36 medium
    ///     largeTitle         34               headlineLarge              32
    ///     extraLargeTitle2   28 bold          headlineMediumEmphasized   28 medium
    ///     title1             28               headlineMedium             28
    ///     title2             22               headlineSmall              24
    ///     title3             20               titleLarge                 22
    ///     headline           17 semibold      titleMedium                16 medium
    ///     body               17               bodyLarge                  16
    ///     callout            16               bodyLarge                  16
    ///     subheadline        15               bodyMedium                 14
    ///     footnote           13               bodySmall                  12
    ///     caption1           12               bodySmall                  12
    ///     caption2           11               labelSmall                 11 medium
    private static let materialTypography = Typography(styles: [
        .extraLargeTitle: .init(size: 36, weight: .medium),
        .extraLargeTitle2: .init(size: 28, weight: .medium),
        .largeTitle: .init(size: 32),
        .title1: .init(size: 28),
        .title2: .init(size: 24),
        .title3: .init(size: 22),
        .headline: .init(size: 16, weight: .medium),
        .body: .init(size: 16),
        .callout: .init(size: 16),
        .subheadline: .init(size: 14),
        .footnote: .init(size: 12),
        .caption1: .init(size: 12),
        .caption2: .init(size: 11, weight: .medium),
    ])
}

extension UITheme.Colors {
    /// Material's roles with the colors `scheme` gives them, and UIKit's semantic colors made from the roles:
    ///
    /// - Text: `label` is onSurface and `secondaryLabel` onSurfaceVariant, as is placeholder text in Material's text
    ///   fields. `tertiaryLabel` is outline, and `quaternaryLabel` is Material's disabled text.
    /// - Plain backgrounds go up from surface through the surface containers. Dark sheets start at
    ///   surfaceContainerLow, as Material's bottom sheets do.
    /// - Grouped backgrounds are a surfaceContainer with cards that are lighter than it in both appearances.
    /// - Fills are onSurface at the opacities of Material's states (dragged, disabled container, pressed, hovered), so
    ///   they show on every background.
    fileprivate init(scheme: (UITheme.Role) -> (light: UITheme.Color.Components, dark: UITheme.Color.Components)) {
        func role(_ role: UITheme.Role) -> UITheme.Color {
            let (light, dark) = scheme(role)
            return UITheme.Color(light: light, dark: dark)
        }
        func roles(light: UITheme.Role, dark: UITheme.Role, elevated: UITheme.Role? = nil) -> UITheme.Color {
            UITheme.Color(light: scheme(light).light, dark: scheme(dark).dark, elevatedDark: elevated.map { scheme($0).dark })
        }
        self.init(
            primary: role(.primary),
            link: role(.primary),
            label: role(.onSurface),
            secondaryLabel: role(.onSurfaceVariant),
            tertiaryLabel: role(.outline),
            quaternaryLabel: role(.onSurface).withAlphaComponent(0.38),
            placeholderText: role(.onSurfaceVariant),
            systemBackground: roles(light: .surface, dark: .surface, elevated: .surfaceContainerLow),
            secondarySystemBackground: roles(light: .surfaceContainer, dark: .surfaceContainer, elevated: .surfaceContainerHigh),
            tertiarySystemBackground: roles(light: .surfaceContainerHigh, dark: .surfaceContainerHigh, elevated: .surfaceContainerHighest),
            systemGroupedBackground: role(.surfaceContainer),
            secondarySystemGroupedBackground: roles(light: .surfaceContainerLowest, dark: .surfaceContainerHigh),
            tertiarySystemGroupedBackground: roles(light: .surfaceContainerHigh, dark: .surfaceContainerHighest),
            systemFill: role(.onSurface).withAlphaComponent(0.16),
            secondarySystemFill: role(.onSurface).withAlphaComponent(0.12),
            tertiarySystemFill: role(.onSurface).withAlphaComponent(0.1),
            quaternarySystemFill: role(.onSurface).withAlphaComponent(0.08),
            separator: role(.outlineVariant),
            opaqueSeparator: role(.outlineVariant),
            onPrimary: role(.onPrimary),
            primaryContainer: role(.primaryContainer),
            onPrimaryContainer: role(.onPrimaryContainer),
            secondary: role(.secondary),
            onSecondary: role(.onSecondary),
            secondaryContainer: role(.secondaryContainer),
            onSecondaryContainer: role(.onSecondaryContainer),
            tertiary: role(.tertiary),
            onTertiary: role(.onTertiary),
            tertiaryContainer: role(.tertiaryContainer),
            onTertiaryContainer: role(.onTertiaryContainer),
            error: role(.error),
            onError: role(.onError),
            errorContainer: role(.errorContainer),
            onErrorContainer: role(.onErrorContainer),
            background: role(.background),
            onBackground: role(.onBackground),
            surface: role(.surface),
            onSurface: role(.onSurface),
            surfaceVariant: role(.surfaceVariant),
            onSurfaceVariant: role(.onSurfaceVariant),
            surfaceDim: role(.surfaceDim),
            surfaceBright: role(.surfaceBright),
            surfaceContainerLowest: role(.surfaceContainerLowest),
            surfaceContainerLow: role(.surfaceContainerLow),
            surfaceContainer: role(.surfaceContainer),
            surfaceContainerHigh: role(.surfaceContainerHigh),
            surfaceContainerHighest: role(.surfaceContainerHighest),
            surfaceTint: role(.surfaceTint),
            outline: role(.outline),
            outlineVariant: role(.outlineVariant),
            inverseSurface: role(.inverseSurface),
            inverseOnSurface: role(.inverseOnSurface),
            inversePrimary: role(.inversePrimary),
            scrim: role(.scrim),
            shadow: role(.shadow)
        )
    }
}

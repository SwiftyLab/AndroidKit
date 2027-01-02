import Foundation
import CoreGraphics

extension UITheme {
    /// The look of iOS.
    public static let iOS = UITheme(Values(
        name: "iOS",
        colors: Colors(
            primary: Color((0, 122, 255, 1), (10, 132, 255, 1)),
            link: Color((0, 122, 255, 1), (9, 132, 255, 1)),
            label: Color((0, 0, 0, 1), (255, 255, 255, 1)),
            secondaryLabel: Color((60, 60, 67, 0.6), (235, 235, 245, 0.6)),
            tertiaryLabel: Color((60, 60, 67, 0.3), (235, 235, 245, 0.3)),
            quaternaryLabel: Color((60, 60, 67, 0.18), (235, 235, 245, 0.16)),
            placeholderText: Color((60, 60, 67, 0.3), (235, 235, 245, 0.3)),
            systemBackground: Color((255, 255, 255, 1), (0, 0, 0, 1), elevated: (28, 28, 30, 1)),
            secondarySystemBackground: Color((242, 242, 247, 1), (28, 28, 30, 1), elevated: (44, 44, 46, 1)),
            tertiarySystemBackground: Color((255, 255, 255, 1), (44, 44, 46, 1), elevated: (58, 58, 60, 1)),
            systemGroupedBackground: Color((242, 242, 247, 1), (0, 0, 0, 1), elevated: (28, 28, 30, 1)),
            secondarySystemGroupedBackground: Color((255, 255, 255, 1), (28, 28, 30, 1), elevated: (44, 44, 46, 1)),
            tertiarySystemGroupedBackground: Color((242, 242, 247, 1), (44, 44, 46, 1), elevated: (58, 58, 60, 1)),
            systemFill: Color((120, 120, 128, 0.2), (120, 120, 128, 0.36)),
            secondarySystemFill: Color((120, 120, 128, 0.16), (120, 120, 128, 0.32)),
            tertiarySystemFill: Color((118, 118, 128, 0.12), (118, 118, 128, 0.24)),
            quaternarySystemFill: Color((116, 116, 128, 0.08), (118, 118, 128, 0.18)),
            separator: Color((60, 60, 67, 0.29), (84, 84, 88, 0.6)),
            opaqueSeparator: Color((198, 198, 200, 1), (56, 56, 58, 1)),

            // Material's roles in iOS's colors: the semantic colors above, and the gray, indigo and red system colors.
            // Containers of a hue are the tinted button's background.
            onPrimary: Color((255, 255, 255, 1), (255, 255, 255, 1)),
            primaryContainer: Color((0, 122, 255, 0.15), (10, 132, 255, 0.15)),
            onPrimaryContainer: Color((0, 122, 255, 1), (10, 132, 255, 1)),
            secondary: Color((142, 142, 147, 1), (142, 142, 147, 1)),
            onSecondary: Color((255, 255, 255, 1), (255, 255, 255, 1)),
            secondaryContainer: Color((229, 229, 234, 1), (44, 44, 46, 1)),
            onSecondaryContainer: Color((0, 0, 0, 1), (255, 255, 255, 1)),
            tertiary: Color((88, 86, 214, 1), (94, 92, 230, 1)),
            onTertiary: Color((255, 255, 255, 1), (255, 255, 255, 1)),
            tertiaryContainer: Color((88, 86, 214, 0.15), (94, 92, 230, 0.15)),
            onTertiaryContainer: Color((88, 86, 214, 1), (94, 92, 230, 1)),
            error: Color((255, 59, 48, 1), (255, 69, 58, 1)),
            onError: Color((255, 255, 255, 1), (255, 255, 255, 1)),
            errorContainer: Color((255, 59, 48, 0.15), (255, 69, 58, 0.15)),
            onErrorContainer: Color((255, 59, 48, 1), (255, 69, 58, 1)),
            background: Color((255, 255, 255, 1), (0, 0, 0, 1), elevated: (28, 28, 30, 1)),
            onBackground: Color((0, 0, 0, 1), (255, 255, 255, 1)),
            surface: Color((255, 255, 255, 1), (0, 0, 0, 1), elevated: (28, 28, 30, 1)),
            onSurface: Color((0, 0, 0, 1), (255, 255, 255, 1)),
            surfaceVariant: Color((242, 242, 247, 1), (28, 28, 30, 1), elevated: (44, 44, 46, 1)),
            onSurfaceVariant: Color((60, 60, 67, 0.6), (235, 235, 245, 0.6)),
            surfaceDim: Color((229, 229, 234, 1), (0, 0, 0, 1)),
            surfaceBright: Color((255, 255, 255, 1), (58, 58, 60, 1)),
            surfaceContainerLowest: Color((255, 255, 255, 1), (0, 0, 0, 1)),
            surfaceContainerLow: Color((242, 242, 247, 1), (28, 28, 30, 1)),
            surfaceContainer: Color((242, 242, 247, 1), (28, 28, 30, 1)),
            surfaceContainerHigh: Color((229, 229, 234, 1), (44, 44, 46, 1)),
            surfaceContainerHighest: Color((209, 209, 214, 1), (58, 58, 60, 1)),
            surfaceTint: Color((0, 122, 255, 1), (10, 132, 255, 1)),
            outline: Color((199, 199, 204, 1), (72, 72, 74, 1)),
            outlineVariant: Color((60, 60, 67, 0.29), (84, 84, 88, 0.6)),
            inverseSurface: Color((28, 28, 30, 1), (242, 242, 247, 1)),
            inverseOnSurface: Color((255, 255, 255, 1), (0, 0, 0, 1)),
            inversePrimary: Color((10, 132, 255, 1), (0, 122, 255, 1)),
            scrim: Color((0, 0, 0, 1), (0, 0, 0, 1)),
            shadow: Color((0, 0, 0, 1), (0, 0, 0, 1))
        ),
        typography: Typography(styles: [
            .extraLargeTitle: .init(size: 36, weight: .bold),
            .extraLargeTitle2: .init(size: 28, weight: .bold),
            .largeTitle: .init(size: 34),
            .title1: .init(size: 28),
            .title2: .init(size: 22),
            .title3: .init(size: 20),
            .headline: .init(size: 17, weight: .semibold),
            .body: .init(size: 17),
            .callout: .init(size: 16),
            .subheadline: .init(size: 15),
            .footnote: .init(size: 13),
            .caption1: .init(size: 12),
            .caption2: .init(size: 11),
        ]),
        shapes: .iOS,
        controls: .iOS,
        motion: .iOS
    ))
}

extension UITheme {
    /// The look of iOS before iOS 26, which apps keep with `UIDesignRequiresCompatibility` in their Info.plist: bar
    /// items without glass and with the back title in a 44-point bar, a tab bar across the screen with gray items,
    /// sheets that reach the screen's edges and shrink the screen behind them back at full height, and segmented
    /// controls with rounded corners and dividers.
    public static let iOSCompatible: UITheme = {
        var theme = UITheme.iOS
        theme.name = "iOS Compatible"
        var controls = theme.controls
        controls.navigationBar.glass = nil
        controls.navigationBar.height = 44
        controls.navigationBar.showsBackTitle = true
        controls.navigationBar.backMargin = 8
        controls.tabBar.floating = nil
        controls.tabBar.icon = UITheme.StyleColor(UITheme.Color(.systemGray))
        controls.tabBar.content = UITheme.StyleColor(UITheme.Color(.systemGray))
        controls.sheet.floating = nil
        controls.sheet.corner = .radius(10)
        controls.sheet.shrinksPresenter = true
        controls.segmentedControl.trackCorner = .radius(8.91)
        controls.segmentedControl.selectionCorner = .radius(6.93)
        controls.segmentedControl.showsDividers = nil
        theme.controls = controls
        return theme
    }()
}

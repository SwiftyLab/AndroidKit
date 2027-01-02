import CoreGraphics

// The component styles of bars. Like the controls' (UITheme+Controls.swift), each bar reads its own with
// `traitCollection.theme._control(\.navigationBar)`.

extension UITheme.Controls {
    /// A bar's background where the app sets none.
    public struct BarBackground: Sendable, Hashable, Codable {
        public var color: UITheme.StyleColor
        /// The line between the bar and the content.
        public var hairline: UITheme.StyleColor
        /// Whether the bar has no background while the content's edge is at it. Otherwise it looks the same there.
        public var isClearAtScrollEdge: Bool
    }

    /// The bar button items of navigation bars and toolbars.
    public struct BarButtons: Sendable, Hashable, Codable {
        public var title: UITheme.Typography.Style
        /// Items with the `.prominent` style.
        public var prominentTitle: UITheme.Typography.Style
        /// Images and glyphs. A `tintColor` of the app's wins. Titles have the tint.
        public var icon: UITheme.StyleColor
        /// From the bar's sides to the first and last items' visible content, and the same in bars at least 400 points wide.
        public var margin: CGFloat
        public var wideMargin: CGFloat
        /// Between two items' visible content.
        public var spacing: CGFloat
        /// The touch area on each side of a title, and of an image.
        public var titlePadding: CGFloat
        public var imagePadding: CGFloat
        public var badge: Badge
    }

    /// The badge on a tab or bar button item.
    public struct Badge: Sendable, Hashable, Codable {
        public var height: CGFloat
        /// On each side of the text.
        public var padding: CGFloat
        /// A badge without text.
        public var dotSize: CGFloat
        public var title: UITheme.Typography.Style
        public var color: UITheme.StyleColor
        /// The text. On a color that the app sets it's white.
        public var content: UITheme.StyleColor
        /// How far the badge, and the dot, reach over the icon from its top trailing corner. Without them, the badge is
        /// where iOS has it.
        public var overlap: CGSize?
        public var dotOverlap: CGSize?
    }

    /// `UINavigationBar`.
    public struct NavigationBar: Sendable, Hashable, Codable {
        public enum TitleAlignment: String, Sendable, Hashable, Codable { case center, leading }
        public enum BackIndicator: String, Sendable, Hashable, Codable {
            /// iOS's.
            case chevron
            /// Material's.
            case arrow
        }
        public var background: BarBackground
        /// The height of the row with the title and buttons, and the same where the height is compact.
        public var height: CGFloat
        public var compactHeight: CGFloat
        /// Where the title is unless the app sets the item's `titleAlignment` or `titleView`.
        public var titleAlignment: TitleAlignment
        public var title: UITheme.Typography.Style
        public var titleLineHeight: CGFloat
        public var subtitle: UITheme.Typography.Style
        public var largeTitle: UITheme.Typography.Style
        public var largeSubtitle: UITheme.Typography.Style
        /// The large title's area below the row, and what a subtitle adds to it.
        public var largeTitleHeight: CGFloat
        public var largeSubtitleHeight: CGFloat
        /// Where the large title's line is in its area, and where the subtitle's is.
        public var largeTitleTop: CGFloat
        public var largeTitleLineHeight: CGFloat
        public var largeSubtitleTop: CGFloat
        public var backIndicator: BackIndicator
        /// Whether the back button has the previous item's title. A back title that the app sets always shows.
        public var showsBackTitle: Bool
        /// From the bar's side to the back button, which has `backPadding` around its content, and from there to the title.
        public var backMargin: CGFloat
        public var backPadding: CGFloat
        public var backSpacing: CGFloat
        /// The back button's image, and the images of leading items.
        public var leadingIcon: UITheme.StyleColor
        public var buttons: BarButtons
        /// The room for a search controller's search bar.
        public var searchHeight: CGFloat
        /// Bar button items and the back button in glass capsules, as on iOS 26. Without, they're plain.
        public var glass: GlassButtons? = nil
        /// Whether cancel items (`.cancel`) show the close icon, as a full-screen dialog's top app bar does. Without, they
        /// show their title. Glass bars always show the icon, as iOS 26 does.
        public var showsCancelAsClose: Bool = false
    }

    /// iOS 26's bar button items: the back button a circle with the chevron alone, image items side by side in one
    /// capsule, and each titled or prominent item in its own. The capsules sit at the top of the bar's row, which is
    /// `size` high; the rest of the row is below them.
    public struct GlassButtons: Sendable, Hashable, Codable {
        /// The capsules' height, and the narrowest one: a lone image item is a circle.
        public var size: CGFloat
        /// From the bar's sides to the first and last capsules.
        public var margin: CGFloat
        /// From a capsule's ends to the images in it, and to the titles.
        public var imageInset: CGFloat
        public var titleInset: CGFloat
        /// Between two images in one capsule, and between two capsules.
        public var imageSpacing: CGFloat
        public var spacing: CGFloat
        /// The touch area inside a capsule: it's this much shorter than the capsule, and at least this wide.
        public var touchInset: CGFloat
        public var minimumTouchWidth: CGFloat
        /// From the back button's circle to the title beside it.
        public var titleSpacing: CGFloat
        public var background: UITheme.StyleColor
        public var outline: UITheme.StyleColor
        public var shadow: UITheme.Shadow
        /// A prominent item's capsule is the tint, with its title in this color.
        public var prominentContent: UITheme.StyleColor
    }

    /// `UIToolbar`.
    public struct Toolbar: Sendable, Hashable, Codable {
        public var background: BarBackground
        public var height: CGFloat
        public var compactHeight: CGFloat
        public var buttons: BarButtons
    }

    /// `UITabBar`.
    public struct TabBar: Sendable, Hashable, Codable {
        public var background: BarBackground
        /// The height above the safe area with titles below the icons, with titles beside them, and the same where the
        /// height is compact.
        public var height: CGFloat
        public var inlineHeight: CGFloat
        public var compactHeight: CGFloat
        public var title: UITheme.Typography.Style
        public var inlineTitle: UITheme.Typography.Style
        /// The largest icon. Larger images are scaled down.
        public var iconSize: CGFloat
        public var compactIconSize: CGFloat
        public var icon: UITheme.StyleColor
        public var selectedIcon: UITheme.StyleColor
        public var content: UITheme.StyleColor
        public var selectedContent: UITheme.StyleColor
        /// The selected title beside its icon.
        public var selectedInlineContent: UITheme.StyleColor
        public var disabledOpacity: CGFloat
        /// The capsule behind the selected icon, or behind the icon and title where they're side by side.
        public var indicator: UITheme.StyleColor?
        public var indicatorSize: CGSize
        public var inlineIndicatorHeight: CGFloat
        public var inlineIndicatorPadding: CGFloat
        /// Between the indicator and the title below it.
        public var titleSpacing: CGFloat
        /// Between an icon and the title beside it.
        public var inlineTitleSpacing: CGFloat
        public var badge: Badge
        /// A capsule floating over the content, as on iOS 26. Without, the bar is as wide as the screen.
        public var floating: FloatingTabBar? = nil
    }

    /// iOS 26's tab bar: a capsule inset from the screen's sides and bottom, over the content, with a lens behind the
    /// selected item. Items are stacked (the icon above the title) in it.
    public struct FloatingTabBar: Sendable, Hashable, Codable {
        /// From the screen's sides to the capsule, and from its bottom edge.
        public var margin: CGFloat
        public var height: CGFloat
        /// From the capsule's edges to the items, which are as high as the capsule less two of these.
        public var padding: CGFloat
        /// The capsule's width for each item, unless the screen is narrower. Items reach this much past their share of
        /// it, into their neighbors'.
        public var itemWidth: CGFloat
        public var itemOverlap: CGFloat
        /// The icon's center and the title's top, from the item's top.
        public var iconCenter: CGFloat
        public var titleTop: CGFloat
        public var background: UITheme.StyleColor
        public var outline: UITheme.StyleColor
        public var shadow: UITheme.Shadow
        /// The lens behind the selected item.
        public var selection: UITheme.StyleColor
    }

    /// `UISearchBar` and `UISearchTextField`. The scope bar is like the theme's segmented control.
    public struct SearchBar: Sendable, Hashable, Codable {
        /// The bar's height without a prompt and scope bar.
        public var height: CGFloat
        public var fieldHeight: CGFloat
        public var corner: UITheme.Corner
        public var background: UITheme.StyleColor
        /// The size is the typed text's and the placeholder's.
        public var text: UITheme.Typography.Style
        public var iconSize: CGFloat
        public var searchIcon: UITheme.StyleColor
        /// The bookmark and results buttons.
        public var icon: UITheme.StyleColor
        /// From the search icon to the field's side and to the text.
        public var leadingPadding: CGFloat
        public var iconSpacing: CGFloat
        /// From the clear button or another button to the field's side.
        public var trailingPadding: CGFloat
        public var cancelTitle: UITheme.Typography.Style
        public var cancelSpacing: CGFloat
        /// What the scope bar adds to the bar's height, and the space above it.
        public var scopeHeight: CGFloat
        public var scopeSpacing: CGFloat
    }
}

extension UITheme.Controls.BarBackground: _CodableThemePart {}
extension UITheme.Controls.BarButtons: _CodableThemePart {}
extension UITheme.Controls.Badge: _CodableThemePart {}
extension UITheme.Controls.NavigationBar: _CodableThemePart {}
extension UITheme.Controls.Toolbar: _CodableThemePart {}
extension UITheme.Controls.TabBar: _CodableThemePart {}
extension UITheme.Controls.SearchBar: _CodableThemePart {}
extension UITheme.Controls.GlassButtons: _CodableThemePart {}
extension UITheme.Controls.FloatingTabBar: _CodableThemePart {}

// MARK: - iOS

extension UITheme.Controls {
    private static func fixed(_ color: UIColor) -> UITheme.StyleColor { .init(UITheme.Color(color)) }

    /// iOS's blur is a nearly opaque color here.
    private static let iOSBarBackground = BarBackground(
        color: .init(UITheme.Color(light: UIColor(red: 0.976, green: 0.976, blue: 0.976, alpha: 0.94),
                                   dark: UIColor(red: 0.11, green: 0.11, blue: 0.12, alpha: 0.94))),
        hairline: .init(UITheme.Color(light: UIColor(white: 0, alpha: 0.3), dark: UIColor(white: 1, alpha: 0.15))),
        isClearAtScrollEdge: true
    )
    private static let iOSBadge = Badge(height: 18, padding: 5, dotSize: 10, title: .init(size: 13), color: fixed(.systemRed), content: fixed(.white))
    private static let iOSBarButtons = BarButtons(
        title: .init(size: 17),
        prominentTitle: .init(size: 17, weight: .semibold),
        icon: .tint,
        margin: 16,
        wideMargin: 20,
        spacing: 16,
        titlePadding: 6,
        imagePadding: 10,
        badge: Badge(height: 18, padding: 5, dotSize: 10, title: .init(size: 13, weight: .semibold), color: fixed(.systemRed), content: fixed(.white))
    )

    /// iOS 26's glass, which blurs what's behind it, is a nearly opaque color here.
    private static let iOSGlass = UITheme.StyleColor(UITheme.Color(light: UIColor(red: 0.98, green: 0.98, blue: 0.98, alpha: 0.92),
                                                                   dark: UIColor(red: 0.13, green: 0.13, blue: 0.14, alpha: 0.92)))
    private static let iOSGlassOutline = UITheme.StyleColor(UITheme.Color(light: UIColor(white: 0, alpha: 0.08), dark: UIColor(white: 1, alpha: 0.14)))
    private static let iOSGlassShadow = UITheme.Shadow(opacity: 0.12, offset: 4, radius: 12)

    // Measured on iOS 26: the bar is 54 points high, with 44-point capsules at its top, 16 points from its sides.
    static let iOSGlassButtons = GlassButtons(
        size: 44,
        margin: 16,
        imageInset: 10,
        titleInset: 16,
        imageSpacing: 28,
        spacing: 12,
        touchInset: 4,
        minimumTouchWidth: 36,
        titleSpacing: 12,
        background: iOSGlass,
        outline: iOSGlassOutline,
        shadow: iOSGlassShadow,
        prominentContent: fixed(.white)
    )

    static let iOSNavigationBar = NavigationBar(
        background: iOSBarBackground,
        height: 54,
        compactHeight: 32,
        titleAlignment: .center,
        title: .init(size: 17, weight: .semibold),
        titleLineHeight: 21,
        subtitle: .init(size: 13),
        largeTitle: .init(size: 34, weight: .bold),
        largeSubtitle: .init(size: 15),
        largeTitleHeight: 52,
        largeSubtitleHeight: 20,
        largeTitleTop: 1,
        largeTitleLineHeight: 41,
        largeSubtitleTop: 40,
        backIndicator: .chevron,
        showsBackTitle: false,
        backMargin: 16,
        backPadding: 0,
        backSpacing: 14,
        leadingIcon: .tint,
        buttons: iOSBarButtons,
        searchHeight: 52,
        glass: iOSGlassButtons
    )

    static let iOSToolbar = Toolbar(background: iOSBarBackground, height: 44, compactHeight: 32, buttons: iOSBarButtons)

    static let iOSTabBar = TabBar(
        background: iOSBarBackground,
        height: 49,
        inlineHeight: 50,
        compactHeight: 32,
        title: .init(size: 10, weight: .medium),
        inlineTitle: .init(size: 13, weight: .medium),
        iconSize: 30,
        compactIconSize: 22,
        icon: .init(\.label),
        selectedIcon: .tint,
        content: .init(\.label),
        selectedContent: .tint,
        selectedInlineContent: .tint,
        disabledOpacity: 0.4,
        indicator: nil,
        indicatorSize: .zero,
        inlineIndicatorHeight: 0,
        inlineIndicatorPadding: 8,
        titleSpacing: 2,
        inlineTitleSpacing: 6,
        badge: iOSBadge,
        // Measured on iOS 26: a capsule 21 points from the screen's sides and bottom, and items 4 points inside it.
        floating: FloatingTabBar(
            margin: 21,
            height: 62,
            padding: 4,
            itemWidth: 100,
            itemOverlap: 10,
            iconCenter: 20,
            titleTop: 35,
            background: iOSGlass,
            outline: iOSGlassOutline,
            shadow: iOSGlassShadow,
            selection: .init(UITheme.Color(light: UIColor(white: 0, alpha: 0.07), dark: UIColor(white: 1, alpha: 0.12)))
        )
    )

    static let iOSSearchBar = SearchBar(
        height: 56,
        fieldHeight: 36,
        corner: .radius(10),
        background: .init(\.tertiarySystemFill),
        text: .init(size: 17),
        iconSize: 20,
        searchIcon: .init(\.secondaryLabel),
        icon: .init(\.secondaryLabel),
        leadingPadding: 8,
        iconSpacing: 6,
        trailingPadding: 6,
        cancelTitle: .init(size: 17),
        cancelSpacing: 8,
        scopeHeight: 44,
        scopeSpacing: 6
    )
}

// MARK: - Material

// Values are from the same token files as UITheme+MaterialControls.swift, version 41.1.19, unless a comment names another
// source.

extension UITheme.Controls {
    /// TypeScaleTokens: LabelLarge, LabelLargeEmphasized, LabelMedium and LabelSmall.
    private static let labelLarge = UITheme.Typography.Style(size: 14, weight: .medium)
    private static let labelLargeEmphasized = UITheme.Typography.Style(size: 14, weight: .bold)
    private static let labelMedium = UITheme.Typography.Style(size: 12, weight: .medium)
    private static let labelSmall = UITheme.Typography.Style(size: 11, weight: .medium)

    /// Material's bars have no line: their color sets them apart.
    private static let noHairline = UITheme.StyleColor(\.outlineVariant, opacity: 0)
    /// BadgeTokens, with the text's padding and the offsets of Badge.kt.
    private static let materialBadge = Badge(
        height: 16, padding: 4, dotSize: 6, title: labelSmall, color: .init(\.error), content: .init(\.onError),
        overlap: CGSize(width: 12, height: 14), dotOverlap: CGSize(width: 6, height: 6)
    )
    /// Icons of 24 points in touch targets of 48, side by side. A text button has the same padding
    /// (TextButtonHorizontalPadding in Button.kt).
    private static let materialBarButtons = BarButtons(
        title: labelLarge,
        prominentTitle: labelLargeEmphasized,
        icon: .init(\.onSurfaceVariant), // AppBarTokens' TrailingIconColor
        margin: 16, // LeadingSpace and TrailingSpace, 4, and the padding
        wideMargin: 16,
        spacing: 24, // IconButtonSpace, 0, and two paddings
        titlePadding: 12,
        imagePadding: 12,
        badge: materialBadge
    )

    /// AppBarTokens and AppBarSmallTokens, and AppBarMediumFlexibleTokens for large titles, whose 112 points are the
    /// nearest to UIKit's 96.
    static let materialNavigationBar = NavigationBar(
        background: BarBackground(
            color: .init(\.surfaceContainer), // OnScrollContainerColor
            hairline: noHairline,
            // ContainerColor is surface, which is what screens have behind the bar. Clear, it's also right over grouped
            // lists and the app's own backgrounds.
            isClearAtScrollEdge: true
        ),
        height: 64,
        // Material's bars are as high in every window. On a phone held sideways this one is as high as a touch target.
        compactHeight: 48,
        titleAlignment: .leading,
        title: .init(size: 22), // TitleLarge, with its line height
        titleLineHeight: 28,
        subtitle: labelMedium,
        largeTitle: .init(size: 28), // HeadlineMedium, with its line height
        largeSubtitle: labelLarge,
        // ContainerHeight is 112 and LargeContainerHeight, with a subtitle, 136, both with the row of 64.
        largeTitleHeight: 48,
        largeSubtitleHeight: 24,
        // MediumTitleBottomPadding in AppBar.kt asks for 24 points below the baseline, which leaves none above the line.
        largeTitleTop: 0,
        largeTitleLineHeight: 36,
        largeSubtitleTop: 36,
        backIndicator: .arrow,
        showsBackTitle: false,
        backMargin: 4, // LeadingSpace
        backPadding: 12,
        backSpacing: 4, // TopAppBarHorizontalPadding in AppBar.kt
        leadingIcon: .init(\.onSurface), // LeadingIconColor
        buttons: materialBarButtons,
        searchHeight: 64,
        // A full-screen dialog's top app bar closes with an icon (FullScreenDialog in the Material 3 guidelines).
        showsCancelAsClose: true
    )

    /// DockedToolbarTokens, with BottomAppBarTokens' ContainerColor.
    static let materialToolbar = Toolbar(
        background: BarBackground(color: .init(\.surfaceContainer), hairline: noHairline, isClearAtScrollEdge: false),
        height: 64,
        compactHeight: 48, // as the navigation bar's
        buttons: {
            var buttons = materialBarButtons
            buttons.margin = 28 // ContainerLeadingSpace, 16, and the padding
            buttons.wideMargin = 28
            buttons.spacing = 28 // ContainerMinSpacing, 4, and two paddings
            return buttons
        }()
    )

    /// NavigationBarTokens, with NavigationBarVerticalItemTokens where titles are below the icons and
    /// NavigationBarHorizontalItemTokens where they're beside them.
    static let materialTabBar = TabBar(
        background: BarBackground(color: .init(\.surfaceContainer), hairline: noHairline, isClearAtScrollEdge: false),
        height: 64,
        inlineHeight: 64,
        compactHeight: 48, // as the navigation bar's
        title: labelMedium,
        inlineTitle: labelMedium,
        iconSize: 24,
        compactIconSize: 24,
        icon: .init(\.onSurfaceVariant),
        selectedIcon: .init(\.onSecondaryContainer),
        content: .init(\.onSurfaceVariant),
        selectedContent: .init(\.secondary),
        selectedInlineContent: .init(\.onSecondaryContainer), // ShortNavigationBar.kt
        disabledOpacity: 0.38, // DisabledAlpha in ColorScheme.kt
        indicator: .init(\.secondaryContainer),
        indicatorSize: CGSize(width: 56, height: 32),
        inlineIndicatorHeight: 40,
        inlineIndicatorPadding: 16,
        titleSpacing: 4, // TopIconIndicatorToLabelPadding in ShortNavigationBar.kt
        inlineTitleSpacing: 4, // ItemActiveIndicatorIconLabelSpace
        badge: materialBadge
    )

    /// SearchBarTokens.
    static let materialSearchBar = SearchBar(
        height: 64, // with AppBarWithSearchVerticalPadding, 4, of SearchBar.kt above and below
        fieldHeight: 56,
        corner: .full,
        background: .init(\.surfaceContainerHigh),
        text: .init(size: 16), // BodyLarge
        iconSize: 24,
        searchIcon: .init(\.onSurface),
        icon: .init(\.onSurfaceVariant),
        leadingPadding: 16,
        iconSpacing: 16,
        trailingPadding: 16,
        cancelTitle: labelLarge,
        cancelSpacing: 16, // the text button's padding, and 4 as below the field
        scopeHeight: 52, // a segmented control, 40, between the spacing and 4 points below
        scopeSpacing: 8 // SearchBarVerticalPadding in SearchBar.kt
    )
}

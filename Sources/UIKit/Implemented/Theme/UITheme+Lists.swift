import CoreGraphics

// The component style of tables and list collection views. Rows read it through `_ListLook` (Lists/ListLook.swift), which
// has it worked out once for each theme.

extension UITheme.Controls {
    /// `UITableView`, list layouts (`UICollectionLayoutListConfiguration`) and the configurations of their cells.
    public struct List: Sendable, Hashable, Codable {
        public enum Glyphs: String, Sendable, Hashable, Codable {
            /// Drawn after iOS's.
            case symbols
            /// Material's icons, 24 points.
            case icons
        }

        /// The smallest heights of self-sizing rows: with one line of text, with a second line below it, and with three or
        /// more. Cells laid out with the app's own constraints are as high as those say.
        public var height: CGFloat
        public var twoLineHeight: CGFloat
        public var threeLineHeight: CGFloat
        /// The measurements inside rows. Without it, they're iOS's.
        public var content: ListContent?
        /// Section headers. Without it, they're iOS's: uppercase in grouped lists.
        public var header: ListHeader?
        /// The corners of an inset grouped section.
        public var groupCorner: UITheme.Corner
        /// Makes each row of a grouped section a container of its own. Without it, they're joined.
        public var segments: ListSegments?
        /// Whether there are lines between rows that the app hasn't asked for. Lines take the place of the segments' gaps.
        public var showsSeparators: Bool
        /// No thickness for a line of one pixel.
        public var separatorThickness: CGFloat
        /// Highlighted, selected and dragged rows. Without it, they're gray, as on iOS.
        public var selection: ListSelection?
        /// Rows of sidebars. Without it, they're iOS's: the selected one is filled with the tint.
        public var sidebar: ListSidebar?
        public var glyphs: Glyphs
        /// Disclosure indicators, pop-up menu arrows and the boxes or circles of rows that aren't selected.
        public var accessory: UITheme.StyleColor
        public var checkmark: UITheme.StyleColor
        public var detail: UITheme.StyleColor
        public var delete: UITheme.StyleColor
        public var insert: UITheme.StyleColor
        public var reorder: UITheme.StyleColor
        public var swipeTitle: UITheme.Typography.Style
        /// Swipe actions, where the app sets no `backgroundColor`. On one that it sets, the text is white.
        public var swipeAction: UITheme.StyleColor
        public var swipeContent: UITheme.StyleColor
        public var swipeDestructive: UITheme.StyleColor
        public var swipeDestructiveContent: UITheme.StyleColor
    }

    public struct ListContent: Sendable, Hashable, Codable {
        /// UIKit's text styles, which have the theme's sizes and weights.
        public enum TextStyle: String, Sendable, Hashable, Codable { case body, subheadline, footnote, caption1, caption2 }
        public var verticalPadding: CGFloat
        /// Between the text and the secondary text below it.
        public var textSpacing: CGFloat
        /// Between the image and the text, and between the text and an accessory.
        public var imageSpacing: CGFloat
        public var accessorySpacing: CGFloat
        /// Template images. A tint of the app's, on the image or anything it's in, wins.
        public var icon: UITheme.StyleColor
        /// The secondary text at the row's trailing side.
        public var valueText: TextStyle
    }

    public struct ListHeader: Sendable, Hashable, Codable {
        /// It follows the text size.
        public var title: UITheme.Typography.Style
        public var plainColor: UITheme.StyleColor
        public var groupedColor: UITheme.StyleColor
        /// Below the title, in grouped lists.
        public var bottomPadding: CGFloat
    }

    public struct ListSegments: Sendable, Hashable, Codable {
        public var gap: CGFloat
        /// The corners beside other rows of an inset grouped section, and all corners of its highlighted, selected or
        /// dragged rows.
        public var corner: UITheme.Corner
        public var activeCorner: UITheme.Corner
    }

    public struct ListSelection: Sendable, Hashable, Codable {
        public var container: UITheme.StyleColor
        public var content: UITheme.StyleColor
        public var dragged: UITheme.StyleColor
        public var draggedContent: UITheme.StyleColor
        /// The state layer over highlighted and focused rows, at the theme's `stateLayer` opacities.
        public var layer: UITheme.StyleColor
    }

    public struct ListSidebar: Sendable, Hashable, Codable {
        public var corner: UITheme.Corner
        public var title: UITheme.Typography.Style
        public var content: UITheme.StyleColor
        public var selection: UITheme.StyleColor
        public var selectedContent: UITheme.StyleColor
    }
}

extension UITheme.Controls.List: _CodableThemePart {}
extension UITheme.Controls.ListContent: _CodableThemePart {}
extension UITheme.Controls.ListHeader: _CodableThemePart {}
extension UITheme.Controls.ListSegments: _CodableThemePart {}
extension UITheme.Controls.ListSelection: _CodableThemePart {}
extension UITheme.Controls.ListSidebar: _CodableThemePart {}

// MARK: - iOS

extension UITheme.Controls {
    private static func fixed(_ color: UIColor) -> UITheme.StyleColor { .init(UITheme.Color(color)) }

    static let iOSList = List(
        height: 44,
        twoLineHeight: 44,
        threeLineHeight: 44,
        content: nil,
        header: nil,
        groupCorner: .radius(10),
        segments: nil,
        showsSeparators: true,
        separatorThickness: 0,
        selection: nil,
        sidebar: nil,
        glyphs: .symbols,
        accessory: .init(\.tertiaryLabel),
        checkmark: .tint,
        detail: .tint,
        delete: fixed(.systemRed),
        insert: fixed(.systemGreen),
        reorder: fixed(.systemGray2),
        swipeTitle: .init(size: 15, weight: .medium),
        swipeAction: fixed(.systemGray),
        swipeContent: fixed(.white),
        swipeDestructive: fixed(.systemRed),
        swipeDestructiveContent: fixed(.white)
    )
}

// MARK: - Material

// Values are from the same token files as UITheme+MaterialControls.swift, version 41.1.19, unless a comment names another
// source.

extension UITheme.Controls {
    /// ListTokens. Grouped sections are Material's segmented lists (SegmentedListItem in ListItem.kt) and plain ones its
    /// standard lists. Neither has dividers by default: a gap or the rows' own space sets rows apart.
    static let materialList = List(
        height: 56,
        twoLineHeight: 72,
        threeLineHeight: 88,
        content: ListContent(
            verticalPadding: 10, // ItemTopSpace and ItemBottomSpace
            // Material's lines of 24 and 20 points have this room around text that UIKit's labels don't have.
            textSpacing: 4,
            imageSpacing: 12, // ItemBetweenSpace
            accessorySpacing: 12,
            icon: .init(\.onSurfaceVariant),
            valueText: .caption2 // ItemTrailingSupportingTextFont is LabelSmall
        ),
        // Material's lists have no headers of their own. These are like the headlines of NavigationDrawerTokens (version
        // v0_210), TitleSmall in onSurfaceVariant, and in primary over groups, as in Android's settings.
        header: ListHeader(title: .init(size: 14, weight: .medium), plainColor: .init(\.onSurfaceVariant), groupedColor: .init(\.primary), bottomPadding: 8),
        groupCorner: .large, // ContainerShape
        segments: ListSegments(gap: 2, corner: .extraSmall, activeCorner: .large), // SegmentedGap and the expressive shapes
        showsSeparators: false,
        separatorThickness: 1, // DividerTokens
        selection: ListSelection(
            container: .init(\.secondaryContainer),
            content: .init(\.onSecondaryContainer),
            dragged: .init(\.tertiaryContainer), // ReorderListTokens
            draggedContent: .init(\.onTertiaryContainer),
            layer: .init(\.onSurface)
        ),
        // NavigationDrawerTokens, version v0_210.
        sidebar: ListSidebar(corner: .full, title: .init(size: 14, weight: .medium), content: .init(\.onSurfaceVariant),
                         selection: .init(\.secondaryContainer), selectedContent: .init(\.onSecondaryContainer)),
        glyphs: .icons,
        accessory: .init(\.onSurfaceVariant), // ItemTrailingIconColor
        checkmark: .tint, // as CheckboxTokens' SelectedContainerColor
        detail: .init(\.onSurfaceVariant),
        delete: .init(\.error),
        insert: .tint,
        reorder: .init(\.onSurfaceVariant),
        // Material has no buttons behind rows: these are button colors, with the error ones where an action is destructive.
        swipeTitle: .init(size: 14, weight: .medium), // LabelLarge
        swipeAction: .init(\.secondary),
        swipeContent: .init(\.onSecondary),
        swipeDestructive: .init(\.error),
        swipeDestructiveContent: .init(\.onError)
    )
}

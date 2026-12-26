import CoreGraphics

// The component styles of what's shown over the content: alerts, menus, sheets, popovers and pickers. Like the controls'
// (UITheme+Controls.swift), each component reads its own with `traitCollection.theme._control(\.alert)`.

extension UITheme.Controls {
    /// What dims the content below alerts and sheets.
    public struct Scrim: Sendable, Hashable, Codable {
        public var color: UITheme.StyleColor
        public var opacity: CGFloat
        /// Below the centered card that a sheet is in regular widths.
        public var cardOpacity: CGFloat
    }

    /// `UIAlertController` with the `.alert` style.
    public struct Alert: Sendable, Hashable, Codable {
        /// The box is as wide as its content between these.
        public var minimumWidth: CGFloat
        public var maximumWidth: CGFloat
        public var corner: UITheme.Corner
        public var background: UITheme.StyleColor
        /// Material's arrangement. Without it, texts are centered and the actions are iOS's rows with lines between them.
        public var dialog: AlertDialog?
    }

    /// Texts at the leading side, and text buttons at the trailing one. The buttons are the theme's own.
    public struct AlertDialog: Sendable, Hashable, Codable {
        public var padding: CGFloat
        /// The texts' sizes follow the text size.
        public var title: UITheme.Typography.Style
        public var titleColor: UITheme.StyleColor
        public var titleSpacing: CGFloat
        public var message: UITheme.Typography.Style
        public var messageColor: UITheme.StyleColor
        /// Between the texts or fields and the actions.
        public var contentSpacing: CGFloat
        /// Between text fields.
        public var fieldSpacing: CGFloat
        /// A field's smallest width.
        public var fieldWidth: CGFloat
        public var actionHeight: CGFloat
        public var actionSpacing: CGFloat
        /// The title of the `preferredAction`. The others have the text button's.
        public var preferredAction: UITheme.Typography.Style
        public var destructive: UITheme.StyleColor
    }

    /// `UIAlertController` with the `.actionSheet` style.
    public struct ActionSheet: Sendable, Hashable, Codable {
        public var maximumWidth: CGFloat
        public var corner: UITheme.Corner
        public var background: UITheme.StyleColor
        /// The group of the cancel action, where it has its own.
        public var cancelBackground: UITheme.StyleColor
        public var rowHeight: CGFloat
        /// Material's arrangement. Without it, the actions are centered in two groups that float above the screen's edge.
        public var list: ActionList?
    }

    /// A sheet from the screen's bottom edge, with a drag handle and the actions as a list, cancel last.
    public struct ActionList: Sendable, Hashable, Codable {
        /// At the sides of the texts and actions.
        public var padding: CGFloat
        /// The room for the handle, which looks like `sheet.grabber`.
        public var handleHeight: CGFloat
        /// The texts' sizes follow the text size.
        public var title: UITheme.Typography.Style
        public var titleColor: UITheme.StyleColor
        public var message: UITheme.Typography.Style
        public var messageColor: UITheme.StyleColor
        public var action: UITheme.Typography.Style
        public var actionColor: UITheme.StyleColor
        public var destructive: UITheme.StyleColor
        public var disabledOpacity: CGFloat
    }

    /// The menus of buttons, bar button items and context menu interactions.
    public struct Menu: Sendable, Hashable, Codable {
        public enum Images: String, Sendable, Hashable, Codable {
            /// iOS's: images after the title, and checkmarks before it.
            case trailing
            /// Material's: images before the title, and checkmarks there too in groups without images.
            case leading
        }
        /// The menu is as wide as its content between these.
        public var minimumWidth: CGFloat
        public var maximumWidth: CGFloat
        public var corner: UITheme.Corner
        public var background: UITheme.StyleColor
        public var shadow: UITheme.Shadow
        /// Behind a context menu's preview.
        public var backdrop: UITheme.StyleColor
        public var rowHeight: CGFloat
        /// At the sides of rows, and above the first and below the last one.
        public var padding: CGFloat
        public var verticalPadding: CGFloat
        public var images: Images
        public var imageSize: CGFloat
        public var imageSpacing: CGFloat
        public var title: UITheme.Typography.Style
        public var subtitle: UITheme.Typography.Style
        public var header: UITheme.Typography.Style
        /// The row of an open submenu, which closes it.
        public var submenuHeader: UITheme.Typography.Style
        public var submenuHeaderBackground: UITheme.StyleColor
        public var content: UITheme.StyleColor
        public var secondaryContent: UITheme.StyleColor
        /// Images, checkmarks and the arrows of submenus.
        public var icon: UITheme.StyleColor
        public var submenuIcon: UITheme.StyleColor
        public var disabledContent: UITheme.StyleColor
        public var destructive: UITheme.StyleColor
        /// Over a touched row.
        public var highlight: UITheme.StyleColor
        /// The line between rows. Without a color there's none.
        public var separator: UITheme.StyleColor?
        /// What's between groups: iOS's band, or a line with room around it.
        public var groupGap: CGFloat
        public var groupBand: UITheme.StyleColor?
        public var groupLine: UITheme.StyleColor?
    }

    /// The bar of edit menus (`UIEditMenuInteraction` and text selections).
    public struct EditMenu: Sendable, Hashable, Codable {
        public var height: CGFloat
        public var corner: UITheme.Corner
        public var background: UITheme.StyleColor
        public var shadow: UITheme.Shadow
        public var title: UITheme.Typography.Style
        /// On each side of a title.
        public var padding: CGFloat
        public var minimumItemWidth: CGFloat
        public var content: UITheme.StyleColor
        public var disabledContent: UITheme.StyleColor
        public var destructive: UITheme.StyleColor
        public var highlight: UITheme.StyleColor
        public var separator: UITheme.StyleColor?
        /// The arrow that points at what the menu is for.
        public var showsArrow: Bool
    }

    /// Page and form sheets.
    public struct Sheet: Sendable, Hashable, Codable {
        /// Unless the app sets `preferredCornerRadius`.
        public var corner: UITheme.Corner
        public var cardCorner: UITheme.Corner
        /// Behind the presented view, where that's see-through.
        public var background: UITheme.StyleColor?
        /// Its offset is upward.
        public var shadow: UITheme.Shadow
        public var grabber: UITheme.StyleColor
        public var grabberSize: CGSize
        public var grabberTop: CGFloat
        /// Whether a full-height sheet makes the screen behind it a smaller card. A sheet under another sheet recedes
        /// either way.
        public var shrinksPresenter: Bool
        /// Sheets below full height float inside the screen's edges, as on iOS 26. Without, they reach the edges.
        public var floating: FloatingSheet? = nil
    }

    /// iOS 26's sheets: below full height, a sheet is inset from the screen's sides and bottom, rounded at all four corners,
    /// and drawn scaled down: its content is laid out as at the screen's edges (the full width, the detent's height plus
    /// the bottom safe area, which it keeps), then scaled to fit inside the margins.
    public struct FloatingSheet: Sendable, Hashable, Codable {
        /// From the screen's sides and bottom.
        public var margin: CGFloat
        /// The `.medium()` detent's share of the full height.
        public var mediumFraction: CGFloat
        /// Between the top safe area and a full-height sheet.
        public var largeTopSpacing: CGFloat
    }

    /// Popovers, which keep the background the app gives them or their content.
    public struct Popover: Sendable, Hashable, Codable {
        public var corner: UITheme.Corner
        public var background: UITheme.StyleColor
        public var shadow: UITheme.Shadow
        public var showsArrow: Bool
        /// Between the popover and what it's for where there's no arrow.
        public var spacing: CGFloat
    }

    /// `UIPickerView`'s and the wheels of `UIDatePicker`.
    public struct Picker: Sendable, Hashable, Codable {
        /// The band behind the selected rows.
        public var band: UITheme.StyleColor
        public var bandCorner: UITheme.Corner
        public var title: UITheme.Typography.Style
        public var content: UITheme.StyleColor
        public var disabledContent: UITheme.StyleColor
    }

    /// `UICalendarView` and the inline `UIDatePicker`.
    public struct Calendar: Sendable, Hashable, Codable {
        public enum Weekdays: String, Sendable, Hashable, Codable {
            /// "MON".
            case short
            /// "M".
            case narrow
        }
        public var weekdays: Weekdays
        public var weekday: UITheme.Typography.Style
        public var weekdayColor: UITheme.StyleColor
        public var day: UITheme.Typography.Style
        public var dayColor: UITheme.StyleColor
        public var disabledDayColor: UITheme.StyleColor
        /// The circle of the selected day.
        public var daySize: CGFloat
        public var selection: UITheme.StyleColor
        public var selectedDay: UITheme.StyleColor
        public var selectedDayTitle: UITheme.Typography.Style
        public var today: UITheme.StyleColor
        public var todayTitle: UITheme.Typography.Style
        public var todayOutlineWidth: CGFloat
        /// The selected day where it's today.
        public var selectionToday: UITheme.StyleColor
        public var selectedToday: UITheme.StyleColor
        /// The band behind a selected week.
        public var week: UITheme.StyleColor
        public var weekCorner: UITheme.Corner
        public var month: UITheme.Typography.Style
        public var monthColor: UITheme.StyleColor
        public var openMonthColor: UITheme.StyleColor
        /// The arrows beside the month and for the previous and next ones.
        public var monthArrow: UITheme.StyleColor
        public var arrow: UITheme.StyleColor
        /// Whether the arrow beside the month points down before the month and year wheels open.
        public var monthArrowPointsDown: Bool
    }

    /// The compact `UIDatePicker`: its buttons, and the card that they open.
    public struct CompactDatePicker: Sendable, Hashable, Codable {
        public var height: CGFloat
        public var corner: UITheme.Corner
        public var padding: CGFloat
        public var background: UITheme.StyleColor
        public var outlineWidth: CGFloat
        public var outline: UITheme.StyleColor
        public var title: UITheme.Typography.Style
        public var content: UITheme.StyleColor
        /// While its card is open.
        public var openContent: UITheme.StyleColor
        public var cardCorner: UITheme.Corner
        public var cardBackground: UITheme.StyleColor
        public var cardShadow: UITheme.Shadow
        public var backdrop: UITheme.StyleColor
    }

    /// The tokens in a `UISearchTextField`. The app's `tokenBackgroundColor` wins.
    public struct SearchToken: Sendable, Hashable, Codable {
        public var height: CGFloat
        public var corner: UITheme.Corner
        public var padding: CGFloat
        public var iconSize: CGFloat
        public var iconSpacing: CGFloat
        public var title: UITheme.Typography.Style
        public var background: UITheme.StyleColor
        public var content: UITheme.StyleColor
        public var icon: UITheme.StyleColor
        public var outlineWidth: CGFloat
        public var outline: UITheme.StyleColor
        /// The token that the next Delete removes.
        public var selectedBackground: UITheme.StyleColor
        public var selectedContent: UITheme.StyleColor
        public var selectedIcon: UITheme.StyleColor
    }
}

extension UITheme.Controls.Scrim: _CodableThemePart {}
extension UITheme.Controls.Alert: _CodableThemePart {}
extension UITheme.Controls.AlertDialog: _CodableThemePart {}
extension UITheme.Controls.ActionSheet: _CodableThemePart {}
extension UITheme.Controls.ActionList: _CodableThemePart {}
extension UITheme.Controls.Menu: _CodableThemePart {}
extension UITheme.Controls.EditMenu: _CodableThemePart {}
extension UITheme.Controls.Sheet: _CodableThemePart {}
extension UITheme.Controls.FloatingSheet: _CodableThemePart {}
extension UITheme.Controls.Popover: _CodableThemePart {}
extension UITheme.Controls.Picker: _CodableThemePart {}
extension UITheme.Controls.Calendar: _CodableThemePart {}
extension UITheme.Controls.CompactDatePicker: _CodableThemePart {}
extension UITheme.Controls.SearchToken: _CodableThemePart {}

extension UITheme.Typography.Style {
    /// The font at the user's text size.
    var _scaledFont: UIFont { UIFontMetrics.default.scaledFont(for: _font) }
}

// MARK: - iOS

extension UITheme.Controls {
    private typealias RGBA = (Int, Int, Int, CGFloat)
    private static func fixed(_ light: RGBA, _ dark: RGBA) -> UITheme.StyleColor { .init(UITheme.Color(light, dark)) }
    private static let red = UITheme.StyleColor(UITheme.Color(.systemRed))

    static let iOSScrim = Scrim(color: .init(UITheme.Color(.black)), opacity: 0.2, cardOpacity: 0.3)

    /// iOS's blurred materials are flat colors here.
    static let iOSAlert = Alert(minimumWidth: 270, maximumWidth: 270, corner: .radius(14), background: fixed((242, 242, 242, 1), (37, 37, 39, 1)), dialog: nil)
    static let iOSActionSheet = ActionSheet(
        maximumWidth: 414, corner: .radius(13), background: fixed((242, 242, 242, 1), (37, 37, 39, 1)),
        cancelBackground: fixed((255, 255, 255, 1), (44, 44, 46, 1)), rowHeight: 57, list: nil
    )

    static let iOSMenu = Menu(
        minimumWidth: 250,
        maximumWidth: 250,
        corner: .radius(13),
        background: fixed((246, 246, 246, 1), (37, 37, 39, 1)),
        shadow: .init(opacity: 0.16, offset: 10, radius: 28),
        // iOS blurs what's behind a context menu. Here it's only dimmed.
        backdrop: fixed((0, 0, 0, 0.18), (0, 0, 0, 0.42)),
        rowHeight: 44,
        padding: 16,
        verticalPadding: 0,
        images: .trailing,
        imageSize: 20,
        imageSpacing: 10,
        title: .init(size: 17),
        subtitle: .init(size: 15),
        header: .init(size: 13),
        submenuHeader: .init(size: 17, weight: .semibold),
        submenuHeaderBackground: fixed((0, 0, 0, 0.07), (0, 0, 0, 0.32)),
        content: .init(\.label),
        secondaryContent: .init(\.secondaryLabel),
        icon: .init(\.label),
        submenuIcon: .init(\.secondaryLabel),
        disabledContent: .init(\.tertiaryLabel),
        destructive: red,
        highlight: fixed((0, 0, 0, 0.1), (255, 255, 255, 0.12)),
        separator: .init(\.separator),
        groupGap: 8,
        groupBand: fixed((0, 0, 0, 0.07), (0, 0, 0, 0.32)),
        groupLine: nil
    )

    static let iOSEditMenu = EditMenu(
        height: 38,
        corner: .radius(9),
        background: fixed((255, 255, 255, 1), (44, 44, 46, 1)),
        shadow: .init(opacity: 0.18, offset: 4, radius: 14),
        title: .init(size: 15),
        padding: 14,
        minimumItemWidth: 0,
        content: .init(\.label),
        disabledContent: .init(\.tertiaryLabel),
        destructive: red,
        highlight: fixed((0, 0, 0, 0.12), (255, 255, 255, 0.16)),
        separator: .init(\.separator),
        showsArrow: true
    )

    // Measured on iOS 26: a full-height sheet's top is the safe area's, with corners of 38; a medium one is 8 points
    // inside the screen's edges, and its detent is 0.56 of the full height. The screen behind a full-height sheet stays
    // full size under the scrim (only a sheet under another sheet recedes).
    static let iOSSheet = Sheet(
        corner: .radius(38),
        cardCorner: .radius(10),
        background: nil,
        shadow: .init(opacity: 0.15, offset: 1, radius: 12),
        grabber: fixed((60, 60, 67, 0.3), (255, 255, 255, 0.3)),
        grabberSize: CGSize(width: 36, height: 5),
        grabberTop: 5,
        shrinksPresenter: false,
        floating: FloatingSheet(margin: 8, mediumFraction: 0.56, largeTopSpacing: 0)
    )

    static let iOSPopover = Popover(corner: .radius(13), background: .init(\.tertiarySystemBackground), shadow: .init(opacity: 0.15, offset: 4, radius: 24),
                                    showsArrow: true, spacing: 0)

    static let iOSPicker = Picker(band: .init(\.tertiarySystemFill), bandCorner: .radius(8), title: .init(size: 22), content: .init(\.label),
                                  disabledContent: .init(\.tertiaryLabel))

    static let iOSCalendar = Calendar(
        weekdays: .short,
        weekday: .init(size: 13, weight: .semibold),
        weekdayColor: .init(\.tertiaryLabel),
        day: .init(size: 20),
        dayColor: .init(\.label),
        disabledDayColor: .init(\.tertiaryLabel),
        daySize: 40,
        selection: tint(0.12),
        selectedDay: .tint,
        selectedDayTitle: .init(size: 20, weight: .medium),
        today: .tint,
        todayTitle: .init(size: 20, weight: .semibold),
        todayOutlineWidth: 0,
        selectionToday: .tint,
        selectedToday: .init(UITheme.Color(.white)),
        week: tint(0.12),
        weekCorner: .none,
        month: .init(size: 17, weight: .semibold),
        monthColor: .init(\.label),
        openMonthColor: .tint,
        monthArrow: .tint,
        arrow: .tint,
        monthArrowPointsDown: false
    )

    static let iOSCompactDatePicker = CompactDatePicker(
        height: 34,
        corner: .radius(6),
        padding: 11,
        background: .init(\.tertiarySystemFill),
        outlineWidth: 0,
        outline: .init(\.separator),
        title: .init(size: 17),
        content: .init(\.label),
        openContent: .tint,
        cardCorner: .radius(13),
        cardBackground: .init(UITheme.Color(light: .white, dark: UIColor(white: 0.17, alpha: 1))),
        cardShadow: .init(opacity: 0.18, offset: 8, radius: 24),
        backdrop: fixed((0, 0, 0, 0.08), (0, 0, 0, 0.08))
    )

    static let iOSSearchToken = SearchToken(
        height: 26,
        corner: .radius(6),
        padding: 6,
        iconSize: 14,
        iconSpacing: 4,
        title: .init(size: 15),
        background: tint(0.2),
        content: .init(\.label),
        icon: .tint,
        outlineWidth: 0,
        outline: .init(\.separator),
        selectedBackground: .tint,
        selectedContent: .init(UITheme.Color(.white)),
        selectedIcon: .init(UITheme.Color(.white))
    )

    private static func tint(_ opacity: CGFloat) -> UITheme.StyleColor {
        var color = UITheme.StyleColor.tint
        color.opacity = opacity
        return color
    }
}

// MARK: - Material

// Values are from the same token files as UITheme+MaterialControls.swift, version 41.1.19, unless a comment names another
// source.

extension UITheme.Controls {
    /// TypeScaleTokens: LabelLarge, LabelLargeEmphasized, BodyLarge and BodyMedium.
    private static let labelLarge = UITheme.Typography.Style(size: 14, weight: .medium)
    private static let labelLargeEmphasized = UITheme.Typography.Style(size: 14, weight: .bold)
    private static let bodyLarge = UITheme.Typography.Style(size: 16)
    private static let bodyMedium = UITheme.Typography.Style(size: 14)
    private static let onSurfaceDisabled = UITheme.StyleColor(\.onSurface, opacity: 0.38)
    /// StateLayerTokens' PressedOpacity.
    private static let pressedLayer = UITheme.StyleColor(\.onSurface, opacity: 0.1)
    /// One shadow in place of the two that Android draws for ElevationTokens.Level2, 3 points, and for Level3, 6 points.
    private static let level2 = UITheme.Shadow(opacity: 0.25, offset: 1.5, radius: 2.5)
    private static let level3 = UITheme.Shadow(opacity: 0.25, offset: 3, radius: 5)

    /// ScrimTokens.
    static let materialScrim = Scrim(color: .init(\.scrim), opacity: 0.32, cardOpacity: 0.32)

    /// DialogTokens, with the measurements of AlertDialog.kt. Its dialogs have no shadow, whatever the token says.
    static let materialAlert = Alert(
        minimumWidth: 280,
        maximumWidth: 560,
        corner: .extraLarge,
        background: .init(\.surfaceContainerHigh),
        dialog: AlertDialog(
            padding: 24,
            title: .init(size: 24), // HeadlineSmall
            titleColor: .init(\.onSurface),
            titleSpacing: 16,
            message: bodyMedium,
            messageColor: .init(\.onSurfaceVariant),
            contentSpacing: 24,
            fieldSpacing: 16, // ours: a dialog's content is the app's in Material
            fieldWidth: 280, // MinWidth in TextFieldDefaults.kt
            actionHeight: 48, // what a button of 40 points takes with its touch target
            actionSpacing: 8,
            preferredAction: labelLargeEmphasized,
            destructive: .init(\.error)
        )
    )

    /// SheetBottomTokens, with SheetMaxWidth of SheetDefaults.kt, and rows like ListTokens'.
    static let materialActionSheet = ActionSheet(
        maximumWidth: 640,
        corner: .extraLarge,
        background: .init(\.surfaceContainerLow),
        cancelBackground: .init(\.surfaceContainerLow),
        rowHeight: 56,
        list: ActionList(
            padding: 16,
            handleHeight: 48, // 4, and DragHandleVerticalPadding, 22, above and below
            // Material's sheets have no headline of their own. These are its TitleMedium and BodyMedium.
            title: .init(size: 16, weight: .medium),
            titleColor: .init(\.onSurface),
            message: bodyMedium,
            messageColor: .init(\.onSurfaceVariant),
            action: bodyLarge,
            actionColor: .init(\.onSurface),
            destructive: .init(\.error),
            disabledOpacity: 0.38
        )
    )

    /// MenuTokens, with the measurements of Menu.kt. The items' colors are those of StandardMenuTokens, version 24.1.2.
    static let materialMenu = Menu(
        minimumWidth: 112,
        maximumWidth: 280,
        corner: .extraSmall,
        background: .init(\.surfaceContainer),
        shadow: level2,
        // Material's menus don't dim the screen. A lifted preview needs it, so it's the scrim.
        backdrop: .init(\.scrim, opacity: 0.32),
        rowHeight: 48,
        padding: 12,
        verticalPadding: 8,
        images: .leading,
        imageSize: 24,
        imageSpacing: 12,
        title: labelLarge,
        subtitle: bodyMedium,
        header: labelLarge,
        submenuHeader: labelLarge,
        submenuHeaderBackground: .init(\.surfaceContainer, opacity: 0),
        content: .init(\.onSurface),
        secondaryContent: .init(\.onSurfaceVariant),
        icon: .init(\.onSurfaceVariant),
        submenuIcon: .init(\.onSurfaceVariant),
        disabledContent: onSurfaceDisabled,
        destructive: .init(\.error),
        highlight: pressedLayer,
        separator: nil,
        groupGap: 17, // a line of 1 point (DividerTokens) and the menu's vertical padding on both sides
        groupBand: nil,
        groupLine: .init(\.outlineVariant)
    )

    /// Android's own floating toolbar, as Compose shows no other over selected text: floating_toolbar_* in the
    /// platform's dimens.xml, and the color of its floating_popup_background.xml.
    static let materialEditMenu = EditMenu(
        height: 48,
        corner: .extraLarge, // dialogCornerRadius
        background: .init(\.surfaceContainerHighest),
        shadow: level2,
        title: labelLarge,
        padding: 11,
        minimumItemWidth: 48,
        content: .init(\.onSurface),
        disabledContent: onSurfaceDisabled,
        destructive: .init(\.error),
        highlight: pressedLayer,
        separator: nil,
        showsArrow: false
    )

    /// SheetBottomTokens.
    static let materialSheet = Sheet(
        corner: .extraLarge,
        cardCorner: .extraLarge,
        background: .init(\.surfaceContainerLow),
        shadow: .init(opacity: 0.2, offset: 0.5, radius: 1.5), // Level1, 1 point
        grabber: .init(\.onSurfaceVariant),
        grabberSize: CGSize(width: 32, height: 4),
        // Material has the handle in a row of its own, 22 points from the top. UIKit's content starts at the top, so here
        // it's above a bar's title.
        grabberTop: 8,
        shrinksPresenter: false
    )

    /// RichTooltipTokens, the Material surface that's nearest to a popover. It has no arrow.
    static let materialPopover = Popover(corner: .medium, background: .init(\.surfaceContainer), shadow: level2, showsArrow: false,
                                         spacing: 4) // SpacingBetweenTooltipAndAnchor in Tooltip.kt

    /// Material has no wheels. These are ours, with the colors of selected items and TitleLarge.
    static let materialPicker = Picker(band: .init(\.secondaryContainer), bandCorner: .small, title: .init(size: 22), content: .init(\.onSurface),
                                       disabledContent: onSurfaceDisabled)

    /// DatePickerModalTokens. The month is a text button with an icon after it in DatePicker.kt, in onSurfaceVariant.
    static let materialCalendar = Calendar(
        weekdays: .narrow,
        weekday: bodyLarge,
        weekdayColor: .init(\.onSurface),
        day: bodyLarge,
        dayColor: .init(\.onSurface),
        disabledDayColor: onSurfaceDisabled,
        daySize: 40,
        selection: .tint,
        selectedDay: .init(\.onPrimary),
        selectedDayTitle: bodyLarge,
        today: .tint,
        todayTitle: bodyLarge,
        todayOutlineWidth: 1,
        selectionToday: .tint,
        selectedToday: .init(\.onPrimary),
        week: .init(\.secondaryContainer), // RangeSelectionActiveIndicatorContainerColor
        weekCorner: .full,
        month: labelLarge,
        monthColor: .init(\.onSurfaceVariant),
        openMonthColor: .init(\.onSurfaceVariant),
        monthArrow: .init(\.onSurfaceVariant),
        arrow: .init(\.onSurfaceVariant),
        monthArrowPointsDown: true
    )

    /// Material's date fields are text fields. These buttons are its assist chips (AssistChipTokens), and their card its
    /// date picker's (DatePickerModalTokens).
    static let materialCompactDatePicker = CompactDatePicker(
        height: 32,
        corner: .small,
        padding: 16,
        background: .init(\.surface, opacity: 0),
        outlineWidth: 1,
        outline: .init(\.outlineVariant),
        title: labelLarge,
        content: .init(\.onSurface),
        openContent: .tint,
        cardCorner: .extraLarge,
        cardBackground: .init(\.surfaceContainerHigh),
        cardShadow: level3,
        backdrop: .init(\.scrim, opacity: 0.32)
    )

    /// InputChipTokens.
    static let materialSearchToken = SearchToken(
        height: 32,
        corner: .small,
        padding: 12,
        iconSize: 18,
        iconSpacing: 8,
        title: labelLarge,
        background: .init(\.surface, opacity: 0),
        content: .init(\.onSurfaceVariant),
        icon: .init(\.onSurfaceVariant),
        outlineWidth: 1,
        outline: .init(\.outlineVariant),
        selectedBackground: .init(\.secondaryContainer),
        selectedContent: .init(\.onSecondaryContainer),
        selectedIcon: .tint
    )
}

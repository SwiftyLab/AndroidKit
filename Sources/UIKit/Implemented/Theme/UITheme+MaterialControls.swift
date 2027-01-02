import CoreGraphics

// Values are from androidx material3's generated token files (compose/material3/.../material3/tokens), all of version
// 41.1.19, unless a comment names another source. "Source" is the component's own file there.

extension UITheme.Shapes {
    /// ShapeTokens: CornerExtraSmall, Small, Medium, Large and ExtraLarge.
    static let material = UITheme.Shapes(extraSmall: 4, small: 8, medium: 12, large: 16, extraLarge: 28)
}

extension UITheme.Controls {
    private static func onSurface(_ opacity: CGFloat) -> UITheme.StyleColor { .init(\.onSurface, opacity: opacity) }

    /// The label of disabled buttons in every button's tokens.
    private static let disabledLabel = UITheme.StyleColor(\.onSurfaceVariant, opacity: 0.38)
    /// TypeScaleTokens: LabelLarge.
    private static let labelLarge = UITheme.Typography.Style(size: 14, weight: .medium)
    private static let extraSmallButton = ButtonSize(height: 32, verticalPadding: 6, horizontalPadding: 12, plainPadding: 12, imagePadding: 4,
                                                     corner: .full, pressedCorner: .small, selectedCorner: .medium, title: labelLarge)
    private static let connectedButtons = ConnectedButtons(gap: 2, innerCorner: .small, pressedInnerCorner: .extraSmall)

    static let material = UITheme.Controls(
        // StateLayerTokens: HoverOpacity, FocusOpacity, PressedOpacity.
        stateLayer: .init(hovered: 0.08, focused: 0.1, pressed: 0.1),
        // InteractiveComponentSize.kt.
        minimumTouchTarget: 48,
        // TextSelectionBackgroundOpacity in MaterialTheme.kt.
        textSelectionOpacity: 0.4,
        // ButtonXSmallTokens for mini and small, ButtonSmallTokens for medium, which is UIKit's default as Small is
        // Material's, and ButtonMediumTokens for large. Material's Large and XLarge, 96 and 136 points high, have no size
        // in UIKit. Vertical paddings are from Button.kt, where a button without a container has 12 points at its sides
        // (TextButtonHorizontalPadding).
        button: Button(
            mini: extraSmallButton,
            small: extraSmallButton,
            medium: ButtonSize(height: 40, verticalPadding: 10, horizontalPadding: 16, plainPadding: 12, imagePadding: 8, corner: .full,
                               pressedCorner: .small, selectedCorner: .medium, title: labelLarge),
            large: ButtonSize(height: 56, verticalPadding: 16, horizontalPadding: 24, plainPadding: 24, imagePadding: 8, corner: .full,
                              pressedCorner: .medium, selectedCorner: .large, title: .init(size: 16, weight: .medium)),
            smallCorner: .small,
            mediumCorner: .medium,
            largeCorner: .large,
            palette: ButtonPalette(
                // FilledButtonTokens.
                filled: ButtonColors(container: .init(.tint, disabled: onSurface(0.1)), content: .init(.init(\.onPrimary), disabled: disabledLabel)),
                // FilledTonalButtonTokens.
                tonal: ButtonColors(container: .init(.init(\.secondaryContainer), disabled: onSurface(0.1)),
                                    content: .init(.init(\.onSecondaryContainer), disabled: disabledLabel),
                                    selectedContainer: .init(\.secondary), selectedContent: .init(\.onSecondary)),
                // OutlinedButtonTokens.
                outlined: ButtonColors(content: .init(.init(\.onSurfaceVariant), disabled: disabledLabel),
                                       selectedContainer: .init(\.inverseSurface), selectedContent: .init(\.inverseOnSurface),
                                       outline: .init(.init(\.outlineVariant))),
                // TextButtonTokens. Text buttons can't be selected in Material: these are the tonal button's colors.
                plain: ButtonColors(content: .init(.tint, disabled: disabledLabel),
                                    selectedContainer: .init(\.secondaryContainer), selectedContent: .init(\.onSecondaryContainer)),
                // Material has no destructive buttons. These are its error roles in the places of the others.
                destructive: ButtonColors(container: .init(.init(\.error), disabled: onSurface(0.1)),
                                          content: .init(.init(\.onError), disabled: disabledLabel)),
                destructiveTonal: ButtonColors(container: .init(.init(\.errorContainer), disabled: onSurface(0.1)),
                                               content: .init(.init(\.onErrorContainer), disabled: disabledLabel),
                                               selectedContainer: .init(\.error), selectedContent: .init(\.onError))
            ),
            title: labelLarge,
            titleOutset: 12,
            // IconButtonTokens' IconSize, with StandardIconButtonTokens' color. Material's info and add icons are
            // circles of 20 points in a space of 24.
            closeSize: 24,
            close: .init(\.onSurfaceVariant),
            closeDisc: nil,
            glyphSize: 20
        ),
        // ConnectedButtonGroupSmallTokens, with tonal toggle buttons in it (FilledTonalButtonTokens' Unselected and Selected
        // colors). The filled ones aren't selected in surfaceContainer, which grouped lists have as their background.
        segmentedControl: SegmentedControl(
            height: 40,
            padding: 16, // ButtonSmallTokens
            buttons: connectedButtons,
            title: labelLarge,
            selectedTitle: labelLarge,
            track: .init(.init(\.secondaryContainer), disabled: onSurface(0.1)),
            trackCorner: .full,
            selection: .init(.init(\.secondary), disabled: onSurface(0.1)),
            selectionCorner: .full,
            content: .init(.init(\.onSecondaryContainer), disabled: disabledLabel),
            selectedContent: .init(.init(\.onSecondary), disabled: disabledLabel),
            disabledSelectionOpacity: 1
        ),
        // Material has no stepper. This is a connected button group of two tonal buttons, as wide as UIKit's.
        stepper: Stepper(
            size: CGSize(width: 94, height: 40),
            buttons: connectedButtons,
            track: .init(.init(\.secondaryContainer), disabled: onSurface(0.1)),
            trackCorner: .full,
            content: .init(.init(\.onSecondaryContainer), disabled: disabledLabel),
            disabledTrackOpacity: 1
        ),
        // OutlinedTextFieldTokens. It's the outlined one because UITextField has a placeholder and no label: a filled field
        // keeps room for the label above its text, and `.roundedRect` asks for a border all around.
        textField: TextField(
            height: 56, // MinHeight in TextFieldDefaults.kt
            padding: 16, // TextFieldPadding in TextFieldImpl.kt
            corner: .extraSmall,
            background: .init(.init(\.surface, opacity: 0)),
            outlineWidth: 1,
            focusedOutlineWidth: 2, // FocusedBorderThickness in TextFieldDefaults.kt; the token has 3
            outline: .init(.init(\.outline), hovered: .init(\.onSurface), focused: .tint, disabled: onSurface(0.12)),
            disabledContentOpacity: 0.38,
            clearButtonSize: 24,
            clearButtonPadding: 12, // what a 48-point touch target leaves around the icon
            clearButton: .init(.init(\.onSurfaceVariant)),
            clearButtonDisc: nil
        ),
        // SwitchTokens.
        switch: Switch(
            size: CGSize(width: 52, height: 32),
            onThumbSize: CGSize(width: 24, height: 24),
            offThumbSize: CGSize(width: 16, height: 16),
            pressedThumbSize: CGSize(width: 28, height: 28),
            press: .grow,
            corner: .full,
            outlineWidth: 2,
            stateLayerSize: 40,
            onTrack: .init(.init(\.primary), disabled: onSurface(0.12)),
            offTrack: .init(.init(\.surfaceContainerHighest), disabled: .init(\.surfaceContainerHighest, opacity: 0.12)),
            onThumb: .init(.init(\.onPrimary), hovered: .init(\.primaryContainer), focused: .init(\.primaryContainer),
                           pressed: .init(\.primaryContainer), disabled: .init(\.surface)),
            offThumb: .init(.init(\.outline), hovered: .init(\.onSurfaceVariant), focused: .init(\.onSurfaceVariant),
                            pressed: .init(\.onSurfaceVariant), disabled: onSurface(0.38)),
            outline: .init(.init(\.outline), disabled: onSurface(0.12)),
            thumbShadow: .none,
            disabledTrackOpacity: 1,
            disabledThumbOpacity: 1
        ),
        // SliderTokens.
        slider: Slider(
            height: 44,
            trackHeight: 16,
            trackCorner: .full,
            // TrackInsideCornerSize in Slider.kt.
            trackInsideCorner: .radius(2),
            thumbSize: CGSize(width: 4, height: 44),
            pressedThumbWidth: 2,
            thumbCorner: .full,
            thumbGap: 6,
            stopSize: 4,
            // TickSize in Slider.kt, the stop indicator's size.
            tickSize: 4,
            minimumTrack: .init(.tint, disabled: onSurface(0.38)),
            maximumTrack: .init(.init(\.secondaryContainer), disabled: onSurface(0.12)),
            thumb: .init(.tint, disabled: onSurface(0.38)),
            minimumTick: .init(.init(\.onPrimary), disabled: .init(\.inverseOnSurface)),
            // The dot at the track's end has this color too, which is the token's (StopIndicatorColor). Compose's Slider.kt
            // gives the dot and these ticks the active track's color, primary.
            maximumTick: .init(.init(\.onSecondaryContainer), disabled: onSurface(1)),
            thumbShadow: .none,
            disabledTrackOpacity: 1,
            disabledThumbOpacity: 1
        ),
        // LinearProgressIndicatorTokens and ProgressIndicatorTokens.
        progress: Progress(
            height: 4,
            corner: .full,
            gap: 4,
            stopSize: 4,
            bar: .tint,
            track: .init(\.secondaryContainer)
        ),
        // CircularProgressIndicatorTokens for the large one. The medium one is for rows and buttons, where UIKit's is
        // 20 points: it's the ExtraSmall size of Material Components for Android (progressindicator/res/values/dimens.xml).
        activityIndicator: ActivityIndicator(
            spinner: .ring,
            mediumSize: 20,
            largeSize: 40,
            mediumStroke: 2.5,
            largeStroke: 4,
            color: .init(\.primary)
        ),
        // Material has no page dots. These are ours: the size of its stop indicators doubled, a dot apart, in the colors
        // of selected and unselected items.
        pageControl: PageControl(
            dotSize: 8,
            spacing: 8,
            padding: 12,
            height: 32,
            currentDot: .init(.init(\.primary), disabled: onSurface(0.38)),
            dot: .init(.init(\.outlineVariant), disabled: onSurface(0.12)),
            background: .init(\.surfaceContainerHighest),
            disabledOpacity: 1
        ),
        // PullToRefresh.kt: SpinnerSize, StrokeWidth, SpinnerContainerSize, PositionalThreshold and the indicator's
        // default colors. `height` is UIKit's.
        refreshControl: RefreshControl(
            spinner: .ring,
            spinnerSize: 16,
            stroke: 2.5,
            containerSize: 40,
            // One shadow in place of the two that Android draws for ElevationTokens.Level2, 3 points.
            containerShadow: .init(opacity: 0.25, offset: 1.5, radius: 2.5),
            height: 60,
            threshold: 80,
            color: .init(\.onSurfaceVariant),
            container: .init(\.surfaceContainerHigh)
        ),
        navigationBar: materialNavigationBar,
        toolbar: materialToolbar,
        tabBar: materialTabBar,
        searchBar: materialSearchBar,
        list: materialList,
        scrim: materialScrim,
        alert: materialAlert,
        actionSheet: materialActionSheet,
        menu: materialMenu,
        editMenu: materialEditMenu,
        sheet: materialSheet,
        popover: materialPopover,
        picker: materialPicker,
        calendar: materialCalendar,
        compactDatePicker: materialCompactDatePicker,
        searchToken: materialSearchToken,
        // Material has no glass. Floating parts are surfaces with a shadow, as a search bar or an elevated chip over a map:
        // SearchBarTokens' ContainerColor, and ElevationTokens.Level1 as one shadow.
        glass: GlassSurface(
            background: .init(\.surfaceContainerHigh),
            clearBackground: .init(\.surfaceContainerHigh, opacity: 0.85),
            shadow: .init(opacity: 0.2, offset: 1, radius: 2)
        )
    )
}

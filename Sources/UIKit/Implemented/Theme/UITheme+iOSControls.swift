import CoreGraphics

extension UITheme.Shapes {
    /// Radii that iOS uses: date picker fields, stepper-sized controls, search fields and cards, alerts, menus.
    static let iOS = UITheme.Shapes(extraSmall: 6, small: 8, medium: 10, large: 13, extraLarge: 16)
}

extension UITheme.Controls {
    private static let white = UITheme.StyleColor(UITheme.Color(.white))

    /// The measurements of iOS's controls. They dim while disabled, and have no state layer.
    static let iOS = UITheme.Controls(
        stateLayer: .none,
        minimumTouchTarget: 0,
        textSelectionOpacity: 0.25,
        button: Button(
            mini: ButtonSize(height: 0, verticalPadding: 3, horizontalPadding: 8, plainPadding: 8, imagePadding: 0, corner: .radius(4)),
            small: ButtonSize(height: 0, verticalPadding: 5, horizontalPadding: 10, plainPadding: 10, imagePadding: 0, corner: .radius(6)),
            medium: ButtonSize(height: 0, verticalPadding: 7, horizontalPadding: 12, plainPadding: 12, imagePadding: 0, corner: .radius(8)),
            large: ButtonSize(height: 0, verticalPadding: 14, horizontalPadding: 20, plainPadding: 20, imagePadding: 0, corner: .radius(12)),
            smallCorner: .radius(6),
            mediumCorner: .radius(8),
            largeCorner: .radius(12),
            palette: nil,
            title: .init(size: 15),
            titleOutset: 0,
            closeSize: 30,
            close: .init(\.secondaryLabel),
            closeDisc: .init(\.tertiarySystemFill),
            glyphSize: 22
        ),
        segmentedControl: SegmentedControl(
            height: 32,
            padding: 12,
            buttons: nil,
            title: .init(size: 13),
            selectedTitle: .init(size: 13, weight: .semibold),
            track: .init(.init(\.tertiarySystemFill)),
            // iOS 26: a capsule track and selection, with no dividers (measured on an iOS 27 simulator).
            trackCorner: .full,
            selection: .init(.init(UITheme.Color(._raisedControlFill))),
            selectionCorner: .full,
            content: .init(.init(\.label), disabled: .init(\.tertiaryLabel)),
            selectedContent: .init(.init(\.label), disabled: .init(\.tertiaryLabel)),
            disabledSelectionOpacity: 0.5,
            showsDividers: false
        ),
        stepper: Stepper(
            size: CGSize(width: 94, height: 32),
            buttons: nil,
            track: .init(.init(\.tertiarySystemFill)),
            trackCorner: .radius(8.9),
            content: .init(.init(\.label), disabled: .init(\.tertiaryLabel)),
            disabledTrackOpacity: 0.6
        ),
        textField: TextField(
            height: 0,
            padding: 7,
            corner: .radius(5),
            background: .init(.init(\.systemBackground), disabled: .init(\.secondarySystemBackground)),
            outlineWidth: 0,
            focusedOutlineWidth: 0,
            outline: .init(.init(UITheme.Color(.systemGray4))),
            disabledContentOpacity: 1,
            clearButtonSize: 19,
            clearButtonPadding: 6,
            clearButton: .init(.init(\.systemBackground)),
            clearButtonDisc: .init(.init(UITheme.Color(.systemGray3)), pressed: .init(UITheme.Color(.systemGray)))
        ),
        switch: Switch(
            size: CGSize(width: 51, height: 31),
            onThumbSize: CGSize(width: 27, height: 27),
            offThumbSize: CGSize(width: 27, height: 27),
            pressedThumbSize: CGSize(width: 34, height: 27),
            press: .stretch,
            corner: .full,
            outlineWidth: 0,
            stateLayerSize: 0,
            onTrack: .init(.init(UITheme.Color(.systemGreen))),
            offTrack: .init(.init(\.secondarySystemFill)),
            onThumb: .init(white),
            offThumb: .init(white),
            outline: .init(.init(\.separator)),
            thumbShadow: .init(opacity: 0.2, offset: 2.5, radius: 3.5),
            disabledTrackOpacity: 0.5,
            disabledThumbOpacity: 0.7
        ),
        slider: Slider(
            height: 31,
            trackHeight: 4,
            trackCorner: .radius(2),
            trackInsideCorner: .radius(2),
            thumbSize: CGSize(width: 28, height: 28),
            pressedThumbWidth: 28,
            thumbCorner: .radius(14),
            thumbGap: 0,
            stopSize: 0,
            tickSize: 4,
            minimumTrack: .init(.tint),
            maximumTrack: .init(.init(\.systemFill)),
            thumb: .init(white),
            minimumTick: .init(.init(UITheme.Color(UIColor.white.withAlphaComponent(0.8)))),
            maximumTick: .init(.init(\.secondaryLabel)),
            thumbShadow: .init(opacity: 0.22, offset: 2, radius: 3.5),
            disabledTrackOpacity: 0.5,
            disabledThumbOpacity: 0.8
        ),
        progress: Progress(
            height: 4,
            corner: .radius(2),
            gap: 0,
            stopSize: 0,
            bar: .tint,
            track: .init(\.systemFill)
        ),
        activityIndicator: ActivityIndicator(
            spinner: .spokes,
            mediumSize: 20,
            largeSize: 37,
            mediumStroke: 0,
            largeStroke: 0,
            color: .init(\.secondaryLabel)
        ),
        pageControl: PageControl(
            dotSize: 7,
            spacing: 9,
            padding: 12,
            height: 26,
            currentDot: .init(.init(\.label)),
            dot: .init(.init(\.tertiaryLabel)),
            background: .init(\.tertiarySystemFill),
            disabledOpacity: 0.5
        ),
        refreshControl: RefreshControl(
            spinner: .spokes,
            spinnerSize: 28,
            stroke: 0,
            containerSize: 0,
            containerShadow: .none,
            height: 60,
            threshold: 96,
            color: .init(\.secondaryLabel),
            container: .init(\.systemBackground)
        ),
        navigationBar: iOSNavigationBar,
        toolbar: iOSToolbar,
        tabBar: iOSTabBar,
        searchBar: iOSSearchBar,
        list: iOSList,
        scrim: iOSScrim,
        alert: iOSAlert,
        actionSheet: iOSActionSheet,
        menu: iOSMenu,
        editMenu: iOSEditMenu,
        sheet: iOSSheet,
        popover: iOSPopover,
        picker: iOSPicker,
        calendar: iOSCalendar,
        compactDatePicker: iOSCompactDatePicker,
        searchToken: iOSSearchToken
    )
}

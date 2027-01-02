import CoreGraphics

// What a configuration takes from the theme's `UITheme.Controls.Button`. Whatever the app sets in it wins.

extension UIButton.Configuration {
    /// What a button shows of a configuration in a theme.
    struct _Colors {
        var foreground: UIColor
        var fill: UIColor?
        /// For a stroke that the app gave no color.
        var outline: UIColor
    }

    /// Whether the style has no background: such buttons have paddings of their own.
    var _isPlain: Bool { _style == .plain || _style == .borderless }
    private var _isOutlined: Bool { _isPlain && background.strokeWidth > 0 }

    /// The colors for the state, from the theme's palette or else made from the tint.
    @MainActor func _colors(tint: UIColor, traits: UITraitCollection) -> _Colors {
        let controls = traits.theme.controls
        guard let palette = controls.button.palette else {
            let foreground = _foregroundColor(tint: tint)
            return _Colors(foreground: foreground, fill: _backgroundFill(tint: tint), outline: foreground)
        }
        let state = _state ?? _State()
        let isDestructive = state.role == .destructive
        var colors: UITheme.Controls.ButtonColors
        if _isPlain {
            colors = _isOutlined ? palette.outlined : palette.plain
            if isDestructive, let error = palette.destructive.container?.normal { colors.content.normal = error }
        } else if _style.isProminent {
            colors = isDestructive ? palette.destructive : palette.filled
        } else {
            colors = isDestructive ? palette.destructiveTonal : palette.tonal
        }

        // A tint or background of the app's has no pair in the palette. The button then shows shades of it, as on iOS.
        // Glass doesn't take the tint on iOS (its content is the label color), so it keeps the palette's colors.
        let takesTint = _style != .glass && _style != .clearGlass
        let isOwn = baseBackgroundColor != nil || background.backgroundColor != nil
            || !isDestructive && takesTint && tint !== UIColor.tintColor
        var plainState = self
        plainState._state?.isHighlighted = false // the state layer shows it
        plainState._state?.isDisabled = false
        let interaction: UITheme._InteractionState = state.isDisabled ? .disabled : .normal

        let foreground: UIColor
        if state.isDisabled {
            foreground = colors.content.resolved(.disabled, with: traits)
        } else if let own = baseForegroundColor {
            foreground = own
        } else if isOwn {
            foreground = plainState._foregroundColor(tint: tint)
        } else if state.isSelected, let selected = colors.selectedContent {
            foreground = selected.resolved(with: traits, tint: tint)
        } else {
            foreground = colors.content.resolved(.normal, tint: tint, with: traits)
        }

        var fill: UIColor?
        if background.backgroundColor != nil || isOwn && !state.isDisabled {
            fill = plainState._backgroundFill(tint: tint)
        } else {
            if state.isSelected, !state.isDisabled, let selected = colors.selectedContainer {
                fill = selected.resolved(with: traits, tint: tint)
            } else {
                // A disabled button without a background still shows that it's selected, as a disabled tonal one.
                let container = colors.container ?? (state.isSelected ? palette.tonal.container : nil)
                fill = container?.resolved(interaction, tint: tint, with: traits)
            }
            if let color = fill, let transformer = background.backgroundColorTransformer { fill = transformer(color) }
        }
        let outline = colors.outline?.resolved(interaction, tint: tint, with: traits)
        return _Colors(foreground: foreground, fill: fill, outline: outline ?? foreground)
    }

    /// The insets for the button size, in themes' measurements.
    func _defaultInsets(_ style: UITheme.Controls.Button) -> NSDirectionalEdgeInsets {
        let size = style.size(buttonSize), side = _isPlain && !_isOutlined ? size.plainPadding : size.horizontalPadding
        return NSDirectionalEdgeInsets(top: size.verticalPadding, leading: side, bottom: size.verticalPadding, trailing: side)
    }

    /// The title's font: the theme's for the button size, at the user's text size, or a text style.
    func _titleFont(_ style: UITheme.Controls.Button) -> UIFont {
        style.size(buttonSize).title.map { UIFont._scaledFont($0, compatibleWith: nil) } ?? _titleFont
    }

    /// The corner radius for a background of `size`. A `cornerStyle` of the app's stays the same in every state.
    func _cornerRadius(for size: CGSize, theme: UITheme) -> CGFloat {
        let style = theme.controls.button
        func radius(_ corner: UITheme.Corner) -> CGFloat { theme.shapes.radius(corner, for: size) }
        switch cornerStyle {
        case .fixed: return background.cornerRadius
        case .capsule: return size.height / 2
        case .small: return radius(style.smallCorner)
        case .medium: return radius(style.mediumCorner)
        case .large: return radius(style.largeCorner)
        default:
            let button = style.size(buttonSize)
            if _state?.isHighlighted == true, let pressed = button.pressedCorner { return radius(pressed) }
            if _style.isGlass { return size.height / 2 }
            if _state?.isSelected == true, let selected = button.selectedCorner { return radius(selected) }
            return radius(button.corner)
        }
    }
}

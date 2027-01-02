import Foundation
import CoreGraphics
import QuartzCore
import UIKitFoundationShims

/// How a configured button lays out and draws `configuration.updated(for: self)`: a background view (fill,
/// corner radius, stroke, image or custom view), the image (or an activity indicator) on the
/// `imagePlacement` side with `imagePadding`, and the title above the subtitle with `titlePadding`, all
/// inside `contentInsets` and aligned by `contentHorizontalAlignment` and `contentVerticalAlignment`.
extension UIButton {
    /// What the configuration shows for the current state.
    private struct _Resolved {
        var configuration: UIButton.Configuration
        var foreground: UIColor
        var hasTitle: Bool
        var hasSubtitle: Bool
        var imageSize: CGSize
        var hasImage: Bool { imageSize != .zero }
        /// The menu indicator's size after the text, zero when there's none.
        var indicatorSize: CGSize = .zero
    }

    /// The gap between the text and a menu indicator.
    private static let _indicatorPadding: CGFloat = 4

    /// The menu indicator the configuration asks for: `.automatic` is a pop-up indicator for a pop-up
    /// button (a menu as the primary action that changes selection), as on iOS.
    private func _indicatorKind(_ c: UIButton.Configuration) -> UIButton.Configuration.Indicator {
        switch c.indicator {
        case .automatic:
            return changesSelectionAsPrimaryAction && showsMenuAsPrimaryAction && menu != nil ? .popup : .none
        default:
            return c.indicator
        }
    }

    private var _tint: UIColor { tintAdjustmentMode == .dimmed ? .systemGray : (tintColor ?? .tintColor) }

    /// Puts the resolved text, colors and image into the subviews, creating them as needed.
    private func _prepareConfiguration() -> _Resolved? {
        guard let base = _configuration else { return nil }
        var c = automaticallyUpdatesConfiguration ? base.updated(for: self) : base
        // Titles and images set with the classic per-state API win over the configuration's, as on iOS, so
        // `UIButton(configuration: .filled())` followed by `setTitle(_:for:)` shows that title.
        let classicAttributedTitle = attributedTitle(for: state)
        if let plain = title(for: state), classicAttributedTitle == nil { c.title = plain }
        if let image = image(for: state) { c.image = image }
        let traits = traitCollection
        let style = traits.theme._control(\.button), colors = c._colors(tint: _tint, traits: traits)
        let foreground = colors.foreground.resolvedColor(with: traits), titleFont = c._titleFont(style)

        func text(_ plain: String?, _ attributed: AttributedString?, font: UIFont,
                  transformer: UIConfigurationTextAttributesTransformer?) -> NSAttributedString? {
            guard plain != nil || attributed != nil else { return nil }
            var defaults = AttributeContainer()
            defaults[AttributeScopes.UIKitAttributes.FontAttribute.self] = font
            defaults[AttributeScopes.UIKitAttributes.ForegroundColorAttribute.self] = foreground
            if let transformer { defaults = transformer(defaults) }
            var attributes = _UIKitAttributedText.attributes(defaults)
            if let color = attributes[.foregroundColor] as? UIColor { attributes[.foregroundColor] = color.resolvedColor(with: traits) }
            if let attributed { return _UIKitAttributedText.nsAttributedString(attributed, defaults: attributes) }
            return NSAttributedString(string: plain ?? "", attributes: attributes)
        }

        var title = text(c.title, c.attributedTitle, font: titleFont, transformer: c.titleTextAttributesTransformer)
        if let classicAttributedTitle {
            // The classic attributed title keeps its own attributes; the configuration's fill in the rest.
            let defaults = text(" ", nil, font: titleFont, transformer: c.titleTextAttributesTransformer)?
                .attributes(at: 0, effectiveRange: nil) ?? [:]
            let merged = classicAttributedTitle._ownCopy()
            let whole = NSRange(location: 0, length: merged.length)
            for (key, value) in defaults {
                var missing: [NSRange] = []
                merged.enumerateAttribute(key, in: whole, options: []) { v, range, _ in if v == nil { missing.append(range) } }
                for range in missing { merged.addAttribute(key, value: value, range: range) }
            }
            title = merged
        }
        let subtitle = text(c.subtitle, c.attributedSubtitle, font: c._subtitleFont, transformer: c.subtitleTextAttributesTransformer)

        // Background.
        let background: UIView
        if let existing = _configBackground {
            background = existing
        } else {
            background = UIView()
            background.isUserInteractionEnabled = false
            _configBackground = background
        }
        if background.superview !== self { insertSubview(background, at: 0) }
        _assign(colors.fill?.resolvedColor(with: traits), to: \.backgroundColor, of: background)
        // Glass blurs what's behind it under its tint, with a light rim and a soft shadow; a fill, image or view
        // of the app's replaces the glass, and a stroke of the app's the rim. Prominent glass keeps its tint's
        // fill, with the rim and shadow. A theme without glass (`UITheme.Controls.glass`) draws its own buttons instead.
        let isGlass = c._style.isGlass && traits.theme._control(\.glass) == nil
            && c.background.backgroundColor == nil && c.background.image == nil
            && c.background.customView == nil && !(c._state?.isDisabled ?? false)
        let blurs = isGlass && !c._style.isProminent, clear = c._style == .clearGlass || c._style == .prominentClearGlass
        let blur = blurs ? UIGlassEffect._blurRadius(clear: clear) : 0, saturation = blurs ? UIGlassEffect._saturation : 1
        if background.layer._backdropBlurRadius != blur { background.layer._backdropBlurRadius = blur }
        if background.layer._backdropSaturation != saturation { background.layer._backdropSaturation = saturation }
        if isGlass && c.background.strokeWidth == 0 {
            UIGlassEffect._setEdge(on: background.layer, clear: clear, traits: traits)
        } else {
            if background.layer.shadowOpacity != 0 { background.layer.shadowOpacity = 0 }
            if background.layer.borderWidth != c.background.strokeWidth { background.layer.borderWidth = c.background.strokeWidth }
            let stroke = c.background.strokeWidth > 0
                ? c.background.resolvedStrokeColor(for: colors.outline).resolvedColor(with: traits).cgColor : nil
            if background.layer.borderColor != stroke { background.layer.borderColor = stroke }
        }
        if !background.clipsToBounds { background.clipsToBounds = true }
        if let image = c.background.image {
            let view = _configBackgroundImageView ?? UIImageView()
            _configBackgroundImageView = view
            if view.image !== image { view.image = image }
            if view.contentMode != c.background.imageContentMode { view.contentMode = c.background.imageContentMode }
            if view.superview !== background { background.addSubview(view) }
        } else {
            _configBackgroundImageView?.removeFromSuperview()
        }
        if let custom = c.background.customView, custom.superview !== background {
            for v in background.subviews where v !== _configBackgroundImageView { v.removeFromSuperview() }
            background.addSubview(custom)
        } else if c.background.customView == nil {
            for v in background.subviews where v !== _configBackgroundImageView { v.removeFromSuperview() }
        }

        // A button that shows only what the app makes of its state has no state layer.
        _updateStateLayer(above: background, isShown: automaticallyUpdatesConfiguration, color: foreground)

        // Image or activity indicator.
        var imageSize = CGSize.zero
        if c.showsActivityIndicator {
            let spinner = _configActivityIndicator ?? UIActivityIndicatorView(style: .medium)
            _configActivityIndicator = spinner
            let color = (c.activityIndicatorColorTransformer?(foreground) ?? foreground).resolvedColor(with: traits)
            if !(spinner._color?.isEqual(color) ?? false) { spinner.color = color }
            if spinner.superview !== self { addSubview(spinner) }
            if !spinner.isAnimating { spinner.startAnimating() }
            imageSize = spinner.intrinsicContentSize
            _imageViewIfConfigured?.removeFromSuperview()
        } else {
            if _configActivityIndicator?.isAnimating == true { _configActivityIndicator?.stopAnimating() }
            _configActivityIndicator?.removeFromSuperview()
            if let image = c.image, let view = imageView {
                if view.image !== image { view.image = image }
                if view.contentMode != .center { view.contentMode = .center }
                _assign((c.imageColorTransformer?(foreground) ?? foreground).resolvedColor(with: traits), to: \.tintColor, of: view)
                if view.alpha != 1 { view.alpha = 1 }
                if view.superview !== self { addSubview(view) }
                imageSize = image.size
            } else {
                _imageViewIfConfigured?.removeFromSuperview()
            }
        }

        // Title and subtitle.
        if let title, let label = titleLabel {
            _apply(title, lineBreakMode: c.titleLineBreakMode, to: label)
            if label.alpha != 1 { label.alpha = 1 }
            if label.shadowColor != nil { label.shadowColor = nil }
            if label.superview !== self { addSubview(label) }
        } else {
            _titleLabelIfConfigured?.removeFromSuperview()
        }
        if let subtitle {
            let label = _subtitleLabel ?? UILabel()
            _subtitleLabel = label
            _apply(subtitle, lineBreakMode: c.subtitleLineBreakMode, to: label)
            if label.superview !== self { addSubview(label) }
        } else {
            _subtitleLabel?.removeFromSuperview()
        }
        // The menu indicator: chevrons up and down for a pop-up.
        var indicatorSize = CGSize.zero
        if _indicatorKind(c) == .popup {
            let view = _configIndicator ?? UIImageView()
            _configIndicator = view
            let symbol = UIImage.SymbolConfiguration(font: titleFont.withSize(titleFont.pointSize * 0.75)).applying(UIImage.SymbolConfiguration(weight: .semibold))
            let image = UIImage(systemName: "chevron.up.chevron.down", withConfiguration: symbol)
            if view.image !== image { view.image = image }
            _assign((c.indicatorColorTransformer?(foreground) ?? foreground).resolvedColor(with: traits), to: \.tintColor, of: view)
            if view.superview !== self { addSubview(view) }
            indicatorSize = image?.size ?? .zero
        } else {
            _configIndicator?.removeFromSuperview()
        }
        return _Resolved(configuration: c, foreground: foreground, hasTitle: title != nil, hasSubtitle: subtitle != nil, imageSize: imageSize,
                         indicatorSize: indicatorSize)
    }

    // Layout runs these every pass, so they only touch what changed: the label and image view setters
    // invalidate the intrinsic size, which would ask for another layout on every frame.
    private func _apply(_ text: NSAttributedString, lineBreakMode: NSLineBreakMode, to label: UILabel) {
        if !NSAttributedString._equal(label.attributedText, text) { label.attributedText = text }
        if label.lineBreakMode != lineBreakMode { label.lineBreakMode = lineBreakMode }
        let lines = [.byWordWrapping, .byCharWrapping].contains(lineBreakMode) ? 0 : 1
        if label.numberOfLines != lines { label.numberOfLines = lines }
    }

    private func _assign<V: UIView>(_ color: UIColor?, to keyPath: ReferenceWritableKeyPath<V, UIColor?>, of view: V) {
        let current = view[keyPath: keyPath]
        if current === color || (current != nil && color != nil && current!.isEqual(color)) { return }
        view[keyPath: keyPath] = color
    }

    private var _imageViewIfConfigured: UIImageView? { imageView }
    private var _titleLabelIfConfigured: UILabel? { titleLabel }

    /// The content's frames in a content rect `width` wide (or as wide as needed when nil), from its top left.
    private func _configurationFrames(_ r: _Resolved, width: CGFloat?) -> (image: CGRect, title: CGRect, subtitle: CGRect, indicator: CGRect, size: CGSize) {
        // A menu indicator takes the end of the content; the rest lays out in what's left.
        if r.indicatorSize.width > 0 {
            var inner = r
            inner.indicatorSize = .zero
            let room = r.indicatorSize.width + Self._indicatorPadding
            let f = _configurationFrames(inner, width: width.map { max(0, $0 - room) })
            let size = CGSize(width: f.size.width + room, height: max(f.size.height, r.indicatorSize.height))
            let dy = (size.height - f.size.height) / 2
            let indicator = CGRect(x: size.width - r.indicatorSize.width, y: (size.height - r.indicatorSize.height) / 2,
                                   width: r.indicatorSize.width, height: r.indicatorSize.height)
            return (f.image.offsetBy(dx: 0, dy: dy), f.title.offsetBy(dx: 0, dy: dy), f.subtitle.offsetBy(dx: 0, dy: dy), indicator, size)
        }
        let c = r.configuration
        let horizontal = c.imagePlacement == .leading || c.imagePlacement == .trailing
        let hasText = r.hasTitle || r.hasSubtitle
        let imageSlot = CGSize(width: horizontal ? max(r.imageSize.width, r.hasImage || c.imageReservation > 0 ? c.imageReservation : 0) : r.imageSize.width,
                               height: horizontal ? r.imageSize.height : max(r.imageSize.height, r.hasImage ? c.imageReservation : 0))
        let hasImageSlot = imageSlot.width > 0 || imageSlot.height > 0
        let imagePad = hasImageSlot && hasText ? c._imagePadding ?? traitCollection.theme._control(\.button).size(c.buttonSize).imagePadding : 0
        var textWidth = CGFloat.greatestFiniteMagnitude
        if let width { textWidth = max(0, horizontal ? width - imageSlot.width - imagePad : width) }
        func measure(_ label: UILabel?, _ present: Bool) -> CGSize {
            guard present, let label else { return .zero }
            let s = label.sizeThatFits(CGSize(width: textWidth, height: .greatestFiniteMagnitude))
            return CGSize(width: min(ceil(s.width), textWidth), height: ceil(s.height))
        }
        let titleSize = measure(titleLabel, r.hasTitle)
        let subtitleSize = measure(_subtitleLabel, r.hasSubtitle)
        let gap = r.hasTitle && r.hasSubtitle ? c.titlePadding : 0
        let text = CGSize(width: max(titleSize.width, subtitleSize.width), height: titleSize.height + gap + subtitleSize.height)
        let size = horizontal
            ? CGSize(width: imageSlot.width + imagePad + text.width, height: max(imageSlot.height, text.height))
            : CGSize(width: max(imageSlot.width, text.width), height: imageSlot.height + imagePad + text.height)

        var imageOrigin = CGPoint.zero, textOrigin = CGPoint.zero
        switch c.imagePlacement {
        case .trailing:
            textOrigin = CGPoint(x: 0, y: (size.height - text.height) / 2)
            imageOrigin = CGPoint(x: text.width + imagePad, y: (size.height - imageSlot.height) / 2)
        case .top:
            imageOrigin = CGPoint(x: (size.width - imageSlot.width) / 2, y: 0)
            textOrigin = CGPoint(x: (size.width - text.width) / 2, y: imageSlot.height + imagePad)
        case .bottom:
            textOrigin = CGPoint(x: (size.width - text.width) / 2, y: 0)
            imageOrigin = CGPoint(x: (size.width - imageSlot.width) / 2, y: text.height + imagePad)
        default:
            imageOrigin = CGPoint(x: 0, y: (size.height - imageSlot.height) / 2)
            textOrigin = CGPoint(x: imageSlot.width + imagePad, y: (size.height - text.height) / 2)
        }
        let image = CGRect(x: imageOrigin.x + (imageSlot.width - r.imageSize.width) / 2, y: imageOrigin.y + (imageSlot.height - r.imageSize.height) / 2,
                           width: r.imageSize.width, height: r.imageSize.height)
        var alignment = c.titleAlignment
        if alignment == .automatic { alignment = horizontal && hasImageSlot ? .leading : .center }
        func place(_ s: CGSize, y: CGFloat) -> CGRect {
            let x: CGFloat
            switch alignment {
            case .leading: x = textOrigin.x
            case .trailing: x = textOrigin.x + text.width - s.width
            default: x = textOrigin.x + (text.width - s.width) / 2
            }
            return CGRect(x: x, y: y, width: s.width, height: s.height)
        }
        let title = place(titleSize, y: textOrigin.y)
        let subtitle = place(subtitleSize, y: textOrigin.y + titleSize.height + gap)
        let textAlignment: NSTextAlignment = alignment == .leading ? .natural : alignment == .trailing ? (effectiveUserInterfaceLayoutDirection == .rightToLeft ? .left : .right) : .center
        // Measuring runs on every layout pass (and for every size query): only a change redraws the labels.
        for label in [titleLabel, _subtitleLabel] where label != nil && label!.textAlignment != textAlignment {
            label!.textAlignment = textAlignment
        }
        return (image, title, subtitle, .zero, size)
    }

    private func _insets(_ c: UIButton.Configuration) -> UIEdgeInsets {
        let d = c._contentInsets ?? c._defaultInsets(traitCollection.theme._control(\.button))
        let rtl = effectiveUserInterfaceLayoutDirection == .rightToLeft
        return UIEdgeInsets(top: d.top, left: rtl ? d.trailing : d.leading, bottom: d.bottom, right: rtl ? d.leading : d.trailing)
    }

    /// Whether a narrower width makes the configured button taller: its title or subtitle wraps, as on iOS, so
    /// Auto Layout asks for its height at its solved width.
    var _configurationWraps: Bool {
        guard let c = _configuration else { return false }
        let wraps: (NSLineBreakMode) -> Bool = { $0 == .byWordWrapping || $0 == .byCharWrapping }
        let hasTitle = c.title != nil || c.attributedTitle != nil || title(for: state) != nil || attributedTitle(for: state) != nil
        let hasSubtitle = c.subtitle != nil || c.attributedSubtitle != nil
        return hasTitle && wraps(c.titleLineBreakMode) || hasSubtitle && wraps(c.subtitleLineBreakMode)
    }

    /// The configured button's size: its content plus the content insets, fitting `width` when given.
    func _configurationContentSize(fitting width: CGFloat?) -> CGSize {
        guard let r = _prepareConfiguration() else { return .zero }
        let insets = _insets(r.configuration)
        let content = _configurationFrames(r, width: width.map { max(0, $0 - insets.left - insets.right) }).size
        let minimum = r.configuration._contentInsets == nil ? traitCollection.theme._control(\.button).size(r.configuration.buttonSize).height : 0
        return CGSize(width: ceil(content.width + insets.left + insets.right), height: max(minimum, ceil(content.height + insets.top + insets.bottom)))
    }

    func _layoutConfiguration() {
        guard let r = _prepareConfiguration() else { return }
        let c = r.configuration
        let insets = _insets(c)
        let content = bounds.inset(by: insets)
        let fill = contentHorizontalAlignment == .fill
        var frames = _configurationFrames(r, width: content.width)
        if fill { frames.size.width = content.width }
        let size = frames.size
        var x: CGFloat
        switch effectiveContentHorizontalAlignment {
        case .left, .leading: x = content.minX
        case .right, .trailing: x = content.maxX - size.width
        case .fill: x = content.minX
        default: x = content.minX + (content.width - size.width) / 2
        }
        var y: CGFloat
        switch contentVerticalAlignment {
        case .top, .fill: y = content.minY
        case .bottom: y = content.maxY - size.height
        default: y = content.minY + (content.height - size.height) / 2
        }
        x = x.rounded(); y = y.rounded()
        // RTL mirrors the content's own layout (image on the leading side is on the right).
        let rtl = effectiveUserInterfaceLayoutDirection == .rightToLeft
        func place(_ f: CGRect) -> CGRect {
            let local = rtl ? CGRect(x: size.width - f.maxX, y: f.minY, width: f.width, height: f.height) : f
            return local.offsetBy(dx: x, dy: y)
        }
        if let spinner = _configActivityIndicator, spinner.superview === self {
            spinner.frame = place(frames.image)
        } else if r.hasImage {
            imageView?.frame = place(frames.image)
        }
        if r.hasTitle { titleLabel?.frame = place(frames.title) }
        if r.indicatorSize.width > 0 { _configIndicator?.frame = place(frames.indicator) }
        if r.hasSubtitle { _subtitleLabel?.frame = place(frames.subtitle) }

        if let background = _configBackground {
            let b = c.background.backgroundInsets
            let bgInsets = UIEdgeInsets(top: b.top, left: rtl ? b.trailing : b.leading, bottom: b.bottom, right: rtl ? b.leading : b.trailing)
            let frame = bounds.inset(by: bgInsets).insetBy(dx: -c.background.strokeOutset, dy: -c.background.strokeOutset)
            let theme = traitCollection.theme, style = theme._control(\.button)
            let radius = min(c._cornerRadius(for: frame.size, theme: theme), frame.height / 2, frame.width / 2)
            let place = { [_stateLayer] in
                background.frame = frame
                background.layer.cornerRadius = radius
                _stateLayer?.layout(frame, cornerRadius: radius)
            }
            // The corners move when a state changes them, not with the button's size or look.
            if window != nil, background.frame == frame, background.layer.cornerRadius != radius, style.medium.pressedCorner != nil {
                _animate(\.buttonShape, options: [.beginFromCurrentState, .allowUserInteraction], animations: place)
            } else {
                place()
            }
            _configBackgroundImageView?.frame = background.bounds
            c.background.customView?.frame = background.bounds
        }
    }

    /// Back to the classic look: drops the configuration's own views.
    func _removeConfigurationViews() {
        _configBackground?.removeFromSuperview()
        _configBackground = nil
        _configBackgroundImageView = nil
        _subtitleLabel?.removeFromSuperview()
        _configActivityIndicator?.stopAnimating()
        _configActivityIndicator?.removeFromSuperview()
        _configActivityIndicator = nil
        _configIndicator?.removeFromSuperview()
        _configIndicator = nil
        _removeStateLayer()
        setNeedsLayout()
    }
}

import Foundation
import CoreGraphics
import QuartzCore
import UIKitFoundationShims
import FoundationNetworking
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport

/// A button: either classic, with per-state titles, colors and images laid out in a title label and image
/// view (and the system types' glyphs: close, info, contact add), or configured with a
/// `UIButton.Configuration` (see `UIButton+Configuration.swift`), which then decides its content and look.
/// The theme has the configurations' sizes, corners and colors, the system types' title font and glyphs, and
/// whether a press dims the content or shows a state layer (`UITheme.Controls.Button`). Custom buttons without a
/// configuration look the same in every theme.
@preconcurrency @MainActor open class UIButton: UIControl, UISpringLoadedInteractionSupporting, UIAccessibilityContentSizeCategoryImageAdjusting {
    private var _type: UIButton.ButtonType = .custom
    private var _titles: [UInt: String] = [:]
    private var _attributedTitles: [UInt: NSAttributedString] = [:]
    private var _titleColors: [UInt: UIColor] = [:]
    private var _shadowColors: [UInt: UIColor] = [:]
    private var _images: [UInt: UIImage] = [:]
    private var _backgroundImages: [UInt: UIImage] = [:]
    private var _titleLabel: UILabel?
    private var _imageView: UIImageView?
    private var _backgroundView: UIImageView?

    // Configuration state; `UIButton+Configuration.swift` lays it out and draws it.
    var _configuration: UIButton.Configuration?
    var _needsConfigurationUpdate = false
    var _isUpdatingConfiguration = false
    var _subtitleLabel: UILabel?
    var _configBackground: UIView?
    var _configBackgroundImageView: UIImageView?
    var _configActivityIndicator: UIActivityIndicatorView?
    /// The pop-up (or pull-down) indicator a configured menu button shows after its title.
    var _configIndicator: UIImageView?
    /// Over the background and behind the content, in themes that have it.
    private(set) var _stateLayer: _ControlStateLayer?
    /// The theme's title font while the title label has it: the app hasn't set one.
    private var _themeTitleFont: UIFont?
    private var _appliedStyle = UITheme.current._control(\.button)
    private var _symbolConfigurations = _PerState<UIImage.SymbolConfiguration>()

    public override init(frame: CGRect) { super.init(frame: frame) }
    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        if let type = coder._interfaceBuilderValue("buttonType", as: UIButton.ButtonType.self) { _type = type == .roundedRect ? .system : type }
    }

    public convenience init(type buttonType: UIButton.ButtonType) {
        self.init(frame: .zero)
        _type = buttonType == .roundedRect ? .system : buttonType
    }

    public convenience init(type buttonType: UIButton.ButtonType = .system, primaryAction: UIAction?) {
        self.init(type: buttonType)
        if let primaryAction { _apply(primaryAction) }
    }

    public convenience init(frame: CGRect, primaryAction: UIAction?) {
        self.init(frame: frame)
        _type = .system
        if let primaryAction { _apply(primaryAction) }
    }

    /// As on iOS, a primary action's title and image become the button's.
    private func _apply(_ action: UIAction) {
        if !action.title.isEmpty { setTitle(action.title, for: .normal) }
        if let image = action.image { setImage(image, for: .normal) }
        addAction(action, for: .primaryActionTriggered)
    }

    open class func systemButton(with image: UIImage, target: Any?, action: Selector?) -> Self {
        // `init(coder:)` is the required initializer every subclass has.
        let button = self.init(coder: NSCoder())!
        button._type = .system
        button.setImage(image, for: .normal)
        if let action { button.addTarget(target, action: action, for: .touchUpInside) }
        return button
    }

    open var buttonType: UIButton.ButtonType { _type }
    private var _isSystem: Bool { _type != .custom }

    // MARK: Configuration

    @preconcurrency @MainActor public convenience init(configuration: UIButton.Configuration, primaryAction: UIAction? = nil) {
        self.init(type: .system)
        self.configuration = configuration
        if let primaryAction {
            if self.configuration?.title == nil, !primaryAction.title.isEmpty { self.configuration?.title = primaryAction.title }
            if self.configuration?.image == nil, let image = primaryAction.image { self.configuration?.image = image }
            addAction(primaryAction, for: .primaryActionTriggered)
        }
    }

    /// The button's configuration; setting one makes the button draw it, nil goes back to the classic look.
    @preconcurrency @MainActor public var configuration: UIButton.Configuration? {
        get { _configuration }
        set {
            let wasConfigured = _configuration != nil
            _configuration = newValue
            if newValue == nil, wasConfigured { _removeConfigurationViews() }
            if newValue != nil {
                _backgroundView?.removeFromSuperview()
                _backgroundView = nil
            }
            invalidateIntrinsicContentSize()
            // A handler setting the configuration doesn't ask for another update.
            if !_isUpdatingConfiguration { setNeedsUpdateConfiguration() } else { setNeedsLayout() }
            _AccessibilityTree.setNeedsUpdate()
        }
    }

    open var configurationUpdateHandler: UIButton.ConfigurationUpdateHandler? { didSet { setNeedsUpdateConfiguration() } }
    /// Whether the button shows `configuration.updated(for: self)`, so its colors follow its state. When false
    /// it shows the configuration exactly as set, and the update handler is where to change it for the state.
    open var automaticallyUpdatesConfiguration = true { didSet { setNeedsLayout() } }

    /// Asks for `updateConfiguration()` before the next layout.
    open func setNeedsUpdateConfiguration() {
        _needsConfigurationUpdate = true
        setNeedsLayout()
    }

    /// Calls `configurationUpdateHandler`; override it to update the configuration for the state yourself
    /// (call `super`). The button then shows `configuration.updated(for:)`.
    open func updateConfiguration() {
        _needsConfigurationUpdate = false
        guard let handler = configurationUpdateHandler else { return }
        _isUpdatingConfiguration = true
        handler(self)
        _isUpdatingConfiguration = false
    }

    /// The configuration's subtitle label (nil for classic buttons).
    open var subtitleLabel: UILabel? { _configuration == nil ? nil : _subtitleLabel }

    open var role: UIButton.Role = .normal { didSet { setNeedsUpdateConfiguration() } }

    open var preferredBehavioralStyle: UIBehavioralStyle = .automatic
    open var behavioralStyle: UIBehavioralStyle { .pad }

    /// Stored per state; symbol images aren't available here, so nothing applies them.
    open func setPreferredSymbolConfiguration(_ configuration: UIImage.SymbolConfiguration?, forImageIn state: UIControl.State) {
        _symbolConfigurations[exactly: state] = configuration
        _appearanceDidSet(_AppearanceKey(slot: .buttonSymbolConfiguration, a: Int(state.rawValue))) {
            ($0 as? UIButton)?.setPreferredSymbolConfiguration(configuration, forImageIn: state)
        }
    }
    open func preferredSymbolConfigurationForImage(in state: UIControl.State) -> UIImage.SymbolConfiguration? {
        _symbolConfigurations[exactly: state]
    }
    open var currentPreferredSymbolConfiguration: UIImage.SymbolConfiguration? { _symbolConfigurations.value(for: state) }

    open var adjustsImageWhenHighlighted = true
    open var adjustsImageWhenDisabled = true
    open var showsTouchWhenHighlighted = false
    open var reversesTitleShadowWhenHighlighted = false
    open var changesSelectionAsPrimaryAction = false { didSet { _showSelectedMenuElement() } }
    /// Setting a menu turns the context menu interaction on: a long press shows it, or a tap with
    /// `showsMenuAsPrimaryAction` (Interaction/UIContextMenuInteraction.swift).
    open var menu: UIMenu? {
        get { _controlMenu }
        set {
            _controlMenu = newValue
            isContextMenuInteractionEnabled = newValue != nil
            _showSelectedMenuElement()
        }
    }
    open var preferredMenuElementOrder: UIContextMenuConfiguration.ElementOrder = .automatic
    /// Stored; Android has no pointer effects (see `UIPointerInteraction`).
    open var isPointerInteractionEnabled = false
    @preconcurrency @MainActor public var pointerStyleProvider: UIButton.PointerStyleProvider?
    open var isSpringLoaded = false
    open var adjustsImageSizeForAccessibilityContentSizeCategory = false
    open var isHeld: Bool { false }
    open var isHovered: Bool { false }

    open var contentEdgeInsets: UIEdgeInsets = .zero {
        didSet {
            _changed()
            _appearanceDidSet(.buttonContentEdgeInsets, \UIButton.contentEdgeInsets)
        }
    }
    open var titleEdgeInsets: UIEdgeInsets = .zero { didSet { _changed() } }
    open var imageEdgeInsets: UIEdgeInsets = .zero { didSet { _changed() } }

    open override var tintColor: UIColor! {
        get { super.tintColor }
        set { super.tintColor = newValue }
    }

    open override func tintColorDidChange() {
        super.tintColorDidChange()
        setNeedsLayout()
    }

    open override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        _typeGlyph = nil
        _updateStyle()
        invalidateIntrinsicContentSize()
        setNeedsLayout()
    }

    private func _updateStyle() {
        let style = traitCollection.theme._control(\.button)
        guard style != _appliedStyle else { return }
        _appliedStyle = style
        if let label = _titleLabel, let font = _themeTitleFont, label.font === font { _setThemeTitleFont(of: label) }
        invalidateIntrinsicContentSize()
        setNeedsLayout()
    }

    private func _setThemeTitleFont(of label: UILabel) {
        let title = _isSystem ? traitCollection.theme._control(\.button).title : UITheme.Controls.iOS.button.title
        let font = UIFont.systemFont(ofSize: title.size, weight: title.weight)
        label.font = font
        _themeTitleFont = font
    }

    /// The close glyph's colors are resolved for the traits when it's drawn, and a button's traits are only
    /// known once it's in a window.
    open override func didMoveToWindow() {
        super.didMoveToWindow()
        _updateStyle()
        guard _typeGlyph != nil, window != nil else { return }
        _typeGlyph = nil
        setNeedsLayout()
    }

    override func _controlStateDidChange() {
        super._controlStateDidChange()
        if _configuration != nil || configurationUpdateHandler != nil {
            // A state change always asks for an update (the handler runs); `automaticallyUpdatesConfiguration`
            // only decides whether the button also applies `updated(for:)` itself.
            setNeedsUpdateConfiguration()
            return
        }
        _updateContent()
    }

    private func _changed() {
        // As on iOS, the subviews show the new title or image at once: code that measures
        // `titleLabel?.intrinsicContentSize` right after `setTitle` gets the new title's size.
        _updateContent()
        invalidateIntrinsicContentSize()
        setNeedsLayout()
    }

    // MARK: Per-state values

    /// The value for the current state, falling back to `.normal`, as on iOS.
    private func _value<T>(_ table: [UInt: T], for state: UIControl.State) -> T? {
        if let v = table[state.rawValue] { return v }
        if state.contains(.selected), state.contains(.highlighted), let v = table[UIControl.State.selected.rawValue] { return v }
        return table[UIControl.State.normal.rawValue]
    }

    open func setTitle(_ title: String?, for state: UIControl.State) {
        _titles[state.rawValue] = title
        _changed()
    }
    open func title(for state: UIControl.State) -> String? { _value(_titles, for: state) }

    open func setAttributedTitle(_ title: NSAttributedString?, for state: UIControl.State) {
        _attributedTitles[state.rawValue] = title
        _changed()
    }
    open func attributedTitle(for state: UIControl.State) -> NSAttributedString? { _value(_attributedTitles, for: state) }

    open func setTitleColor(_ color: UIColor?, for state: UIControl.State) {
        _titleColors[state.rawValue] = color
        setNeedsLayout()
        _appearanceDidSet(_AppearanceKey(slot: .buttonTitleColor, a: Int(state.rawValue))) {
            ($0 as? UIButton)?.setTitleColor(color, for: state)
        }
    }
    open func titleColor(for state: UIControl.State) -> UIColor? { _value(_titleColors, for: state) ?? _defaultTitleColor(for: state) }

    open func setTitleShadowColor(_ color: UIColor?, for state: UIControl.State) {
        _shadowColors[state.rawValue] = color
        setNeedsLayout()
        _appearanceDidSet(_AppearanceKey(slot: .buttonTitleShadowColor, a: Int(state.rawValue))) {
            ($0 as? UIButton)?.setTitleShadowColor(color, for: state)
        }
    }
    open func titleShadowColor(for state: UIControl.State) -> UIColor? { _value(_shadowColors, for: state) }

    open func setImage(_ image: UIImage?, for state: UIControl.State) {
        _images[state.rawValue] = image
        _changed()
    }
    open func image(for state: UIControl.State) -> UIImage? { _value(_images, for: state) }

    open func setBackgroundImage(_ image: UIImage?, for state: UIControl.State) {
        _backgroundImages[state.rawValue] = image
        _changed()
        _appearanceDidSet(_AppearanceKey(slot: .buttonBackgroundImage, a: Int(state.rawValue))) {
            ($0 as? UIButton)?.setBackgroundImage(image, for: state)
        }
    }
    open func backgroundImage(for state: UIControl.State) -> UIImage? { _value(_backgroundImages, for: state) }

    /// The color a template image is drawn in. As on iOS, the button's tint, whatever the title color (measured on an
    /// iOS 27 simulator); a disabled system button's disabled color. Bar buttons color their images as their titles.
    func _imageTintColor(for state: UIControl.State) -> UIColor {
        _isSystem && state.contains(.disabled) ? _defaultTitleColor(for: state) ?? tintColor : tintColor
    }

    func _defaultTitleColor(for state: UIControl.State) -> UIColor? {
        if _isSystem {
            if state.contains(.disabled) {
                return traitCollection.theme._control(\.button).palette?.plain.content.resolved(.disabled, with: traitCollection) ?? .tertiaryLabel
            }
            return tintColor
        }
        return .white
    }

    open var currentTitle: String? {
        if let c = _configuration, title(for: state) == nil, attributedTitle(for: state) == nil {
            return c.title ?? c.attributedTitle.map { String($0.characters) }
        }
        return title(for: state) ?? attributedTitle(for: state)?.string
    }
    open var currentAttributedTitle: NSAttributedString? {
        if let c = _configuration, title(for: state) == nil, attributedTitle(for: state) == nil {
            return c.attributedTitle.map { _UIKitAttributedText.nsAttributedString($0, defaults: [:]) }
        }
        return attributedTitle(for: state)
    }
    open var currentTitleColor: UIColor { titleColor(for: state) ?? .white }
    open var currentTitleShadowColor: UIColor? { titleShadowColor(for: state) }
    open var currentImage: UIImage? {
        if let c = _configuration { return image(for: state) ?? c.image }
        return image(for: state) ?? _typeGlyphImage
    }
    open var currentBackgroundImage: UIImage? { backgroundImage(for: state) }

    // MARK: Subviews

    open var titleLabel: UILabel? {
        if let _titleLabel { return _titleLabel }
        let label = UILabel()
        _setThemeTitleFont(of: label)
        label.lineBreakMode = .byTruncatingMiddle
        label.textAlignment = .center
        // As on iOS, a button's title casts its title shadow color straight under itself, not a point above as a
        // plain label's does.
        label._withoutAppearanceTracking { label.shadowOffset = .zero }
        _titleLabel = label
        return label
    }

    open var imageView: UIImageView? {
        if let _imageView { return _imageView }
        let view = UIImageView()
        view.contentMode = .center
        _imageView = view
        return view
    }

    /// Puts the current state's content into the subviews, adding or removing them as needed.
    private var _showsAttributedTitle = false

    private func _updateContent() {
        guard _configuration == nil else { return }
        let state = self.state
        if let background = backgroundImage(for: state) {
            if _backgroundView == nil {
                let v = UIImageView()
                v.contentMode = .scaleToFill
                _backgroundView = v
                insertSubview(v, at: 0)
            }
            if _backgroundView?.image !== background { _backgroundView?.image = background }
        } else {
            _backgroundView?.removeFromSuperview()
            _backgroundView = nil
        }

        if let image = currentImage, let view = imageView {
            // Only touch what changed: these setters ask for another layout pass.
            let shown = _isSystem && image.renderingMode == .automatic ? image.withRenderingMode(.alwaysTemplate) : image
            if view.image !== shown, !(view.image.map { $0.cgImage === shown.cgImage && $0.renderingMode == shown.renderingMode } ?? false) {
                view.image = shown
            }
            let tint = _imageTintColor(for: state)
            if !(view.tintColor?.isEqual(tint) ?? false) { view.tintColor = tint }
            if view.superview !== self { addSubview(view) }
        } else {
            _imageView?.removeFromSuperview()
        }

        let attributed = currentAttributedTitle
        let plain = title(for: state)
        if attributed != nil || plain != nil, let label = titleLabel {
            if let attributed {
                if !_showsAttributedTitle || !NSAttributedString._equal(label.attributedText, attributed) { label.attributedText = attributed }
            } else if _showsAttributedTitle || label.text != plain {
                label.text = plain
            }
            _showsAttributedTitle = attributed != nil
            let color = titleColor(for: state) ?? .label
            if !(label.textColor?.isEqual(color) ?? false) { label.textColor = color }
            let shadow = titleShadowColor(for: state)
            if !(label.shadowColor?.isEqual(shadow) ?? (shadow == nil)) { label.shadowColor = shadow }
            if label.superview !== self { addSubview(label) }
        } else {
            _titleLabel?.removeFromSuperview()
        }

        // System buttons fade their content while pressed, or show a state layer; custom ones darken their image.
        if _isSystem { _updateStateLayer(above: _backgroundView, isShown: true, color: titleColor(for: state) ?? tintColor) }
        let alpha = _isSystem ? _pressedContentAlpha : 1
        _titleLabel?.alpha = alpha
        _imageView?.alpha = _isSystem ? alpha : (isHighlighted && adjustsImageWhenHighlighted ? 0.6 : 1)
        if !isEnabled, !_isSystem, adjustsImageWhenDisabled { _imageView?.alpha = 0.4 }
    }

    // MARK: State layer

    /// The content's opacity while a system button is pressed. With a state layer it doesn't fade.
    var _pressedContentAlpha: CGFloat { isHighlighted && traitCollection.theme._control(\.stateLayer) == .none ? 0.2 : 1 }

    func _updateStateLayer(above background: UIView?, isShown: Bool, color: UIColor) {
        guard isShown, traitCollection.theme._control(\.stateLayer) != .none else { return _removeStateLayer() }
        let layer = _stateLayer ?? _ControlStateLayer()
        _stateLayer = layer
        if layer.superview !== self {
            if let background, background.superview === self { insertSubview(layer, aboveSubview: background) } else { insertSubview(layer, at: 0) }
        }
        layer.update(for: self, color: color.resolvedColor(with: traitCollection))
    }

    func _removeStateLayer() {
        _stateLayer?.removeFromSuperview()
        _stateLayer = nil
    }

    /// The state layer of a button without a configuration. Where the button has a background of its own it covers that.
    /// Otherwise it's a capsule as large as Material's text or icon button, which reaches past the bounds where they're
    /// smaller.
    private func _layoutStateLayer(content: CGRect) {
        guard let _stateLayer else { return }
        if _backgroundView != nil || (backgroundColor?._resolved._a ?? 0) > 0 || layer.borderWidth > 0 {
            return _stateLayer.layout(bounds, cornerRadius: layer.cornerRadius)
        }
        let style = traitCollection.theme._control(\.button), side = style.medium.height
        var frame = bounds
        if !content.isEmpty {
            let outset = _titleLabel?.superview === self ? style.titleOutset : 0
            frame = frame.union(content.insetBy(dx: -max(outset, (side - content.width) / 2), dy: 0))
        }
        frame = frame.insetBy(dx: 0, dy: min(0, (frame.height - side) / 2))
        _stateLayer.layout(frame, cornerRadius: min(frame.width, frame.height) / 2)
    }

    override var _hasMinimumTouchTarget: Bool { _isSystem || _configuration != nil }

    // MARK: Layout

    /// System buttons get iOS's padding around their content.
    private var _contentInsets: UIEdgeInsets {
        if contentEdgeInsets != .zero || !_isSystem || _typeGlyphImage != nil && currentTitle == nil { return contentEdgeInsets }
        return UIEdgeInsets(top: 6, left: 0, bottom: 6, right: 0)
    }

    private var _titleSize: CGSize {
        guard currentTitle != nil || currentAttributedTitle != nil, let label = _titleLabel ?? titleLabel else { return .zero }
        if label.text == nil { _updateContent() }
        return label.sizeThatFits(CGSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude))
    }

    private var _imageSize: CGSize { currentImage?.size ?? .zero }

    // MARK: System types' glyphs

    var _typeGlyph: UIImage?

    /// The glyph `.close`, `.detailDisclosure`, `.infoLight`, `.infoDark` and `.contactAdd` buttons show when
    /// no image is set, drawn in place of iOS's symbols: templates tinted like the title, except the close
    /// button's gray circle.
    private var _typeGlyphImage: UIImage? {
        guard [.close, .detailDisclosure, .infoLight, .infoDark, .contactAdd].contains(_type), image(for: .normal) == nil else { return nil }
        if let _typeGlyph { return _typeGlyph }
        let traits = traitCollection, style = traits.theme._control(\.button)
        let image: UIImage
        let side = style.glyphSize, size = CGSize(width: side, height: side)
        switch _type {
        case .close:
            let side = style.closeSize, size = CGSize(width: side, height: side)
            let cross = style.close.resolved(with: traits)
            let disc = style.closeDisc?.resolved(with: traits)
            image = _controlImage(size: size) { rect in
                if let disc {
                    _ControlGlyph.closeCircle(in: rect, diameter: side, fill: disc, cross: cross)
                } else {
                    // Material's close icon: 14 units of 24, with lines 2 wide.
                    _ControlGlyph.cross(in: rect, length: side * 14 / 24, width: side / 12, color: cross)
                }
            }
                .withRenderingMode(.alwaysOriginal)
        case .contactAdd:
            image = _controlImage(size: size) { _ControlGlyph.plusCircle(in: $0, diameter: side, color: .black) }
                .withRenderingMode(.alwaysTemplate)
        default:
            image = _controlImage(size: size) { _ControlGlyph.info(in: $0, diameter: side, color: .black) }
                .withRenderingMode(.alwaysTemplate)
        }
        _typeGlyph = image
        return image
    }

    open func backgroundRect(forBounds bounds: CGRect) -> CGRect { bounds }
    open func contentRect(forBounds bounds: CGRect) -> CGRect { bounds.inset(by: _contentInsets) }

    /// The image and title side by side (image first), aligned in the content rect.
    private func _contentFrames(_ content: CGRect) -> (image: CGRect, title: CGRect) {
        var image = _imageSize, title = _titleSize
        // As on iOS, the title keeps its fitted height and is narrowed only to the width its insets leave.
        let insets = titleEdgeInsets
        title.width = min(title.width, max(0, content.width - image.width - insets.left - insets.right))
        if contentVerticalAlignment == .fill { image.height = max(image.height, content.height); title.height = content.height }
        let width = image.width + title.width
        var x: CGFloat
        switch effectiveContentHorizontalAlignment {
        case .left, .leading: x = content.minX
        case .right, .trailing: x = content.maxX - width
        case .fill:
            x = content.minX
            title.width = max(0, content.width - image.width - insets.left - insets.right)
        default: x = content.minX + (content.width - width) / 2
        }
        func y(_ h: CGFloat) -> CGFloat {
            switch contentVerticalAlignment {
            case .top, .fill: return content.minY
            case .bottom: return content.maxY - h
            default: return content.minY + (content.height - h) / 2
            }
        }
        let imageRect = CGRect(x: x, y: y(image.height), width: image.width, height: image.height)
        x += image.width
        var titleRect = CGRect(x: x, y: y(title.height), width: title.width, height: title.height)
        // The title sits in the rect its insets leave: at its leading or trailing edge, or centered in it.
        switch effectiveContentHorizontalAlignment {
        case .left, .leading, .fill: titleRect.origin.x += insets.left
        case .right, .trailing: titleRect.origin.x -= insets.right
        default: titleRect.origin.x += (insets.left - insets.right) / 2
        }
        switch contentVerticalAlignment {
        case .top: titleRect.origin.y += insets.top
        case .bottom: titleRect.origin.y -= insets.bottom
        case .fill: titleRect = titleRect.inset(by: UIEdgeInsets(top: insets.top, left: 0, bottom: insets.bottom, right: 0))
        default: titleRect.origin.y += (insets.top - insets.bottom) / 2
        }
        return (imageRect.inset(by: imageEdgeInsets), titleRect)
    }

    open func imageRect(forContentRect contentRect: CGRect) -> CGRect { _contentFrames(contentRect).image }
    open func titleRect(forContentRect contentRect: CGRect) -> CGRect { _contentFrames(contentRect).title }

    open override func layoutSubviews() {
        super.layoutSubviews()
        if _needsConfigurationUpdate { updateConfiguration() }
        if _configuration != nil {
            _layoutConfiguration()
            return
        }
        _updateContent()
        let content = contentRect(forBounds: bounds)
        _backgroundView?.frame = backgroundRect(forBounds: bounds)
        if let v = _imageView, v.superview === self { v.frame = imageRect(forContentRect: content) }
        if let l = _titleLabel, l.superview === self { l.frame = titleRect(forContentRect: content) }
        if _stateLayer != nil {
            let shown = [_imageView, _titleLabel].compactMap { $0?.superview === self ? $0?.frame : nil }
            _layoutStateLayer(content: shown.reduce(CGRect.null) { $0.union($1) })
        }
    }

    open override var intrinsicContentSize: CGSize {
        if _configuration != nil { return _configurationContentSize(fitting: nil) }
        let image = _imageSize, title = _titleSize, insets = _contentInsets
        var size = CGSize(width: image.width + title.width + insets.left + insets.right,
                          height: max(image.height, title.height) + insets.top + insets.bottom)
        if let bg = currentBackgroundImage?.size {
            size.width = max(size.width, bg.width)
            size.height = max(size.height, bg.height)
        }
        return CGSize(width: ceil(size.width), height: ceil(size.height))
    }

    open override func sizeThatFits(_ size: CGSize) -> CGSize {
        if _configuration != nil { return _configurationContentSize(fitting: size.width > 0 ? size.width : nil) }
        return intrinsicContentSize
    }

    // MARK: Accessibility

    /// The title, then a configuration's subtitle. A button with no title reads its catalog image's name, its
    /// underscores read as spaces, as iOS does ("icon_close_24" reads "icon close 24"); a system type's glyph (close,
    /// info, add) reads as iOS names it.
    open override var accessibilityLabel: String? {
        get {
            if let explicit: String = _ax("label") { return explicit }
            var parts: [String] = []
            if let title = currentTitle, !title.isEmpty { parts.append(title) }
            if let c = _configuration, let subtitle = c.subtitle ?? c.attributedSubtitle.map({ String($0.characters) }), !subtitle.isEmpty {
                parts.append(subtitle)
            }
            if !parts.isEmpty { return parts.joined(separator: ", ") }
            if let label = super.accessibilityLabel { return label }
            if let name = (currentImage ?? _configuration?.image)?._name, !name.isEmpty {
                return name.replacingOccurrences(of: "_", with: " ")
            }
            guard _configuration == nil, _typeGlyphImage != nil else { return nil }
            switch _type {
            case .close: return "Close"
            case .contactAdd: return "Add"
            default: return "More Info"
            }
        }
        set { super.accessibilityLabel = newValue }
    }

    /// A tap on a button goes to the button, not to a single-tap recognizer on an ancestor.
    override var _defaultActionIsSingleTap: Bool { true }

    // MARK: Touches

    open override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        let inside = touches.first.map { bounds.insetBy(dx: -70, dy: -70).contains($0.location(in: self)) } ?? false
        let menuIsPrimary = showsMenuAsPrimaryAction && menu != nil
        // A pop-up button (a menu that changes selection) selects a menu element, not the button.
        if changesSelectionAsPrimaryAction, inside, !menuIsPrimary { isSelected.toggle() }
        if menuIsPrimary, inside {
            // The menu is the primary action. Its recognizer normally shows it as the finger comes down, so
            // the control never tracks the touch (Interaction/UIContextMenuInteraction.swift); a touch that got
            // here anyway shows it instead of sending the button's actions, ending as a cancelled touch.
            super.touchesCancelled(touches, with: event)
            _ = _presentMenuAsPrimaryAction()
            return
        }
        super.touchesEnded(touches, with: event)
    }

    // MARK: @generated stubs begin UIButton
    // MARK: @generated stubs end
}

extension UIButton.ButtonType {
    /// Deprecated on iOS, where it's the same as `.system`.
    public static var roundedRect: UIButton.ButtonType { .system }
}

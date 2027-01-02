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

/// A table row: `contentView` for the row's content (the built-in `textLabel`, `detailTextLabel` and
/// `imageView`, a `contentConfiguration`'s view, or the app's own subviews), the accessory, the
/// selection background and the separator. `UITableView` sizes, positions and reuses it.
@preconcurrency @MainActor open class UITableViewCell: UIView, UIGestureRecognizerDelegate {

    // MARK: Init

    public init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        _style = style
        _reuseIdentifier = reuseIdentifier
        super.init(frame: CGRect(x: 0, y: 0, width: 320, height: 44))
        _cellSetup()
    }

    public required init?(coder: NSCoder) {
        _style = coder._interfaceBuilderValue("cellStyle") ?? .default
        _reuseIdentifier = coder._interfaceBuilderValue("reuseIdentifier")
        super.init(coder: coder)
        _cellSetup()
    }

    public override convenience init(frame: CGRect) {
        self.init(style: .default, reuseIdentifier: nil)
        self.frame = frame
    }

    /// How `UITableView` makes a cell of a registered class (Swift can only construct a class from a
    /// metatype through a `required` initializer). Subclasses inherit it as long as they declare no
    /// designated initializers, or override `init(style:reuseIdentifier:)` (and `init(coder:)`).
    public required convenience init(_reuseIdentifier identifier: String) {
        self.init(style: .default, reuseIdentifier: identifier)
        _reuseIdentifier = identifier
    }

    private func _cellSetup() {
        clipsToBounds = true
        _contentView.frame = bounds
        addSubview(_contentView)
        _separatorView.isUserInteractionEnabled = false
        _separatorView.isHidden = true
        addSubview(_separatorView)
    }

    // MARK: Identity

    private let _style: UITableViewCell.CellStyle
    var _reuseIdentifier: String?
    open var reuseIdentifier: String? { _reuseIdentifier }

    /// The table showing the cell, and how it presents it (set by the table at layout).
    weak var _tableView: UITableView?
    var _tableStyle: UITableView.Style = .plain { didSet { if _tableStyle != oldValue { setNeedsLayout() } } }

    // MARK: Theme

    private var _ownLook: _ListLook?
    /// The theme's list style: the table's, which gives it to its cells, or the cell's own.
    var _look: _ListLook {
        get {
            if let look = _ownLook { return look }
            let look = _ListLook.of(self)
            _ownLook = look
            return look
        }
        set {
            guard newValue !== _ownLook else { return }
            let isChange = _ownLook != nil || newValue.style.selection != nil || newValue.style.content != nil
            _ownLook = newValue
            if isChange { _lookDidChange() }
        }
    }

    private func _lookDidChange() {
        _styleValueLabel()
        _accessoryGlyph?.setNeedsDisplay()
        _editControl?.setNeedsDisplay()
        _reorderControl?.setNeedsDisplay()
        if _selectedBackgroundIsDefault {
            _selectedBackgroundView?.removeFromSuperview()
            _selectedBackgroundView = nil
        }
        _updateSelectionAppearance(animated: false)
        if _contentConfiguration != nil || _backgroundConfiguration != nil || configurationUpdateHandler != nil { setNeedsUpdateConfiguration() }
        setNeedsLayout()
    }

    /// The row's place in an inset grouped section whose rows are segments (`UITheme.Controls.List.segments`).
    struct _Segment: Equatable { var isFirst, isLast, isJoined: Bool }
    var _segment: _Segment? { didSet { if _segment != oldValue { _applyCorners() } } }

    /// A background configuration is drawn by its own view, which then has the corners: a clip rounds all four corners
    /// alike, which would cut off the smaller ones.
    private func _applyCorners() {
        let radii = _segment.map {
            _look.corners(isFirst: $0.isFirst, isLast: $0.isLast, isActive: _isActive, isJoined: $0.isJoined)
        }
        layer._setListCorners(_backgroundConfigurationView == nil ? radii : nil)
        _backgroundConfigurationView?._listRadii = radii
    }

    /// What the built-in labels and the accessory have on the row's selected or dragged background.
    private(set) var _activeContent: UITheme.StyleColor?
    private var _activeLabelColor: UIColor?
    private var _restingLabelColors: [ObjectIdentifier: UIColor] = [:]

    /// Gives the labels that have UIKit's colors the theme's for the row's state, and their own back after it.
    private func _updateActiveContent() {
        let content = selectionStyle == .none && !_isReordering ? nil : _look.content(isSelected: _isSelected, isDragged: _isReordering)
        guard content != _activeContent || content != nil else { return }
        let old = _activeLabelColor, isChange = content != _activeContent
        _activeContent = content
        if isChange { _activeLabelColor = content?.dynamic }
        for label in [_textLabel, _detailTextLabel] {
            guard let label, label.highlightedTextColor == nil, let shown = label.textColor else { continue }
            let key = ObjectIdentifier(label)
            let resting: UIColor
            if let old, shown === old, let saved = _restingLabelColors[key] {
                resting = saved
            } else if _look.isLabelColor(shown) {
                resting = shown
            } else {
                continue
            }
            _restingLabelColors[key] = content == nil ? nil : resting
            let color = _activeLabelColor ?? resting
            if color !== shown { label._withoutAppearanceTracking { label.textColor = color } }
        }
        guard isChange else { return }
        _accessoryGlyph?.setNeedsDisplay()
        _reorderControl?.setNeedsDisplay()
    }

    var _backgroundRadii: SIMD4<Float>? { _backgroundConfigurationView?._listRadii }

    private var _isActive: Bool { (_isSelected || _isHighlighted) && selectionStyle != .none || _isReordering }

    /// Called before a dequeued cell is handed back to the data source. Overrides must call `super`.
    open func prepareForReuse() {}

    // MARK: Content

    private var _contentView: UIView = _UITableViewCellContentView(frame: .zero)
    open var contentView: UIView { _contentView }
    /// Whether an accessory sits past `contentView`'s trailing edge.
    private var _contentHasTrailingAccessory = false

    /// Puts a content view of another class in place of the cell's own, as nib loading does for a document whose
    /// content view has a custom class: it gets the old one's margins, and what the old one held moves into it.
    func _replaceContentView(with view: UIView) {
        guard view !== _contentView else { return }
        let old = _contentView
        for sub in old.subviews { view.addSubview(sub) }
        view.frame = old.frame
        view.layoutMargins = old.layoutMargins
        if let i = subviews.firstIndex(where: { $0 === old }) { insertSubview(view, at: i) } else { addSubview(view) }
        old.removeFromSuperview()
        _contentView = view
    }

    private var _textLabel: UILabel?
    private var _detailTextLabel: UILabel?
    private var _imageView: UIImageView?

    /// The built-in title. Like iOS, it's made (in `contentView`) the first time it's asked for.
    open var textLabel: UILabel? {
        if let l = _textLabel { return l }
        let l = UILabel()
        switch _style {
        case .value2:
            l.font = .systemFont(ofSize: 15, weight: .semibold)
            l.textColor = .tintColor
            l.textAlignment = .right
        default:
            l.font = .preferredFont(forTextStyle: .body)
            l.adjustsFontForContentSizeCategory = true
        }
        _contentView.addSubview(l)
        _textLabel = l
        setNeedsLayout()
        return l
    }

    /// The built-in secondary text: nil in the `.default` style.
    open var detailTextLabel: UILabel? {
        guard _style != .default else { return nil }
        if let l = _detailTextLabel { return l }
        let l = UILabel()
        switch _style {
        case .subtitle:
            l.font = .preferredFont(forTextStyle: .subheadline)
            l.textColor = .secondaryLabel
            l.adjustsFontForContentSizeCategory = true
        case .value1:
            let font = _valueFont
            (l.font, _shownValueFont) = (font, font)
            l.textColor = .secondaryLabel
            l.textAlignment = .right
            l.adjustsFontForContentSizeCategory = true
        default:
            l.font = .systemFont(ofSize: 15)
        }
        _contentView.addSubview(l)
        _detailTextLabel = l
        setNeedsLayout()
        return l
    }

    private var _valueFont: UIFont { _look.style.content?.valueText.font ?? .preferredFont(forTextStyle: .body) }
    private var _shownValueFont: UIFont?

    /// Gives the `.value1` style's value the theme's text style, unless the app changed its font.
    private func _styleValueLabel() {
        guard let shown = _shownValueFont, let l = _detailTextLabel else { return }
        let font = _valueFont
        _shownValueFont = font
        if l.font._textStyle != nil, l.font._textStyle == shown._textStyle { l.font = font }
    }

    /// The template image's color in themes that have one for it, unless the app gives the image view, or anything it's
    /// in, a tint.
    private func _styleImageView() {
        guard let v = _imageView else { return }
        if let shown = _shownIconTint, v._undimmedTintColor === shown {
            if let content = _look.style.content, content.icon == _shownIcon, _undimmedTintColor === UIColor.tintColor { return }
            v.tintColor = nil
            _shownIconTint = nil
        }
        guard let content = _look.style.content, content.icon != .tint, v._undimmedTintColor === UIColor.tintColor else { return }
        let color = content.icon.dynamic
        (_shownIconTint, _shownIcon) = (color, content.icon)
        v.tintColor = color
    }

    private var _shownIconTint: UIColor?
    private var _shownIcon: UITheme.StyleColor?

    open var imageView: UIImageView? {
        if let v = _imageView { return v }
        let v = UIImageView()
        _contentView.addSubview(v)
        _imageView = v
        setNeedsLayout()
        return v
    }

    // MARK: Accessories

    open var accessoryType: UITableViewCell.AccessoryType = .none { didSet { if accessoryType != oldValue { _updateAccessory() } } }
    open var accessoryView: UIView? {
        didSet {
            guard accessoryView !== oldValue else { return }
            oldValue?.removeFromSuperview()
            _updateAccessory()
        }
    }
    open var editingAccessoryType: UITableViewCell.AccessoryType = .none
    open var editingAccessoryView: UIView?

    private var _accessoryGlyph: _UITableViewCellAccessoryGlyph?

    private func _updateAccessory() {
        if let v = accessoryView {
            _accessoryGlyph?.removeFromSuperview()
            _accessoryGlyph = nil
            if v.superview !== self { addSubview(v) }
        } else if accessoryType == .none {
            _accessoryGlyph?.removeFromSuperview()
            _accessoryGlyph = nil
        } else {
            let glyph = _accessoryGlyph ?? _UITableViewCellAccessoryGlyph(frame: .zero)
            glyph.type = accessoryType
            if glyph.superview !== self { addSubview(glyph) }
            _accessoryGlyph = glyph
        }
        setNeedsLayout()
    }

    // MARK: Backgrounds and selection

    private var _hasCustomBackgroundColor = false
    open override var backgroundColor: UIColor? {
        get { super.backgroundColor }
        set {
            _hasCustomBackgroundColor = true
            // As on iOS, a color replaces the configuration.
            if newValue != nil, _backgroundConfiguration != nil {
                _backgroundConfiguration = nil
                _applyBackgroundConfiguration()
            }
            super.backgroundColor = newValue
        }
    }

    /// The table's default background for its style, unless the app set one.
    func _applyDefaultBackgroundColor(_ color: UIColor?) {
        if !_hasCustomBackgroundColor, super.backgroundColor != color { _withoutAppearanceTracking { super.backgroundColor = color } }
    }

    open var backgroundView: UIView? {
        didSet {
            guard backgroundView !== oldValue else { return }
            oldValue?.removeFromSuperview()
            if let v = backgroundView { insertSubview(v, at: 0) }
            setNeedsLayout()
        }
    }

    private var _selectedBackgroundView: UIView?
    private var _selectedBackgroundIsDefault = false

    /// Shown behind the content while the cell is highlighted or selected. A default gray one is made when
    /// first needed (unless `selectionStyle` is `.none`).
    open var selectedBackgroundView: UIView? {
        get { _selectedBackgroundView }
        set {
            guard newValue !== _selectedBackgroundView else { return }
            _selectedBackgroundView?.removeFromSuperview()
            _selectedBackgroundView = newValue
            _selectedBackgroundIsDefault = false
            _updateSelectionAppearance(animated: false)
        }
    }

    open var multipleSelectionBackgroundView: UIView?

    open var selectionStyle: UITableViewCell.SelectionStyle = .default {
        didSet { _updateSelectionAppearance(animated: false) }
    }

    private var _isSelected = false
    private var _isHighlighted = false

    open var isSelected: Bool {
        get { _isSelected }
        set { setSelected(newValue, animated: false) }
    }

    open var isHighlighted: Bool {
        get { _isHighlighted }
        set { setHighlighted(newValue, animated: false) }
    }

    open func setSelected(_ selected: Bool, animated: Bool) {
        guard selected != _isSelected else { return }
        _isSelected = selected
        _updateSelectionAppearance(animated: animated)
        _configurationStateChanged()
    }

    open func setHighlighted(_ highlighted: Bool, animated: Bool) {
        guard highlighted != _isHighlighted else { return }
        _isHighlighted = highlighted
        _updateSelectionAppearance(animated: animated)
        _configurationStateChanged()
        if !highlighted {
            // The background may have changed since the press.
            _Ripple.release(self)
            if let view = _backgroundConfigurationView { _Ripple.release(view) }
        } else if let view = _backgroundConfigurationView {
            if automaticallyUpdatesBackgroundConfiguration, view.configuration._isListBackground { _look.press(view, isPressed: true) }
        } else if selectionStyle != .none && _showsThemedSelection {
            _look.press(self, isPressed: true, behind: contentView)
        }
    }

    /// Whether the app hasn't given the cell a view for being selected.
    private var _showsThemedSelection: Bool { _selectedBackgroundView == nil || _selectedBackgroundIsDefault }

    private func _updateSelectionAppearance(animated: Bool) {
        let isActive = (_isSelected || _isHighlighted) && selectionStyle != .none && _backgroundConfiguration == nil
        let isFocused = isFocused
        let themed = selectionStyle == .none || _backgroundConfiguration != nil ? nil
            : _look.background(isSelected: _isSelected, isHighlighted: _isHighlighted, isFocused: isFocused, isDragged: _isReordering, over: nil)
        // A ripple shows the press instead.
        let isRipple = _look.hasRipples && _showsThemedSelection && !_isSelected
        let shown = isActive && !isRipple || themed != nil && _showsThemedSelection
        defer { _applyCorners() }
        _updateActiveContent()
        if shown, _selectedBackgroundView == nil {
            let v = UIView()
            v.backgroundColor = .systemGray4
            _selectedBackgroundView = v
            _selectedBackgroundIsDefault = true
        }
        // While it fades out, it keeps its color.
        if _selectedBackgroundIsDefault, let themed { _selectedBackgroundView?.backgroundColor = themed }
        guard let v = _selectedBackgroundView else { return }
        if v.superview !== self {
            v.alpha = 0
            if let bg = backgroundView, bg.superview === self { insertSubview(v, aboveSubview: bg) } else { insertSubview(v, at: 0) }
            v.frame = bounds
        }
        // The labels show their highlighted colors (if they have any) along with the background.
        for l in [_textLabel, _detailTextLabel] where l?.highlightedTextColor != nil { l?.isHighlighted = isActive }
        if _imageView?.highlightedImage != nil { _imageView?.isHighlighted = isActive }
        let alpha: CGFloat = shown ? 1 : 0
        guard v.alpha != alpha else { return }
        if _look.style.selection != nil, window != nil, UIView.areAnimationsEnabled {
            // As the state layer of controls (ControlStateLayer.swift).
            UIView.animate(withDuration: shown ? 0.075 : 0.15, delay: 0, options: [.allowUserInteraction, .beginFromCurrentState]) { v.alpha = alpha }
        } else if animated {
            UIView.animate(withDuration: shown ? 0.15 : 0.3, delay: 0, options: [.allowUserInteraction]) { v.alpha = alpha }
        } else {
            UIView.performWithoutAnimation { v.alpha = alpha }
        }
    }

    // MARK: Separator and indentation

    let _separatorView = UIView()
    private var _separatorInset: UIEdgeInsets?

    /// The separator's insets; unless set, the table's `separatorInset` (moved past the image, if any).
    open var separatorInset: UIEdgeInsets {
        get { _separatorInset ?? _tableView?.separatorInset ?? UIEdgeInsets(top: 0, left: 16, bottom: 0, right: 0) }
        set { _separatorInset = newValue; setNeedsLayout(); _appearanceDidSet(.cellSeparatorInset, \UITableViewCell.separatorInset) }
    }

    var _showsSeparator = false { didSet { if _showsSeparator != oldValue { setNeedsLayout() } } }
    /// The separator of the row above, drawn along this cell's top edge: an inset-grouped section's first
    /// row's separator is drawn by the second row.
    var _showsTopSeparator = false { didSet { if _showsTopSeparator != oldValue { setNeedsLayout() } } }
    private var _topSeparatorView: UIView?
    var _separatorColor: UIColor? = .separator { didSet { if _separatorColor !== oldValue { _separatorView.backgroundColor = _separatorColor } } }

    open var indentationLevel: Int = 0 { didSet { setNeedsLayout() } }
    open var indentationWidth: CGFloat = 10 { didSet { setNeedsLayout() } }
    open var shouldIndentWhileEditing = true
    open var showsReorderControl = false
    open var focusStyle: UITableViewCell.FocusStyle = .default { didSet { _appearanceDidSet(.cellFocusStyle, \UITableViewCell.focusStyle) } }
    open var userInteractionEnabledWhileDragging = false

    // MARK: Editing

    private var _isEditing = false
    open var isEditing: Bool {
        get { _isEditing }
        set { setEditing(newValue, animated: false) }
    }

    /// The table's editing style for the row, and whether it can be moved (set by the table).
    var _editingStyle: UITableViewCell.EditingStyle = .none
    var _canMove = false
    var _showingDeleteConfirmation = false { didSet { if _showingDeleteConfirmation != oldValue { _configurationStateChanged() } } }
    private var _editControl: _UITableViewCellEditControl?
    private var _reorderControl: _UITableViewCellReorderControl?

    /// Editing shows the delete or insert control at the leading edge (moving the content in) and the
    /// reorder control at the trailing edge, in place of the accessory.
    open func setEditing(_ editing: Bool, animated: Bool) {
        guard editing != _isEditing else { _updateEditingControls(animated: false); return }
        var mask: UITableViewCell.StateMask = []
        if editing { mask.insert(.showingEditControl) }
        willTransition(to: mask)
        _isEditing = editing
        _updateEditingControls(animated: animated)
        _configurationStateChanged()
        if animated, window != nil {
            UIView.animate(withDuration: 0.3, delay: 0, options: .allowUserInteraction, animations: { self.layoutIfNeeded() }) { _ in self.didTransition(to: mask) }
        } else {
            setNeedsLayout()
            didTransition(to: mask)
        }
    }

    func _updateEditingControls(animated: Bool) {
        let showEdit = _isEditing && _editingStyle != .none
        if showEdit {
            let control = _editControl ?? _UITableViewCellEditControl()
            if control.superview !== self {
                control.addAction(UIAction { [weak self] _ in self?._editControlTapped() }, for: .touchUpInside)
                addSubview(control)
                control.alpha = 0
                control.frame = CGRect(x: -_editControlWidth, y: 0, width: _editControlWidth, height: bounds.height)
            }
            control.style = _editingStyle
            _editControl = control
        }
        let showReorder = _isEditing && _canMove
        if showReorder {
            let control = _reorderControl ?? _UITableViewCellReorderControl()
            control.cell = self
            if control.superview !== self {
                addSubview(control)
                control.alpha = 0
                control.frame = CGRect(x: bounds.width, y: 0, width: _reorderControlWidth, height: bounds.height)
            }
            _reorderControl = control
        }
        let apply = {
            self._editControl?.alpha = showEdit ? 1 : 0
            self._reorderControl?.alpha = showReorder ? 1 : 0
            self._accessoryGlyph?.alpha = self._isEditing && self.editingAccessoryType == .none ? 0 : 1
            self.accessoryView?.alpha = self._isEditing && self.editingAccessoryView == nil ? 0 : 1
        }
        if animated { UIView.animate(withDuration: 0.3, delay: 0, options: .allowUserInteraction, animations: apply) } else { UIView.performWithoutAnimation(apply) }
        if !showEdit, let c = _editControl, !animated { c.removeFromSuperview(); _editControl = nil }
        if !showReorder, let c = _reorderControl, !animated { c.removeFromSuperview(); _reorderControl = nil }
        setNeedsLayout()
    }

    /// Material's icons are in a touch target's width, 16 points from the cell's sides.
    private var _editControlWidth: CGFloat { _look.style.glyphs == .icons ? 40 : 38 }
    private var _reorderControlWidth: CGFloat { _look.style.glyphs == .icons ? 48 : 44 }

    private func _editControlTapped() {
        guard let table = _tableView, let ip = table.indexPath(for: self) else { return }
        switch _editingStyle {
        case .delete: table._revealDeleteConfirmation(at: ip)
        case .insert: table._commit(.insert, at: ip)
        default: break
        }
    }

    open var editingStyle: UITableViewCell.EditingStyle { _editingStyle }
    open var showingDeleteConfirmation: Bool { _showingDeleteConfirmation }
    open func willTransition(to state: UITableViewCell.StateMask) {}
    open func didTransition(to state: UITableViewCell.StateMask) {}
    open func dragStateDidChange(_ dragState: UITableViewCell.DragState) {}

    // MARK: Configurations

    private var _contentConfiguration: (any UIContentConfiguration)?
    private var _configuredContentView: (any UIView & UIContentView)?

    /// Resizes the content view with the cell, keeping its insets, as a table does when it dequeues a cell for a
    /// row on iOS (before the cell lays out again).
    func _contentViewFollowSize(from old: CGSize) {
        let b = bounds.size
        guard b != old else { return }
        var f = _contentView.frame
        f.size.width = max(0, f.width + b.width - old.width)
        f.size.height = max(0, f.height + b.height - old.height)
        if f != _contentView.frame { _contentView.frame = f }
        if let view = _configuredContentView, view.frame != _contentView.bounds { view.frame = _contentView.bounds }
    }

    /// A configuration whose view fills `contentView` in place of the built-in labels.
    @preconcurrency @MainActor public var contentConfiguration: (any UIContentConfiguration)? {
        get { _contentConfiguration }
        set {
            _contentConfiguration = newValue
            guard let newValue else {
                _configuredContentView?.removeFromSuperview()
                _configuredContentView = nil
                return
            }
            let configured = automaticallyUpdatesContentConfiguration ? newValue.updated(for: configurationState) : newValue
            if let view = _configuredContentView, view.supports(configured) {
                view.configuration = configured
            } else {
                _configuredContentView?.removeFromSuperview()
                let view = configured.makeContentView()
                _contentView.addSubview(view)
                _configuredContentView = view
            }
            setNeedsLayout()
        }
    }

    open var automaticallyUpdatesContentConfiguration = true
    open var automaticallyUpdatesBackgroundConfiguration = true
    @preconcurrency @MainActor public var configurationUpdateHandler: UITableViewCell.ConfigurationUpdateHandler? {
        didSet { setNeedsUpdateConfiguration() }
    }

    /// The content configuration for the cell's style, with the table's fonts and colors.
    @preconcurrency @MainActor public func defaultContentConfiguration() -> UIListContentConfiguration {
        switch _style {
        case .default: return .cell()
        case .subtitle: return .subtitleCell()
        case .value1: return .valueCell()
        case .value2: return .valueCell()
        }
    }

    @preconcurrency @MainActor open var configurationState: UICellConfigurationState {
        var state = UICellConfigurationState(traitCollection: traitCollection)
        state.isSelected = _isSelected
        state.isHighlighted = _isHighlighted
        state.isEditing = _isEditing
        state.isDisabled = !isUserInteractionEnabled
        state.isFocused = isFocused
        state.isSwiped = _showingDeleteConfirmation
        state.isReordering = _isReordering
        return state
    }

    var _isReordering = false {
        didSet {
            guard _isReordering != oldValue else { return }
            _updateSelectionAppearance(animated: false)
            _configurationStateChanged()
        }
    }

    // MARK: Background configuration

    private var _backgroundConfiguration: UIBackgroundConfiguration?
    private var _backgroundConfigurationView: _UIBackgroundConfigurationView?

    /// A configuration for the cell's background, drawn behind `contentView` (it replaces
    /// `backgroundColor` and `backgroundView`, as on iOS).
    @preconcurrency @MainActor public var backgroundConfiguration: UIBackgroundConfiguration? {
        get { _backgroundConfiguration }
        set {
            _backgroundConfiguration = newValue
            if newValue != nil {
                _hasCustomBackgroundColor = true
                // Not the app's own color, so a proxy's still applies, as on iOS.
                _withoutAppearanceTracking { super.backgroundColor = nil }
                backgroundView = nil
            }
            _applyBackgroundConfiguration()
        }
    }

    /// The background for the table's style: plain or grouped list cells.
    @preconcurrency @MainActor public func defaultBackgroundConfiguration() -> UIBackgroundConfiguration {
        _tableStyle == .plain ? .listPlainCell() : .listGroupedCell()
    }

    func _applyBackgroundConfiguration() {
        guard let config = _backgroundConfiguration else {
            _backgroundConfigurationView?.removeFromSuperview()
            _backgroundConfigurationView = nil
            _applyCorners()
            return
        }
        let resolved = automaticallyUpdatesBackgroundConfiguration ? config.updated(for: configurationState) : config
        if let view = _backgroundConfigurationView {
            if view.configuration != resolved { view.apply(resolved) }
        } else {
            let view = _UIBackgroundConfigurationView(configuration: resolved)
            insertSubview(view, at: 0)
            _backgroundConfigurationView = view
        }
        // The configuration shows selection itself.
        if _selectedBackgroundIsDefault { _selectedBackgroundView?.alpha = 0 }
        _applyCorners()
        setNeedsLayout()
    }

    private var _needsConfigurationUpdate = false

    open func setNeedsUpdateConfiguration() {
        guard !_needsConfigurationUpdate else { return }
        _needsConfigurationUpdate = true
        setNeedsLayout()
    }

    /// Applies the state to the content configuration and runs `configurationUpdateHandler`. Overrides
    /// call `super`.
    @preconcurrency @MainActor open func updateConfiguration(using state: UICellConfigurationState) {
        if automaticallyUpdatesContentConfiguration, let config = _contentConfiguration, let view = _configuredContentView {
            view.configuration = config.updated(for: state)
        }
        configurationUpdateHandler?(self, state)
    }

    private func _configurationStateChanged() {
        guard _contentConfiguration != nil || configurationUpdateHandler != nil || _overridesUpdateConfiguration || _backgroundConfiguration != nil else { return }
        _updateConfigurationNow()
    }

    /// Subclasses may override `updateConfiguration(using:)`; they're updated on every state change.
    private var _overridesUpdateConfiguration: Bool { type(of: self) != UITableViewCell.self }

    func _updateConfigurationNow() {
        _needsConfigurationUpdate = false
        updateConfiguration(using: configurationState)
        if _backgroundConfiguration != nil { _applyBackgroundConfiguration() }
        // Focus comes and goes as a configuration update.
        if _look.style.selection != nil { _updateSelectionAppearance(animated: false) }
    }

    // MARK: Layout

    open override func layoutSubviews() {
        if _needsConfigurationUpdate { _updateConfigurationNow() }
        super.layoutSubviews()
        let b = bounds
        backgroundView?.frame = b
        _selectedBackgroundView?.frame = b

        // The accessory, centered vertically at the trailing edge.
        let style = _look.style
        var contentRight = b.width
        if let v = accessoryView {
            var size = v.frame.size
            if size == .zero { size = v.sizeThatFits(b.size) }
            v.frame = CGRect(x: b.width - 16 - size.width, y: ((b.height - size.height) / 2).rounded(), width: size.width, height: size.height)
            contentRight = v.frame.minX - (style.content.map { $0.accessorySpacing - Self.accessoryMargin } ?? 8)
        } else if let glyph = _accessoryGlyph {
            let size = style.glyphs == .icons ? CGSize(width: _ListIcon.side, height: _ListIcon.side)
                : glyph.type == .checkmark ? CGSize(width: 16, height: 14) : CGSize(width: 9, height: 15)
            glyph.frame = CGRect(x: b.width - 16 - size.width, y: ((b.height - size.height) / 2).rounded(), width: size.width, height: size.height)
            contentRight = glyph.frame.minX - (style.content.map { $0.accessorySpacing - Self.accessoryMargin } ?? 4)
        }
        var indent = CGFloat(indentationLevel) * indentationWidth
        // Editing controls: the delete or insert control before the content, the reorder control after it.
        if let control = _editControl {
            let shown = _isEditing && _editingStyle != .none
            let width = _editControlWidth
            control.frame = CGRect(x: shown ? indent : indent - width, y: 0, width: width, height: b.height)
            if shown && shouldIndentWhileEditing { indent += width }
            bringSubviewToFront(control)
        }
        if let control = _reorderControl {
            let shown = _isEditing && _canMove
            let width = _reorderControlWidth
            control.frame = CGRect(x: shown ? b.width - width : b.width, y: 0, width: width, height: b.height)
            if shown { contentRight = min(contentRight, b.width - width) }
            bringSubviewToFront(control)
        }
        if let view = _backgroundConfigurationView {
            view.frame = _UIBackgroundConfigurationView.frame(for: view.configuration, in: b, margins: directionalLayoutMargins)
            sendSubviewToBack(view)
        }
        _contentView.frame = CGRect(x: indent, y: 0, width: max(0, contentRight - indent), height: b.height)
        _contentHasTrailingAccessory = accessoryView != nil || _accessoryGlyph != nil

        if let view = _configuredContentView {
            view.frame = _contentView.bounds
        } else {
            _styleImageView()
            _layoutBuiltInContent(in: _contentView.bounds.size)
        }

        // The separator along the bottom edge.
        _separatorView.isHidden = !_showsSeparator
        if _showsSeparator {
            let h = _separatorThickness
            let inset = _resolvedSeparatorInset
            _separatorView.backgroundColor = _separatorColor
            _separatorView.frame = CGRect(x: inset.left, y: b.height - h, width: max(0, b.width - inset.left - inset.right), height: h)
            bringSubviewToFront(_separatorView)
        }
        _topSeparatorView?.isHidden = !_showsTopSeparator
        if _showsTopSeparator {
            let top: UIView
            if let existing = _topSeparatorView { top = existing } else {
                top = UIView()
                top.isUserInteractionEnabled = false
                addSubview(top)
                _topSeparatorView = top
            }
            let h = _separatorThickness
            let inset = _resolvedSeparatorInset
            top.backgroundColor = _separatorColor
            top.frame = CGRect(x: inset.left, y: 0, width: max(0, b.width - inset.left - inset.right), height: h)
            bringSubviewToFront(top)
        }
    }

    /// The separator's insets from the cell's edges. With the table's `.fromAutomaticInsets`,
    /// `separatorInset` adds to the automatic insets: the content's layout margins on each side (UIKit's
    /// 16 pt on a phone, so a zero inset still keeps the line off both edges). A cell with a built-in image
    /// and no inset of its own starts its separator under the text.
    private var _resolvedSeparatorInset: UIEdgeInsets {
        var inset = separatorInset
        if let table = _tableView, table.separatorInsetReference == .fromAutomaticInsets {
            if _separatorInset == nil, !table._hasOwnSeparatorInset { inset = .zero }
            let margins = _contentView.layoutMargins
            inset.left += _contentView.frame.minX + margins.left
            inset.right += margins.right
        }
        if _separatorInset == nil, let iv = _imageView, iv.image != nil, _configuredContentView == nil {
            inset.left = max(inset.left, _contentView.frame.minX + (_textLabel?.frame.minX ?? iv.frame.maxX + 16))
        }
        return inset
    }

    private var _separatorThickness: CGFloat {
        let thickness = _look.style.separatorThickness
        return thickness > 0 ? thickness : 1 / (window?.screen.scale ?? UIScreen.main.scale)
    }

    private static let margin: CGFloat = 16
    /// From the content to the accessory's side of `contentView`. The rest of the space is outside it.
    private static let accessoryMargin: CGFloat = 6

    /// Frames for the built-in image and labels in a content area of `size`, per the cell style.
    private func _builtInFrames(in size: CGSize) -> (image: CGRect, text: CGRect, detail: CGRect) {
        let m = Self.margin
        let trailing: CGFloat = _contentHasTrailingAccessory ? Self.accessoryMargin : m
        let content = _look.style.content
        var x = m
        var imageFrame = CGRect.zero
        if let iv = _imageView, let image = iv.image {
            var s = image.size
            let maxSide = max(24, size.height - 8)
            if s.height > maxSide { s = CGSize(width: s.width * maxSide / s.height, height: maxSide) }
            imageFrame = CGRect(x: m, y: ((size.height - s.height) / 2).rounded(), width: s.width, height: s.height)
            x = imageFrame.maxX + (content?.imageSpacing ?? 16)
        }
        let right = size.width - trailing
        let available = max(0, right - x)
        let hasText = !(_textLabel?.text ?? "").isEmpty || _textLabel?.attributedText?.length ?? 0 > 0
        let hasDetail = _detailTextLabel.map { !($0.text ?? "").isEmpty || ($0.attributedText?.length ?? 0) > 0 } ?? false
        func fit(_ l: UILabel?, _ width: CGFloat) -> CGSize {
            guard let l, width > 0 else { return .zero }
            let s = l.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
            return CGSize(width: min(ceil(s.width), width), height: ceil(s.height))
        }
        switch _style {
        case .default:
            let t = hasText ? fit(_textLabel, available) : .zero
            return (imageFrame, CGRect(x: x, y: ((size.height - t.height) / 2).rounded(), width: available, height: t.height), .zero)
        case .subtitle:
            let t = hasText ? fit(_textLabel, available) : .zero
            let d = hasDetail ? fit(_detailTextLabel, available) : .zero
            let gap: CGFloat = hasText && hasDetail ? content?.textSpacing ?? 2 : 0
            let top = ((size.height - t.height - gap - d.height) / 2).rounded()
            return (imageFrame, CGRect(x: x, y: top, width: available, height: t.height),
                    CGRect(x: x, y: top + t.height + gap, width: available, height: d.height))
        case .value1:
            let t = hasText ? fit(_textLabel, available) : .zero
            let d = hasDetail ? fit(_detailTextLabel, max(0, available - t.width - 8)) : .zero
            return (imageFrame, CGRect(x: x, y: ((size.height - t.height) / 2).rounded(), width: t.width, height: t.height),
                    CGRect(x: right - d.width, y: ((size.height - d.height) / 2).rounded(), width: d.width, height: d.height))
        case .value2:
            let column = min(max(72, (available * 0.3).rounded()), available)
            let t = hasText ? fit(_textLabel, column) : .zero
            let dx = x + column + 6
            let d = hasDetail ? fit(_detailTextLabel, max(0, right - dx)) : .zero
            return (imageFrame, CGRect(x: x, y: ((size.height - t.height) / 2).rounded(), width: column, height: t.height),
                    CGRect(x: dx, y: ((size.height - d.height) / 2).rounded(), width: max(0, right - dx), height: d.height))
        }
    }

    private func _layoutBuiltInContent(in size: CGSize) {
        guard _textLabel != nil || _detailTextLabel != nil || _imageView != nil else { return }
        let f = _builtInFrames(in: size)
        _imageView?.frame = f.image
        _textLabel?.frame = f.text
        _detailTextLabel?.frame = f.detail
    }

    /// Whether the app lays out `contentView` with constraints (so Auto Layout decides the height).
    var _contentUsesAutoLayout: Bool {
        if !_contentView.constraints.isEmpty { return true }
        return _contentView.subviews.contains { !$0.translatesAutoresizingMaskIntoConstraints }
    }

    /// The height the cell needs at `width`, for `UITableView.automaticDimension` rows.
    func _preferredHeight(forWidth width: CGFloat) -> CGFloat {
        if bounds.width != width { frame.size.width = width }
        if _needsConfigurationUpdate { _updateConfigurationNow() }
        layoutIfNeeded()
        let contentWidth = _contentView.bounds.width
        let look = _look
        if let view = _configuredContentView {
            let lines = (view as? UIListContentView)?._lineCount(width: contentWidth) ?? 1
            return max(look.height(lines: lines), ceil(view.sizeThatFits(CGSize(width: contentWidth, height: .greatestFiniteMagnitude)).height))
        }
        if _contentUsesAutoLayout {
            let s = _contentView.systemLayoutSizeFitting(CGSize(width: contentWidth, height: 0),
                                                         withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel)
            // Constraints that don't decide a height get iOS's default row height.
            return s.height >= 1 ? ceil(s.height) : look.style.height
        }
        // The built-in content: at least the theme's height, which on iOS is 44 points, with 11 above and below multi-line text.
        let f = _builtInFrames(in: CGSize(width: contentWidth, height: look.style.height))
        let isTwoLine = _style == .subtitle && f.text.height > 0 && f.detail.height > 0
        let textHeight = _style == .subtitle ? f.text.height + f.detail.height + (isTwoLine ? look.style.content?.textSpacing ?? 2 : 0)
            : max(f.text.height, f.detail.height)
        let detailLine = _detailTextLabel?.font.lineHeight ?? 0
        let lines = !isTwoLine ? 1 : f.detail.height > 1.5 * detailLine ? 3 : 2
        return max(look.height(lines: lines), ceil(max(textHeight, f.image.height) + 2 * (look.style.content?.verticalPadding ?? 11)))
    }

    /// As on iOS, a cell whose content view the app lays out with constraints fits that content: the cell's own
    /// content view follows its frame without constraints, which alone would leave the content no say. iOS adds a
    /// point below the content for the separator.
    @discardableResult open override func systemLayoutSizeFitting(_ targetSize: CGSize, withHorizontalFittingPriority horizontalFittingPriority: UILayoutPriority,
                                                                  verticalFittingPriority: UILayoutPriority) -> CGSize {
        guard _configuredContentView == nil, _contentUsesAutoLayout else {
            return super.systemLayoutSizeFitting(targetSize, withHorizontalFittingPriority: horizontalFittingPriority,
                                                 verticalFittingPriority: verticalFittingPriority)
        }
        if horizontalFittingPriority == .required, bounds.width != targetSize.width { frame.size.width = targetSize.width }
        layoutIfNeeded()
        // The accessory and indentation keep their room beside the content.
        let beside = max(0, bounds.width - _contentView.bounds.width)
        let width = horizontalFittingPriority == .required ? max(0, targetSize.width - beside) : targetSize.width
        let s = _contentView.systemLayoutSizeFitting(CGSize(width: width, height: targetSize.height),
                                                     withHorizontalFittingPriority: horizontalFittingPriority,
                                                     verticalFittingPriority: verticalFittingPriority)
        return CGSize(width: s.width + beside, height: s.height + 1)
    }

    // MARK: @generated stubs begin UITableViewCell
    // MARK: @generated stubs end
}

/// The cell's content view. Touches in it go to the cell (and on to the table) like any view's.
@MainActor final class _UITableViewCellContentView: UIView {
    override init(frame: CGRect) {
        super.init(frame: frame)
        // As on iPhone: views pinned to the margins line up with the built-in labels.
        layoutMargins = UIEdgeInsets(top: 11, left: 16, bottom: 11, right: 16)
    }

    required init?(coder: NSCoder) { super.init(coder: coder) }
}

/// The drawn disclosure chevron or checkmark.
@MainActor final class _UITableViewCellAccessoryGlyph: UIView {
    var type: UITableViewCell.AccessoryType = .none { didSet { setNeedsDisplay() } }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        isUserInteractionEnabled = false
        contentMode = .redraw
    }

    required init?(coder: NSCoder) { super.init(coder: coder) }

    override func tintColorDidChange() { setNeedsDisplay() }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let b = bounds, style = _ListLook.of(self).style
        func color(_ c: UITheme.StyleColor) -> CGColor { c.resolved(with: traitCollection, tint: tintColor).cgColor }
        if style.glyphs == .icons {
            let active = (superview as? UITableViewCell)?._activeContent
            switch type {
            case .checkmark: _ListIcon.check.draw(in: ctx, bounds: b, color: color(style.checkmark))
            case .disclosureIndicator, .detailDisclosureButton: _ListIcon.chevron.draw(in: ctx, bounds: b, color: color(active ?? style.accessory))
            case .detailButton: _ListIcon.info.draw(in: ctx, bounds: b, color: color(active ?? style.detail))
            case .none: break
            }
            return
        }
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        switch type {
        case .checkmark:
            ctx.setStrokeColor(color(style.checkmark))
            ctx.setLineWidth(2)
            ctx.move(to: CGPoint(x: b.minX + 1.5, y: b.midY + 0.5))
            ctx.addLine(to: CGPoint(x: b.minX + b.width * 0.38, y: b.maxY - 1.5))
            ctx.addLine(to: CGPoint(x: b.maxX - 1.5, y: b.minY + 1.5))
            ctx.strokePath()
        case .disclosureIndicator, .detailDisclosureButton:
            ctx.setStrokeColor(color(style.accessory))
            ctx.setLineWidth(2)
            ctx.move(to: CGPoint(x: b.minX + 1.5, y: b.minY + 1.5))
            ctx.addLine(to: CGPoint(x: b.maxX - 1.5, y: b.midY))
            ctx.addLine(to: CGPoint(x: b.minX + 1.5, y: b.maxY - 1.5))
            ctx.strokePath()
        case .detailButton:
            ctx.setStrokeColor(color(style.detail))
            ctx.setLineWidth(1.5)
            ctx.addEllipse(in: b.insetBy(dx: 1, dy: 1))
            ctx.strokePath()
        case .none:
            break
        }
    }
}

// MARK: - Editing controls

/// The red minus (delete) or green plus (insert) circle before an editing row's content.
@MainActor final class _UITableViewCellEditControl: UIControl {
    var style: UITableViewCell.EditingStyle = .delete { didSet { if style != oldValue { setNeedsDisplay() } } }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        backgroundColor = .clear
        contentMode = .redraw
        isAccessibilityElement = true
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) isn't supported") }

    override var accessibilityLabel: String? {
        get { style == .insert ? "Insert" : "Delete" }
        set {}
    }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let look = _ListLook.of(self).style
        let isDelete = style != .insert
        let color = (isDelete ? look.delete : look.insert).resolved(with: traitCollection, tint: tintColor).cgColor
        if look.glyphs == .icons {
            let icon = CGRect(x: 16, y: (bounds.height - _ListIcon.side) / 2, width: _ListIcon.side, height: _ListIcon.side)
            return (isDelete ? _ListIcon.delete : .insert).draw(in: ctx, bounds: icon, color: color)
        }
        let d: CGFloat = 22
        let g = CGRect(x: 16 - 4, y: (bounds.height - d) / 2, width: d, height: d)
        ctx.setFillColor(color)
        ctx.fillEllipse(in: g)
        ctx.setStrokeColor(UIColor.white.cgColor)
        ctx.setLineWidth(2.5)
        ctx.setLineCap(.round)
        ctx.move(to: CGPoint(x: g.minX + 6, y: g.midY))
        ctx.addLine(to: CGPoint(x: g.maxX - 6, y: g.midY))
        if !isDelete {
            ctx.move(to: CGPoint(x: g.midX, y: g.minY + 6))
            ctx.addLine(to: CGPoint(x: g.midX, y: g.maxY - 6))
        }
        ctx.strokePath()
    }
}

/// The three-line grip at the trailing edge of a movable editing row; dragging it moves the row.
@MainActor final class _UITableViewCellReorderControl: UIView {
    weak var cell: UITableViewCell?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        backgroundColor = .clear
        contentMode = .redraw
        let pan = _UIImmediatePanGestureRecognizer(target: nil, action: nil)
        pan.addTarget { [weak self] g in self?._drag(g) }
        addGestureRecognizer(pan)
        isAccessibilityElement = true
        accessibilityLabel = "Reorder"
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) isn't supported") }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let style = _ListLook.of(self).style
        let color = (cell?._activeContent ?? style.reorder).resolved(with: traitCollection, tint: tintColor).cgColor
        if style.glyphs == .icons {
            let icon = CGRect(x: bounds.width - 16 - _ListIcon.side, y: (bounds.height - _ListIcon.side) / 2, width: _ListIcon.side, height: _ListIcon.side)
            return _ListIcon.reorder.draw(in: ctx, bounds: icon, color: color)
        }
        ctx.setStrokeColor(color)
        ctx.setLineWidth(1.75)
        ctx.setLineCap(.round)
        let w: CGFloat = 20, x = (bounds.width - w) / 2 - 2
        for i in -1...1 {
            let y = bounds.midY + CGFloat(i) * 5.5
            ctx.move(to: CGPoint(x: x, y: y))
            ctx.addLine(to: CGPoint(x: x + w, y: y))
        }
        ctx.strokePath()
    }

    private func _drag(_ g: UIGestureRecognizer) {
        guard let cell, let table = cell._tableView else { return }
        let p = g.location(in: table)
        switch g.state {
        case .began: table._beginReorder(cell, at: p)
        case .changed: table._updateReorder(to: p)
        case .ended: table._endReorder(commit: true)
        case .cancelled, .failed: table._endReorder(commit: false)
        default: break
        }
    }
}

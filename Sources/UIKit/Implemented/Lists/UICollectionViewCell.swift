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

/// A view a collection view reuses: cells, and supplementary and decoration views.
@preconcurrency @MainActor open class UICollectionReusableView: UIView {
    public override init(frame: CGRect) {
        super.init(frame: frame)
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        _reuseIdentifier = coder._interfaceBuilderValue("reuseIdentifier")
    }

    /// How `UICollectionView` makes a view of a registered class: see `UITableViewCell.init(_reuseIdentifier:)`.
    /// Subclasses inherit it as long as they declare no designated initializers, or override `init(frame:)`
    /// (and `init(coder:)`).
    public required convenience init(_reuseIdentifier identifier: String) {
        self.init(frame: .zero)
        _reuseIdentifier = identifier
    }

    var _reuseIdentifier: String?
    /// The kind a supplementary view was dequeued for, so it goes back to the right queue.
    var _elementKind: String?
    open var reuseIdentifier: String? { _reuseIdentifier }

    /// Called before a dequeued view is handed back to the data source. Overrides must call `super`.
    open func prepareForReuse() {}

    /// The layout's attributes for the view, after its frame, alpha and transform are set.
    open func apply(_ layoutAttributes: UICollectionViewLayoutAttributes) {}

    open func willTransition(from oldLayout: UICollectionViewLayout, to newLayout: UICollectionViewLayout) {}
    open func didTransition(from oldLayout: UICollectionViewLayout, to newLayout: UICollectionViewLayout) {}

    /// The attributes the view wants, for self-sizing (`estimatedItemSize`): by default the size Auto Layout
    /// gives its content at the proposed size.
    @discardableResult open func preferredLayoutAttributesFitting(_ layoutAttributes: UICollectionViewLayoutAttributes) -> UICollectionViewLayoutAttributes {
        let attributes = layoutAttributes.copy() as! UICollectionViewLayoutAttributes
        let root = (self as? UICollectionViewCell)?.contentView ?? self
        let usesConstraints = !root.constraints.isEmpty || root.subviews.contains { !$0.translatesAutoresizingMaskIntoConstraints }
        // A dimension the layout fixes (a compositional layout's absolute or fractional one) stays as it is.
        let fixedW = layoutAttributes._fixedWidth, fixedH = layoutAttributes._fixedHeight
        var size = usesConstraints
            ? root.systemLayoutSizeFitting(layoutAttributes.size, withHorizontalFittingPriority: fixedW ? .required : .fittingSizeLevel,
                                           verticalFittingPriority: fixedH ? .required : .fittingSizeLevel)
            : sizeThatFits(layoutAttributes.size)
        if fixedW { size.width = layoutAttributes.size.width }
        if fixedH { size.height = layoutAttributes.size.height }
        attributes.size = CGSize(width: ceil(size.width), height: ceil(size.height))
        return attributes
    }

    // MARK: @generated stubs begin UICollectionReusableView
    // MARK: @generated stubs end
}

/// A collection view item: `contentView` for its content, over `backgroundView` and, while highlighted
/// or selected, `selectedBackgroundView`.
@preconcurrency @MainActor open class UICollectionViewCell: UICollectionReusableView {
    public override init(frame: CGRect) {
        super.init(frame: frame)
        _cellSetup()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        _cellSetup()
    }

    private func _cellSetup() {
        _contentView.frame = bounds
        addSubview(_contentView)
    }

    private var _contentView = UIView()
    open var contentView: UIView { _contentView }

    /// Puts a content view of another class in place of the cell's own, as nib loading does for a document whose
    /// content view has a custom class: what the old one held moves into it.
    func _replaceContentView(with view: UIView) {
        guard view !== _contentView else { return }
        let old = _contentView
        for sub in old.subviews { view.addSubview(sub) }
        view.frame = old.frame
        if let i = subviews.firstIndex(where: { $0 === old }) { insertSubview(view, at: i) } else { addSubview(view) }
        old.removeFromSuperview()
        _contentView = view
    }

    open var backgroundView: UIView? {
        didSet {
            guard backgroundView !== oldValue else { return }
            oldValue?.removeFromSuperview()
            if let v = backgroundView { insertSubview(v, at: 0); v.frame = bounds }
        }
    }

    open var selectedBackgroundView: UIView? {
        didSet {
            guard selectedBackgroundView !== oldValue else { return }
            oldValue?.removeFromSuperview()
            _updateSelectedBackground()
        }
    }

    private var _isSelected = false
    private var _isHighlighted = false

    open var isSelected: Bool {
        get { _isSelected }
        set {
            guard newValue != _isSelected else { return }
            _isSelected = newValue
            _updateSelectedBackground()
            _stateChanged()
        }
    }

    open var isHighlighted: Bool {
        get { _isHighlighted }
        set {
            guard newValue != _isHighlighted else { return }
            _isHighlighted = newValue
            _updateSelectedBackground()
            _stateChanged()
            guard let view = _backgroundConfigurationView else { return }
            if !newValue {
                _Ripple.release(view)
            } else if view.configuration._isListBackground, automaticallyUpdatesBackgroundConfiguration || _backgroundIsAutomatic {
                _look.press(view, isPressed: true)
            }
        }
    }

    private func _updateSelectedBackground() {
        guard let v = selectedBackgroundView else { return }
        if _isSelected || _isHighlighted {
            if v.superview !== self {
                if let bg = backgroundView, bg.superview === self { insertSubview(v, aboveSubview: bg) } else { insertSubview(v, at: 0) }
            }
            v.frame = bounds
        } else {
            v.removeFromSuperview()
        }
    }

    open func dragStateDidChange(_ dragState: UICollectionViewCell.DragState) {}

    // MARK: State the collection view sets

    /// The cell's place in a list section (from its layout attributes), or nil outside lists.
    var _listInfo: _ListItemInfo? {
        didSet {
            let changed = _listInfo?.role != oldValue?.role || _listInfo?.appearance != oldValue?.appearance
                || _listInfo?.isFirst != oldValue?.isFirst || _listInfo?.isLast != oldValue?.isLast || _listInfo?.separator != oldValue?.separator
            if changed { _listInfoDidChange() }
        }
    }

    func _listInfoDidChange() {
        if _backgroundIsAutomatic { _applyBackgroundConfiguration() }
        setNeedsUpdateConfiguration()
    }

    // MARK: Theme

    /// The theme's list style the cell was last updated for.
    private var _shownLook: _ListLook?
    var _look: _ListLook { _ListLook.of(self) }

    private func _themeMayHaveChanged() {
        let look = _look
        guard look !== _shownLook else { return }
        _shownLook = look
        if _backgroundIsAutomatic || _backgroundConfiguration != nil { _applyBackgroundConfiguration() }
        setNeedsUpdateConfiguration()
        _lookDidChange()
    }

    func _lookDidChange() {}

    open override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        _themeMayHaveChanged()
    }

    open override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil { _themeMayHaveChanged() }
    }

    var _isEditing = false
    var _isExpanded = false { didSet { if _isExpanded != oldValue { _stateChanged() } } }
    var _isSwiped = false { didSet { if _isSwiped != oldValue { _stateChanged() } } }
    var _isReordering = false { didSet { if _isReordering != oldValue { _stateChanged() } } }

    /// The collection view's editing state reaching the cell (accessories shown when editing).
    func _setEditing(_ editing: Bool, animated: Bool) {
        guard editing != _isEditing else { return }
        _isEditing = editing
        _editingDidChange(animated: animated)
        _stateChanged()
    }

    func _editingDidChange(animated: Bool) {}

    // MARK: Configurations

    private var _configuredContentView: (any UIView & UIContentView)?
    var _contentConfigurationView: (any UIView & UIContentView)? { _configuredContentView }

    @preconcurrency @MainActor public var contentConfiguration: (any UIContentConfiguration)? {
        didSet {
            guard let config = contentConfiguration else {
                _configuredContentView?.removeFromSuperview()
                _configuredContentView = nil
                return
            }
            let configured = automaticallyUpdatesContentConfiguration ? config.updated(for: configurationState) : config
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
    open var automaticallyUpdatesBackgroundConfiguration = true { didSet { _applyBackgroundConfiguration() } }
    @preconcurrency @MainActor public var configurationUpdateHandler: UICollectionViewCell.ConfigurationUpdateHandler? {
        didSet { setNeedsUpdateConfiguration() }
    }

    // MARK: Background configuration

    private var _backgroundConfiguration: UIBackgroundConfiguration?
    /// List cells use their list's default background until the app sets a background of its own.
    var _backgroundIsAutomatic = false
    var _backgroundConfigurationView: _UIBackgroundConfigurationView?

    /// A configuration for the cell's background, drawn behind `contentView`. Setting it clears
    /// `backgroundColor` and `backgroundView`, as on iOS.
    @preconcurrency @MainActor public var backgroundConfiguration: UIBackgroundConfiguration? {
        get { _backgroundIsAutomatic && _listInfo != nil ? defaultBackgroundConfiguration() : _backgroundConfiguration }
        set {
            _backgroundIsAutomatic = false
            _backgroundConfiguration = newValue
            if newValue != nil {
                // Not the app's own color, so a proxy's still applies, as on iOS.
                _withoutAppearanceTracking { super.backgroundColor = nil }
                backgroundView = nil
            }
            _applyBackgroundConfiguration()
        }
    }

    /// The background for the cell's place: its list's style, or clear outside lists.
    @preconcurrency @MainActor public func defaultBackgroundConfiguration() -> UIBackgroundConfiguration {
        guard let info = _listInfo else { return .clear() }
        var c = UIBackgroundConfiguration._forList(info.appearance, role: info.role)
        if info.role == .cell, info.style.configuration.backgroundColor != nil, info.appearance == .plain {
            c.backgroundColor = info.style.backgroundColor
        }
        return c
    }

    open override var backgroundColor: UIColor? {
        get { super.backgroundColor }
        set {
            if newValue != nil, _backgroundIsAutomatic || _backgroundConfiguration != nil {
                _backgroundIsAutomatic = false
                _backgroundConfiguration = nil
                _applyBackgroundConfiguration()
            }
            super.backgroundColor = newValue
        }
    }

    func _applyBackgroundConfiguration() {
        let config: UIBackgroundConfiguration? = _backgroundIsAutomatic ? (_listInfo != nil ? defaultBackgroundConfiguration() : nil) : _backgroundConfiguration
        guard let config else {
            _backgroundConfigurationView?.removeFromSuperview()
            _backgroundConfigurationView = nil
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
        setNeedsLayout()
    }

    @preconcurrency @MainActor open var configurationState: UICellConfigurationState {
        var state = UICellConfigurationState(traitCollection: traitCollection)
        state.isSelected = _isSelected
        state.isHighlighted = _isHighlighted
        state.isDisabled = !isUserInteractionEnabled
        state.isFocused = isFocused
        state.isEditing = _isEditing
        state.isExpanded = _isExpanded
        state.isSwiped = _isSwiped
        state.isReordering = _isReordering
        if let info = _listInfo { state[_listAppearanceStateKey] = AnyHashable(info.appearance) }
        return state
    }

    private var _needsConfigurationUpdate = false

    open func setNeedsUpdateConfiguration() {
        _needsConfigurationUpdate = true
        setNeedsLayout()
    }

    @preconcurrency @MainActor open func updateConfiguration(using state: UICellConfigurationState) {
        if automaticallyUpdatesContentConfiguration, let config = contentConfiguration, let view = _configuredContentView {
            view.configuration = config.updated(for: state)
        }
        configurationUpdateHandler?(self, state)
    }

    func _stateChanged() {
        _needsConfigurationUpdate = false
        updateConfiguration(using: configurationState)
        if _backgroundConfigurationView != nil { _applyBackgroundConfiguration() }
    }

    /// Sizes the content view to the cell, as dequeuing does on iOS before the data source configures the cell.
    func _fitContentViewToBounds() {
        if _contentView.frame != bounds { _contentView.frame = bounds }
        if let view = _configuredContentView, view.frame != _contentView.bounds { view.frame = _contentView.bounds }
    }

    open override func layoutSubviews() {
        if _needsConfigurationUpdate { _stateChanged() }
        super.layoutSubviews()
        _contentView.frame = bounds
        backgroundView?.frame = bounds
        if selectedBackgroundView?.superview === self { selectedBackgroundView?.frame = bounds }
        _configuredContentView?.frame = _contentView.bounds
        _layoutBackgroundConfigurationView()
    }

    func _layoutBackgroundConfigurationView() {
        guard let view = _backgroundConfigurationView else { return }
        let m = directionalLayoutMargins
        view.frame = _UIBackgroundConfigurationView.frame(for: view.configuration, in: bounds, margins: m)
        if subviews.first !== view { sendSubviewToBack(view) }
    }

    open override func sizeThatFits(_ size: CGSize) -> CGSize {
        if let view = _configuredContentView { return view.sizeThatFits(size) }
        return bounds.size
    }

    // MARK: @generated stubs begin UICollectionViewCell
    // MARK: @generated stubs end
}

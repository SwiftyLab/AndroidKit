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

/// A reusable section header or footer. `UITableView` also uses one for `titleForHeaderInSection` /
/// `titleForFooterInSection`, styled for the table's style.
@preconcurrency @MainActor open class UITableViewHeaderFooterView: UIView {

    public init(reuseIdentifier: String?) {
        _reuseIdentifier = reuseIdentifier
        super.init(frame: .zero)
        _setup()
    }

    public required init?(coder: NSCoder) {
        _reuseIdentifier = coder._interfaceBuilderValue("reuseIdentifier")
        super.init(coder: coder)
        _setup()
    }

    public override convenience init(frame: CGRect) {
        self.init(reuseIdentifier: nil)
        self.frame = frame
    }

    /// How `UITableView` makes a view of a registered class: see `UITableViewCell.init(_reuseIdentifier:)`.
    public required convenience init(_reuseIdentifier identifier: String) {
        self.init(reuseIdentifier: identifier)
        _reuseIdentifier = identifier
    }

    private func _setup() {
        _contentView.frame = bounds
        addSubview(_contentView)
    }

    var _reuseIdentifier: String?
    open var reuseIdentifier: String? { _reuseIdentifier }

    private var _hasCustomBackgroundColor = false
    open override var backgroundColor: UIColor? {
        get { super.backgroundColor }
        set { _hasCustomBackgroundColor = true; super.backgroundColor = newValue }
    }

    /// The table style's default background, unless the app set a color or a background view.
    func _applyDefaultBackgroundColor(_ color: UIColor?) {
        let color = backgroundView == nil ? color : nil
        if !_hasCustomBackgroundColor, super.backgroundColor != color { _withoutAppearanceTracking { super.backgroundColor = color } }
    }
    open func prepareForReuse() {}

    /// How the table shows the view: its style, and whether it's a footer.
    var _tableStyle: UITableView.Style = .plain { didSet { if _tableStyle != oldValue { _styleChanged() } } }
    var _isFooter = false { didSet { if _isFooter != oldValue { _styleChanged() } } }

    private var _ownLook: _ListLook?
    /// The theme's list style: the table's, which gives it to its headers and footers, or the view's own.
    var _look: _ListLook {
        get {
            if let look = _ownLook { return look }
            let look = _ListLook.of(self)
            _ownLook = look
            return look
        }
        set {
            guard newValue !== _ownLook else { return }
            let isChange = _ownLook != nil || newValue.style.header != nil
            _ownLook = newValue
            if isChange { _styleChanged() }
        }
    }

    private let _contentView = UIView()
    open var contentView: UIView { _contentView }

    private var _textLabel: UILabel?
    private var _detailTextLabel: UILabel?

    open var textLabel: UILabel? {
        if let l = _textLabel { return l }
        let l = UILabel()
        l.numberOfLines = 0
        _textLabel = l
        _styleLabels()
        _contentView.addSubview(l)
        setNeedsLayout()
        return l
    }

    open var detailTextLabel: UILabel? {
        if let l = _detailTextLabel { return l }
        let l = UILabel()
        l._withoutAppearanceTracking {
            l.font = .preferredFont(forTextStyle: .footnote)
            l.textColor = .secondaryLabel
        }
        l.adjustsFontForContentSizeCategory = true
        _contentView.addSubview(l)
        _detailTextLabel = l
        setNeedsLayout()
        return l
    }

    open var backgroundView: UIView? {
        didSet {
            guard backgroundView !== oldValue else { return }
            oldValue?.removeFromSuperview()
            if let v = backgroundView { insertSubview(v, at: 0) }
            setNeedsLayout()
        }
    }

    /// The title shown for `titleForHeaderInSection` (uppercased in grouped tables, as on iOS).
    var _title: String? {
        didSet {
            guard _title != oldValue else { return }
            let shown = _uppercasesTitle ? _title?.uppercased() : _title
            if textLabel?.text != shown { textLabel?.text = shown }
            setNeedsLayout()
        }
    }

    private var _uppercasesTitle: Bool { _tableStyle != .plain && !_isFooter && _look.style.header == nil }

    private func _styleChanged() {
        _styleLabels()
        let t = _title
        _title = nil
        _title = t
        setNeedsLayout()
    }

    /// The title's defaults for the table's style. As on iOS, label proxies for headers win over them
    /// (`UILabel.appearance(whenContainedInInstancesOf: [UITableViewHeaderFooterView.self])`), as do the app's values.
    private func _styleLabels() {
        guard let l = _textLabel else { return }
        l.adjustsFontForContentSizeCategory = true
        let small = _isFooter || _tableStyle != .plain
        let header = _isFooter ? nil : _look.style.header
        l._withoutAppearanceTracking {
            if !l._hasSetAppearance(_AppearanceKey(slot: .labelFont)) {
                l.font = header.map { _ListLook.font($0.title) } ?? (small ? .preferredFont(forTextStyle: .footnote)
                    : UIFontMetrics(forTextStyle: .subheadline).scaledFont(for: .systemFont(ofSize: 15, weight: .semibold)))
            }
            if !l._hasSetAppearance(_AppearanceKey(slot: .labelTextColor)) {
                l.textColor = header.map { (small ? $0.groupedColor : $0.plainColor).dynamic } ?? (small ? .secondaryLabel : .label)
            }
        }
        if l.window != nil { _Appearance.apply(to: l) }
    }

    // MARK: Configurations

    @preconcurrency @MainActor public var contentConfiguration: (any UIContentConfiguration)? {
        didSet {
            _configuredContentView?.removeFromSuperview()
            _configuredContentView = nil
            guard let config = contentConfiguration else { return }
            let view = config.makeContentView()
            _contentView.addSubview(view)
            _configuredContentView = view
            setNeedsLayout()
        }
    }
    private var _configuredContentView: (any UIView & UIContentView)?
    open var automaticallyUpdatesContentConfiguration = true
    open var automaticallyUpdatesBackgroundConfiguration = true

    @preconcurrency @MainActor public func defaultContentConfiguration() -> UIListContentConfiguration {
        switch (_tableStyle, _isFooter) {
        case (.plain, false): return .plainHeader()
        case (.plain, true): return .plainFooter()
        case (_, false): return .groupedHeader()
        case (_, true): return .groupedFooter()
        }
    }

    // MARK: Layout

    /// The horizontal inset of the title: the cells' text inset (more in inset-grouped tables).
    private var _horizontalInset: CGFloat { _tableStyle == .insetGrouped ? 32 : 16 }

    /// Below the title of a grouped table's header.
    private var _bottomPadding: CGFloat { _look.style.header?.bottomPadding ?? 6 }

    private func _labelFrame(in size: CGSize) -> CGRect {
        guard let l = _textLabel, !(l.text ?? "").isEmpty || (l.attributedText?.length ?? 0) > 0 else { return .zero }
        let x = _horizontalInset
        let width = max(0, size.width - 2 * x)
        let h = ceil(l.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height)
        let y: CGFloat
        switch (_tableStyle, _isFooter) {
        case (.plain, _): y = ((size.height - h) / 2).rounded()
        case (_, false): y = size.height - _bottomPadding - h
        case (_, true): y = 6
        }
        return CGRect(x: x, y: y, width: width, height: h)
    }

    open override func layoutSubviews() {
        super.layoutSubviews()
        _updateConfigurationIfNeeded()
        if let v = _backgroundConfigurationView {
            v.frame = _UIBackgroundConfigurationView.frame(for: v.configuration, in: bounds, margins: directionalLayoutMargins)
        }
        backgroundView?.frame = bounds
        _contentView.frame = bounds
        if let view = _configuredContentView {
            view.frame = _contentView.bounds
        } else {
            _textLabel?.frame = _labelFrame(in: bounds.size)
            if let d = _detailTextLabel, let t = _textLabel {
                let s = d.sizeThatFits(CGSize(width: max(0, bounds.width - 2 * _horizontalInset), height: .greatestFiniteMagnitude))
                d.frame = CGRect(x: _horizontalInset, y: t.frame.maxY, width: max(0, bounds.width - 2 * _horizontalInset), height: ceil(s.height))
            }
        }
    }

    /// The height the view needs at `width` (for automatic header and footer heights).
    func _preferredHeight(forWidth width: CGFloat) -> CGFloat {
        if let view = _configuredContentView {
            return ceil(view.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height)
        }
        if !_contentView.constraints.isEmpty || _contentView.subviews.contains(where: { !$0.translatesAutoresizingMaskIntoConstraints }) {
            let s = _contentView.systemLayoutSizeFitting(CGSize(width: width, height: 0), withHorizontalFittingPriority: .required,
                                                         verticalFittingPriority: .fittingSizeLevel)
            return ceil(s.height)
        }
        let label = _labelFrame(in: CGSize(width: width, height: 1000))
        guard label.height > 0 else { return 0 }
        switch (_tableStyle, _isFooter) {
        case (.plain, _): return max(28, label.height + 12)
        case (_, false): return label.height + 16 + _bottomPadding
        case (_, true): return label.height + 22
        }
    }

    // MARK: Background configuration and state

    private var _backgroundConfiguration: UIBackgroundConfiguration?
    private var _backgroundConfigurationView: _UIBackgroundConfigurationView?

    /// Drawn behind the content, replacing `backgroundColor` and `backgroundView`, as on iOS.
    @preconcurrency @MainActor public var backgroundConfiguration: UIBackgroundConfiguration? {
        get { _backgroundConfiguration }
        set {
            _backgroundConfiguration = newValue
            if newValue != nil {
                _hasCustomBackgroundColor = true
                super.backgroundColor = nil
                backgroundView = nil
            }
            _applyBackgroundConfiguration()
        }
    }

    /// The table style's header and footer background.
    @preconcurrency @MainActor public func defaultBackgroundConfiguration() -> UIBackgroundConfiguration {
        _tableStyle == .plain ? .listPlainHeaderFooter() : .listGroupedHeaderFooter()
    }

    private func _applyBackgroundConfiguration() {
        guard let config = _backgroundConfiguration else {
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

    @preconcurrency @MainActor public var configurationUpdateHandler: UITableViewHeaderFooterView.ConfigurationUpdateHandler? {
        didSet { setNeedsUpdateConfiguration() }
    }

    /// The view's traits, and whether it's disabled.
    @preconcurrency @MainActor open var configurationState: UIViewConfigurationState {
        var state = UIViewConfigurationState(traitCollection: traitCollection)
        state.isDisabled = !isUserInteractionEnabled
        state.isFocused = isFocused
        return state
    }

    private var _needsConfigurationUpdate = false

    /// Updates the configurations at the next layout.
    open func setNeedsUpdateConfiguration() {
        guard !_needsConfigurationUpdate else { return }
        _needsConfigurationUpdate = true
        setNeedsLayout()
    }

    /// Applies the state to the content configuration and runs `configurationUpdateHandler`. Overrides
    /// call `super`.
    @preconcurrency @MainActor open func updateConfiguration(using state: UIViewConfigurationState) {
        if automaticallyUpdatesContentConfiguration, let config = contentConfiguration, let view = _configuredContentView {
            view.configuration = config.updated(for: state)
        }
        configurationUpdateHandler?(self, state)
    }

    /// Runs a pending configuration update; called as the view lays out.
    private func _updateConfigurationIfNeeded() {
        guard _needsConfigurationUpdate else { return }
        _needsConfigurationUpdate = false
        updateConfiguration(using: configurationState)
        if _backgroundConfiguration != nil { _applyBackgroundConfiguration() }
    }

    // MARK: @generated stubs begin UITableViewHeaderFooterView
    // MARK: @generated stubs end
}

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

/// The search bar: an optional prompt, a `UISearchTextField` (with the bookmark or results button), an
/// optional Cancel button that slides in, and an optional scope bar below. The bar is the field's delegate
/// and passes editing on to its own delegate, as iOS does; the keyboard's action key is Search. Its measurements are the
/// theme's (`UITheme.Controls.SearchBar`).
@preconcurrency @MainActor open class UISearchBar: UIView, UIBarPositioning, UITextInputTraits, UILookToDictateCapable {
    private let _field = UISearchTextField()
    private let _fieldDelegate = _SearchFieldDelegate()
    private let _cancelButton = UIButton(type: .system)
    private let _promptLabel = UILabel()
    private let _scopeBar = _SearchScopeBar()
    private let _bookmarkButton = _SearchIconButton(glyph: .bookmark)
    private let _resultsButton = _SearchIconButton(glyph: .resultsList)
    private let _backgroundImageView = UIImageView()
    private var _showsCancelButton = false
    private var _placeholder: String?
    private var _icons: [Int: UIImage] = [:]
    private var _iconAdjustments: [UISearchBar.Icon: UIOffset] = [:]
    private var _backgroundImages: [Int: UIImage] = [:]
    private var _searchFieldBackgroundImages: [UInt: UIImage] = [:]

    private var _searchStyle: UITheme.Controls.SearchBar { traitCollection.theme._control(\.searchBar) }
    static let promptHeight: CGFloat = 20

    public override init(frame: CGRect) {
        super.init(frame: frame)
        _searchBarSetup()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        _searchBarSetup()
    }

    public convenience init() { self.init(frame: .zero) }

    private func _searchBarSetup() {
        isOpaque = false
        _backgroundImageView.isHidden = true
        addSubview(_backgroundImageView)
        _fieldDelegate.searchBar = self
        _field.delegate = _fieldDelegate
        _field.enablesReturnKeyAutomatically = true
        _field.addAction(UIAction { [weak self] _ in self?._textChanged() }, for: .editingChanged)
        addSubview(_field)
        _promptLabel.font = .systemFont(ofSize: 13)
        _promptLabel.textColor = .secondaryLabel
        _promptLabel.textAlignment = .center
        _promptLabel.isHidden = true
        addSubview(_promptLabel)
        _cancelButton.setTitle("Cancel", for: .normal)
        _cancelButton.titleLabel?.font = _searchStyle.cancelTitle._font
        _cancelButton.isHidden = true
        _cancelButton.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.delegate?.searchBarCancelButtonClicked(self)
        }, for: .touchUpInside)
        addSubview(_cancelButton)
        _bookmarkButton.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.delegate?.searchBarBookmarkButtonClicked(self)
        }, for: .touchUpInside)
        _bookmarkButton.accessibilityLabel = "Bookmarks"
        _resultsButton.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.delegate?.searchBarResultsListButtonClicked(self)
        }, for: .touchUpInside)
        _resultsButton.accessibilityLabel = "Results"
        _scopeBar.isHidden = true
        _scopeBar.onChange = { [weak self] index in
            guard let self else { return }
            self.delegate?.searchBar(self, selectedScopeButtonIndexDidChange: index)
        }
        addSubview(_scopeBar)
        _updateStyle()
    }

    // MARK: Text

    open weak var delegate: (any UISearchBarDelegate)?
    /// Called when the field's selection changes while it's edited (SwiftUI's `searchSelection`).
    package var _selectionDidChange: (@MainActor () -> Void)?

    open var searchTextField: UISearchTextField { _field }

    open var text: String? {
        get { _field.text }
        set {
            _field.text = newValue
            _updateRightButtons()
        }
    }

    /// Nil by default, while the field shows "Search", as on iOS.
    open var placeholder: String? {
        get { _placeholder }
        set {
            _placeholder = newValue
            _field.placeholder = newValue ?? "Search"
        }
    }

    open var prompt: String? {
        didSet {
            _promptLabel.text = prompt
            _promptLabel.isHidden = prompt == nil
            _sizeChanged()
        }
    }

    private func _textChanged() {
        _updateRightButtons()
        delegate?.searchBar(self, textDidChange: _field.text ?? "")
    }

    // MARK: Style

    open var searchBarStyle: UISearchBar.Style = .default { didSet { _updateStyle() } }
    open var barStyle: UIBarStyle = .default { didSet { _updateStyle() } }
    open var isTranslucent = true { didSet { _updateStyle() } }
    open var barTintColor: UIColor? { didSet { _updateStyle(); _appearanceDidSet(.searchBarTint, \UISearchBar.barTintColor) } }
    open var barPosition: UIBarPosition { .any }
    open var isLookToDictateEnabled = false
    open var isEnabled = true {
        didSet {
            _field.isEnabled = isEnabled
            _cancelButton.isEnabled = isEnabled
            _scopeBar.isUserInteractionEnabled = isEnabled
            _scopeBar.alpha = isEnabled ? 1 : 0.5
        }
    }

    /// Whether the bar sits in a navigation bar (a search controller's): the navigation bar's background shows
    /// behind it, as on iOS, instead of its own.
    private var _isInNavigationBar: Bool {
        var v = superview
        while let current = v {
            if current is UINavigationBar { return true }
            v = current.superview
        }
        return false
    }

    open override func didMoveToSuperview() {
        super.didMoveToSuperview()
        _updateStyle()
    }

    private func _updateStyle() { _withoutAppearanceTracking { _applyStyle() } }

    private func _applyStyle() {
        let image = _backgroundImages[UIBarMetrics.default.rawValue] ?? _backgroundImages[-1]
        _backgroundImageView.image = image
        _backgroundImageView.isHidden = image == nil
        switch _isInNavigationBar && image == nil && barTintColor == nil ? .minimal : searchBarStyle {
        case .minimal:
            backgroundColor = nil
        case .default, .prominent:
            if image != nil {
                backgroundColor = nil
            } else if let barTintColor {
                backgroundColor = barTintColor
            } else {
                backgroundColor = barStyle == .black ? UIColor(white: 0.08, alpha: isTranslucent ? 0.94 : 1) : .systemBackground
            }
        @unknown default:
            backgroundColor = nil
        }
        if barStyle == .black { _field.keyboardAppearance = .dark }
        setNeedsDisplay()
    }

    open override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        _applyTheme()
    }

    open override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil { _applyTheme() }
    }

    private func _applyTheme() {
        _cancelButton.titleLabel?.font = _searchStyle.cancelTitle._font
        _scopeBar.setNeedsDisplay()
        _sizeChanged()
    }

    open override func tintColorDidChange() {
        super.tintColorDidChange()
        _scopeBar.setNeedsDisplay()
    }

    // MARK: Buttons

    open var showsCancelButton: Bool {
        get { _showsCancelButton }
        set { setShowsCancelButton(newValue, animated: false) }
    }

    open func setShowsCancelButton(_ showsCancelButton: Bool, animated: Bool) {
        guard showsCancelButton != _showsCancelButton else { return }
        _showsCancelButton = showsCancelButton
        if showsCancelButton { _cancelButton.isHidden = false }
        let apply = {
            self.layoutSubviews()
            self._cancelButton.alpha = showsCancelButton ? 1 : 0
        }
        if animated, window != nil {
            UIView.animate(withDuration: 0.25, delay: 0, options: [.allowUserInteraction], animations: apply) { _ in
                if !self._showsCancelButton { self._cancelButton.isHidden = true }
            }
        } else {
            apply()
            _cancelButton.isHidden = !showsCancelButton
        }
        setNeedsLayout()
    }

    open var showsBookmarkButton = false { didSet { _updateRightButtons() } }
    open var showsSearchResultsButton = false { didSet { _updateRightButtons() } }
    open var isSearchResultsButtonSelected = false { didSet { _resultsButton.isSelected = isSearchResultsButtonSelected } }

    /// The results button (or else the bookmark button) shows while the field is empty; the clear button
    /// takes its place once there's text.
    private func _updateRightButtons() {
        let empty = (_field.text ?? "").isEmpty
        let button: _SearchIconButton? = showsSearchResultsButton ? _resultsButton : showsBookmarkButton ? _bookmarkButton : nil
        if let button {
            if _field.rightView !== button { _field.rightView = button }
            _field.rightViewMode = empty ? .always : .never
        } else if _field.rightView != nil {
            _field.rightView = nil
            _field.rightViewMode = .never
        }
        _field.setNeedsLayout()
    }

    // MARK: Scope bar

    open var scopeButtonTitles: [String]? {
        didSet {
            _scopeBar.titles = scopeButtonTitles ?? []
            if selectedScopeButtonIndex >= _scopeBar.titles.count { selectedScopeButtonIndex = 0 }
            _sizeChanged()
        }
    }

    open var selectedScopeButtonIndex: Int {
        get { _scopeBar.selectedIndex }
        set { _scopeBar.selectedIndex = max(0, newValue) }
    }

    open var showsScopeBar = false { didSet { _sizeChanged() } }

    open func setShowsScope(_ show: Bool, animated animate: Bool) {
        guard show != showsScopeBar else { return }
        showsScopeBar = show
        if animate, window != nil {
            UIView.animate(withDuration: 0.25, delay: 0, options: [.allowUserInteraction]) { self.superview?.layoutIfNeeded() ?? self.layoutIfNeeded() }
        }
    }

    private var _showsScope: Bool { showsScopeBar && (scopeButtonTitles?.count ?? 0) > 1 }

    /// How much taller the scope buttons make the bar: a navigation bar that holds it adds this to its search row.
    var _scopeBarHeight: CGFloat { _showsScope ? _searchStyle.scopeHeight : 0 }

    private func _sizeChanged() {
        invalidateIntrinsicContentSize()
        setNeedsLayout()
        // A navigation bar sizes its search row from the bar, so it lays out again too.
        var view = superview
        while let current = view, !(current is UINavigationBar) { view = current.superview }
        (view as? UINavigationBar)?._controller?._barNeedsLayout()
    }

    // MARK: Images and adjustments

    open var backgroundImage: UIImage? {
        get { _backgroundImages[UIBarMetrics.default.rawValue] }
        set { setBackgroundImage(newValue, for: .any, barMetrics: .default) }
    }

    @discardableResult open func backgroundImage(for barPosition: UIBarPosition, barMetrics: UIBarMetrics) -> UIImage? {
        _backgroundImages[barMetrics.rawValue]
    }

    open func setBackgroundImage(_ backgroundImage: UIImage?, for barPosition: UIBarPosition, barMetrics: UIBarMetrics) {
        _backgroundImages[barMetrics.rawValue] = backgroundImage
        _updateStyle()
        _appearanceDidSet(_AppearanceKey(slot: .searchBarBackgroundImage, a: barMetrics.rawValue)) {
            ($0 as? UISearchBar)?.setBackgroundImage(backgroundImage, for: barPosition, barMetrics: barMetrics)
        }
    }

    open var scopeBarBackgroundImage: UIImage? {
        didSet {
            _scopeBar.backgroundImage = scopeBarBackgroundImage
            _appearanceDidSet(.searchBarScopeBackgroundImage, \UISearchBar.scopeBarBackgroundImage)
        }
    }

    @discardableResult open func searchFieldBackgroundImage(for state: UIControl.State) -> UIImage? {
        _searchFieldBackgroundImages[state.rawValue]
    }

    open func setSearchFieldBackgroundImage(_ backgroundImage: UIImage?, for state: UIControl.State) {
        _searchFieldBackgroundImages[state.rawValue] = backgroundImage
        let normal = _searchFieldBackgroundImages[UIControl.State.normal.rawValue]
        _field.background = normal
        _field.disabledBackground = _searchFieldBackgroundImages[UIControl.State.disabled.rawValue]
        _field._withoutAppearanceTracking { _field.backgroundColor = normal == nil ? UISearchTextField._themeBackground : nil }
        _field.setNeedsDisplay()
        _appearanceDidSet(_AppearanceKey(slot: .searchBarFieldBackgroundImage, a: Int(state.rawValue))) {
            ($0 as? UISearchBar)?.setSearchFieldBackgroundImage(backgroundImage, for: state)
        }
    }

    private func _iconKey(_ icon: UISearchBar.Icon, _ state: UIControl.State) -> Int { icon.rawValue << 16 | Int(state.rawValue) }

    @discardableResult open func image(for icon: UISearchBar.Icon, state: UIControl.State) -> UIImage? {
        _icons[_iconKey(icon, state)]
    }

    open func setImage(_ iconImage: UIImage?, for icon: UISearchBar.Icon, state: UIControl.State) {
        _icons[_iconKey(icon, state)] = iconImage
        let normal = _icons[_iconKey(icon, .normal)]
        switch icon {
        case .search:
            _field._magnifier.image = normal
            _field.setNeedsLayout()
        case .bookmark: _bookmarkButton.glyphView.image = normal
        case .resultsList:
            _resultsButton.glyphView.image = isSearchResultsButtonSelected ? (_icons[_iconKey(icon, .selected)] ?? normal) : normal
        case .clear: break
        @unknown default: break
        }
        _appearanceDidSet(_AppearanceKey(slot: .searchBarIcon, a: icon.rawValue, b: Int(state.rawValue))) {
            ($0 as? UISearchBar)?.setImage(iconImage, for: icon, state: state)
        }
    }

    @discardableResult open func positionAdjustment(for icon: UISearchBar.Icon) -> UIOffset { _iconAdjustments[icon] ?? .zero }

    open func setPositionAdjustment(_ adjustment: UIOffset, for icon: UISearchBar.Icon) {
        _iconAdjustments[icon] = adjustment
        if icon == .search { _field._iconAdjustment = adjustment }
        _appearanceDidSet(_AppearanceKey(slot: .searchBarIconAdjustment, a: icon.rawValue)) {
            ($0 as? UISearchBar)?.setPositionAdjustment(adjustment, for: icon)
        }
    }

    open var searchFieldBackgroundPositionAdjustment = UIOffset.zero {
        didSet {
            setNeedsLayout()
            _appearanceDidSet(.searchBarFieldBackgroundAdjustment, \UISearchBar.searchFieldBackgroundPositionAdjustment)
        }
    }
    open var searchTextPositionAdjustment = UIOffset.zero {
        didSet {
            _field._textAdjustment = searchTextPositionAdjustment
            _appearanceDidSet(.searchBarTextAdjustment, \UISearchBar.searchTextPositionAdjustment)
        }
    }

    private var _scopeBackgroundImages: [UInt: UIImage] = [:]
    private var _scopeDividerImages: [String: UIImage] = [:]

    @discardableResult open func scopeBarButtonBackgroundImage(for state: UIControl.State) -> UIImage? { _scopeBackgroundImages[state.rawValue] }

    open func setScopeBarButtonBackgroundImage(_ backgroundImage: UIImage?, for state: UIControl.State) {
        _scopeBackgroundImages[state.rawValue] = backgroundImage
        _scopeBar.segmentImages = _scopeBackgroundImages
        _appearanceDidSet(_AppearanceKey(slot: .searchBarScopeButtonBackgroundImage, a: Int(state.rawValue))) {
            ($0 as? UISearchBar)?.setScopeBarButtonBackgroundImage(backgroundImage, for: state)
        }
    }

    @discardableResult open func scopeBarButtonDividerImage(forLeftSegmentState leftState: UIControl.State, rightSegmentState rightState: UIControl.State) -> UIImage? {
        _scopeDividerImages["\(leftState.rawValue)-\(rightState.rawValue)"]
    }

    open func setScopeBarButtonDividerImage(_ dividerImage: UIImage?, forLeftSegmentState leftState: UIControl.State, rightSegmentState rightState: UIControl.State) {
        _scopeDividerImages["\(leftState.rawValue)-\(rightState.rawValue)"] = dividerImage
        _appearanceDidSet(_AppearanceKey(slot: .searchBarScopeButtonDividerImage, a: Int(leftState.rawValue), b: Int(rightState.rawValue))) {
            ($0 as? UISearchBar)?.setScopeBarButtonDividerImage(dividerImage, forLeftSegmentState: leftState, rightSegmentState: rightState)
        }
    }

    @discardableResult open func scopeBarButtonTitleTextAttributes(for state: UIControl.State) -> [NSAttributedString.Key: Any]? {
        _scopeBar.titleAttributes[state.rawValue]
    }

    open func setScopeBarButtonTitleTextAttributes(_ attributes: [NSAttributedString.Key: Any]?, for state: UIControl.State) {
        _scopeBar.titleAttributes[state.rawValue] = attributes
        _scopeBar.setNeedsDisplay()
        _appearanceDidSet(_AppearanceKey(slot: .searchBarScopeButtonTitleAttributes, a: Int(state.rawValue))) {
            ($0 as? UISearchBar)?.setScopeBarButtonTitleTextAttributes(attributes, for: state)
        }
    }

    // MARK: Input

    open override var inputAccessoryView: UIView? {
        get { _field.inputAccessoryView }
        set { _field.inputAccessoryView = newValue }
    }

    open override var canBecomeFirstResponder: Bool { _field.canBecomeFirstResponder }

    @discardableResult
    open override func becomeFirstResponder() -> Bool { _field.becomeFirstResponder() }

    @discardableResult
    open override func resignFirstResponder() -> Bool {
        _field.isFirstResponder ? _field.resignFirstResponder() : super.resignFirstResponder()
    }

    open override var isFirstResponder: Bool { _field.isFirstResponder }

    // Text input traits are the field's.
    open var autocapitalizationType: UITextAutocapitalizationType { get { _field.autocapitalizationType } set { _field.autocapitalizationType = newValue } }
    open var autocorrectionType: UITextAutocorrectionType { get { _field.autocorrectionType } set { _field.autocorrectionType = newValue } }
    open var spellCheckingType: UITextSpellCheckingType { get { _field.spellCheckingType } set { _field.spellCheckingType = newValue } }
    open var smartQuotesType: UITextSmartQuotesType { get { _field.smartQuotesType } set { _field.smartQuotesType = newValue } }
    open var smartDashesType: UITextSmartDashesType { get { _field.smartDashesType } set { _field.smartDashesType = newValue } }
    open var smartInsertDeleteType: UITextSmartInsertDeleteType { get { _field.smartInsertDeleteType } set { _field.smartInsertDeleteType = newValue } }
    open var inlinePredictionType: UITextInlinePredictionType { get { _field.inlinePredictionType } set { _field.inlinePredictionType = newValue } }
    open var mathExpressionCompletionType: UITextMathExpressionCompletionType { get { _field.mathExpressionCompletionType } set { _field.mathExpressionCompletionType = newValue } }
    open var grammarCheckingType: UITextGrammarCheckingType { get { _field.grammarCheckingType } set { _field.grammarCheckingType = newValue } }
    open var keyboardType: UIKeyboardType { get { _field.keyboardType } set { _field.keyboardType = newValue } }
    open var keyboardAppearance: UIKeyboardAppearance { get { _field.keyboardAppearance } set { _field.keyboardAppearance = newValue } }
    open var returnKeyType: UIReturnKeyType { get { _field.returnKeyType } set { _field.returnKeyType = newValue } }
    open var enablesReturnKeyAutomatically: Bool { get { _field.enablesReturnKeyAutomatically } set { _field.enablesReturnKeyAutomatically = newValue } }
    open var allowsNumberPadPopover: Bool { get { _field.allowsNumberPadPopover } set { _field.allowsNumberPadPopover = newValue } }
    open var isSecureTextEntry: Bool { get { _field.isSecureTextEntry } set { _field.isSecureTextEntry = newValue } }
    open var textContentType: UITextContentType! { get { _field.textContentType } set { _field.textContentType = newValue } }
    open var passwordRules: UITextInputPasswordRules? { get { _field.passwordRules } set { _field.passwordRules = newValue } }
    open var conversationContext: UIConversationContext? { get { _field.conversationContext } set { _field.conversationContext = newValue } }
    open var writingToolsBehavior: UIWritingToolsBehavior { get { _field.writingToolsBehavior } set { _field.writingToolsBehavior = newValue } }
    open var allowedWritingToolsResultOptions: UIWritingToolsResultOptions { get { _field.allowedWritingToolsResultOptions } set { _field.allowedWritingToolsResultOptions = newValue } }

    // MARK: Editing, from the field's delegate

    func _shouldBeginEditing() -> Bool {
        guard let d = delegate else { return true }
        return _OptionalRequirement.probe { d.searchBarShouldBeginEditing(self) } ?? true
    }

    func _didBeginEditing() { delegate?.searchBarTextDidBeginEditing(self) }

    func _shouldEndEditing() -> Bool {
        guard let d = delegate else { return true }
        return _OptionalRequirement.probe { d.searchBarShouldEndEditing(self) } ?? true
    }

    func _didEndEditing() { delegate?.searchBarTextDidEndEditing(self) }

    func _shouldChange(_ range: NSRange, _ text: String) -> Bool {
        guard let d = delegate else { return true }
        return _OptionalRequirement.probe { d.searchBar(self, shouldChangeTextIn: range, replacementText: text) }
            ?? _OptionalRequirement.probe { d.searchBar(self, shouldChangeTextInRanges: [NSValue(range: range)], replacementText: text) }
            ?? true
    }

    func _searchPressed() { delegate?.searchBarSearchButtonClicked(self) }

    // MARK: Layout

    private var _contentHeight: CGFloat {
        var h = _searchStyle.height
        if prompt != nil { h += Self.promptHeight }
        if _showsScope { h += _searchStyle.scopeHeight }
        return h
    }

    open override var intrinsicContentSize: CGSize { CGSize(width: UIView.noIntrinsicMetric, height: _contentHeight) }

    open override func sizeThatFits(_ size: CGSize) -> CGSize {
        CGSize(width: size.width > 0 ? size.width : (superview?.bounds.width ?? 320), height: _contentHeight)
    }

    open override func layoutSubviews() {
        super.layoutSubviews()
        let b = bounds, style = _searchStyle, fieldHeight = style.fieldHeight
        _backgroundImageView.frame = b
        let inset: CGFloat = 8
        var top: CGFloat = 0
        if prompt != nil {
            _promptLabel.frame = CGRect(x: inset, y: 4, width: b.width - inset * 2, height: Self.promptHeight - 4)
            top = Self.promptHeight
        }
        // The Cancel button slides in from the trailing edge.
        let cancelSize = _cancelButton.intrinsicContentSize
        let cancelWidth = _showsCancelButton ? cancelSize.width + style.cancelSpacing : 0
        let fieldWidth = max(0, b.width - inset * 2 - cancelWidth)
        let fieldY = top + (style.height - fieldHeight) / 2
        let adjust = searchFieldBackgroundPositionAdjustment
        _field.frame = CGRect(x: inset + adjust.horizontal, y: fieldY + adjust.vertical, width: fieldWidth, height: fieldHeight)
        _cancelButton.frame = CGRect(x: _showsCancelButton ? b.width - inset - cancelSize.width : b.width,
                                     y: fieldY, width: cancelSize.width, height: fieldHeight)
        _scopeBar.isHidden = !_showsScope
        if _showsScope {
            _scopeBar.frame = CGRect(x: inset, y: fieldY + fieldHeight + style.scopeSpacing, width: b.width - inset * 2,
                                     height: traitCollection.theme._control(\.segmentedControl).height)
        }
        _bookmarkButton.frame.size = CGSize(width: 28, height: 28)
        _resultsButton.frame.size = CGSize(width: 28, height: 28)
    }

    /// The search field's shortcuts bar item.
    open override var inputAssistantItem: UITextInputAssistantItem { _field.inputAssistantItem }

    // MARK: @generated stubs begin UISearchBar
    // MARK: @generated stubs end
}

extension UISearchBar {
    public enum Icon: Int, Sendable {
        case bookmark = 2
        case clear = 1
        case resultsList = 3
        case search = 0
    }

    public enum Style: UInt, Sendable {
        case `default` = 0
        case minimal = 2
        case prominent = 1
    }
}

/// The search bar's side of its field's delegate.
final class _SearchFieldDelegate: NSObject, UITextFieldDelegate {
    weak var searchBar: UISearchBar?

    func textFieldShouldBeginEditing(_ textField: UITextField) -> Bool { searchBar?._shouldBeginEditing() ?? true }
    func textFieldDidBeginEditing(_ textField: UITextField) { searchBar?._didBeginEditing() }
    func textFieldShouldEndEditing(_ textField: UITextField) -> Bool { searchBar?._shouldEndEditing() ?? true }
    func textFieldDidEndEditing(_ textField: UITextField) { searchBar?._didEndEditing() }
    func textField(_ textField: UITextField, shouldChangeCharactersIn range: NSRange, replacementString string: String) -> Bool {
        searchBar?._shouldChange(range, string) ?? true
    }
    func textFieldShouldClear(_ textField: UITextField) -> Bool { true }
    func textFieldDidChangeSelection(_ textField: UITextField) { searchBar?._selectionDidChange?() }
    /// Search: the delegate's `searchBarSearchButtonClicked`; the field keeps editing, as on iOS.
    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        searchBar?._searchPressed()
        return true
    }
}

/// The bookmark and results-list buttons inside the field.
final class _SearchIconButton: UIControl {
    let glyphView: _SearchGlyphView

    init(glyph: _SearchGlyphView.Glyph) {
        glyphView = _SearchGlyphView(glyph: glyph)
        super.init(frame: CGRect(x: 0, y: 0, width: 28, height: 28))
        glyphView.isUserInteractionEnabled = false
        addSubview(glyphView)
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override var _defaultActionIsSingleTap: Bool { true }
    override var _hasMinimumTouchTarget: Bool { true }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        _controlStateDidChange()
        setNeedsLayout()
    }

    override var intrinsicContentSize: CGSize { CGSize(width: 28, height: 28) }

    override func layoutSubviews() {
        super.layoutSubviews()
        let s = glyphView.intrinsicContentSize
        glyphView.frame = CGRect(x: (bounds.width - s.width) / 2, y: (bounds.height - s.height) / 2, width: s.width, height: s.height)
    }

    override func _controlStateDidChange() {
        super._controlStateDidChange()
        glyphView.color = isSelected ? (tintColor ?? .tintColor) : traitCollection.theme._control(\.searchBar).icon.dynamic
        glyphView.alpha = isHighlighted ? 0.4 : 1
    }
}

/// The scope bar, which looks like the theme's segmented control: iOS's gray track with the selected segment raised on a
/// white card, or Material's connected buttons.
final class _SearchScopeBar: UIControl {
    var titles: [String] = [] { didSet { setNeedsDisplay(); _AccessibilityTree.setNeedsUpdate() } }
    var selectedIndex = 0 { didSet { if selectedIndex != oldValue { setNeedsDisplay(); _AccessibilityTree.setNeedsUpdate() } } }
    var onChange: ((Int) -> Void)?
    var backgroundImage: UIImage? { didSet { setNeedsDisplay() } }
    var segmentImages: [UInt: UIImage] = [:] { didSet { setNeedsDisplay() } }
    var titleAttributes: [UInt: [NSAttributedString.Key: Any]] = [:]
    private var _elements: [_ScopeElement] = []

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        contentMode = .redraw
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    private func _segmentRect(_ i: Int) -> CGRect {
        let w = bounds.width / CGFloat(max(1, titles.count))
        return CGRect(x: CGFloat(i) * w, y: 0, width: w, height: bounds.height)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesEnded(touches, with: event)
        guard let p = touches.first?.location(in: self), bounds.contains(p), !titles.isEmpty else { return }
        select(min(titles.count - 1, max(0, Int(p.x / (bounds.width / CGFloat(titles.count))))))
    }

    func select(_ index: Int) {
        guard index != selectedIndex, titles.indices.contains(index) else { return }
        selectedIndex = index
        sendActions(for: .valueChanged)
        onChange?(index)
    }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let style = traitCollection.theme._control(\.segmentedControl)
        if let backgroundImage {
            backgroundImage.draw(in: bounds)
        } else if style.buttons == nil {
            let track = CGPath(roundedRect: bounds, cornerWidth: 9, cornerHeight: 9, transform: nil)
            ctx.addPath(track)
            ctx.setFillColor(UIColor.tertiarySystemFill.cgColor)
            ctx.fillPath()
        }
        for i in titles.indices {
            let r = _segmentRect(i)
            let selected = i == selectedIndex
            if let image = segmentImages[selected ? UIControl.State.selected.rawValue : UIControl.State.normal.rawValue] {
                image.draw(in: r)
            } else if let buttons = style.buttons {
                drawButton(i, in: r, style: style, buttons: buttons, ctx: ctx)
            } else if selected {
                let card = r.insetBy(dx: 2, dy: 2)
                ctx.setFillColor(UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0.39, alpha: 1) : .white }.cgColor)
                ctx.addPath(CGPath(roundedRect: card, cornerWidth: 7, cornerHeight: 7, transform: nil))
                ctx.fillPath()
            } else if i > 0, i - 1 != selectedIndex {
                ctx.setFillColor(UIColor.separator.cgColor)
                ctx.fill(CGRect(x: r.minX - 0.5, y: r.minY + 8, width: 1, height: r.height - 16))
            }
            var attrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 13, weight: selected ? .semibold : .medium),
                                                        .foregroundColor: UIColor.label]
            if style.buttons != nil {
                attrs = [.font: (selected ? style.selectedTitle : style.title)._font,
                         .foregroundColor: (selected ? style.selectedContent : style.content).resolved(.normal, tint: tintColor, with: traitCollection)]
            }
            if let custom = titleAttributes[UIControl.State.normal.rawValue] { attrs.merge(custom) { $1 } }
            if selected, let custom = titleAttributes[UIControl.State.selected.rawValue] { attrs.merge(custom) { $1 } }
            let title = titles[i] as NSString
            let size = title.size(withAttributes: attrs)
            title.draw(at: CGPoint(x: r.midX - size.width / 2, y: r.midY - size.height / 2), withAttributes: attrs)
        }
    }

    /// A segment of its own beside the others: the selected one has round ends, the others small corners between them.
    private func drawButton(_ i: Int, in r: CGRect, style: UITheme.Controls.SegmentedControl, buttons: UITheme.Controls.ConnectedButtons, ctx: CGContext) {
        let selected = i == selectedIndex, theme = traitCollection.theme
        let isFirst = i == 0, isLast = i == titles.count - 1
        let frame = CGRect(x: r.minX + (isFirst ? 0 : buttons.gap / 2), y: r.minY,
                           width: r.width - (isFirst ? 0 : buttons.gap / 2) - (isLast ? 0 : buttons.gap / 2), height: r.height)
        guard frame.width > 0, frame.height > 0 else { return }
        let outer = theme.shapes.radius(selected ? style.selectionCorner : style.trackCorner, for: frame.size)
        let inner = selected ? outer : theme.shapes.radius(buttons.innerCorner, for: frame.size)
        let left = isFirst ? outer : inner, right = isLast ? outer : inner
        let path = CGMutablePath()
        path.move(to: CGPoint(x: frame.minX, y: frame.midY))
        path.addArc(tangent1End: CGPoint(x: frame.minX, y: frame.minY), tangent2End: CGPoint(x: frame.midX, y: frame.minY), radius: left)
        path.addArc(tangent1End: CGPoint(x: frame.maxX, y: frame.minY), tangent2End: CGPoint(x: frame.maxX, y: frame.midY), radius: right)
        path.addArc(tangent1End: CGPoint(x: frame.maxX, y: frame.maxY), tangent2End: CGPoint(x: frame.midX, y: frame.maxY), radius: right)
        path.addArc(tangent1End: CGPoint(x: frame.minX, y: frame.maxY), tangent2End: CGPoint(x: frame.minX, y: frame.midY), radius: left)
        path.closeSubpath()
        ctx.addPath(path)
        ctx.setFillColor((selected ? style.selection : style.track).resolved(.normal, tint: tintColor, with: traitCollection).cgColor)
        ctx.fillPath()
    }

    // MARK: Accessibility: one button per scope

    override var isAccessibilityElement: Bool { get { false } set { super.isAccessibilityElement = newValue } }

    override var accessibilityElements: [Any]? {
        get {
            var elements: [_ScopeElement] = []
            for (i, title) in titles.enumerated() {
                let element = _elements.indices.contains(i) ? _elements[i] : _ScopeElement(accessibilityContainer: self)
                element.index = i
                element.accessibilityLabel = title
                element.accessibilityTraits = i == selectedIndex ? [.button, .selected] : .button
                element.accessibilityValue = "\(i + 1) of \(titles.count)"
                element.accessibilityFrameInContainerSpace = _segmentRect(i)
                elements.append(element)
            }
            _elements = elements
            return elements
        }
        set { super.accessibilityElements = newValue }
    }
}

final class _ScopeElement: UIAccessibilityElement {
    var index = 0

    override func accessibilityActivate() -> Bool {
        (accessibilityContainer as? _SearchScopeBar)?.select(index)
        return true
    }
}

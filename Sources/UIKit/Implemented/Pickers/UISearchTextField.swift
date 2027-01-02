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

/// The search field: a `UITextField` in the theme's search look (`UITheme.Controls.SearchBar`: iOS's gray rounded rect or
/// Material's capsule, with a magnifying glass and a "Search" placeholder), with tokens. Tokens sit before the text as tinted chips; they aren't characters in
/// the text, so the text's positions start after them. Delete at the start of the text selects the last
/// token, and Delete again removes it.
@preconcurrency @MainActor open class UISearchTextField: UITextField {
    private var _tokens: [UISearchToken] = []
    private var _tokenViews: [_SearchTokenView] = []
    /// The token Delete selected, which the next Delete removes.
    private var _selectedTokenIndex: Int?
    let _magnifier = _SearchGlyphView(glyph: .magnifier)
    /// What the search bar adds to the icon's and the text's positions.
    var _iconAdjustment = UIOffset.zero { didSet { setNeedsLayout() } }
    var _textAdjustment = UIOffset.zero { didSet { setNeedsLayout() } }

    var _searchStyle: UITheme.Controls.SearchBar { traitCollection.theme._control(\.searchBar) }
    /// What the field has from the theme, which the app's own font and corners replace.
    private var _themeFont: UIFont?
    private var _themeRadius: CGFloat?
    static let _themeBackground = UIColor(dynamicProvider: { $0.theme._control(\.searchBar).background.resolved(with: $0) })

    public override init(frame: CGRect) {
        super.init(frame: frame)
        _searchFieldSetup()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        _searchFieldSetup()
    }

    private func _searchFieldSetup() {
        borderStyle = .none
        _withoutAppearanceTracking { backgroundColor = Self._themeBackground }
        _applySearchStyle()
        leftView = _magnifier
        leftViewMode = .always
        clearButtonMode = .whileEditing
        returnKeyType = .search
        placeholder = "Search"
        _suggestions = _SearchSuggestionsController(field: self)
    }

    private func _applySearchStyle() {
        _withoutAppearanceTracking {
            let style = _searchStyle
            if _themeFont == nil || font === _themeFont {
                let themed = style.text._font
                font = themed
                _themeFont = font
            }
        }
        _applyCorner()
        if _magnifier.bounds.width != _searchStyle.iconSize { _magnifier.bounds.size = CGSize(width: _searchStyle.iconSize, height: _searchStyle.iconSize) }
        _magnifier.setNeedsDisplay()
        invalidateIntrinsicContentSize()
        setNeedsLayout()
    }

    /// A capsule's corners follow the field's size.
    private func _applyCorner() {
        guard _themeRadius == nil || layer.cornerRadius == _themeRadius else { return }
        let radius = traitCollection.theme.shapes.radius(_searchStyle.corner, for: bounds.size)
        layer.cornerRadius = radius
        _themeRadius = radius
    }

    open override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        _applySearchStyle()
    }

    open override func didMoveToWindow() {
        super.didMoveToWindow()
        _applySearchStyle()
    }

    // MARK: Placeholder: secondary label gray, as iOS draws it

    open override var placeholder: String? {
        get { super.placeholder }
        set {
            attributedPlaceholder = newValue.map { NSAttributedString(string: $0, attributes: [.foregroundColor: UIColor.secondaryLabel]) }
        }
    }

    // MARK: Tokens

    open var tokens: [UISearchToken] {
        get { _tokens }
        set {
            _tokens = newValue
            _selectedTokenIndex = nil
            _tokensChanged()
        }
    }

    open var tokenBackgroundColor: UIColor! { didSet { _tokensChanged() } }
    open var allowsDeletingTokens = true
    open var allowsCopyingTokens = true
    /// Listed under the field while it's editing (see UISearchSuggestions.swift).
    open var searchSuggestions: [any UISearchSuggestion]? { didSet { _suggestions?.update() } }
    var _suggestions: _SearchSuggestionsController?

    open func insertToken(_ token: UISearchToken, at tokenIndex: Int) {
        _tokens.insert(token, at: min(max(tokenIndex, 0), _tokens.count))
        _selectedTokenIndex = nil
        _tokensChanged()
    }

    open func removeToken(at tokenIndex: Int) {
        guard _tokens.indices.contains(tokenIndex) else { return }
        _tokens.remove(at: tokenIndex)
        _selectedTokenIndex = nil
        _tokensChanged()
    }

    /// Tokens come before the text: every token is at the start of the document.
    @discardableResult open func positionOfToken(at tokenIndex: Int) -> UITextPosition { beginningOfDocument }

    /// The text after the tokens: all of it.
    open var textualRange: UITextRange {
        textRange(from: beginningOfDocument, to: endOfDocument) ?? _TextRange(NSRange(location: 0, length: 0))
    }

    /// The tokens a range covers: all of them when it starts at the beginning (where they sit), else none.
    @discardableResult open func tokens(in textRange: UITextRange) -> [UISearchToken] {
        compare(textRange.start, to: beginningOfDocument) == .orderedSame ? _tokens : []
    }

    /// Turns part of the text into a token: the text goes, the token goes in at `tokenIndex`.
    open func replaceTextualPortion(of textRange: UITextRange, with token: UISearchToken, at tokenIndex: Int) {
        replace(textRange, withText: "")
        insertToken(token, at: tokenIndex)
    }

    private func _tokensChanged() {
        while _tokenViews.count > _tokens.count { _tokenViews.removeLast().removeFromSuperview() }
        while _tokenViews.count < _tokens.count {
            let view = _SearchTokenView()
            _tokenViews.append(view)
            addSubview(view)
        }
        for (i, token) in _tokens.enumerated() {
            let view = _tokenViews[i]
            view.token = token
            view.fillColor = tokenBackgroundColor
            view.isTokenSelected = i == _selectedTokenIndex
        }
        invalidateIntrinsicContentSize()
        setNeedsLayout()
        _updateTextLayout()
        _AccessibilityTree.setNeedsUpdate()
    }

    open override func deleteBackward() {
        let atStart = selectedTextRange.map { compare($0.start, to: beginningOfDocument) == .orderedSame && $0.isEmpty } ?? false
        if atStart, allowsDeletingTokens, !_tokens.isEmpty {
            if let i = _selectedTokenIndex, _tokens.indices.contains(i) {
                removeToken(at: i)
                sendActions(for: .editingChanged)
            } else {
                _selectedTokenIndex = _tokens.count - 1
                _tokensChanged()
            }
            return
        }
        _clearTokenSelection()
        super.deleteBackward()
    }

    open override func insertText(_ text: String) {
        _clearTokenSelection()
        super.insertText(text)
    }

    private func _clearTokenSelection() {
        guard _selectedTokenIndex != nil else { return }
        _selectedTokenIndex = nil
        _tokensChanged()
    }

    // MARK: Layout

    private var _tokensWidth: CGFloat {
        guard !_tokenViews.isEmpty else { return 0 }
        return _tokenViews.map { $0.intrinsicContentSize.width }.reduce(0, +) + CGFloat(_tokenViews.count) * 4
    }

    open override func leftViewRect(forBounds bounds: CGRect) -> CGRect {
        var r = super.leftViewRect(forBounds: bounds)
        r.origin.x += _searchStyle.leadingPadding + _iconAdjustment.horizontal
        r.origin.y += _iconAdjustment.vertical
        return r
    }

    open override func rightViewRect(forBounds bounds: CGRect) -> CGRect {
        var r = super.rightViewRect(forBounds: bounds)
        r.origin.x -= _searchStyle.trailingPadding
        return r
    }

    open override func clearButtonRect(forBounds bounds: CGRect) -> CGRect {
        var r = super.clearButtonRect(forBounds: bounds)
        r.origin.x -= max(0, _searchStyle.trailingPadding - 4) // the field leaves 4
        return r
    }

    open override func textRect(forBounds bounds: CGRect) -> CGRect {
        var r = super.textRect(forBounds: bounds)
        let style = _searchStyle
        let lead = leftView != nil && leftViewMode != .never ? style.iconSpacing : style.leadingPadding
        r.origin.x += lead + _tokensWidth + _textAdjustment.horizontal
        r.origin.y += _textAdjustment.vertical
        r.size.width = max(0, r.width - lead - _tokensWidth - style.trailingPadding)
        return r
    }

    open override var intrinsicContentSize: CGSize {
        var s = super.intrinsicContentSize
        let style = _searchStyle
        s.width += style.leadingPadding + style.iconSpacing + style.trailingPadding + _tokensWidth
        s.height = max(style.fieldHeight, s.height)
        return s
    }

    open override func layoutSubviews() {
        super.layoutSubviews()
        _applyCorner()
        var x = (leftView.map { _ in leftViewRect(forBounds: bounds).maxX } ?? 0) + _searchStyle.iconSpacing
        for view in _tokenViews {
            let s = view.intrinsicContentSize
            view.frame = CGRect(x: x, y: ((bounds.height - s.height) / 2).rounded(), width: s.width, height: s.height)
            x += s.width + 4
        }
    }

    open override func tintColorDidChange() {
        super.tintColorDidChange()
        for view in _tokenViews { view.applyTheme() }
    }

    // MARK: Accessibility: the tokens read before the text

    open override var accessibilityValue: String? {
        get {
            let text = super.accessibilityValue
            guard !_tokens.isEmpty else { return text }
            return (_tokens.map(\.text) + [text ?? ""]).filter { !$0.isEmpty }.joined(separator: ", ")
        }
        set { super.accessibilityValue = newValue }
    }

    open override var accessibilityTraits: UIAccessibilityTraits {
        get { super.accessibilityTraits.union(.searchField) }
        set { super.accessibilityTraits = newValue }
    }

    // MARK: @generated stubs begin UISearchTextField
    // MARK: @generated stubs end
}

/// A search token: an icon and text, plus whatever the app wants to keep with it.
@preconcurrency @MainActor open class UISearchToken: NSObject {
    let _icon: UIImage?
    let _text: String
    var text: String { _text }

    public init(icon: UIImage?, text: String) {
        _icon = icon
        _text = text
        super.init()
    }

    public override init() {
        _icon = nil
        _text = ""
        super.init()
    }

    open var representedObject: Any?

    // MARK: @generated stubs begin UISearchToken
    // MARK: @generated stubs end
}

/// A token's chip: a tinted rounded rect with the text, and the icon before it. In Material it's an outlined input chip.
final class _SearchTokenView: UIView {
    private let _label = UILabel()
    private let _icon = UIImageView()
    var token: UISearchToken? {
        didSet {
            _label.text = token?.text
            _icon.image = token?._icon?.withRenderingMode(.alwaysTemplate)
            _icon.isHidden = token?._icon == nil
            invalidateIntrinsicContentSize()
            setNeedsLayout()
        }
    }
    /// The app's color. The theme's are used without one.
    var fillColor: UIColor? { didSet { applyTheme() } }
    var isTokenSelected = false { didSet { applyTheme() } }
    private var style: UITheme.Controls.SearchToken { traitCollection.theme._control(\.searchToken) }

    override init(frame: CGRect) {
        super.init(frame: frame)
        _label.isUserInteractionEnabled = false
        _icon.contentMode = .scaleAspectFit
        isUserInteractionEnabled = false
        addSubview(_icon)
        addSubview(_label)
        applyTheme()
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func applyTheme() {
        let style = style, traits = traitCollection
        func color(_ color: UITheme.StyleColor) -> UIColor { color.resolved(with: traits, tint: tintColor) }
        _label.font = style.title._font
        layer.cornerRadius = traits.theme.shapes.radius(style.corner, for: CGSize(width: 100, height: style.height))
        layer.borderWidth = isTokenSelected || fillColor != nil ? 0 : style.outlineWidth
        layer.borderColor = color(style.outline).cgColor
        // A selected token (the next Delete removes it) is drawn solid; others are tinted lightly.
        if let fillColor {
            backgroundColor = isTokenSelected ? fillColor : fillColor.withAlphaComponent(0.2)
            _label.textColor = isTokenSelected ? .white : .label
            _icon.tintColor = isTokenSelected ? .white : fillColor
        } else {
            backgroundColor = color(isTokenSelected ? style.selectedBackground : style.background)
            _label.textColor = color(isTokenSelected ? style.selectedContent : style.content)
            _icon.tintColor = color(isTokenSelected ? style.selectedIcon : style.icon)
        }
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        applyTheme()
        guard previousTraitCollection?.theme != traitCollection.theme else { return }
        invalidateIntrinsicContentSize()
        setNeedsLayout()
        superview?.setNeedsLayout()
    }

    override var intrinsicContentSize: CGSize {
        let s = _label.intrinsicContentSize, style = style
        let icon = _icon.isHidden ? 0 : style.iconSize + style.iconSpacing
        return CGSize(width: ceil(s.width) + 2 * style.padding + icon, height: style.height)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let style = style
        var x = style.padding
        if !_icon.isHidden {
            _icon.frame = CGRect(x: x, y: (bounds.height - style.iconSize) / 2, width: style.iconSize, height: style.iconSize)
            x += style.iconSize + style.iconSpacing
        }
        let s = _label.intrinsicContentSize
        _label.frame = CGRect(x: x, y: (bounds.height - s.height) / 2, width: max(0, bounds.width - x - style.padding), height: s.height)
    }
}

/// The search bar's glyphs, drawn with strokes in the secondary label color (or the tint for a selected
/// results button), since SF Symbols aren't available.
final class _SearchGlyphView: UIView {
    enum Glyph { case magnifier, bookmark, resultsList }
    let glyph: Glyph
    /// The search icon's in the theme, unless the app or a button sets one.
    var color: UIColor! {
        get { ownColor ?? Self.themeColor }
        set { ownColor = newValue; setNeedsDisplay() }
    }
    private var ownColor: UIColor?
    private static let themeColor = UIColor(dynamicProvider: { $0.theme._control(\.searchBar).searchIcon.resolved(with: $0) })
    /// An image set with `setImage(_:for:state:)`, drawn instead.
    var image: UIImage? { didSet { invalidateIntrinsicContentSize(); setNeedsDisplay() } }

    init(glyph: Glyph) {
        self.glyph = glyph
        super.init(frame: CGRect(origin: .zero, size: CGSize(width: 20, height: 20)))
        isOpaque = false
        contentMode = .redraw
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    /// A tint set on the glyph itself colors it, as it would the image view iOS has here
    /// (`searchTextField.leftView?.tintColor = .white`); an inherited tint doesn't.
    override var tintColor: UIColor! {
        get { super.tintColor }
        set {
            super.tintColor = newValue
            color = newValue
        }
    }

    override var intrinsicContentSize: CGSize {
        if let image { return image.size }
        let size = traitCollection.theme._control(\.searchBar).iconSize
        // iOS's bookmark and results glyphs are larger than its magnifying glass.
        let side = glyph == .magnifier ? size : max(22, size)
        return CGSize(width: side, height: side)
    }

    override func sizeThatFits(_ size: CGSize) -> CGSize { intrinsicContentSize }

    override func draw(_ rect: CGRect) {
        if let image {
            image.draw(in: bounds)
            return
        }
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        ctx.setStrokeColor(color.cgColor)
        ctx.setFillColor(color.cgColor)
        ctx.setLineCap(.round)
        let b = bounds
        switch glyph {
        case .magnifier:
            // A ring and a handle down to the right, about 15 pt across.
            let s = min(b.width, b.height)
            let r = s * 0.31
            let c = CGPoint(x: b.midX - s * 0.08, y: b.midY - s * 0.08)
            ctx.setLineWidth(max(1.6, s * 0.1))
            ctx.strokeEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
            let d = r * 0.7071
            ctx.setLineWidth(max(2, s * 0.13))
            ctx.move(to: CGPoint(x: c.x + d + 0.5, y: c.y + d + 0.5))
            ctx.addLine(to: CGPoint(x: c.x + s * 0.42, y: c.y + s * 0.42))
            ctx.strokePath()
        case .bookmark:
            // An open book: two pages.
            let w = b.width * 0.8, h = b.height * 0.62
            let x = b.midX - w / 2, y = b.midY - h / 2
            ctx.setLineWidth(1.5)
            ctx.setLineJoin(.round)
            ctx.move(to: CGPoint(x: b.midX, y: y + 2))
            ctx.addLine(to: CGPoint(x: b.midX, y: y + h))
            ctx.move(to: CGPoint(x: b.midX, y: y + 2))
            ctx.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: b.midX - w * 0.2, y: y - 2))
            ctx.addLine(to: CGPoint(x: x, y: y + h - 2))
            ctx.addQuadCurve(to: CGPoint(x: b.midX, y: y + h), control: CGPoint(x: b.midX - w * 0.2, y: y + h - 4))
            ctx.addQuadCurve(to: CGPoint(x: x + w, y: y + h - 2), control: CGPoint(x: b.midX + w * 0.2, y: y + h - 4))
            ctx.addLine(to: CGPoint(x: x + w, y: y))
            ctx.addQuadCurve(to: CGPoint(x: b.midX, y: y + 2), control: CGPoint(x: b.midX + w * 0.2, y: y - 2))
            ctx.strokePath()
        case .resultsList:
            // Three dots and three lines in a circle.
            let s = min(b.width, b.height) - 2
            let circle = CGRect(x: b.midX - s / 2, y: b.midY - s / 2, width: s, height: s)
            ctx.setLineWidth(1.5)
            ctx.strokeEllipse(in: circle)
            for i in -1...1 {
                let y = b.midY + CGFloat(i) * s * 0.2
                ctx.fillEllipse(in: CGRect(x: b.midX - s * 0.25 - 1, y: y - 1, width: 2, height: 2))
                ctx.move(to: CGPoint(x: b.midX - s * 0.12, y: y))
                ctx.addLine(to: CGPoint(x: b.midX + s * 0.27, y: y))
            }
            ctx.strokePath()
        }
    }
}

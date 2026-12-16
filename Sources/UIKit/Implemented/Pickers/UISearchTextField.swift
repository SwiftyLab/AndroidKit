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

/// The search field: a `UITextField` in iOS's search look (a gray rounded rect with a magnifying glass and a
/// "Search" placeholder), with tokens. Tokens sit before the text as tinted chips; they aren't characters in
/// the text, so the text's positions start after them. Delete at the start of the text selects the last
/// token, and Delete again removes it.
@MainActor open class UISearchTextField: UITextField {
    private var _tokens: [UISearchToken] = []
    private var _tokenViews: [_SearchTokenView] = []
    /// The token Delete selected, which the next Delete removes.
    private var _selectedTokenIndex: Int?
    let _magnifier = _SearchGlyphView(glyph: .magnifier)
    /// What the search bar adds to the icon's and the text's positions.
    var _iconAdjustment = UIOffset.zero { didSet { setNeedsLayout() } }
    var _textAdjustment = UIOffset.zero { didSet { setNeedsLayout() } }

    static let height: CGFloat = 36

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
        _withoutAppearanceTracking { backgroundColor = .tertiarySystemFill }
        layer.cornerRadius = 10
        font = .systemFont(ofSize: 17)
        leftView = _magnifier
        leftViewMode = .always
        clearButtonMode = .whileEditing
        returnKeyType = .search
        placeholder = "Search"
        _suggestions = _SearchSuggestionsController(field: self)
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
            view.fillColor = tokenBackgroundColor ?? tintColor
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
        r.origin.x += 8 + _iconAdjustment.horizontal
        r.origin.y += _iconAdjustment.vertical
        return r
    }

    open override func rightViewRect(forBounds bounds: CGRect) -> CGRect {
        var r = super.rightViewRect(forBounds: bounds)
        r.origin.x -= 6
        return r
    }

    open override func clearButtonRect(forBounds bounds: CGRect) -> CGRect {
        var r = super.clearButtonRect(forBounds: bounds)
        r.origin.x -= 2
        return r
    }

    open override func textRect(forBounds bounds: CGRect) -> CGRect {
        var r = super.textRect(forBounds: bounds)
        let lead: CGFloat = leftView != nil && leftViewMode != .never ? 6 : 8
        r.origin.x += lead + _tokensWidth + _textAdjustment.horizontal
        r.origin.y += _textAdjustment.vertical
        r.size.width = max(0, r.width - lead - _tokensWidth - 6)
        return r
    }

    open override var intrinsicContentSize: CGSize {
        var s = super.intrinsicContentSize
        s.width += 8 + 6 + 6 + _tokensWidth
        s.height = max(Self.height, s.height)
        return s
    }

    open override func layoutSubviews() {
        super.layoutSubviews()
        var x = (leftView.map { _ in leftViewRect(forBounds: bounds).maxX } ?? 0) + 6
        for view in _tokenViews {
            let s = view.intrinsicContentSize
            view.frame = CGRect(x: x, y: ((bounds.height - s.height) / 2).rounded(), width: s.width, height: s.height)
            x += s.width + 4
        }
    }

    open override func tintColorDidChange() {
        super.tintColorDidChange()
        if tokenBackgroundColor == nil { for view in _tokenViews { view.fillColor = tintColor } }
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
@MainActor open class UISearchToken: NSObject {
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

/// A token's chip: tinted rounded rect, white text, the icon before it.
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
    var fillColor: UIColor = .systemBlue { didSet { _update() } }
    var isTokenSelected = false { didSet { _update() } }

    override init(frame: CGRect) {
        super.init(frame: frame)
        layer.cornerRadius = 6
        _label.font = .systemFont(ofSize: 15)
        _label.isUserInteractionEnabled = false
        _icon.contentMode = .scaleAspectFit
        isUserInteractionEnabled = false
        addSubview(_icon)
        addSubview(_label)
        _update()
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    private func _update() {
        // A selected token (the next Delete removes it) is drawn solid; others are tinted lightly.
        backgroundColor = isTokenSelected ? fillColor : fillColor.withAlphaComponent(0.2)
        _label.textColor = isTokenSelected ? .white : .label
        _icon.tintColor = isTokenSelected ? .white : fillColor
    }

    override var intrinsicContentSize: CGSize {
        let s = _label.intrinsicContentSize
        let icon: CGFloat = _icon.isHidden ? 0 : 18
        return CGSize(width: ceil(s.width) + 12 + icon, height: 26)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        var x: CGFloat = 6
        if !_icon.isHidden {
            _icon.frame = CGRect(x: x, y: (bounds.height - 14) / 2, width: 14, height: 14)
            x += 18
        }
        let s = _label.intrinsicContentSize
        _label.frame = CGRect(x: x, y: (bounds.height - s.height) / 2, width: max(0, bounds.width - x - 6), height: s.height)
    }
}

/// The search bar's glyphs, drawn with strokes in the secondary label color (or the tint for a selected
/// results button), since SF Symbols aren't available.
final class _SearchGlyphView: UIView {
    enum Glyph { case magnifier, bookmark, resultsList }
    let glyph: Glyph
    var color: UIColor = .secondaryLabel { didSet { setNeedsDisplay() } }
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
            color = newValue ?? .secondaryLabel
        }
    }

    override var intrinsicContentSize: CGSize {
        if let image { return image.size }
        return glyph == .magnifier ? CGSize(width: 18, height: 18) : CGSize(width: 22, height: 22)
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

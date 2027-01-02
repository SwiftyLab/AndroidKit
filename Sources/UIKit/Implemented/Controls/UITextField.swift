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
import UIKitPlatform

/// A single line of editable text: the border, placeholder, clear button and side views are drawn and laid
/// out here; editing, the caret and selection come from `_TextEditor` (TextEditing.swift). Text longer than
/// the field scrolls sideways to keep the caret in view. `.roundedRect` fields have the theme's border, height and
/// padding (`UITheme.Controls.TextField`): iOS's are white with a hairline, Material's are its outlined text
/// field. The other border styles are the same in every theme.
@preconcurrency @MainActor open class UITextField: UIControl, UITextInput, UIKeyInput, UITextInputTraits, UIContentSizeCategoryAdjusting, UILetterformAwareAdjusting, UITextDraggable, UITextDroppable, UITextPasteConfigurationSupporting, _FormattableText, _TextKeyCommands, _ContentSizeCategoryAdjustingView {
    let _editor = _TextEditor()
    let _canvas = _TextCanvasView()
    private let _clearButton = _TextFieldClearButton()
    private var _style: UITheme.Controls.TextField { traitCollection.theme._control(\.textField) }
    private var _font: UIFont = .systemFont(ofSize: 17)
    private var _textColor: UIColor = .label
    private var _placeholder: NSAttributedString?
    private var _typingAttributes: [NSAttributedString.Key: Any]?
    private var _isEditing = false
    /// How far long text is scrolled left to keep the caret in view.
    private var _scrollX: CGFloat = 0
    /// The font size `adjustsFontSizeToFitWidth` shrank the text to, as a fraction.
    private var _fontScale: CGFloat = 1
    /// Touch tracking: where the touch went down in the text, and whether it moved enough to select.
    private var _touchAnchor: Int?
    private var _touchStart = CGPoint.zero
    private var _touchSelecting = false
    /// The selection before a drag started selecting, put back when a scroll view takes the touch over.
    private var _selectionBeforeDrag: (range: NSRange, anchor: Int?)?

    public override init(frame: CGRect) {
        super.init(frame: frame)
        _commonInit()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        _commonInit()
    }

    private func _commonInit() {
        isOpaque = false
        contentMode = .redraw
        contentVerticalAlignment = .center
        _editor.host = self
        _canvas.clipsToBounds = true
        _canvas.drawHandler = { [unowned self] _ in
            if self._editor.length == 0 {
                if self._placeholder != nil { self.drawPlaceholder(in: self._canvas.bounds) }
            } else {
                self.drawText(in: self._canvas.bounds)
            }
        }
        addSubview(_canvas)
        _canvas.addSubview(_editor.caretView)
        addGestureRecognizer(_TextSelectionUI.longPress(for: self))
        _clearButton.isHidden = true
        _clearButton.addAction(UIAction { [unowned self] _ in self._clearTapped() }, for: .touchUpInside)
        addSubview(_clearButton)
        _editor.caretView.backgroundColor = tintColor
        _installTextDragAndDrop()
    }

    // MARK: Text

    open var text: String? {
        get { _editor.string }
        set {
            _editor.setText(NSAttributedString(string: Self._singleLine(newValue ?? ""), attributes: defaultTextAttributes))
            _textDidChangeProgrammatically()
        }
    }

    open var attributedText: NSAttributedString? {
        get { NSAttributedString(attributedString: _editor.storage) }
        set {
            _editor.setText(newValue ?? NSAttributedString(string: ""))
            _textDidChangeProgrammatically()
        }
    }

    open var placeholder: String? {
        get { _placeholder?.string }
        set {
            _placeholder = newValue.map { NSAttributedString(string: $0) }
            _canvas.setNeedsDisplay()
            invalidateIntrinsicContentSize()
        }
    }

    open var attributedPlaceholder: NSAttributedString? {
        get { _placeholder }
        set {
            _placeholder = newValue
            _canvas.setNeedsDisplay()
            invalidateIntrinsicContentSize()
        }
    }

    open var font: UIFont? {
        get { _font }
        set {
            _font = newValue ?? .systemFont(ofSize: 17)
            _applyToAllText(.font, _font)
            _appearanceDidSet(.textFont, \UITextField.font)
        }
    }

    open var textColor: UIColor? {
        get { _textColor }
        set {
            _textColor = newValue ?? .label
            _applyToAllText(.foregroundColor, _textColor)
            _appearanceDidSet(.textColor, \UITextField.textColor)
        }
    }

    open var textAlignment: NSTextAlignment = .natural { didSet { _textLayoutChanged() } }

    open var defaultTextAttributes: [NSAttributedString.Key: Any] {
        get {
            let style = NSMutableParagraphStyle()
            style.alignment = textAlignment
            return [.font: _font, .foregroundColor: _textColor, .paragraphStyle: style]
        }
        set {
            if let font = newValue[.font] as? UIFont { _font = font }
            if let color = newValue[.foregroundColor] as? UIColor { _textColor = color }
            if let style = newValue[.paragraphStyle] as? NSParagraphStyle { textAlignment = style.alignment }
            let full = NSRange(location: 0, length: _editor.length)
            _editor.storage.addAttributes(newValue, range: full)
            _textLayoutChanged()
        }
    }

    /// The attributes typed text gets: set ones, else those of the text before the caret, else the defaults.
    open var typingAttributes: [NSAttributedString.Key: Any]? {
        get { _isEditing ? _editorTypingAttributes : nil }
        set { _typingAttributes = newValue }
    }

    open var allowsEditingTextAttributes = false
    open var clearsOnBeginEditing = false
    open var clearsOnInsertion = false
    open var adjustsFontSizeToFitWidth = false { didSet { _textLayoutChanged() } }
    open var minimumFontSize: CGFloat = 0 { didSet { _textLayoutChanged() } }
    /// With this on, fonts from `preferredFont(forTextStyle:)` or `UIFontMetrics` (the field's, its text's,
    /// its placeholder's and the typing attributes') follow the content size category, as a label's do.
    open var adjustsFontForContentSizeCategory = false {
        didSet {
            guard adjustsFontForContentSizeCategory != oldValue else { return }
            if adjustsFontForContentSizeCategory {
                _ContentSizeCategoryAdjusters.add(self)
                _adjustFontForContentSizeCategory()
            } else {
                _ContentSizeCategoryAdjusters.remove(self)
            }
        }
    }

    func _adjustFontForContentSizeCategory() {
        guard adjustsFontForContentSizeCategory else { return }
        let traits = traitCollection
        var changed = false
        if let adjusted = _font._adjusted(compatibleWith: traits), adjusted != _font {
            _font = adjusted
            changed = true
        }
        if _editor.storage._adjustFontsForContentSizeCategory(compatibleWith: traits) { changed = true }
        if let placeholder = _placeholder {
            let text = placeholder._ownCopy()
            if text._adjustFontsForContentSizeCategory(compatibleWith: traits) {
                _placeholder = text
                changed = true
            }
        }
        if let adjusted = _typingAttributes?._adjustingFont(compatibleWith: traits) { _typingAttributes = adjusted }
        guard changed else { return }
        _canvas.setNeedsDisplay()
        _textLayoutChanged()
    }

    open var sizingRule: UILetterformAwareSizingRule = .typographic
    open weak var delegate: (any UITextFieldDelegate)?
    open var isEditing: Bool { _isEditing }

    private func _applyToAllText(_ key: NSAttributedString.Key, _ value: Any) {
        if !allowsEditingTextAttributes || _editor.length == 0 {
            _editor.storage.addAttribute(key, value: value, range: NSRange(location: 0, length: _editor.length))
        }
        _textLayoutChanged()
    }

    static func _singleLine(_ text: String) -> String {
        guard text.contains(where: \.isNewline) else { return text }
        return String(text.map { $0.isNewline ? " " : $0 })
    }

    // MARK: Appearance

    open var borderStyle: UITextField.BorderStyle = .none {
        didSet {
            setNeedsDisplay()
            setNeedsLayout()
            invalidateIntrinsicContentSize()
        }
    }

    open var background: UIImage? { didSet { setNeedsDisplay() } }
    open var disabledBackground: UIImage? { didSet { setNeedsDisplay() } }

    open var clearButtonMode: UITextField.ViewMode = .never { didSet { setNeedsLayout() } }
    open var leftView: UIView? {
        didSet {
            if oldValue !== leftView { oldValue?.removeFromSuperview() }
            if let leftView { addSubview(leftView) }
            setNeedsLayout()
            invalidateIntrinsicContentSize()
        }
    }
    open var leftViewMode: UITextField.ViewMode = .never { didSet { setNeedsLayout() } }
    open var rightView: UIView? {
        didSet {
            if oldValue !== rightView { oldValue?.removeFromSuperview() }
            if let rightView { addSubview(rightView) }
            setNeedsLayout()
            invalidateIntrinsicContentSize()
        }
    }
    open var rightViewMode: UITextField.ViewMode = .never { didSet { setNeedsLayout() } }

    open override var inputView: UIView? { get { _inputView } set { _inputView = newValue } }
    open override var inputAccessoryView: UIView? { get { _inputAccessoryView } set { _inputAccessoryView = newValue } }
    private var _inputView: UIView?
    private var _inputAccessoryView: UIView?

    open override func tintColorDidChange() {
        super.tintColorDidChange()
        _editor.caretView.backgroundColor = tintColor
        _canvas.setNeedsDisplay()
    }

    open override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        _themeDidChange()
    }

    open override func didMoveToWindow() {
        super.didMoveToWindow()
        _themeDidChange()
    }

    private func _themeDidChange() {
        invalidateIntrinsicContentSize()
        setNeedsLayout()
        setNeedsDisplay()
        _canvas.setNeedsDisplay()
        _clearButton.setNeedsDisplay()
    }

    /// The state the border shows: `focused` while editing.
    private var _borderState: UITheme._InteractionState {
        !isEnabled ? .disabled : _isEditing ? .focused : _isHovered ? .hovered : .normal
    }

    override func _controlStateDidChange() {
        super._controlStateDidChange()
        if borderStyle == .roundedRect { setNeedsDisplay() }
    }

    open override var isEnabled: Bool {
        didSet {
            setNeedsDisplay()
            if !isEnabled, isFirstResponder { resignFirstResponder() }
        }
    }

    // MARK: Text input traits

    open var autocapitalizationType: UITextAutocapitalizationType = .sentences
    open var autocorrectionType: UITextAutocorrectionType = .default
    open var spellCheckingType: UITextSpellCheckingType = .default
    open var smartQuotesType: UITextSmartQuotesType = .default
    open var smartDashesType: UITextSmartDashesType = .default
    open var smartInsertDeleteType: UITextSmartInsertDeleteType = .default
    open var inlinePredictionType: UITextInlinePredictionType = .default
    open var mathExpressionCompletionType: UITextMathExpressionCompletionType = .default
    open var grammarCheckingType: UITextGrammarCheckingType = .default
    open var keyboardType: UIKeyboardType = .default
    open var keyboardAppearance: UIKeyboardAppearance = .default {
        didSet {
            _appearanceDidSet(.textKeyboardAppearance, \UITextField.keyboardAppearance)
        }
    }
    open var returnKeyType: UIReturnKeyType = .default
    open var enablesReturnKeyAutomatically = false
    open var allowsNumberPadPopover = false
    open var isSecureTextEntry = false { didSet { _textLayoutChanged() } }
    open var textContentType: UITextContentType! = nil
    open var passwordRules: UITextInputPasswordRules? = nil
    open var conversationContext: UIConversationContext? = nil
    open var writingToolsBehavior: UIWritingToolsBehavior = .default
    open var allowedWritingToolsResultOptions: UIWritingToolsResultOptions = []

    // MARK: Rects

    /// The space between the border and the text.
    private var _padding: CGFloat {
        switch borderStyle {
        case .none: return 0
        case .line, .bezel: return 3
        case .roundedRect: return _style.padding
        }
    }

    private func _shows(_ mode: UITextField.ViewMode) -> Bool {
        switch mode {
        case .never: return false
        case .always: return true
        case .whileEditing: return _isEditing
        case .unlessEditing: return !_isEditing
        }
    }

    private static func _size(of view: UIView) -> CGSize {
        if view.frame.size != .zero { return view.frame.size }
        let s = view.intrinsicContentSize
        return CGSize(width: max(0, s.width), height: max(0, s.height))
    }

    /// The clear button and side views, which a screen reader visits after the field.
    var _axControls: [UIView] { [leftView, rightView, _clearButton].compactMap { $0 }.filter { $0.superview === self } }

    private var _showsClearButton: Bool { _shows(clearButtonMode) && _editor.length > 0 }

    open func borderRect(forBounds bounds: CGRect) -> CGRect { bounds }

    open func leftViewRect(forBounds bounds: CGRect) -> CGRect {
        guard let leftView else { return .zero }
        let s = Self._size(of: leftView)
        return CGRect(x: bounds.minX, y: bounds.midY - s.height / 2, width: s.width, height: s.height)
    }

    open func rightViewRect(forBounds bounds: CGRect) -> CGRect {
        guard let rightView else { return .zero }
        let s = Self._size(of: rightView)
        return CGRect(x: bounds.maxX - s.width, y: bounds.midY - s.height / 2, width: s.width, height: s.height)
    }

    open func clearButtonRect(forBounds bounds: CGRect) -> CGRect {
        let size = _style.clearButtonSize
        var maxX = bounds.maxX - (borderStyle == .roundedRect ? _style.clearButtonPadding : 4)
        if rightView != nil, _shows(rightViewMode) { maxX = min(maxX, rightViewRect(forBounds: bounds).minX - 4) }
        return CGRect(x: maxX - size, y: (bounds.midY - size / 2).rounded(), width: size, height: size)
    }

    open func textRect(forBounds bounds: CGRect) -> CGRect {
        var minX = bounds.minX + _padding, maxX = bounds.maxX - _padding
        if leftView != nil, _shows(leftViewMode) { minX = max(minX, leftViewRect(forBounds: bounds).maxX) }
        if rightView != nil, _shows(rightViewMode) { maxX = min(maxX, rightViewRect(forBounds: bounds).minX) }
        if _showsClearButton { maxX = min(maxX, clearButtonRect(forBounds: bounds).minX - 4) }
        let inset: CGFloat = borderStyle == .none ? 0 : 2
        return CGRect(x: minX, y: bounds.minY + inset, width: max(0, maxX - minX), height: max(0, bounds.height - inset * 2))
    }

    open func editingRect(forBounds bounds: CGRect) -> CGRect { textRect(forBounds: bounds) }
    open func placeholderRect(forBounds bounds: CGRect) -> CGRect { textRect(forBounds: bounds) }

    // MARK: Layout

    open override func layoutSubviews() {
        super.layoutSubviews()
        let b = bounds
        _editor.caretView.backgroundColor = tintColor
        if let leftView {
            leftView.isHidden = !_shows(leftViewMode)
            leftView.frame = leftViewRect(forBounds: b)
        }
        if let rightView {
            rightView.isHidden = !_shows(rightViewMode)
            rightView.frame = rightViewRect(forBounds: b)
        }
        _clearButton.isHidden = !_showsClearButton
        _clearButton.frame = clearButtonRect(forBounds: b)
        let frame = _isEditing ? editingRect(forBounds: b) : textRect(forBounds: b)
        if _canvas.frame != frame { _canvas.frame = frame }
        _canvas.alpha = isEnabled || borderStyle != .roundedRect ? 1 : _style.disabledContentOpacity
        _updateTextLayout()
    }

    open override var intrinsicContentSize: CGSize {
        let pad = _padding
        var height = _font.lineHeight + (borderStyle == .roundedRect ? 13.5 : borderStyle == .none ? 0 : 6)
        var width = pad * 2
        let content = _editor.length > 0 ? _displayText() : _placeholderText()
        if let content { width += _Text.layout(content, width: .infinity, maximumLines: 1, defaultFont: _font).size.width }
        if let leftView, _shows(leftViewMode) {
            let s = Self._size(of: leftView)
            width += s.width
            height = max(height, s.height)
        }
        if let rightView, _shows(rightViewMode) {
            let s = Self._size(of: rightView)
            width += s.width
            height = max(height, s.height)
        }
        if _showsClearButton { width += _style.clearButtonSize + 4 }
        if borderStyle == .roundedRect { height = max(height, _style.height) }
        return CGSize(width: ceil(width), height: ceil(height))
    }

    open override func sizeThatFits(_ size: CGSize) -> CGSize { intrinsicContentSize }

    /// The text as it's drawn: bullets for secure entry, with the fitted font size.
    private func _displayText() -> NSAttributedString? {
        guard _editor.length > 0 else {
            _editor.secureBoundaries = nil
            return nil
        }
        var text: NSAttributedString = _editor.storage
        if isSecureTextEntry {
            let (bullets, boundaries) = _TextEditor.secureDisplay(of: _editor.string)
            _editor.secureBoundaries = boundaries
            text = NSAttributedString(string: bullets, attributes: [.font: _font, .foregroundColor: _textColor])
        } else {
            _editor.secureBoundaries = nil
        }
        guard _fontScale < 1 else { return text }
        let scaled = NSMutableAttributedString(attributedString: text)
        let full = NSRange(location: 0, length: scaled.length)
        scaled.enumerateAttribute(.font, in: full, options: []) { value, range, _ in
            let font = (value as? UIFont) ?? _font
            scaled.addAttribute(.font, value: font.withSize(font.pointSize * _fontScale), range: range)
        }
        return scaled
    }

    private func _placeholderText() -> NSAttributedString? {
        guard let _placeholder, _placeholder.length > 0 else { return nil }
        let text = _placeholder._ownCopy()
        let full = NSRange(location: 0, length: text.length)
        text.enumerateAttributes(in: full, options: []) { attrs, range, _ in
            if attrs[.font] == nil { text.addAttribute(.font, value: _font, range: range) }
            if attrs[.foregroundColor] == nil { text.addAttribute(.foregroundColor, value: UIColor.placeholderText, range: range) }
        }
        return text
    }

    private func _alignmentFraction() -> CGFloat {
        switch textAlignment {
        case .center: return 0.5
        case .right: return 1
        default: return traitCollection.layoutDirection == .rightToLeft && textAlignment == .natural ? 1 : 0
        }
    }

    private func _textLayoutChanged() {
        invalidateIntrinsicContentSize()
        setNeedsLayout()
        _updateTextLayout()
    }

    /// Lays the text out on one line, scrolls it to keep the caret in view, and places the caret.
    func _updateTextLayout() {
        let size = _canvas.bounds.size
        _fontScale = 1
        var block = _displayText().map { _Text.layout($0, width: .infinity, defaultFont: _font, defaultColor: _textColor) } ?? .empty
        if adjustsFontSizeToFitWidth, !_isEditing, block.size.width > size.width, size.width > 0 {
            let minimum = minimumFontSize > 0 ? min(1, minimumFontSize / max(_font.pointSize, 1)) : 0.5
            _fontScale = max(minimum, size.width / block.size.width)
            block = _displayText().map { _Text.layout($0, width: .infinity, defaultFont: _font, defaultColor: _textColor) } ?? .empty
        }
        _editor.block = block
        let lineHeight = block.layout.lines.first.map { CGFloat($0.height) } ?? _font.lineHeight
        _editor.lineHeight = _font.lineHeight
        let y = ((size.height - lineHeight) / 2).rounded()
        let width = block.size.width
        // The layout's width leaves out trailing spaces, but the caret goes past them, so while
        // editing the text runs to wherever the caret at the end would sit.
        var endX = width
        if _isEditing, _editor.length > 0 {
            _editor.origin = CGPoint(x: 0, y: y)
            endX = max(width, _editor.caretRect(at: _editor.length).midX)
        }
        var x: CGFloat
        if endX <= size.width - 2 {
            _scrollX = 0
            x = ((size.width - width) * _alignmentFraction()).rounded()
            if _alignmentFraction() == 1 { x -= 1 }
        } else if _isEditing {
            // The caret's x in the text, then scroll just enough to show it.
            let caretX = _editor.caretRect(at: _editor.selection.location + _editor.selection.length).midX
            if caretX - _scrollX > size.width - 2 { _scrollX = caretX - size.width + 2 }
            if caretX - _scrollX < 0 { _scrollX = caretX }
            // Never scroll past the end of the text (trailing spaces included).
            _scrollX = max(0, min(_scrollX, endX - size.width + 2))
            x = -_scrollX
        } else {
            _scrollX = 0
            x = 0
        }
        _editor.origin = CGPoint(x: x, y: y)
        let fraction = _alignmentFraction()
        _editor.emptyCaretX = fraction == 0 ? 1 : fraction == 1 ? size.width - 1 : (size.width / 2).rounded()
        if _editor.length == 0 { _editor.origin = CGPoint(x: 0, y: ((size.height - _font.lineHeight) / 2).rounded()) }
        _editor.updateCaret()
        _canvas.setNeedsDisplay()
    }

    // MARK: Drawing

    open override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let b = borderRect(forBounds: bounds)
        if let image = isEnabled ? background : (disabledBackground ?? background) {
            image.draw(in: b)
            return
        }
        let scale = max(contentScaleFactor, 1)
        let hairline = 1 / scale
        switch borderStyle {
        case .none:
            break
        case .line:
            ctx.setStrokeColor(UIColor.label.cgColor)
            ctx.stroke(b.insetBy(dx: 0.5, dy: 0.5), width: 1)
        case .bezel:
            ctx.setStrokeColor(UIColor.systemGray.cgColor)
            ctx.stroke(b.insetBy(dx: 0.5, dy: 0.5), width: 1)
            ctx.setFillColor(UIColor.systemGray2.cgColor)
            ctx.fill(CGRect(x: b.minX, y: b.minY, width: b.width, height: 1.5))
        case .roundedRect:
            let style = _style, state = _borderState, traits = traitCollection
            let width = state == .focused ? style.focusedOutlineWidth : style.outlineWidth
            let inset = max(width, hairline) / 2
            let inner = b.insetBy(dx: inset, dy: inset)
            guard inner.width > 0, inner.height > 0 else { return }
            let radius = min(traits.theme.shapes.radius(style.corner, for: b.size), inner.width / 2, inner.height / 2)
            let path = CGPath(roundedRect: inner, cornerWidth: radius, cornerHeight: radius, transform: nil)
            ctx.setFillColor(style.background.resolved(state, tint: tintColor, with: traits).cgColor)
            ctx.addPath(path)
            ctx.fillPath()
            ctx.setStrokeColor(style.outline.resolved(state, tint: tintColor, with: traits).cgColor)
            ctx.setLineWidth(width > 0 ? width : max(hairline, 0.5))
            ctx.addPath(path)
            ctx.strokePath()
        }
    }

    /// Draws the text and, while editing, the selection behind it, in the text's area.
    open func drawText(in rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        if _isEditing, _editor.selection.length > 0 {
            ctx.setFillColor(_TextEditing.selectionColor(tintColor, traits: traitCollection).cgColor)
            for r in _editor.selectionRects(for: _editor.selection) { ctx.fill(r) }
        }
        _Text.draw(_editor.block, at: _editor.origin, in: ctx)
        if let marked = _editor.markedRange {
            ctx.setFillColor(_textColor.withAlphaComponent(0.6).cgColor)
            for r in _editor.selectionRects(for: marked) { ctx.fill(CGRect(x: r.minX, y: r.maxY - 1.5, width: r.width, height: 1)) }
        }
    }

    open func drawPlaceholder(in rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext(), let text = _placeholderText() else { return }
        let block = _Text.layout(text, width: rect.width, maximumLines: 1, defaultFont: _font, defaultColor: .placeholderText,
                                 lineBreakMode: .byTruncatingTail)
        let x = rect.minX + max(0, (rect.width - block.size.width) * _alignmentFraction())
        let y = rect.minY + ((rect.height - block.size.height) / 2).rounded()
        _Text.draw(block, at: CGPoint(x: x, y: y), in: ctx)
    }

    // MARK: Editing

    open override var canBecomeFirstResponder: Bool { isEnabled }

    @discardableResult
    open override func becomeFirstResponder() -> Bool {
        if isFirstResponder { return super.becomeFirstResponder() }
        guard canBecomeFirstResponder else { return false }
        if let delegate, _OptionalRequirement.probe({ delegate.textFieldShouldBeginEditing(self) }) == false { return false }
        guard super.becomeFirstResponder() else { return false }
        _isEditing = true
        setNeedsDisplay()
        if clearsOnBeginEditing, _editor.length > 0 {
            _editor.setText(NSAttributedString(string: ""))
            _sendEditingChanged()
        }
        _editor.setSelection(NSRange(location: _editor.length, length: 0), notify: false)
        _editor.showsCaret = true
        sendActions(for: .editingDidBegin)
        delegate?.textFieldDidBeginEditing(self)
        NotificationCenter.default.post(name: UITextField.textDidBeginEditingNotification, object: self)
        setNeedsLayout()
        layoutIfNeeded()
        _scrollIntoView(animated: true)
        return true
    }

    @discardableResult
    open override func resignFirstResponder() -> Bool {
        guard isFirstResponder else { return super.resignFirstResponder() }
        if !_TextEditing.forcingEnd, let delegate,
           _OptionalRequirement.probe({ delegate.textFieldShouldEndEditing(self) }) == false { return false }
        guard super.resignFirstResponder() else { return false }
        _endEditing()
        return true
    }

    private func _endEditing() {
        guard _isEditing else { return }
        _isEditing = false
        setNeedsDisplay()
        _editor.unmarkText()
        _editor.showsCaret = false
        _editor.setSelection(NSRange(location: _editor.length, length: 0), notify: false)
        sendActions(for: .editingDidEnd)
        delegate?.textFieldDidEndEditing(self, reason: .committed)
        delegate?.textFieldDidEndEditing(self)
        NotificationCenter.default.post(name: UITextField.textDidEndEditingNotification, object: self,
                                        userInfo: [UITextField.didEndEditingReasonUserInfoKey: UITextField.DidEndEditingReason.committed.rawValue])
        setNeedsLayout()
        _canvas.setNeedsDisplay()
    }

    /// Return: asks the delegate, then sends `.editingDidEndOnExit` (which ends editing when someone listens
    /// for it, as on iOS) and `.primaryActionTriggered`.
    private func _returnPressed() {
        let shouldReturn = delegate.flatMap { d in _OptionalRequirement.probe { d.textFieldShouldReturn(self) } } ?? true
        guard shouldReturn else { return }
        let endsEditing = allControlEvents.contains(.editingDidEndOnExit)
        sendActions(for: .editingDidEndOnExit)
        sendActions(for: .primaryActionTriggered)
        if endsEditing, isFirstResponder { resignFirstResponder() }
    }

    private func _clearTapped() {
        if let delegate, _OptionalRequirement.probe({ delegate.textFieldShouldClear(self) }) == false { return }
        if !isFirstResponder { becomeFirstResponder() }
        guard _editor.length > 0 else { return }
        _editor.replace(NSRange(location: 0, length: _editor.length), with: "", askingHost: false)
    }

    private func _textDidChangeProgrammatically() {
        _textLayoutChanged()
    }

    private func _sendEditingChanged() {
        sendActions(for: .editingChanged)
        NotificationCenter.default.post(name: UITextField.textDidChangeNotification, object: self)
    }

    /// Shows the field in the scroll views around it (a table's, say).
    func _scrollIntoView(animated: Bool) {
        _scrollRectToVisibleInEnclosingScrollViews(bounds, animated: animated)
    }

    // MARK: _TextEditorHost

    func _editorShouldChange(_ range: NSRange, replacement: String) -> Bool {
        guard let delegate else { return true }
        return _OptionalRequirement.probe {
            delegate.textField(self, shouldChangeCharactersIn: range, replacementString: replacement)
        } ?? _OptionalRequirement.probe {
            delegate.textField(self, shouldChangeCharactersInRanges: [NSValue(range: range)], replacementString: replacement)
        } ?? true
    }

    func _editorTextDidChange() {
        _textLayoutChanged()
        setNeedsLayout()
        layoutIfNeeded()
        _sendEditingChanged()
    }

    func _editorSelectionDidChange() {
        // As on iOS, the typing attributes are the text's at the caret again. (Empty text keeps them.)
        if _editor.length > 0 { _typingAttributes = nil }
        _updateTextLayout()
        if _isEditing { delegate?.textFieldDidChangeSelection(self) }
    }

    var _editorTypingAttributes: [NSAttributedString.Key: Any] {
        if let _typingAttributes { return _typingAttributes }
        let location = _editor.selection.location
        if location > 0, location <= _editor.length { return _editor.typingAttributes(at: location - 1) }
        if _editor.length > 0 { return _editor.typingAttributes(at: 0) }
        return defaultTextAttributes
    }

    var _editorIsMultiline: Bool { false }

    var _typingOverride: [NSAttributedString.Key: Any]? {
        get { _typingAttributes }
        set { _typingAttributes = newValue }
    }
    var _formattingFont: UIFont { font ?? .systemFont(ofSize: UIFont.systemFontSize) }
    var _canFormatText: Bool { isEnabled && allowsEditingTextAttributes && !isSecureTextEntry }

    func _typingAttributesDidChange() { _textLayoutChanged() }

    func _handleEditingKey(code: Int32, modifiers: UInt32) -> Bool {
        // No copying a password.
        if isSecureTextEntry, modifiers & (KeyCodes.ctrlOn | KeyCodes.metaOn) != 0, code == 31 || code == 52 { return true }
        return _TextFormatting.handleKey(code: code, modifiers: modifiers, on: self) || _editor.handleKey(code: code, modifiers: modifiers)
    }

    // MARK: UIKeyInput

    open var hasText: Bool { _editor.length > 0 }

    open func insertText(_ text: String) {
        if text == "\n" || text == "\r" {
            _returnPressed()
            return
        }
        guard isEnabled else { return }
        let line = Self._singleLine(text.replacingOccurrences(of: "\t", with: ""))
        guard !line.isEmpty else { return }
        _editor.insert(line)
    }

    open func deleteBackward() {
        _editor.deleteBackward()
    }

    // MARK: Formatting actions (Text/TextFormattingUndo.swift)

    open override func toggleBoldface(_ sender: Any?) { _TextFormatting.toggleTrait(.traitBold, of: self) }
    open override func toggleItalics(_ sender: Any?) { _TextFormatting.toggleTrait(.traitItalic, of: self) }
    open override func toggleUnderline(_ sender: Any?) { _TextFormatting.toggleUnderline(of: self) }
    open override func increaseSize(_ sender: Any?) { _TextFormatting.applyIfAllowed(.increaseFontSize, to: self) }
    open override func decreaseSize(_ sender: Any?) { _TextFormatting.applyIfAllowed(.decreaseFontSize, to: self) }
    open override func updateTextAttributes(conversionHandler: ([NSAttributedString.Key: Any]) -> [NSAttributedString.Key: Any]) {
        _TextFormatting.updateAttributes(of: self, conversionHandler)
    }

    // MARK: Edit actions

    open override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        if isFirstResponder, let can = _StandardEditAction.textCanPerform(action, editor: _editor, isSecure: isSecureTextEntry) { return can }
        if isFirstResponder, let can = _TextFormatting.canPerform(action, on: self) { return can }
        return super.canPerformAction(action, withSender: sender)
    }

    open override func selectAll(_ sender: Any?) {
        if !isFirstResponder { becomeFirstResponder() }
        _editor.selectAll()
        if sender is UICommand { _showEditMenu() }
    }

    open override func copy(_ sender: Any?) { if !isSecureTextEntry { _editor.copy() } }
    open override func cut(_ sender: Any?) { if !isSecureTextEntry { _editor.cut() } }
    open override func paste(_ sender: Any?) { _editor.paste() }
    open override func delete(_ sender: Any?) {
        if _editor.selection.length > 0 { _editor.replace(_editor.selection, with: "") }
    }

    open override func select(_ sender: Any?) {
        _editor.setSelection(_editor.wordRange(at: _editor.selection.location))
        if sender is UICommand { _showEditMenu() }
    }

    // MARK: Touches: tap to place the caret, drag to select, double tap a word, triple tap everything

    /// The caret's text offset under a point in the field.
    private func _offset(at point: CGPoint) -> Int {
        _editor.closestOffset(to: convert(point, to: _canvas))
    }

    open override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        isHighlighted = true
        sendActions(for: touch.tapCount > 1 ? .touchDownRepeat : .touchDown)
        _touchStart = touch.location(in: self)
        _touchAnchor = _isEditing ? _offset(at: _touchStart) : nil
        _touchSelecting = false
        _selectionBeforeDrag = nil
    }

    open override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first, let anchor = _touchAnchor else { return }
        let point = touch.location(in: self)
        if !_touchSelecting, hypot(point.x - _touchStart.x, point.y - _touchStart.y) < 8 { return }
        if !_touchSelecting { _selectionBeforeDrag = (_editor.selection, _editor.anchor) }
        _touchSelecting = true
        let head = _offset(at: point)
        _editor.setSelection(NSRange(location: min(anchor, head), length: abs(head - anchor)))
        _editor.anchor = anchor
    }

    open override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        isHighlighted = false
        defer { _touchAnchor = nil }
        let point = touch.location(in: self)
        guard bounds.insetBy(dx: -20, dy: -20).contains(point) else {
            sendActions(for: .touchUpOutside)
            return
        }
        sendActions(for: .touchUpInside)
        if _touchSelecting {
            if _editor.selection.length > 0 { _showEditMenu() }
            return
        }
        let wasEditing = isFirstResponder, caretBefore = _editor.selection
        if !isFirstResponder {
            guard becomeFirstResponder() else { return }
        } else {
            // Asking again shows the keyboard if the user hid it.
            becomeFirstResponder()
        }
        var offset = _offset(at: point)
        if touch.tapCount == 1, !isSecureTextEntry { offset = _editor.tapOffset(near: offset, caret: wasEditing ? caretBefore : nil) }
        switch touch.tapCount {
        case 2:
            _editor.setSelection(_editor.wordRange(at: offset))
            _showEditMenu()
        case 3...:
            _editor.selectAll()
            _showEditMenu()
        default:
            _editor.anchor = nil
            _editor.setSelection(NSRange(location: offset, length: 0))
            // A tap on the caret shows or hides the edit menu (Interaction/TextSelectionUI.swift).
            if wasEditing, caretBefore == NSRange(location: offset, length: 0) {
                _TextSelectionUI.active?.toggleMenu(menuWasJustClosed: _EditMenuHost.lastTouchClosedMenu)
            }
        }
    }

    open override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        isHighlighted = false
        _touchAnchor = nil
        // A scroll view's pan took the drag over: it scrolls, and the selection it began is undone, as a
        // drag that scrolls on iOS doesn't select.
        if _touchSelecting, let before = _selectionBeforeDrag {
            _editor.setSelection(before.range)
            _editor.anchor = before.anchor
        }
        _touchSelecting = false
        _selectionBeforeDrag = nil
        sendActions(for: .touchCancel)
    }

    // MARK: UITextInput

    open var selectedTextRange: UITextRange? {
        get { _TextRange(_editor.selection) }
        set {
            guard let newValue else { return }
            _editor.anchor = nil
            _editor.setSelection(newValue._nsRange)
        }
    }

    open var markedTextRange: UITextRange? { _editor.markedRange.map { _TextRange($0) } }
    open var markedTextStyle: [NSAttributedString.Key: Any]? {
        get { _editor.markedTextStyle }
        set { _editor.markedTextStyle = newValue }
    }
    open func setMarkedText(_ markedText: String?, selectedRange: NSRange) { _editor.setMarkedText(markedText, selectedRange: selectedRange) }
    open func unmarkText() { _editor.unmarkText() }

    open var beginningOfDocument: UITextPosition { _TextPosition(0) }
    open var endOfDocument: UITextPosition { _TextPosition(_editor.length) }

    open func text(in range: UITextRange) -> String? {
        let r = range._nsRange
        guard r.location >= 0, r.location + r.length <= _editor.length else { return nil }
        return (_editor.string as NSString).substring(with: r)
    }

    open func replace(_ range: UITextRange, withText text: String) {
        _editor.replace(range._nsRange, with: Self._singleLine(text))
    }

    open func textRange(from fromPosition: UITextPosition, to toPosition: UITextPosition) -> UITextRange? {
        _TextRange(from: fromPosition._offset, to: toPosition._offset)
    }

    open func position(from position: UITextPosition, offset: Int) -> UITextPosition? {
        let target = position._offset + offset
        guard target >= 0, target <= _editor.length else { return nil }
        return _TextPosition(target)
    }

    open func position(from position: UITextPosition, in direction: UITextLayoutDirection, offset: Int) -> UITextPosition? {
        switch direction {
        case .right: return self.position(from: position, offset: offset)
        case .left: return self.position(from: position, offset: -offset)
        case .up: return _TextPosition(0)
        case .down: return _TextPosition(_editor.length)
        }
    }

    open func compare(_ position: UITextPosition, to other: UITextPosition) -> ComparisonResult {
        position._offset < other._offset ? .orderedAscending : position._offset > other._offset ? .orderedDescending : .orderedSame
    }

    open func offset(from: UITextPosition, to toPosition: UITextPosition) -> Int { toPosition._offset - from._offset }

    open func position(within range: UITextRange, farthestIn direction: UITextLayoutDirection) -> UITextPosition? {
        direction == .left || direction == .up ? range.start : range.end
    }

    open func characterRange(byExtending position: UITextPosition, in direction: UITextLayoutDirection) -> UITextRange? {
        direction == .left || direction == .up ? _TextRange(from: 0, to: position._offset) : _TextRange(from: position._offset, to: _editor.length)
    }

    open func baseWritingDirection(for position: UITextPosition, in direction: UITextStorageDirection) -> NSWritingDirection { .leftToRight }
    open func setBaseWritingDirection(_ writingDirection: NSWritingDirection, for range: UITextRange) {}

    open func firstRect(for range: UITextRange) -> CGRect {
        let rects = _editor.selectionRects(for: range._nsRange)
        return _canvas.convert(rects.first ?? _editor.caretRect(at: range.start._offset), to: self)
    }

    open func caretRect(for position: UITextPosition) -> CGRect {
        _canvas.convert(_editor.caretRect(at: position._offset), to: self)
    }

    open func selectionRects(for range: UITextRange) -> [UITextSelectionRect] {
        let rects = _editor.selectionRects(for: range._nsRange)
        return rects.enumerated().map { i, r in
            _TextSelectionRect(rect: _canvas.convert(r, to: self), containsStart: i == 0, containsEnd: i == rects.count - 1)
        }
    }

    open func closestPosition(to point: CGPoint) -> UITextPosition? { _TextPosition(_offset(at: point)) }

    open func closestPosition(to point: CGPoint, within range: UITextRange) -> UITextPosition? {
        let r = range._nsRange
        return _TextPosition(max(r.location, min(_offset(at: point), r.location + r.length)))
    }

    open func characterRange(at point: CGPoint) -> UITextRange? {
        let offset = _offset(at: point)
        let end = _editor.nextCharacter(after: offset)
        return _TextRange(from: offset, to: end)
    }

    open var inputDelegate: (any UITextInputDelegate)? {
        get { _editor.inputDelegate }
        set { _editor.inputDelegate = newValue }
    }

    open var tokenizer: any UITextInputTokenizer { _editor.tokenizer }
    open var textInputView: UIView { self }
    open var isEditable: Bool { isEnabled }

    // MARK: Interaction state, paste, drag and drop (DragDrop/TextDragDrop.swift)

    private struct _InteractionState { var selection: NSRange }

    /// The field's selection, to restore later by setting it back.
    open var interactionState: Any {
        get { _InteractionState(selection: _editor.selection) }
        set {
            guard let state = newValue as? _InteractionState else { return }
            let length = _editor.length
            let start = min(state.selection.location, length)
            _editor.anchor = nil
            _editor.setSelection(NSRange(location: start, length: min(state.selection.length, length - start)))
        }
    }

    open weak var pasteDelegate: (any UITextPasteDelegate)?
    open var textDragInteraction: UIDragInteraction? { _textDragSource?.interaction }
    open var isTextDragActive: Bool { _textDragSource?.isActive ?? false }
    open var textDragDelegate: (any UITextDragDelegate)? {
        get { _textDragSource?.delegate }
        set { _textDragSource?.delegate = newValue }
    }
    open var textDragOptions: UITextDragOptions {
        get { _textDragSource?.options ?? [] }
        set { _textDragSource?.options = newValue }
    }
    open var textDropInteraction: UIDropInteraction? { _textDropTarget?.interaction }
    open var isTextDropActive: Bool { _textDropTarget?.isActive ?? false }
    open var textDropDelegate: (any UITextDropDelegate)? {
        get { _textDropTarget?.delegate }
        set { _textDropTarget?.delegate = newValue }
    }

    // MARK: @generated stubs begin UITextField
    nonisolated public static let didEndEditingReasonUserInfoKey: String = "UITextFieldEndEditingReasonKey"
    nonisolated public static let textDidBeginEditingNotification: NSNotification.Name = NSNotification.Name(rawValue: "UITextFieldTextDidBeginEditingNotification")
    nonisolated public static let textDidChangeNotification: NSNotification.Name = NSNotification.Name(rawValue: "UITextFieldTextDidChangeNotification")
    nonisolated public static let textDidEndEditingNotification: NSNotification.Name = NSNotification.Name(rawValue: "UITextFieldTextDidEndEditingNotification")
    // MARK: @generated stubs end
}

/// The clear button: a gray circle with a white cross.
final class _TextFieldClearButton: UIControl {
    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        contentMode = .redraw
        isAccessibilityElement = true
        accessibilityLabel = "Clear text"
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { super.init(coder: coder) }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        bounds.insetBy(dx: -8, dy: -8).contains(point)
    }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let traits = traitCollection, style = traits.theme._control(\.textField), state = _styleState
        let color = style.clearButton.resolved(state, with: traits)
        guard let disc = style.clearButtonDisc else {
            // Material's close icon: 14 units of 24, with lines 2 wide.
            return _ControlGlyph.cross(in: bounds, length: bounds.width * 14 / 24, width: bounds.width / 12, color: color)
        }
        let circle = bounds.insetBy(dx: 2, dy: 2)
        ctx.setFillColor(disc.resolved(state, with: traits).cgColor)
        ctx.fillEllipse(in: circle)
        let c = CGPoint(x: circle.midX, y: circle.midY), d = circle.width * 0.2
        ctx.setStrokeColor(color.cgColor)
        ctx.setLineWidth(1.6)
        ctx.setLineCap(.round)
        ctx.move(to: CGPoint(x: c.x - d, y: c.y - d))
        ctx.addLine(to: CGPoint(x: c.x + d, y: c.y + d))
        ctx.move(to: CGPoint(x: c.x + d, y: c.y - d))
        ctx.addLine(to: CGPoint(x: c.x - d, y: c.y + d))
        ctx.strokePath()
    }

    override func _controlStateDidChange() {
        super._controlStateDidChange()
        setNeedsDisplay()
    }
}

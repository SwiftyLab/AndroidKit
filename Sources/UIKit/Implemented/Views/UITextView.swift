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
import TextEngine
import UIKitPlatform

/// Multi-line text in a scroll view, on a TextKit 1 stack: the text lives in `textStorage`, `layoutManager`
/// lays it out in `textContainer` (which tracks the view's width inside `textContainerInset`, with 5 pt line
/// fragment padding) and draws it. Edits made straight to the text storage show, and the content scrolls to
/// keep the caret in view. Editing, the caret and selection come from `_TextEditor` (TextEditing.swift).
/// `UITextView(usingTextLayoutManager: true)` (or a container with a `textLayoutManager`) uses TextKit 2
/// instead: `textLayoutManager` lays the text out and draws it, until something asks for `layoutManager`.
/// With scrolling off, the view's intrinsic height is the text's, so Auto Layout grows it with its content.
@preconcurrency @MainActor open class UITextView: UIScrollView, UITextSearching, UITextInput, UIKeyInput, UITextInputTraits, UIContentSizeCategoryAdjusting, UILetterformAwareAdjusting, NSTextViewportLayoutControllerDelegate, UITextDraggable, UITextDroppable, UITextPasteConfigurationSupporting, UIFindInteractionDelegate, _FormattableText, _TextKeyCommands, _ContentSizeCategoryAdjustingView {
    let _editor = _TextEditor()
    private var _textStorage: NSTextStorage
    private var _layoutManager: NSLayoutManager
    private let _textContainer: NSTextContainer
    /// The TextKit 2 stack while the view is on it; nil on TextKit 1, when `_layoutManager` does the layout.
    /// On TextKit 2 `_layoutManager` has no container or text.
    private var _textKit2: (content: NSTextContentStorage, manager: NSTextLayoutManager)?
    /// While the view lays its text out, the layout manager's invalidations are its own.
    private var _inTextLayout = false
    /// The storage with link attributes and detected links applied, made when first needed after a change.
    private var _linkStyledText: NSAttributedString?
    /// Views of attachments whose view providers the view hosts, by attachment.
    private var _attachmentViews: [ObjectIdentifier: (attachment: NSTextAttachment, provider: NSTextAttachmentViewProvider)] = [:]
    /// Ranges a find session decorated, with their style.
    private(set) var _foundTextStyles: [NSRange: UITextSearchFoundTextStyle] = [:]
    /// With `clearsOnInsertion`, the first edit after editing begins replaces all the text.
    private var _clearsOnNextInsertion = false
    /// The text is drawn in tiles a few hundred points tall, only where it shows (see `_updateTiles`).
    private(set) var _tiles: [Int: _TextCanvasView] = [:]
    private var _spareTiles: [_TextCanvasView] = []
    private var _font: UIFont?
    private var _textColor: UIColor?
    private var _typingAttributes: [NSAttributedString.Key: Any]?
    private var _isEditing = false
    private var _laidOutWidth: CGFloat = -1
    private var _textHeight: CGFloat = 0
    /// The word a press-and-hold selected first; dragging extends the selection from it either way.
    private var _selectionAnchor: NSRange?
    private lazy var _selectionRecognizer = UILongPressGestureRecognizer { [unowned self] recognizer in
        self._longPress(recognizer as! UILongPressGestureRecognizer)
    }

    /// iOS's line fragment padding: the text sits this far inside the container's sides.
    static let _linePadding: CGFloat = 5

    /// Shows `textContainer`'s text (its layout manager's text storage), making the layout manager and text
    /// storage it lacks. Without one, the view makes a container that tracks its width. A container with a
    /// `textLayoutManager` over an `NSTextContentStorage` puts the view on TextKit 2.
    public init(frame: CGRect, textContainer: NSTextContainer?) {
        if let textContainer, let manager = textContainer.textLayoutManager, let content = manager.textContentManager as? NSTextContentStorage,
           let storage = content.textStorage {
            (_textStorage, _layoutManager, _textContainer) = (storage, NSLayoutManager(), textContainer)
            _textKit2 = (content, manager)
        } else {
            (_textStorage, _layoutManager, _textContainer) = Self._makeTextKitStack(textContainer)
        }
        super.init(frame: frame)
        _commonInit()
    }

    /// As on iOS, a convenience initializer: `init(frame:textContainer:)` and `init(coder:)` are the designated ones, so
    /// a subclass that overrides those two inherits `init(frame:)` and `init()`.
    public override convenience init(frame: CGRect) {
        self.init(frame: frame, textContainer: nil)
    }

    public required init?(coder: NSCoder) {
        (_textStorage, _layoutManager, _textContainer) = Self._makeTextKitStack(nil)
        super.init(coder: coder)
        _commonInit()
    }

    /// A text view on TextKit 2 (`textLayoutManager`) or on TextKit 1, as `UITextView()` is here.
    public convenience init(usingTextLayoutManager: Bool) {
        guard usingTextLayoutManager else { self.init(frame: .zero, textContainer: nil); return }
        let container = NSTextContainer(size: CGSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = true
        let content = NSTextContentStorage(), manager = NSTextLayoutManager()
        manager.textContainer = container
        content.addTextLayoutManager(manager)
        self.init(frame: .zero, textContainer: container)
    }

    private static func _makeTextKitStack(_ container: NSTextContainer?) -> (NSTextStorage, NSLayoutManager, NSTextContainer) {
        let c: NSTextContainer
        if let container {
            c = container
        } else {
            c = NSTextContainer(size: CGSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
            c.widthTracksTextView = true
        }
        let lm: NSLayoutManager
        if let existing = c.layoutManager {
            lm = existing
        } else {
            lm = NSLayoutManager()
            lm.addTextContainer(c)
        }
        let storage: NSTextStorage
        if let existing = lm.textStorage {
            storage = existing
        } else {
            storage = NSTextStorage()
            storage.addLayoutManager(lm)
        }
        return (storage, lm, c)
    }

    private func _commonInit() {
        _editor.storage = _textStorage
        _textContainer._textView = self
        if let manager = _textKit2?.manager {
            manager.textViewportLayoutController.delegate = self
        } else {
            _attachDisplayText(to: _layoutManager)
        }
        _withoutAppearanceTracking { backgroundColor = .systemBackground }
        alwaysBounceVertical = true
        _editor.host = self
        insertSubview(_editor.caretView, at: 0)
        _selectionRecognizer.minimumPressDuration = 0.4
        addGestureRecognizer(_selectionRecognizer)
        _installTextDragAndDrop()
    }

    private var delegateAsTextView: (any UITextViewDelegate)? { delegate as? any UITextViewDelegate }

    // MARK: Text

    private var _effectiveFont: UIFont { _font ?? .systemFont(ofSize: 12) }
    private var _effectiveColor: UIColor { _textColor ?? .label }

    open var text: String! {
        get { _editor.string }
        set {
            _editor.setText(NSAttributedString(string: newValue ?? "", attributes: _defaultAttributes))
            _textChanged()
        }
    }

    open var attributedText: NSAttributedString! {
        get { NSAttributedString(attributedString: _editor.storage) }
        set {
            _editor.setText(newValue ?? NSAttributedString(string: ""))
            _textChanged()
        }
    }

    open var font: UIFont? {
        get { _font }
        set {
            _font = newValue
            _editor.storage.addAttribute(.font, value: _effectiveFont, range: NSRange(location: 0, length: _editor.length))
            _textChanged()
            _appearanceDidSet(.textFont, \UITextView.font)
        }
    }

    open var textColor: UIColor? {
        get { _textColor }
        set {
            _textColor = newValue
            _editor.storage.addAttribute(.foregroundColor, value: _effectiveColor, range: NSRange(location: 0, length: _editor.length))
            _setNeedsDisplayText()
            _appearanceDidSet(.textColor, \UITextView.textColor)
        }
    }

    /// Setting it aligns all the text, as on iOS; paragraph styles set later (the text's own, or the formatting
    /// panel's) take precedence.
    open var textAlignment: NSTextAlignment = .natural {
        didSet {
            let storage = _editor.storage
            var aligned: [(NSRange, NSParagraphStyle)] = []
            storage.enumerateAttribute(.paragraphStyle, in: NSRange(location: 0, length: storage.length), options: []) { value, range, _ in
                if let style = value as? NSParagraphStyle, style.alignment != .natural, style.alignment != textAlignment { aligned.append((range, style)) }
            }
            if !aligned.isEmpty {
                storage.beginEditing()
                for (range, old) in aligned {
                    let style = NSMutableParagraphStyle()
                    style.setParagraphStyle(old)
                    style.alignment = textAlignment
                    storage.addAttribute(.paragraphStyle, value: style, range: range)
                }
                storage.endEditing()
            }
            if textAlignment != oldValue || !aligned.isEmpty { _textChanged() }
        }
    }

    open var textContainerInset = UIEdgeInsets(top: 8, left: 0, bottom: 8, right: 0) { didSet { _textChanged() } }

    open var isEditable = true {
        didSet {
            _editor.isEditable = isEditable
            if !isEditable, isFirstResponder { resignFirstResponder() }
            // Data detectors only run on text that isn't editable.
            if isEditable != oldValue, !dataDetectorTypes.isEmpty { _linkStylingChanged() }
        }
    }

    /// Set while a drop its delegate allowed changes text that isn't editable.
    var _acceptsDrop = false

    /// Only editable text views can become first responder on Android, as the soft keyboard comes with it.
    open var isSelectable = true
    open var allowsEditingTextAttributes = false
    open var clearsOnInsertion = false
    open var usesStandardTextScaling = false
    /// Web links, email addresses and phone numbers are found (in text that isn't editable) by a small
    /// built-in detector; the other types are ignored.
    open var dataDetectorTypes: UIDataDetectorTypes = [] { didSet { if dataDetectorTypes != oldValue { _linkStylingChanged() } } }
    private var _linkTextAttributes: [NSAttributedString.Key: Any]?
    /// How links show: by default in the tint color.
    open var linkTextAttributes: [NSAttributedString.Key: Any]! {
        get { _linkTextAttributes ?? [.foregroundColor: tintColor as Any] }
        set {
            _linkTextAttributes = newValue
            _linkStylingChanged()
        }
    }
    open var textHighlightAttributes: [NSAttributedString.Key: Any]! = [:]
    /// With this on, fonts from `preferredFont(forTextStyle:)` or `UIFontMetrics` (the view's, its text's and
    /// the typing attributes') follow the content size category, as a label's do.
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
        if let font = _font, let adjusted = font._adjusted(compatibleWith: traits), adjusted != font {
            _font = adjusted
            changed = true
        }
        if _editor.storage._adjustFontsForContentSizeCategory(compatibleWith: traits) { changed = true }
        if let adjusted = _typingAttributes?._adjustingFont(compatibleWith: traits) { _typingAttributes = adjusted }
        guard changed else { return }
        _textChanged()
        invalidateIntrinsicContentSize()
    }

    open var sizingRule: UILetterformAwareSizingRule = .typographic
    open var borderStyle: UITextView.BorderStyle = .none

    open override var inputView: UIView? { get { _inputView } set { _inputView = newValue } }
    open override var inputAccessoryView: UIView? { get { _inputAccessoryView } set { _inputAccessoryView = newValue } }
    private var _inputView: UIView?
    private var _inputAccessoryView: UIView?

    private var _defaultAttributes: [NSAttributedString.Key: Any] {
        [.font: _effectiveFont, .foregroundColor: _effectiveColor]
    }

    open var typingAttributes: [NSAttributedString.Key: Any] {
        get { _editorTypingAttributes }
        set { _typingAttributes = newValue }
    }

    open var selectedRange: NSRange {
        get { _editor.selection }
        set {
            _editor.anchor = nil
            _editor.setSelection(newValue)
        }
    }

    open func scrollRangeToVisible(_ range: NSRange) {
        _layoutTextIfNeeded()
        guard isScrollEnabled else { return }
        var rect = _editor.caretRect(at: range.location)
        for r in _editor.selectionRects(for: range) { rect = rect.union(r) }
        scrollRectToVisible(rect.insetBy(dx: 0, dy: -textContainerInset.bottom / 2), animated: false)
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
            _appearanceDidSet(.textKeyboardAppearance, \UITextView.keyboardAppearance)
        }
    }
    open var returnKeyType: UIReturnKeyType = .default
    open var enablesReturnKeyAutomatically = false
    open var allowsNumberPadPopover = false
    open var isSecureTextEntry = false
    open var textContentType: UITextContentType! = nil
    open var passwordRules: UITextInputPasswordRules? = nil
    open var conversationContext: UIConversationContext? = nil
    open var writingToolsBehavior: UIWritingToolsBehavior = .default
    open var allowedWritingToolsResultOptions: UIWritingToolsResultOptions = []

    // MARK: Layout

    open override var isScrollEnabled: Bool {
        didSet {
            invalidateIntrinsicContentSize()
            _updateTiles(redraw: true)
        }
    }

    private func _textChanged() {
        _laidOutWidth = -1
        _linkStyledText = nil
        // Lay out first, so the intrinsic size Auto Layout asks for next comes from this layout.
        _layoutTextIfNeeded()
        invalidateIntrinsicContentSize()
        setNeedsLayout()
    }

    private func _layoutTextIfNeeded() {
        guard _laidOutWidth != bounds.width else { return }
        _updateTextLayout()
    }

    /// Where the text container's top-left sits in the content.
    var _containerOrigin: CGPoint { CGPoint(x: textContainerInset.left, y: textContainerInset.top) }

    /// The container's width when it tracks the view's (0, no limit, before the view has a width).
    private func _trackedSize(width: CGFloat, height: CGFloat) -> CGSize {
        let inset = textContainerInset
        var size = _textContainer.size
        if _textContainer.widthTracksTextView {
            size.width = width.isFinite && width > 0 ? max(1, width - inset.left - inset.right) : 0
        }
        if _textContainer.heightTracksTextView {
            size.height = height.isFinite && height > 0 ? max(1, height - inset.top - inset.bottom) : 0
        }
        return size
    }

    /// Fonts and colors for text without them, from the view.
    private var _textKitSettings: _TKSettings {
        var settings = _TKSettings()
        settings.defaultFont = _effectiveFont
        settings.defaultColor = _effectiveColor
        settings.defaultAlignment = textAlignment
        settings.typingFont = (typingAttributes[.font] as? UIFont) ?? _effectiveFont
        return settings
    }

    /// The layout manager (or text storage) changed under the view (`replaceLayoutManager`,
    /// `replaceTextStorage`): the view follows.
    private func _followTextKitStack() {
        if let lm = _textContainer.layoutManager, lm !== _layoutManager {
            _layoutManager = lm
            _attachDisplayText(to: lm)
        }
        if let storage = _layoutManager.textStorage, storage !== _textStorage {
            _textStorage = storage
            _editor.storage = storage
            _editor.setSelection(NSRange(location: min(_editor.selection.location, storage.length), length: 0), notify: false)
        }
    }

    private func _attachDisplayText(to lm: NSLayoutManager) {
        lm._displayText = { [weak self] text in
            guard let self else { return text }
            var shown = text
            MainActor.assumeIsolated { shown = self._displayText(for: text) }
            return shown
        }
    }

    /// The text's size laid out in `width` (the view's width), with the insets. At the view's width this is
    /// the view's own layout; other widths are measured with a scratch container.
    private func _layout(width: CGFloat) -> (width: CGFloat, height: CGFloat) {
        let inset = textContainerInset
        if _textKit2 != nil { return _layoutTextKit2(width: width) }
        if width == bounds.width, _laidOutWidth == width {
            let used = _layoutManager.usedRect(for: _textContainer)
            return (ceil(used.maxX + _textContainer.lineFragmentPadding + inset.left + inset.right), _textHeight)
        }
        let container = NSTextContainer(size: _trackedSize(width: width, height: bounds.height))
        container.lineFragmentPadding = _textContainer.lineFragmentPadding
        container.maximumNumberOfLines = _textContainer.maximumNumberOfLines
        container.lineBreakMode = _textContainer.lineBreakMode
        container.exclusionPaths = _textContainer.exclusionPaths
        let lm = NSLayoutManager()
        lm.addTextContainer(container)
        lm.textStorage = _textStorage
        lm._settings = _textKitSettings
        lm.usesFontLeading = _layoutManager.usesFontLeading
        lm._displayText = _layoutManager._displayText
        let used = lm.usedRect(for: container)
        return (ceil(used.maxX + container.lineFragmentPadding + inset.left + inset.right), ceil(used.maxY + inset.top + inset.bottom))
    }

    private func _layOutTextKit1(width: CGFloat) -> (_TextBlock, CGRect) {
        let settings = _textKitSettings
        let old = _layoutManager._settings
        _layoutManager._settings = settings
        if old.defaultFont != settings.defaultFont || old.defaultColor != settings.defaultColor || old.defaultAlignment != settings.defaultAlignment
            || old.typingFont != settings.typingFont {
            _layoutManager.invalidateLayout(forCharacterRange: NSRange(location: 0, length: _textStorage.length), actualCharacterRange: nil)
        }
        _textContainer.size = _trackedSize(width: width, height: bounds.height)
        return (_layoutManager._editorBlock(for: _textContainer), _layoutManager.usedRect(for: _textContainer))
    }

    // MARK: Layout on TextKit 2

    /// Lays all the text out with the TextKit 2 layout manager and gives its lines to the editor, in the
    /// container's coordinates. (Only `NSTextLayoutManager` itself is lazy; the view's scrollable size and
    /// caret need every line.)
    private func _layOutTextKit2(_ manager: NSTextLayoutManager) -> (_TextBlock, CGRect) {
        manager._viewAlignment = textAlignment == .natural ? nil : textAlignment
        manager._viewLinkAttributes = linkTextAttributes
        let length = _textStorage.length
        var lines: [TextLine] = []
        var block = _TextBlock.empty
        var bottom: CGFloat = 0, right: CGFloat = 0
        var offset = 0
        manager.enumerateTextLayoutFragments(from: nil, options: [.ensuresLayout, .ensuresExtraLineFragment]) { fragment in
            let frame = fragment.layoutFragmentFrame
            let x = Float(frame.minX + fragment._padding), y = Float(frame.minY)
            for var line in fragment._block?.layout.lines ?? [] {
                _TK2.shift(&line, by: offset)
                line.origin += SIMD2(x, y)
                for i in line.carets.indices { line.carets[i].x += x }
                right = max(right, CGFloat(line.origin.x + line.width))
                lines.append(line)
            }
            for a in fragment._block?.attachments ?? [] {
                block.attachments.append((a.object, a.index + offset, a.frame.offsetBy(dx: CGFloat(x), dy: CGFloat(y))))
            }
            bottom = max(bottom, frame.maxY)
            offset += fragment._textLength
            return true
        }
        block.layout = TextLayout(lines: length == 0 ? [] : lines, size: SIMD2(Float(right), Float(bottom)))
        if length == 0 { bottom = _effectiveFont.lineHeight }
        manager.textViewportLayoutController.layoutViewport()
        return (block, CGRect(x: 0, y: 0, width: right, height: bottom))
    }

    /// `_layout(width:)` on TextKit 2: the view's own layout at its width, a scratch stack's at others.
    private func _layoutTextKit2(width: CGFloat) -> (width: CGFloat, height: CGFloat) {
        let inset = textContainerInset, padding = _textContainer.lineFragmentPadding
        if width == bounds.width, _laidOutWidth == width {
            return (ceil(_editor.block.size.width + padding + inset.left + inset.right), _textHeight)
        }
        let container = NSTextContainer(size: _trackedSize(width: width, height: bounds.height))
        container.lineFragmentPadding = padding
        let content = NSTextContentStorage(), manager = NSTextLayoutManager()
        content.attributedString = NSAttributedString(attributedString: _textStorage)
        manager.textContainer = container
        content.addTextLayoutManager(manager)
        manager._viewAlignment = textAlignment == .natural ? nil : textAlignment
        var right: CGFloat = 0, bottom: CGFloat = _textStorage.length == 0 ? _effectiveFont.lineHeight : 0
        manager.enumerateTextLayoutFragments(from: nil, options: [.ensuresLayout, .ensuresExtraLineFragment]) { fragment in
            for line in fragment._block?.layout.lines ?? [] { right = max(right, padding + CGFloat(line.origin.x + line.width)) }
            if _textStorage.length > 0 { bottom = max(bottom, fragment.layoutFragmentFrame.maxY) }
            return true
        }
        return (ceil(right + padding + inset.left + inset.right), ceil(bottom + inset.top + inset.bottom))
    }

    /// Moves the view to TextKit 1 for good, as iOS does when something asks for its `layoutManager`.
    private func _switchToTextKit1() {
        guard let (content, manager) = _textKit2 else { return }
        _textKit2 = nil
        manager.textViewportLayoutController.delegate = nil
        manager.textContainer = nil
        content.removeTextLayoutManager(manager)
        if _textStorage.textStorageObserver === content { _textStorage.textStorageObserver = nil }
        _textStorage.addLayoutManager(_layoutManager)
        _layoutManager.addTextContainer(_textContainer)
        _attachDisplayText(to: _layoutManager)
        _layoutManagerDidInvalidateLayout()
    }

    private func _updateTextLayout() {
        let width = bounds.width
        _laidOutWidth = width
        _inTextLayout = true
        _followTextKitStack()
        _prepareAttachmentViews()
        let block: _TextBlock, used: CGRect
        if let manager = _textKit2?.manager {
            _textContainer.size = _trackedSize(width: width, height: bounds.height)
            (block, used) = _layOutTextKit2(manager)
        } else {
            (block, used) = _layOutTextKit1(width: width)
        }
        _inTextLayout = false
        let height = ceil(used.maxY + textContainerInset.top + textContainerInset.bottom)
        _editor.block = block
        _editor.origin = _containerOrigin
        _editor.lineHeight = _effectiveFont.lineHeight
        let padding = _textContainer.lineFragmentPadding
        let inner = max(0, width - textContainerInset.left - textContainerInset.right - 2 * padding)
        let fraction: CGFloat = textAlignment == .center ? 0.5 : textAlignment == .right ? 1 : 0
        _editor.emptyCaretX = _editor.origin.x + padding + (inner * fraction).rounded() + (fraction == 0 ? 1 : fraction == 1 ? -1 : 0)
        if _textHeight != height {
            _textHeight = height
            invalidateIntrinsicContentSize()
        }
        let size = CGSize(width: width, height: height)
        if contentSize != size { contentSize = size }
        _editor.caretView.backgroundColor = tintColor
        _editor.updateCaret()
        _placeAttachmentViews(block)
        _updateTiles(redraw: true)
    }

    /// How tall a tile is, in points.
    static let _tileHeight: CGFloat = 256

    /// Tiles cover the content where it shows (with scrolling off, all of it), so a long text needs no bitmap
    /// taller than a texture can be, and scrolling draws only the tiles that come into view. The editor's
    /// coordinates are the content's (this view's bounds); each tile draws its band of them.
    private func _updateTiles(redraw: Bool) {
        let b = bounds, t = Self._tileHeight
        let height = max(_textHeight, b.height)
        let lo = isScrollEnabled ? max(0, b.minY - t / 2) : 0
        let hi = isScrollEnabled ? min(height, b.maxY + t / 2) : height
        let first = Int((lo / t).rounded(.down))
        let wanted = b.width > 0 && hi > lo ? first..<max(first + 1, Int((hi / t).rounded(.up))) : 0..<0
        for (i, tile) in _tiles where !wanted.contains(i) {
            tile.isHidden = true
            _tiles[i] = nil
            _spareTiles.append(tile)
        }
        for i in wanted {
            let frame = CGRect(x: 0, y: CGFloat(i) * t, width: b.width, height: t)
            if let tile = _tiles[i] {
                if tile.frame != frame { tile.frame = frame; tile.setNeedsDisplay() } else if redraw { tile.setNeedsDisplay() }
                continue
            }
            let tile = _spareTiles.popLast() ?? _makeTile()
            tile.frame = frame
            tile.isHidden = false
            tile.setNeedsDisplay()
            _tiles[i] = tile
        }
    }

    private func _makeTile() -> _TextCanvasView {
        let tile = _TextCanvasView()
        tile.drawHandler = { [unowned self, unowned tile] _ in self._draw(in: tile.frame) }
        // Under the caret and the attachments' views.
        insertSubview(tile, at: 0)
        return tile
    }

    /// The text, selection or colors changed: the tiles draw again.
    private func _setNeedsDisplayText() {
        for tile in _tiles.values { tile.setNeedsDisplay() }
    }

    /// The height the last layout pass saw, to keep the caret in view when the view shrinks.
    private var _laidOutHeight: CGFloat = 0

    open override func layoutSubviews() {
        super.layoutSubviews()
        let widthChanged = _laidOutWidth != bounds.width
        if widthChanged {
            if !isScrollEnabled { invalidateIntrinsicContentSize() }
            _updateTextLayout()
        } else {
            _updateTiles(redraw: false)
            _textKit2?.manager.textViewportLayoutController.layoutViewport()
        }
        // The keyboard came up under a view pinned to it, or the view rotated: the caret stays in view, as
        // on iOS, rather than ending up below the visible text.
        let shrank = bounds.height < _laidOutHeight - 0.5
        _laidOutHeight = bounds.height
        if _isEditing, shrank || widthChanged { _scrollToCaret() }
    }

    open override var intrinsicContentSize: CGSize {
        guard !isScrollEnabled else { return CGSize(width: UIView.noIntrinsicMetric, height: UIView.noIntrinsicMetric) }
        // The text is already laid out at this width (each edit does that).
        if bounds.width > 0, _laidOutWidth == bounds.width { return CGSize(width: UIView.noIntrinsicMetric, height: _textHeight) }
        let width = bounds.width > 0 ? bounds.width : .infinity
        let (textWidth, height) = _layout(width: width)
        let w = bounds.width > 0 ? UIView.noIntrinsicMetric : textWidth
        return CGSize(width: w, height: height)
    }

    open override func sizeThatFits(_ size: CGSize) -> CGSize {
        let width = size.width > 0 ? size.width : bounds.width
        return CGSize(width: width, height: _layout(width: width > 0 ? width : .infinity).height)
    }

    /// The caret, or the moving end of the selection.
    private var _caretHead: Int {
        let s = _editor.selection
        return _editor.anchor == s.location ? s.location + s.length : s.location
    }

    /// Scrolls the content so the caret (or the moving end of the selection) shows.
    func _scrollToCaret() {
        guard isScrollEnabled, bounds.height > 0 else { return }
        let rect = _editor.caretRect(at: _caretHead)
        scrollRectToVisible(rect.insetBy(dx: 0, dy: -min(textContainerInset.bottom, 8)), animated: false)
    }

    // MARK: Drawing

    private func _draw(in visible: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        // A tile shows a band of the content: draw in the content's coordinates, only the lines it shows.
        ctx.translateBy(x: -visible.minX, y: -visible.minY)
        let origin = _containerOrigin
        let inContainer = visible.offsetBy(dx: -origin.x, dy: -origin.y)
        let glyphs = _textKit2 != nil ? NSRange(location: 0, length: 0)
            : _layoutManager.glyphRange(forBoundingRect: inContainer, in: _textContainer)
        if glyphs.length > 0 { _layoutManager.drawBackground(forGlyphRange: glyphs, at: origin) }
        // Found ranges: yellow for the current one, pale yellow for the others.
        for (range, style) in _foundTextStyles where style != .normal {
            ctx.setFillColor(UIColor.systemYellow.withAlphaComponent(style == .highlighted ? 1 : 0.3).cgColor)
            for r in _editor.selectionRects(for: range) where r.intersects(visible) {
                ctx.addPath(UIBezierPath(roundedRect: r.insetBy(dx: -1, dy: 0), cornerRadius: 3).cgPath)
                ctx.fillPath()
            }
        }
        if _isEditing, _editor.selection.length > 0 {
            ctx.setFillColor(_TextEditing.selectionColor(tintColor, traits: traitCollection).cgColor)
            for r in _editor.selectionRects(for: _editor.selection) where r.intersects(visible) { ctx.fill(r) }
        }
        if glyphs.length > 0 { _layoutManager.drawGlyphs(forGlyphRange: glyphs, at: origin) }
        if let manager = _textKit2?.manager {
            manager._enumerateFragments(in: inContainer) { fragment in
                let frame = fragment.layoutFragmentFrame
                fragment.draw(at: CGPoint(x: origin.x + frame.minX, y: origin.y + frame.minY), in: ctx)
            }
        }
        if let marked = _editor.markedRange {
            ctx.setFillColor(_effectiveColor.withAlphaComponent(0.6).cgColor)
            for r in _editor.selectionRects(for: marked) { ctx.fill(CGRect(x: r.minX, y: r.maxY - 1.5, width: r.width, height: 1)) }
        }
    }

    open override func tintColorDidChange() {
        super.tintColorDidChange()
        _editor.caretView.backgroundColor = tintColor
        if _linkTextAttributes == nil { _linkStylingChanged() } else { _setNeedsDisplayText() }
    }

    // MARK: Editing

    open override var canBecomeFirstResponder: Bool { isEditable }

    @discardableResult
    open override func becomeFirstResponder() -> Bool {
        if isFirstResponder { return super.becomeFirstResponder() }
        guard canBecomeFirstResponder else { return false }
        if let delegate = delegateAsTextView, _OptionalRequirement.probe({ delegate.textViewShouldBeginEditing(self) }) == false { return false }
        guard super.becomeFirstResponder() else { return false }
        _isEditing = true
        _clearsOnNextInsertion = clearsOnInsertion
        _layoutTextIfNeeded()
        _editor.showsCaret = true
        delegateAsTextView?.textViewDidBeginEditing(self)
        NotificationCenter.default.post(name: UITextView.textDidBeginEditingNotification, object: self)
        _setNeedsDisplayText()
        _scrollIntoView(animated: true)
        return true
    }

    @discardableResult
    open override func resignFirstResponder() -> Bool {
        guard isFirstResponder else { return super.resignFirstResponder() }
        if !_TextEditing.forcingEnd, let delegate = delegateAsTextView,
           _OptionalRequirement.probe({ delegate.textViewShouldEndEditing(self) }) == false { return false }
        guard super.resignFirstResponder() else { return false }
        _isEditing = false
        _clearsOnNextInsertion = false
        _editor.unmarkText()
        _editor.showsCaret = false
        delegateAsTextView?.textViewDidEndEditing(self)
        NotificationCenter.default.post(name: UITextView.textDidEndEditingNotification, object: self)
        _setNeedsDisplayText()
        return true
    }

    // MARK: _TextEditorHost

    func _editorShouldChange(_ range: NSRange, replacement: String) -> Bool {
        guard isEditable || _acceptsDrop else { return false }
        if _clearsOnNextInsertion {
            _clearsOnNextInsertion = false
            let all = NSRange(location: 0, length: _editor.length)
            if range != all {
                _editor.replace(all, with: replacement)
                return false
            }
        }
        guard let delegate = delegateAsTextView else { return true }
        return _OptionalRequirement.probe {
            delegate.textView(self, shouldChangeTextIn: range, replacementText: replacement)
        } ?? _OptionalRequirement.probe {
            delegate.textView(self, shouldChangeTextInRanges: [NSValue(range: range)], replacementText: replacement)
        } ?? true
    }

    /// Shows the caret in the scroll views around the text view.
    func _scrollIntoView(animated: Bool) {
        let caret = _editor.caretView
        let rect = caret.superview != nil ? caret.convert(caret.bounds, to: self) : bounds
        _scrollRectToVisibleInEnclosingScrollViews(rect, animated: animated)
    }

    func _editorTextDidChange() {
        _textChanged()
        delegateAsTextView?.textViewDidChange(self)
        NotificationCenter.default.post(name: UITextView.textDidChangeNotification, object: self)
        _findTextDidChange()
    }

    func _editorSelectionDidChange() {
        // What's typed next looks like the text at the caret again, as on iOS. (Empty text keeps the attributes.)
        if _editor.length > 0 { _typingAttributes = nil }
        _editor.updateCaret()
        _setNeedsDisplayText()
        _scrollToCaret()
        guard _isEditing else { return }
        // As on iOS, the scroll views around the text view follow the caret too, so typing on a line below
        // the space left above the keyboard (or in a text view that doesn't scroll itself) stays in view.
        _scrollRectToVisibleInEnclosingScrollViews(_editor.caretRect(at: _caretHead), animated: false)
        delegateAsTextView?.textViewDidChangeSelection(self)
    }

    var _editorTypingAttributes: [NSAttributedString.Key: Any] {
        if let _typingAttributes { return _typingAttributes }
        let location = _editor.selection.location
        if location > 0, location <= _editor.length { return _editor.typingAttributes(at: location - 1) }
        if _editor.length > 0 { return _editor.typingAttributes(at: 0) }
        return _defaultAttributes
    }

    var _editorIsMultiline: Bool { true }

    var _typingOverride: [NSAttributedString.Key: Any]? {
        get { _typingAttributes }
        set { _typingAttributes = newValue }
    }
    var _formattingFont: UIFont { font ?? .systemFont(ofSize: UIFont.systemFontSize) }
    var _canFormatText: Bool { isEditable && allowsEditingTextAttributes }

    /// Text typed at the caret will look different: the caret does where there's no text to take after.
    func _typingAttributesDidChange() {
        _textChanged()
        _editor.updateCaret()
    }

    func _handleEditingKey(code: Int32, modifiers: UInt32) -> Bool {
        _TextFormatting.handleKey(code: code, modifiers: modifiers, on: self) || _editor.handleKey(code: code, modifiers: modifiers)
    }

    // MARK: UIKeyInput

    open var hasText: Bool { _editor.length > 0 }

    open func insertText(_ text: String) {
        guard isEditable else { return }
        _editor.insert(text == "\r" ? "\n" : text)
    }

    open func deleteBackward() {
        guard isEditable else { return }
        _editor.deleteBackward()
    }

    // MARK: Formatting actions (Text/TextFormattingUndo.swift)

    open override func toggleBoldface(_ sender: Any?) { _TextFormatting.toggleTrait(.traitBold, of: self) }
    open override func toggleItalics(_ sender: Any?) { _TextFormatting.toggleTrait(.traitItalic, of: self) }
    open override func toggleUnderline(_ sender: Any?) { _TextFormatting.toggleUnderline(of: self) }
    open override func increaseSize(_ sender: Any?) { _TextFormatting.applyIfAllowed(.increaseFontSize, to: self) }
    open override func decreaseSize(_ sender: Any?) { _TextFormatting.applyIfAllowed(.decreaseFontSize, to: self) }
    open override func alignLeft(_ sender: Any?) { _TextFormatting.applyIfAllowed(.textAlignment(.left), to: self) }
    open override func alignCenter(_ sender: Any?) { _TextFormatting.applyIfAllowed(.textAlignment(.center), to: self) }
    open override func alignRight(_ sender: Any?) { _TextFormatting.applyIfAllowed(.textAlignment(.right), to: self) }
    open override func alignJustified(_ sender: Any?) { _TextFormatting.applyIfAllowed(.textAlignment(.justified), to: self) }
    open override func updateTextAttributes(conversionHandler: ([NSAttributedString.Key: Any]) -> [NSAttributedString.Key: Any]) {
        _TextFormatting.updateAttributes(of: self, conversionHandler)
    }

    // MARK: Edit actions

    open override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        if isFirstResponder, let can = _StandardEditAction.textCanPerform(action, editor: _editor, isSecure: false) { return can }
        if isFirstResponder, let can = _TextFormatting.canPerform(action, on: self) { return can }
        return super.canPerformAction(action, withSender: sender)
    }

    open override func selectAll(_ sender: Any?) {
        if !isFirstResponder { becomeFirstResponder() }
        _editor.selectAll()
        if sender is UICommand { _showEditMenu() }
    }

    open override func copy(_ sender: Any?) { _editor.copy() }
    open override func cut(_ sender: Any?) { _editor.cut() }
    open override func paste(_ sender: Any?) { _editor.paste() }
    open override func delete(_ sender: Any?) {
        if _editor.selection.length > 0 { _editor.replace(_editor.selection, with: "") }
    }

    open override func select(_ sender: Any?) {
        _editor.setSelection(_editor.wordRange(at: _editor.selection.location))
        if sender is UICommand { _showEditMenu() }
    }

    // MARK: Touches: tap to place the caret, double tap a word, triple tap a paragraph, press and drag to select

    private func _offset(at point: CGPoint) -> Int {
        _layoutTextIfNeeded()
        return _editor.closestOffset(to: point)
    }

    open override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {}
    open override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {}
    open override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {}

    open override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first, !touch._movedTooFarForTap else { return }
        // Links and attachments in text that isn't editable act on a tap.
        if !isEditable {
            if isSelectable, touch.tapCount == 1, let item = _textItem(at: touch.location(in: self)) { _interact(with: item) }
            return
        }
        let wasEditing = isFirstResponder, caretBefore = _editor.selection
        if !isFirstResponder {
            guard becomeFirstResponder() else { return }
        } else {
            becomeFirstResponder()
        }
        let point = touch.location(in: self)
        var offset = _offset(at: point)
        // As on iOS, a tap in the empty space below the text puts the caret at its end.
        if touch.tapCount == 1, _editor.isBelowText(point) { offset = _editor.length }
        if touch.tapCount == 1 { offset = _editor.tapOffset(near: offset, caret: wasEditing ? caretBefore : nil) }
        _editor.anchor = nil
        switch touch.tapCount {
        case 2:
            _editor.setSelection(_editor.wordRange(at: offset))
            _showEditMenu()
        case 3...:
            _editor.setSelection(_editor.paragraphRange(at: offset))
            _showEditMenu()
        default:
            _editor.setSelection(NSRange(location: offset, length: 0))
            // A tap on the caret shows or hides the edit menu (Interaction/TextSelectionUI.swift).
            if wasEditing, caretBefore == NSRange(location: offset, length: 0) {
                _TextSelectionUI.active?.toggleMenu(menuWasJustClosed: _EditMenuHost.lastTouchClosedMenu)
            }
        }
    }

    /// Press and hold selects the word there; dragging then extends the selection, and lifting shows the
    /// edit menu.
    private func _longPress(_ recognizer: UILongPressGestureRecognizer) {
        guard isEditable else { return }
        let offset = _offset(at: recognizer.location(in: self))
        switch recognizer.state {
        case .began:
            if !isFirstResponder, !becomeFirstResponder() { return }
            let word = _editor.wordRange(at: offset)
            _selectionAnchor = word
            _editor.anchor = nil
            _editor.setSelection(word)
        case .changed:
            guard let anchor = _selectionAnchor else { return }
            let word = _editor.wordRange(at: offset)
            let start = min(anchor.location, word.location)
            let end = max(word.location + word.length, anchor.location + anchor.length)
            _editor.setSelection(NSRange(location: start, length: end - start))
            _editor.anchor = word.location < anchor.location ? end : start
        case .ended:
            _selectionAnchor = nil
            _showEditMenu()
        default:
            _selectionAnchor = nil
        }
    }

    // MARK: UITextInput

    open var selectedTextRange: UITextRange? {
        get { _TextRange(_editor.selection) }
        set {
            guard let newValue else { return }
            selectedRange = newValue._nsRange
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

    open func replace(_ range: UITextRange, withText text: String) { _editor.replace(range._nsRange, with: text) }

    open func textRange(from fromPosition: UITextPosition, to toPosition: UITextPosition) -> UITextRange? {
        _TextRange(from: fromPosition._offset, to: toPosition._offset)
    }

    open func position(from position: UITextPosition, offset: Int) -> UITextPosition? {
        let target = position._offset + offset
        guard target >= 0, target <= _editor.length else { return nil }
        return _TextPosition(target)
    }

    open func position(from position: UITextPosition, in direction: UITextLayoutDirection, offset: Int) -> UITextPosition? {
        _layoutTextIfNeeded()
        switch direction {
        case .right: return self.position(from: position, offset: offset)
        case .left: return self.position(from: position, offset: -offset)
        case .up, .down:
            var p = position._offset
            for _ in 0..<max(0, offset) {
                guard let next = _editor.verticalMove(from: p, lines: direction == .up ? -1 : 1) else { break }
                p = next
            }
            return _TextPosition(p)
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
        _layoutTextIfNeeded()
        let rects = _editor.selectionRects(for: range._nsRange)
        return rects.first ?? _editor.caretRect(at: range.start._offset)
    }

    open func caretRect(for position: UITextPosition) -> CGRect {
        _layoutTextIfNeeded()
        return _editor.caretRect(at: position._offset)
    }

    open func selectionRects(for range: UITextRange) -> [UITextSelectionRect] {
        _layoutTextIfNeeded()
        let rects = _editor.selectionRects(for: range._nsRange)
        return rects.enumerated().map { i, r in
            _TextSelectionRect(rect: r, containsStart: i == 0, containsEnd: i == rects.count - 1)
        }
    }

    open func closestPosition(to point: CGPoint) -> UITextPosition? { _TextPosition(_offset(at: point)) }

    open func closestPosition(to point: CGPoint, within range: UITextRange) -> UITextPosition? {
        let r = range._nsRange
        return _TextPosition(max(r.location, min(_offset(at: point), r.location + r.length)))
    }

    open func characterRange(at point: CGPoint) -> UITextRange? {
        let offset = _offset(at: point)
        return _TextRange(from: offset, to: _editor.nextCharacter(after: offset))
    }

    open var inputDelegate: (any UITextInputDelegate)? {
        get { _editor.inputDelegate }
        set { _editor.inputDelegate = newValue }
    }

    open var tokenizer: any UITextInputTokenizer { _editor.tokenizer }
    open var textInputView: UIView { self }

    // MARK: TextKit

    open var textStorage: NSTextStorage { _layoutManager.textStorage ?? _textStorage }
    /// The TextKit 1 layout manager. On TextKit 2, asking for it moves the view to TextKit 1, as on iOS.
    open var layoutManager: NSLayoutManager {
        _switchToTextKit1()
        return _textContainer.layoutManager ?? _layoutManager
    }
    open var textContainer: NSTextContainer { _textContainer }
    /// The TextKit 2 layout manager, or nil while the view is on TextKit 1.
    open var textLayoutManager: NSTextLayoutManager? { _textKit2?.manager }

    /// The layout manager's layout went stale (the text, its container or its options changed): the view lays
    /// the text out again on its next layout pass, or when it's next asked about it.
    func _layoutManagerDidInvalidateLayout() {
        guard !_inTextLayout else { return }
        _linkStyledText = nil
        _laidOutWidth = -1
        setNeedsLayout()
        if !isScrollEnabled { invalidateIntrinsicContentSize() }
        _setNeedsDisplayText()
    }

    func _layoutManagerDidInvalidateDisplay() { _setNeedsDisplayText() }

    /// The text storage processed an edit. Edits the editor makes set the selection themselves; for others
    /// (made straight to `textStorage`), the selection moves with the text around it.
    func _textStorageDidProcessEditing(_ mask: NSTextStorage.EditActions, range: NSRange, changeInLength delta: Int) {
        _linkStyledText = nil
        guard !_editor.isMutating, mask.contains(.editedCharacters) else { return }
        _editor.forgetEdits()
        let oldEnd = NSMaxRange(range) - delta
        func moved(_ i: Int) -> Int {
            if i >= oldEnd { return i + delta }
            if i > range.location { return min(i, NSMaxRange(range)) }
            return i
        }
        let s = _editor.selection
        let start = moved(s.location), end = moved(NSMaxRange(s))
        _editor.unmarkText()
        _editor.anchor = nil
        _editor.noteWholeTextReplaced()
        _editor.setSelection(NSRange(location: start, length: max(0, end - start)), notify: false)
        _layoutManagerDidInvalidateLayout()
    }

    /// The container started or stopped tracking the view's width or height.
    func _containerTrackingChanged() { _layoutManagerDidInvalidateLayout() }

    /// The view's own link styling: link attributes on `.link` runs and on links the data detectors find.
    private func _displayText(for text: NSAttributedString) -> NSAttributedString {
        if let cached = _linkStyledText, text === _textStorage { return cached }
        let full = NSRange(location: 0, length: text.length)
        var hasLinks = false
        text.enumerateAttribute(.link, in: full, options: []) { value, _, stop in
            if value != nil { hasLinks = true; stop.pointee = true }
        }
        let detected = isEditable || dataDetectorTypes.isEmpty ? [] : _LinkDetector.links(in: text.string, types: dataDetectorTypes)
        var result = text
        if hasLinks || !detected.isEmpty {
            let styled = NSMutableAttributedString(attributedString: text)
            for link in detected {
                var linked = false
                styled.enumerateAttribute(.link, in: link.range, options: []) { value, _, stop in
                    if value != nil { linked = true; stop.pointee = true }
                }
                if !linked { styled.addAttribute(.link, value: link.url, range: link.range) }
            }
            let attributes = linkTextAttributes ?? [:]
            if !attributes.isEmpty {
                styled.enumerateAttribute(.link, in: full, options: []) { value, run, _ in
                    if value != nil { styled.addAttributes(attributes, range: run) }
                }
            }
            result = styled
        }
        if text === _textStorage { _linkStyledText = result }
        return result
    }

    private func _linkStylingChanged() {
        _linkStyledText = nil
        if let manager = _textKit2?.manager {
            manager._viewLinkAttributes = linkTextAttributes
            _setNeedsDisplayText()
        } else {
            _layoutManager.invalidateLayout(forCharacterRange: NSRange(location: 0, length: _textStorage.length), actualCharacterRange: nil)
        }
    }

    // MARK: Links and attachments

    /// The link or attachment under a point in the content, if any.
    func _textItem(at point: CGPoint) -> UITextItem? {
        _layoutTextIfNeeded()
        guard let g = _characterIndex(at: point) else { return nil }
        let text = _displayText(for: _textStorage)
        return UITextItem._item(in: text, at: g)
    }

    /// The character drawn at a point in the content, if any.
    private func _characterIndex(at point: CGPoint) -> Int? {
        if _textKit2 != nil {
            let offset = _editor.closestOffset(to: point)
            // The closest caret is on either side of the character.
            for i in [offset, _editor.previousCharacter(before: offset)] where i < _editor.length {
                let range = NSRange(location: i, length: _editor.nextCharacter(after: i) - i)
                if _editor.selectionRects(for: range).contains(where: { $0.insetBy(dx: -4, dy: -2).contains(point) }) { return i }
            }
            return nil
        }
        let origin = _containerOrigin
        let p = CGPoint(x: point.x - origin.x, y: point.y - origin.y)
        let lm = _layoutManager
        guard lm.numberOfGlyphs > 0 else { return nil }
        let g = lm.glyphIndex(for: p, in: _textContainer)
        guard g < lm.numberOfGlyphs,
              lm.boundingRect(forGlyphRange: NSRange(location: g, length: 1), in: _textContainer).insetBy(dx: -4, dy: -2).contains(p)
        else { return nil }
        return g
    }

    /// A tap on a link or attachment: the delegate's `primaryActionFor` action if it gives one, else what its
    /// `shouldInteractWith` methods allow, else the default (links open with `UIApplication.open`).
    func _interact(with item: UITextItem) {
        let delegate = delegateAsTextView
        let defaultAction: UIAction
        switch item.content {
        case .link(let url):
            defaultAction = UIAction(title: "Open Link") { _ in UIApplication.shared.open(url) }
        default:
            defaultAction = UIAction { _ in }
        }
        if let delegate, let action = delegate.textView(self, primaryActionFor: item, defaultAction: defaultAction) {
            action.performWithSender(self, target: nil)
            return
        }
        if let delegate {
            var allowed: Bool?
            switch item.content {
            case .link(let url):
                allowed = _OptionalRequirement.probe {
                    delegate.textView(self, shouldInteractWith: url, in: item.range, interaction: .invokeDefaultAction)
                } ?? _OptionalRequirement.probe { delegate.textView(self, shouldInteractWith: url, in: item.range) }
            case .textAttachment(let attachment):
                allowed = _OptionalRequirement.probe {
                    delegate.textView(self, shouldInteractWith: attachment, in: item.range, interaction: .invokeDefaultAction)
                } ?? _OptionalRequirement.probe { delegate.textView(self, shouldInteractWith: attachment, in: item.range) }
            case .tag:
                allowed = nil
            }
            if allowed == false { return }
        }
        defaultAction.performWithSender(self, target: nil)
    }

    // MARK: Attachment views

    /// Makes the views of attachments with view providers before layout (their size is the view's).
    private func _prepareAttachmentViews() {
        var seen = Set<ObjectIdentifier>()
        var added = false
        let storage = _textStorage
        storage.enumerateAttribute(.attachment, in: NSRange(location: 0, length: storage.length), options: []) { value, range, _ in
            guard let attachment = value as? NSTextAttachment, attachment.allowsTextAttachmentView else { return }
            let id = ObjectIdentifier(attachment)
            guard seen.insert(id).inserted, _attachmentViews[id] == nil else { return }
            guard let provider = attachment.viewProvider(for: self, location: _TextKit2Location(range.location), textContainer: _textContainer)
            else { return }
            if provider.view == nil { provider.loadView() }
            guard provider.view != nil else { return }
            attachment._hostedProvider = provider
            _attachmentViews[id] = (attachment, provider)
            added = true
        }
        for (id, entry) in _attachmentViews where !seen.contains(id) {
            entry.provider.view?.removeFromSuperview()
            if entry.attachment._hostedProvider === entry.provider { entry.attachment._hostedProvider = nil }
            _attachmentViews[id] = nil
            added = true
        }
        if added {
            if let manager = _textKit2?.manager {
                manager.invalidateLayout(for: manager.documentRange)
            } else {
                _layoutManager.invalidateLayout(forCharacterRange: NSRange(location: 0, length: storage.length), actualCharacterRange: nil)
            }
        }
    }

    /// Puts each hosted view where its attachment was laid out (its first use); views whose attachment
    /// didn't fit hide.
    private func _placeAttachmentViews(_ block: _TextBlock) {
        guard !_attachmentViews.isEmpty else { return }
        var placed = Set<ObjectIdentifier>()
        let origin = _containerOrigin
        for a in block.attachments {
            let id = ObjectIdentifier(a.object)
            guard let entry = _attachmentViews[id], placed.insert(id).inserted, let view = entry.provider.view else { continue }
            if view.superview !== self { insertSubview(view, belowSubview: _editor.caretView) }
            view.frame = a.frame.offsetBy(dx: origin.x, dy: origin.y)
            view.isHidden = false
        }
        for (id, entry) in _attachmentViews where !placed.contains(id) { entry.provider.view?.isHidden = true }
    }

    private var _reusePolicies: [ObjectIdentifier: UITextAttachmentViewProviderReusePolicy] = [:]

    /// Kept: each attachment's view is made once and kept while the attachment is in the text.
    open func register(_ policy: UITextAttachmentViewProviderReusePolicy, forTextAttachmentViewProviderType viewProviderType: AnyClass) {
        _reusePolicies[ObjectIdentifier(viewProviderType)] = policy
    }

    // MARK: Find and replace (Text/UIFindInteraction.swift)

    private var _findInteraction: UIFindInteraction?
    /// Set while `replaceAll` edits, so each replacement doesn't search the text again.
    private var _isReplacingAll = false

    /// The find interaction, while `isFindInteractionEnabled`.
    open var findInteraction: UIFindInteraction? { _findInteraction }

    /// Turns on the find interaction: `findInteraction` makes the find navigator's sessions over the text.
    open var isFindInteractionEnabled: Bool {
        get { _findInteraction != nil }
        set {
            if newValue, _findInteraction == nil {
                let interaction = UIFindInteraction(sessionDelegate: self)
                _findInteraction = interaction
                addInteraction(interaction)
            } else if !newValue, let interaction = _findInteraction {
                interaction.dismissFindNavigator()
                removeInteraction(interaction)
                _findInteraction = nil
            }
        }
    }

    open func findInteraction(_ interaction: UIFindInteraction, sessionFor view: UIView) -> UIFindSession? {
        UITextSearchingFindSession(searchableObject: self)
    }

    /// The find navigator opened on the text view: subclasses can override it to follow the navigator.
    open func findInteraction(_ interaction: UIFindInteraction, didBegin session: UIFindSession) {}

    /// The find navigator closed.
    open func findInteraction(_ interaction: UIFindInteraction, didEnd session: UIFindSession) {}

    /// The text changed while a search shows: search again, as iOS does.
    private func _findTextDidChange() {
        guard !_isReplacingAll, let session = findInteraction?.activeFindSession as? UITextSearchingFindSession else { return }
        session.searchAgain()
    }

    @preconcurrency @MainActor public func performTextSearch(queryString: String, options: UITextSearchOptions, resultAggregator: UITextSearchAggregator<AnyHashable?>) {
        for r in options.ranges(of: queryString, in: _editor.string as NSString) {
            resultAggregator.foundRange(_TextRange(r), searchString: queryString, document: nil)
        }
        resultAggregator.finishedSearching()
    }

    @preconcurrency @MainActor public func compare(_ foundRange: UITextRange, toRange: UITextRange, document: AnyHashable??) -> ComparisonResult {
        compare(foundRange.start, to: toRange.start)
    }

    @preconcurrency @MainActor public func decorate(foundTextRange: UITextRange, document: AnyHashable??, usingStyle: UITextSearchFoundTextStyle) {
        let r = foundTextRange._nsRange
        if usingStyle == .normal { _foundTextStyles[r] = nil } else { _foundTextStyles[r] = usingStyle }
        _setNeedsDisplayText()
    }

    open func clearAllDecoratedFoundText() {
        _foundTextStyles.removeAll()
        _setNeedsDisplayText()
    }

    @preconcurrency @MainActor public func willHighlight(foundTextRange: UITextRange, document: AnyHashable??) {}

    @preconcurrency @MainActor public func scrollRangeToVisible(_ range: UITextRange, inDocument: AnyHashable??) {
        scrollRangeToVisible(range._nsRange)
    }

    open var supportsTextReplacement: Bool { isEditable }

    @preconcurrency @MainActor public func shouldReplace(foundTextRange: UITextRange, document: UITextView.DocumentIdentifier?, withText text: String) -> Bool {
        isEditable
    }

    /// Replaces a found range, asking the delegate as typing would.
    @preconcurrency @MainActor public func replace(foundTextRange: UITextRange, document: UITextView.DocumentIdentifier?, withText text: String) {
        guard isEditable else { return }
        let selection = _editor.selection
        guard _editor.replace(foundTextRange._nsRange, with: text) else { return }
        if !isFirstResponder { _editor.setSelection(selection, notify: false) }
    }

    /// Replaces every match, from the end so earlier ranges stay put.
    @preconcurrency @MainActor public func replaceAll(queryString: String, options: UITextSearchOptions, withText text: String) {
        guard isEditable else { return }
        _isReplacingAll = true
        defer { _isReplacingAll = false }
        for r in options.ranges(of: queryString, in: _editor.string as NSString).reversed() { _editor.replace(r, with: text) }
    }

    // MARK: Selection and state

    /// One range: the text view has a single selection.
    @preconcurrency @MainActor public var selectedRanges: [NSRange] {
        get { [selectedRange] }
        set { selectedRange = newValue.first ?? NSRange(location: 0, length: 0) }
    }

    private struct _InteractionState {
        var selectedRange: NSRange
        var contentOffset: CGPoint
    }

    /// The selection and scroll position, to restore later.
    open var interactionState: Any {
        get { _InteractionState(selectedRange: selectedRange, contentOffset: contentOffset) }
        set {
            guard let state = newValue as? _InteractionState else { return }
            selectedRange = state.selectedRange
            contentOffset = state.contentOffset
        }
    }

    // MARK: Writing Tools (not on Android) and formatting

    /// Writing Tools never runs on Android.
    open var isWritingToolsActive: Bool { false }
    open var subclassForWritingToolsCoordinator: AnyClass { UIWritingToolsCoordinator.self }
    open lazy var writingToolsCoordinator: UIWritingToolsCoordinator = UIWritingToolsCoordinator(delegate: nil)
    /// The formatting panel's configuration for this text view (Text/UITextFormatting.swift).
    open var textFormattingConfiguration: UITextFormattingViewController.Configuration?
    /// Never called: text with `.textHighlightStyle` isn't drawn with a highlight.
    open func drawTextHighlightBackground(for textRange: NSTextRange, origin: CGPoint) {}

    // MARK: NSTextViewportLayoutControllerDelegate (called on TextKit 2, for subclasses: the view draws its tiles itself)

    open func textViewportLayoutController(_ textViewportLayoutController: NSTextViewportLayoutController, configureRenderingSurfaceFor textLayoutFragment: NSTextLayoutFragment) {}
    open func textViewportLayoutControllerDidLayout(_ textViewportLayoutController: NSTextViewportLayoutController) {}
    open func textViewportLayoutControllerReceivedSetNeedsLayout(_ textViewportLayoutController: NSTextViewportLayoutController) {}
    open func textViewportLayoutControllerWillLayout(_ textViewportLayoutController: NSTextViewportLayoutController) {}
    /// The visible part of the text container.
    @discardableResult open func viewportBounds(for textViewportLayoutController: NSTextViewportLayoutController) -> CGRect {
        bounds.offsetBy(dx: -_containerOrigin.x, dy: -_containerOrigin.y)
    }

    // MARK: Paste, drag and drop (DragDrop/TextDragDrop.swift)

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
    // MARK: @generated stubs begin UITextView
    nonisolated public static let textDidBeginEditingNotification: NSNotification.Name = NSNotification.Name(rawValue: "UITextViewTextDidBeginEditingNotification")
    nonisolated public static let textDidChangeNotification: NSNotification.Name = NSNotification.Name(rawValue: "UITextViewTextDidChangeNotification")
    nonisolated public static let textDidEndEditingNotification: NSNotification.Name = NSNotification.Name(rawValue: "UITextViewTextDidEndEditingNotification")
    // MARK: @generated stubs end
}

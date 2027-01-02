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

/// Draws its text through TextEngine in `draw(_:)`, centred vertically like iOS.
@preconcurrency @MainActor open class UILabel: UIView, UIContentSizeCategoryAdjusting, UILetterformAwareAdjusting, _ContentSizeCategoryAdjustingView {
    private var _text: String?
    private var _attributedText: NSAttributedString?
    private var _font: UIFont = .systemFont(ofSize: 17)
    private var _textColor: UIColor = .label

    public override init(frame: CGRect) {
        super.init(frame: frame)
        _commonInit()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        _commonInit()
    }

    private func _commonInit() {
        super.isUserInteractionEnabled = false
        contentMode = .redraw
        isOpaque = false
    }

    // MARK: Content

    open var text: String? {
        get { _attributedText?.string ?? _text }
        set {
            // The same text again changes nothing, so it doesn't relayout the superview (a button sets its
            // title on every layout).
            if newValue == _text, _attributedText == nil { return }
            _text = newValue
            _attributedText = nil
            _textChanged()
        }
    }

    /// Text set through `text` comes back with the label's font, color and alignment applied.
    open var attributedText: NSAttributedString? {
        get {
            if let _attributedText { return _attributedText }
            guard let _text else { return nil }
            return NSAttributedString(string: _text, attributes: _defaultAttributes)
        }
        set {
            // A copy, as on iOS: changing a mutable string afterwards doesn't change the label, and other
            // threads may be reading the one it was given.
            let newValue = newValue?._ownImmutableCopy()
            _attributedText = newValue
            _text = newValue?.string
            // As on iOS, the label's font and text color become those at the start of the text.
            if let newValue, newValue.length > 0 {
                let attributes = newValue.attributes(at: 0, effectiveRange: nil)
                if let font = attributes[.font] as? UIFont { _font = font }
                if let color = attributes[.foregroundColor] as? UIColor { _textColor = color }
            }
            _textChanged()
        }
    }

    open var font: UIFont! {
        get { _font }
        set {
            _font = newValue ?? .systemFont(ofSize: 17)
            // As on iOS, attributed text takes the font throughout.
            _applyToAttributedText(.font, _font)
            _textChanged()
            _appearanceDidSet(.labelFont, \UILabel.font)
        }
    }

    open var textColor: UIColor! {
        get { _textColor }
        set {
            let c = newValue ?? .label
            if c != _textColor { _textColor = c; setNeedsDisplay() }
            // As on iOS, attributed text takes the color throughout.
            _applyToAttributedText(.foregroundColor, c)
            _appearanceDidSet(.labelTextColor, \UILabel.textColor)
        }
    }

    /// Sets an attribute over the whole attributed text, if the label has one.
    private func _applyToAttributedText(_ key: NSAttributedString.Key, _ value: Any) {
        guard let text = _attributedText, text.length > 0 else { return }
        let changed = NSMutableAttributedString(attributedString: text)
        changed.addAttribute(key, value: value, range: NSRange(location: 0, length: changed.length))
        _attributedText = changed
        setNeedsDisplay()
    }

    open var textAlignment: NSTextAlignment = .natural { didSet { setNeedsDisplay() } }
    open var lineBreakMode: NSLineBreakMode = .byTruncatingTail { didSet { _textChanged() } }
    open var lineBreakStrategy: NSParagraphStyle.LineBreakStrategy = .standard
    open var numberOfLines: Int = 1 { didSet { _textChanged() } }
    open var isEnabled = true { didSet { setNeedsDisplay() } }
    open var isHighlighted = false { didSet { setNeedsDisplay() } }
    open var highlightedTextColor: UIColor? {
        didSet {
            setNeedsDisplay()
            _appearanceDidSet(.labelHighlightedTextColor, \UILabel.highlightedTextColor)
        }
    }
    open var shadowColor: UIColor? {
        didSet {
            if shadowColor != oldValue { setNeedsDisplay() }
            _appearanceDidSet(.labelShadowColor, \UILabel.shadowColor)
        }
    }
    open var shadowOffset = CGSize(width: 0, height: -1) {
        didSet {
            setNeedsDisplay()
            _appearanceDidSet(.labelShadowOffset, \UILabel.shadowOffset)
        }
    }
    open var adjustsFontSizeToFitWidth = false { didSet { setNeedsDisplay() } }
    open var minimumScaleFactor: CGFloat = 0 { didSet { setNeedsDisplay() } }
    open var allowsDefaultTighteningForTruncation = false
    open var baselineAdjustment: UIBaselineAdjustment = .alignBaselines
    open var preferredMaxLayoutWidth: CGFloat = 0 { didSet { invalidateIntrinsicContentSize() } }
    /// With this on, a font from `preferredFont(forTextStyle:)` or `UIFontMetrics` follows the content size
    /// category: the label re-fonts itself (and relays out) when the category changes.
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
        // Attributed text keeps its own fonts: scale the ones that came from text styles or font metrics.
        if let attributed = _attributedText {
            let text = attributed._ownCopy()
            text.enumerateAttribute(.font, in: NSRange(location: 0, length: text.length), options: []) { value, range, _ in
                guard let font = value as? UIFont, let adjusted = font._adjusted(compatibleWith: traits),
                      adjusted != font else { return }
                text.addAttribute(.font, value: adjusted, range: range)
                changed = true
            }
            if changed { _attributedText = text }
        }
        guard changed else { return }
        _textChanged()
        // A control (a button's title) sizes itself from the label.
        if let control = superview as? UIControl {
            control.invalidateIntrinsicContentSize()
            control.setNeedsLayout()
        }
    }
    open var sizingRule: UILetterformAwareSizingRule = .typographic

    open override var isUserInteractionEnabled: Bool {
        get { super.isUserInteractionEnabled }
        set { super.isUserInteractionEnabled = newValue }
    }

    private func _textChanged() {
        invalidateIntrinsicContentSize()
        setNeedsDisplay()
    }

    private var _defaultAttributes: [NSAttributedString.Key: Any] {
        let style = NSMutableParagraphStyle()
        style.alignment = textAlignment
        style.lineBreakMode = lineBreakMode
        return [.font: _font, .foregroundColor: _textColor, .paragraphStyle: style]
    }

    /// What gets drawn: the attributed text with the label's state applied.
    private func _drawingText(fontScale: CGFloat = 1) -> NSAttributedString? {
        guard let base = attributedText, base.length > 0 else { return nil }
        let text = base._ownCopy()
        let full = NSRange(location: 0, length: text.length)
        var color: UIColor? = nil
        if isHighlighted, let highlightedTextColor { color = highlightedTextColor }
        if !isEnabled { color = (color ?? _textColor).withAlphaComponent(0.36) }
        if let color { text.addAttribute(.foregroundColor, value: color, range: full) }
        if let shadowColor {
            let shadow = NSShadow()
            shadow.shadowColor = shadowColor
            shadow.shadowOffset = shadowOffset
            text.addAttribute(.shadow, value: shadow, range: full)
        }
        if fontScale < 1 {
            text.enumerateAttribute(.font, in: full, options: []) { value, range, _ in
                let font = (value as? UIFont) ?? _font
                text.addAttribute(.font, value: font.withSize(font.pointSize * fontScale), range: range)
            }
        }
        return text
    }

    private func _layout(_ text: NSAttributedString, width: CGFloat, lines: Int) -> _TextBlock {
        _Text.layout(text, width: width, maximumLines: lines, defaultFont: _font, defaultColor: _textColor,
                     alignment: _attributedText == nil ? textAlignment : nil,
                     lineBreakMode: _attributedText == nil ? lineBreakMode : nil)
    }

    // MARK: Sizing

    /// The bounds iOS sizes a label in when nothing limits an axis: FLT_MAX, so a subclass's
    /// `textRect(forBounds:limitedToNumberOfLines:)` sees what it would see on iOS.
    static let _unbounded = CGFloat(Float.greatestFiniteMagnitude)

    /// As on iOS, the rect the text needs in `bounds`: as wide as its widest line (at most the bounds' width),
    /// and as tall as its lines; text taller than the bounds gets the bounds' height, centred on the text.
    open func textRect(forBounds bounds: CGRect, limitedToNumberOfLines numberOfLines: Int) -> CGRect {
        guard let text = _drawingText(), bounds.width > 0 else { return CGRect(origin: bounds.origin, size: .zero) }
        let width = bounds.width >= Self._unbounded / 2 ? CGFloat.infinity : bounds.width
        let block = _layout(text, width: width, lines: numberOfLines)
        let size = CGSize(width: min(ceil(block.size.width), bounds.width), height: ceil(block.size.height))
        guard size.height > bounds.height else { return CGRect(origin: bounds.origin, size: size) }
        return CGRect(x: bounds.minX, y: bounds.minY + (bounds.height - size.height) / 2,
                      width: size.width, height: bounds.height)
    }

    /// Sized through `textRect(forBounds:limitedToNumberOfLines:)`, as iOS does, so a subclass that pads its
    /// text there (and insets it in `drawText(in:)`) asks for the room it draws in.
    open override var intrinsicContentSize: CGSize {
        let width = numberOfLines != 1 && preferredMaxLayoutWidth > 0 ? preferredMaxLayoutWidth : Self._unbounded
        let rect = textRect(forBounds: CGRect(x: 0, y: 0, width: width, height: Self._unbounded), limitedToNumberOfLines: numberOfLines)
        return CGSize(width: ceil(max(0, rect.width)), height: ceil(max(0, rect.height)))
    }

    /// The text rect for `size`'s width (unbounded for a single line, as on iOS) and any height.
    open override func sizeThatFits(_ size: CGSize) -> CGSize {
        let width = numberOfLines == 1 || size.width <= 0 ? Self._unbounded : size.width
        let rect = textRect(forBounds: CGRect(x: 0, y: 0, width: width, height: Self._unbounded), limitedToNumberOfLines: numberOfLines)
        return CGSize(width: ceil(max(0, rect.width)), height: ceil(max(0, rect.height)))
    }

    // MARK: Drawing

    open override func draw(_ rect: CGRect) {
        drawText(in: bounds)
    }

    open func drawText(in rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let block = _drawnBlock(in: rect)
        guard block.lineCount > 0 else { return }
        let y = rect.minY + max(0, (rect.height - block.size.height) / 2)
        ctx.saveGState()
        ctx.clip(to: bounds)
        _Text.draw(block, at: CGPoint(x: rect.minX, y: y), in: ctx)
        ctx.restoreGState()
    }

    /// The lines `drawText(in:)` draws in `rect`: shrunk to fit its width if the label adjusts its font size,
    /// and, as on iOS, only the lines that fit its height, the last of them truncated.
    func _drawnBlock(in rect: CGRect) -> _TextBlock {
        guard var text = _drawingText() else { return .empty }
        var block = _layout(text, width: rect.width, lines: numberOfLines)
        if adjustsFontSizeToFitWidth, block.isTruncated || block.size.width > rect.width + 0.5 {
            // Shrink until it fits, down to the minimum scale.
            let natural = _layout(text, width: .infinity, lines: numberOfLines == 1 ? 1 : 0)
            var scale = max(minimumScaleFactor, min(1, rect.width / max(natural.size.width, 1)))
            for _ in 0..<8 {
                guard let scaled = _drawingText(fontScale: scale) else { break }
                text = scaled
                block = _layout(text, width: rect.width, lines: numberOfLines)
                if !block.isTruncated || scale <= minimumScaleFactor { break }
                scale = max(minimumScaleFactor, scale * 0.92)
            }
        }
        // Too short for its lines (a multi-line label its layout made shorter than its text): the lines that
        // fit, with an ellipsis on the last, rather than lines cut through. A point of slack keeps a line
        // whose descent rounds just past the bounds.
        if block.lineCount > 1, block.size.height > rect.height + 1 {
            for lines in stride(from: block.lineCount - 1, through: 1, by: -1) {
                let fewer = _layout(text, width: rect.width, lines: lines)
                if fewer.size.height <= rect.height + 1 || lines == 1 { block = fewer; break }
            }
        }
        return block
    }

    /// Kept: there are no vibrancy effects, so the label draws in its text color.
    open var preferredVibrancy: UILabelVibrancy = .none { didSet { _appearanceDidSet(.labelVibrancy, \UILabel.preferredVibrancy) } }
    /// Kept: truncated text has no expansion pop-up on Android (it's a pointer-hover feature).
    open var showsExpansionTextWhenTruncated = false

    // MARK: @generated stubs begin UILabel
    // MARK: @generated stubs end
}

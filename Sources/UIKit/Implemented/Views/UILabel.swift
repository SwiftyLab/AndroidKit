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
@MainActor open class UILabel: UIView, UIContentSizeCategoryAdjusting, UILetterformAwareAdjusting, _ContentSizeCategoryAdjustingView {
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
            _attributedText = newValue
            _text = newValue?.string
            _textChanged()
        }
    }

    open var font: UIFont! {
        get { _font }
        set {
            _font = newValue ?? .systemFont(ofSize: 17)
            _textChanged()
            _appearanceDidSet(.labelFont, \UILabel.font)
        }
    }

    open var textColor: UIColor! {
        get { _textColor }
        set {
            let c = newValue ?? .label
            if c != _textColor { _textColor = c; setNeedsDisplay() }
            _appearanceDidSet(.labelTextColor, \UILabel.textColor)
        }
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

    open func textRect(forBounds bounds: CGRect, limitedToNumberOfLines numberOfLines: Int) -> CGRect {
        guard let text = _drawingText() else { return CGRect(origin: bounds.origin, size: .zero) }
        let block = _layout(text, width: bounds.width, lines: numberOfLines)
        let size = CGSize(width: min(ceil(block.size.width), bounds.width), height: min(ceil(block.size.height), bounds.height))
        return CGRect(origin: bounds.origin, size: size)
    }

    open override var intrinsicContentSize: CGSize {
        guard let text = _drawingText() else { return CGSize(width: 0, height: 0) }
        let width: CGFloat = numberOfLines != 1 && preferredMaxLayoutWidth > 0 ? preferredMaxLayoutWidth : .infinity
        let block = _layout(text, width: width, lines: numberOfLines)
        return CGSize(width: ceil(block.size.width), height: ceil(block.size.height))
    }

    open override func sizeThatFits(_ size: CGSize) -> CGSize {
        guard let text = _drawingText() else { return .zero }
        let width: CGFloat = numberOfLines == 1 || size.width <= 0 ? .infinity : size.width
        let block = _layout(text, width: width, lines: numberOfLines)
        return CGSize(width: ceil(block.size.width), height: ceil(block.size.height))
    }

    // MARK: Drawing

    open override func draw(_ rect: CGRect) {
        drawText(in: bounds)
    }

    open func drawText(in rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext(), var text = _drawingText() else { return }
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
        let y = rect.minY + max(0, (rect.height - block.size.height) / 2)
        ctx.saveGState()
        ctx.clip(to: bounds)
        _Text.draw(block, at: CGPoint(x: rect.minX, y: y), in: ctx)
        ctx.restoreGState()
    }

    /// Kept: there are no vibrancy effects, so the label draws in its text color.
    open var preferredVibrancy: UILabelVibrancy = .none { didSet { _appearanceDidSet(.labelVibrancy, \UILabel.preferredVibrancy) } }
    /// Kept: truncated text has no expansion pop-up on Android (it's a pointer-hover feature).
    open var showsExpansionTextWhenTruncated = false

    // MARK: @generated stubs begin UILabel
    // MARK: @generated stubs end
}

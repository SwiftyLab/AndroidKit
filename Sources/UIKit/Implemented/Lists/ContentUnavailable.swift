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

// MARK: - UIContentUnavailableConfiguration

/// What to show where content is missing: an image, a title and secondary text, and up to two buttons,
/// centered over a background. `empty()` starts blank, `loading()` shows a spinner and `search()` the
/// no-results look (which `updated(for:)` fills in with the search text).
public struct UIContentUnavailableConfiguration: Hashable, Equatable, UIContentConfiguration {
    public enum Alignment: Sendable {
        case center
        case natural
    }

    enum _Kind: Hashable { case empty, loading, search }
    var _kind: _Kind = .empty

    public var image: UIImage?
    public var imageProperties = UIContentUnavailableConfiguration.ImageProperties()
    public var text: String?
    public var attributedText: NSAttributedString?
    public var textProperties = UIContentUnavailableConfiguration.TextProperties(font: .systemFont(ofSize: 20, weight: .semibold), color: .label)
    public var secondaryText: String?
    public var secondaryAttributedText: NSAttributedString?
    public var secondaryTextProperties = UIContentUnavailableConfiguration.TextProperties(font: .preferredFont(forTextStyle: .body), color: .secondaryLabel)
    var _button: UIButton.Configuration?
    var _secondaryButton: UIButton.Configuration?
    public var buttonProperties = UIContentUnavailableConfiguration.ButtonProperties()
    public var secondaryButtonProperties = UIContentUnavailableConfiguration.ButtonProperties()
    public var alignment: UIContentUnavailableConfiguration.Alignment = .center
    public var axesPreservingSuperviewLayoutMargins: UIAxis = [.horizontal, .vertical]
    public var directionalLayoutMargins = NSDirectionalEdgeInsets(top: 20, leading: 20, bottom: 20, trailing: 20)
    public var imageToTextPadding: CGFloat = 12
    public var textToSecondaryTextPadding: CGFloat = 6
    public var textToButtonPadding: CGFloat = 16
    public var buttonToSecondaryButtonPadding: CGFloat = 8
    public var background = UIBackgroundConfiguration.clear()

    init() {}

    /// The button's configuration (set it to show a button styled by it; `buttonProperties.primaryAction`
    /// alone shows a plain button).
    public var button: UIButton.Configuration {
        get { _button ?? .plain() }
        set { _button = newValue }
    }

    public var secondaryButton: UIButton.Configuration {
        get { _secondaryButton ?? .plain() }
        set { _secondaryButton = newValue }
    }

    public static func empty() -> UIContentUnavailableConfiguration { UIContentUnavailableConfiguration() }

    /// A spinner over "Loading…".
    public static func loading() -> UIContentUnavailableConfiguration {
        var c = UIContentUnavailableConfiguration()
        c._kind = .loading
        c.text = "Loading…"
        c.textProperties = TextProperties(font: .preferredFont(forTextStyle: .body), color: .secondaryLabel)
        return c
    }

    /// A magnifying glass over "No Results"; with search text (from the state) the text names it.
    public static func search() -> UIContentUnavailableConfiguration {
        var c = UIContentUnavailableConfiguration()
        c._kind = .search
        c.text = "No Results"
        return c
    }

    @preconcurrency @MainActor public func makeContentView() -> any UIView & UIContentView { UIContentUnavailableView(configuration: self) }

    public func updated(for state: any UIConfigurationState) -> UIContentUnavailableConfiguration {
        guard _kind == .search, let state = state as? UIContentUnavailableConfigurationState, let query = state.searchText, !query.isEmpty else { return self }
        var c = self
        c.text = "No Results for “\(query)”"
        if c.secondaryText == nil { c.secondaryText = "Check the spelling or try a new search." }
        return c
    }

    public static func == (a: UIContentUnavailableConfiguration, b: UIContentUnavailableConfiguration) -> Bool {
        a._kind == b._kind && a.image == b.image && a.imageProperties == b.imageProperties && a.text == b.text && NSAttributedString._equal(a.attributedText, b.attributedText)
            && a.textProperties == b.textProperties && a.secondaryText == b.secondaryText && NSAttributedString._equal(a.secondaryAttributedText, b.secondaryAttributedText)
            && a.secondaryTextProperties == b.secondaryTextProperties && a.buttonProperties == b.buttonProperties
            && a.secondaryButtonProperties == b.secondaryButtonProperties && a.alignment == b.alignment
            && a.directionalLayoutMargins == b.directionalLayoutMargins && a.imageToTextPadding == b.imageToTextPadding
            && a.textToSecondaryTextPadding == b.textToSecondaryTextPadding && a.textToButtonPadding == b.textToButtonPadding
            && a.buttonToSecondaryButtonPadding == b.buttonToSecondaryButtonPadding && a.background == b.background
            && a._button == b._button && a._secondaryButton == b._secondaryButton
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(_kind)
        hasher.combine(text)
        hasher.combine(secondaryText)
        hasher.combine(image)
    }

    public var description: String {
        "<UIContentUnavailableConfiguration: text \(text.map { "\"\($0)\"" } ?? "nil"), secondaryText \(secondaryText.map { "\"\($0)\"" } ?? "nil")>"
    }
    public var debugDescription: String { description }
    public var customMirror: Mirror {
        Mirror(self, children: ["image": image as Any, "text": text as Any, "secondaryText": secondaryText as Any, "alignment": alignment])
    }
}

extension UIContentUnavailableConfiguration {
    public struct ImageProperties: Hashable, Equatable {
        public var tintColor: UIColor?
        public var cornerRadius: CGFloat = 0
        public var maximumSize: CGSize = .zero
        public var preferredSymbolConfiguration: UIImage.SymbolConfiguration?
        public var accessibilityIgnoresInvertColors = false

        init() {}

        public static func == (a: ImageProperties, b: ImageProperties) -> Bool {
            a.tintColor == b.tintColor && a.cornerRadius == b.cornerRadius && a.maximumSize == b.maximumSize
                && a.accessibilityIgnoresInvertColors == b.accessibilityIgnoresInvertColors
        }
        public func hash(into hasher: inout Hasher) { hasher.combine(cornerRadius) }

        public var description: String { "<ImageProperties: tintColor \(tintColor.map { "\($0)" } ?? "nil"), maximumSize \(maximumSize)>" }
        public var debugDescription: String { description }
        public var customMirror: Mirror { Mirror(self, children: ["tintColor": tintColor as Any, "cornerRadius": cornerRadius, "maximumSize": maximumSize]) }
    }

    public struct TextProperties: Hashable, Equatable {
        public var font: UIFont
        public var color: UIColor
        public var lineBreakMode: NSLineBreakMode = .byTruncatingTail
        public var numberOfLines = 0
        public var adjustsFontSizeToFitWidth = false
        public var minimumScaleFactor: CGFloat = 0
        public var allowsDefaultTighteningForTruncation = true

        init(font: UIFont, color: UIColor) {
            self.font = font
            self.color = color
        }

        public var description: String { "<TextProperties: font \(font), color \(color), numberOfLines \(numberOfLines)>" }
        public var debugDescription: String { description }
        public var customMirror: Mirror { Mirror(self, children: ["font": font, "color": color, "numberOfLines": numberOfLines]) }

        @MainActor func _apply(to label: UILabel) {
            label.font = font
            label.textColor = color
            label.lineBreakMode = lineBreakMode
            label.numberOfLines = numberOfLines
            label.adjustsFontSizeToFitWidth = adjustsFontSizeToFitWidth
            label.minimumScaleFactor = minimumScaleFactor
        }
    }

    public struct ButtonProperties: Hashable, Equatable {
        public var primaryAction: UIAction?
        public var menu: UIMenu?
        public var isEnabled = true
        public var role: UIButton.Role = .normal

        init() {}

        public static func == (a: ButtonProperties, b: ButtonProperties) -> Bool {
            a.primaryAction === b.primaryAction && a.menu === b.menu && a.isEnabled == b.isEnabled && a.role == b.role
        }
        public func hash(into hasher: inout Hasher) { hasher.combine(isEnabled) }

        public var description: String { "<ButtonProperties: primaryAction \(primaryAction == nil ? "nil" : "set"), isEnabled \(isEnabled)>" }
        public var debugDescription: String { description }
        public var customMirror: Mirror { Mirror(self, children: ["primaryAction": primaryAction as Any, "isEnabled": isEnabled, "role": role]) }
    }
}

// MARK: - UIContentUnavailableConfigurationState

public struct UIContentUnavailableConfigurationState: Hashable, Equatable, UIConfigurationState {
    public var traitCollection: UITraitCollection
    /// The search text, for `search()` configurations.
    public var searchText: String?
    private var _custom: [UIConfigurationStateCustomKey: AnyHashable] = [:]

    public init(traitCollection: UITraitCollection) { self.traitCollection = traitCollection }

    public subscript(key: UIConfigurationStateCustomKey) -> AnyHashable? {
        get { _custom[key] }
        set { _custom[key] = newValue }
    }

    public var description: String { "<UIContentUnavailableConfigurationState: searchText \(searchText.map { "\"\($0)\"" } ?? "nil")>" }
    public var debugDescription: String { description }
    public var customMirror: Mirror { Mirror(self, children: ["traitCollection": traitCollection, "searchText": searchText as Any]) }
}

// MARK: - UIContentUnavailableView

/// Shows a `UIContentUnavailableConfiguration`: its parts stacked in the middle (or at the leading edge
/// with `.natural` alignment), scrolling when they don't fit.
@preconcurrency @MainActor open class UIContentUnavailableView: UIView, UIContentView {
    private var _configuration = UIContentUnavailableConfiguration.empty()
    private let _scrollView = UIScrollView()
    private let _imageView = UIImageView()
    private let _glyph = _UIContentUnavailableGlyphView()
    private let _textLabel = UILabel()
    private let _secondaryLabel = UILabel()
    private var _button: UIButton?
    private var _secondaryButtonView: UIButton?
    private var _backgroundView: _UIBackgroundConfigurationView?
    private var _buttonActions: [ObjectIdentifier: UIAction] = [:]

    public override init(frame: CGRect) {
        super.init(frame: frame)
        _setup()
    }

    public required init(coder: NSCoder) {
        super.init(coder: coder)!
        _setup()
    }

    @preconcurrency @MainActor public convenience init(configuration: UIContentUnavailableConfiguration) {
        self.init(frame: .zero)
        _apply(configuration)
    }

    private func _setup() {
        _scrollView.contentInsetAdjustmentBehavior = .never
        _scrollView.showsVerticalScrollIndicator = false
        _scrollView.backgroundColor = nil
        addSubview(_scrollView)
        for v in [_imageView, _glyph, _textLabel, _secondaryLabel] as [UIView] { _scrollView.addSubview(v) }
        _imageView.contentMode = .scaleAspectFit
        _apply(_configuration)
    }

    @preconcurrency @MainActor public var configuration: any UIContentConfiguration {
        get { _configuration }
        set {
            guard let config = newValue as? UIContentUnavailableConfiguration else {
                preconditionFailure("UIKit: UIContentUnavailableView takes a UIContentUnavailableConfiguration, not \(type(of: newValue))")
            }
            _apply(config)
        }
    }

    @preconcurrency @MainActor public func supports(_ configuration: any UIContentConfiguration) -> Bool { configuration is UIContentUnavailableConfiguration }

    open var isScrollEnabled = true { didSet { _scrollView.isScrollEnabled = isScrollEnabled } }

    private func _apply(_ c: UIContentUnavailableConfiguration) {
        _configuration = c
        let bg = _backgroundView ?? _UIBackgroundConfigurationView(configuration: c.background)
        if bg.superview == nil { insertSubview(bg, at: 0) }
        bg.apply(c.background)
        _backgroundView = bg

        _imageView.image = c.image
        _imageView.tintColor = c.imageProperties.tintColor ?? .secondaryLabel
        _imageView.layer.cornerRadius = c.imageProperties.cornerRadius
        _imageView.clipsToBounds = c.imageProperties.cornerRadius > 0
        _imageView.isHidden = c.image == nil
        _glyph.kind = c.image == nil ? c._kind : .empty
        _glyph.color = c.imageProperties.tintColor ?? .secondaryLabel
        _glyph.isHidden = c.image != nil || c._kind == .empty

        c.textProperties._apply(to: _textLabel)
        if let a = c.attributedText { _textLabel.attributedText = a } else { _textLabel.text = c.text }
        c.secondaryTextProperties._apply(to: _secondaryLabel)
        if let a = c.secondaryAttributedText { _secondaryLabel.attributedText = a } else { _secondaryLabel.text = c.secondaryText }
        let textAlignment: NSTextAlignment = c.alignment == .center ? .center : .natural
        _textLabel.textAlignment = textAlignment
        _secondaryLabel.textAlignment = textAlignment
        _textLabel.isHidden = (_textLabel.text ?? "").isEmpty && (_textLabel.attributedText?.length ?? 0) == 0
        _secondaryLabel.isHidden = (_secondaryLabel.text ?? "").isEmpty && (_secondaryLabel.attributedText?.length ?? 0) == 0

        _button = _updateButton(_button, c.buttonProperties, configuration: c._button, prominent: true)
        _secondaryButtonView = _updateButton(_secondaryButtonView, c.secondaryButtonProperties, configuration: c._secondaryButton, prominent: false)
        accessibilityElements = [_textLabel, _secondaryLabel, _button, _secondaryButtonView].compactMap { $0 }.filter { !$0.isHidden }
        setNeedsLayout()
    }

    /// A button when the app set its configuration (which styles and titles it) or gave it a primary
    /// action (which titles a plain button); none without either.
    private func _updateButton(_ existing: UIButton?, _ p: UIContentUnavailableConfiguration.ButtonProperties, configuration: UIButton.Configuration?,
                               prominent: Bool) -> UIButton? {
        let action = p.primaryAction
        guard action != nil || configuration != nil else {
            existing?.removeFromSuperview()
            return nil
        }
        let b = existing ?? UIButton(type: .system)
        if b.superview == nil { _scrollView.addSubview(b) }
        if var configuration {
            // Like `UIButton(configuration:primaryAction:)`: the action's title stands in for a missing one.
            if configuration.title == nil, configuration.attributedTitle == nil, let title = action?.title, !title.isEmpty { configuration.title = title }
            b.configuration = configuration
        } else {
            b.setTitle(action?.title, for: .normal)
            b.titleLabel?.font = .preferredFont(forTextStyle: prominent ? .headline : .body)
        }
        let key = ObjectIdentifier(b)
        if let old = _buttonActions[key], old !== action { b.removeAction(old, for: .touchUpInside) }
        if let action, _buttonActions[key] !== action { b.addAction(action, for: .touchUpInside) }
        _buttonActions[key] = action
        b.isEnabled = p.isEnabled
        if configuration == nil { b.tintColor = p.role == .destructive ? .systemRed : nil }
        return b
    }

    open override func layoutSubviews() {
        super.layoutSubviews()
        let b = bounds
        _backgroundView?.frame = b
        _scrollView.frame = b
        let c = _configuration
        let m = c.directionalLayoutMargins
        let width = max(0, b.width - m.leading - m.trailing)
        // The parts, top to bottom, with their paddings.
        var parts: [(view: UIView, size: CGSize, gapBefore: CGFloat)] = []
        func add(_ v: UIView, _ size: CGSize, _ gap: CGFloat) { parts.append((v, size, parts.isEmpty ? 0 : gap)) }
        if !_imageView.isHidden, let image = _imageView.image {
            var s = image.size
            let maxSize = c.imageProperties.maximumSize
            if maxSize.width > 0, s.width > maxSize.width { s = CGSize(width: maxSize.width, height: s.height * maxSize.width / s.width) }
            if maxSize.height > 0, s.height > maxSize.height { s = CGSize(width: s.width * maxSize.height / s.height, height: maxSize.height) }
            add(_imageView, s, 0)
        } else if !_glyph.isHidden {
            add(_glyph, CGSize(width: 44, height: 44), 0)
        }
        func fit(_ l: UILabel) -> CGSize {
            let s = l.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
            return CGSize(width: min(width, ceil(s.width)), height: ceil(s.height))
        }
        if !_textLabel.isHidden { add(_textLabel, fit(_textLabel), c.imageToTextPadding) }
        if !_secondaryLabel.isHidden { add(_secondaryLabel, fit(_secondaryLabel), _textLabel.isHidden ? c.imageToTextPadding : c.textToSecondaryTextPadding) }
        if let button = _button {
            let s = button.sizeThatFits(CGSize(width: width, height: 100))
            add(button, CGSize(width: min(width, ceil(s.width)), height: max(ceil(s.height), 44)), c.textToButtonPadding)
        }
        if let button = _secondaryButtonView {
            let s = button.sizeThatFits(CGSize(width: width, height: 100))
            add(button, CGSize(width: min(width, ceil(s.width)), height: max(ceil(s.height), 44)),
                _button == nil ? c.textToButtonPadding : c.buttonToSecondaryButtonPadding)
        }
        let total = parts.reduce(0) { $0 + $1.size.height + $1.gapBefore }
        let available = b.height - m.top - m.bottom
        var y = m.top + max(0, (available - total) / 2)
        let ltr = effectiveUserInterfaceLayoutDirection == .leftToRight
        for part in parts {
            y += part.gapBefore
            var x: CGFloat
            if c.alignment == .center { x = m.leading + (width - part.size.width) / 2 } else { x = ltr ? m.leading : b.width - m.trailing - part.size.width }
            if part.view is UILabel, c.alignment == .center {
                x = m.leading
                part.view.frame = CGRect(x: x, y: y, width: width, height: part.size.height)
            } else {
                part.view.frame = CGRect(x: x, y: y, width: part.size.width, height: part.size.height)
            }
            y += part.size.height
        }
        _scrollView.contentSize = CGSize(width: b.width, height: max(b.height, total + m.top + m.bottom))
    }

    open override func sizeThatFits(_ size: CGSize) -> CGSize { size }

    // MARK: @generated stubs begin UIContentUnavailableView
    // MARK: @generated stubs end
}

/// The drawn glyphs `loading()` (a spinner) and `search()` (a magnifying glass) show without an image.
@MainActor final class _UIContentUnavailableGlyphView: UIView {
    var kind: UIContentUnavailableConfiguration._Kind = .empty {
        didSet {
            guard kind != oldValue else { return }
            spinner.isHidden = kind != .loading
            spinner.isSpinning = kind == .loading
            setNeedsDisplay()
        }
    }
    var color: UIColor = .secondaryLabel { didSet { spinner.color = color; setNeedsDisplay() } }
    private let spinner = _UIRefreshSpinnerView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        backgroundColor = .clear
        contentMode = .redraw
        spinner.isHidden = true
        spinner.progress = 1
        addSubview(spinner)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) isn't supported") }

    override func layoutSubviews() {
        super.layoutSubviews()
        let s: CGFloat = 28
        spinner.frame = CGRect(x: (bounds.width - s) / 2, y: (bounds.height - s) / 2, width: s, height: s)
    }

    override func draw(_ rect: CGRect) {
        guard kind == .search, let ctx = UIGraphicsGetCurrentContext() else { return }
        let c = color.resolvedColor(with: traitCollection).cgColor
        let r = min(bounds.width, bounds.height) * 0.32
        let center = CGPoint(x: bounds.midX - r * 0.25, y: bounds.midY - r * 0.25)
        ctx.setStrokeColor(c)
        ctx.setLineWidth(4)
        ctx.setLineCap(.round)
        ctx.strokeEllipse(in: CGRect(x: center.x - r, y: center.y - r, width: 2 * r, height: 2 * r))
        let d = r * 0.7071
        ctx.move(to: CGPoint(x: center.x + d + 2, y: center.y + d + 2))
        ctx.addLine(to: CGPoint(x: center.x + d + r * 0.8, y: center.y + d + r * 0.8))
        ctx.strokePath()
    }
}

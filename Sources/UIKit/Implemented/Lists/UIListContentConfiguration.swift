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

// MARK: - UIListContentConfiguration

/// A list row's content: an image, a text and a secondary text with their styling, shown by
/// `UIListContentView` (a cell's `contentConfiguration`, or `defaultContentConfiguration()`).
public struct UIListContentConfiguration: Hashable, Equatable, UIContentConfiguration {
    public var image: UIImage?
    public var imageProperties = UIListContentConfiguration.ImageProperties()
    public var text: String?
    public var attributedText: NSAttributedString?
    public var textProperties = UIListContentConfiguration.TextProperties()
    public var secondaryText: String?
    public var secondaryAttributedText: NSAttributedString?
    public var secondaryTextProperties = UIListContentConfiguration.TextProperties(font: .preferredFont(forTextStyle: .subheadline), color: .secondaryLabel)
    public var axesPreservingSuperviewLayoutMargins: UIAxis = .horizontal
    public var directionalLayoutMargins = NSDirectionalEdgeInsets(top: 11, leading: 16, bottom: 11, trailing: 16)
    public var prefersSideBySideTextAndSecondaryText = false
    public var imageToTextPadding: CGFloat = 16
    public var textToSecondaryTextHorizontalPadding: CGFloat = 8
    public var textToSecondaryTextVerticalPadding: CGFloat = 3
    public var alpha: CGFloat = 1

    /// The style the configuration came from, which decides how `updated(for:)` changes it.
    enum _Style: Hashable { case cell, sidebarCell, header, footer }
    var _style: _Style = .cell

    init() {}

    // MARK: Styles

    public static func cell() -> UIListContentConfiguration { UIListContentConfiguration() }

    public static func subtitleCell() -> UIListContentConfiguration { UIListContentConfiguration() }

    public static func valueCell() -> UIListContentConfiguration {
        var c = UIListContentConfiguration()
        c.prefersSideBySideTextAndSecondaryText = true
        c.secondaryTextProperties = TextProperties(font: .preferredFont(forTextStyle: .body), color: .secondaryLabel)
        return c
    }

    /// Sidebar rows: shorter than table rows, with the image in the tint color; selected rows (on the
    /// tint-colored background) turn their text and image white.
    public static func sidebarCell() -> UIListContentConfiguration {
        var c = cell()
        c._style = .sidebarCell
        c.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16)
        c.imageToTextPadding = 12
        c.imageProperties.reservedLayoutSize = CGSize(width: 28, height: 0)
        c.secondaryTextProperties = TextProperties(font: .preferredFont(forTextStyle: .footnote), color: .secondaryLabel)
        return c
    }
    public static func sidebarSubtitleCell() -> UIListContentConfiguration { sidebarCell() }
    public static func accompaniedSidebarCell() -> UIListContentConfiguration { sidebarCell() }
    public static func accompaniedSidebarSubtitleCell() -> UIListContentConfiguration { sidebarCell() }

    private static func headerFooter(font: UIFont, color: UIColor, margins: NSDirectionalEdgeInsets) -> UIListContentConfiguration {
        var c = UIListContentConfiguration()
        c.textProperties = TextProperties(font: font, color: color)
        c.secondaryTextProperties = TextProperties(font: .preferredFont(forTextStyle: .footnote), color: .secondaryLabel)
        c.directionalLayoutMargins = margins
        return c
    }

    public static func plainHeader() -> UIListContentConfiguration {
        headerFooter(font: .systemFont(ofSize: 15, weight: .semibold), color: .label, margins: NSDirectionalEdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
    }

    public static func plainFooter() -> UIListContentConfiguration {
        headerFooter(font: .preferredFont(forTextStyle: .footnote), color: .secondaryLabel, margins: NSDirectionalEdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
    }

    public static func groupedHeader() -> UIListContentConfiguration {
        var c = headerFooter(font: .preferredFont(forTextStyle: .footnote), color: .secondaryLabel,
                             margins: NSDirectionalEdgeInsets(top: 16, leading: 16, bottom: 6, trailing: 16))
        c.textProperties.transform = .uppercase
        return c
    }

    public static func groupedFooter() -> UIListContentConfiguration {
        headerFooter(font: .preferredFont(forTextStyle: .footnote), color: .secondaryLabel, margins: NSDirectionalEdgeInsets(top: 6, leading: 16, bottom: 16, trailing: 16))
    }

    public static func header() -> UIListContentConfiguration { plainHeader() }
    public static func footer() -> UIListContentConfiguration { plainFooter() }
    public static func sidebarHeader() -> UIListContentConfiguration {
        var c = headerFooter(font: .systemFont(ofSize: 15, weight: .semibold), color: .secondaryLabel,
                             margins: NSDirectionalEdgeInsets(top: 12, leading: 16, bottom: 6, trailing: 16))
        c._style = .header
        return c
    }

    /// The default content for a list cell, header or footer in a list of `appearance`.
    static func _forList(_ appearance: UICollectionLayoutListConfiguration.Appearance?, role: _ListItemInfo.Role) -> UIListContentConfiguration {
        switch (role, appearance) {
        case (.cell, .sidebar?), (.cell, .sidebarPlain?): return sidebarCell()
        case (.cell, _): return cell()
        case (.header, .sidebar?), (.header, .sidebarPlain?): return sidebarHeader()
        case (.header, .grouped?), (.header, .insetGrouped?): return groupedHeader()
        case (.header, _): return plainHeader()
        case (.footer, .grouped?), (.footer, .insetGrouped?): return groupedFooter()
        case (.footer, _): return plainFooter()
        }
    }

    public static func prominentInsetGroupedHeader() -> UIListContentConfiguration {
        headerFooter(font: .systemFont(ofSize: 20, weight: .bold), color: .label, margins: NSDirectionalEdgeInsets(top: 16, leading: 16, bottom: 8, trailing: 16))
    }

    public static func extraProminentInsetGroupedHeader() -> UIListContentConfiguration {
        headerFooter(font: .systemFont(ofSize: 28, weight: .bold), color: .label, margins: NSDirectionalEdgeInsets(top: 16, leading: 16, bottom: 8, trailing: 16))
    }

    // MARK: UIContentConfiguration

    @MainActor public func makeContentView() -> any UIView & UIContentView { UIListContentView(configuration: self) }

    /// Selected and highlighted sidebar rows sit on the tint color, so their text and image turn white.
    public func updated(for state: any UIConfigurationState) -> UIListContentConfiguration {
        guard _style == .sidebarCell, let cell = state as? UICellConfigurationState,
              cell.isSelected || cell.isHighlighted, !cell.isEditing else { return self }
        var c = self
        c.textProperties.color = .white
        c.secondaryTextProperties.color = .white
        c.imageProperties.tintColor = .white
        return c
    }

    public var description: String {
        "<UIListContentConfiguration: text \(text.map { "\"\($0)\"" } ?? "nil"), secondaryText \(secondaryText.map { "\"\($0)\"" } ?? "nil"), image \(image.map { "\($0)" } ?? "nil")>"
    }
    public var debugDescription: String { description }
    public var customMirror: Mirror {
        Mirror(self, children: ["text": text as Any, "secondaryText": secondaryText as Any, "image": image as Any,
                                "directionalLayoutMargins": directionalLayoutMargins])
    }

    // MARK: Hashable

    public static func == (a: UIListContentConfiguration, b: UIListContentConfiguration) -> Bool {
        a.image == b.image && a.imageProperties == b.imageProperties && a.text == b.text && NSAttributedString._equal(a.attributedText, b.attributedText)
            && a.textProperties == b.textProperties && a.secondaryText == b.secondaryText
            && NSAttributedString._equal(a.secondaryAttributedText, b.secondaryAttributedText) && a.secondaryTextProperties == b.secondaryTextProperties
            && a.axesPreservingSuperviewLayoutMargins.rawValue == b.axesPreservingSuperviewLayoutMargins.rawValue
            && a.directionalLayoutMargins == b.directionalLayoutMargins
            && a.prefersSideBySideTextAndSecondaryText == b.prefersSideBySideTextAndSecondaryText
            && a.imageToTextPadding == b.imageToTextPadding && a.textToSecondaryTextHorizontalPadding == b.textToSecondaryTextHorizontalPadding
            && a.textToSecondaryTextVerticalPadding == b.textToSecondaryTextVerticalPadding && a.alpha == b.alpha && a._style == b._style
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(image)
        hasher.combine(text)
        hasher.combine(attributedText)
        hasher.combine(secondaryText)
        hasher.combine(secondaryAttributedText)
        hasher.combine(textProperties)
        hasher.combine(secondaryTextProperties)
        hasher.combine(imageProperties)
        hasher.combine(prefersSideBySideTextAndSecondaryText)
        hasher.combine(alpha)
    }
}

extension UIListContentConfiguration {
    public struct ImageProperties: Hashable, Equatable {
        public var tintColor: UIColor?
        public var cornerRadius: CGFloat = 0
        /// The largest size the image is shown at; zero means no limit.
        public var maximumSize: CGSize = .zero
        /// The space the image takes even when it's smaller; zero means its own size.
        public var reservedLayoutSize: CGSize = .zero
        public var strokeColor: UIColor?
        public var strokeWidth: CGFloat = 0
        public var accessibilityIgnoresInvertColors = false
        public var tintColorTransformer: UIConfigurationColorTransformer?
        public var strokeColorTransformer: UIConfigurationColorTransformer?
        public var preferredSymbolConfiguration: UIImage.SymbolConfiguration?

        public static var standardDimension: CGFloat { -CGFloat.greatestFiniteMagnitude }

        init() {}

        public func resolvedTintColor(for tintColor: UIColor) -> UIColor {
            let c = self.tintColor ?? tintColor
            return tintColorTransformer?(c) ?? c
        }
        public func resolvedStrokeColor(for tintColor: UIColor) -> UIColor {
            let c = strokeColor ?? tintColor
            return strokeColorTransformer?(c) ?? c
        }

        public var description: String { "<ImageProperties: tintColor \(tintColor.map { "\($0)" } ?? "nil"), cornerRadius \(cornerRadius), maximumSize \(maximumSize)>" }
        public var debugDescription: String { description }
        public var customMirror: Mirror {
            Mirror(self, children: ["tintColor": tintColor as Any, "cornerRadius": cornerRadius, "maximumSize": maximumSize, "reservedLayoutSize": reservedLayoutSize])
        }

        public static func == (a: ImageProperties, b: ImageProperties) -> Bool {
            a.tintColor == b.tintColor && a.cornerRadius == b.cornerRadius && a.maximumSize == b.maximumSize
                && a.reservedLayoutSize == b.reservedLayoutSize && a.strokeColor == b.strokeColor && a.strokeWidth == b.strokeWidth
                && a.accessibilityIgnoresInvertColors == b.accessibilityIgnoresInvertColors
        }

        public func hash(into hasher: inout Hasher) {
            hasher.combine(tintColor)
            hasher.combine(cornerRadius)
            hasher.combine(maximumSize.width)
            hasher.combine(maximumSize.height)
            hasher.combine(strokeColor)
        }
    }

    public struct TextProperties: Hashable, Equatable {
        public var font: UIFont = .preferredFont(forTextStyle: .body)
        public var color: UIColor = .label
        public var numberOfLines = 0
        public var lineBreakMode: NSLineBreakMode = .byTruncatingTail
        public var alignment: UIListContentConfiguration.TextProperties.TextAlignment = .natural
        public var transform: UIListContentConfiguration.TextProperties.TextTransform = .none
        public var adjustsFontSizeToFitWidth = false
        public var minimumScaleFactor: CGFloat = 0
        public var allowsDefaultTighteningForTruncation = true
        public var adjustsFontForContentSizeCategory = true
        public var showsExpansionTextWhenTruncated = false
        public var colorTransformer: UIConfigurationColorTransformer?

        init() {}

        init(font: UIFont, color: UIColor) {
            self.font = font
            self.color = color
        }

        public func resolvedColor() -> UIColor { colorTransformer?(color) ?? color }

        public static func == (a: TextProperties, b: TextProperties) -> Bool {
            a.font == b.font && a.color == b.color && a.numberOfLines == b.numberOfLines && a.lineBreakMode == b.lineBreakMode
                && a.alignment == b.alignment && a.transform == b.transform && a.adjustsFontSizeToFitWidth == b.adjustsFontSizeToFitWidth
                && a.minimumScaleFactor == b.minimumScaleFactor && a.allowsDefaultTighteningForTruncation == b.allowsDefaultTighteningForTruncation
                && a.adjustsFontForContentSizeCategory == b.adjustsFontForContentSizeCategory
                && a.showsExpansionTextWhenTruncated == b.showsExpansionTextWhenTruncated && (a.colorTransformer == nil) == (b.colorTransformer == nil)
        }

        public func hash(into hasher: inout Hasher) {
            hasher.combine(font)
            hasher.combine(color)
            hasher.combine(numberOfLines)
        }

        public var description: String { "<TextProperties: font \(font), color \(color), numberOfLines \(numberOfLines)>" }
        public var debugDescription: String { description }
        public var customMirror: Mirror {
            Mirror(self, children: ["font": font, "color": color, "numberOfLines": numberOfLines, "alignment": alignment])
        }

        /// The text as shown: with `transform` applied.
        func _transformed(_ text: String) -> String {
            switch transform {
            case .none: return text
            case .uppercase: return text.uppercased()
            case .lowercase: return text.lowercased()
            case .capitalized: return text.capitalized
            }
        }

        @MainActor func _apply(to label: UILabel) {
            label.font = font
            label.textColor = resolvedColor()
            label.numberOfLines = numberOfLines
            label.lineBreakMode = lineBreakMode
            label.adjustsFontSizeToFitWidth = adjustsFontSizeToFitWidth
            label.minimumScaleFactor = minimumScaleFactor
            label.adjustsFontForContentSizeCategory = adjustsFontForContentSizeCategory
            switch alignment {
            case .natural: label.textAlignment = .natural
            case .center: label.textAlignment = .center
            case .justified: label.textAlignment = .justified
            }
        }
    }
}

// MARK: - UIListContentView

/// Shows a `UIListContentConfiguration`: the image at the leading edge, then the text above the
/// secondary text, or beside it (`prefersSideBySideTextAndSecondaryText`, the value cell).
@MainActor open class UIListContentView: UIView, UIContentView {
    private var _configuration = UIListContentConfiguration()
    private let _imageView = UIImageView()
    private let _textLabel = UILabel()
    private let _secondaryLabel = UILabel()

    public override init(frame: CGRect) {
        super.init(frame: frame)
        _setup()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        _setup()
    }

    @MainActor public convenience init(configuration: UIListContentConfiguration) {
        self.init(frame: .zero)
        _apply(configuration)
    }

    private func _setup() {
        isUserInteractionEnabled = false
        addSubview(_imageView)
        addSubview(_textLabel)
        addSubview(_secondaryLabel)
        _apply(_configuration)
    }

    @MainActor public var configuration: any UIContentConfiguration {
        get { _configuration }
        set {
            guard let config = newValue as? UIListContentConfiguration else {
                preconditionFailure("UIKit: UIListContentView takes a UIListContentConfiguration, not \(type(of: newValue))")
            }
            _apply(config)
        }
    }

    @MainActor public func supports(_ configuration: any UIContentConfiguration) -> Bool { configuration is UIListContentConfiguration }

    private func _apply(_ config: UIListContentConfiguration) {
        _configuration = config
        config.textProperties._apply(to: _textLabel)
        if let attributed = config.attributedText { _textLabel.attributedText = attributed } else { _textLabel.text = config.text.map(config.textProperties._transformed) }
        config.secondaryTextProperties._apply(to: _secondaryLabel)
        if let attributed = config.secondaryAttributedText {
            _secondaryLabel.attributedText = attributed
        } else {
            _secondaryLabel.text = config.secondaryText.map(config.secondaryTextProperties._transformed)
        }
        if config.prefersSideBySideTextAndSecondaryText { _secondaryLabel.textAlignment = .right }
        _imageView.image = config.image
        _imageView.tintColor = config.imageProperties.tintColor.map { config.imageProperties.resolvedTintColor(for: $0) }
            ?? config.imageProperties.tintColorTransformer.map { $0(tintColor ?? .systemBlue) }
        _imageView.layer.borderWidth = config.imageProperties.strokeWidth
        _imageView.layer.borderColor = config.imageProperties.strokeWidth > 0
            ? config.imageProperties.resolvedStrokeColor(for: tintColor ?? .systemBlue).resolvedColor(with: traitCollection).cgColor : nil
        _imageView.layer.cornerRadius = config.imageProperties.cornerRadius
        _imageView.clipsToBounds = config.imageProperties.cornerRadius > 0
        _imageView.contentMode = .scaleAspectFit
        alpha = config.alpha
        setNeedsLayout()
    }

    private var _hasText: Bool { config(_textLabel) }
    private var _hasSecondary: Bool { config(_secondaryLabel) }
    private func config(_ l: UILabel) -> Bool { !(l.text ?? "").isEmpty || (l.attributedText?.length ?? 0) > 0 }

    private func _imageSize() -> CGSize {
        guard let image = _configuration.image else { return .zero }
        var s = image.size
        let maxSize = _configuration.imageProperties.maximumSize
        if maxSize.width > 0, s.width > maxSize.width { s = CGSize(width: maxSize.width, height: s.height * maxSize.width / s.width) }
        if maxSize.height > 0, s.height > maxSize.height { s = CGSize(width: s.width * maxSize.height / s.height, height: maxSize.height) }
        return s
    }

    /// Frames for the image and both labels in a view `width` wide; the height is what they need.
    private func _frames(width: CGFloat) -> (image: CGRect, text: CGRect, secondary: CGRect, height: CGFloat) {
        let c = _configuration
        let m = c.directionalLayoutMargins
        let leftToRight = effectiveUserInterfaceLayoutDirection == .leftToRight
        var x = m.leading
        let imageSize = _imageSize()
        let reserved = c.imageProperties.reservedLayoutSize
        let imageSlot = CGSize(width: max(imageSize.width, reserved.width > 0 ? reserved.width : 0),
                               height: max(imageSize.height, reserved.height > 0 ? reserved.height : 0))
        if imageSize != .zero { x += imageSlot.width + c.imageToTextPadding }
        let right = width - m.trailing
        let available = max(0, right - x)
        func fit(_ l: UILabel, _ w: CGFloat) -> CGSize {
            guard w > 0 else { return .zero }
            let s = l.sizeThatFits(CGSize(width: w, height: .greatestFiniteMagnitude))
            return CGSize(width: min(ceil(s.width), w), height: ceil(s.height))
        }
        var text = CGRect.zero, secondary = CGRect.zero
        var contentHeight: CGFloat
        if c.prefersSideBySideTextAndSecondaryText {
            let t = _hasText ? fit(_textLabel, available) : .zero
            let s = _hasSecondary ? fit(_secondaryLabel, max(0, available - t.width - c.textToSecondaryTextHorizontalPadding)) : .zero
            contentHeight = max(t.height, s.height, imageSlot.height)
            text = CGRect(x: x, y: m.top + (contentHeight - t.height) / 2, width: t.width, height: t.height)
            secondary = CGRect(x: right - s.width, y: m.top + (contentHeight - s.height) / 2, width: s.width, height: s.height)
        } else {
            let t = _hasText ? fit(_textLabel, available) : .zero
            let s = _hasSecondary ? fit(_secondaryLabel, available) : .zero
            let gap = t.height > 0 && s.height > 0 ? c.textToSecondaryTextVerticalPadding : 0
            let block = t.height + gap + s.height
            contentHeight = max(block, imageSlot.height)
            let top = m.top + (contentHeight - block) / 2
            text = CGRect(x: x, y: top, width: available, height: t.height)
            secondary = CGRect(x: x, y: top + t.height + gap, width: available, height: s.height)
        }
        let image = imageSize == .zero ? CGRect.zero
            : CGRect(x: m.leading + (imageSlot.width - imageSize.width) / 2, y: m.top + (contentHeight - imageSize.height) / 2,
                     width: imageSize.width, height: imageSize.height)
        var result = (image: image, text: text, secondary: secondary, height: m.top + contentHeight + m.bottom)
        if !leftToRight {
            func flip(_ r: CGRect) -> CGRect { r == .zero ? r : CGRect(x: width - r.maxX, y: r.minY, width: r.width, height: r.height) }
            result.image = flip(result.image)
            result.text = flip(result.text)
            result.secondary = flip(result.secondary)
        }
        return result
    }

    /// Where the text starts, for list cells' separators.
    func _textMinX() -> CGFloat {
        let f = _frames(width: bounds.width)
        return f.text == .zero ? _configuration.directionalLayoutMargins.leading : f.text.minX
    }

    open override func sizeThatFits(_ size: CGSize) -> CGSize {
        CGSize(width: size.width, height: ceil(_frames(width: size.width).height))
    }

    open override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: ceil(_frames(width: bounds.width > 0 ? bounds.width : 320).height))
    }

    open override func layoutSubviews() {
        super.layoutSubviews()
        let f = _frames(width: bounds.width)
        // Vertically centered when the view is taller than its content needs.
        let dy = max(0, (bounds.height - f.height) / 2)
        _imageView.frame = f.image.offsetBy(dx: 0, dy: dy).integral
        _textLabel.frame = f.text.offsetBy(dx: 0, dy: dy)
        _secondaryLabel.frame = f.secondary.offsetBy(dx: 0, dy: dy)
    }

    // MARK: Layout guides

    private var _guides: [Int: UILayoutGuide] = [:]

    /// A guide that follows one of the content's views, made the first time it's asked for.
    private func _guide(_ index: Int, identifier: String, for view: UIView) -> UILayoutGuide {
        if let g = _guides[index] { return g }
        let g = UILayoutGuide()
        g.identifier = identifier
        addLayoutGuide(g)
        NSLayoutConstraint.activate([
            g.leadingAnchor.constraint(equalTo: view.leadingAnchor), g.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            g.topAnchor.constraint(equalTo: view.topAnchor), g.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        _guides[index] = g
        return g
    }

    /// The image's frame, or nil without an image, as on iOS.
    open var imageLayoutGuide: UILayoutGuide? {
        _configuration.image == nil ? nil : _guide(0, identifier: "UIListContentView-imageLayoutGuide", for: _imageView)
    }

    open var textLayoutGuide: UILayoutGuide? {
        _configuration.text == nil && _configuration.attributedText == nil ? nil
            : _guide(1, identifier: "UIListContentView-textLayoutGuide", for: _textLabel)
    }

    open var secondaryTextLayoutGuide: UILayoutGuide? {
        _configuration.secondaryText == nil && _configuration.secondaryAttributedText == nil ? nil
            : _guide(2, identifier: "UIListContentView-secondaryTextLayoutGuide", for: _secondaryLabel)
    }

    // MARK: @generated stubs begin UIListContentView
    // MARK: @generated stubs end
}

// MARK: - UIContentView default

extension UIContentView {
    /// Whether the view can show `configuration` in place: by default, when it's the same type as its own.
    @MainActor public func supports(_ configuration: any UIContentConfiguration) -> Bool {
        type(of: configuration) == type(of: self.configuration)
    }
}

// MARK: - UICellConfigurationState

/// A cell's state for its configurations: its traits, and whether it's selected, highlighted and so on.
public struct UICellConfigurationState: Hashable, Equatable, UIConfigurationState {
    public var traitCollection: UITraitCollection
    public var isDisabled = false
    public var isHighlighted = false
    public var isSelected = false
    public var isFocused = false
    public var isPinned = false
    public var isEditing = false
    public var isExpanded = false
    public var isSwiped = false
    public var isReordering = false
    public var cellDragState: UICellConfigurationState.DragState = .none
    public var cellDropState: UICellConfigurationState.DropState = .none
    private var _custom: [UIConfigurationStateCustomKey: AnyHashable] = [:]

    public init(traitCollection: UITraitCollection) { self.traitCollection = traitCollection }

    public subscript(key: UIConfigurationStateCustomKey) -> AnyHashable? {
        get { _custom[key] }
        set { _custom[key] = newValue }
    }

    public var description: String {
        var flags: [String] = []
        if isSelected { flags.append("selected") }
        if isHighlighted { flags.append("highlighted") }
        if isDisabled { flags.append("disabled") }
        if isFocused { flags.append("focused") }
        if isEditing { flags.append("editing") }
        if isExpanded { flags.append("expanded") }
        if isSwiped { flags.append("swiped") }
        if isReordering { flags.append("reordering") }
        return "<UICellConfigurationState: \(flags.isEmpty ? "normal" : flags.joined(separator: ", "))>"
    }
    public var debugDescription: String { description }
    public var customMirror: Mirror {
        Mirror(self, children: ["isSelected": isSelected, "isHighlighted": isHighlighted, "isDisabled": isDisabled, "isEditing": isEditing,
                                "isExpanded": isExpanded, "isSwiped": isSwiped, "isReordering": isReordering])
    }
}

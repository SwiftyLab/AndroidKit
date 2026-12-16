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

extension UIButton {
    /// A button's content and look, iOS 15 style: a title and subtitle, an image placed on any side, a
    /// background, and the colors of one of the styles (plain, tinted, gray, filled, bordered…), which change
    /// with the button's state (highlighted, selected, disabled). See `UIButton+Configuration.swift` for how a
    /// button draws it.
    public struct Configuration: Hashable, Equatable {
        /// The style a factory made, which picks the colors.
        enum _Style: Hashable {
            case plain, tinted, gray, filled, borderless, bordered, borderedTinted, borderedProminent
            case glass, clearGlass, prominentGlass, prominentClearGlass

            /// Filled styles: white content on the tint.
            var isProminent: Bool { [.filled, .borderedProminent, .prominentGlass, .prominentClearGlass].contains(self) }
            var isGlass: Bool { [.glass, .clearGlass, .prominentGlass, .prominentClearGlass].contains(self) }
        }

        /// The button state `updated(for:)` resolved, which the colors follow.
        struct _State: Hashable {
            var isHighlighted = false
            var isSelected = false
            var isDisabled = false
            var role: UIButton.Role = .normal
        }

        var _style: _Style = .plain
        var _state: _State?

        // A title and its attributed form replace each other, as on iOS: setting `title` after
        // `attributedTitle` shows the new plain title, and `title` reads an attributed title's text.
        private var _title: String?
        private var _attributedTitle: AttributedString?
        private var _subtitle: String?
        private var _attributedSubtitle: AttributedString?

        public var title: String? {
            get { _attributedTitle.map { String($0.characters) } ?? _title }
            set { _title = newValue; _attributedTitle = nil }
        }
        public var attributedTitle: AttributedString? {
            get { _attributedTitle }
            set { _attributedTitle = newValue; _title = nil }
        }
        public var subtitle: String? {
            get { _attributedSubtitle.map { String($0.characters) } ?? _subtitle }
            set { _subtitle = newValue; _attributedSubtitle = nil }
        }
        public var attributedSubtitle: AttributedString? {
            get { _attributedSubtitle }
            set { _attributedSubtitle = newValue; _subtitle = nil }
        }
        public var image: UIImage?
        public var imagePlacement: NSDirectionalRectEdge = .leading
        public var imagePadding: CGFloat = 0
        public var imageReservation: CGFloat = 0
        public var titlePadding: CGFloat = 0
        public var titleAlignment: UIButton.Configuration.TitleAlignment = .automatic
        public var titleLineBreakMode: NSLineBreakMode = .byWordWrapping
        public var subtitleLineBreakMode: NSLineBreakMode = .byWordWrapping
        public var titleTextAttributesTransformer: UIConfigurationTextAttributesTransformer?
        public var subtitleTextAttributesTransformer: UIConfigurationTextAttributesTransformer?
        public var imageColorTransformer: UIConfigurationColorTransformer?
        public var preferredSymbolConfigurationForImage: UIImage.SymbolConfiguration?
        public var symbolContentTransition: UISymbolContentTransition?
        public var baseForegroundColor: UIColor?
        public var baseBackgroundColor: UIColor?
        /// No fill of its own (`backgroundColor` nil): the style's fill shows until one is set.
        public var background: UIBackgroundConfiguration = Self._styleBackground
        public var cornerStyle: UIButton.Configuration.CornerStyle = .dynamic
        public var buttonSize: UIButton.Configuration.Size = .medium
        public var macIdiomStyle: UIButton.Configuration.MacIdiomStyle = .automatic
        public var showsActivityIndicator = false
        public var activityIndicatorColorTransformer: UIConfigurationColorTransformer?
        public var indicator: UIButton.Configuration.Indicator = .automatic
        public var indicatorColorTransformer: UIConfigurationColorTransformer?
        public var automaticallyUpdateForSelection = true

        private var _contentInsets: NSDirectionalEdgeInsets?

        /// The space around the content. Until it's set, it follows `buttonSize`.
        public var contentInsets: NSDirectionalEdgeInsets {
            get { _contentInsets ?? Self._defaultInsets(for: buttonSize) }
            set { _contentInsets = newValue }
        }

        /// Goes back to the insets for the button size.
        public mutating func setDefaultContentInsets() { _contentInsets = nil }

        static func _defaultInsets(for size: Size) -> NSDirectionalEdgeInsets {
            switch size {
            case .large: return NSDirectionalEdgeInsets(top: 14, leading: 20, bottom: 14, trailing: 20)
            case .small: return NSDirectionalEdgeInsets(top: 5, leading: 10, bottom: 5, trailing: 10)
            case .mini: return NSDirectionalEdgeInsets(top: 3, leading: 8, bottom: 3, trailing: 8)
            default: return NSDirectionalEdgeInsets(top: 7, leading: 12, bottom: 7, trailing: 12)
            }
        }

        init(_style style: _Style) { _style = style }

        /// A clear background whose `backgroundColor` is nil, so the button's style picks the fill.
        static var _styleBackground: UIBackgroundConfiguration {
            var background = UIBackgroundConfiguration.clear()
            background.backgroundColor = nil
            return background
        }

        // MARK: Styles

        public static func plain() -> UIButton.Configuration { Configuration(_style: .plain) }
        public static func tinted() -> UIButton.Configuration { Configuration(_style: .tinted) }
        public static func gray() -> UIButton.Configuration { Configuration(_style: .gray) }
        public static func filled() -> UIButton.Configuration { Configuration(_style: .filled) }
        public static func borderless() -> UIButton.Configuration { Configuration(_style: .borderless) }
        public static func bordered() -> UIButton.Configuration { Configuration(_style: .bordered) }
        public static func borderedTinted() -> UIButton.Configuration { Configuration(_style: .borderedTinted) }
        public static func borderedProminent() -> UIButton.Configuration { Configuration(_style: .borderedProminent) }

        /// The Liquid Glass styles, drawn as translucent capsules (there's no glass material here).
        public static func glass() -> UIButton.Configuration { Configuration(_style: .glass) }
        public static func clearGlass() -> UIButton.Configuration { Configuration(_style: .clearGlass) }
        public static func prominentGlass() -> UIButton.Configuration { Configuration(_style: .prominentGlass) }
        public static func prominentClearGlass() -> UIButton.Configuration { Configuration(_style: .prominentClearGlass) }

        /// The configuration for the button's current state: its colors then follow the button's highlight,
        /// selection (if `automaticallyUpdateForSelection`), enabled state and role.
        @MainActor public func updated(for button: UIButton) -> UIButton.Configuration {
            var c = self
            c._state = _State(isHighlighted: button.isHighlighted,
                              isSelected: automaticallyUpdateForSelection && button.isSelected,
                              isDisabled: !button.isEnabled, role: button.role)
            return c
        }

        // MARK: Resolved look

        /// The fonts iOS uses for each button size.
        var _titleFont: UIFont {
            switch buttonSize {
            case .mini: return .preferredFont(forTextStyle: .footnote)
            case .small: return .preferredFont(forTextStyle: .subheadline)
            default: return .preferredFont(forTextStyle: .body)
            }
        }

        var _subtitleFont: UIFont {
            switch buttonSize {
            case .mini, .small: return .preferredFont(forTextStyle: .caption2)
            default: return .preferredFont(forTextStyle: .footnote)
            }
        }

        /// The title and subtitle color.
        @MainActor func _foregroundColor(tint: UIColor) -> UIColor {
            let state = _state ?? _State()
            if state.isDisabled { return .tertiaryLabel }
            let tint = state.role == .destructive ? UIColor.systemRed : tint
            var color: UIColor
            if let base = baseForegroundColor {
                color = base
            } else if _style.isProminent || (state.isSelected && !_style.isProminent && _style != .plain && _style != .borderless) {
                color = .white
            } else {
                color = tint
            }
            // Content without a fill behind it dims while pressed; a fill darkens instead.
            let hasFill = background.backgroundColor.map { $0._resolved._a > 0 } ?? (_baseFill(tint: tint) != nil)
            if state.isHighlighted && !_style.isProminent && !hasFill {
                color = color.withAlphaComponent(color._resolved._a * 0.5)
            }
            return color
        }

        /// The style's fill before state changes, or nil for none.
        private func _baseFill(tint: UIColor) -> UIColor? {
            if let base = baseBackgroundColor {
                switch _style {
                case .tinted, .borderedTinted: return base.withAlphaComponent(base._resolved._a * 0.15)
                case .plain, .borderless: return nil
                default: return base
                }
            }
            switch _style {
            case .plain, .borderless: return nil
            case .tinted, .borderedTinted: return UIColor(dynamicProvider: { traits in
                let t = tint.resolvedColor(with: traits)
                return t.withAlphaComponent(t._a * (traits.userInterfaceStyle == .dark ? 0.25 : 0.15))
            })
            case .gray, .bordered: return .tertiarySystemFill
            case .filled, .borderedProminent, .prominentGlass: return tint
            case .prominentClearGlass: return tint.withAlphaComponent(0.75)
            case .glass: return .secondarySystemFill
            case .clearGlass: return .quaternarySystemFill
            }
        }

        /// The background fill for the state, or nil for none.
        @MainActor func _backgroundFill(tint: UIColor) -> UIColor? {
            let state = _state ?? _State()
            let tint = state.role == .destructive ? UIColor.systemRed : tint
            if let explicit = background.backgroundColor {
                return background.backgroundColorTransformer?(explicit) ?? explicit
            }
            if state.isDisabled {
                return _baseFill(tint: tint) == nil ? nil : .tertiarySystemFill
            }
            var fill = _baseFill(tint: tint)
            if state.isSelected && !_style.isProminent {
                fill = _style == .plain || _style == .borderless
                    ? UIColor(dynamicProvider: { tint.resolvedColor(with: $0).withAlphaComponent(0.15) }) : tint
            }
            guard let base = fill else { return nil }
            var color = base
            if state.isHighlighted {
                // Pressed fills darken (or lighten in dark mode) a little.
                color = UIColor(dynamicProvider: { traits in
                    let c = base.resolvedColor(with: traits)
                    let toward: UIColor = traits.userInterfaceStyle == .dark ? .white : .black
                    let mixed = c._mixed(with: toward, fraction: c._a < 0.5 ? 0.08 : 0.18)
                    return mixed.withAlphaComponent(c._a < 0.5 ? min(1, c._a * 1.6) : c._a)
                })
            }
            return background.backgroundColorTransformer?(color) ?? color
        }

        /// The corner radius for a background `height` tall.
        func _cornerRadius(height: CGFloat) -> CGFloat {
            switch cornerStyle {
            case .fixed: return background.cornerRadius
            case .capsule: return height / 2
            case .small: return 6
            case .medium: return 8
            case .large: return 12
            default:
                if _style.isGlass { return height / 2 }
                switch buttonSize {
                case .mini: return 4
                case .small: return 6
                case .large: return 12
                default: return 8
                }
            }
        }

        // MARK: Equatable, Hashable

        public static func == (a: Configuration, b: Configuration) -> Bool {
            a._style == b._style && a._state == b._state && a.title == b.title && a.attributedTitle == b.attributedTitle
                && a.subtitle == b.subtitle && a.attributedSubtitle == b.attributedSubtitle && a.image == b.image
                && a.imagePlacement == b.imagePlacement && a.imagePadding == b.imagePadding && a.imageReservation == b.imageReservation
                && a.titlePadding == b.titlePadding && a.titleAlignment == b.titleAlignment
                && a.titleLineBreakMode == b.titleLineBreakMode && a.subtitleLineBreakMode == b.subtitleLineBreakMode
                && (a.titleTextAttributesTransformer == nil) == (b.titleTextAttributesTransformer == nil)
                && (a.subtitleTextAttributesTransformer == nil) == (b.subtitleTextAttributesTransformer == nil)
                && (a.imageColorTransformer == nil) == (b.imageColorTransformer == nil)
                && a.baseForegroundColor == b.baseForegroundColor && a.baseBackgroundColor == b.baseBackgroundColor
                && a.background == b.background && a.cornerStyle == b.cornerStyle && a.buttonSize == b.buttonSize
                && a.macIdiomStyle == b.macIdiomStyle && a.showsActivityIndicator == b.showsActivityIndicator
                && a.indicator == b.indicator && a.automaticallyUpdateForSelection == b.automaticallyUpdateForSelection
                && a.contentInsets == b.contentInsets
        }

        public func hash(into hasher: inout Hasher) {
            hasher.combine(_style)
            hasher.combine(title)
            hasher.combine(subtitle)
            hasher.combine(image)
            hasher.combine(showsActivityIndicator)
            hasher.combine(baseForegroundColor)
            hasher.combine(baseBackgroundColor)
        }

        // MARK: @generated stubs begin UIButton.Configuration
        // MARK: @generated stubs end
    }
}

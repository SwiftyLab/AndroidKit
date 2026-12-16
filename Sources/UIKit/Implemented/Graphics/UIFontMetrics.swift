import Foundation
import FoundationNetworking
import CoreGraphics
import QuartzCore
import UIKitFoundationShims
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport

/// Scales custom fonts and values for the content size category, as text styles scale. Every style scales
/// by the same factor here: the body size's ratio to Large's (see `UIContentSizeCategory._fontScale`).
open class UIFontMetrics: NSObject {
    let _textStyle: UIFont.TextStyle

    open class var `default`: UIFontMetrics { UIFontMetrics(forTextStyle: .body) }

    public init(forTextStyle textStyle: UIFont.TextStyle) {
        _textStyle = textStyle
        super.init()
    }

    public override init() {
        _textStyle = .body
        super.init()
    }

    /// The category the scaling uses: the trait collection's, else the current traits'.
    static func _category(_ traitCollection: UITraitCollection?) -> UIContentSizeCategory {
        let category = traitCollection?.preferredContentSizeCategory ?? .unspecified
        return category == .unspecified ? UITraitCollection.current.preferredContentSizeCategory : category
    }

    @discardableResult open func scaledFont(for font: UIFont) -> UIFont {
        scaledFont(for: font, maximumPointSize: 0, compatibleWith: nil)
    }

    @discardableResult open func scaledFont(for font: UIFont, compatibleWith traitCollection: UITraitCollection?) -> UIFont {
        scaledFont(for: font, maximumPointSize: 0, compatibleWith: traitCollection)
    }

    @discardableResult open func scaledFont(for font: UIFont, maximumPointSize: CGFloat) -> UIFont {
        scaledFont(for: font, maximumPointSize: maximumPointSize, compatibleWith: nil)
    }

    /// `font` at its size times the category's scale, capped at `maximumPointSize` (0 for no cap). The result
    /// remembers its base, so labels that adjust for the content size category can scale it again.
    @discardableResult open func scaledFont(for font: UIFont, maximumPointSize: CGFloat, compatibleWith traitCollection: UITraitCollection?) -> UIFont {
        // A font that is already scaled scales from its base, so scaling twice doesn't compound.
        let base = font._scaling?.base ?? font.pointSize
        var size = base * Self._category(traitCollection)._fontScale
        if maximumPointSize > 0 { size = min(size, maximumPointSize) }
        let scaled = font.withSize(size)
        scaled._scaling = (_textStyle, base, maximumPointSize)
        return scaled
    }

    @discardableResult open func scaledValue(for value: CGFloat) -> CGFloat {
        scaledValue(for: value, compatibleWith: nil)
    }

    @discardableResult open func scaledValue(for value: CGFloat, compatibleWith traitCollection: UITraitCollection?) -> CGFloat {
        value * Self._category(traitCollection)._fontScale
    }

    // MARK: @generated stubs begin UIFontMetrics
    // MARK: @generated stubs end
}

extension UIFont {
    /// The font for `traitCollection`'s content size category, when this one came from
    /// `preferredFont(forTextStyle:)` or `UIFontMetrics.scaledFont(for:)`; nil for fixed-size fonts.
    func _adjusted(compatibleWith traitCollection: UITraitCollection?) -> UIFont? {
        if let style = _textStyle {
            return UIFont.preferredFont(forTextStyle: style, compatibleWith: traitCollection)
        }
        if let scaling = _scaling {
            return UIFontMetrics(forTextStyle: scaling.style)
                .scaledFont(for: self, maximumPointSize: scaling.maximum, compatibleWith: traitCollection)
        }
        return nil
    }
}

extension NSMutableAttributedString {
    /// Replaces the fonts that came from text styles or font metrics with those for `traitCollection`'s
    /// content size category; returns whether any changed.
    @MainActor func _adjustFontsForContentSizeCategory(compatibleWith traitCollection: UITraitCollection?) -> Bool {
        var changed = false
        enumerateAttribute(.font, in: NSRange(location: 0, length: length), options: []) { value, range, _ in
            guard let font = value as? UIFont, let adjusted = font._adjusted(compatibleWith: traitCollection),
                  adjusted != font else { return }
            addAttribute(.font, value: adjusted, range: range)
            changed = true
        }
        return changed
    }
}

extension Dictionary where Key == NSAttributedString.Key, Value == Any {
    /// These attributes with the font for `traitCollection`'s content size category, if it adjusts.
    @MainActor func _adjustingFont(compatibleWith traitCollection: UITraitCollection?) -> [NSAttributedString.Key: Any]? {
        guard let font = self[.font] as? UIFont, let adjusted = font._adjusted(compatibleWith: traitCollection),
              adjusted != font else { return nil }
        var copy = self
        copy[.font] = adjusted
        return copy
    }
}

/// Views whose `adjustsFontForContentSizeCategory` is on (`UILabel`, and text fields and text views as they
/// come), updated when the content size category changes, before `UIContentSizeCategory.didChangeNotification`.
@MainActor protocol _ContentSizeCategoryAdjustingView: AnyObject {
    func _adjustFontForContentSizeCategory()
}

@MainActor enum _ContentSizeCategoryAdjusters {
    private struct Weak { weak var view: _ContentSizeCategoryAdjustingView? }
    private static var views: [ObjectIdentifier: Weak] = [:]

    static func add(_ view: _ContentSizeCategoryAdjustingView) {
        views[ObjectIdentifier(view)] = Weak(view: view)
    }

    static func remove(_ view: _ContentSizeCategoryAdjustingView) {
        views[ObjectIdentifier(view)] = nil
    }

    /// Re-fonts every adjusting view (and forgets the ones that are gone).
    static func update() {
        views = views.filter { $0.value.view != nil }
        for entry in views.values { entry.view?._adjustFontForContentSizeCategory() }
    }
}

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

// MARK: - UIConfigurationColorTransformer

/// A function from one color to another, which configurations apply to their resolved colors (a list
/// cell's background, a button's foreground for its state). Shared by lists and button configurations.
public struct UIConfigurationColorTransformer {
    public let transform: (UIColor) -> UIColor

    public init(_ transform: @escaping (UIColor) -> UIColor) { self.transform = transform }

    public func callAsFunction(_ input: UIColor) -> UIColor { transform(input) }

    /// The color's luminance as a gray, with its alpha.
    public static var grayscale: UIConfigurationColorTransformer {
        UIConfigurationColorTransformer { color in
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            guard color.getRed(&r, green: &g, blue: &b, alpha: &a) else { return color }
            return UIColor(white: 0.299 * r + 0.587 * g + 0.114 * b, alpha: a)
        }
    }

    /// The color as iOS's monochrome tint shows it: a gray of its luminance.
    public static var monochromeTint: UIConfigurationColorTransformer { grayscale }
    public static var preferredTint: UIConfigurationColorTransformer { UIConfigurationColorTransformer { $0 } }
}

// MARK: - UIShadowProperties

public struct UIShadowProperties: Hashable, Equatable {
    public var color: UIColor = .black
    public var offset: CGSize = .zero
    public var opacity: CGFloat = 0
    public var path: UIBezierPath?
    public var radius: CGFloat = 3

    init() {}

    public static func == (a: UIShadowProperties, b: UIShadowProperties) -> Bool {
        a.color == b.color && a.offset == b.offset && a.opacity == b.opacity && a.path === b.path && a.radius == b.radius
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(color)
        hasher.combine(opacity)
        hasher.combine(radius)
    }

    public var description: String { "<UIShadowProperties: color \(color), opacity \(opacity), radius \(radius), offset \(offset)>" }
    public var debugDescription: String { description }
    public var customMirror: Mirror { Mirror(self, children: ["color": color, "offset": offset, "opacity": opacity, "radius": radius]) }
}

// MARK: - UIBackgroundConfiguration

/// A cell's (or header's) background: a color, image or custom view, with corners, a stroke and a
/// shadow. The list styles change with the cell's state (`updated(for:)`): selected and highlighted cells
/// turn gray, and selected sidebar cells take the tint color.
public struct UIBackgroundConfiguration: Hashable, Equatable {
    enum _Style: Hashable {
        case plain, listPlainCell, listGroupedCell, listSidebarCell, listAccompaniedSidebarCell
        case listPlainHeaderFooter, listGroupedHeaderFooter, listSidebarHeader
        /// The list environment's cell, header or footer, resolved from the cell's list appearance.
        case listCell, listHeader, listFooter
    }

    var _style: _Style = .plain
    /// The corners of sidebar cells, until the app or the theme has others.
    static let _sidebarCornerRadius: CGFloat = 10

    /// The fill; nil means the view's tint color.
    public var backgroundColor: UIColor?
    public var backgroundColorTransformer: UIConfigurationColorTransformer?
    public var backgroundInsets = NSDirectionalEdgeInsets.zero
    public var cornerRadius: CGFloat = 0
    public var customView: UIView?
    public var edgesAddingLayoutMarginsToBackgroundInsets: NSDirectionalRectEdge = []
    public var image: UIImage?
    public var imageContentMode: UIView.ContentMode = .scaleToFill
    public var shadowProperties = UIShadowProperties()
    /// The stroke's color; nil means the view's tint color.
    public var strokeColor: UIColor?
    public var strokeColorTransformer: UIConfigurationColorTransformer?
    public var strokeOutset: CGFloat = 0
    public var strokeWidth: CGFloat = 0
    /// Kept, but not drawn: there are no blur effects.
    public var visualEffect: UIVisualEffect?

    init(_style style: _Style, backgroundColor: UIColor?) {
        _style = style
        self.backgroundColor = backgroundColor
        if style == .listSidebarCell || style == .listAccompaniedSidebarCell { cornerRadius = Self._sidebarCornerRadius }
    }

    public static func clear() -> UIBackgroundConfiguration { UIBackgroundConfiguration(_style: .plain, backgroundColor: .clear) }
    public static func listPlainCell() -> UIBackgroundConfiguration { UIBackgroundConfiguration(_style: .listPlainCell, backgroundColor: .systemBackground) }
    public static func listGroupedCell() -> UIBackgroundConfiguration {
        UIBackgroundConfiguration(_style: .listGroupedCell, backgroundColor: .secondarySystemGroupedBackground)
    }
    public static func listSidebarCell() -> UIBackgroundConfiguration { UIBackgroundConfiguration(_style: .listSidebarCell, backgroundColor: .clear) }
    public static func listAccompaniedSidebarCell() -> UIBackgroundConfiguration {
        UIBackgroundConfiguration(_style: .listAccompaniedSidebarCell, backgroundColor: .clear)
    }
    public static func listPlainHeaderFooter() -> UIBackgroundConfiguration {
        UIBackgroundConfiguration(_style: .listPlainHeaderFooter, backgroundColor: .systemBackground)
    }
    public static func listGroupedHeaderFooter() -> UIBackgroundConfiguration { UIBackgroundConfiguration(_style: .listGroupedHeaderFooter, backgroundColor: .clear) }
    public static func listSidebarHeader() -> UIBackgroundConfiguration { UIBackgroundConfiguration(_style: .listSidebarHeader, backgroundColor: .clear) }
    public static func listCell() -> UIBackgroundConfiguration { UIBackgroundConfiguration(_style: .listCell, backgroundColor: .systemBackground) }
    public static func listHeader() -> UIBackgroundConfiguration { UIBackgroundConfiguration(_style: .listHeader, backgroundColor: .clear) }
    public static func listFooter() -> UIBackgroundConfiguration { UIBackgroundConfiguration(_style: .listFooter, backgroundColor: .clear) }

    /// The list style a cell gets for its list appearance.
    static func _forList(_ appearance: UICollectionLayoutListConfiguration.Appearance?, role: _ListItemInfo.Role) -> UIBackgroundConfiguration {
        switch (appearance, role) {
        case (.plain?, .cell), (nil, .cell): return .listPlainCell()
        case (.grouped?, .cell), (.insetGrouped?, .cell): return .listGroupedCell()
        case (.sidebar?, .cell), (.sidebarPlain?, .cell): return .listSidebarCell()
        case (.plain?, _), (nil, _): return .listPlainHeaderFooter()
        case (.sidebar?, .header), (.sidebarPlain?, .header): return .listSidebarHeader()
        default: return .listGroupedHeaderFooter()
        }
    }

    /// The resolved environment-dependent style (`listCell()` and friends) for a list appearance.
    private func _resolvingEnvironment(_ state: any UIConfigurationState) -> UIBackgroundConfiguration {
        let role: _ListItemInfo.Role
        switch _style {
        case .listCell: role = .cell
        case .listHeader: role = .header
        case .listFooter: role = .footer
        default: return self
        }
        let appearance = state[_listAppearanceStateKey].flatMap { $0.base as? UICollectionLayoutListConfiguration.Appearance }
        var resolved = UIBackgroundConfiguration._forList(appearance, role: role)
        resolved.customView = customView
        resolved.image = image
        resolved.imageContentMode = imageContentMode
        resolved.backgroundInsets = backgroundInsets
        resolved.strokeColor = strokeColor
        resolved.strokeWidth = strokeWidth
        resolved.strokeOutset = strokeOutset
        resolved.shadowProperties = shadowProperties
        return resolved
    }

    public func updated(for state: any UIConfigurationState) -> UIBackgroundConfiguration {
        var c = _resolvingEnvironment(state)
        guard let cell = state as? UICellConfigurationState else { return c }
        let look = _ListLook.of(cell.traitCollection.theme)
        if look.style.selection != nil { return c._updated(for: cell, in: look) }
        let pressed = cell.isHighlighted || cell.isSelected
        switch c._style {
        case .listPlainCell, .listGroupedCell:
            if cell.isEditing && cell.isSelected { c.backgroundColor = UIColor.tintColor.withAlphaComponent(0.12) }
            else if pressed { c.backgroundColor = .systemGray4 }
            if cell.cellDropState == .targeted { c.backgroundColor = nil }
        case .listSidebarCell, .listAccompaniedSidebarCell:
            if cell.isSelected { c.backgroundColor = nil } else if cell.isHighlighted { c.backgroundColor = .systemGray4 }
        default:
            break
        }
        return c
    }

    /// Whether a theme's colors for the states of rows show in it.
    var _isListBackground: Bool {
        switch _style {
        case .listPlainCell, .listGroupedCell, .listSidebarCell, .listAccompaniedSidebarCell: return true
        default: return false
        }
    }

    /// The states of rows in themes with colors for them.
    private func _updated(for cell: UICellConfigurationState, in look: _ListLook) -> UIBackgroundConfiguration {
        var c = self
        let isSidebar = _style == .listSidebarCell || _style == .listAccompaniedSidebarCell
        guard _isListBackground else { return c }
        if isSidebar, look.style.sidebar != nil, cornerRadius == Self._sidebarCornerRadius { c.cornerRadius = look.sidebarRadius }
        if cell.cellDropState == .targeted { c.backgroundColor = nil; return c }
        if let color = look.background(for: cell, over: backgroundColor, selected: isSidebar ? look.style.sidebar?.selection.dynamic : nil) { c.backgroundColor = color }
        return c
    }

    public func resolvedBackgroundColor(for tintColor: UIColor) -> UIColor {
        let color = backgroundColor ?? tintColor
        return backgroundColorTransformer.map { $0(color) } ?? color
    }

    public func resolvedStrokeColor(for tintColor: UIColor) -> UIColor {
        let color = strokeColor ?? tintColor
        return strokeColorTransformer.map { $0(color) } ?? color
    }

    // MARK: Hashable

    public static func == (a: UIBackgroundConfiguration, b: UIBackgroundConfiguration) -> Bool {
        a._style == b._style && a.backgroundColor == b.backgroundColor && a.backgroundInsets == b.backgroundInsets && a.cornerRadius == b.cornerRadius
            && a.customView === b.customView && a.edgesAddingLayoutMarginsToBackgroundInsets == b.edgesAddingLayoutMarginsToBackgroundInsets
            && a.image == b.image && a.imageContentMode == b.imageContentMode && a.shadowProperties == b.shadowProperties
            && a.strokeColor == b.strokeColor && a.strokeOutset == b.strokeOutset && a.strokeWidth == b.strokeWidth
            && (a.backgroundColorTransformer == nil) == (b.backgroundColorTransformer == nil)
            && (a.strokeColorTransformer == nil) == (b.strokeColorTransformer == nil)
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(_style)
        hasher.combine(backgroundColor)
        hasher.combine(cornerRadius)
        hasher.combine(strokeWidth)
        hasher.combine(image)
    }

    public var description: String {
        "<UIBackgroundConfiguration: \(_style), color \(backgroundColor.map { "\($0)" } ?? "tint"), cornerRadius \(cornerRadius)>"
    }
    public var debugDescription: String { description }
    public var customMirror: Mirror {
        Mirror(self, children: ["backgroundColor": backgroundColor as Any, "cornerRadius": cornerRadius, "strokeWidth": strokeWidth,
                                "customView": customView as Any, "image": image as Any])
    }
}

/// The custom state key cells put their list appearance under, for environment-dependent configurations.
let _listAppearanceStateKey = UIConfigurationStateCustomKey("com.soumyamahunt.androidkit.listAppearance")

// MARK: - The view that shows a background configuration

/// Draws a `UIBackgroundConfiguration`: the fill and shadow on itself, the image and custom view in a
/// clipping container, and the stroke on top.
@MainActor final class _UIBackgroundConfigurationView: UIView {
    private let _clip = UIView()
    private let _imageView = UIImageView()
    private let _stroke = UIView()
    private(set) var configuration: UIBackgroundConfiguration

    init(configuration: UIBackgroundConfiguration) {
        self.configuration = configuration
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        _clip.clipsToBounds = true
        _clip.isUserInteractionEnabled = false
        addSubview(_clip)
        _imageView.isUserInteractionEnabled = false
        _stroke.isUserInteractionEnabled = false
        _stroke.backgroundColor = .clear
        addSubview(_stroke)
        apply(configuration)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) isn't supported") }

    func apply(_ config: UIBackgroundConfiguration) {
        let oldCustom = configuration.customView
        configuration = config
        if oldCustom !== config.customView { oldCustom?.removeFromSuperview() }
        if let v = config.customView, v.superview !== _clip { _clip.addSubview(v) }
        if config.image != nil {
            if _imageView.superview !== _clip { _clip.insertSubview(_imageView, at: 0) }
            _imageView.image = config.image
            _imageView.contentMode = config.imageContentMode
        } else {
            _imageView.removeFromSuperview()
        }
        _applyColors()
        let shadow = config.shadowProperties
        layer.shadowOpacity = Float(shadow.opacity)
        if shadow.opacity > 0 {
            layer.shadowColor = shadow.color.resolvedColor(with: traitCollection).cgColor
            layer.shadowRadius = shadow.radius
            layer.shadowOffset = shadow.offset
        }
        _applyCorners()
        _stroke.layer.borderWidth = config.strokeWidth
        _stroke.layer.cornerRadius = config.cornerRadius + config.strokeOutset
        setNeedsLayout()
    }

    /// The rounding an inset-grouped list section gives its first and last cells, used when the
    /// configuration has no corner radius of its own. Applied to the layers rather than by clipping the
    /// cell, so only the masked corners round.
    var _listCorners: (radius: CGFloat, mask: CACornerMask)? {
        didSet {
            if _listCorners?.radius != oldValue?.radius || _listCorners?.mask != oldValue?.mask { _applyCorners() }
        }
    }

    /// The same for lists whose rows are segments, which have radii of their own in each corner.
    var _listRadii: SIMD4<Float>? { didSet { if _listRadii != oldValue { _applyCorners() } } }

    private func _applyCorners() {
        let radii = configuration.cornerRadius == 0 ? _listRadii : nil
        layer._setListCorners(radii)
        _clip.layer._setListCorners(radii)
        guard radii == nil else { return }
        let all: CACornerMask = [.layerMinXMinYCorner, .layerMaxXMinYCorner, .layerMinXMaxYCorner, .layerMaxXMaxYCorner]
        let useList = configuration.cornerRadius == 0 && _listCorners != nil
        let radius = useList ? _listCorners!.radius : configuration.cornerRadius
        let mask = useList ? _listCorners!.mask : all
        for l in [layer, _clip.layer] {
            if l.cornerRadius != radius { l.cornerRadius = radius }
            if l.maskedCorners != mask { l.maskedCorners = mask }
        }
    }

    private func _applyColors() {
        let tint: UIColor = tintColor ?? .tintColor
        let fill = configuration.resolvedBackgroundColor(for: tint)
        if backgroundColor != fill { backgroundColor = fill }
        _stroke.layer.borderColor = configuration.strokeWidth > 0 ? configuration.resolvedStrokeColor(for: tint).resolvedColor(with: traitCollection).cgColor : nil
    }

    override func tintColorDidChange() {
        super.tintColorDidChange()
        _applyColors()
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        _applyColors()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        _clip.frame = bounds
        _imageView.frame = _clip.bounds
        configuration.customView?.frame = _clip.bounds
        let o = configuration.strokeOutset
        _stroke.frame = bounds.insetBy(dx: -o, dy: -o)
    }

    /// The frame for a background in a view of `bounds` with `margins`: the configuration's insets, plus
    /// the layout margins on the edges it names.
    static func frame(for config: UIBackgroundConfiguration, in bounds: CGRect, margins: NSDirectionalEdgeInsets) -> CGRect {
        var i = config.backgroundInsets
        let edges = config.edgesAddingLayoutMarginsToBackgroundInsets
        if edges.contains(.top) { i.top += margins.top }
        if edges.contains(.leading) { i.leading += margins.leading }
        if edges.contains(.bottom) { i.bottom += margins.bottom }
        if edges.contains(.trailing) { i.trailing += margins.trailing }
        return CGRect(x: bounds.minX + i.leading, y: bounds.minY + i.top,
                      width: max(0, bounds.width - i.leading - i.trailing), height: max(0, bounds.height - i.top - i.bottom))
    }
}

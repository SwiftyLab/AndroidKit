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

// MARK: - UICellAccessory

/// A view at the leading or trailing edge of a list cell: the system ones (disclosure indicator, checkmark,
/// delete, insert, reorder, multiselect, outline disclosure, label, detail, pop-up menu) or a custom view.
/// `UICollectionViewListCell` draws and places them (see `_UICellAccessoryView`).
public struct UICellAccessory {
    let _type: UICellAccessory.AccessoryType
    var _displayed: UICellAccessory.DisplayedState
    var _isHidden = false
    var _reservedWidth: UICellAccessory.LayoutDimension = .standard
    var _tintColor: UIColor?
    var _backgroundColor: UIColor?
    var _action: UICellAccessory.ActionHandler?
    var _text: String?
    var _font: UIFont?
    var _adjustsFont = true
    var _outlineStyle: UICellAccessory.OutlineDisclosureOptions.Style = .automatic
    var _showsVerticalSeparator = true
    var _menu: UIMenu?
    var _menuHandler: UICellAccessory.MenuSelectedElementDidChangeHandler?
    var _custom: UICellAccessory.CustomViewConfiguration?

    init(_type type: UICellAccessory.AccessoryType, displayed: UICellAccessory.DisplayedState) {
        _type = type
        _displayed = displayed
    }

    public var accessoryType: UICellAccessory.AccessoryType { _type }

    public static func disclosureIndicator(displayed: UICellAccessory.DisplayedState = .always,
                                           options: UICellAccessory.DisclosureIndicatorOptions = DisclosureIndicatorOptions()) -> UICellAccessory {
        var a = UICellAccessory(_type: .disclosureIndicator, displayed: displayed)
        a._isHidden = options.isHidden
        a._reservedWidth = options.reservedLayoutWidth
        a._tintColor = options.tintColor
        return a
    }

    public static func checkmark(displayed: UICellAccessory.DisplayedState = .always, options: UICellAccessory.CheckmarkOptions = CheckmarkOptions()) -> UICellAccessory {
        var a = UICellAccessory(_type: .checkmark, displayed: displayed)
        a._isHidden = options.isHidden
        a._reservedWidth = options.reservedLayoutWidth
        a._tintColor = options.tintColor
        return a
    }

    public static func delete(displayed: UICellAccessory.DisplayedState = .whenEditing, options: UICellAccessory.DeleteOptions = DeleteOptions(),
                              actionHandler: UICellAccessory.ActionHandler? = nil) -> UICellAccessory {
        var a = UICellAccessory(_type: .delete, displayed: displayed)
        a._isHidden = options.isHidden
        a._reservedWidth = options.reservedLayoutWidth
        a._tintColor = options.tintColor
        a._backgroundColor = options.backgroundColor
        a._action = actionHandler
        return a
    }

    public static func insert(displayed: UICellAccessory.DisplayedState = .whenEditing, options: UICellAccessory.InsertOptions = InsertOptions(),
                              actionHandler: UICellAccessory.ActionHandler? = nil) -> UICellAccessory {
        var a = UICellAccessory(_type: .insert, displayed: displayed)
        a._isHidden = options.isHidden
        a._reservedWidth = options.reservedLayoutWidth
        a._tintColor = options.tintColor
        a._backgroundColor = options.backgroundColor
        a._action = actionHandler
        return a
    }

    public static func reorder(displayed: UICellAccessory.DisplayedState = .whenEditing, options: UICellAccessory.ReorderOptions = ReorderOptions()) -> UICellAccessory {
        var a = UICellAccessory(_type: .reorder, displayed: displayed)
        a._isHidden = options.isHidden
        a._reservedWidth = options.reservedLayoutWidth
        a._tintColor = options.tintColor
        a._showsVerticalSeparator = options.showsVerticalSeparator
        return a
    }

    public static func multiselect(displayed: UICellAccessory.DisplayedState = .whenEditing, options: UICellAccessory.MultiselectOptions = MultiselectOptions()) -> UICellAccessory {
        var a = UICellAccessory(_type: .multiselect, displayed: displayed)
        a._isHidden = options.isHidden
        a._reservedWidth = options.reservedLayoutWidth
        a._tintColor = options.tintColor
        a._backgroundColor = options.backgroundColor
        return a
    }

    public static func outlineDisclosure(displayed: UICellAccessory.DisplayedState = .always,
                                         options: UICellAccessory.OutlineDisclosureOptions = OutlineDisclosureOptions(),
                                         actionHandler: UICellAccessory.ActionHandler? = nil) -> UICellAccessory {
        var a = UICellAccessory(_type: .outlineDisclosure, displayed: displayed)
        a._isHidden = options.isHidden
        a._reservedWidth = options.reservedLayoutWidth
        a._tintColor = options.tintColor
        a._outlineStyle = options.style
        a._action = actionHandler
        return a
    }

    public static func label(text: String, displayed: UICellAccessory.DisplayedState = .always, options: UICellAccessory.LabelOptions = LabelOptions()) -> UICellAccessory {
        var a = UICellAccessory(_type: .label, displayed: displayed)
        a._isHidden = options.isHidden
        a._reservedWidth = options.reservedLayoutWidth
        a._tintColor = options.tintColor
        a._text = text
        a._font = options.font
        a._adjustsFont = options.adjustsFontForContentSizeCategory
        return a
    }

    public static func detail(displayed: UICellAccessory.DisplayedState = .always, options: UICellAccessory.DetailOptions = DetailOptions(),
                              actionHandler: UICellAccessory.ActionHandler? = nil) -> UICellAccessory {
        var a = UICellAccessory(_type: .detail, displayed: displayed)
        a._isHidden = options.isHidden
        a._reservedWidth = options.reservedLayoutWidth
        a._tintColor = options.tintColor
        a._action = actionHandler
        return a
    }

    public static func popUpMenu(_ menu: UIMenu, displayed: UICellAccessory.DisplayedState = .always, options: UICellAccessory.PopUpMenuOptions = PopUpMenuOptions(),
                                 selectedElementDidChangeHandler: UICellAccessory.MenuSelectedElementDidChangeHandler? = nil) -> UICellAccessory {
        var a = UICellAccessory(_type: .popUpMenu, displayed: displayed)
        a._isHidden = options.isHidden
        a._reservedWidth = options.reservedLayoutWidth
        a._tintColor = options.tintColor
        a._menu = menu
        a._menuHandler = selectedElementDidChangeHandler
        return a
    }

    public static func customView(configuration: UICellAccessory.CustomViewConfiguration) -> UICellAccessory {
        var a = UICellAccessory(_type: .customView(configuration.customView), displayed: .always)
        switch configuration.placement {
        case .leading(let displayed, _), .trailing(let displayed, _): a._displayed = displayed
        }
        a._isHidden = configuration.isHidden
        a._reservedWidth = configuration.reservedLayoutWidth
        a._tintColor = configuration.tintColor
        a._custom = configuration
        return a
    }

    /// The kind, for matching accessories (custom ones by their view).
    var _kindKey: String {
        switch _type {
        case .checkmark: return "checkmark"
        case .customView(let v): return "custom-\(ObjectIdentifier(v).hashValue)"
        case .delete: return "delete"
        case .detail: return "detail"
        case .disclosureIndicator: return "disclosure"
        case .insert: return "insert"
        case .label: return "label"
        case .multiselect: return "multiselect"
        case .outlineDisclosure: return "outline"
        case .popUpMenu: return "popUpMenu"
        case .reorder: return "reorder"
        }
    }

    /// Whether the accessory goes at the leading edge.
    var _isLeading: Bool {
        switch _type {
        case .delete, .insert, .multiselect: return true
        case .customView:
            if case .leading? = _custom?.placement { return true }
            return false
        default: return false
        }
    }

    /// Where a system accessory sits among its edge's accessories, counted from the edge.
    var _systemOrder: Int {
        switch _type {
        case .delete: return 0
        case .insert: return 1
        case .multiselect: return 2
        case .reorder: return 0
        case .disclosureIndicator: return 1
        case .outlineDisclosure: return 2
        case .checkmark: return 3
        case .detail: return 4
        case .popUpMenu: return 5
        case .label: return 6
        case .customView: return 100
        }
    }

    /// Whether the accessory shows in this editing state.
    func _isDisplayed(editing: Bool) -> Bool {
        switch _displayed {
        case .always: return true
        case .whenEditing: return editing
        case .whenNotEditing: return !editing
        }
    }
}

// MARK: - Options

extension UICellAccessory {
    public struct CheckmarkOptions {
        public var isHidden: Bool
        public var reservedLayoutWidth: UICellAccessory.LayoutDimension
        public var tintColor: UIColor?
        public init(isHidden: Bool? = nil, reservedLayoutWidth: UICellAccessory.LayoutDimension? = nil, tintColor: UIColor? = nil) {
            self.isHidden = isHidden ?? false
            self.reservedLayoutWidth = reservedLayoutWidth ?? .standard
            self.tintColor = tintColor
        }
    }

    public struct DisclosureIndicatorOptions {
        public var isHidden: Bool
        public var reservedLayoutWidth: UICellAccessory.LayoutDimension
        public var tintColor: UIColor?
        public init(isHidden: Bool? = nil, reservedLayoutWidth: UICellAccessory.LayoutDimension? = nil, tintColor: UIColor? = nil) {
            self.isHidden = isHidden ?? false
            self.reservedLayoutWidth = reservedLayoutWidth ?? .standard
            self.tintColor = tintColor
        }
    }

    public struct DetailOptions {
        public var isHidden: Bool
        public var reservedLayoutWidth: UICellAccessory.LayoutDimension
        public var tintColor: UIColor?
        public init(isHidden: Bool? = nil, reservedLayoutWidth: UICellAccessory.LayoutDimension? = nil, tintColor: UIColor? = nil) {
            self.isHidden = isHidden ?? false
            self.reservedLayoutWidth = reservedLayoutWidth ?? .standard
            self.tintColor = tintColor
        }
    }

    public struct DeleteOptions {
        public var isHidden: Bool
        public var reservedLayoutWidth: UICellAccessory.LayoutDimension
        public var tintColor: UIColor?
        public var backgroundColor: UIColor?
        public init(isHidden: Bool? = nil, reservedLayoutWidth: UICellAccessory.LayoutDimension? = nil, tintColor: UIColor? = nil, backgroundColor: UIColor? = nil) {
            self.isHidden = isHidden ?? false
            self.reservedLayoutWidth = reservedLayoutWidth ?? .standard
            self.tintColor = tintColor
            self.backgroundColor = backgroundColor
        }
    }

    public struct InsertOptions {
        public var isHidden: Bool
        public var reservedLayoutWidth: UICellAccessory.LayoutDimension
        public var tintColor: UIColor?
        public var backgroundColor: UIColor?
        public init(isHidden: Bool? = nil, reservedLayoutWidth: UICellAccessory.LayoutDimension? = nil, tintColor: UIColor? = nil, backgroundColor: UIColor? = nil) {
            self.isHidden = isHidden ?? false
            self.reservedLayoutWidth = reservedLayoutWidth ?? .standard
            self.tintColor = tintColor
            self.backgroundColor = backgroundColor
        }
    }

    public struct MultiselectOptions {
        public var isHidden: Bool
        public var reservedLayoutWidth: UICellAccessory.LayoutDimension
        public var tintColor: UIColor?
        public var backgroundColor: UIColor?
        public init(isHidden: Bool? = nil, reservedLayoutWidth: UICellAccessory.LayoutDimension? = nil, tintColor: UIColor? = nil, backgroundColor: UIColor? = nil) {
            self.isHidden = isHidden ?? false
            self.reservedLayoutWidth = reservedLayoutWidth ?? .standard
            self.tintColor = tintColor
            self.backgroundColor = backgroundColor
        }
    }

    public struct ReorderOptions {
        public var isHidden: Bool
        public var reservedLayoutWidth: UICellAccessory.LayoutDimension
        public var tintColor: UIColor?
        public var showsVerticalSeparator: Bool
        public init(isHidden: Bool? = nil, reservedLayoutWidth: UICellAccessory.LayoutDimension? = nil, tintColor: UIColor? = nil, showsVerticalSeparator: Bool? = nil) {
            self.isHidden = isHidden ?? false
            self.reservedLayoutWidth = reservedLayoutWidth ?? .standard
            self.tintColor = tintColor
            self.showsVerticalSeparator = showsVerticalSeparator ?? true
        }
    }

    public struct OutlineDisclosureOptions {
        public var isHidden: Bool
        public var reservedLayoutWidth: UICellAccessory.LayoutDimension
        public var style: UICellAccessory.OutlineDisclosureOptions.Style
        public var tintColor: UIColor?
        public init(style: UICellAccessory.OutlineDisclosureOptions.Style? = nil, isHidden: Bool? = nil, reservedLayoutWidth: UICellAccessory.LayoutDimension? = nil,
                    tintColor: UIColor? = nil) {
            self.style = style ?? .automatic
            self.isHidden = isHidden ?? false
            self.reservedLayoutWidth = reservedLayoutWidth ?? .standard
            self.tintColor = tintColor
        }
    }

    public struct LabelOptions {
        public var isHidden: Bool
        public var reservedLayoutWidth: UICellAccessory.LayoutDimension
        public var tintColor: UIColor?
        public var font: UIFont
        public var adjustsFontForContentSizeCategory: Bool
        public init(isHidden: Bool? = nil, reservedLayoutWidth: UICellAccessory.LayoutDimension? = nil, tintColor: UIColor? = nil, font: UIFont? = nil,
                    adjustsFontForContentSizeCategory: Bool? = nil) {
            self.isHidden = isHidden ?? false
            self.reservedLayoutWidth = reservedLayoutWidth ?? .standard
            self.tintColor = tintColor
            self.font = font ?? .preferredFont(forTextStyle: .body)
            self.adjustsFontForContentSizeCategory = adjustsFontForContentSizeCategory ?? true
        }
    }

    public struct PopUpMenuOptions {
        public var isHidden: Bool
        public var reservedLayoutWidth: UICellAccessory.LayoutDimension
        public var tintColor: UIColor?
        public init(isHidden: Bool? = nil, reservedLayoutWidth: UICellAccessory.LayoutDimension? = nil, tintColor: UIColor? = nil) {
            self.isHidden = isHidden ?? false
            self.reservedLayoutWidth = reservedLayoutWidth ?? .standard
            self.tintColor = tintColor
        }
    }

    public struct CustomViewConfiguration {
        public var customView: UIView
        public var placement: UICellAccessory.Placement
        public var isHidden: Bool
        public var reservedLayoutWidth: UICellAccessory.LayoutDimension
        public var tintColor: UIColor?
        public var maintainsFixedSize: Bool
        public init(customView: UIView, placement: UICellAccessory.Placement, isHidden: Bool? = nil, reservedLayoutWidth: UICellAccessory.LayoutDimension? = nil,
                    tintColor: UIColor? = nil, maintainsFixedSize: Bool? = nil) {
            self.customView = customView
            self.placement = placement
            self.isHidden = isHidden ?? false
            self.reservedLayoutWidth = reservedLayoutWidth ?? .standard
            self.tintColor = tintColor
            self.maintainsFixedSize = maintainsFixedSize ?? false
        }
    }

    public enum Placement: Sendable {
        case leading(displayed: UICellAccessory.DisplayedState = .always, at: UICellAccessory.Placement.Position = { $0.count })
        case trailing(displayed: UICellAccessory.DisplayedState = .always, at: UICellAccessory.Placement.Position = { _ in 0 })

        /// A position just after (further from the edge than) the first accessory of `accessory`'s kind.
        public static func position(after accessory: UICellAccessory) -> UICellAccessory.Placement.Position {
            let key = accessory._kindKey
            return { accessories in accessories.firstIndex { $0._kindKey == key }.map { $0 + 1 } ?? accessories.count }
        }

        /// A position just before (nearer the edge than) the first accessory of `accessory`'s kind.
        public static func position(before accessory: UICellAccessory) -> UICellAccessory.Placement.Position {
            let key = accessory._kindKey
            return { accessories in accessories.firstIndex { $0._kindKey == key } ?? 0 }
        }
    }
}

// MARK: - Accessory views

/// The view for one accessory: a drawn glyph (with a tap action for the interactive kinds), a label, or
/// the app's custom view.
@MainActor final class _UICellAccessoryView: UIControl {
    private(set) var accessory: UICellAccessory
    private var _label: UILabel?
    /// The cell that shows the accessory, for the default actions (outline toggling, delete swipe, reorder).
    weak var cell: UICollectionViewListCell?
    var isExpanded = false { didSet { if isExpanded != oldValue { _applyRotation(animated: true) } } }
    var isCellSelected = false { didSet { if isCellSelected != oldValue, case .multiselect = accessory._type { setNeedsDisplay() } } }
    /// The theme's color for what's on the cell's selected or dragged background.
    var activeContent: UITheme.StyleColor? { didSet { if activeContent != oldValue { _styleLabel(); setNeedsDisplay() } } }
    private var _reorderRecognizer: _UIImmediatePanGestureRecognizer?

    init(accessory: UICellAccessory) {
        self.accessory = accessory
        super.init(frame: .zero)
        isOpaque = false
        backgroundColor = .clear
        contentMode = .redraw
        update(accessory)
        addAction(UIAction { [weak self] _ in self?._tapped() }, for: .touchUpInside)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) isn't supported") }

    func update(_ new: UICellAccessory) {
        accessory = new
        switch new._type {
        case .label:
            let l = _label ?? UILabel()
            l.text = new._text
            l.adjustsFontForContentSizeCategory = new._adjustsFont
            _label = l
            _styleLabel()
            if l.superview !== self { addSubview(l) }
        case .customView(let v):
            if v.superview !== self { addSubview(v) }
            if let tint = new._tintColor { v.tintColor = tint }
        default:
            break
        }
        // A pop-up menu accessory shows its menu on a tap, as a button whose menu is its primary action.
        if case .popUpMenu = new._type {
            _controlMenu = new._menu
            showsMenuAsPrimaryAction = true
            isContextMenuInteractionEnabled = new._menu != nil
        }
        // Only the accessories with an action take touches; the rest let the cell be tapped through them.
        switch new._type {
        case .delete, .insert, .detail, .outlineDisclosure, .popUpMenu, .reorder: isUserInteractionEnabled = true
        default: isUserInteractionEnabled = false
        }
        if case .reorder = new._type, _reorderRecognizer == nil {
            let r = _UIImmediatePanGestureRecognizer(target: nil, action: nil)
            r.addTarget { [weak self] g in self?._reorder(g) }
            addGestureRecognizer(r)
            _reorderRecognizer = r
        }
        if let tint = new._tintColor { tintColor = tint }
        isHidden = new._isHidden
        _applyRotation(animated: false)
        setNeedsDisplay()
        setNeedsLayout()
    }

    private func _styleLabel() {
        guard let l = _label else { return }
        let style = _ListLook.of(self).style
        l.font = accessory._font ?? style.content?.valueText.font ?? .preferredFont(forTextStyle: .body)
        l.textColor = accessory._tintColor ?? activeContent?.dynamic ?? .secondaryLabel
    }

    func lookDidChange() {
        _styleLabel()
        setNeedsDisplay()
        setNeedsLayout()
    }

    /// The accessory's own size (its glyph, label or view).
    var naturalSize: CGSize {
        if _icon != nil, _ListLook.of(self).style.glyphs == .icons { return CGSize(width: _ListIcon.side, height: _ListIcon.side) }
        switch accessory._type {
        case .checkmark: return CGSize(width: 16, height: 14)
        case .disclosureIndicator: return CGSize(width: 9, height: 15)
        case .delete, .insert, .multiselect, .detail: return CGSize(width: 22, height: 22)
        case .outlineDisclosure: return CGSize(width: 15, height: 15)
        case .reorder: return CGSize(width: 20, height: 13)
        case .popUpMenu: return CGSize(width: 11, height: 18)
        case .label:
            let s = _label?.sizeThatFits(CGSize(width: 1000, height: 1000)) ?? .zero
            return CGSize(width: ceil(s.width), height: ceil(s.height))
        case .customView(let v):
            if accessory._custom?.maintainsFixedSize == true || v.frame.size != .zero { return v.frame.size == .zero ? v.sizeThatFits(.zero) : v.frame.size }
            return v.sizeThatFits(CGSize(width: 1000, height: 1000))
        }
    }

    /// The width the accessory takes in the cell: its own, or the reserved width.
    var layoutWidth: CGFloat {
        switch accessory._reservedWidth {
        case .actual: return naturalSize.width
        case .custom(let w): return max(w, naturalSize.width)
        case .standard:
            switch accessory._type {
            case .label, .customView: return naturalSize.width
            default: return max(naturalSize.width, 22)
            }
        }
    }

    override func tintColorDidChange() {
        super.tintColorDidChange()
        setNeedsDisplay()
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        setNeedsDisplay()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        _label?.frame = bounds
        if case .customView(let v) = accessory._type {
            let s = naturalSize
            v.frame = CGRect(x: (bounds.width - s.width) / 2, y: (bounds.height - s.height) / 2, width: s.width, height: s.height)
        }
    }

    /// Right-to-left, accessories are on the left and chevrons point there.
    private var _isMirroredChevron: Bool {
        switch accessory._type {
        case .disclosureIndicator, .outlineDisclosure: return (cell ?? self).effectiveUserInterfaceLayoutDirection == .rightToLeft
        default: return false
        }
    }

    /// The outline chevron points down while the item is expanded.
    private func _applyRotation(animated: Bool) {
        guard case .outlineDisclosure = accessory._type else { return }
        let t: CGAffineTransform = isExpanded ? CGAffineTransform(rotationAngle: _isMirroredChevron ? -.pi / 2 : .pi / 2) : .identity
        guard transform != t else { return }
        if animated { UIView.animate(withDuration: 0.25, delay: 0, options: .allowUserInteraction) { self.transform = t } } else { UIView.performWithoutAnimation { self.transform = t } }
    }

    /// The icon in themes with Material's.
    private var _icon: _ListIcon? {
        switch accessory._type {
        case .disclosureIndicator, .outlineDisclosure: return .chevron
        case .checkmark: return .check
        case .delete: return .delete
        case .insert: return .insert
        case .multiselect: return isCellSelected ? .boxChecked : .boxEmpty
        case .reorder: return .reorder
        case .detail: return .info
        case .popUpMenu: return .menu
        case .label, .customView: return nil
        }
    }

    private func _drawIcon(_ icon: _ListIcon, style: UITheme.Controls.List, in ctx: CGContext) {
        let themed: UITheme.StyleColor
        switch icon {
        case .chevron where _isHeaderStyle: themed = .tint
        case .chevron, .menu, .boxEmpty: themed = style.accessory
        case .check, .boxChecked: themed = style.checkmark
        case .info: themed = style.detail
        case .delete: themed = style.delete
        case .insert: themed = style.insert
        case .reorder: themed = style.reorder
        }
        func color(_ c: UIColor?) -> CGColor? { c?.resolvedColor(with: traitCollection).cgColor }
        // The tint of these is for what's on the disc or box, as on iOS.
        let hasMark: Bool
        switch icon {
        case .delete, .insert, .boxChecked: hasMark = true
        default: hasMark = false
        }
        let onSelection = hasMark || icon == .check ? nil : activeContent
        let own = hasMark ? accessory._backgroundColor : accessory._tintColor
        let tint = hasMark ? superview?.tintColor : tintColor
        icon.draw(in: ctx, bounds: bounds, color: color(own) ?? (onSelection ?? themed).resolved(with: traitCollection, tint: tint).cgColor,
                  mark: hasMark ? color(accessory._tintColor) : nil)
    }

    private var _isHeaderStyle: Bool {
        switch accessory._outlineStyle {
        case .header: return true
        case .cell: return false
        case .automatic: return cell?._isConfiguredAsHeader == true
        }
    }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let style = _ListLook.of(self).style
        if _isMirroredChevron {
            ctx.translateBy(x: bounds.width, y: 0)
            ctx.scaleBy(x: -1, y: 1)
        }
        if style.glyphs == .icons, let icon = _icon { return _drawIcon(icon, style: style, in: ctx) }
        let b = bounds
        let tint = (accessory._tintColor ?? tintColor ?? .tintColor).resolvedColor(with: traitCollection)
        func color(_ c: UIColor) -> CGColor { c.resolvedColor(with: traitCollection).cgColor }
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        let g = CGRect(x: (b.width - naturalSize.width) / 2, y: (b.height - naturalSize.height) / 2, width: naturalSize.width, height: naturalSize.height)
        switch accessory._type {
        case .disclosureIndicator:
            ctx.setStrokeColor(color(accessory._tintColor ?? style.accessory.dynamic))
            ctx.setLineWidth(2)
            ctx.move(to: CGPoint(x: g.minX + 1.5, y: g.minY + 1.5))
            ctx.addLine(to: CGPoint(x: g.maxX - 1.5, y: g.midY))
            ctx.addLine(to: CGPoint(x: g.minX + 1.5, y: g.maxY - 1.5))
            ctx.strokePath()
        case .outlineDisclosure:
            ctx.setStrokeColor(color(accessory._tintColor ?? (_isHeaderStyle ? tint : style.accessory.dynamic)))
            ctx.setLineWidth(_isHeaderStyle ? 2.25 : 2)
            ctx.move(to: CGPoint(x: g.minX + 4.5, y: g.minY + 2))
            ctx.addLine(to: CGPoint(x: g.maxX - 4, y: g.midY))
            ctx.addLine(to: CGPoint(x: g.minX + 4.5, y: g.maxY - 2))
            ctx.strokePath()
        case .checkmark:
            ctx.setStrokeColor(tint.cgColor)
            ctx.setLineWidth(2)
            ctx.move(to: CGPoint(x: g.minX + 1.5, y: g.midY + 0.5))
            ctx.addLine(to: CGPoint(x: g.minX + g.width * 0.38, y: g.maxY - 1.5))
            ctx.addLine(to: CGPoint(x: g.maxX - 1.5, y: g.minY + 1.5))
            ctx.strokePath()
        case .delete, .insert:
            let isDelete: Bool
            if case .delete = accessory._type { isDelete = true } else { isDelete = false }
            ctx.setFillColor(color(accessory._backgroundColor ?? (isDelete ? style.delete : style.insert).dynamic))
            ctx.fillEllipse(in: g)
            ctx.setStrokeColor(color(accessory._tintColor ?? .white))
            ctx.setLineWidth(2.5)
            ctx.move(to: CGPoint(x: g.minX + 6, y: g.midY))
            ctx.addLine(to: CGPoint(x: g.maxX - 6, y: g.midY))
            if !isDelete {
                ctx.move(to: CGPoint(x: g.midX, y: g.minY + 6))
                ctx.addLine(to: CGPoint(x: g.midX, y: g.maxY - 6))
            }
            ctx.strokePath()
        case .multiselect:
            if isCellSelected {
                ctx.setFillColor(color(accessory._backgroundColor ?? tint))
                ctx.fillEllipse(in: g)
                ctx.setStrokeColor(color(accessory._tintColor ?? .white))
                ctx.setLineWidth(2)
                ctx.move(to: CGPoint(x: g.minX + 6, y: g.midY + 0.5))
                ctx.addLine(to: CGPoint(x: g.minX + 9.5, y: g.maxY - 6.5))
                ctx.addLine(to: CGPoint(x: g.maxX - 5.5, y: g.minY + 7))
                ctx.strokePath()
            } else {
                ctx.setStrokeColor(color(style.accessory.dynamic))
                ctx.setLineWidth(1.5)
                ctx.strokeEllipse(in: g.insetBy(dx: 0.75, dy: 0.75))
            }
        case .reorder:
            ctx.setStrokeColor(color(accessory._tintColor ?? style.reorder.dynamic))
            ctx.setLineWidth(1.75)
            for i in 0..<3 {
                let y = g.minY + 1 + CGFloat(i) * (g.height - 2) / 2
                ctx.move(to: CGPoint(x: g.minX + 1, y: y))
                ctx.addLine(to: CGPoint(x: g.maxX - 1, y: y))
            }
            ctx.strokePath()
        case .detail:
            ctx.setStrokeColor(tint.cgColor)
            ctx.setFillColor(tint.cgColor)
            ctx.setLineWidth(1.5)
            ctx.strokeEllipse(in: g.insetBy(dx: 1, dy: 1))
            ctx.fillEllipse(in: CGRect(x: g.midX - 1.25, y: g.minY + 5.5, width: 2.5, height: 2.5))
            ctx.fill(CGRect(x: g.midX - 1, y: g.minY + 9.5, width: 2, height: 7))
        case .popUpMenu:
            ctx.setStrokeColor(color(accessory._tintColor ?? .secondaryLabel))
            ctx.setLineWidth(1.75)
            ctx.move(to: CGPoint(x: g.minX + 1.5, y: g.minY + 6))
            ctx.addLine(to: CGPoint(x: g.midX, y: g.minY + 1.5))
            ctx.addLine(to: CGPoint(x: g.maxX - 1.5, y: g.minY + 6))
            ctx.move(to: CGPoint(x: g.minX + 1.5, y: g.maxY - 6))
            ctx.addLine(to: CGPoint(x: g.midX, y: g.maxY - 1.5))
            ctx.addLine(to: CGPoint(x: g.maxX - 1.5, y: g.maxY - 6))
            ctx.strokePath()
        case .label, .customView:
            break
        }
    }

    // MARK: Actions

    // MARK: Accessibility

    /// Decorative accessories (a disclosure chevron, a checkmark, a label, the selection circle) are part of
    /// the cell's one element, as on iOS; ones that do something of their own are buttons.
    var _isInteractiveAccessory: Bool {
        if accessory._action != nil { return true }
        switch accessory._type {
        case .disclosureIndicator, .checkmark, .label, .multiselect: return false
        // A custom view speaks for itself (a switch in it is its own element).
        case .customView: return false
        default: return true
        }
    }

    override var isAccessibilityElement: Bool {
        get { _ax("isElement") ?? _isInteractiveAccessory }
        set { super.isAccessibilityElement = newValue }
    }

    override var accessibilityLabel: String? {
        get {
            if let label = super.accessibilityLabel, !label.isEmpty { return label }
            switch accessory._type {
            case .delete: return "Delete"
            case .insert: return "Insert"
            case .reorder: return "Reorder"
            case .detail: return "More Info"
            case .outlineDisclosure: return isExpanded ? "Collapse" : "Expand"
            case .label: return _label?.text
            default:
                if let menu = accessory._menu { return menu.selectedElements.first?.title ?? menu.title }
                return nil
            }
        }
        set { super.accessibilityLabel = newValue }
    }

    override var accessibilityTraits: UIAccessibilityTraits {
        get { _isInteractiveAccessory ? super.accessibilityTraits.union(.button) : super.accessibilityTraits }
        set { super.accessibilityTraits = newValue }
    }

    private func _tapped() {
        if let action = accessory._action { action(); return }
        guard let cell else { return }
        switch accessory._type {
        case .outlineDisclosure: cell._toggleOutline()
        case .delete: cell._revealTrailingSwipeActions()
        default: break
        }
    }

    /// An element of a pop-up menu accessory's menu was chosen: it becomes the menu's one selected element,
    /// and the handler hears about it when that changed, as on iOS.
    func _popUpMenuDidPerform(_ element: UIMenuElement) {
        guard let menu = accessory._menu, let chosen = element as? any UIMenuLeaf else { return }
        let changed = chosen.state != .on
        func deselect(_ m: UIMenu) {
            for child in m.children {
                if let leaf = child as? any UIMenuLeaf, leaf !== chosen { leaf.state = .off }
                if let sub = child as? UIMenu { deselect(sub) }
            }
        }
        deselect(menu)
        chosen.state = .on
        if changed { accessory._menuHandler?(menu) }
    }

    /// Dragging a reorder control moves its item (`UICollectionView`'s interactive movement).
    private func _reorder(_ g: UIGestureRecognizer) {
        guard let cell, let cv = cell._axAncestor(UICollectionView.self) else { return }
        let p = g.location(in: cv)
        switch g.state {
        case .began:
            guard let ip = cv.indexPath(for: cell) else { return }
            cv._beginListReorder(at: ip, touch: p)
        case .changed:
            cv.updateInteractiveMovementTargetPosition(cv._reorderTarget(for: p))
        case .ended:
            cv.endInteractiveMovement()
        case .cancelled, .failed:
            cv.cancelInteractiveMovement()
        default:
            break
        }
    }
}

/// A pan that begins as soon as a finger touches down, for drag handles (reorder controls) that must win
/// over the scroll view's pan.
@MainActor final class _UIImmediatePanGestureRecognizer: UIGestureRecognizer {
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        if state == .possible { state = .began }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        if state == .began || state == .changed { state = .changed }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        if state == .began || state == .changed { state = .ended } else { state = .failed }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        state = .cancelled
    }
}

extension UICollectionViewCell {
    /// Whether a checkmark accessory shows: the row reads as selected, as VoiceOver reads it.
    var _axShowsCheckmark: Bool {
        func search(_ v: UIView) -> Bool {
            for s in v.subviews where !s.isHidden && s.alpha >= 0.01 {
                if let a = s as? _UICellAccessoryView, case .checkmark = a.accessory._type { return true }
                if !(s is UICollectionViewCell), search(s) { return true }
            }
            return false
        }
        return search(self)
    }
}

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

/// A cell for list layouts (`UICollectionLayoutListConfiguration`): accessories at its edges, indentation
/// for outline levels, a separator along its bottom, and the list's background (rounded at the ends of an
/// inset-grouped section).
@preconcurrency @MainActor open class UICollectionViewListCell: UICollectionViewCell {
    public override init(frame: CGRect) {
        super.init(frame: frame)
        _listSetup()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        _listSetup()
    }

    private let _separatorView = UIView()
    private let _separatorGuide = UILayoutGuide()

    private func _listSetup() {
        _backgroundIsAutomatic = true
        _separatorView.isUserInteractionEnabled = false
        _separatorView.isHidden = true
        addSubview(_separatorView)
        addLayoutGuide(_separatorGuide)
        _separatorGuide.identifier = "UICollectionViewListCellSeparatorLayoutGuide"
    }

    // MARK: Accessories

    private var _accessories: [UICellAccessory] = []
    private var _accessoryViews: [_UICellAccessoryView] = []

    /// The accessories at the cell's edges; each shows in the editing states its `displayed` allows.
    @preconcurrency @MainActor public var accessories: [UICellAccessory] {
        get { _accessories }
        set {
            _accessories = newValue
            // Views are kept for accessories of the same kind (so an outline chevron keeps its rotation).
            var old = _accessoryViews
            var views: [_UICellAccessoryView] = []
            for a in newValue {
                if let i = old.firstIndex(where: { $0.accessory._kindKey == a._kindKey }) {
                    let v = old.remove(at: i)
                    v.update(a)
                    views.append(v)
                } else {
                    let v = _UICellAccessoryView(accessory: a)
                    v.cell = self
                    addSubview(v)
                    views.append(v)
                }
            }
            for v in old { v.removeFromSuperview() }
            _accessoryViews = views
            _updateAccessoryStates(animated: false)
            setNeedsLayout()
        }
    }

    /// The accessory views showing in the current editing state, by edge, nearest the edge first.
    private func _shownAccessories() -> (leading: [_UICellAccessoryView], trailing: [_UICellAccessoryView]) {
        var leading: [_UICellAccessoryView] = [], trailing: [_UICellAccessoryView] = []
        for v in _accessoryViews where v.accessory._isDisplayed(editing: _isEditing) && !v.accessory._isHidden {
            if v.accessory._isLeading { leading.append(v) } else { trailing.append(v) }
        }
        func order(_ list: [_UICellAccessoryView], leading: Bool) -> [_UICellAccessoryView] {
            // System accessories in UIKit's order; custom views where their placement puts them.
            var result = list.filter { if case .customView = $0.accessory._type { return false }; return true }
                .sorted { $0.accessory._systemOrder < $1.accessory._systemOrder }
            for v in list {
                guard case .customView = v.accessory._type, let placement = v.accessory._custom?.placement else { continue }
                let position: UICellAccessory.Placement.Position
                switch placement {
                case .leading(_, let p), .trailing(_, let p): position = p
                }
                let i = min(max(0, position(result.map(\.accessory))), result.count)
                result.insert(v, at: i)
            }
            return result
        }
        return (order(leading, leading: true), order(trailing, leading: false))
    }

    private func _updateAccessoryStates(animated: Bool) {
        let shown = _shownAccessories()
        let activeContent = _activeContent
        let visible = Set((shown.leading + shown.trailing).map(ObjectIdentifier.init))
        for v in _accessoryViews {
            let show = visible.contains(ObjectIdentifier(v))
            v.isExpanded = _isExpanded
            v.isCellSelected = isSelected
            v.activeContent = activeContent
            if show == (v.alpha > 0 && !v.isHidden) { continue }
            if show { v.isHidden = false }
            let apply = { v.alpha = show ? 1 : 0 }
            if animated {
                UIView.animate(withDuration: 0.3, delay: 0, options: .allowUserInteraction, animations: apply) { _ in if !show { v.isHidden = true } }
            } else {
                apply()
                v.isHidden = !show
            }
        }
    }

    override func _editingDidChange(animated: Bool) {
        _updateAccessoryStates(animated: animated)
        setNeedsLayout()
        if animated { UIView.animate(withDuration: 0.3, delay: 0, options: .allowUserInteraction) { self.layoutIfNeeded() } }
    }

    override func _stateChanged() {
        super._stateChanged()
        let activeContent = _activeContent
        for v in _accessoryViews {
            v.isExpanded = _isExpanded
            v.isCellSelected = isSelected
            v.activeContent = activeContent
        }
    }

    override func _listInfoDidChange() {
        super._listInfoDidChange()
        for v in _accessoryViews { v.setNeedsDisplay() }
        setNeedsLayout()
    }

    private var _activeContent: UITheme.StyleColor? { _look.content(isSelected: isSelected, isDragged: _isReordering) }

    override func _lookDidChange() {
        let activeContent = _activeContent
        for v in _accessoryViews {
            v.activeContent = activeContent
            v.lookDidChange()
        }
        setNeedsLayout()
    }

    // MARK: Indentation

    private var _indentationLevel = 0
    /// Whether the app set `indentationLevel` (otherwise an outline's data source sets it to the item's depth).
    var _indentationLevelIsCustom = false

    open var indentationLevel: Int {
        get { _indentationLevel }
        set { _indentationLevelIsCustom = true; _setIndentationLevel(newValue) }
    }

    func _setIndentationLevel(_ level: Int) {
        guard level != _indentationLevel else { return }
        _indentationLevel = level
        setNeedsLayout()
    }

    open var indentationWidth: CGFloat = 10 { didSet { setNeedsLayout() } }
    open var indentsAccessories = true { didSet { setNeedsLayout() } }

    /// Where the bottom separator goes: from the text's leading edge to the cell's trailing edge.
    open var separatorLayoutGuide: UILayoutGuide { _separatorGuide }

    // MARK: Content

    /// The list content for the cell's place: a sidebar row in sidebars, a list cell elsewhere.
    @preconcurrency @MainActor public func defaultContentConfiguration() -> UIListContentConfiguration {
        UIListContentConfiguration._forList(_listInfo?.appearance, role: _listInfo?.role ?? .cell)
    }

    // MARK: Layout

    /// The space between the cell's edge and the first accessory, and between accessories.
    private var _edgeInset: CGFloat {
        switch _listInfo?.appearance {
        case .sidebar?, .sidebarPlain?: return 12
        default: return bounds.width >= 414 || (superview?.bounds.width ?? 0) >= 414 ? 20 : 16
        }
    }
    private static let accessorySpacing: CGFloat = 12

    /// The leading and trailing widths the accessories take (including the indentation when it moves them).
    private func _accessoryWidths(_ shown: (leading: [_UICellAccessoryView], trailing: [_UICellAccessoryView])) -> (leading: CGFloat, trailing: CGFloat) {
        let indent = CGFloat(_indentationLevel) * indentationWidth
        var leading = indentsAccessories ? indent : 0
        if !shown.leading.isEmpty {
            leading += _edgeInset + shown.leading.reduce(0) { $0 + $1.layoutWidth } + CGFloat(shown.leading.count - 1) * Self.accessorySpacing
        }
        if !indentsAccessories { leading = max(leading, indent) }
        var trailing: CGFloat = 0
        if !shown.trailing.isEmpty {
            trailing = _edgeInset + shown.trailing.reduce(0) { $0 + $1.layoutWidth } + CGFloat(shown.trailing.count - 1) * Self.accessorySpacing
                // The content's own trailing margin stands in for the space before the first accessory.
                - _edgeInset + Self.accessorySpacing / 2
        }
        return (leading, trailing)
    }

    open override func layoutSubviews() {
        super.layoutSubviews()
        let b = bounds
        let shown = _shownAccessories()
        let widths = _accessoryWidths(shown)
        let ltr = effectiveUserInterfaceLayoutDirection == .leftToRight
        func flip(_ r: CGRect) -> CGRect { ltr ? r : CGRect(x: b.width - r.maxX, y: r.minY, width: r.width, height: r.height) }

        let content = CGRect(x: widths.leading, y: 0, width: max(0, b.width - widths.leading - widths.trailing), height: b.height)
        contentView.frame = flip(content)
        _contentConfigurationView?.frame = contentView.bounds

        // An expanded outline disclosure is rotated, and a frame means nothing for a transformed view: place
        // the accessories by their bounds and center.
        func place(_ v: UIView, _ r: CGRect) {
            let size = CGRect(origin: .zero, size: r.size), center = CGPoint(x: r.midX, y: r.midY)
            if v.bounds != size { v.bounds = size }
            if v.center != center { v.center = center }
        }
        // Leading accessories from the leading edge (after the indentation), trailing ones from the trailing edge.
        var x = (indentsAccessories ? CGFloat(_indentationLevel) * indentationWidth : 0) + _edgeInset
        for v in shown.leading {
            let w = v.layoutWidth
            place(v, flip(CGRect(x: x, y: 0, width: w, height: b.height)))
            x += w + Self.accessorySpacing
        }
        var right = b.width - _edgeInset
        for v in shown.trailing {
            let w = v.layoutWidth
            place(v, flip(CGRect(x: right - w, y: 0, width: w, height: b.height)))
            right -= w + Self.accessorySpacing
        }
        for v in _accessoryViews where v.isHidden == false { bringSubviewToFront(v) }

        let look = _look
        _layoutSeparator(contentMinX: content.minX, thickness: look.style.separatorThickness, flip: flip)
        _applyCorners(look)
    }

    /// The bottom separator: hidden for the last item of grouped sections and wherever the list hides it;
    /// it starts at the text (past the image), unless the list's separator configuration says otherwise.
    private func _layoutSeparator(contentMinX: CGFloat, thickness: CGFloat, flip: (CGRect) -> CGRect) {
        let b = bounds
        let scale = window?.screen.scale ?? UIScreen.main.scale
        let h = thickness > 0 ? thickness : 1 / scale
        var textX = contentMinX + 16
        if let list = _contentConfigurationView as? UIListContentView { textX = contentMinX + list._textMinX() }
        var leading = textX, trailing: CGFloat = 0
        var show = false
        if let info = _listInfo, info.role == .cell, let separator = info.separator {
            switch separator.bottomSeparatorVisibility {
            case .visible: show = true
            case .hidden: show = false
            case .automatic: show = !info.isLast
            @unknown default: show = !info.isLast
            }
            let insets = separator.bottomSeparatorInsets
            if insets.leading != UIListSeparatorConfiguration.automaticInsets.leading { leading = insets.leading }
            if insets.trailing != UIListSeparatorConfiguration.automaticInsets.trailing { trailing = insets.trailing }
            _separatorView.backgroundColor = separator.color
        }
        let frame = flip(CGRect(x: leading, y: b.height - h, width: max(0, b.width - leading - trailing), height: h))
        _separatorGuide._solvedFrame = frame
        _separatorView.isHidden = !show
        if show {
            _separatorView.frame = frame
            bringSubviewToFront(_separatorView)
        }
    }

    /// Inset-grouped sections round the corners of their first and last items: the cell's layer (for a
    /// `backgroundColor`) and its background configuration's view.
    private func _applyCorners(_ look: _ListLook) {
        if let info = _listInfo, info.role == .cell, info.appearance == .insetGrouped, look.style.segments != nil {
            let radii = look.corners(isFirst: info.isFirst, isLast: info.isLast, isActive: isSelected || isHighlighted || _isReordering, isJoined: info.separator != nil)
            layer._setListCorners(radii)
            _backgroundConfigurationView?._listRadii = radii
            return
        }
        layer._setListCorners(nil)
        _backgroundConfigurationView?._listRadii = nil
        guard let info = _listInfo, info.appearance == .insetGrouped || info.appearance == .sidebar else {
            if layer.cornerRadius != 0 { layer.cornerRadius = 0 }
            _backgroundConfigurationView?._listCorners = nil
            return
        }
        var corners: CACornerMask = []
        if info.appearance == .sidebar {
            corners = [.layerMinXMinYCorner, .layerMaxXMinYCorner, .layerMinXMaxYCorner, .layerMaxXMaxYCorner]
        } else {
            if info.isFirst { corners.formUnion([.layerMinXMinYCorner, .layerMaxXMinYCorner]) }
            if info.isLast { corners.formUnion([.layerMinXMaxYCorner, .layerMaxXMaxYCorner]) }
        }
        let radius: CGFloat = corners.isEmpty ? 0 : info.appearance == .sidebar ? look.style.sidebar == nil ? 10 : look.sidebarRadius : look.groupRadius
        let masked: CACornerMask = corners.isEmpty ? [.layerMinXMinYCorner, .layerMaxXMinYCorner, .layerMinXMaxYCorner, .layerMaxXMaxYCorner] : corners
        if layer.cornerRadius != radius { layer.cornerRadius = radius }
        if layer.maskedCorners != masked { layer.maskedCorners = masked }
        _backgroundConfigurationView?._listCorners = (radius, masked)
    }

    /// The content's height at the width left between the accessories; list rows are at least as
    /// tall as the theme says (44 points on iOS; headers and footers fit their text).
    open override func sizeThatFits(_ size: CGSize) -> CGSize {
        let widths = _accessoryWidths(_shownAccessories())
        let contentWidth = max(0, size.width - widths.leading - widths.trailing)
        var height: CGFloat = 0
        if let view = _contentConfigurationView {
            height = view.sizeThatFits(CGSize(width: contentWidth, height: size.height)).height
        } else {
            height = contentView.subviews.isEmpty ? 0 : contentView.systemLayoutSizeFitting(CGSize(width: contentWidth, height: 0),
                                                                                         withHorizontalFittingPriority: .required,
                                                                                         verticalFittingPriority: .fittingSizeLevel).height
        }
        for v in _accessoryViews where v.accessory._isDisplayed(editing: _isEditing) { height = max(height, v.naturalSize.height + 8) }
        if _listInfo?.role ?? .cell == .cell {
            let lines = (_contentConfigurationView as? UIListContentView)?._lineCount(width: contentWidth) ?? 1
            height = max(height, _look.height(lines: lines))
        }
        return CGSize(width: size.width, height: ceil(height))
    }

    // MARK: Default accessory actions

    /// The outline disclosure without an action handler expands or collapses the item through the
    /// diffable data source's section snapshot.
    func _toggleOutline() {
        guard let cv = _axAncestor(UICollectionView.self), let ip = cv.indexPath(for: self) else { return }
        _ = cv._toggleOutline(at: ip)
    }

    /// The delete accessory without an action handler reveals the trailing swipe actions.
    func _revealTrailingSwipeActions() {
        guard let cv = _axAncestor(UICollectionView.self), let ip = cv.indexPath(for: self) else { return }
        cv._revealSwipeActions(at: ip, leading: false)
    }

    // MARK: @generated stubs begin UICollectionViewListCell
    // MARK: @generated stubs end
}

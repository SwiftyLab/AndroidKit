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

// The menu UIKit draws for context menus, button and bar button menus (MenuPresentation.swift places it):
// iOS's look, with iOS's metrics. A rounded panel of 44-point rows (title, optional subtitle, trailing image),
// checkmarks on the leading side for elements that are on, a hairline between rows and an 8-point gap
// between inline groups, red destructive elements, submenus that expand in place, rows of tiles for inline
// menus with small or medium elements, and palettes. Android draws no blur under it, so the panel is a
// nearly opaque fill. The theme has the sizes and colors (`UITheme.Controls.Menu`): Material's menus have images before
// the titles, no lines between rows, and a line between groups.

extension UITheme.Controls.Menu {
    /// From a row's side to its title where the group has images or checkmarks before the titles.
    var _titleIndent: CGFloat { images == .leading ? padding + imageSize + imageSpacing : 44 }
    /// The checkmarks and arrows.
    var _glyphSize: CGFloat { images == .leading ? 18 : 14 }
}

// MARK: - Glyphs

/// The menu's small glyphs, drawn as strokes (Android has no SF Symbols).
final class _MenuGlyphView: UIView {
    enum Glyph { case checkmark, chevronRight, chevronDown, chevronLeft, ellipsis }
    var glyph: Glyph { didSet { setNeedsDisplay() } }
    var color: UIColor = .label { didSet { setNeedsDisplay() } }
    var lineWidth: CGFloat = 2

    init(_ glyph: Glyph, frame: CGRect = .zero) {
        self.glyph = glyph
        super.init(frame: frame)
        isOpaque = false
        backgroundColor = .clear
        isUserInteractionEnabled = false
        contentMode = .redraw
    }

    required init?(coder: NSCoder) {
        glyph = .checkmark
        super.init(coder: coder)
    }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let b = bounds
        ctx.setStrokeColor(color.cgColor)
        ctx.setFillColor(color.cgColor)
        ctx.setLineWidth(lineWidth)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        let w = b.width, h = b.height
        switch glyph {
        case .checkmark:
            ctx.addLines(between: [CGPoint(x: w * 0.12, y: h * 0.55), CGPoint(x: w * 0.4, y: h * 0.82), CGPoint(x: w * 0.88, y: h * 0.18)])
        case .chevronRight:
            ctx.addLines(between: [CGPoint(x: w * 0.35, y: h * 0.18), CGPoint(x: w * 0.68, y: h * 0.5), CGPoint(x: w * 0.35, y: h * 0.82)])
        case .chevronLeft:
            ctx.addLines(between: [CGPoint(x: w * 0.65, y: h * 0.18), CGPoint(x: w * 0.32, y: h * 0.5), CGPoint(x: w * 0.65, y: h * 0.82)])
        case .chevronDown:
            ctx.addLines(between: [CGPoint(x: w * 0.18, y: h * 0.35), CGPoint(x: w * 0.5, y: h * 0.68), CGPoint(x: w * 0.82, y: h * 0.35)])
        case .ellipsis:
            let r = min(w, h) * 0.09
            for i in 0..<3 {
                let x = w * (0.25 + 0.25 * CGFloat(i))
                ctx.fillEllipse(in: CGRect(x: x - r, y: h / 2 - r, width: 2 * r, height: 2 * r))
            }
            return
        }
        ctx.strokePath()
    }
}

// MARK: - Model

/// One row, tile or palette item: an element, or a row of the menu's own (a submenu's header, loading).
@MainActor final class _MenuEntry {
    enum Kind {
        case leaf
        case submenu(UIMenu)
        /// The header of an expanded submenu: tapping it collapses the submenu.
        case collapse
        case loading
    }

    let element: UIMenuElement?
    let kind: Kind
    /// The menu the element is in, for `.singleSelection`.
    weak var parent: UIMenu?

    init(element: UIMenuElement?, kind: Kind, parent: UIMenu?) {
        self.element = element
        self.kind = kind
        self.parent = parent
    }

    var leaf: (any UIMenuLeaf)? { element as? any UIMenuLeaf }

    var title: String {
        switch kind {
        case .loading: return "Loading…"
        default: return element?.title ?? ""
        }
    }

    var subtitle: String? {
        guard let s = element?.subtitle, !s.isEmpty else { return nil }
        return s
    }

    var image: UIImage? {
        guard element?.preferredImageVisibility != .hidden else { return nil }
        if let leaf, leaf.state == .on, let selected = leaf.selectedImage { return selected }
        return element?.image
    }

    var attributes: UIMenuElement.Attributes {
        if let leaf { return leaf.attributes }
        if case .submenu(let menu) = kind, menu.options.contains(.destructive) { return .destructive }
        return []
    }

    var isDisabled: Bool {
        if case .loading = kind { return true }
        return attributes.contains(.disabled)
    }

    var isDestructive: Bool { attributes.contains(.destructive) }
    var isOn: Bool { leaf?.state == .on }
    var isMixed: Bool { leaf?.state == .mixed }
}

/// A run of entries drawn one way.
@MainActor enum _MenuSection {
    case rows(header: String?, [_MenuEntry])
    case tiles([_MenuEntry], size: UIMenu.ElementSize)
    case palette([_MenuEntry])

    var entries: [_MenuEntry] {
        switch self {
        case .rows(_, let e), .tiles(let e, _), .palette(let e): e
        }
    }
}

/// Turns a menu into sections, loading deferred elements (each once per presentation, or from their cache).
@MainActor final class _MenuModel {
    /// Called when a deferred element's elements arrive later.
    var onChange: (() -> Void)?
    private var loaded: [ObjectIdentifier: [UIMenuElement]] = [:]
    private var pending: Set<ObjectIdentifier> = []

    func sections(for menu: UIMenu) -> [_MenuSection] {
        var sections: [_MenuSection] = []
        appendSections(of: menu, header: nil, to: &sections)
        return sections.filter { !$0.entries.isEmpty || { if case .rows(let h, _) = $0 { return h != nil } else { return false } }($0) }
    }

    private func elements(of menu: UIMenu) -> [UIMenuElement] {
        var result: [UIMenuElement] = []
        for child in menu.children {
            if let deferred = child as? UIDeferredMenuElement {
                result += elements(of: deferred)
            } else {
                result.append(child)
            }
        }
        return result
    }

    /// A deferred element's elements, or a loading placeholder (the deferred element itself) until they come.
    private func elements(of deferred: UIDeferredMenuElement) -> [UIMenuElement] {
        let key = ObjectIdentifier(deferred)
        if let done = loaded[key] { return done }
        if !pending.contains(key) {
            pending.insert(key)
            var sync: [UIMenuElement]?
            var returned = false
            deferred._load { [weak self] elements in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.loaded[key] = elements
                    self.pending.remove(key)
                    if returned { self.onChange?() } else { sync = elements }
                }
            }
            returned = true
            if let sync { return sync }
        }
        return [deferred]
    }

    private func appendSections(of menu: UIMenu, header: String?, to sections: inout [_MenuSection]) {
        var rows: [_MenuEntry] = []
        var rowHeader = header
        func flush() {
            if !rows.isEmpty || rowHeader != nil { sections.append(.rows(header: rowHeader, rows)) }
            rows = []
            rowHeader = nil
        }
        for child in elements(of: menu) {
            if let leaf = child as? any UIMenuLeaf, leaf.attributes.contains(.hidden) { continue }
            if child is UIDeferredMenuElement {
                rows.append(_MenuEntry(element: child, kind: .loading, parent: menu))
            } else if let sub = child as? UIMenu {
                if sub.options.contains(.displayAsPalette) {
                    flush()
                    sections.append(.palette(elements(of: sub).filter { !($0 is UIMenu) }.map { _MenuEntry(element: $0, kind: .leaf, parent: sub) }))
                } else if sub.options.contains(.displayInline) {
                    flush()
                    if sub.preferredElementSize == .small || sub.preferredElementSize == .medium {
                        let entries = elements(of: sub).compactMap { e -> _MenuEntry? in
                            if let leaf = e as? any UIMenuLeaf, leaf.attributes.contains(.hidden) { return nil }
                            return _MenuEntry(element: e, kind: e is UIMenu ? .submenu(e as! UIMenu) : .leaf, parent: sub)
                        }
                        sections.append(.tiles(entries, size: sub.preferredElementSize))
                    } else {
                        appendSections(of: sub, header: sub.title.isEmpty ? nil : sub.title, to: &sections)
                    }
                } else {
                    rows.append(_MenuEntry(element: sub, kind: .submenu(sub), parent: menu))
                }
            } else {
                rows.append(_MenuEntry(element: child, kind: .leaf, parent: menu))
            }
        }
        flush()
    }
}

// MARK: - Rows

/// One row of the menu: highlightable, with its labels, image and glyphs.
final class _MenuRowView: UIView {
    let entry: _MenuEntry
    let titleLabel = UILabel()
    let subtitleLabel = UILabel()
    var imageView: UIImageView?
    var leadingGlyph: _MenuGlyphView?
    var trailingGlyph: _MenuGlyphView?
    let indented: Bool
    private let style: UITheme.Controls.Menu
    var activate: (() -> Void)?

    init(entry: _MenuEntry, indented: Bool, groupHasImages: Bool = false, maximumTitleLines: Int,
         style: UITheme.Controls.Menu = UITheme.current._control(\.menu)) {
        self.entry = entry
        self.indented = indented
        self.style = style
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        let disabled = entry.isDisabled
        let color = (disabled ? style.disabledContent : entry.isDestructive ? style.destructive : style.content).dynamic
        let iconColor = disabled || entry.isDestructive ? color : style.icon.dynamic
        titleLabel.text = entry.title
        titleLabel.textColor = { if case .loading = entry.kind { return style.secondaryContent.dynamic } else { return color } }()
        titleLabel.font = { if case .collapse = entry.kind { return style.submenuHeader._font } else { return style.title._font } }()
        titleLabel.numberOfLines = maximumTitleLines
        addSubview(titleLabel)
        if let subtitle = entry.subtitle {
            subtitleLabel.text = subtitle
            subtitleLabel.font = style.subtitle._font
            subtitleLabel.textColor = (disabled ? style.disabledContent : style.secondaryContent).dynamic
            subtitleLabel.numberOfLines = 2
            addSubview(subtitleLabel)
        }
        if let image = entry.image {
            let iv = UIImageView(image: image)
            iv.contentMode = .scaleAspectFit
            iv.tintColor = iconColor
            addSubview(iv)
            imageView = iv
        }
        if entry.isOn || entry.isMixed {
            let g = _MenuGlyphView(entry.isOn ? .checkmark : .ellipsis)
            g.color = iconColor
            addSubview(g)
            if style.images == .leading, groupHasImages { trailingGlyph = g } else { leadingGlyph = g }
        }
        switch entry.kind {
        case .submenu:
            let g = _MenuGlyphView(.chevronRight)
            g.color = (disabled ? style.disabledContent : style.submenuIcon).dynamic
            addSubview(g)
            trailingGlyph = g
        case .collapse:
            let g = _MenuGlyphView(.chevronDown)
            g.color = style.icon.dynamic
            addSubview(g)
            trailingGlyph = g
        default: break
        }
        isAccessibilityElement = true
        accessibilityLabel = [entry.title, entry.subtitle].compactMap { $0 }.joined(separator: ", ")
        var traits: UIAccessibilityTraits = .button
        if entry.isOn { traits.insert(.selected) }
        if disabled { traits.insert(.notEnabled) }
        accessibilityTraits = traits
    }

    required init?(coder: NSCoder) { fatalError("not archivable") }

    /// The row's height at a width.
    func height(for width: CGFloat) -> CGFloat {
        let textWidth = titleWidth(for: width)
        let titleHeight = titleLabel.sizeThatFits(CGSize(width: textWidth, height: .greatestFiniteMagnitude)).height
        var h = max(22, titleHeight)
        if entry.subtitle != nil {
            h += 2 + subtitleLabel.sizeThatFits(CGSize(width: textWidth, height: .greatestFiniteMagnitude)).height
        }
        return max(style.rowHeight, ceil(h + 22))
    }

    private func titleWidth(for width: CGFloat) -> CGFloat {
        max(10, width - leading - trailing)
    }

    private var leading: CGFloat { indented ? style._titleIndent : style.padding }
    private var trailing: CGFloat {
        let hasTrailing = trailingGlyph != nil || imageView != nil && style.images == .trailing
        return style.padding + (hasTrailing ? style.imageSize + style.imageSpacing : 0)
    }

    /// The width that has the titles on one line.
    var naturalWidth: CGFloat {
        let labels = entry.subtitle == nil ? [titleLabel] : [titleLabel, subtitleLabel]
        return leading + trailing + (labels.map { ceil($0.sizeThatFits(CGSize(width: 10000, height: 100)).width) }.max() ?? 0)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let b = bounds
        let leading = leading
        let w = titleWidth(for: b.width)
        let th = titleLabel.sizeThatFits(CGSize(width: w, height: .greatestFiniteMagnitude)).height
        let sh = entry.subtitle != nil ? subtitleLabel.sizeThatFits(CGSize(width: w, height: .greatestFiniteMagnitude)).height + 2 : 0
        let top = ((b.height - th - sh) / 2).rounded()
        titleLabel.frame = CGRect(x: leading, y: top, width: w, height: th)
        if entry.subtitle != nil { subtitleLabel.frame = CGRect(x: leading, y: top + th + 2, width: w, height: sh - 2) }
        let s = style.imageSize, g = style._glyphSize
        imageView?.frame = CGRect(x: style.images == .leading ? style.padding : b.width - style.padding - s, y: (b.height - s) / 2, width: s, height: s)
        trailingGlyph?.frame = CGRect(x: b.width - style.padding - g, y: (b.height - g) / 2, width: g, height: g)
        if style.images == .leading {
            leadingGlyph?.frame = CGRect(x: style.padding + (s - g) / 2, y: (b.height - g) / 2, width: g, height: g)
        } else {
            leadingGlyph?.frame = CGRect(x: 16, y: top + (min(th, 22) - g) / 2 + 1, width: g, height: g)
        }
        // Right to left, the row mirrors: checkmark and titles on the right, image and chevron on the left.
        let rightToLeft = effectiveUserInterfaceLayoutDirection == .rightToLeft
        if rightToLeft {
            for v in [titleLabel, subtitleLabel, imageView, trailingGlyph, leadingGlyph] {
                guard let v, v.superview === self else { continue }
                v.frame.origin.x = b.width - v.frame.maxX
            }
        }
        titleLabel.textAlignment = rightToLeft ? .right : .left
        subtitleLabel.textAlignment = rightToLeft ? .right : .left
        if case .submenu = entry.kind, let chevron = trailingGlyph {
            let glyph: _MenuGlyphView.Glyph = rightToLeft ? .chevronLeft : .chevronRight
            if chevron.glyph != glyph { chevron.glyph = glyph }
        }
    }

    override func accessibilityActivate() -> Bool {
        activate?()
        return true
    }
}

/// A tile of a small or medium inline menu, or a palette's item.
final class _MenuTileView: UIView {
    let entry: _MenuEntry
    var activate: (() -> Void)?
    private let label = UILabel()
    private var imageView: UIImageView?
    let isPalette: Bool
    let showsTitle: Bool
    private let style: UITheme.Controls.Menu

    init(entry: _MenuEntry, palette: Bool, size: UIMenu.ElementSize, style: UITheme.Controls.Menu) {
        self.entry = entry
        self.style = style
        isPalette = palette
        let image = entry.image
        showsTitle = !palette && (image == nil || size == .medium)
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        let color = (entry.isDisabled ? style.disabledContent : entry.isDestructive ? style.destructive : style.content).dynamic
        if let image {
            let iv = UIImageView(image: image)
            iv.contentMode = .scaleAspectFit
            iv.tintColor = color
            addSubview(iv)
            imageView = iv
        }
        if showsTitle || image == nil {
            label.text = entry.title
            label.font = (image == nil && !palette ? style.title : style.header)._font
            label.textColor = color
            label.textAlignment = .center
            label.numberOfLines = 1
            addSubview(label)
        }
        if palette {
            layer.cornerRadius = 18
            if entry.isOn {
                layer.borderWidth = 2
                layer.borderColor = UIColor.label.withAlphaComponent(0.5).cgColor
            }
        }
        isAccessibilityElement = true
        accessibilityLabel = entry.title
        var traits: UIAccessibilityTraits = .button
        if entry.isOn { traits.insert(.selected) }
        if entry.isDisabled { traits.insert(.notEnabled) }
        accessibilityTraits = traits
    }

    required init?(coder: NSCoder) { fatalError("not archivable") }

    override func layoutSubviews() {
        super.layoutSubviews()
        let b = bounds
        let s = style.imageSize
        if let imageView {
            if showsTitle {
                imageView.frame = CGRect(x: (b.width - s) / 2, y: b.height / 2 - s - 1, width: s, height: s)
                label.frame = CGRect(x: 4, y: b.height / 2 + 4, width: b.width - 8, height: 16)
            } else {
                imageView.frame = CGRect(x: (b.width - s) / 2, y: (b.height - s) / 2, width: s, height: s)
            }
        } else {
            label.frame = b.insetBy(dx: 4, dy: 0)
        }
    }

    override func accessibilityActivate() -> Bool {
        activate?()
        return true
    }
}

// MARK: - The panel

/// The menu's rounded panel: its rows in a scroll view, highlighted under the finger, with a submenu
/// expanding in place.
final class _MenuPanelView: UIView {
    private let model = _MenuModel()
    private(set) var rootMenu: UIMenu
    /// Submenus expanded, innermost last.
    private var expanded: [UIMenu] = []
    let scrollView = UIScrollView()
    private let content = _MenuTouchSurface()
    /// An expanded submenu's header row, which keeps its tint.
    private weak var collapseRow: UIView?
    private var items: [(view: UIView, entry: _MenuEntry)] = []
    private var highlighted: UIView?
    private(set) var contentHeight: CGFloat = 0
    var onActivate: ((_MenuEntry) -> Void)?
    /// Called when the content's height changes (a submenu expanded, deferred elements arrived).
    var onResize: (() -> Void)?
    private let selectionFeedback = UISelectionFeedbackGenerator()

    init(menu: UIMenu) {
        rootMenu = menu
        super.init(frame: .zero)
        applyStyle()
        clipsToBounds = true
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.alwaysBounceVertical = false
        addSubview(scrollView)
        scrollView.addSubview(content)
        content.panel = self
        model.onChange = { [weak self] in self?.rebuild() }
        rebuild()
    }

    required init?(coder: NSCoder) { fatalError("not archivable") }

    private(set) var style = UITheme.current._control(\.menu)

    private func applyStyle() {
        let theme = traitCollection.theme
        style = theme._control(\.menu)
        backgroundColor = style.background.dynamic
        layer.cornerRadius = theme.shapes.radius(style.corner, for: CGSize(width: style.minimumWidth, height: style.rowHeight))
        bounds.size.width = style.minimumWidth
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        guard style != traitCollection.theme._control(\.menu) else { return }
        applyStyle()
        rebuild()
        onResize?()
    }

    /// The width for the rows in a space, after laying them out for it.
    func fit(in width: CGFloat) -> CGFloat {
        guard style.minimumWidth < style.maximumWidth else { return min(style.minimumWidth, width) }
        let content = max(headerWidth, items.compactMap { ($0.view as? _MenuRowView)?.naturalWidth }.max() ?? 0)
        let fitting = min(width, max(style.minimumWidth, min(style.maximumWidth, max(content, tilesWidth))))
        if bounds.width != fitting {
            bounds.size.width = fitting
            isFitting = true
            rebuild()
            isFitting = false
        }
        return fitting
    }

    private var isFitting = false
    private var headerWidth: CGFloat = 0
    /// What a row of tiles or a palette asks for: a touch target for each.
    private var tilesWidth: CGFloat = 0

    func replaceMenu(_ menu: UIMenu) {
        rootMenu = menu
        expanded = []
        rebuild()
    }

    var currentMenu: UIMenu { expanded.last ?? rootMenu }

    func toggle(_ submenu: UIMenu) {
        if let i = expanded.firstIndex(where: { $0 === submenu }) { expanded.removeSubrange(i...) } else { expanded.append(submenu) }
        rebuild()
    }

    func collapse() {
        guard !expanded.isEmpty else { return }
        expanded.removeLast()
        rebuild()
    }

    /// Lays the rows out again (after a state change, a submenu or deferred elements).
    func rebuild() {
        for v in content.subviews { v.removeFromSuperview() }
        items = []
        highlighted = nil
        let width = bounds.width > 0 ? bounds.width : style.minimumWidth, style = style
        (headerWidth, tilesWidth) = (0, 0)
        var y = style.verticalPadding
        let lines = (rootMenu.displayPreferences?.maximumNumberOfTitleLines).flatMap { $0 > 0 ? $0 : nil } ?? 2
        func hairline(at y: CGFloat, inset: CGFloat = 0) {
            guard let color = style.separator else { return }
            let line = UIView(frame: CGRect(x: inset, y: y, width: width - inset, height: 1 / max(1, UIScreen.main.scale)))
            line.backgroundColor = color.dynamic
            content.addSubview(line)
        }
        func gap() {
            if let band = style.groupBand {
                let g = UIView(frame: CGRect(x: 0, y: y, width: width, height: style.groupGap))
                g.backgroundColor = band.dynamic
                content.addSubview(g)
            }
            if let line = style.groupLine {
                let l = UIView(frame: CGRect(x: 0, y: y + (style.groupGap - 1) / 2, width: width, height: 1))
                l.backgroundColor = line.dynamic
                content.addSubview(l)
            }
            y += style.groupGap
        }
        func addRow(_ entry: _MenuEntry, indented: Bool, groupHasImages: Bool = false) {
            let row = _MenuRowView(entry: entry, indented: indented, groupHasImages: groupHasImages, maximumTitleLines: lines, style: style)
            let h = row.height(for: width)
            row.frame = CGRect(x: 0, y: y, width: width, height: h)
            row.activate = { [weak self] in self?.onActivate?(entry) }
            content.addSubview(row)
            items.append((row, entry))
            y += h
        }

        let menu = currentMenu
        // The menu's title, as a header.
        let title = expanded.isEmpty ? rootMenu.title : ""
        if !title.isEmpty {
            let header = UILabel()
            header.text = title
            header.font = style.header._font
            header.textColor = style.secondaryContent.dynamic
            header.numberOfLines = 2
            let inner = width - 2 * style.padding
            let h = header.sizeThatFits(CGSize(width: inner, height: 100)).height
            header.frame = CGRect(x: style.padding, y: y + 10, width: inner, height: h)
            headerWidth = ceil(header.sizeThatFits(CGSize(width: 10000, height: 100)).width) + 2 * style.padding
            content.addSubview(header)
            y += h + 20
            hairline(at: y - 1 / max(1, UIScreen.main.scale))
        }
        // An expanded submenu shows its parent's row as a header that collapses it.
        if let sub = expanded.last {
            let collapse = _MenuEntry(element: sub, kind: .collapse, parent: nil)
            addRow(collapse, indented: style.images == .leading && collapse.image != nil)
            let header = items.last!.view
            header.backgroundColor = style.submenuHeaderBackground.dynamic
            if header.frame.minY < 1 {
                // The panel's rounded corners don't clip through its scroll view, so the header rounds its own.
                header.layer.cornerRadius = layer.cornerRadius
                header.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
            }
            collapseRow = header
            gap()
        }
        let sections = model.sections(for: menu)
        for (i, section) in sections.enumerated() {
            if i > 0 { gap() }
            switch section {
            case .rows(let header, let entries):
                if let header {
                    let label = UILabel()
                    label.text = header
                    label.font = style.header._font
                    label.textColor = style.secondaryContent.dynamic
                    label.frame = CGRect(x: style.padding, y: y + 8, width: width - 2 * style.padding, height: 18)
                    headerWidth = max(headerWidth, ceil(label.sizeThatFits(CGSize(width: 10000, height: 100)).width) + 2 * style.padding)
                    content.addSubview(label)
                    y += 32
                    if !entries.isEmpty { hairline(at: y - 0.5) }
                }
                let indented = entries.contains { $0.isOn || $0.isMixed } || (entries.first?.parent?.options.contains(.singleSelection) ?? false)
                let hasImages = style.images == .leading && entries.contains { $0.image != nil }
                for (k, entry) in entries.enumerated() {
                    if k > 0 { hairline(at: y) }
                    addRow(entry, indented: indented || hasImages, groupHasImages: hasImages)
                }
            case .tiles, .palette:
                let entries = section.entries
                let palette: Bool = { if case .palette = section { return true }; return false }()
                let size: UIMenu.ElementSize = { if case .tiles(_, let s) = section { return s }; return .small }()
                let h: CGFloat = palette ? 52 : size == .medium ? 68 : 52
                let count = max(1, entries.count)
                tilesWidth = max(tilesWidth, CGFloat(count) * (palette ? 52 : 64))
                let tileWidth = palette ? min(52, width / CGFloat(count)) : width / CGFloat(count)
                let startX = palette ? (width - tileWidth * CGFloat(count)) / 2 : 0
                for (k, entry) in entries.enumerated() {
                    let tile = _MenuTileView(entry: entry, palette: palette, size: size, style: style)
                    let x = startX + CGFloat(k) * tileWidth
                    tile.frame = palette ? CGRect(x: x + (tileWidth - 36) / 2, y: y + 8, width: 36, height: 36)
                        : CGRect(x: x, y: y, width: tileWidth, height: h)
                    tile.activate = { [weak self] in self?.onActivate?(entry) }
                    content.addSubview(tile)
                    items.append((tile, entry))
                    if !palette, k > 0, let separator = style.separator {
                        let line = UIView(frame: CGRect(x: x, y: y, width: 1 / max(1, UIScreen.main.scale), height: h))
                        line.backgroundColor = separator.dynamic
                        content.addSubview(line)
                    }
                }
                y += h
            }
        }
        y += style.verticalPadding
        content.frame = CGRect(x: 0, y: 0, width: width, height: y)
        scrollView.contentSize = CGSize(width: width, height: y)
        let changed = contentHeight != y
        contentHeight = y
        if changed, !isFitting { onResize?() }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        scrollView.frame = bounds
        scrollView.isScrollEnabled = contentHeight > bounds.height + 0.5
        if abs(content.frame.width - bounds.width) > 0.5 { rebuild() }
    }

    // MARK: Touches

    /// The row or tile under a point in the panel.
    func item(at point: CGPoint) -> (view: UIView, entry: _MenuEntry)? {
        let p = convert(point, to: content)
        return items.first { $0.view.frame.contains(p) }
    }

    func setHighlight(_ view: UIView?, feedback: Bool = false) {
        guard view !== highlighted else { return }
        let hasRipples = traitCollection.theme._motion(\.ripples)
        if let highlighted { _Ripple.release(highlighted) }
        if let old = highlighted { old.backgroundColor = old === collapseRow ? style.submenuHeaderBackground.dynamic : .clear }
        if let view, let entry = items.first(where: { $0.view === view })?.entry, !entry.isDisabled {
            highlighted = view
            if hasRipples { _Ripple.press(view, color: style.highlight.dynamic) } else { view.backgroundColor = style.highlight.dynamic }
            if feedback { selectionFeedback.selectionChanged() }
        } else {
            highlighted = nil
        }
    }

    /// Follows a finger that came from elsewhere (the long press that opened a context menu, the touch on a
    /// button): highlights what's under it, and on `ended` picks it.
    func track(_ pointInPanel: CGPoint, ended: Bool) {
        let hit = bounds.contains(pointInPanel) ? item(at: pointInPanel) : nil
        setHighlight(hit?.view, feedback: !ended)
        if ended {
            setHighlight(nil)
            if let hit, !hit.entry.isDisabled { onActivate?(hit.entry) }
        }
    }

}

/// The scroll view's touches reach the panel through this view, its only touchable descendant.
final class _MenuTouchSurface: UIView {
    weak var panel: _MenuPanelView?

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let panel, let t = touches.first else { return }
        panel.setHighlight(panel.item(at: t.location(in: panel))?.view)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let panel, let t = touches.first else { return }
        let p = t.location(in: panel)
        panel.setHighlight(panel.bounds.contains(p) ? panel.item(at: p)?.view : nil, feedback: true)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let panel, let t = touches.first else { return }
        let p = t.location(in: panel)
        panel.setHighlight(nil)
        if panel.bounds.contains(p), let hit = panel.item(at: p), !hit.entry.isDisabled { panel.onActivate?(hit.entry) }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        panel?.setHighlight(nil)
    }
}

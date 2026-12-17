import Foundation
import CoreGraphics
import QuartzCore

// The theme's list style (`UITheme.Controls.List`), worked out once for each theme. Tables and cells compare looks by
// identity, so that a row on screen does nothing for its theme while it scrolls.

final class _ListLook: @unchecked Sendable {
    let theme: UITheme
    let style: UITheme.Controls.List
    /// The radii of inset grouped sections. Rows aren't measured against them: `full` is half of a row with one line.
    let groupRadius: CGFloat
    let segmentRadius: CGFloat
    let activeRadius: CGFloat
    let sidebarRadius: CGFloat
    let selectedColor: UIColor?
    let draggedColor: UIColor?
    private let pressedOpacity: CGFloat
    /// Whether a ripple shows presses (`press(_:isPressed:)`), and not the row's background.
    let hasRipples: Bool
    private let focusedOpacity: CGFloat

    private init(_ theme: UITheme) {
        self.theme = theme
        let style = theme._control(\.list), shapes = theme.shapes, states = theme._control(\.stateLayer)
        self.style = style
        func radius(_ corner: UITheme.Corner?) -> CGFloat { corner.map { shapes.radius($0, for: CGSize(width: 1000, height: style.height)) } ?? 0 }
        groupRadius = radius(style.groupCorner)
        segmentRadius = radius(style.segments?.corner)
        activeRadius = radius(style.segments?.activeCorner)
        sidebarRadius = radius(style.sidebar?.corner)
        selectedColor = style.selection?.container.dynamic
        draggedColor = style.selection?.dragged.dynamic
        (pressedOpacity, focusedOpacity) = (states.pressed, states.focused)
        hasRipples = style.selection != nil && states.pressed > 0 && theme._motion(\.ripples)
        let probe = UITraitCollection { $0.userInterfaceStyle = .light; $0.theme = theme }
        self.probe = probe
        labelColors = [UIColor.label, .secondaryLabel].map { $0.resolvedColor(with: probe) }
    }

    /// The last few themes' looks: a screen seldom has more than one or two.
    private static let looks = _Locked<[_ListLook]>([])

    static func of(_ theme: UITheme) -> _ListLook {
        if let look = looks.value.first(where: { $0.theme == theme }) { return look }
        let look = _ListLook(theme)
        looks.withLock { $0 = [look] + $0.prefix(3) }
        return look
    }

    @MainActor static func of(_ view: UIView) -> _ListLook { of(view.traitCollection.theme) }

    // MARK: States

    /// A row's background in a state of it, or nil where it's `base`: its container with the state layer over it.
    func background(for state: UICellConfigurationState, over base: UIColor?, selected: UIColor? = nil) -> UIColor? {
        background(isSelected: state.isSelected, isHighlighted: state.isHighlighted, isFocused: state.isFocused, isDragged: state.isReordering,
                   over: base, selected: selected)
    }

    func background(isSelected: Bool, isHighlighted: Bool, isFocused: Bool, isDragged: Bool, over base: UIColor?, selected: UIColor? = nil) -> UIColor? {
        guard let selection = style.selection else { return nil }
        let container = isDragged ? draggedColor : isSelected ? selected ?? selectedColor : nil
        let opacity = isHighlighted && !hasRipples ? pressedOpacity : isFocused ? focusedOpacity : 0
        guard opacity > 0 else { return container }
        let layer = selection.layer
        return UIColor(dynamicProvider: { traits in
            let top = layer.resolved(with: traits)
            guard let bottom = (container ?? base)?.resolvedColor(with: traits), bottom._a > 0 else { return top.withAlphaComponent(top._a * opacity) }
            let a = top._a * opacity
            func mix(_ over: CGFloat, _ under: CGFloat) -> CGFloat { over * a + under * (1 - a) }
            return UIColor(red: mix(top._r, bottom._r), green: mix(top._g, bottom._g), blue: mix(top._b, bottom._b), alpha: bottom._a)
        })
    }

    /// Shows a press of a row with a ripple over its background, which is a view of its own or the row itself, behind
    /// `content`.
    @MainActor func press(_ background: UIView, isPressed: Bool, behind content: UIView? = nil) {
        // The theme may have changed since it was pressed, so a release doesn't ask it.
        guard isPressed else { return _Ripple.release(background) }
        guard hasRipples, let selection = style.selection else { return }
        let color = selection.layer.resolved(with: background.traitCollection)
        _Ripple.press(background, color: color.withAlphaComponent(color._a * pressedOpacity), behind: content)
    }

    /// The color of what's on a selected or dragged row, where it has one of its own.
    func content(isSelected: Bool, isDragged: Bool) -> UITheme.StyleColor? {
        isDragged ? style.selection?.draggedContent : isSelected ? style.selection?.content : nil
    }

    private let probe: UITraitCollection
    private let labelColors: [UIColor]

    /// Whether a color is `.label` or `.secondaryLabel`, also where the app sets it: on a selected or dragged row, text in
    /// these has the theme's color for that. Each use of them makes another object, so it's their values that tell.
    func isLabelColor(_ color: UIColor) -> Bool { color._provider != nil && labelColors.contains(color.resolvedColor(with: probe)) }

    // MARK: Rows

    /// The smallest height of a row with this many lines of text, one below the other.
    func height(lines: Int) -> CGFloat { lines < 2 ? style.height : lines == 2 ? style.twoLineHeight : style.threeLineHeight }

    /// The corners of an inset grouped section's row, where rows are segments: top left, top right, bottom right, bottom
    /// left. Rows joined by lines only have the section's.
    func corners(isFirst: Bool, isLast: Bool, isActive: Bool, isJoined: Bool) -> SIMD4<Float> {
        if isActive, !isJoined { return SIMD4(repeating: Float(activeRadius)) }
        let inner = isJoined ? 0 : Float(segmentRadius), outer = Float(groupRadius)
        let top = isFirst ? outer : inner, bottom = isLast ? outer : inner
        return SIMD4(top, top, bottom, bottom)
    }

    /// The header's font at the user's text size.
    static func font(_ style: UITheme.Typography.Style) -> UIFont {
        UIFontMetrics(forTextStyle: .subheadline).scaledFont(for: style._font)
    }
}

extension CALayer {
    /// Rounds the corners one by one, or with nil goes back to the same `cornerRadius` for all. Rows do this as they're
    /// laid out, so it only touches what changes.
    @MainActor func _setListCorners(_ radii: SIMD4<Float>?) {
        guard _cornerRadii != radii else { return }
        _cornerRadii = radii
        cornerRadius = CGFloat(radii?.max() ?? 0)
        maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner, .layerMinXMaxYCorner, .layerMaxXMaxYCorner]
    }
}

extension UITheme.Controls.ListContent.TextStyle {
    var font: UIFont {
        switch self {
        case .body: return .preferredFont(forTextStyle: .body)
        case .subheadline: return .preferredFont(forTextStyle: .subheadline)
        case .footnote: return .preferredFont(forTextStyle: .footnote)
        case .caption1: return .preferredFont(forTextStyle: .caption1)
        case .caption2: return .preferredFont(forTextStyle: .caption2)
        }
    }
}

// MARK: - Icons

/// Material's icons for rows' accessories, from its 24-point canvas. What's cut out of a disc or box shows what's behind
/// it, unless `mark` has a color.
enum _ListIcon {
    case chevron, check, info, reorder, delete, insert, menu, boxChecked, boxEmpty

    static let side: CGFloat = 24

    func draw(in ctx: CGContext, bounds: CGRect, color: CGColor, mark: CGColor? = nil) {
        let x = bounds.midX - 12, y = bounds.midY - 12
        func shape(_ points: [(CGFloat, CGFloat)], in path: CGMutablePath) {
            for (i, p) in points.enumerated() {
                let point = CGPoint(x: x + p.0, y: y + p.1)
                if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            path.closeSubpath()
        }
        func rect(_ r: (CGFloat, CGFloat, CGFloat, CGFloat), in path: CGMutablePath) {
            shape([(r.0, r.1), (r.0 + r.2, r.1), (r.0 + r.2, r.1 + r.3), (r.0, r.1 + r.3)], in: path)
        }
        func circle(_ radius: CGFloat, in path: CGMutablePath) {
            path.addEllipse(in: CGRect(x: x + 12 - radius, y: y + 12 - radius, width: 2 * radius, height: 2 * radius))
        }
        func box(_ inset: CGFloat, radius: CGFloat, in path: CGMutablePath) {
            let r = CGRect(x: x + inset, y: y + inset, width: 24 - 2 * inset, height: 24 - 2 * inset)
            if radius > 0 { path.addRoundedRect(in: r, cornerWidth: radius, cornerHeight: radius) } else { path.addRect(r) }
        }
        let path = CGMutablePath(), cut = CGMutablePath()
        switch self {
        case .chevron: shape([(10, 6), (8.59, 7.41), (13.17, 12), (8.59, 16.59), (10, 18), (16, 12)], in: path)
        case .check: shape([(9, 16.17), (4.83, 12), (3.41, 13.41), (9, 19), (21, 7), (19.59, 5.59)], in: path)
        case .menu: shape([(7, 10), (12, 15), (17, 10)], in: path)
        case .reorder:
            rect((4, 9, 16, 2), in: path)
            rect((4, 13, 16, 2), in: path)
        case .info:
            circle(10, in: path)
            circle(8, in: path)
            rect((11, 7, 2, 2), in: path)
            rect((11, 11, 2, 6), in: path)
        case .delete:
            circle(10, in: path)
            rect((7, 11, 10, 2), in: cut)
        case .insert:
            circle(10, in: path)
            shape([(13, 7), (11, 7), (11, 11), (7, 11), (7, 13), (11, 13), (11, 17), (13, 17), (13, 13), (17, 13), (17, 11), (13, 11)], in: cut)
        case .boxChecked:
            box(3, radius: 2, in: path)
            shape([(10, 17), (5, 12), (6.41, 10.59), (10, 14.17), (17.59, 6.58), (19, 8)], in: cut)
        case .boxEmpty:
            box(3, radius: 2, in: path)
            box(5, radius: 0, in: path)
        }
        ctx.setFillColor(color)
        ctx.beginPath()
        ctx.addPath(path)
        if mark == nil { ctx.addPath(cut) }
        ctx.fillPath(using: .evenOdd)
        guard let mark, !cut.isEmpty else { return }
        ctx.setFillColor(mark)
        ctx.beginPath()
        ctx.addPath(cut)
        ctx.fillPath()
    }
}

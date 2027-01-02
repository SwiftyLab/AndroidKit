// Layout-related values: the associated types the built-in layouts spell out, a layout's subviews' direction,
// and small alignment and behavior values.

import Foundation
import CoreGraphics

extension HStackLayout {
    public typealias Cache = Void
    public typealias AnimatableData = EmptyAnimatableData
}

extension VStackLayout {
    public typealias Cache = Void
    public typealias AnimatableData = EmptyAnimatableData
}

extension ZStackLayout {
    public typealias Cache = Void
    public typealias AnimatableData = EmptyAnimatableData
}

extension AnyLayout {
    public typealias AnimatableData = EmptyAnimatableData
}

extension AnyShape {
    public typealias AnimatableData = EmptyAnimatableData
}

extension EmptyVisualEffect {
    public typealias AnimatableData = EmptyAnimatableData
}

extension LayoutSubviews {
    public typealias Index = Int
    public typealias Indices = Range<LayoutSubviews.Index>
    public typealias Iterator = IndexingIterator<LayoutSubviews>
    public typealias Element = LayoutSubview

    /// The layout direction the subviews are laid out in.
    public var layoutDirection: LayoutDirection {
        guard let first = items.first else { return .leftToRight }
        return MainActor.assumeIsolated { first.node.environment.layoutDirection }
    }
}

extension GeometryProxy {
    /// How far the container's rounded corners reach into this view: none, as Android windows and containers report
    /// no corner shapes to views.
    public var containerCornerInsets: RectangleCornerInsets { RectangleCornerInsets() }
}

extension ContentShapeKinds {
    public typealias RawValue = Int
    public typealias Element = ContentShapeKinds
    public typealias ArrayLiteralElement = ContentShapeKinds
}

extension MatchedGeometryProperties {
    public typealias RawValue = UInt32
    public typealias Element = MatchedGeometryProperties
    public typealias ArrayLiteralElement = MatchedGeometryProperties
}

extension PinnedScrollableViews {
    public typealias RawValue = UInt32
    public typealias Element = PinnedScrollableViews
    public typealias ArrayLiteralElement = PinnedScrollableViews
}

/// How a table column aligns its cells.
public struct TableColumnAlignment: Hashable, Sendable {
    enum Kind: Hashable, Sendable { case automatic, leading, center, trailing, numeric(String?) }
    let kind: Kind

    public static var automatic: TableColumnAlignment { .init(kind: .automatic) }
    public static var leading: TableColumnAlignment { .init(kind: .leading) }
    public static var center: TableColumnAlignment { .init(kind: .center) }
    public static var trailing: TableColumnAlignment { .init(kind: .trailing) }
    /// Numbers, aligned for the locale's numbering system (trailing for left-to-right digits).
    public static var numeric: TableColumnAlignment { .init(kind: .numeric(nil)) }
    public static func numeric(_ numberingSystem: Locale.NumberingSystem) -> TableColumnAlignment {
        .init(kind: .numeric(numberingSystem.identifier))
    }

    /// The horizontal alignment the cells use.
    var horizontal: HorizontalAlignment {
        switch kind {
        case .automatic, .leading: return .leading
        case .center: return .center
        case .trailing, .numeric: return .trailing
        }
    }
}

/// Where a toolbar places its title.
public struct ToolbarTitleAlignment: Hashable, Sendable {
    let raw: Int
    public static let automatic = ToolbarTitleAlignment(raw: 0)
    public static let leading = ToolbarTitleAlignment(raw: 1)
    public static let center = ToolbarTitleAlignment(raw: 2)
}

/// Whether a view activates when something is dragged over it and held.
public struct SpringLoadingBehavior: Hashable, Sendable {
    let raw: Int
    public static let automatic = SpringLoadingBehavior(raw: 0)
    public static let enabled = SpringLoadingBehavior(raw: 1)
    public static let disabled = SpringLoadingBehavior(raw: 2)
}

/// How a symbol's colors are drawn: flat, or with a gradient made from each color.
public struct SymbolColorRenderingMode: Equatable, Sendable {
    let raw: Int
    public static let flat = SymbolColorRenderingMode(raw: 0)
    public static let gradient = SymbolColorRenderingMode(raw: 1)
}

/// The preference views set with `preferredColorScheme(_:)`: the nearest one wins.
public struct PreferredColorSchemeKey: PreferenceKey {
    public typealias Value = ColorScheme?
    public static var defaultValue: ColorScheme? { nil }
    public static func reduce(value: inout PreferredColorSchemeKey.Value, nextValue: () -> PreferredColorSchemeKey.Value) {
        if value == nil { value = nextValue() }
    }
}

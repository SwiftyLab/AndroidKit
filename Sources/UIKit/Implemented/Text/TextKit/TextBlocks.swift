import Foundation
import CoreGraphics
import UIKitFoundationShims
import FoundationNetworking
import QuartzCore
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport

// Paragraph-level text structure that TextKit 1 lays out: tab stops, lists and blocks (boxes and tables).
// The typesetter that uses them is in Typesetter.swift.

// MARK: - Tab stops

open class NSTextTab: NSObject {
    private let _alignment: NSTextAlignment
    private let _location: CGFloat
    private let _options: [NSTextTab.OptionKey: Any]

    public init(textAlignment alignment: NSTextAlignment, location loc: CGFloat, options: [NSTextTab.OptionKey: Any] = [:]) {
        _alignment = alignment
        _location = loc
        _options = options
        super.init()
    }

    public override init() {
        _alignment = .left
        _location = 0
        _options = [:]
        super.init()
    }

    public required init?(coder: NSCoder) {
        _alignment = .left
        _location = 0
        _options = [:]
        super.init()
    }

    open var alignment: NSTextAlignment { _alignment }
    open var location: CGFloat { _location }
    open var options: [NSTextTab.OptionKey: Any] { _options }

    /// The characters a decimal tab aligns on: the locale's decimal separator.
    open class func columnTerminators(for aLocale: Locale?) -> CharacterSet {
        let separator = (aLocale ?? .current).decimalSeparator ?? "."
        return CharacterSet(charactersIn: separator)
    }

    /// The characters this tab's column ends at, if it's a decimal tab.
    var _terminators: CharacterSet? { _options[.columnTerminators] as? CharacterSet }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let o = object as? NSTextTab else { return false }
        return o._alignment == _alignment && o._location == _location && (o._terminators == nil) == (_terminators == nil)
    }

    open override var hash: Int { Int(_location * 64) ^ _alignment.rawValue }

    open override var description: String {
        let a: String
        switch _alignment {
        case .left: a = "L"
        case .right: a = "R"
        case .center: a = "C"
        case .justified: a = "J"
        case .natural: a = "N"
        }
        return "\(_location.formatted)\(a)"
    }

    // MARK: @generated stubs begin NSTextTab
    // MARK: @generated stubs end
}

private extension CGFloat {
    var formatted: String { self == rounded() ? String(Int(self)) : String(Double(self)) }
}

// MARK: - Blocks and tables

open class NSTextBlock: NSObject {
    private var _dimensions: [NSTextBlock.Dimension: (value: CGFloat, type: NSTextBlock.ValueType)] = [:]
    private var _widths: [NSTextBlock.Layer: [CGRectEdge: (value: CGFloat, type: NSTextBlock.ValueType)]] = [:]
    private var _borderColors: [CGRectEdge: UIColor] = [:]

    public override init() { super.init() }
    public required init?(coder: NSCoder) { super.init() }

    open var backgroundColor: UIColor?
    open var verticalAlignment: NSTextBlock.VerticalAlignment = .top

    open var contentWidth: CGFloat { value(for: .width) }
    open var contentWidthValueType: NSTextBlock.ValueType { valueType(for: .width) }

    open func setContentWidth(_ contentWidth: CGFloat, type: NSTextBlock.ValueType) {
        setValue(contentWidth, type: type, for: .width)
    }

    open func setValue(_ value: CGFloat, type: NSTextBlock.ValueType, for dimension: NSTextBlock.Dimension) {
        _dimensions[dimension] = (value, type)
    }

    open func value(for dimension: NSTextBlock.Dimension) -> CGFloat { _dimensions[dimension]?.value ?? 0 }
    open func valueType(for dimension: NSTextBlock.Dimension) -> NSTextBlock.ValueType { _dimensions[dimension]?.type ?? .absolute }

    open func setWidth(_ width: CGFloat, type: NSTextBlock.ValueType, for layer: NSTextBlock.Layer) {
        for edge in [CGRectEdge.minXEdge, .minYEdge, .maxXEdge, .maxYEdge] { setWidth(width, type: type, for: layer, rectEdge: edge) }
    }

    open func setWidth(_ width: CGFloat, type: NSTextBlock.ValueType, for layer: NSTextBlock.Layer, rectEdge: CGRectEdge) {
        _widths[layer, default: [:]][rectEdge] = (width, type)
    }

    open func width(for layer: NSTextBlock.Layer, rectEdge: CGRectEdge) -> CGFloat { _widths[layer]?[rectEdge]?.value ?? 0 }

    open func widthValueType(for layer: NSTextBlock.Layer, rectEdge: CGRectEdge) -> NSTextBlock.ValueType {
        _widths[layer]?[rectEdge]?.type ?? .absolute
    }

    open func setBorderColor(_ color: UIColor?) {
        for edge in [CGRectEdge.minXEdge, .minYEdge, .maxXEdge, .maxYEdge] { setBorderColor(color, rectEdge: edge) }
    }

    open func setBorderColor(_ borderColor: UIColor?, rectEdge: CGRectEdge) { _borderColors[rectEdge] = borderColor }
    open func borderColor(for rectEdge: CGRectEdge) -> UIColor? { _borderColors[rectEdge] }

    /// A layer's width on an edge in points, percentages taken of `reference`.
    func _resolvedWidth(_ layer: NSTextBlock.Layer, _ edge: CGRectEdge, reference: CGFloat) -> CGFloat {
        guard let w = _widths[layer]?[edge] else { return 0 }
        return w.type == .percentage ? reference * w.value / 100 : w.value
    }

    /// A dimension in points (percentages of `reference`), or nil if it isn't set.
    func _resolvedValue(_ dimension: NSTextBlock.Dimension, reference: CGFloat) -> CGFloat? {
        guard let v = _dimensions[dimension], v.value > 0 else { return nil }
        return v.type == .percentage ? reference * v.value / 100 : v.value
    }

    /// Margin, border and padding together on each side.
    func _insets(reference: CGFloat) -> UIEdgeInsets {
        func side(_ e: CGRectEdge) -> CGFloat {
            _resolvedWidth(.margin, e, reference: reference) + _resolvedWidth(.border, e, reference: reference)
                + _resolvedWidth(.padding, e, reference: reference)
        }
        return UIEdgeInsets(top: side(.minYEdge), left: side(.minXEdge), bottom: side(.maxYEdge), right: side(.maxXEdge))
    }

    // MARK: @generated stubs begin NSTextBlock
    // MARK: @generated stubs end
}

open class NSTextTable: NSTextBlock {
    open var numberOfColumns: Int = 0
    open var layoutAlgorithm: NSTextTable.LayoutAlgorithm = .automatic
    open var collapsesBorders = false
    open var hidesEmptyCells = false

    // MARK: @generated stubs begin NSTextTable
    // MARK: @generated stubs end
}

open class NSTextTableBlock: NSTextBlock {
    private let _table: NSTextTable
    private let _row: Int, _rowSpan: Int, _column: Int, _columnSpan: Int

    public init(table: NSTextTable, startingRow row: Int, rowSpan: Int, startingColumn column: Int, columnSpan: Int) {
        _table = table
        _row = max(0, row)
        _rowSpan = max(1, rowSpan)
        _column = max(0, column)
        _columnSpan = max(1, columnSpan)
        super.init()
    }

    public override init() {
        _table = NSTextTable()
        _row = 0; _rowSpan = 1; _column = 0; _columnSpan = 1
        super.init()
    }

    public required init?(coder: NSCoder) {
        _table = NSTextTable()
        _row = 0; _rowSpan = 1; _column = 0; _columnSpan = 1
        super.init(coder: coder)
    }

    open var table: NSTextTable { _table }
    open var startingRow: Int { _row }
    open var rowSpan: Int { _rowSpan }
    open var startingColumn: Int { _column }
    open var columnSpan: Int { _columnSpan }

    // MARK: @generated stubs begin NSTextTableBlock
    // MARK: @generated stubs end
}

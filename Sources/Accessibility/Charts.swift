// Chart descriptors: a chart's axes, series and data points, given to assistive technologies through `AXChart`'s
// `accessibilityChartDescriptor`. On iOS VoiceOver plays them as an Audio Graph. TalkBack has no audio graphs and
// UIKit doesn't read the descriptor (see docs/frameworks/system-frameworks.md), so on Android they hold the chart's
// data for the app's own use, such as `summary` for an accessibility label.
import Foundation
import CoreGraphics

/// An object that describes a chart it draws to assistive technologies.
public protocol AXChart: NSObjectProtocol {
    var accessibilityChartDescriptor: AXChartDescriptor? { get set }
}

/// An axis of a chart: numeric or categorical.
public protocol AXDataAxisDescriptor: NSCopying {
    var title: String { get set }
    var attributedTitle: NSAttributedString { get set }
}

/// A chart: its title, summary, axes and data series.
public class AXChartDescriptor: NSObject, NSCopying {
    /// The order the chart's data reads in.
    public enum ContentDirection: Int, @unchecked Sendable {
        case leftToRight = 0
        case rightToLeft
        case topToBottom
        case bottomToTop
        case radialClockwise
        case radialCounterClockwise
    }

    public var title: String? {
        get { attributedTitle?.string }
        set { attributedTitle = newValue.map { NSAttributedString(string: $0) } }
    }
    @NSCopying public var attributedTitle: NSAttributedString?
    public var summary: String?
    public var contentDirection: AXChartDescriptor.ContentDirection = .leftToRight
    /// Where the chart's data is drawn, in screen coordinates.
    public var contentFrame: CGRect = .zero
    public var series: [AXDataSeriesDescriptor]
    public var xAxis: any AXDataAxisDescriptor
    public var yAxis: AXNumericDataAxisDescriptor?
    public var additionalAxes: [any AXDataAxisDescriptor]

    public convenience init(title: String? = nil, summary: String? = nil, xAxis: any AXDataAxisDescriptor,
                            yAxis: AXNumericDataAxisDescriptor? = nil, additionalAxes: [any AXDataAxisDescriptor] = [],
                            series: [AXDataSeriesDescriptor]) {
        self.init(attributedTitle: title.map { NSAttributedString(string: $0) }, summary: summary, xAxis: xAxis,
                  yAxis: yAxis, additionalAxes: additionalAxes, series: series, designated: ())
    }

    public convenience init(attributedTitle: NSAttributedString? = nil, summary: String? = nil,
                            xAxis: any AXDataAxisDescriptor, yAxis: AXNumericDataAxisDescriptor? = nil,
                            additionalAxes: [any AXDataAxisDescriptor] = [], series: [AXDataSeriesDescriptor]) {
        self.init(attributedTitle: attributedTitle, summary: summary, xAxis: xAxis, yAxis: yAxis,
                  additionalAxes: additionalAxes, series: series, designated: ())
    }

    private init(attributedTitle: NSAttributedString?, summary: String?, xAxis: any AXDataAxisDescriptor,
                 yAxis: AXNumericDataAxisDescriptor?, additionalAxes: [any AXDataAxisDescriptor],
                 series: [AXDataSeriesDescriptor], designated: Void) {
        self.attributedTitle = attributedTitle.map { NSAttributedString(attributedString: $0) }
        self.summary = summary
        self.xAxis = xAxis
        self.yAxis = yAxis
        self.additionalAxes = additionalAxes
        self.series = series
        super.init()
    }

    public func copy(with zone: NSZone? = nil) -> Any {
        let copy = AXChartDescriptor(attributedTitle: attributedTitle, summary: summary,
                                     xAxis: xAxis.copy(with: zone) as? any AXDataAxisDescriptor ?? xAxis,
                                     yAxis: yAxis?.copy(with: zone) as? AXNumericDataAxisDescriptor,
                                     additionalAxes: additionalAxes.map { $0.copy(with: zone) as? any AXDataAxisDescriptor ?? $0 },
                                     series: series.map { $0.copy(with: zone) as? AXDataSeriesDescriptor ?? $0 },
                                     designated: ())
        copy.contentDirection = contentDirection
        copy.contentFrame = contentFrame
        return copy
    }
}

/// A numeric axis: its range, gridlines and how its values are spoken.
public class AXNumericDataAxisDescriptor: NSObject, AXDataAxisDescriptor {
    /// How values are spaced along the axis.
    public enum ScaleType: Int, @unchecked Sendable {
        case linear = 0
        case log10
        case ln
    }

    public var title: String {
        get { attributedTitle.string }
        set { attributedTitle = NSAttributedString(string: newValue) }
    }
    @NSCopying public var attributedTitle: NSAttributedString
    public var scaleType: AXNumericDataAxisDescriptor.ScaleType = .linear
    public var range: ClosedRange<Double>
    public var gridlinePositions: [Double]
    /// Turns a value on the axis into the text spoken for it, e.g. "12 °C".
    public var valueDescriptionProvider: (Double) -> String

    public convenience init(title: String, range: ClosedRange<Double>, gridlinePositions: [Double],
                            valueDescriptionProvider: @escaping (Double) -> String) {
        self.init(attributedTitle: NSAttributedString(string: title), range: range, gridlinePositions: gridlinePositions,
                  valueDescriptionProvider: valueDescriptionProvider)
    }

    public convenience init(attributedTitle: NSAttributedString, range: ClosedRange<Double>, gridlinePositions: [Double],
                            valueDescriptionProvider: @escaping (Double) -> String) {
        self.init(storing: attributedTitle, range: range, gridlinePositions: gridlinePositions,
                  valueDescriptionProvider: valueDescriptionProvider)
    }

    private init(storing attributedTitle: NSAttributedString, range: ClosedRange<Double>, gridlinePositions: [Double],
                 valueDescriptionProvider: @escaping (Double) -> String) {
        self.attributedTitle = NSAttributedString(attributedString: attributedTitle)
        self.range = range
        self.gridlinePositions = gridlinePositions
        self.valueDescriptionProvider = valueDescriptionProvider
        super.init()
    }

    public func copy(with zone: NSZone? = nil) -> Any {
        let copy = AXNumericDataAxisDescriptor(storing: attributedTitle, range: range, gridlinePositions: gridlinePositions,
                                               valueDescriptionProvider: valueDescriptionProvider)
        copy.scaleType = scaleType
        return copy
    }
}

/// A categorical axis: its categories, in order.
open class AXCategoricalDataAxisDescriptor: NSObject, AXDataAxisDescriptor {
    open var title: String {
        get { attributedTitle.string }
        set { attributedTitle = NSAttributedString(string: newValue) }
    }
    @NSCopying open var attributedTitle: NSAttributedString
    open var categoryOrder: [String]

    public init(title: String, categoryOrder: [String]) {
        attributedTitle = NSAttributedString(string: title)
        self.categoryOrder = categoryOrder
        super.init()
    }

    public init(attributedTitle: NSAttributedString, categoryOrder: [String]) {
        self.attributedTitle = NSAttributedString(attributedString: attributedTitle)
        self.categoryOrder = categoryOrder
        super.init()
    }

    open func copy(with zone: NSZone? = nil) -> Any {
        AXCategoricalDataAxisDescriptor(attributedTitle: attributedTitle, categoryOrder: categoryOrder)
    }
}

/// One value of a data point: a number or a category.
public class AXDataPointValue: NSObject, NSCopying {
    let value: AXDataPoint.Value

    init(_ value: AXDataPoint.Value) {
        self.value = value
        super.init()
    }

    public func copy(with zone: NSZone? = nil) -> Any { AXDataPointValue(value) }

    public override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? AXDataPointValue else { return false }
        switch (value, other.value) {
        case let (.number(a), .number(b)): return a == b
        case let (.category(a), .category(b)): return a == b
        default: return false
        }
    }

    public override var hash: Int {
        switch value {
        case .number(let n): n.hashValue
        case .category(let c): c.hashValue
        }
    }
}

/// A point of a data series: an x value, an optional y value, more values for other axes and a label.
public class AXDataPoint: NSObject, NSCopying {
    /// A value on an axis.
    public enum Value {
        case number(Double)
        case category(String)
    }

    @NSCopying public var xValue: AXDataPointValue
    @NSCopying public var yValue: AXDataPointValue?
    var additionalValues: [AXDataPointValue]
    public var label: String? {
        get { attributedLabel?.string }
        set { attributedLabel = newValue.map { NSAttributedString(string: $0) } }
    }
    @NSCopying public var attributedLabel: NSAttributedString?

    init(x: AXDataPointValue, y: AXDataPointValue?, additionalValues: [AXDataPointValue], label: NSAttributedString?) {
        xValue = x
        yValue = y
        self.additionalValues = additionalValues
        attributedLabel = label
        super.init()
    }

    public convenience init(x: Double, y: Double? = nil, additionalValues: [AXDataPoint.Value] = [], label: String? = nil) {
        self.init(x: AXDataPointValue(.number(x)), y: y.map { AXDataPointValue(.number($0)) },
                  additionalValues: additionalValues.map(AXDataPointValue.init), label: label.map { NSAttributedString(string: $0) })
    }

    public convenience init(x: String, y: Double? = nil, additionalValues: [AXDataPoint.Value] = [], label: String? = nil) {
        self.init(x: AXDataPointValue(.category(x)), y: y.map { AXDataPointValue(.number($0)) },
                  additionalValues: additionalValues.map(AXDataPointValue.init), label: label.map { NSAttributedString(string: $0) })
    }

    public func copy(with zone: NSZone? = nil) -> Any {
        AXDataPoint(x: xValue, y: yValue, additionalValues: additionalValues, label: attributedLabel)
    }
}

/// A series of data points, such as one line of a line chart.
open class AXDataSeriesDescriptor: NSObject, NSCopying {
    open var name: String? {
        get { attributedName.string }
        set { attributedName = NSAttributedString(string: newValue ?? "") }
    }
    @NSCopying open var attributedName: NSAttributedString
    /// Whether the points are samples of a continuous line (a line chart) rather than separate values (bars).
    open var isContinuous: Bool
    open var dataPoints: [AXDataPoint]

    public init(name: String, isContinuous: Bool, dataPoints: [AXDataPoint]) {
        attributedName = NSAttributedString(string: name)
        self.isContinuous = isContinuous
        self.dataPoints = dataPoints
        super.init()
    }

    public init(attributedName: NSAttributedString, isContinuous: Bool, dataPoints: [AXDataPoint]) {
        self.attributedName = NSAttributedString(attributedString: attributedName)
        self.isContinuous = isContinuous
        self.dataPoints = dataPoints
        super.init()
    }

    open func copy(with zone: NSZone? = nil) -> Any {
        AXDataSeriesDescriptor(attributedName: attributedName, isContinuous: isContinuous,
                               dataPoints: dataPoints.map { $0.copy(with: zone) as? AXDataPoint ?? $0 })
    }
}

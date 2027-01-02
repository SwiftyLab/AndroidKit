// Gauges: a value in a range, shown as a bar or a ring, with its styles.
import UIKit

/// A value in a range, with a label, the current value and the bounds.
public struct Gauge<Label: View, CurrentValueLabel: View, BoundsLabel: View, MarkedValueLabels: View>: View {
    let fraction: Double
    let label: Label
    let currentValueLabel: CurrentValueLabel?
    let minimumValueLabel: BoundsLabel?
    let maximumValueLabel: BoundsLabel?
    let markedValueLabels: MarkedValueLabels?

    init<V: BinaryFloatingPoint>(value: V, bounds: ClosedRange<V>, label: Label, current: CurrentValueLabel?,
                                 minimum: BoundsLabel?, maximum: BoundsLabel?, marked: MarkedValueLabels?) {
        let width = bounds.upperBound - bounds.lowerBound
        fraction = width > 0 ? min(1, max(0, Double((value - bounds.lowerBound) / width))) : 0
        self.label = label
        currentValueLabel = current
        minimumValueLabel = minimum
        maximumValueLabel = maximum
        markedValueLabels = marked
    }

    public init<V: BinaryFloatingPoint>(value: V, in bounds: ClosedRange<V> = 0...1, @ViewBuilder label: () -> Label)
    where CurrentValueLabel == EmptyView, BoundsLabel == EmptyView, MarkedValueLabels == EmptyView {
        self.init(value: value, bounds: bounds, label: label(), current: nil, minimum: nil, maximum: nil, marked: nil)
    }

    public init<V: BinaryFloatingPoint>(value: V, in bounds: ClosedRange<V> = 0...1, @ViewBuilder label: () -> Label,
                                        @ViewBuilder currentValueLabel: () -> CurrentValueLabel)
    where BoundsLabel == EmptyView, MarkedValueLabels == EmptyView {
        self.init(value: value, bounds: bounds, label: label(), current: currentValueLabel(), minimum: nil, maximum: nil, marked: nil)
    }

    public init<V: BinaryFloatingPoint>(value: V, in bounds: ClosedRange<V> = 0...1, @ViewBuilder label: () -> Label,
                                        @ViewBuilder currentValueLabel: () -> CurrentValueLabel,
                                        @ViewBuilder minimumValueLabel: () -> BoundsLabel,
                                        @ViewBuilder maximumValueLabel: () -> BoundsLabel)
    where MarkedValueLabels == EmptyView {
        self.init(value: value, bounds: bounds, label: label(), current: currentValueLabel(), minimum: minimumValueLabel(),
                  maximum: maximumValueLabel(), marked: nil)
    }

    public init<V: BinaryFloatingPoint>(value: V, in bounds: ClosedRange<V> = 0...1, @ViewBuilder label: () -> Label,
                                        @ViewBuilder currentValueLabel: () -> CurrentValueLabel,
                                        @ViewBuilder markedValueLabels: () -> MarkedValueLabels)
    where BoundsLabel == EmptyView {
        self.init(value: value, bounds: bounds, label: label(), current: currentValueLabel(), minimum: nil, maximum: nil,
                  marked: markedValueLabels())
    }

    public init<V: BinaryFloatingPoint>(value: V, in bounds: ClosedRange<V> = 0...1, @ViewBuilder label: () -> Label,
                                        @ViewBuilder currentValueLabel: () -> CurrentValueLabel,
                                        @ViewBuilder minimumValueLabel: () -> BoundsLabel,
                                        @ViewBuilder maximumValueLabel: () -> BoundsLabel,
                                        @ViewBuilder markedValueLabels: () -> MarkedValueLabels) {
        self.init(value: value, bounds: bounds, label: label(), current: currentValueLabel(), minimum: minimumValueLabel(),
                  maximum: maximumValueLabel(), marked: markedValueLabels())
    }

    public var body: some View {
        let configuration = GaugeStyleConfiguration(
            value: fraction, label: .init(view: label),
            currentValueLabel: currentValueLabel.map { .init(view: $0) },
            minimumValueLabel: minimumValueLabel.map { .init(view: $0) },
            maximumValueLabel: maximumValueLabel.map { .init(view: $0) })
        _StyledBody(configuration: configuration) { DefaultGaugeStyle().makeBody(configuration: $0) }
    }
}

/// How gauges look.
@MainActor @preconcurrency
public protocol GaugeStyle {
    associatedtype Body: View
    typealias Configuration = GaugeStyleConfiguration
    @ViewBuilder @MainActor @preconcurrency func makeBody(configuration: Self.Configuration) -> Self.Body
}

/// What a gauge style gets: the value as a fraction of the range, and the labels.
public struct GaugeStyleConfiguration {
    @MainActor @preconcurrency public struct Label: _ConfigurationPart {
        let view: any View
        public typealias Body = Never
    }

    @MainActor @preconcurrency public struct CurrentValueLabel: _ConfigurationPart {
        let view: any View
        public typealias Body = Never
    }

    @MainActor @preconcurrency public struct MinimumValueLabel: _ConfigurationPart {
        let view: any View
        public typealias Body = Never
    }

    @MainActor @preconcurrency public struct MaximumValueLabel: _ConfigurationPart {
        let view: any View
        public typealias Body = Never
    }

    @MainActor @preconcurrency public struct MarkedValueLabel: _ConfigurationPart {
        let view: any View
        public typealias Body = Never
    }

    /// The value, from 0 at the bottom of the range to 1 at the top.
    public var value: Double
    public var label: GaugeStyleConfiguration.Label
    public var currentValueLabel: GaugeStyleConfiguration.CurrentValueLabel?
    public var minimumValueLabel: GaugeStyleConfiguration.MinimumValueLabel?
    public var maximumValueLabel: GaugeStyleConfiguration.MaximumValueLabel?
}

/// A track filled up to the value, in the tint.
struct _GaugeBar: View {
    let fraction: Double
    var height: CGFloat = 6

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Color(uiColor: .systemFill))
                Capsule().fill(.tint).frame(width: max(height, proxy.size.width * fraction))
            }
        }
        .frame(height: height)
    }
}

/// A track with a dot at the value.
struct _GaugeMarkerBar: View {
    let fraction: Double

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Color(uiColor: .systemFill)).frame(height: 4)
                Circle().fill(.tint).frame(width: 10, height: 10)
                    .offset(x: max(0, proxy.size.width - 10) * fraction)
            }
            .frame(width: proxy.size.width, height: 10)
        }
        .frame(height: 10)
    }
}

/// A ring: full and filled clockwise from the top, or open at the bottom with a dot at the value.
struct _GaugeRing<Center: View>: View {
    let fraction: Double
    let open: Bool
    let center: Center
    var size: CGFloat = 56

    private var span: Double { open ? 0.75 : 1 }

    var body: some View {
        ZStack {
            Circle().trim(from: 0, to: span)
                .stroke(Color(uiColor: .systemFill), style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(open ? 135 : -90))
            if open {
                Circle().trim(from: max(0, fraction * span - 0.005), to: min(span, fraction * span + 0.005))
                    .stroke(.tint, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .rotationEffect(.degrees(135))
            } else {
                Circle().trim(from: 0, to: fraction)
                    .stroke(.tint, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            center.font(.caption).minimumScaleFactor(0.5)
        }
        .frame(width: size, height: size)
    }
}

/// The bounds labels at the two ends of a bar, the current value label between them.
struct _GaugeBoundsRow: View {
    let configuration: GaugeStyleConfiguration
    var showsCurrent = true

    var body: some View {
        HStack {
            if let minimum = configuration.minimumValueLabel { minimum }
            Spacer(minLength: 4)
            if showsCurrent, let current = configuration.currentValueLabel { current }
            Spacer(minLength: 4)
            if let maximum = configuration.maximumValueLabel { maximum }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }
}

/// The label over a bar filled to the value, with the bounds and the current value under it.
public struct DefaultGaugeStyle: GaugeStyle {
    public init() {}

    public func makeBody(configuration: DefaultGaugeStyle.Configuration) -> some View {
        LinearCapacityGaugeStyle().makeBody(configuration: configuration)
    }
}

/// The label over a bar filled to the value, with the bounds and the current value under it.
public struct LinearCapacityGaugeStyle: GaugeStyle {
    public init() {}

    public func makeBody(configuration: LinearCapacityGaugeStyle.Configuration) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            configuration.label
            _GaugeBar(fraction: configuration.value)
            _GaugeBoundsRow(configuration: configuration)
        }
    }
}

/// A compact track with a dot at the value, between the bounds labels.
public struct AccessoryLinearGaugeStyle: GaugeStyle {
    public init() {}

    public func makeBody(configuration: AccessoryLinearGaugeStyle.Configuration) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                if let minimum = configuration.minimumValueLabel { minimum.font(.caption) }
                _GaugeMarkerBar(fraction: configuration.value)
                if let maximum = configuration.maximumValueLabel { maximum.font(.caption) }
            }
            if let current = configuration.currentValueLabel { current.font(.caption).foregroundStyle(.secondary) }
        }
    }
}

/// A compact bar filled to the value, with the label over it.
public struct AccessoryLinearCapacityGaugeStyle: GaugeStyle {
    public init() {}

    public func makeBody(configuration: AccessoryLinearCapacityGaugeStyle.Configuration) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                configuration.label.font(.caption)
                Spacer(minLength: 4)
                if let current = configuration.currentValueLabel { current.font(.caption) }
            }
            _GaugeBar(fraction: configuration.value, height: 4)
        }
    }
}

/// A ring open at the bottom with a dot at the value, the current value in the middle and the bounds under it.
public struct AccessoryCircularGaugeStyle: GaugeStyle {
    public init() {}

    public func makeBody(configuration: AccessoryCircularGaugeStyle.Configuration) -> some View {
        VStack(spacing: 2) {
            _GaugeRing(fraction: configuration.value, open: true, center: configuration.currentValueLabel ?? nil)
            _GaugeBoundsRow(configuration: configuration, showsCurrent: false).frame(width: 56)
        }
    }
}

/// A ring filled clockwise to the value, with the current value in the middle.
public struct AccessoryCircularCapacityGaugeStyle: GaugeStyle {
    public init() {}

    public func makeBody(configuration: AccessoryCircularCapacityGaugeStyle.Configuration) -> some View {
        _GaugeRing(fraction: configuration.value, open: false, center: configuration.currentValueLabel ?? nil)
    }
}

extension GaugeStyle where Self == DefaultGaugeStyle {
    public static var automatic: DefaultGaugeStyle { .init() }
}

extension GaugeStyle where Self == LinearCapacityGaugeStyle {
    public static var linearCapacity: LinearCapacityGaugeStyle { .init() }
}

extension GaugeStyle where Self == AccessoryLinearGaugeStyle {
    public static var accessoryLinear: AccessoryLinearGaugeStyle { .init() }
}

extension GaugeStyle where Self == AccessoryLinearCapacityGaugeStyle {
    public static var accessoryLinearCapacity: AccessoryLinearCapacityGaugeStyle { .init() }
}

extension GaugeStyle where Self == AccessoryCircularGaugeStyle {
    public static var accessoryCircular: AccessoryCircularGaugeStyle { .init() }
}

extension GaugeStyle where Self == AccessoryCircularCapacityGaugeStyle {
    public static var accessoryCircularCapacity: AccessoryCircularCapacityGaugeStyle { .init() }
}

extension View {
    /// Sets the style of gauges inside; `gaugeStyle(_:)` calls it.
    func _gaugeStyle<S: GaugeStyle>(_ style: S) -> some View {
        _controlStyle(_AnyControlStyle<GaugeStyleConfiguration> { style.makeBody(configuration: $0) })
    }
}

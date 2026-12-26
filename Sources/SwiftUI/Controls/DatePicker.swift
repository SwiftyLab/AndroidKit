// Date pickers, through UIDatePicker, and a picker of several days, drawn as a month calendar.
import Foundation
import UIKit

// MARK: DatePicker

/// A control for choosing a date, a time of day, or both.
public struct DatePicker<Label: View>: View {
    public typealias Components = DatePickerComponents

    let selection: Binding<Date>
    let minimumDate: Date?
    let maximumDate: Date?
    let displayedComponents: DatePickerComponents
    let label: Label

    init(selection: Binding<Date>, minimum: Date?, maximum: Date?, components: DatePickerComponents, label: Label) {
        self.selection = selection
        minimumDate = minimum
        maximumDate = maximum
        displayedComponents = components
        self.label = label
    }

    public init(selection: Binding<Date>, displayedComponents: DatePicker<Label>.Components = [.hourAndMinute, .date],
                @ViewBuilder label: () -> Label) {
        self.init(selection: selection, minimum: nil, maximum: nil, components: displayedComponents, label: label())
    }

    public init(selection: Binding<Date>, in range: ClosedRange<Date>, displayedComponents: DatePicker<Label>.Components = [.hourAndMinute, .date],
                @ViewBuilder label: () -> Label) {
        self.init(selection: selection, minimum: range.lowerBound, maximum: range.upperBound, components: displayedComponents, label: label())
    }

    public init(selection: Binding<Date>, in range: PartialRangeFrom<Date>, displayedComponents: DatePicker<Label>.Components = [.hourAndMinute, .date],
                @ViewBuilder label: () -> Label) {
        self.init(selection: selection, minimum: range.lowerBound, maximum: nil, components: displayedComponents, label: label())
    }

    public init(selection: Binding<Date>, in range: PartialRangeThrough<Date>, displayedComponents: DatePicker<Label>.Components = [.hourAndMinute, .date],
                @ViewBuilder label: () -> Label) {
        self.init(selection: selection, minimum: nil, maximum: range.upperBound, components: displayedComponents, label: label())
    }

    public var body: some View {
        let configuration = DatePickerStyleConfiguration(
            label: .init(view: label), selection: selection, minimumDate: minimumDate, maximumDate: maximumDate,
            displayedComponents: displayedComponents)
        _StyledBody(configuration: configuration) { DefaultDatePickerStyle().makeBody(configuration: $0) }
    }
}

extension DatePicker where Label == Text {
    public init(_ titleKey: LocalizedStringKey, selection: Binding<Date>, displayedComponents: DatePicker<Label>.Components = [.hourAndMinute, .date]) {
        self.init(selection: selection, displayedComponents: displayedComponents) { Text(titleKey) }
    }

    @_disfavoredOverload
    public init(_ titleResource: LocalizedStringResource, selection: Binding<Date>,
                displayedComponents: DatePicker<Label>.Components = [.hourAndMinute, .date]) {
        self.init(selection: selection, displayedComponents: displayedComponents) { Text(titleResource) }
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, selection: Binding<Date>, displayedComponents: DatePicker<Label>.Components = [.hourAndMinute, .date]) {
        self.init(selection: selection, displayedComponents: displayedComponents) { Text(title) }
    }

    public init(_ titleKey: LocalizedStringKey, selection: Binding<Date>, in range: ClosedRange<Date>,
                displayedComponents: DatePicker<Label>.Components = [.hourAndMinute, .date]) {
        self.init(selection: selection, in: range, displayedComponents: displayedComponents) { Text(titleKey) }
    }

    @_disfavoredOverload
    public init(_ titleResource: LocalizedStringResource, selection: Binding<Date>, in range: ClosedRange<Date>,
                displayedComponents: DatePicker<Label>.Components = [.hourAndMinute, .date]) {
        self.init(selection: selection, in: range, displayedComponents: displayedComponents) { Text(titleResource) }
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, selection: Binding<Date>, in range: ClosedRange<Date>,
                                   displayedComponents: DatePicker<Label>.Components = [.hourAndMinute, .date]) {
        self.init(selection: selection, in: range, displayedComponents: displayedComponents) { Text(title) }
    }

    public init(_ titleKey: LocalizedStringKey, selection: Binding<Date>, in range: PartialRangeFrom<Date>,
                displayedComponents: DatePicker<Label>.Components = [.hourAndMinute, .date]) {
        self.init(selection: selection, in: range, displayedComponents: displayedComponents) { Text(titleKey) }
    }

    @_disfavoredOverload
    public init(_ titleResource: LocalizedStringResource, selection: Binding<Date>, in range: PartialRangeFrom<Date>,
                displayedComponents: DatePicker<Label>.Components = [.hourAndMinute, .date]) {
        self.init(selection: selection, in: range, displayedComponents: displayedComponents) { Text(titleResource) }
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, selection: Binding<Date>, in range: PartialRangeFrom<Date>,
                                   displayedComponents: DatePicker<Label>.Components = [.hourAndMinute, .date]) {
        self.init(selection: selection, in: range, displayedComponents: displayedComponents) { Text(title) }
    }

    public init(_ titleKey: LocalizedStringKey, selection: Binding<Date>, in range: PartialRangeThrough<Date>,
                displayedComponents: DatePicker<Label>.Components = [.hourAndMinute, .date]) {
        self.init(selection: selection, in: range, displayedComponents: displayedComponents) { Text(titleKey) }
    }

    @_disfavoredOverload
    public init(_ titleResource: LocalizedStringResource, selection: Binding<Date>, in range: PartialRangeThrough<Date>,
                displayedComponents: DatePicker<Label>.Components = [.hourAndMinute, .date]) {
        self.init(selection: selection, in: range, displayedComponents: displayedComponents) { Text(titleResource) }
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, selection: Binding<Date>, in range: PartialRangeThrough<Date>,
                                   displayedComponents: DatePicker<Label>.Components = [.hourAndMinute, .date]) {
        self.init(selection: selection, in: range, displayedComponents: displayedComponents) { Text(title) }
    }
}

/// Which parts of a date a date picker shows.
public struct DatePickerComponents: OptionSet, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static let hourAndMinute = DatePickerComponents(rawValue: 1 << 0)
    public static let date = DatePickerComponents(rawValue: 1 << 1)

    var mode: UIDatePicker.Mode {
        switch (contains(.date), contains(.hourAndMinute)) {
        case (true, false): return .date
        case (false, true): return .time
        default: return .dateAndTime
        }
    }
}

/// How date pickers look.
@MainActor @preconcurrency
public protocol DatePickerStyle {
    associatedtype Body: View
    typealias Configuration = DatePickerStyleConfiguration
    @ViewBuilder @MainActor @preconcurrency func makeBody(configuration: Self.Configuration) -> Self.Body
}

/// What a date picker style gets: the label, the selection, its bounds and the parts shown.
public struct DatePickerStyleConfiguration {
    @MainActor @preconcurrency public struct Label: _ConfigurationPart {
        let view: any View
        public typealias Body = Never
    }

    public let label: DatePickerStyleConfiguration.Label
    @Binding public var selection: Date
    public var minimumDate: Date?
    public var maximumDate: Date?
    public var displayedComponents: DatePickerComponents
}

/// The label at the leading edge and a `UIDatePicker` in `style` at the trailing one, or the picker alone when
/// labels are hidden or `stacked`.
struct _DatePickerRow: View {
    let configuration: DatePickerStyleConfiguration
    let style: UIDatePickerStyle
    var stacked = false
    @Environment(\.labelsHidden) private var labelsHidden

    var body: some View {
        let picker = _DatePickerRepresentable(configuration: configuration, style: style)
        if labelsHidden {
            picker
        } else if stacked {
            VStack(alignment: .leading, spacing: 8) {
                configuration.label
                picker
            }
        } else {
            HStack {
                configuration.label
                Spacer(minLength: 8)
                picker
            }
        }
    }
}

/// A UIDatePicker bound to a date.
struct _DatePickerRepresentable: UIViewRepresentable {
    let configuration: DatePickerStyleConfiguration
    let style: UIDatePickerStyle

    final class Coordinator {
        var selection: Binding<Date>
        init(selection: Binding<Date>) { self.selection = selection }
    }

    func makeCoordinator() -> Coordinator { Coordinator(selection: configuration.$selection) }

    func makeUIView(context: Context) -> UIDatePicker {
        let picker = UIDatePicker()
        let coordinator = context.coordinator
        picker.addAction(UIAction { [weak picker] _ in
            guard let picker else { return }
            if coordinator.selection.wrappedValue != picker.date { coordinator.selection.wrappedValue = picker.date }
        }, for: .valueChanged)
        return picker
    }

    func updateUIView(_ picker: UIDatePicker, context: Context) {
        context.coordinator.selection = configuration.$selection
        if picker.preferredDatePickerStyle != style { picker.preferredDatePickerStyle = style }
        let mode = configuration.displayedComponents.mode
        if picker.datePickerMode != mode { picker.datePickerMode = mode }
        picker.minimumDate = configuration.minimumDate
        picker.maximumDate = configuration.maximumDate
        if picker.date != configuration.selection { picker.setDate(configuration.selection, animated: false) }
        picker.isEnabled = context.environment.isEnabled
        if let tint = context.environment.tint { picker.tintColor = tint._resolve(in: context.environment).color }
        picker.locale = context.environment.locale
        picker.calendar = context.environment.calendar
        picker.timeZone = context.environment.timeZone
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UIDatePicker, context: Context) -> CGSize? {
        let fitted = uiView.sizeThatFits(.zero)
        guard style == .inline || style == .wheels, let width = proposal.width, width.isFinite else { return fitted }
        return CGSize(width: max(width, fitted.width), height: fitted.height)
    }
}

/// The compact style.
public struct DefaultDatePickerStyle: DatePickerStyle {
    public init() {}

    public func makeBody(configuration: DefaultDatePickerStyle.Configuration) -> some View {
        _DatePickerRow(configuration: configuration, style: .compact)
    }
}

/// The label, then buttons with the date and the time that open a calendar or a time picker.
public struct CompactDatePickerStyle: DatePickerStyle {
    public init() {}

    public func makeBody(configuration: CompactDatePickerStyle.Configuration) -> some View {
        _DatePickerRow(configuration: configuration, style: .compact)
    }
}

/// A month calendar, with the time under it when the picker shows one.
public struct GraphicalDatePickerStyle: DatePickerStyle {
    public init() {}

    public func makeBody(configuration: GraphicalDatePickerStyle.Configuration) -> some View {
        _DatePickerRow(configuration: configuration, style: .inline, stacked: true)
    }
}

/// Spinning wheels for each part of the date.
public struct WheelDatePickerStyle: DatePickerStyle {
    public init() {}

    public func makeBody(configuration: WheelDatePickerStyle.Configuration) -> some View {
        _DatePickerRow(configuration: configuration, style: .wheels, stacked: true)
    }
}

extension DatePickerStyle where Self == DefaultDatePickerStyle {
    public static var automatic: DefaultDatePickerStyle { .init() }
}

extension DatePickerStyle where Self == CompactDatePickerStyle {
    public static var compact: CompactDatePickerStyle { .init() }
}

extension DatePickerStyle where Self == GraphicalDatePickerStyle {
    public static var graphical: GraphicalDatePickerStyle { .init() }
}

extension DatePickerStyle where Self == WheelDatePickerStyle {
    public static var wheel: WheelDatePickerStyle { .init() }
}

extension View {
    /// Sets the style of date pickers inside; `datePickerStyle(_:)` calls it.
    func _datePickerStyle<S: DatePickerStyle>(_ style: S) -> some View {
        _controlStyle(_AnyControlStyle<DatePickerStyleConfiguration> { style.makeBody(configuration: $0) })
    }
}

// MARK: MultiDatePicker

/// A month calendar where several days can be chosen; tapping a day adds it to the selection or removes it.
public struct MultiDatePicker<Label: View>: View {
    let selection: Binding<Set<DateComponents>>
    let lower: Date?
    let upper: Date?
    let label: Label

    init(selection: Binding<Set<DateComponents>>, lower: Date?, upper: Date?, label: Label) {
        self.selection = selection
        self.lower = lower
        self.upper = upper
        self.label = label
    }

    public init(selection: Binding<Set<DateComponents>>, @ViewBuilder label: () -> Label) {
        self.init(selection: selection, lower: nil, upper: nil, label: label())
    }

    public init(selection: Binding<Set<DateComponents>>, in bounds: Range<Date>, @ViewBuilder label: () -> Label) {
        self.init(selection: selection, lower: bounds.lowerBound, upper: bounds.upperBound, label: label())
    }

    public init(selection: Binding<Set<DateComponents>>, in bounds: PartialRangeFrom<Date>, @ViewBuilder label: () -> Label) {
        self.init(selection: selection, lower: bounds.lowerBound, upper: nil, label: label())
    }

    public init(selection: Binding<Set<DateComponents>>, in bounds: PartialRangeUpTo<Date>, @ViewBuilder label: () -> Label) {
        self.init(selection: selection, lower: nil, upper: bounds.upperBound, label: label())
    }

    public var body: some View {
        _MultiDateCalendar(selection: selection, lower: lower, upper: upper)
    }
}

extension MultiDatePicker where Label == Text {
    public init(_ titleKey: LocalizedStringKey, selection: Binding<Set<DateComponents>>) {
        self.init(selection: selection) { Text(titleKey) }
    }

    @_disfavoredOverload
    public init(_ titleResource: LocalizedStringResource, selection: Binding<Set<DateComponents>>) {
        self.init(selection: selection) { Text(titleResource) }
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, selection: Binding<Set<DateComponents>>) {
        self.init(selection: selection) { Text(title) }
    }

    public init(_ titleKey: LocalizedStringKey, selection: Binding<Set<DateComponents>>, in bounds: Range<Date>) {
        self.init(selection: selection, in: bounds) { Text(titleKey) }
    }

    @_disfavoredOverload
    public init(_ titleResource: LocalizedStringResource, selection: Binding<Set<DateComponents>>, in bounds: Range<Date>) {
        self.init(selection: selection, in: bounds) { Text(titleResource) }
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, selection: Binding<Set<DateComponents>>, in bounds: Range<Date>) {
        self.init(selection: selection, in: bounds) { Text(title) }
    }

    public init(_ titleKey: LocalizedStringKey, selection: Binding<Set<DateComponents>>, in bounds: PartialRangeFrom<Date>) {
        self.init(selection: selection, in: bounds) { Text(titleKey) }
    }

    @_disfavoredOverload
    public init(_ titleResource: LocalizedStringResource, selection: Binding<Set<DateComponents>>, in bounds: PartialRangeFrom<Date>) {
        self.init(selection: selection, in: bounds) { Text(titleResource) }
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, selection: Binding<Set<DateComponents>>, in bounds: PartialRangeFrom<Date>) {
        self.init(selection: selection, in: bounds) { Text(title) }
    }

    public init(_ titleKey: LocalizedStringKey, selection: Binding<Set<DateComponents>>, in bounds: PartialRangeUpTo<Date>) {
        self.init(selection: selection, in: bounds) { Text(titleKey) }
    }

    @_disfavoredOverload
    public init(_ titleResource: LocalizedStringResource, selection: Binding<Set<DateComponents>>, in bounds: PartialRangeUpTo<Date>) {
        self.init(selection: selection, in: bounds) { Text(titleResource) }
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, selection: Binding<Set<DateComponents>>, in bounds: PartialRangeUpTo<Date>) {
        self.init(selection: selection, in: bounds) { Text(title) }
    }
}

/// The days of one month in rows of weeks, with buttons for the months before and after.
struct _MultiDateCalendar: View {
    let selection: Binding<Set<DateComponents>>
    let lower: Date?
    let upper: Date?
    @State private var monthOffset = 0
    @Environment(\.calendar) private var calendar
    @Environment(\.locale) private var locale

    /// The day components a selection holds for `date`.
    static func day(_ date: Date, in calendar: Calendar) -> DateComponents {
        var components = calendar.dateComponents([.era, .year, .month, .day], from: date)
        components.calendar = calendar
        return components
    }

    /// Whether `selection` holds the day `day` is.
    static func contains(_ selection: Set<DateComponents>, _ day: DateComponents) -> Bool {
        selection.contains { $0.year == day.year && $0.month == day.month && $0.day == day.day && ($0.era ?? day.era) == day.era }
    }

    /// Adds the day to `selection`, or removes it when it's there.
    static func toggle(_ selection: inout Set<DateComponents>, _ day: DateComponents) {
        let matching = selection.filter { $0.year == day.year && $0.month == day.month && $0.day == day.day && ($0.era ?? day.era) == day.era }
        if matching.isEmpty { selection.insert(day) } else { selection.subtract(matching) }
    }

    private var monthStart: Date {
        let base = lower.map { max($0, Date()) } ?? Date()
        let start = calendar.date(from: calendar.dateComponents([.year, .month], from: base)) ?? base
        return calendar.date(byAdding: .month, value: monthOffset, to: start) ?? start
    }

    private func allowed(_ date: Date) -> Bool {
        let dayStart = calendar.startOfDay(for: date)
        if let lower, dayStart < calendar.startOfDay(for: lower) { return false }
        if let upper, dayStart >= upper { return false }
        return true
    }

    private var weeks: [[Date?]] {
        let start = monthStart
        let days = calendar.range(of: .day, in: .month, for: start)?.count ?? 30
        let lead = (calendar.component(.weekday, from: start) - calendar.firstWeekday + 7) % 7
        var cells: [Date?] = Array(repeating: nil, count: lead)
        for day in 0..<days { cells.append(calendar.date(byAdding: .day, value: day, to: start)) }
        while cells.count % 7 != 0 { cells.append(nil) }
        return stride(from: 0, to: cells.count, by: 7).map { Array(cells[$0..<$0 + 7]) }
    }

    private var weekdaySymbols: [String] {
        var symbols = calendar.veryShortStandaloneWeekdaySymbols
        let shift = calendar.firstWeekday - 1
        symbols = Array(symbols[shift...] + symbols[..<shift])
        return symbols
    }

    var body: some View {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = calendar
        formatter.setLocalizedDateFormatFromTemplate("MMMM yyyy")
        let selected = selection.wrappedValue
        return VStack(spacing: 8) {
            HStack {
                Text(formatter.string(from: monthStart)).font(.headline)
                Spacer()
                Button { monthOffset -= 1 } label: { Image(systemName: "chevron.left").frame(width: 32, height: 32) }
                Button { monthOffset += 1 } label: { Image(systemName: "chevron.right").frame(width: 32, height: 32) }
            }
            HStack(spacing: 0) {
                ForEach(Array(weekdaySymbols.enumerated()), id: \.offset) { item in
                    Text(item.element).font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity)
                }
            }
            ForEach(Array(weeks.enumerated()), id: \.offset) { week in
                HStack(spacing: 0) {
                    ForEach(Array(week.element.enumerated()), id: \.offset) { cell in
                        if let date = cell.element {
                            let day = Self.day(date, in: calendar)
                            let isOn = Self.contains(selected, day)
                            Button {
                                Self.toggle(&selection.wrappedValue, day)
                            } label: {
                                Text("\(calendar.component(.day, from: date))")
                                    .frame(width: 36, height: 36)
                                    .foregroundStyle(isOn ? AnyShapeStyle(Color.white) : AnyShapeStyle(Color.primary))
                                    .background(Circle().fill(isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.clear)))
                            }
                            .buttonStyle(.plain)
                            .disabled(!allowed(date))
                            .frame(maxWidth: .infinity)
                        } else {
                            Color.clear.frame(maxWidth: .infinity, minHeight: 36, maxHeight: 36)
                        }
                    }
                }
            }
        }
    }
}

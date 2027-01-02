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

/// Dates, times and countdowns in iOS's three styles: wheels (a `UIPickerView`), inline (a month calendar,
/// plus the time for `.dateAndTime`) and compact (buttons that open those in a floating card). Text comes from
/// Foundation's `DateFormatter` and `Calendar` with the picker's locale, calendar and time zone, so month and
/// weekday names and the 12- or 24-hour clock follow the locale. A change the user makes sends `.valueChanged`.
@preconcurrency @MainActor open class UIDatePicker: UIControl {
    private var _date = Date()
    private var _mode: UIDatePicker.Mode = .dateAndTime
    private var _preferredStyle: UIDatePickerStyle = .automatic
    private var _locale: Locale?
    private var _calendar: Calendar?
    private var _timeZone: TimeZone?
    private var _minimumDate: Date?
    private var _maximumDate: Date?
    private var _minuteInterval = 1
    private var _countDownDuration: TimeInterval = 0
    private var _contentStorage: (UIView & _DatePickerContent)?
    private var _needsRebuild = true

    public override init(frame: CGRect) {
        super.init(frame: frame)
        _datePickerSetup()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        _datePickerSetup()
    }

    private func _datePickerSetup() {
        isOpaque = false
        _rebuild()
    }

    // MARK: Mode and style

    open var datePickerMode: UIDatePicker.Mode {
        get { _mode }
        set {
            guard newValue != _mode else { return }
            _mode = newValue
            // A mode that shows the time rounds to the minute interval.
            _date = _normalized(_date)
            _rebuild()
        }
    }

    open var preferredDatePickerStyle: UIDatePickerStyle {
        get { _preferredStyle }
        set {
            guard newValue != _preferredStyle else { return }
            _preferredStyle = newValue
            _rebuild()
        }
    }

    /// The style in use: automatic is compact on a phone; a countdown and year-and-month are always wheels.
    open var datePickerStyle: UIDatePickerStyle {
        switch _mode {
        case .countDownTimer, .yearAndMonth: return .wheels
        default: return _preferredStyle == .automatic ? .compact : _preferredStyle
        }
    }

    // MARK: Locale, calendar and time zone

    open var locale: Locale? {
        get { _locale }
        set {
            _locale = newValue
            _localeChanged()
            _rebuild()
        }
    }

    open var calendar: Calendar! {
        get { _calendar ?? _defaultCalendar }
        set {
            _calendar = newValue
            _localeChanged()
            _rebuild()
        }
    }

    open var timeZone: TimeZone? {
        get { _timeZone }
        set {
            _timeZone = newValue
            _localeChanged()
            _rebuild()
        }
    }

    private var _defaultCalendar: Calendar {
        var c = Calendar.current
        c.locale = _locale ?? .current
        return c
    }

    /// The locale text is formatted in.
    var _effectiveLocale: Locale { _locale ?? _calendar?.locale ?? .current }

    /// What the locale, calendar and time zone decide, worked out once (ICU lookups are slow).
    private struct _LocaleInfo {
        var calendar: Calendar
        var uses12Hour: Bool
        var dayPeriodFirst: Bool
        var paddedHour: Bool
    }

    private var _localeInfoCache: _LocaleInfo?

    private var _localeInfo: _LocaleInfo {
        if let info = _localeInfoCache { return info }
        let locale = _effectiveLocale
        var c = _calendar ?? Calendar.current
        c.locale = locale
        // With no time zone set, the calendar's own (which is the current one unless the app changed it).
        if let zone = _timeZone { c.timeZone = zone }
        let j = DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: locale) ?? "h a"
        let hma = DateFormatter.dateFormat(fromTemplate: "hma", options: 0, locale: locale) ?? "h:mm a"
        let hm = DateFormatter.dateFormat(fromTemplate: "Hm", options: 0, locale: locale) ?? "HH:mm"
        var periodFirst = false
        if let a = hma.firstIndex(of: "a"), let h = hma.firstIndex(where: { "hHkK".contains($0) }) { periodFirst = a < h }
        let info = _LocaleInfo(calendar: c, uses12Hour: j.contains("a") || j.contains("h") || j.contains("K"),
                               dayPeriodFirst: periodFirst, paddedHour: hm.contains("HH"))
        _localeInfoCache = info
        return info
    }

    private func _localeChanged() {
        _formatters = [:]
        _localeInfoCache = nil
    }

    /// The calendar dates are computed in: the picker's, with its locale and time zone.
    var _cal: Calendar { _localeInfo.calendar }

    private var _formatters: [String: DateFormatter] = [:]

    /// A formatter for a template (`"MMMd"`), in the picker's locale, calendar and time zone.
    func _formatter(_ template: String) -> DateFormatter {
        if let f = _formatters[template] { return f }
        let f = DateFormatter()
        f.locale = _effectiveLocale
        f.calendar = _cal
        f.timeZone = _cal.timeZone
        f.setLocalizedDateFormatFromTemplate(template)
        _formatters[template] = f
        return f
    }

    /// Whether the locale uses a 12-hour clock.
    var _uses12Hour: Bool { _localeInfo.uses12Hour }

    /// Whether the day period (AM/PM) comes before the hour, as in Korean and Chinese.
    var _dayPeriodFirst: Bool { _localeInfo.dayPeriodFirst }

    /// Whether 24-hour hours have two digits ("09").
    var _paddedHour: Bool { _localeInfo.paddedHour }

    // MARK: Value

    open var date: Date {
        get { _date }
        set { setDate(newValue, animated: false) }
    }

    open func setDate(_ date: Date, animated: Bool) {
        _date = _normalized(date)
        _content?.update(animated: animated)
        _AccessibilityTree.setNeedsUpdate()
    }

    open var minimumDate: Date? {
        get { _minimumDate }
        set {
            _minimumDate = newValue
            _rangeChanged()
        }
    }

    open var maximumDate: Date? {
        get { _maximumDate }
        set {
            _maximumDate = newValue
            _rangeChanged()
        }
    }

    /// The minutes the picker steps by: a divisor of 60 from 1 to 30; anything else means 1, as on iOS.
    open var minuteInterval: Int {
        get { _minuteInterval }
        set {
            _minuteInterval = (1...30).contains(newValue) && 60 % newValue == 0 ? newValue : 1
            _date = _normalized(_date)
            _rebuild()
        }
    }

    open var roundsToMinuteInterval = true {
        didSet { _date = _normalized(_date); _content?.update(animated: false) }
    }

    /// The countdown in seconds (whole minutes; at most 23 hours 59 minutes).
    open var countDownDuration: TimeInterval {
        get { _countDownDuration }
        set {
            let minutes = Int((max(0, newValue) / 60).rounded(.down))
            _countDownDuration = TimeInterval(min(minutes, 23 * 60 + 59) * 60)
            _content?.update(animated: false)
            _AccessibilityTree.setNeedsUpdate()
        }
    }

    private func _rangeChanged() {
        _date = _normalized(_date)
        _rebuild()
    }

    /// The date clamped to the minimum and maximum, and rounded to the minute interval where the picker
    /// shows the time.
    func _normalized(_ date: Date) -> Date {
        var d = date
        if roundsToMinuteInterval, _minuteInterval > 1, _mode == .time || _mode == .dateAndTime {
            let cal = _cal
            let minute = cal.component(.minute, from: d), second = cal.component(.second, from: d)
            let rounded = Int((Double(minute) / Double(_minuteInterval)).rounded()) * _minuteInterval
            if rounded != minute || second != 0 {
                d = cal.date(byAdding: .second, value: (rounded - minute) * 60 - second, to: d) ?? d
            }
        }
        if let lo = _effectiveMinimumDate, d < lo { d = lo }
        if let hi = _effectiveMaximumDate, d > hi { d = hi }
        return d
    }

    /// The limits in force: a minimum later than the maximum switches both off, as on iOS.
    var _effectiveMinimumDate: Date? { _rangeIsValid ? _minimumDate : nil }
    var _effectiveMaximumDate: Date? { _rangeIsValid ? _maximumDate : nil }
    private var _rangeIsValid: Bool {
        guard let lo = _minimumDate, let hi = _maximumDate else { return true }
        return lo <= hi
    }

    /// The user picked `date`: clamp it, keep it, tell the targets if it changed, and bring the display in line
    /// (the wheels spring back from a date out of range).
    func _userPicked(_ date: Date) {
        let new = _normalized(date)
        let changed = new != _date
        _date = new
        _content?.update(animated: true)
        _AccessibilityTree.setNeedsUpdate()
        if changed { sendActions(for: .valueChanged) }
    }

    func _userPickedCountDown(_ duration: TimeInterval) {
        // A countdown is never zero: it springs to one minute step.
        var seconds = max(0, duration)
        if seconds < 60 { seconds = TimeInterval(_minuteInterval * 60) }
        let changed = seconds != _countDownDuration
        _countDownDuration = seconds
        _content?.update(animated: true)
        _AccessibilityTree.setNeedsUpdate()
        if changed { sendActions(for: .valueChanged) }
    }

    // MARK: Content

    /// The view for the current mode and style, made when first needed after a change.
    var _content: (UIView & _DatePickerContent)? {
        if _needsRebuild { _makeContent() }
        return _contentStorage
    }

    /// The mode, style or another setting the content depends on changed: it's made again when next needed.
    func _rebuild() {
        _needsRebuild = true
        _contentStorage?.removeFromSuperview()
        _contentStorage = nil
        invalidateIntrinsicContentSize()
        setNeedsLayout()
        _AccessibilityTree.setNeedsUpdate()
    }

    private func _makeContent() {
        _needsRebuild = false
        let content: UIView & _DatePickerContent
        switch (datePickerStyle, _mode) {
        case (.wheels, _), (_, .countDownTimer), (_, .yearAndMonth):
            content = _DatePickerWheels(picker: self)
        case (.inline, .date), (.inline, .dateAndTime):
            content = _DatePickerInline(picker: self)
        default:
            content = _DatePickerCompact(picker: self)
        }
        _contentStorage = content
        content.isUserInteractionEnabled = isEnabled
        content.alpha = isEnabled ? 1 : 0.5
        addSubview(content)
        content.frame = bounds
        content.update(animated: false)
    }

    open override var intrinsicContentSize: CGSize { _content?.preferredSize ?? UIPickerView._defaultSize }

    open override func sizeThatFits(_ size: CGSize) -> CGSize { intrinsicContentSize }

    open override func layoutSubviews() {
        super.layoutSubviews()
        _content?.frame = bounds
    }

    open override var isEnabled: Bool {
        didSet { _content?.isUserInteractionEnabled = isEnabled; _content?.alpha = isEnabled ? 1 : 0.5 }
    }

    /// Touches go to the content's own controls, not the date picker's tracking.
    open override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {}
    open override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {}
    open override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {}
    open override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {}

    open override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        _content?.update(animated: false)
    }

    /// Not an element itself (a control is one by default, which would hide what's inside): the screen
    /// reader goes to the wheels, the days and the compact buttons.
    open override var isAccessibilityElement: Bool {
        get { _ax("isElement") ?? false }
        set { super.isAccessibilityElement = newValue }
    }

    // MARK: @generated stubs begin UIDatePicker
    // MARK: @generated stubs end
}

extension UIDatePicker {
    public enum Mode: Int, Sendable {
        case countDownTimer = 3
        case date = 1
        case dateAndTime = 2
        case time = 0
        case yearAndMonth = 4
    }
}

/// What each style's view does for the date picker.
@MainActor protocol _DatePickerContent: AnyObject {
    /// Shows the picker's date (or countdown).
    func update(animated: Bool)
    var preferredSize: CGSize { get }
}

// MARK: - Wheels

/// The wheels: a `UIPickerView` whose columns depend on the mode and locale. Months, days, hours and minutes
/// wrap around (as many cycles as anyone will spin), years and days of `.dateAndTime` don't.
final class _DatePickerWheels: UIView, _DatePickerContent, UIPickerViewDataSource, UIPickerViewAccessibilityDelegate {
    enum Column: Equatable {
        case month, day, year, dateDay, hour, minute, dayPeriod, countDownHours, countDownMinutes
    }

    unowned let picker: UIDatePicker
    let wheels = UIPickerView()
    private(set) var columns: [Column] = []
    /// How many times wrapping columns repeat.
    static let cycles = 200
    /// The first day of the `.dateAndTime` day column, and how many days it has.
    private var _dayBase = Date()
    private var _dayCount = 0
    private let _hoursLabel = UILabel()
    private let _minutesLabel = UILabel()
    private var _updating = false
    /// The month names, read once: Foundation builds a formatter each time it's asked for them.
    private lazy var _monthSymbols: [String] = picker._cal.standaloneMonthSymbols

    init(picker: UIDatePicker) {
        self.picker = picker
        super.init(frame: .zero)
        isOpaque = false
        columns = _columns()
        _resetDayColumn(around: picker.date)
        wheels._accessibilityOmitsPosition = true
        wheels.dataSource = self
        wheels.delegate = self
        addSubview(wheels)
        if picker.datePickerMode == .countDownTimer {
            for label in [_hoursLabel, _minutesLabel] {
                label.font = .systemFont(ofSize: 17, weight: .semibold)
                label.textColor = _PickerRowLabel.themeColor
                label.isUserInteractionEnabled = false
                addSubview(label)
            }
        }
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    var preferredSize: CGSize { UIPickerView._defaultSize }

    private func _columns() -> [Column] {
        let p = picker
        var time: [Column] = [.hour, .minute]
        if p._uses12Hour {
            if p._dayPeriodFirst { time.insert(.dayPeriod, at: 0) } else { time.append(.dayPeriod) }
        }
        switch p.datePickerMode {
        case .time: return time
        case .dateAndTime: return [.dateDay] + time
        case .countDownTimer: return [.countDownHours, .countDownMinutes]
        case .date: return _localeOrder("yMMMMd", [.month, .day, .year])
        case .yearAndMonth: return _localeOrder("yMMMM", [.month, .year])
        @unknown default: return time
        }
    }

    /// The date columns in the order the locale writes them.
    private func _localeOrder(_ template: String, _ columns: [Column]) -> [Column] {
        let format = DateFormatter.dateFormat(fromTemplate: template, options: 0, locale: picker._effectiveLocale) ?? "MMMM d y"
        func position(_ c: Column) -> Int {
            let letters: String
            switch c {
            case .month: letters = "ML"
            case .day: letters = "d"
            default: letters = "yu"
            }
            return format.firstIndex(where: { letters.contains($0) }).map { format.distance(from: format.startIndex, to: $0) } ?? 99
        }
        return columns.sorted { position($0) < position($1) }
    }

    private func _resetDayColumn(around date: Date) {
        let cal = picker._cal
        let today = cal.startOfDay(for: date)
        var start = cal.date(byAdding: .day, value: -5000, to: today) ?? today
        var end = cal.date(byAdding: .day, value: 5000, to: today) ?? today
        if let lo = picker._effectiveMinimumDate { start = max(start, cal.startOfDay(for: lo)) }
        if let hi = picker._effectiveMaximumDate { end = min(end, cal.startOfDay(for: hi)) }
        if end < start { end = start }
        _dayBase = start
        _dayCount = (cal.dateComponents([.day], from: start, to: end).day ?? 0) + 1
    }

    // MARK: Rows

    private func _base(_ column: Column) -> Int {
        switch column {
        case .month: return 12
        case .day: return 31
        case .hour: return picker._uses12Hour ? 12 : 24
        case .minute: return 60 / picker.minuteInterval
        case .countDownHours: return 24
        case .countDownMinutes: return 60 / picker.minuteInterval
        default: return 0
        }
    }

    private func _wraps(_ column: Column) -> Bool {
        switch column {
        case .month, .day, .hour, .minute, .countDownHours, .countDownMinutes: return true
        default: return false
        }
    }

    func numberOfComponents(in pickerView: UIPickerView) -> Int { columns.count }

    func pickerView(_ pickerView: UIPickerView, numberOfRowsInComponent component: Int) -> Int {
        let column = columns[component]
        switch column {
        case .year: return 9999
        case .dateDay: return _dayCount
        case .dayPeriod: return 2
        default: return _base(column) * Self.cycles
        }
    }

    /// The value a row stands for: a month (1–12), day, year, hour slot, minute slot, day period or day index.
    private func _value(_ column: Column, row: Int) -> Int {
        switch column {
        case .year: return row + 1
        case .dateDay, .dayPeriod: return row
        case .month, .day: return row % _base(column) + 1
        default: return row % _base(column)
        }
    }

    /// The row for a value nearest to the row the wheel shows now, so wrapping columns turn the short way.
    private func _row(_ column: Column, value: Int, near current: Int) -> Int {
        switch column {
        case .year: return max(0, value - 1)
        case .dateDay, .dayPeriod: return value
        default:
            let n = _base(column)
            let v = column == .month || column == .day ? value - 1 : value
            let middle = (Self.cycles / 2) * n
            let anchor = current >= 0 && current < n * Self.cycles ? current : middle
            var row = anchor - anchor % n + v
            if row - anchor > n / 2 { row -= n } else if anchor - row > n / 2 { row += n }
            // Stay away from the ends.
            if row < n || row >= n * (Self.cycles - 1) { row = middle + v }
            return row
        }
    }

    func pickerView(_ pickerView: UIPickerView, widthForComponent component: Int) -> CGFloat {
        let available = max(0, pickerView.bounds.width - 16 - UIPickerView._componentSpacing * CGFloat(columns.count - 1))
        let weights: [CGFloat] = columns.map {
            switch $0 {
            case .month: return 2.2
            case .day: return 0.9
            case .year: return 1.3
            case .dateDay: return 2.4
            case .countDownHours, .countDownMinutes: return 1.6
            default: return 1
            }
        }
        let total = weights.reduce(0, +)
        var width = available * weights[component] / total
        // Time columns sit close together, as iOS draws them.
        switch columns[component] {
        case .hour, .minute, .dayPeriod: width = min(width, 64)
        case .dateDay: width = min(width, 150)
        case .countDownHours, .countDownMinutes: width = min(width, 120)
        default: break
        }
        return width.rounded(.down)
    }

    func pickerView(_ pickerView: UIPickerView, rowHeightForComponent component: Int) -> CGFloat { UIPickerView._defaultRowHeight }

    func pickerView(_ pickerView: UIPickerView, attributedTitleForRow row: Int, forComponent component: Int) -> NSAttributedString? {
        let column = columns[component]
        let text = _title(column, row: row)
        let enabled = _isEnabled(column, row: row), look = traitCollection.theme._control(\.picker)
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        return NSAttributedString(string: text, attributes: [
            .font: look.title._font,
            .foregroundColor: (enabled ? look.content : look.disabledContent).dynamic,
            .paragraphStyle: style,
        ])
    }

    func _title(_ column: Column, row: Int) -> String {
        let p = picker
        let value = _value(column, row: row)
        switch column {
        case .month:
            let symbols = _monthSymbols
            return symbols.indices.contains(value - 1) ? symbols[value - 1] : "\(value)"
        case .day, .year, .countDownHours: return "\(value)"
        case .countDownMinutes: return "\(value * p.minuteInterval)"
        case .dateDay:
            guard let day = p._cal.date(byAdding: .day, value: value, to: _dayBase) else { return "" }
            if p._cal.isDateInToday(day) { return "Today" }
            return p._formatter("EEEMMMd").string(from: day)
        case .hour:
            if p._uses12Hour { return "\(value == 0 ? 12 : value)" }
            return p._paddedHour ? String(format: "%02d", value) : "\(value)"
        case .minute: return String(format: "%02d", value * p.minuteInterval)
        case .dayPeriod:
            let f = p._formatter("hma")
            return value == 0 ? f.amSymbol : f.pmSymbol
        }
    }

    // MARK: Composing dates

    /// The date the wheels show with one column's value replaced (to grey out rows that fall outside the range).
    private func _composed(replacing column: Column? = nil, with row: Int? = nil) -> Date? {
        let p = picker
        let cal = p._cal
        func value(_ c: Column) -> Int? {
            if c == column, let row { return _value(c, row: row) }
            guard let i = columns.firstIndex(of: c) else { return nil }
            let selected = wheels.selectedRow(inComponent: i)
            return selected < 0 ? nil : _value(c, row: selected)
        }
        var parts = cal.dateComponents([.era, .year, .month, .day, .hour, .minute, .second], from: p.date)
        parts.second = 0
        if let m = value(.month) { parts.month = m }
        if let y = value(.year) { parts.year = y; parts.era = nil }
        if p.datePickerMode == .yearAndMonth { parts.day = 1 }
        if let d = value(.day) {
            // A day the month lacks (31 April) becomes its last day.
            let first = cal.date(from: DateComponents(era: parts.era, year: parts.year, month: parts.month, day: 1))
            let length = first.flatMap { cal.range(of: .day, in: .month, for: $0)?.count } ?? 31
            parts.day = min(d, length)
        }
        if let index = value(.dateDay), let day = cal.date(byAdding: .day, value: index, to: _dayBase) {
            let c = cal.dateComponents([.era, .year, .month, .day], from: day)
            parts.era = c.era; parts.year = c.year; parts.month = c.month; parts.day = c.day
        }
        if let h = value(.hour) {
            if p._uses12Hour {
                let pm = value(.dayPeriod) ?? ((parts.hour ?? 0) >= 12 ? 1 : 0)
                parts.hour = h + pm * 12
            } else {
                parts.hour = h
            }
        } else if let pm = value(.dayPeriod), let hour = parts.hour {
            parts.hour = hour % 12 + pm * 12
        }
        if let m = value(.minute) { parts.minute = m * p.minuteInterval }
        return cal.date(from: parts)
    }

    private func _isEnabled(_ column: Column, row: Int) -> Bool {
        let p = picker
        switch column {
        case .countDownHours, .countDownMinutes: return true
        case .day:
            // Days the selected month doesn't have are grey.
            guard let mi = columns.firstIndex(of: .month) else { return true }
            let cal = p._cal
            var parts = cal.dateComponents([.year, .month], from: p.date)
            let monthRow = wheels.selectedRow(inComponent: mi)
            if monthRow >= 0 { parts.month = _value(.month, row: monthRow) }
            if let yi = columns.firstIndex(of: .year), wheels.selectedRow(inComponent: yi) >= 0 { parts.year = _value(.year, row: wheels.selectedRow(inComponent: yi)) }
            parts.day = 1
            let length = cal.date(from: parts).flatMap { cal.range(of: .day, in: .month, for: $0)?.count } ?? 31
            if _value(.day, row: row) > length { return false }
        default: break
        }
        guard p._effectiveMinimumDate != nil || p._effectiveMaximumDate != nil else { return true }
        guard let date = _composed(replacing: column, with: row) else { return true }
        let cal = p._cal
        let granularity: Calendar.Component
        switch column {
        case .year: granularity = .year
        case .month: granularity = p.datePickerMode == .yearAndMonth || p.datePickerMode == .date ? .month : .minute
        case .day, .dateDay: granularity = .day
        default: granularity = .minute
        }
        if let lo = p._effectiveMinimumDate, cal.compare(date, to: lo, toGranularity: granularity) == .orderedAscending { return false }
        if let hi = p._effectiveMaximumDate, cal.compare(date, to: hi, toGranularity: granularity) == .orderedDescending { return false }
        return true
    }

    func pickerView(_ pickerView: UIPickerView, didSelectRow row: Int, inComponent component: Int) {
        guard !_updating else { return }
        if picker.datePickerMode == .countDownTimer {
            let hi = columns.firstIndex(of: .countDownHours).map { _value(.countDownHours, row: wheels.selectedRow(inComponent: $0)) } ?? 0
            let mi = columns.firstIndex(of: .countDownMinutes).map { _value(.countDownMinutes, row: wheels.selectedRow(inComponent: $0)) } ?? 0
            picker._userPickedCountDown(TimeInterval(hi * 3600 + mi * picker.minuteInterval * 60))
            return
        }
        guard let date = _composed() else { return }
        picker._userPicked(date)
    }

    // MARK: Showing the value

    func update(animated: Bool) {
        let p = picker
        _updating = true
        defer { _updating = false }
        if p.datePickerMode == .countDownTimer {
            let minutes = max(1, Int(p.countDownDuration / 60))
            _select(.countDownHours, value: minutes / 60, animated: animated)
            _select(.countDownMinutes, value: (minutes % 60) / p.minuteInterval, animated: animated)
        } else {
            let cal = p._cal
            let c = cal.dateComponents([.year, .month, .day, .hour, .minute], from: p.date)
            if columns.contains(.dateDay) {
                var index = cal.dateComponents([.day], from: _dayBase, to: cal.startOfDay(for: p.date)).day ?? 0
                if index < 0 || index >= _dayCount {
                    _resetDayColumn(around: p.date)
                    wheels.reloadAllComponents()
                    index = cal.dateComponents([.day], from: _dayBase, to: cal.startOfDay(for: p.date)).day ?? 0
                }
                _select(.dateDay, value: index, animated: animated)
            }
            _select(.month, value: c.month ?? 1, animated: animated)
            _select(.day, value: c.day ?? 1, animated: animated)
            _select(.year, value: c.year ?? 1, animated: animated)
            let hour = c.hour ?? 0
            _select(.hour, value: p._uses12Hour ? hour % 12 : hour, animated: animated)
            _select(.minute, value: (c.minute ?? 0) / p.minuteInterval, animated: animated)
            _select(.dayPeriod, value: hour >= 12 ? 1 : 0, animated: animated)
        }
        wheels._refreshVisibleRows()
        setNeedsLayout()
    }

    private func _select(_ column: Column, value: Int, animated: Bool) {
        guard let i = columns.firstIndex(of: column) else { return }
        let current = wheels.selectedRow(inComponent: i)
        let row = _row(column, value: value, near: current)
        if row != current { wheels._selectClamped(row, inComponent: i, animated: animated) }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        wheels.frame = bounds
        wheels.layoutIfNeeded()
        guard picker.datePickerMode == .countDownTimer, columns.count == 2 else { return }
        // "hours" and "min" sit after the numbers, on the selection band.
        let minutes = Int(max(60, picker.countDownDuration) / 60)
        _hoursLabel.text = minutes / 60 == 1 ? "hour" : "hours"
        _minutesLabel.text = "min"
        for (i, label) in [_hoursLabel, _minutesLabel].enumerated() {
            let frame = wheels._componentFrame(i)
            let size = label.intrinsicContentSize
            let x = frame.midX + 18
            label.frame = CGRect(x: x, y: bounds.midY - size.height / 2, width: size.width, height: size.height)
        }
    }

    // MARK: Accessibility

    override var accessibilityElements: [Any]? {
        get { [wheels] }
        set { super.accessibilityElements = newValue }
    }

    /// What each wheel is, since its rows are bare numbers.
    func pickerView(_ pickerView: UIPickerView, accessibilityLabelForComponent component: Int) -> String? {
        guard columns.indices.contains(component) else { return nil }
        switch columns[component] {
        case .month: return "Month"
        case .day: return "Day"
        case .year: return "Year"
        case .dateDay: return "Date"
        case .hour: return "Hour"
        case .minute: return "Minute"
        case .dayPeriod: return "AM or PM"
        case .countDownHours: return "Hours"
        case .countDownMinutes: return "Minutes"
        }
    }
}

// MARK: - Inline

/// The inline style: a month calendar; for `.dateAndTime`, a "Time" row below it with a time button.
final class _DatePickerInline: UIView, _DatePickerContent {
    unowned let picker: UIDatePicker
    let grid = _CalendarGridView()
    private let _timeLabel = UILabel()
    private var _timeButton: _DatePickerPill?
    private let _separator = UIView()

    init(picker: UIDatePicker) {
        self.picker = picker
        super.init(frame: .zero)
        isOpaque = false
        addSubview(grid)
        grid.isDaySelected = { [unowned self] day in day == _Day(self.picker.date, calendar: self.picker._cal) }
        grid.onTapDay = { [unowned self] day in self._picked(day) }
        grid.onExpandedChange = { [unowned self] _ in self.setNeedsLayout() }
        if picker.datePickerMode == .dateAndTime {
            _timeLabel.text = "Time"
            _timeLabel.font = .systemFont(ofSize: 17)
            addSubview(_timeLabel)
            _separator.backgroundColor = .separator
            addSubview(_separator)
            let button = _DatePickerPill(picker: picker, part: .time)
            _timeButton = button
            addSubview(button)
        }
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    private static let timeRowHeight: CGFloat = 52

    var preferredSize: CGSize {
        CGSize(width: 320, height: grid.preferredHeight + (picker.datePickerMode == .dateAndTime ? Self.timeRowHeight : 0))
    }

    /// A day was tapped: keep the time of day, change the date.
    private func _picked(_ day: _Day) {
        let cal = picker._cal
        var parts = cal.dateComponents([.hour, .minute, .second], from: picker.date)
        parts.year = day.year
        parts.month = day.month
        parts.day = day.day
        guard let date = cal.date(from: parts) else { return }
        picker._userPicked(date)
    }

    func update(animated: Bool) {
        let cal = picker._cal
        grid.calendar = cal
        if picker._effectiveMinimumDate != nil || picker._effectiveMaximumDate != nil {
            grid.availableRange = DateInterval(start: picker._effectiveMinimumDate ?? .distantPast, end: max(picker._effectiveMaximumDate ?? .distantFuture, picker._effectiveMinimumDate ?? .distantPast))
        } else {
            grid.availableRange = nil
        }
        let day = _Day(picker.date, calendar: cal)
        grid.setMonth(year: day.year, month: day.month, notify: false)
        grid.daysView.reload()
        _timeButton?.update()
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let b = bounds
        let timeHeight = _timeButton == nil ? 0 : Self.timeRowHeight
        grid.frame = CGRect(x: 0, y: 0, width: b.width, height: max(0, b.height - timeHeight))
        guard let button = _timeButton else { return }
        let rowTop = b.height - timeHeight
        _separator.frame = CGRect(x: 16, y: rowTop, width: b.width - 32, height: 1 / max(1, contentScaleFactor))
        let size = button.intrinsicContentSize
        button.frame = CGRect(x: b.width - 16 - size.width, y: rowTop + (timeHeight - size.height) / 2, width: size.width, height: size.height)
        let labelSize = _timeLabel.intrinsicContentSize
        _timeLabel.frame = CGRect(x: 16, y: rowTop + (timeHeight - labelSize.height) / 2, width: labelSize.width, height: labelSize.height)
    }
}

// MARK: - Compact

/// The compact style: a date button and a time button (gray rounded rects) that open the inline calendar and
/// the time wheels in a floating card.
final class _DatePickerCompact: UIView, _DatePickerContent {
    unowned let picker: UIDatePicker
    private var _pills: [_DatePickerPill] = []
    static let spacing: CGFloat = 6

    init(picker: UIDatePicker) {
        self.picker = picker
        super.init(frame: .zero)
        isOpaque = false
        switch picker.datePickerMode {
        case .date: _pills = [_DatePickerPill(picker: picker, part: .date)]
        case .time: _pills = [_DatePickerPill(picker: picker, part: .time)]
        default: _pills = [_DatePickerPill(picker: picker, part: .date), _DatePickerPill(picker: picker, part: .time)]
        }
        for pill in _pills { addSubview(pill) }
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    var preferredSize: CGSize {
        let sizes = _pills.map(\.intrinsicContentSize)
        let width = sizes.map(\.width).reduce(0, +) + Self.spacing * CGFloat(max(0, sizes.count - 1))
        return CGSize(width: width, height: sizes.map(\.height).max() ?? 34)
    }

    func update(animated: Bool) {
        for pill in _pills { pill.update() }
        picker.invalidateIntrinsicContentSize()
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let total = preferredSize.width
        var x: CGFloat
        switch picker.effectiveContentHorizontalAlignment {
        case .left, .leading: x = 0
        case .fill: x = 0
        case .right, .trailing, .center: x = bounds.width - total
        @unknown default: x = bounds.width - total
        }
        x = max(0, x)
        for pill in _pills {
            let s = pill.intrinsicContentSize
            pill.frame = CGRect(x: x, y: (bounds.height - s.height) / 2, width: s.width, height: s.height)
            x += s.width + Self.spacing
        }
    }
}

/// A gray rounded button showing the date or the time; tapping it opens the matching picker in a card. Its
/// text is tinted while the card is open.
final class _DatePickerPill: UIControl {
    enum Part { case date, time }
    unowned let picker: UIDatePicker
    let part: Part
    private let _label = UILabel()
    private var _popover: _PickerPopover?
    private var _inner: UIDatePicker?

    init(picker: UIDatePicker, part: Part) {
        self.picker = picker
        self.part = part
        super.init(frame: .zero)
        isOpaque = false
        _label.isUserInteractionEnabled = false
        addSubview(_label)
        addAction(UIAction { [weak self] _ in self?._open() }, for: .touchUpInside)
        accessibilityTraits = .button
        update()
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override var _defaultActionIsSingleTap: Bool { true }

    var isOpen: Bool { _popover != nil }

    func update() {
        let f = part == .date ? picker._formatter("yMMMd") : picker._formatter(picker._uses12Hour ? "hma" : "Hm")
        _label.text = f.string(from: picker.date)
        _applyTheme()
        accessibilityLabel = part == .date ? picker._formatter("yMMMMEEEEd").string(from: picker.date) : _label.text
        if let inner = _inner, inner.date != picker.date { inner.date = picker.date }
        invalidateIntrinsicContentSize()
        setNeedsLayout()
    }

    override var intrinsicContentSize: CGSize {
        let s = _label.intrinsicContentSize, style = _style
        return CGSize(width: ceil(s.width) + 2 * style.padding, height: style.height)
    }

    private var _style: UITheme.Controls.CompactDatePicker { traitCollection.theme._control(\.compactDatePicker) }

    private func _applyTheme() {
        let style = _style, traits = traitCollection
        layer.cornerRadius = traits.theme.shapes.radius(style.corner, for: CGSize(width: 100, height: style.height))
        layer.borderWidth = style.outlineWidth
        layer.borderColor = style.outline.resolved(with: traits).cgColor
        backgroundColor = style.background.dynamic
        _label.font = style.title._font
        _label.textColor = isOpen ? style.openContent.resolved(with: traits, tint: tintColor) : style.content.dynamic
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        _applyTheme()
        guard previousTraitCollection?.theme != traitCollection.theme else { return }
        invalidateIntrinsicContentSize()
        setNeedsLayout()
        picker.invalidateIntrinsicContentSize()
        superview?.setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let s = _label.intrinsicContentSize
        _label.frame = CGRect(x: (bounds.width - s.width) / 2, y: (bounds.height - s.height) / 2, width: s.width, height: s.height)
    }

    override func _controlStateDidChange() {
        super._controlStateDidChange()
        alpha = isHighlighted ? 0.6 : 1
    }

    /// Opens a card with an inline calendar (date) or wheels (time) bound to the picker.
    private func _open() {
        guard _popover == nil else { return }
        let inner = UIDatePicker()
        inner.locale = picker.locale
        if let calendar = picker._calendarIfSet { inner.calendar = calendar }
        inner.timeZone = picker.timeZone
        inner.minuteInterval = picker.minuteInterval
        inner.roundsToMinuteInterval = picker.roundsToMinuteInterval
        inner.minimumDate = picker.minimumDate
        inner.maximumDate = picker.maximumDate
        inner.datePickerMode = part == .date ? .date : .time
        inner.preferredDatePickerStyle = part == .date ? .inline : .wheels
        inner.date = picker.date
        inner.tintColor = picker.tintColor
        inner.addAction(UIAction { [weak self] _ in self?._innerChanged() }, for: .valueChanged)
        _inner = inner
        let size = part == .date ? CGSize(width: 340, height: inner.intrinsicContentSize.height + 8) : CGSize(width: 240, height: 216)
        let container = _PopoverContent(inner: inner)
        _popover = _PickerPopover.present(container, size: size, from: self) { [weak self] in
            guard let self else { return }
            self._popover = nil
            self._inner = nil
            self.update()
            self.picker.sendActions(for: .editingDidEnd)
        }
        guard _popover != nil else { _inner = nil; return }
        picker.sendActions(for: .editingDidBegin)
        update()
    }

    /// The card's picker changed: the date part (or the time part) goes into the picker.
    private func _innerChanged() {
        guard let inner = _inner else { return }
        let cal = picker._cal
        let keep: Set<Calendar.Component> = part == .date ? [.hour, .minute, .second] : [.era, .year, .month, .day]
        let take: Set<Calendar.Component> = part == .date ? [.era, .year, .month, .day] : [.hour, .minute]
        var parts = cal.dateComponents(keep, from: picker.date)
        let new = cal.dateComponents(take, from: inner.date)
        if part == .date {
            parts.era = new.era; parts.year = new.year; parts.month = new.month; parts.day = new.day
        } else {
            parts.hour = new.hour; parts.minute = new.minute; parts.second = 0
        }
        guard let date = cal.date(from: parts) else { return }
        picker._userPicked(date)
    }

    func dismissPopover() { _popover?.dismiss(animated: false) }

    /// The picker left the screen (its controller was popped, say): its card goes too, as a popover would.
    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { dismissPopover() }
    }
}

/// Holds the card's picker, inset a little.
final class _PopoverContent: UIView {
    let inner: UIView

    init(inner: UIView) {
        self.inner = inner
        super.init(frame: .zero)
        isOpaque = false
        addSubview(inner)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        inner.frame = bounds.insetBy(dx: 4, dy: 4)
    }
}

extension UIDatePicker {
    /// The calendar set in code, if any (the getter falls back to the current one).
    var _calendarIfSet: Calendar? { _calendar }
}

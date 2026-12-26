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

/// A month calendar (the grid in CalendarGrid.swift) with iOS 16's selection behaviors and decorations.
@preconcurrency @MainActor open class UICalendarView: UIView {
    let _grid = _CalendarGridView()
    private var _calendar: Calendar = .current
    private var _locale: Locale = .current
    private var _timeZone: TimeZone?

    public override init(frame: CGRect) {
        super.init(frame: frame)
        _calendarSetup()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        _calendarSetup()
    }

    private func _calendarSetup() {
        isOpaque = false
        _grid.dayRowHeight = 48
        addSubview(_grid)
        _grid.isDaySelected = { [unowned self] day in
            switch self.selectionBehavior {
            case let single as UICalendarSelectionSingleDate:
                return _Day(single.selectedDate, calendar: self._effectiveCalendar) == day
            case let multi as UICalendarSelectionMultiDate:
                return multi.selectedDates.contains { _Day($0, calendar: self._effectiveCalendar) == day }
            default: return false
            }
        }
        _grid.selectedWeekDay = { [unowned self] in
            guard let week = (self.selectionBehavior as? UICalendarSelectionWeekOfYear)?.selectedWeekOfYear else { return nil }
            return self._firstDay(ofWeek: week)
        }
        _grid.canSelectDay = { [unowned self] day in self.selectionBehavior?._canSelect(day, in: self) ?? true }
        _grid.onTapDay = { [unowned self] day in self.selectionBehavior?._tapped(day, in: self) }
        _grid.onMonthChange = { [unowned self] year, month in
            let previous = DateComponents(calendar: self._effectiveCalendar, year: year, month: month)
            self.delegate?.calendarView(self, didChangeVisibleDateComponentsFrom: previous)
        }
        _configureGrid()
    }

    // MARK: Configuration

    open weak var delegate: (any UICalendarViewDelegate)? { didSet { _configureGrid() } }

    open var calendar: Calendar {
        get { _calendar }
        set {
            _calendar = newValue
            _configureGrid()
        }
    }

    open var locale: Locale {
        get { _locale }
        set {
            _locale = newValue
            _configureGrid()
        }
    }

    open var timeZone: TimeZone? {
        get { _timeZone }
        set {
            _timeZone = newValue
            _configureGrid()
        }
    }

    open var fontDesign: UIFontDescriptor.SystemDesign {
        get { _grid.fontDesign }
        set { _grid.fontDesign = newValue }
    }

    open var availableDateRange = DateInterval(start: .distantPast, end: .distantFuture) {
        didSet {
            _grid.availableRange = availableDateRange
            // The visible month moves into the range if it left it.
            if !_grid.canShowMonth(offset: 0) {
                let target = availableDateRange.start > _grid.firstOfMonth ? availableDateRange.start : availableDateRange.end
                let day = _Day(target, calendar: _effectiveCalendar)
                _grid.setMonth(year: day.year, month: day.month, notify: true)
            }
        }
    }

    open var wantsDateDecorations = true { didSet { _configureGrid() } }

    open var selectionBehavior: UICalendarSelection? {
        didSet {
            if oldValue !== selectionBehavior { oldValue?._calendarView = nil }
            selectionBehavior?._calendarView = self
            _grid.daysView.reload()
        }
    }

    /// The calendar with the view's locale and time zone, as the grid uses it. Kept, as drawing asks for it
    /// several times a day cell.
    var _effectiveCalendar: Calendar {
        if let c = _effectiveCalendarCache { return c }
        var c = _calendar
        c.locale = _locale
        if let tz = _timeZone { c.timeZone = tz }
        _effectiveCalendarCache = c
        return c
    }

    private var _effectiveCalendarCache: Calendar?

    private func _configureGrid() {
        _effectiveCalendarCache = nil
        _grid.calendar = _effectiveCalendar
        if wantsDateDecorations, delegate != nil {
            _grid.decoration = { [unowned self] day in
                self.delegate?.calendarView(self, decorationFor: day.components(in: self._effectiveCalendar))
            }
        } else {
            _grid.decoration = nil
        }
        _grid.availableRange = availableDateRange
        _grid.daysView.reload()
    }

    // MARK: Visible month

    open var visibleDateComponents: DateComponents {
        get { DateComponents(calendar: _effectiveCalendar, year: _grid.year, month: _grid.month) }
        set { setVisibleDateComponents(newValue, animated: false) }
    }

    open func setVisibleDateComponents(_ dateComponents: DateComponents, animated: Bool) {
        let calendar = _effectiveCalendar
        var year = dateComponents.year, month = dateComponents.month
        if year == nil || month == nil, let date = dateComponents.date ?? (dateComponents.calendar ?? calendar).date(from: dateComponents) {
            let c = calendar.dateComponents([.year, .month], from: date)
            year = year ?? c.year
            month = month ?? c.month
        }
        guard let year else { return }
        // Setting it in code doesn't call the delegate, as on iOS.
        _grid.setMonth(year: year, month: month ?? 1, notify: false)
        if animated { _grid.daysView.flash(direction: 0) }
    }

    open func reloadDecorations(forDateComponents dates: [DateComponents], animated: Bool) {
        let calendar = _effectiveCalendar
        _grid.daysView.reloadDecorations(for: dates.compactMap { _Day($0, calendar: calendar) })
    }

    // MARK: Selection support

    /// The first day of a week given as `yearForWeekOfYear` and `weekOfYear` (or any date in it).
    func _firstDay(ofWeek week: DateComponents) -> _Day? {
        let calendar = _effectiveCalendar
        if let y = week.yearForWeekOfYear, let w = week.weekOfYear {
            var c = DateComponents()
            c.yearForWeekOfYear = y
            c.weekOfYear = w
            c.weekday = calendar.firstWeekday
            return calendar.date(from: c).map { _Day($0, calendar: calendar) }
        }
        return _Day(week, calendar: calendar)
    }

    func _weekComponents(of day: _Day) -> DateComponents? {
        let calendar = _effectiveCalendar
        guard let date = day.date(in: calendar) else { return nil }
        let c = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
        var week = DateComponents()
        week.calendar = calendar
        week.yearForWeekOfYear = c.yearForWeekOfYear
        week.weekOfYear = c.weekOfYear
        return week
    }

    func _selectionChanged() {
        _grid.daysView.setNeedsDisplay()
        _AccessibilityTree.setNeedsUpdate()
    }

    // MARK: Layout

    open override var intrinsicContentSize: CGSize { _grid.intrinsicContentSize }

    open override func sizeThatFits(_ size: CGSize) -> CGSize { _grid.sizeThatFits(size) }

    open override func layoutSubviews() {
        super.layoutSubviews()
        _grid.frame = bounds
    }

    // MARK: @generated stubs begin UICalendarView
    // MARK: @generated stubs end
}

extension UICalendarView {
    /// What a day shows below its number: a dot, an image, or a view the app makes.
    @preconcurrency @MainActor open class Decoration: NSObject {
        enum _Kind {
            case dot(UIColor?, UICalendarView.DecorationSize)
            case image(UIImage?, UIColor?, UICalendarView.DecorationSize)
            case custom(() -> UIView)
        }

        var _kind: _Kind = .dot(nil, .medium)

        public required override init() { super.init() }

        @discardableResult open class func customView(_ customViewProvider: @escaping () -> UIView) -> Self {
            let decoration = self.init()
            decoration._kind = .custom(customViewProvider)
            return decoration
        }

        @preconcurrency @MainActor public static func `default`(color: UIColor? = nil, size: UICalendarView.DecorationSize = .medium) -> UICalendarView.Decoration {
            let decoration = UICalendarView.Decoration()
            decoration._kind = .dot(color, size)
            return decoration
        }

        @preconcurrency @MainActor public static func image(_ image: UIImage?, color: UIColor? = nil, size: UICalendarView.DecorationSize = .medium) -> UICalendarView.Decoration {
            let decoration = UICalendarView.Decoration()
            decoration._kind = .image(image, color, size)
            return decoration
        }
    }

    public enum DecorationSize: Int, Sendable {
        case large = 2
        case medium = 1
        case small = 0
    }
}

// MARK: - Selection behaviors

@preconcurrency @MainActor open class UICalendarSelection: NSObject {
    weak var _calendarView: UICalendarView?

    public override init() { super.init() }

    /// Asks the delegate again which dates can be selected.
    open func updateSelectableDates() {
        _calendarView?._grid.daysView.reload()
    }

    func _canSelect(_ day: _Day, in view: UICalendarView) -> Bool { true }
    func _tapped(_ day: _Day, in view: UICalendarView) {}
}

@preconcurrency @MainActor open class UICalendarSelectionSingleDate: UICalendarSelection {
    private weak var _delegate: (any UICalendarSelectionSingleDateDelegate)?
    private var _selectedDate: DateComponents?

    public init(delegate: (any UICalendarSelectionSingleDateDelegate)?) {
        _delegate = delegate
        super.init()
    }

    public override init() { super.init() }

    open var delegate: (any UICalendarSelectionSingleDateDelegate)? { _delegate }

    open var selectedDate: DateComponents? {
        get { _selectedDate }
        set { setSelected(newValue, animated: false) }
    }

    /// Selects a date in code (without asking or telling the delegate), and shows its month.
    open func setSelected(_ selectedDate: DateComponents?, animated: Bool) {
        _selectedDate = selectedDate
        guard let view = _calendarView else { return }
        if let day = _Day(selectedDate, calendar: view._effectiveCalendar) {
            view._grid.setMonth(year: day.year, month: day.month, notify: false)
        }
        view._selectionChanged()
    }

    override func _canSelect(_ day: _Day, in view: UICalendarView) -> Bool {
        guard let d = _delegate else { return true }
        return _OptionalRequirement.probe { d.dateSelection(self, canSelectDate: day.components(in: view._effectiveCalendar)) } ?? true
    }

    override func _tapped(_ day: _Day, in view: UICalendarView) {
        if _Day(_selectedDate, calendar: view._effectiveCalendar) == day {
            // A tap on the selected date clears the selection, unless the delegate refuses a nil date.
            if let d = _delegate, _OptionalRequirement.probe({ d.dateSelection(self, canSelectDate: nil) }) == false { return }
            _selectedDate = nil
            view._selectionChanged()
            _delegate?.dateSelection(self, didSelectDate: nil)
            return
        }
        let components = day.components(in: view._effectiveCalendar)
        _selectedDate = components
        view._selectionChanged()
        _delegate?.dateSelection(self, didSelectDate: components)
    }

    // MARK: @generated stubs begin UICalendarSelectionSingleDate
    // MARK: @generated stubs end
}

@preconcurrency @MainActor open class UICalendarSelectionMultiDate: UICalendarSelection {
    private weak var _delegate: (any UICalendarSelectionMultiDateDelegate)?
    private var _selectedDates: [DateComponents] = []

    public init(delegate: (any UICalendarSelectionMultiDateDelegate)?) {
        _delegate = delegate
        super.init()
    }

    public override init() { super.init() }

    open var delegate: (any UICalendarSelectionMultiDateDelegate)? { _delegate }

    open var selectedDates: [DateComponents] {
        get { _selectedDates }
        set { setSelectedDates(newValue, animated: false) }
    }

    open func setSelectedDates(_ selectedDates: [DateComponents], animated: Bool) {
        _selectedDates = selectedDates
        _calendarView?._selectionChanged()
    }

    override func _canSelect(_ day: _Day, in view: UICalendarView) -> Bool {
        let calendar = view._effectiveCalendar
        guard let d = _delegate else { return true }
        // A selected date only needs to be deselectable.
        if _selectedDates.contains(where: { _Day($0, calendar: calendar) == day }) {
            return _OptionalRequirement.probe { d.multiDateSelection(self, canDeselectDate: day.components(in: calendar)) } ?? true
        }
        return _OptionalRequirement.probe { d.multiDateSelection(self, canSelectDate: day.components(in: calendar)) } ?? true
    }

    override func _tapped(_ day: _Day, in view: UICalendarView) {
        let calendar = view._effectiveCalendar
        let components = day.components(in: calendar)
        if let i = _selectedDates.firstIndex(where: { _Day($0, calendar: calendar) == day }) {
            _selectedDates.remove(at: i)
            view._selectionChanged()
            _delegate?.multiDateSelection(self, didDeselectDate: components)
        } else {
            _selectedDates.append(components)
            view._selectionChanged()
            _delegate?.multiDateSelection(self, didSelectDate: components)
        }
    }

    // MARK: @generated stubs begin UICalendarSelectionMultiDate
    // MARK: @generated stubs end
}

@preconcurrency @MainActor open class UICalendarSelectionWeekOfYear: UICalendarSelection {
    private weak var _delegate: (any UICalendarSelectionWeekOfYearDelegate)?
    private var _selectedWeek: DateComponents?

    public init(delegate: (any UICalendarSelectionWeekOfYearDelegate)?) {
        _delegate = delegate
        super.init()
    }

    public override init() { super.init() }

    open var delegate: (any UICalendarSelectionWeekOfYearDelegate)? { _delegate }

    open var selectedWeekOfYear: DateComponents? {
        get { _selectedWeek }
        set { setSelected(newValue, animated: false) }
    }

    open func setSelected(_ selectedWeekOfYear: DateComponents?, animated: Bool) {
        _selectedWeek = selectedWeekOfYear
        guard let view = _calendarView else { return }
        if let week = selectedWeekOfYear, let day = view._firstDay(ofWeek: week) {
            view._grid.setMonth(year: day.year, month: day.month, notify: false)
        }
        view._selectionChanged()
    }

    override func _canSelect(_ day: _Day, in view: UICalendarView) -> Bool {
        guard let d = _delegate, let week = view._weekComponents(of: day) else { return true }
        return _OptionalRequirement.probe { d.week(ofYearSelection: self, canSelectWeekOfYear: week) } ?? true
    }

    override func _tapped(_ day: _Day, in view: UICalendarView) {
        guard let week = view._weekComponents(of: day) else { return }
        if let current = _selectedWeek, current.yearForWeekOfYear == week.yearForWeekOfYear, current.weekOfYear == week.weekOfYear { return }
        _selectedWeek = week
        view._selectionChanged()
        _delegate?.week(ofYearSelection: self, didSelectWeekOfYear: week)
    }

    // MARK: @generated stubs begin UICalendarSelectionWeekOfYear
    // MARK: @generated stubs end
}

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

/// A year, month and day in a calendar, compared by value (unlike `DateComponents`, whose equality also
/// looks at which other fields are set).
struct _Day: Hashable {
    var year: Int
    var month: Int
    var day: Int

    init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    init?(_ components: DateComponents?, calendar: Calendar) {
        guard let c = components else { return nil }
        if let y = c.year, let m = c.month, let d = c.day {
            self.init(year: y, month: m, day: d)
        } else if let date = c.date ?? (c.calendar ?? calendar).date(from: c) {
            let parts = calendar.dateComponents([.year, .month, .day], from: date)
            guard let y = parts.year, let m = parts.month, let d = parts.day else { return nil }
            self.init(year: y, month: m, day: d)
        } else {
            return nil
        }
    }

    init(_ date: Date, calendar: Calendar) {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(year: c.year ?? 1, month: c.month ?? 1, day: c.day ?? 1)
    }

    func date(in calendar: Calendar) -> Date? {
        calendar.date(from: DateComponents(year: year, month: month, day: day))
    }

    func components(in calendar: Calendar) -> DateComponents {
        DateComponents(calendar: calendar, year: year, month: month, day: day)
    }
}

/// The month grid that `UICalendarView` and the inline `UIDatePicker` show: a header with the month and year
/// (tap it for month and year wheels) and the previous and next month buttons, the weekday symbols, and six
/// rows of days. What's selected, what can be picked and the decorations come from the closures its owner sets.
final class _CalendarGridView: UIView {
    // MARK: Configuration

    var calendar: Calendar = .current {
        didSet {
            guard calendar != oldValue || calendar.locale != oldValue.locale else { return }
            _titleFormatter = nil
            _contentChanged()
        }
    }
    private var _titleFormatter: DateFormatter?
    /// The month shown: `year` and `month`.
    private(set) var year = 2000
    private(set) var month = 1
    /// Dates outside it are dimmed and can't be picked; months entirely outside it can't be shown.
    var availableRange: DateInterval? { didSet { if availableRange != oldValue { _contentChanged() } } }
    /// The height of a row of days.
    var dayRowHeight: CGFloat = 44 { didSet { invalidateIntrinsicContentSize(); setNeedsLayout() } }
    var fontDesign: UIFontDescriptor.SystemDesign = .default { didSet { _contentChanged() } }

    var isDaySelected: (_Day) -> Bool = { _ in false }
    /// The selected week, as the date of a day in it.
    var selectedWeekDay: () -> _Day? = { nil }
    var canSelectDay: (_Day) -> Bool = { _ in true }
    var decoration: ((_Day) -> UICalendarView.Decoration?)?
    var onTapDay: ((_Day) -> Void)?
    /// Called after the visible month changed (by the user or code), with the previous month.
    var onMonthChange: ((_ previousYear: Int, _ previousMonth: Int) -> Void)?
    /// Called when the month and year wheels show or hide, which may change the preferred height.
    var onExpandedChange: ((Bool) -> Void)?

    // MARK: Subviews

    let titleControl = _CalendarTitleControl()
    let previousButton = _ChevronButton(direction: .left)
    let nextButton = _ChevronButton(direction: .right)
    let daysView = _CalendarDaysView()
    private var _monthYearPicker: UIPickerView?
    private var _monthYearSource: _MonthYearSource?
    private(set) var isExpanded = false

    static let headerHeight: CGFloat = 44
    static let weekdayHeight: CGFloat = 20
    static let horizontalPadding: CGFloat = 8

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        let now = _Day(Date(), calendar: calendar)
        year = now.year
        month = now.month
        titleControl.addAction(UIAction { [weak self] _ in self?.toggleExpanded() }, for: .touchUpInside)
        previousButton.addAction(UIAction { [weak self] _ in self?.showMonth(offset: -1, animated: true) }, for: .touchUpInside)
        nextButton.addAction(UIAction { [weak self] _ in self?.showMonth(offset: 1, animated: true) }, for: .touchUpInside)
        previousButton.accessibilityLabel = "Previous Month"
        nextButton.accessibilityLabel = "Next Month"
        daysView.grid = self
        addSubview(daysView)
        addSubview(titleControl)
        addSubview(previousButton)
        addSubview(nextButton)
        _contentChanged()
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    // MARK: Months

    func setMonth(year: Int, month: Int, notify: Bool) {
        var y = year, m = month
        while m > 12 { m -= 12; y += 1 }
        while m < 1 { m += 12; y -= 1 }
        guard y != self.year || m != self.month else { return }
        let old = (self.year, self.month)
        self.year = y
        self.month = m
        _contentChanged()
        if let picker = _monthYearPicker { _monthYearSource?.select(in: picker, year: y, month: m, animated: true) }
        if notify { onMonthChange?(old.0, old.1) }
    }

    /// Moves `offset` months, unless that month is entirely outside the available range.
    func showMonth(offset: Int, animated: Bool) {
        guard canShowMonth(offset: offset) else { return }
        setMonth(year: year, month: month + offset, notify: true)
        daysView.flash(direction: offset)
        UIAccessibility.post(notification: .layoutChanged, argument: titleControl)
    }

    func canShowMonth(offset: Int) -> Bool { canShow(year: year, month: month + offset) }

    /// Whether any part of a month (which may be given past 12 or before 1) lies in the available range.
    func canShow(year: Int, month: Int) -> Bool {
        guard let range = availableRange else { return true }
        var y = year, m = month
        while m > 12 { m -= 12; y += 1 }
        while m < 1 { m += 12; y -= 1 }
        guard let start = calendar.date(from: DateComponents(year: y, month: m, day: 1)),
              let end = calendar.date(byAdding: .month, value: 1, to: start) else { return false }
        return start <= range.end && end > range.start
    }

    // MARK: Days

    var firstOfMonth: Date { calendar.date(from: DateComponents(year: year, month: month, day: 1)) ?? Date() }

    var daysInMonth: Int { calendar.range(of: .day, in: .month, for: firstOfMonth)?.count ?? 30 }

    /// Empty cells before the 1st: its weekday counted from the calendar's first weekday.
    var leadingBlanks: Int {
        let weekday = calendar.component(.weekday, from: firstOfMonth)
        return (weekday - calendar.firstWeekday + 7) % 7
    }

    /// Whether any part of the day lies in the available range.
    func isAvailable(_ day: _Day) -> Bool {
        guard let range = availableRange else { return true }
        guard let start = day.date(in: calendar), let end = calendar.date(byAdding: .day, value: 1, to: start) else { return false }
        return start <= range.end && end > range.start
    }

    func isToday(_ day: _Day) -> Bool { day == _Day(Date(), calendar: calendar) }

    func _contentChanged() {
        let formatter = _titleFormatter ?? {
            let f = DateFormatter()
            f.calendar = calendar
            f.locale = calendar.locale ?? .current
            f.timeZone = calendar.timeZone
            f.setLocalizedDateFormatFromTemplate("MMMMy")
            return f
        }()
        _titleFormatter = formatter
        titleControl.title = formatter.string(from: firstOfMonth)
        titleControl.accessibilityLabel = titleControl.title
        previousButton.isEnabled = canShowMonth(offset: -1)
        nextButton.isEnabled = canShowMonth(offset: 1)
        daysView.reload()
        setNeedsLayout()
    }

    // MARK: Month and year wheels

    func toggleExpanded() {
        isExpanded.toggle()
        if isExpanded {
            let source = _monthYearSource ?? _MonthYearSource(grid: self)
            _monthYearSource = source
            let picker = _monthYearPicker ?? UIPickerView()
            _monthYearPicker = picker
            picker.dataSource = source
            picker.delegate = source
            picker.reloadAllComponents()
            insertSubview(picker, belowSubview: titleControl)
            source.select(in: picker, year: year, month: month, animated: false)
        } else {
            _monthYearPicker?.removeFromSuperview()
        }
        titleControl.isExpanded = isExpanded
        daysView.isHidden = isExpanded
        previousButton.isHidden = isExpanded
        nextButton.isHidden = isExpanded
        setNeedsLayout()
        onExpandedChange?(isExpanded)
        UIAccessibility.post(notification: .layoutChanged, argument: nil)
    }

    // MARK: Layout

    var preferredHeight: CGFloat { Self.headerHeight + Self.weekdayHeight + 6 * dayRowHeight + 8 }

    override var intrinsicContentSize: CGSize { CGSize(width: 320, height: preferredHeight) }

    override func sizeThatFits(_ size: CGSize) -> CGSize { CGSize(width: size.width > 0 ? size.width : 320, height: preferredHeight) }

    override func layoutSubviews() {
        super.layoutSubviews()
        let b = bounds
        let titleSize = titleControl.intrinsicContentSize
        titleControl.frame = CGRect(x: 16, y: 0, width: min(titleSize.width, b.width - 120), height: Self.headerHeight)
        nextButton.frame = CGRect(x: b.width - 16 - 32, y: 0, width: 32, height: Self.headerHeight)
        previousButton.frame = CGRect(x: nextButton.frame.minX - 12 - 32, y: 0, width: 32, height: Self.headerHeight)
        daysView.frame = CGRect(x: 0, y: Self.headerHeight, width: b.width, height: max(0, b.height - Self.headerHeight))
        _monthYearPicker?.frame = CGRect(x: 0, y: Self.headerHeight, width: b.width, height: max(0, b.height - Self.headerHeight))
    }

    override func tintColorDidChange() {
        super.tintColorDidChange()
        daysView.setNeedsDisplay()
    }
}

// MARK: - Days

/// Draws the weekday symbols and the days, and picks days with taps; a horizontal swipe changes the month.
final class _CalendarDaysView: UIView {
    weak var grid: _CalendarGridView?
    private var _decorations: [_Day: UICalendarView.Decoration] = [:]
    private var _customViews: [_Day: UIView] = [:]
    private var _customSizes: [_Day: CGSize] = [:]
    private var _elements: [_CalendarDayElement] = []
    private var _swipeStart: CGPoint?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        contentMode = .redraw
        addGestureRecognizer(UITapGestureRecognizer(handler: { [weak self] g in
            guard let self, g.state == .ended else { return }
            self._tap(at: g.location(in: self))
        }))
        let pan = UIPanGestureRecognizer(handler: { [weak self] g in self?._pan(g as! UIPanGestureRecognizer) })
        addGestureRecognizer(pan)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    /// Only horizontal drags change the month; vertical ones are left to an enclosing scroll view.
    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if let pan = gestureRecognizer as? UIPanGestureRecognizer, pan.view === self {
            let v = pan.translation(in: self)
            return abs(v.x) > abs(v.y)
        }
        return super.gestureRecognizerShouldBegin(gestureRecognizer)
    }

    private func _pan(_ pan: UIPanGestureRecognizer) {
        guard pan.state == .ended, let grid else { return }
        let t = pan.translation(in: self), v = pan.velocity(in: self)
        if t.x < -40 || v.x < -500 { grid.showMonth(offset: 1, animated: true) } else if t.x > 40 || v.x > 500 { grid.showMonth(offset: -1, animated: true) }
    }

    /// A short fade as the month changes.
    func flash(direction: Int) {
        guard window != nil else { return }
        alpha = 0.3
        UIView.animate(withDuration: 0.2, delay: 0, options: [.allowUserInteraction]) { self.alpha = 1 }
    }

    func reload() {
        guard let grid else { return }
        _decorations = [:]
        for (_, view) in _customViews { view.removeFromSuperview() }
        _customViews = [:]
        _customSizes = [:]
        if let provider = grid.decoration {
            for d in 1...grid.daysInMonth {
                let day = _Day(year: grid.year, month: grid.month, day: d)
                if let decoration = provider(day) { _decorations[day] = decoration }
            }
        }
        _layoutCustomViews()
        setNeedsDisplay()
        setNeedsLayout()
        _AccessibilityTree.setNeedsUpdate()
    }

    /// Asks again for some days' decorations.
    func reloadDecorations(for days: [_Day]) {
        guard let grid, let provider = grid.decoration else { return }
        for day in days where day.year == grid.year && day.month == grid.month {
            _customViews[day]?.removeFromSuperview()
            _customViews[day] = nil
            _customSizes[day] = nil
            _decorations[day] = provider(day)
        }
        _layoutCustomViews()
        setNeedsDisplay()
    }

    // MARK: Geometry

    private var _columnWidth: CGFloat { max(1, (bounds.width - _CalendarGridView.horizontalPadding * 2) / 7) }

    private var _rowHeight: CGFloat { grid?.dayRowHeight ?? 44 }

    private var _daysTop: CGFloat { _CalendarGridView.weekdayHeight + 4 }

    /// The cell of a day of the visible month.
    func cellRect(for day: Int) -> CGRect {
        guard let grid else { return .zero }
        let index = grid.leadingBlanks + day - 1
        var column = index % 7
        if traitCollection.layoutDirection == .rightToLeft { column = 6 - column }
        let row = index / 7
        return CGRect(x: _CalendarGridView.horizontalPadding + CGFloat(column) * _columnWidth,
                      y: _daysTop + CGFloat(row) * _rowHeight, width: _columnWidth, height: _rowHeight)
    }

    private func _day(at point: CGPoint) -> _Day? {
        guard let grid else { return nil }
        for d in 1...grid.daysInMonth where cellRect(for: d).contains(point) {
            return _Day(year: grid.year, month: grid.month, day: d)
        }
        return nil
    }

    func canPick(_ day: _Day) -> Bool {
        guard let grid else { return false }
        return grid.isAvailable(day) && grid.canSelectDay(day)
    }

    private func _tap(at point: CGPoint) {
        guard let grid, let day = _day(at: point), canPick(day) else { return }
        grid.onTapDay?(day)
        setNeedsDisplay()
        _AccessibilityTree.setNeedsUpdate()
    }

    /// Where a decoration goes: below the number.
    private func _decorationRect(in cell: CGRect) -> CGRect {
        CGRect(x: cell.minX, y: cell.maxY - 16, width: cell.width, height: 14)
    }

    private func _numberCenter(in cell: CGRect) -> CGPoint {
        let hasDecorations = grid?.decoration != nil
        return CGPoint(x: cell.midX, y: hasDecorations ? cell.minY + cell.height * 0.42 : cell.midY)
    }

    private func _layoutCustomViews() {
        var keep = Set<_Day>()
        for (day, decoration) in _decorations {
            guard case .custom(let provider) = decoration._kind else { continue }
            keep.insert(day)
            let view: UIView
            let made: CGSize
            if let existing = _customViews[day] {
                view = existing
                made = _customSizes[day] ?? .zero
            } else {
                view = provider()
                made = view.frame.size
                _customViews[day] = view
                _customSizes[day] = made
                view.isUserInteractionEnabled = false
                addSubview(view)
            }
            let area = _decorationRect(in: cellRect(for: day.day))
            // The size the view was made with, else its intrinsic size.
            var size = made != .zero ? made : view.intrinsicContentSize
            if size.width <= 0 { size.width = min(area.width, 16) }
            if size.height <= 0 { size.height = area.height }
            size.width = min(size.width, area.width)
            size.height = min(size.height, area.height)
            view.frame = CGRect(x: area.midX - size.width / 2, y: area.midY - size.height / 2, width: size.width, height: size.height)
        }
        for (day, view) in _customViews where !keep.contains(day) {
            view.removeFromSuperview()
            _customViews[day] = nil
            _customSizes[day] = nil
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        _layoutCustomViews()
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        setNeedsDisplay()
    }

    // MARK: Drawing

    private func _font(size: CGFloat, weight: UIFont.Weight) -> UIFont {
        if grid?.fontDesign == .monospaced { return .monospacedDigitSystemFont(ofSize: size, weight: weight) }
        return .systemFont(ofSize: size, weight: weight)
    }

    override func draw(_ rect: CGRect) {
        guard let grid, let ctx = UIGraphicsGetCurrentContext() else { return }
        let tint: UIColor = tintColor ?? .tintColor
        // Weekday symbols, from the calendar's first weekday.
        let style = traitCollection.theme._control(\.calendar), traits = traitCollection
        func resolved(_ color: UITheme.StyleColor) -> UIColor { color.resolved(with: traits, tint: tint) }
        let symbols = style.weekdays == .narrow ? grid.calendar.veryShortStandaloneWeekdaySymbols : grid.calendar.shortStandaloneWeekdaySymbols
        let weekdayFont = style.weekday._font, weekdayColor = resolved(style.weekdayColor)
        for i in 0..<7 {
            let index = (grid.calendar.firstWeekday - 1 + i) % 7
            guard symbols.indices.contains(index) else { continue }
            let text = symbols[index].uppercased(with: grid.calendar.locale)
            let attrs: [NSAttributedString.Key: Any] = [.font: weekdayFont, .foregroundColor: weekdayColor]
            let size = (text as NSString).size(withAttributes: attrs)
            let column = traitCollection.layoutDirection == .rightToLeft ? 6 - i : i
            let x = _CalendarGridView.horizontalPadding + (CGFloat(column) + 0.5) * _columnWidth - size.width / 2
            (text as NSString).draw(at: CGPoint(x: x, y: (_CalendarGridView.weekdayHeight - size.height) / 2), withAttributes: attrs)
        }

        // The selected week: a band across its row.
        if let weekDay = grid.selectedWeekDay(), let weekDate = weekDay.date(in: grid.calendar) {
            var band = CGRect.null
            for d in 1...grid.daysInMonth {
                let day = _Day(year: grid.year, month: grid.month, day: d)
                guard let date = day.date(in: grid.calendar),
                      grid.calendar.isDate(date, equalTo: weekDate, toGranularity: .weekOfYear) else { continue }
                let cell = cellRect(for: d)
                let part = cell.insetBy(dx: 0, dy: 3)
                if style.weekCorner == .none { ctx.setFillColor(resolved(style.week).cgColor); ctx.fill(part) } else { band = band.union(part) }
            }
            if !band.isNull {
                ctx.setFillColor(resolved(style.week).cgColor)
                ctx.addPath(UIBezierPath(roundedRect: band, cornerRadius: traits.theme.shapes.radius(style.weekCorner, for: band.size)).cgPath)
                ctx.fillPath()
            }
        }

        let diameter = min(min(_columnWidth, _rowHeight, 44) - 4, style.daySize)
        for d in 1...grid.daysInMonth {
            let day = _Day(year: grid.year, month: grid.month, day: d)
            let cell = cellRect(for: d)
            guard cell.intersects(rect.insetBy(dx: -2, dy: -2)) else { continue }
            let center = _numberCenter(in: cell)
            let selected = grid.isDaySelected(day)
            let today = grid.isToday(day)
            let enabled = canPick(day)
            var color = resolved(!enabled ? style.disabledDayColor : today ? style.today : style.dayColor)
            var title = today ? style.todayTitle : style.day
            let circle = CGRect(x: center.x - diameter / 2, y: center.y - diameter / 2, width: diameter, height: diameter)
            if selected {
                ctx.setFillColor(resolved(today ? style.selectionToday : style.selection).cgColor)
                ctx.fillEllipse(in: circle)
                color = resolved(today ? style.selectedToday : style.selectedDay)
                title = style.selectedDayTitle
            } else if today, style.todayOutlineWidth > 0 {
                ctx.setStrokeColor(color.cgColor)
                ctx.setLineWidth(style.todayOutlineWidth)
                ctx.strokeEllipse(in: circle.insetBy(dx: style.todayOutlineWidth / 2, dy: style.todayOutlineWidth / 2))
            }
            let font = _font(size: title.size, weight: title.weight)
            let text = "\(d)"
            let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
            let size = (text as NSString).size(withAttributes: attrs)
            (text as NSString).draw(at: CGPoint(x: center.x - size.width / 2, y: center.y - size.height / 2), withAttributes: attrs)
            if let decoration = _decorations[day] { _draw(decoration, in: _decorationRect(in: cell), ctx: ctx) }
        }
    }

    private func _draw(_ decoration: UICalendarView.Decoration, in area: CGRect, ctx: CGContext) {
        switch decoration._kind {
        case .dot(let color, let size):
            let d: CGFloat = size == .small ? 4 : size == .medium ? 6 : 8
            ctx.setFillColor((color ?? .systemGray2).cgColor)
            ctx.fillEllipse(in: CGRect(x: area.midX - d / 2, y: area.midY - d / 2, width: d, height: d))
        case .image(let image, let color, let size):
            guard let image else { return }
            let h: CGFloat = size == .small ? 9 : size == .medium ? 12 : 14
            let w = image.size.height > 0 ? h * image.size.width / image.size.height : h
            let tinted = image.withTintColor(color ?? .secondaryLabel, renderingMode: .alwaysOriginal)
            tinted.draw(in: CGRect(x: area.midX - w / 2, y: area.midY - h / 2, width: w, height: h))
        case .custom:
            break
        }
    }

    // MARK: Accessibility: one element per day

    override var accessibilityElements: [Any]? {
        get {
            guard let grid else { return [] }
            let formatter = DateFormatter()
            formatter.calendar = grid.calendar
            formatter.locale = grid.calendar.locale ?? .current
            formatter.timeZone = grid.calendar.timeZone
            formatter.dateStyle = .full
            var elements: [_CalendarDayElement] = []
            for d in 1...grid.daysInMonth {
                let day = _Day(year: grid.year, month: grid.month, day: d)
                let element = _elements.first { $0.day == day } ?? _CalendarDayElement(accessibilityContainer: self)
                element.day = day
                element.accessibilityFrameInContainerSpace = cellRect(for: d)
                var label = day.date(in: grid.calendar).map { formatter.string(from: $0) } ?? "\(d)"
                if grid.isToday(day) { label = "Today, " + label }
                element.accessibilityLabel = label
                var traits: UIAccessibilityTraits = [.button]
                if grid.isDaySelected(day) { traits.insert(.selected) }
                if !canPick(day) { traits.insert(.notEnabled) }
                element.accessibilityTraits = traits
                elements.append(element)
            }
            _elements = elements
            return elements
        }
        set { super.accessibilityElements = newValue }
    }

    func _activate(_ day: _Day) -> Bool {
        guard let grid, canPick(day), day.year == grid.year, day.month == grid.month else { return false }
        grid.onTapDay?(day)
        setNeedsDisplay()
        _AccessibilityTree.setNeedsUpdate()
        return true
    }
}

/// A day, as the screen reader sees it.
final class _CalendarDayElement: UIAccessibilityElement {
    var day = _Day(year: 1, month: 1, day: 1)

    override func accessibilityActivate() -> Bool {
        (accessibilityContainer as? _CalendarDaysView)?._activate(day) ?? false
    }
}

// MARK: - Header controls

/// "December 2026 ›": the month and year in bold, with a chevron that turns down while the wheels show.
final class _CalendarTitleControl: UIControl {
    private let _label = UILabel()
    private let _chevron = _ChevronView()
    var title = "" {
        didSet {
            _label.text = title
            invalidateIntrinsicContentSize()
            setNeedsLayout()
        }
    }
    var isExpanded = false {
        didSet {
            _applyTheme()
        }
    }

    private func _applyTheme() {
        let style = traitCollection.theme._control(\.calendar)
        _label.font = style.month._font
        _label.textColor = (isExpanded ? style.openMonthColor : style.monthColor).resolved(with: traitCollection, tint: tintColor)
        _chevron.color = style.monthArrow.resolved(with: traitCollection, tint: tintColor)
        _chevron.direction = style.monthArrowPointsDown ? isExpanded ? .up : .down : isExpanded ? .down : .right
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        _applyTheme()
        if previousTraitCollection?.theme != traitCollection.theme {
            invalidateIntrinsicContentSize()
            setNeedsLayout()
            superview?.setNeedsLayout()
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        _label.isUserInteractionEnabled = false
        _chevron.isUserInteractionEnabled = false
        _chevron.lineWidth = 2.2
        _applyTheme()
        addSubview(_label)
        addSubview(_chevron)
        accessibilityTraits = [.button, .header]
        accessibilityHint = "Shows the month and year picker"
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override var _defaultActionIsSingleTap: Bool { true }

    override var intrinsicContentSize: CGSize {
        let s = _label.intrinsicContentSize
        return CGSize(width: s.width + 6 + 12, height: max(s.height, 44))
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let s = _label.intrinsicContentSize
        _label.frame = CGRect(x: 0, y: (bounds.height - s.height) / 2, width: min(s.width, bounds.width - 18), height: s.height)
        _chevron.frame = CGRect(x: _label.frame.maxX + 4, y: bounds.midY - 7, width: 14, height: 14)
        _applyTheme()
    }

    override func tintColorDidChange() {
        super.tintColorDidChange()
        _applyTheme()
    }

    override func _controlStateDidChange() {
        super._controlStateDidChange()
        alpha = isHighlighted ? 0.4 : 1
    }
}

/// A chevron drawn with two strokes.
final class _ChevronView: UIView {
    enum Direction { case left, right, down, up }
    var direction: Direction = .right { didSet { setNeedsDisplay() } }
    var color: UIColor = .systemBlue { didSet { setNeedsDisplay() } }
    var lineWidth: CGFloat = 2.6 { didSet { setNeedsDisplay() } }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        contentMode = .redraw
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let b = bounds.insetBy(dx: lineWidth, dy: lineWidth)
        let s = min(b.width, b.height)
        let c = CGPoint(x: b.midX, y: b.midY)
        let h = s / 2, q = s / 4
        let points: [CGPoint]
        switch direction {
        case .right: points = [CGPoint(x: c.x - q, y: c.y - h), CGPoint(x: c.x + q, y: c.y), CGPoint(x: c.x - q, y: c.y + h)]
        case .left: points = [CGPoint(x: c.x + q, y: c.y - h), CGPoint(x: c.x - q, y: c.y), CGPoint(x: c.x + q, y: c.y + h)]
        case .down: points = [CGPoint(x: c.x - h, y: c.y - q), CGPoint(x: c.x, y: c.y + q), CGPoint(x: c.x + h, y: c.y - q)]
        case .up: points = [CGPoint(x: c.x - h, y: c.y + q), CGPoint(x: c.x, y: c.y - q), CGPoint(x: c.x + h, y: c.y + q)]
        }
        ctx.setStrokeColor(color.cgColor)
        ctx.setLineWidth(lineWidth)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.move(to: points[0])
        ctx.addLine(to: points[1])
        ctx.addLine(to: points[2])
        ctx.strokePath()
    }
}

/// The previous and next month buttons.
final class _ChevronButton: UIControl {
    private let _chevron = _ChevronView()

    init(direction: _ChevronView.Direction) {
        super.init(frame: .zero)
        _chevron.direction = direction
        _chevron.isUserInteractionEnabled = false
        addSubview(_chevron)
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override var _defaultActionIsSingleTap: Bool { true }

    override func layoutSubviews() {
        super.layoutSubviews()
        _chevron.frame = CGRect(x: bounds.midX - 10, y: bounds.midY - 11, width: 20, height: 22)
        _update()
    }

    override func tintColorDidChange() {
        super.tintColorDidChange()
        _update()
    }

    override func _controlStateDidChange() {
        super._controlStateDidChange()
        _update()
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        _update()
    }

    private func _update() {
        let style = traitCollection.theme._control(\.calendar)
        _chevron.color = (isEnabled ? style.arrow : style.disabledDayColor).resolved(with: traitCollection, tint: tintColor)
        _chevron.alpha = isHighlighted ? 0.4 : 1
    }

    override var accessibilityTraits: UIAccessibilityTraits {
        get { isEnabled ? .button : [.button, .notEnabled] }
        set { super.accessibilityTraits = newValue }
    }
}

// MARK: - Month and year wheels

/// The wheels the title opens: months and years, limited to the available range.
final class _MonthYearSource: NSObject, UIPickerViewDataSource, UIPickerViewDelegate {
    weak var grid: _CalendarGridView?
    static let yearRange = 1...9999

    init(grid: _CalendarGridView) { self.grid = grid }

    private var _yearRange: ClosedRange<Int> {
        guard let grid, let range = grid.availableRange else { return Self.yearRange }
        let lo = max(Self.yearRange.lowerBound, range.start == .distantPast ? 1 : grid.calendar.component(.year, from: range.start))
        let hi = min(Self.yearRange.upperBound, range.end == .distantFuture ? 9999 : grid.calendar.component(.year, from: range.end))
        return lo...max(lo, hi)
    }

    private var _monthFirstCache: (locale: String, value: Bool)?

    /// Month first or year first, as the locale writes them. Asked for every row the wheels show, so the
    /// (slow) ICU lookup is done once per locale.
    private var _monthFirst: Bool {
        let locale = grid?.calendar.locale ?? .current
        if let cache = _monthFirstCache, cache.locale == locale.identifier { return cache.value }
        let format = DateFormatter.dateFormat(fromTemplate: "MMMMy", options: 0, locale: locale) ?? "MMMM y"
        let m = format.firstIndex(of: "M") ?? format.firstIndex(of: "L"), y = format.firstIndex(of: "y")
        let value = m.flatMap { m in y.map { m < $0 } } ?? true
        _monthFirstCache = (locale.identifier, value)
        return value
    }

    private func _isMonth(_ component: Int) -> Bool { (component == 0) == _monthFirst }

    private var _monthSymbolsCache: (calendar: Calendar, symbols: [String])?

    /// The month names, read once per calendar: Foundation builds a formatter each time it's asked for them.
    private func _monthSymbols(_ calendar: Calendar) -> [String] {
        if let cache = _monthSymbolsCache, cache.calendar == calendar { return cache.symbols }
        let symbols = calendar.standaloneMonthSymbols
        _monthSymbolsCache = (calendar, symbols)
        return symbols
    }

    func numberOfComponents(in pickerView: UIPickerView) -> Int { 2 }

    func pickerView(_ pickerView: UIPickerView, numberOfRowsInComponent component: Int) -> Int {
        _isMonth(component) ? 12 : _yearRange.count
    }

    func pickerView(_ pickerView: UIPickerView, titleForRow row: Int, forComponent component: Int) -> String? {
        guard let grid else { return nil }
        if _isMonth(component) {
            let symbols = _monthSymbols(grid.calendar)
            return symbols.indices.contains(row) ? symbols[row] : "\(row + 1)"
        }
        return "\(_yearRange.lowerBound + row)"
    }

    func pickerView(_ pickerView: UIPickerView, didSelectRow row: Int, inComponent component: Int) {
        guard let grid else { return }
        let monthComponent = _monthFirst ? 0 : 1
        var month = pickerView.selectedRow(inComponent: monthComponent) + 1
        var year = _yearRange.lowerBound + pickerView.selectedRow(inComponent: 1 - monthComponent)
        // A month outside the available range springs back to the nearest month inside it.
        if !grid.canShow(year: year, month: month), let range = grid.availableRange,
           let first = grid.calendar.date(from: DateComponents(year: year, month: month, day: 1)) {
            let edge = _Day(first < range.start ? range.start : range.end, calendar: grid.calendar)
            year = edge.year
            month = edge.month
            select(in: pickerView, year: year, month: month, animated: true)
        }
        grid.setMonth(year: year, month: month, notify: true)
    }

    func select(in picker: UIPickerView, year: Int, month: Int, animated: Bool) {
        let monthComponent = _monthFirst ? 0 : 1
        picker._selectClamped(month - 1, inComponent: monthComponent, animated: animated)
        picker._selectClamped(year - _yearRange.lowerBound, inComponent: 1 - monthComponent, animated: animated)
    }
}

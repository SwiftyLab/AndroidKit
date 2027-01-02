import EventKit
import UIKit

/// Whether the chooser picks one calendar or several.
public enum EKCalendarChooserSelectionStyle: Int, Sendable {
    case single = 0
    case multiple = 1
}

/// Which calendars the chooser lists.
public enum EKCalendarChooserDisplayStyle: Int, Sendable {
    case allCalendars = 0
    case writableCalendarsOnly = 1
}

/// Hears the chooser's selection change and its Done and Cancel buttons; every method is optional. Not isolated to
/// the main actor, as on iOS, though the chooser only calls it on the main thread.
public protocol EKCalendarChooserDelegate: NSObjectProtocol {
    func calendarChooserSelectionDidChange(_ calendarChooser: EKCalendarChooser)
    func calendarChooserDidFinish(_ calendarChooser: EKCalendarChooser)
    func calendarChooserDidCancel(_ calendarChooser: EKCalendarChooser)
}

extension EKCalendarChooserDelegate {
    public func calendarChooserSelectionDidChange(_ calendarChooser: EKCalendarChooser) {}
    public func calendarChooserDidFinish(_ calendarChooser: EKCalendarChooser) {}
    public func calendarChooserDidCancel(_ calendarChooser: EKCalendarChooser) {}
}

/// A list of the store's calendars (the calendar provider's, which needs `READ_CALENDAR`) to pick from, drawn in
/// the app. Push it on a navigation controller, or present it inside one: Done and Cancel go in its navigation item.
/// The list is read when the view loads; reminders have no calendars on Android, so their list is empty.
@preconcurrency @MainActor open class EKCalendarChooser: UIViewController {
    open private(set) var selectionStyle: EKCalendarChooserSelectionStyle
    open weak var delegate: (any EKCalendarChooserDelegate)?
    open var showsDoneButton = false { didSet { _updateButtons() } }
    open var showsCancelButton = false { didSet { _updateButtons() } }
    /// The calendars picked. Setting it checks them in the list.
    open var selectedCalendars: Set<EKCalendar> = [] { didSet { _tableView?.reloadData() } }

    private let _displayStyle: EKCalendarChooserDisplayStyle
    private let _entityType: EKEntityType
    private let _eventStore: EKEventStore
    private var _rows: _CalendarRows?
    private var _tableView: UITableView?
    /// The calendars listed, in the provider's order.
    var _calendars: [EKCalendar] = []

    public convenience init(selectionStyle: EKCalendarChooserSelectionStyle, displayStyle: EKCalendarChooserDisplayStyle,
                            eventStore: EKEventStore) {
        self.init(selectionStyle: selectionStyle, displayStyle: displayStyle, entityType: .event, eventStore: eventStore)
    }

    public init(selectionStyle style: EKCalendarChooserSelectionStyle, displayStyle: EKCalendarChooserDisplayStyle,
                entityType: EKEntityType, eventStore: EKEventStore) {
        selectionStyle = style
        _displayStyle = displayStyle
        _entityType = entityType
        _eventStore = eventStore
        super.init(nibName: nil, bundle: nil)
        title = "Calendars"
    }

    public required init?(coder: NSCoder) {
        selectionStyle = .single
        _displayStyle = .allCalendars
        _entityType = .event
        _eventStore = EKEventStore()
        super.init(coder: coder)
    }

    open override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemGroupedBackground
        _calendars = _eventStore.calendars(for: _entityType).filter {
            _displayStyle == .allCalendars || $0.allowsContentModifications
        }
        let table = UITableView(frame: view.bounds, style: .insetGrouped)
        table.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        let rows = _CalendarRows(chooser: self)
        table.dataSource = rows
        table.delegate = rows
        view.addSubview(table)
        _rows = rows
        _tableView = table
        _updateButtons()
    }

    private func _updateButtons() {
        navigationItem.rightBarButtonItem = showsDoneButton
            ? UIBarButtonItem(systemItem: .done, primaryAction: UIAction { [weak self] _ in self?._done() }) : nil
        navigationItem.leftBarButtonItem = showsCancelButton
            ? UIBarButtonItem(systemItem: .cancel, primaryAction: UIAction { [weak self] _ in self?._cancel() }) : nil
    }

    func _done() { delegate?.calendarChooserDidFinish(self) }
    func _cancel() { delegate?.calendarChooserDidCancel(self) }

    /// Picks or unpicks the calendar at `index`, as a tap on its row does.
    func _toggle(_ index: Int) {
        guard _calendars.indices.contains(index) else { return }
        let calendar = _calendars[index]
        switch selectionStyle {
        case .single:
            guard selectedCalendars != [calendar] else { return }
            selectedCalendars = [calendar]
        case .multiple:
            if selectedCalendars.contains(calendar) { selectedCalendars.remove(calendar) } else { selectedCalendars.insert(calendar) }
        }
        delegate?.calendarChooserSelectionDidChange(self)
    }
}

/// The chooser's rows: one per calendar, with its color and a check when picked.
@MainActor private final class _CalendarRows: NSObject, UITableViewDataSource, UITableViewDelegate {
    weak var chooser: EKCalendarChooser?

    init(chooser: EKCalendarChooser) { self.chooser = chooser }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { chooser?._calendars.count ?? 0 }

    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        (chooser?._calendars.isEmpty ?? true) ? "No calendars" : nil
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
        guard let chooser, chooser._calendars.indices.contains(indexPath.row) else { return cell }
        let calendar = chooser._calendars[indexPath.row]
        cell.textLabel?.text = calendar.title
        cell.imageView?.image = UIImage(systemName: "circle.fill")
        cell.imageView?.tintColor = UIColor(cgColor: calendar.cgColor)
        cell.accessoryType = chooser.selectedCalendars.contains(calendar) ? .checkmark : .none
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        chooser?._toggle(indexPath.row)
    }
}

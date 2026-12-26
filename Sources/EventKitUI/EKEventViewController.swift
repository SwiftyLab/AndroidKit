import EventKit
import UIKit

/// How the event viewer ended.
public enum EKEventViewAction: Int, Sendable {
    case done = 0
    case responded = 1
    case deleted = 2
}

/// Hears how the event viewer ended. Not isolated to the main actor, as on iOS, though the viewer only calls it on
/// the main thread.
public protocol EKEventViewDelegate: NSObjectProtocol {
    func eventViewController(_ controller: EKEventViewController, didCompleteWith action: EKEventViewAction)
}

/// The details of an event (title, times, location, calendar, notes and URL), drawn in the app. Push it on a
/// navigation controller, or present it inside one: as the navigation controller's first screen it has a Done
/// button. With `allowsEditing` it has a Delete Event button that removes a saved event from the calendar provider
/// and reports `.deleted`. There is no Edit button and no day preview (`allowsCalendarPreview` is kept), and with no
/// invitations on Android `.responded` is never reported.
@preconcurrency @MainActor open class EKEventViewController: UIViewController {
    open weak var delegate: (any EKEventViewDelegate)?
    open var event: EKEvent! { didSet { _reload() } }
    open var allowsEditing = true { didSet { _reload() } }
    /// Kept: no day preview is drawn.
    open var allowsCalendarPreview = true

    var _rows: _EventRows?
    private var _tableView: UITableView?

    public override init(nibName nibNameOrNil: String?, bundle nibBundleOrNil: Bundle?) {
        super.init(nibName: nibNameOrNil, bundle: nibBundleOrNil)
        title = "Event Details"
    }

    public required init?(coder: NSCoder) { super.init(coder: coder) }

    open override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemGroupedBackground
        let table = UITableView(frame: view.bounds, style: .insetGrouped)
        table.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        let rows = _EventRows(viewer: self)
        table.dataSource = rows
        table.delegate = rows
        view.addSubview(table)
        _rows = rows
        _tableView = table
        _reload()
    }

    open override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if navigationController?.viewControllers.first === self {
            navigationItem.rightBarButtonItem = UIBarButtonItem(systemItem: .done, primaryAction: UIAction { [weak self] _ in
                self?._finish(.done)
            })
        }
    }

    private func _reload() {
        _rows?.sections = _EventRows.sections(for: event, deletable: allowsEditing && event?.eventIdentifier != nil)
        _tableView?.reloadData()
    }

    func _finish(_ action: EKEventViewAction) {
        if let delegate {
            delegate.eventViewController(self, didCompleteWith: action)
        } else if presentingViewController != nil {
            dismiss(animated: true)
        }
    }

    /// Removes the event from its store, then reports `.deleted`; shows why when it can't.
    func _delete() {
        guard let event else { return }
        do {
            try EKEventStore().remove(event, span: .thisEvent)
            _finish(.deleted)
        } catch {
            let alert = UIAlertController(title: "Couldn't Delete Event", message: "\(error)", preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .default))
            present(alert, animated: true)
        }
    }

    /// Asks before deleting, as iOS does.
    func _confirmDelete() {
        let sheet = UIAlertController(title: nil, message: "Are you sure you want to delete this event?", preferredStyle: .actionSheet)
        sheet.addAction(UIAlertAction(title: "Delete Event", style: .destructive) { [weak self] _ in self?._delete() })
        sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        present(sheet, animated: true)
    }
}

/// The viewer's rows: what the event says, then the delete button.
@MainActor final class _EventRows: NSObject, UITableViewDataSource, UITableViewDelegate {
    struct Row {
        var text: String
        var detail: String?
        var isDelete = false
    }

    weak var viewer: EKEventViewController?
    var sections: [[Row]] = []

    init(viewer: EKEventViewController) { self.viewer = viewer }

    static func sections(for event: EKEvent?, deletable: Bool) -> [[Row]] {
        guard let event else { return [] }
        var sections: [[Row]] = []
        var head = [Row(text: (event.title ?? "").isEmpty ? "New Event" : event.title)]
        if let location = event.location, !location.isEmpty { head.append(Row(text: location)) }
        head.append(Row(text: dates(of: event)))
        sections.append(head)
        if let calendar = event.calendar, !calendar.title.isEmpty {
            sections.append([Row(text: "Calendar", detail: calendar.title)])
        }
        var more: [Row] = []
        if let url = event.url { more.append(Row(text: "URL", detail: url.absoluteString)) }
        if let notes = event.notes, !notes.isEmpty { more.append(Row(text: "Notes", detail: notes)) }
        if !more.isEmpty { sections.append(more) }
        if deletable { sections.append([Row(text: "Delete Event", isDelete: true)]) }
        return sections
    }

    /// "Monday, 2 June 2025, 09:00 to 10:00", in the event's time zone; days only for all-day events.
    static func dates(of event: EKEvent) -> String {
        guard let start = event.startDate else { return "" }
        let end = event.endDate ?? start
        let day = DateFormatter()
        day.dateStyle = .full
        day.timeStyle = .none
        let time = DateFormatter()
        time.dateStyle = .none
        time.timeStyle = .short
        if let zone = event.timeZone {
            day.timeZone = zone
            time.timeZone = zone
        }
        var calendar = Calendar.current
        if let zone = event.timeZone { calendar.timeZone = zone }
        let sameDay = calendar.isDate(start, inSameDayAs: end)
        if event.isAllDay {
            return sameDay ? "\(day.string(from: start)), all day" : "\(day.string(from: start)) to \(day.string(from: end)), all day"
        }
        if sameDay { return "\(day.string(from: start)), \(time.string(from: start)) to \(time.string(from: end))" }
        return "\(day.string(from: start)), \(time.string(from: start)) to \(day.string(from: end)), \(time.string(from: end))"
    }

    func numberOfSections(in tableView: UITableView) -> Int { sections.count }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { sections[section].count }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let row = sections[indexPath.section][indexPath.row]
        let cell = UITableViewCell(style: row.detail == nil ? .default : .subtitle, reuseIdentifier: nil)
        cell.textLabel?.text = row.text
        cell.textLabel?.numberOfLines = 0
        cell.detailTextLabel?.text = row.detail
        cell.detailTextLabel?.numberOfLines = 0
        if row.isDelete {
            cell.textLabel?.textColor = .systemRed
            cell.textLabel?.textAlignment = .center
        } else {
            cell.selectionStyle = .none
        }
        if indexPath.section == 0, indexPath.row == 0 { cell.textLabel?.font = .preferredFont(forTextStyle: .headline) }
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        if sections[indexPath.section][indexPath.row].isDelete { viewer?._confirmDelete() }
    }
}

/// On iOS, 1 when building for iOS rather than macOS; the API here is iOS's, so it's 1.
public var EKUI_IS_IOS: Int32 { 1 }
/// On iOS, 1 when building for the simulator. Android builds are never for Apple's simulator.
public var EKUI_IS_SIMULATOR: Int32 { 0 }

/// The bundle EventKitUI's resources are in: the app's, as EventKitUI is linked into it.
public func EventKitUIBundle() -> Bundle! {
    Bundle(for: EKEventViewController.self)
}

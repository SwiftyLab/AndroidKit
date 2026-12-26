import EventKit
import UIKit

/// Asks for full access to calendar events and shows the result, lists the accounts (sources) and calendars, and
/// lists the next seven days of events, reloading whenever the store reports a change.
@available(iOS 18.0, *)
final class PlacesCalendarViewController: PlacesStackViewController {
    private let store = EKEventStore()
    private let statusLabel = UILabel()
    private let calendarsStack = UIStackView()
    private let eventsLabel = UILabel()
    private var observer: NSObjectProtocol?

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Calendar events"
        statusLabel.numberOfLines = 0
        eventsLabel.numberOfLines = 0
        eventsLabel.font = .preferredFont(forTextStyle: .callout)
        calendarsStack.axis = .vertical
        calendarsStack.spacing = 6

        addSection("Access")
        stack.addArrangedSubview(statusLabel)
        addButton("Ask for full access to events") { [weak self] in self?.requestAccess() }

        addSection("Calendars")
        stack.addArrangedSubview(calendarsStack)

        addSection("The next seven days")
        stack.addArrangedSubview(eventsLabel)
        addButton("Reload") { [weak self] in self?.reload() }

        observer = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store,
                                                          queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.reload() }
        }
        reload()
    }

    deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
    }

    private func requestAccess() {
        statusLabel.text = "Asking..."
        store.requestFullAccessToEvents { [weak self] granted, error in
            DispatchQueue.main.async {
                guard let self else { return }
                self.reload()
                let outcome = granted ? "Access granted." : "Access not granted."
                self.statusLabel.text = (self.statusLabel.text ?? "") + "\n" + outcome
                    + (error.map { " \($0.localizedDescription)" } ?? "")
            }
        }
    }

    private func reload() {
        let status = EKEventStore.authorizationStatus(for: .event)
        statusLabel.text = "Events: \(Self.describe(status))"
        calendarsStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        guard status == .fullAccess else {
            eventsLabel.text = "Full access is needed to read events."
            return
        }

        let calendars = store.calendars(for: .event)
        let defaultIdentifier = store.defaultCalendarForNewEvents?.calendarIdentifier
        for calendar in calendars.sorted(by: { $0.title < $1.title }) {
            calendarsStack.addArrangedSubview(row(for: calendar, isDefault: calendar.calendarIdentifier == defaultIdentifier))
        }
        if calendars.isEmpty {
            calendarsStack.addArrangedSubview(addLabelView("No calendars on this device."))
        }
        let sources = store.sources.map { "\($0.title) (\(Self.describe($0.sourceType)))" }
        calendarsStack.addArrangedSubview(addLabelView("Accounts: " + sources.joined(separator: ", ")))

        let start = Date()
        let end = Calendar.current.date(byAdding: .day, value: 7, to: start) ?? start
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
        let events = store.events(matching: predicate)
        if events.isEmpty {
            eventsLabel.text = "Nothing in the next seven days. Add one on the Add an event screen."
            return
        }
        eventsLabel.text = events.prefix(30).map { event in
            var line = "\(Self.timeFormatter.string(from: event.startDate)) \(event.title ?? "Untitled")"
            if event.isAllDay { line += " (all day)" }
            if let location = event.location, !location.isEmpty { line += " at \(location)" }
            if event.hasRecurrenceRules { line += ", repeats" }
            if event.hasAlarms { line += ", alarm" }
            line += " [\(event.calendar.title)]"
            return line
        }.joined(separator: "\n")
    }

    private func row(for calendar: EKCalendar, isDefault: Bool) -> UIView {
        let swatch = UIView()
        swatch.backgroundColor = UIColor(cgColor: calendar.cgColor)
        swatch.layer.cornerRadius = 6
        swatch.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            swatch.widthAnchor.constraint(equalToConstant: 12),
            swatch.heightAnchor.constraint(equalToConstant: 12),
        ])
        var details = [Self.describe(calendar.type)]
        if calendar.isImmutable { details.append("read-only") }
        if !calendar.allowsContentModifications { details.append("no edits") }
        if isDefault { details.append("default") }
        let label = addLabelView("\(calendar.title) - \(calendar.source?.title ?? "no account") (\(details.joined(separator: ", ")))")
        let row = UIStackView(arrangedSubviews: [swatch, label])
        row.spacing = 8
        row.alignment = .center
        return row
    }

    private func addLabelView(_ text: String) -> UILabel {
        let label = UILabel()
        label.numberOfLines = 0
        label.font = .preferredFont(forTextStyle: .callout)
        label.text = text
        return label
    }

    private static func describe(_ type: EKCalendarType) -> String {
        switch type {
        case .local: return "local"
        case .calDAV: return "CalDAV"
        case .exchange: return "Exchange"
        case .subscription: return "subscribed"
        case .birthday: return "birthdays"
        @unknown default: return "other"
        }
    }

    private static func describe(_ type: EKSourceType) -> String {
        switch type {
        case .local: return "local"
        case .exchange: return "Exchange"
        case .calDAV: return "CalDAV"
        case .mobileMe: return "MobileMe"
        case .subscribed: return "subscribed"
        case .birthdays: return "birthdays"
        @unknown default: return "other"
        }
    }
}

/// Saves a weekly event with an alarm and a place, reads it back, moves one occurrence an hour later (a detached
/// occurrence), and removes the series. It can also make a calendar of its own in the device's local account.
@available(iOS 18.0, *)
final class PlacesEventEditorViewController: PlacesStackViewController {
    private let store = EKEventStore()
    private let statusLabel = UILabel()
    private let eventLabel = UILabel()
    private let occurrencesLabel = UILabel()
    private var eventIdentifier: String?
    private var useOwnCalendar = false
    private static let ownCalendarTitle = "HelloUIKit demo"

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Add an event"
        for label in [statusLabel, eventLabel, occurrencesLabel] {
            label.numberOfLines = 0
            label.font = .preferredFont(forTextStyle: .callout)
        }

        addSection("Access")
        stack.addArrangedSubview(statusLabel)
        addButton("Ask for full access to events") { [weak self] in self?.requestAccess() }

        addSection("Calendar")
        addButton("Use a calendar of the app's own") { [weak self] in self?.makeOwnCalendar() }
        addButton("Remove the app's calendar") { [weak self] in self?.removeOwnCalendar() }

        addSection("Event")
        addButton("Add a weekly event tomorrow at 10:00") { [weak self] in self?.addEvent() }
        addButton("Move the second occurrence an hour later") { [weak self] in self?.moveSecondOccurrence() }
        addButton("Remove the whole series") { [weak self] in self?.removeSeries() }
        stack.addArrangedSubview(eventLabel)

        addSection("Occurrences in the next five weeks")
        stack.addArrangedSubview(occurrencesLabel)

        updateStatus()
    }

    private var hasAccess: Bool { EKEventStore.authorizationStatus(for: .event) == .fullAccess }

    private func updateStatus(_ extra: String? = nil) {
        var text = "Events: \(Self.describe(EKEventStore.authorizationStatus(for: .event)))"
        if let calendar = targetCalendar() { text += "\nSaving to: \(calendar.title)" }
        if let extra { text += "\n\(extra)" }
        statusLabel.text = text
    }

    private func requestAccess() {
        Task {
            do {
                let granted = try await store.requestFullAccessToEvents()
                updateStatus(granted ? "Access granted." : "Access not granted.")
            } catch {
                updateStatus("The request failed: \(error.localizedDescription)")
            }
        }
    }

    private func ownCalendar() -> EKCalendar? {
        store.calendars(for: .event).first { $0.title == Self.ownCalendarTitle && !$0.isImmutable }
    }

    private func targetCalendar() -> EKCalendar? {
        guard hasAccess else { return nil }
        if useOwnCalendar, let calendar = ownCalendar() { return calendar }
        return store.defaultCalendarForNewEvents
    }

    private func makeOwnCalendar() {
        guard hasAccess else { return updateStatus("Ask for access first.") }
        if ownCalendar() == nil {
            guard let source = store.sources.first(where: { $0.sourceType == .local })
                ?? store.defaultCalendarForNewEvents?.source else {
                return updateStatus("There's no account to add a calendar to.")
            }
            let calendar = EKCalendar(for: .event, eventStore: store)
            calendar.title = Self.ownCalendarTitle
            calendar.cgColor = UIColor.systemTeal.cgColor
            calendar.source = source
            do {
                try store.saveCalendar(calendar, commit: true)
            } catch {
                return updateStatus("Couldn't add the calendar: \(error.localizedDescription)")
            }
        }
        useOwnCalendar = true
        updateStatus("The app's calendar is ready.")
    }

    private func removeOwnCalendar() {
        guard let calendar = ownCalendar() else { return updateStatus("The app has no calendar.") }
        do {
            try store.removeCalendar(calendar, commit: true)
            useOwnCalendar = false
            eventIdentifier = nil
            updateStatus("Removed the app's calendar and its events.")
            showOccurrences()
        } catch {
            updateStatus("Couldn't remove the calendar: \(error.localizedDescription)")
        }
    }

    private func addEvent() {
        guard let calendar = targetCalendar() else { return updateStatus("Ask for access first.") }
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date()
        let start = Calendar.current.date(bySettingHour: 10, minute: 0, second: 0, of: tomorrow) ?? tomorrow

        let event = EKEvent(eventStore: store)
        event.calendar = calendar
        event.title = "HelloUIKit weekly check-in"
        event.notes = "Added by the HelloUIKit calendar demo."
        event.startDate = start
        event.endDate = start.addingTimeInterval(45 * 60)
        event.availability = .free
        event.structuredLocation = EKStructuredLocation(title: "Meeting room 2")
        event.addAlarm(EKAlarm(relativeOffset: -15 * 60))
        event.addRecurrenceRule(EKRecurrenceRule(recurrenceWith: .weekly, interval: 1,
                                                 end: EKRecurrenceEnd(occurrenceCount: 4)))
        do {
            try store.save(event, span: .futureEvents, commit: true)
            eventIdentifier = event.eventIdentifier
            showEvent()
            showOccurrences()
        } catch {
            eventLabel.text = "Couldn't save: \(error.localizedDescription)"
        }
    }

    private func occurrences() -> [EKEvent] {
        guard let eventIdentifier, let series = store.event(withIdentifier: eventIdentifier) else { return [] }
        let start = Calendar.current.startOfDay(for: Date())
        let end = Calendar.current.date(byAdding: .day, value: 35, to: start) ?? start
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: [series.calendar])
        return store.events(matching: predicate).filter {
            $0.calendarItemExternalIdentifier == series.calendarItemExternalIdentifier || $0.title == series.title
        }
    }

    private func showEvent() {
        guard let eventIdentifier, let event = store.event(withIdentifier: eventIdentifier) else {
            eventLabel.text = "No event saved yet."
            return
        }
        var lines = ["Saved \"\(event.title ?? "")\" in \(event.calendar.title)"]
        lines.append("Starts \(Self.timeFormatter.string(from: event.startDate)), ends \(Self.timeFormatter.string(from: event.endDate))")
        if let location = event.location { lines.append("Where: \(location)") }
        lines.append("Shown as: \(event.availability == .free ? "free" : "busy")")
        if let offset = event.alarms?.first?.relativeOffset { lines.append("Alarm: \(Int(-offset / 60)) minutes before") }
        if let rule = event.recurrenceRules?.first {
            let count = rule.recurrenceEnd?.occurrenceCount ?? 0
            lines.append("Repeats every \(rule.interval) week(s), \(count) times")
        }
        eventLabel.text = lines.joined(separator: "\n")
    }

    private func showOccurrences() {
        let list = occurrences()
        occurrencesLabel.text = list.isEmpty ? "None." : list.map { event in
            var line = Self.timeFormatter.string(from: event.startDate)
            if event.isDetached { line += " (moved)" }
            return line
        }.joined(separator: "\n")
    }

    private func moveSecondOccurrence() {
        let list = occurrences()
        guard list.count > 1 else { return eventLabel.text = "Add the weekly event first." }
        let occurrence = list[1]
        occurrence.startDate = occurrence.startDate.addingTimeInterval(3600)
        occurrence.endDate = occurrence.endDate.addingTimeInterval(3600)
        do {
            try store.save(occurrence, span: .thisEvent, commit: true)
            eventLabel.text = "Moved the occurrence to \(Self.timeFormatter.string(from: occurrence.startDate))."
            showOccurrences()
        } catch {
            eventLabel.text = "Couldn't move it: \(error.localizedDescription)"
        }
    }

    private func removeSeries() {
        guard let eventIdentifier, let event = store.event(withIdentifier: eventIdentifier) else {
            return eventLabel.text = "No event to remove."
        }
        do {
            try store.remove(event, span: .futureEvents, commit: true)
            self.eventIdentifier = nil
            eventLabel.text = "Removed the series."
            showOccurrences()
        } catch {
            eventLabel.text = "Couldn't remove it: \(error.localizedDescription)"
        }
    }
}

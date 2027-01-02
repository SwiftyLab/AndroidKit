import CoreGraphics
import CoreLocation
import Foundation
import UIKitPlatform

/// The user's calendars: Android's calendar provider (`CalendarContract`), with the `READ_CALENDAR` and
/// `WRITE_CALENDAR` permissions (declare both in the manifest). It lists and queries events, adds, changes and
/// removes them with their recurrence, alarms and availability, and adds the app's own local calendars.
open class EKEventStore: NSObject {
    /// The sources this store is limited to (`init(sources:)`); nil for all.
    let _sourceIdentifiers: Set<String>?

    public override init() {
        _sourceIdentifiers = nil
        super.init()
    }

    /// A store that sees only these sources' calendars.
    public init(sources: [EKSource]) {
        _sourceIdentifiers = Set(sources.map(\.sourceIdentifier))
        super.init()
    }

    static let _permissions = [RuntimePermission.readCalendar, RuntimePermission.writeCalendar]

    var _services: (any SystemAppServices)? { SystemAppServicesOverride.current }
    var _querying: (any CalendarEventQuerying)? { SystemAppServicesOverride.current as? any CalendarEventQuerying }

    /// The calendar permissions' state: `.fullAccess` with both, `.writeOnly` with `WRITE_CALENDAR` alone.
    /// Reminders, and events without the platform's services, are `.restricted`. Android doesn't say whether a
    /// permission it no longer asks for was denied for good, so that is `.notDetermined`, and asking again ends at
    /// once, denied.
    open class func authorizationStatus(for entityType: EKEntityType) -> EKAuthorizationStatus {
        guard entityType == .event, let services = SystemAppServicesOverride.current else { return .restricted }
        switch services.permissionState(_permissions) {
        case .granted: return .fullAccess
        case .denied: return .denied
        case .notDetermined:
            return services.permissionState([RuntimePermission.writeCalendar]) == .granted ? .writeOnly : .notDetermined
        }
    }

    /// A decline is `false` with no error, as on iOS; the error is for when there's no one to ask.
    private func _request(_ completion: @escaping (Bool, (any Error)?) -> Void) {
        guard let services = SystemAppServicesOverride.current,
              services.requestPermissions(Self._permissions, completion: { completion($0, nil) })
        else {
            DispatchQueue.main.async { completion(false, EKError(.eventStoreNotAuthorized)) }
            return
        }
    }

    /// Asks for `READ_CALENDAR` and `WRITE_CALENDAR` (one dialog: they're one permission group). The completion
    /// runs on the main thread.
    open func requestFullAccessToEvents(completion: @escaping (Bool, (any Error)?) -> Void) {
        _request(completion)
    }

    /// Asks for the same permissions as full access: adding an event to the provider needs reading which
    /// calendars there are.
    open func requestWriteOnlyAccessToEvents(completion: @escaping (Bool, (any Error)?) -> Void) {
        _request(completion)
    }

    @available(*, deprecated, message: "Use requestFullAccessToEvents(completion:)")
    open func requestAccess(to entityType: EKEntityType, completion: @escaping (Bool, (any Error)?) -> Void) {
        guard entityType == .event else {
            DispatchQueue.main.async { completion(false, EKError(.eventStoreNotAuthorized)) }
            return
        }
        _request(completion)
    }

    @available(*, deprecated, message: "Use requestFullAccessToEvents()")
    open func requestAccess(to entityType: EKEntityType) async throws -> Bool {
        guard entityType == .event else { return false }
        return try await _requestAsync()
    }

    open func requestFullAccessToEvents() async throws -> Bool {
        try await _requestAsync()
    }

    open func requestWriteOnlyAccessToEvents() async throws -> Bool {
        try await _requestAsync()
    }

    private func _requestAsync() async throws -> Bool {
        await withCheckedContinuation { continuation in
            _request { granted, _ in continuation.resume(returning: granted) }
        }
    }

    // MARK: Store

    /// A random identifier made the first time, kept in the app's user defaults.
    open var eventStoreIdentifier: String {
        let key = "AndroidKit.EKEventStore.identifier"
        if let identifier = UserDefaults.standard.string(forKey: key) { return identifier }
        let identifier = UUID().uuidString
        UserDefaults.standard.set(identifier, forKey: key)
        return identifier
    }

    /// The accounts the calendars come from, and the app's local account (for `saveCalendar`) even before it has
    /// a calendar.
    open var sources: [EKSource] {
        var seen = Set<String>()
        var result: [EKSource] = []
        func add(_ source: EKSource) {
            if let filter = _sourceIdentifiers, !filter.contains(source.sourceIdentifier) { return }
            guard seen.insert(source.sourceIdentifier).inserted else { return }
            result.append(source)
        }
        for calendar in calendars(for: .event) { if let source = calendar.source { add(source) } }
        if _querying != nil { add(_localSource) }
        return result
    }

    /// The app's local account, where `saveCalendar` puts new calendars.
    var _localSource: EKSource {
        EKSource(accountType: EKSource.localAccountType, accountName: Bundle.main.bundleIdentifier ?? "", store: self)
    }

    /// Always empty: Android has no delegated accounts.
    open var delegateSources: [EKSource] { [] }

    open func source(withIdentifier identifier: String) -> EKSource? {
        sources.first { $0.sourceIdentifier == identifier }
    }

    /// Does nothing: the provider is read afresh on every call.
    open func refreshSourcesIfNecessary() {}

    /// Does nothing: changes are made as they're saved.
    open func commit() throws {}
    /// Does nothing: the store keeps nothing.
    open func reset() {}

    // MARK: Calendars

    /// The calendar new events go to: the first writable primary calendar (needs `READ_CALENDAR`).
    open var defaultCalendarForNewEvents: EKCalendar? {
        let calendars = calendars(for: .event).filter(\.allowsContentModifications)
        return calendars.first(where: \._isPrimary) ?? calendars.first
    }

    open func calendars(for entityType: EKEntityType) -> [EKCalendar] {
        guard entityType == .event, let services = _services else { return [] }
        let calendars = services.calendars().map { EKCalendar(info: $0, eventStore: self) }
        guard let filter = _sourceIdentifiers else { return calendars }
        return calendars.filter { filter.contains($0._sourceIdentifier) }
    }

    open func calendar(withIdentifier identifier: String) -> EKCalendar? {
        calendars(for: .event).first { $0.calendarIdentifier == identifier }
    }

    /// Adds a calendar (made with `EKCalendar(for:eventStore:)`) to the app's local account, or saves the new
    /// title and color of one of the app's local calendars. Other calendars belong to their accounts:
    /// `EKError.Code.calendarIsImmutable`.
    open func saveCalendar(_ calendar: EKCalendar, commit: Bool) throws {
        guard calendar._entityType == .event else { throw EKError(.sourceDoesNotAllowReminders) }
        if calendar.isNew, calendar._accountType != EKSource.localAccountType {
            throw EKError(.sourceDoesNotAllowCalendarAddDelete)
        }
        guard let querying = _querying else { throw EKError(.eventStoreNotAuthorized) }
        let color = calendar._argb
        if calendar._savedIdentifier == nil {
            switch querying.addCalendar(title: calendar.title, color: color) {
            case .success(let identifier):
                calendar._savedIdentifier = identifier
                calendar._accountType = EKSource.localAccountType
                calendar._accountName = _localSource._accountName
                calendar.allowsContentModifications = true
            case .failure(let error): throw Self._error(error)
            }
        } else {
            guard !calendar.isImmutable else { throw EKError(.calendarIsImmutable) }
            if case .failure(let error) = querying.updateCalendar(identifier: calendar.calendarIdentifier, title: calendar.title,
                                                                  color: color) {
                throw Self._error(error)
            }
        }
        calendar._markSaved()
        _changed()
    }

    /// Deletes one of the app's local calendars with its events.
    open func removeCalendar(_ calendar: EKCalendar, commit: Bool) throws {
        guard calendar._savedIdentifier != nil else { return }
        guard !calendar.isImmutable else { throw EKError(.calendarIsImmutable) }
        guard let querying = _querying else { throw EKError(.eventStoreNotAuthorized) }
        if case .failure(let error) = querying.removeCalendar(identifier: calendar.calendarIdentifier) { throw Self._error(error) }
        calendar._savedIdentifier = nil
        _changed()
    }

    // MARK: Queries

    /// Events that overlap the range, in the calendars (all when nil). Use it with `events(matching:)`.
    open func predicateForEvents(withStart startDate: Date, end endDate: Date, calendars: [EKCalendar]?) -> NSPredicate {
        EKEventPredicate(start: startDate, end: endDate, calendarIdentifiers: calendars?.map(\.calendarIdentifier))
    }

    /// The occurrences the predicate (from `predicateForEvents`) matches, one event for each occurrence of a
    /// repeating event, sorted by start. Needs `READ_CALENDAR`; empty without it.
    open func events(matching predicate: NSPredicate) -> [EKEvent] {
        guard let predicate = predicate as? EKEventPredicate, let querying = _querying else { return [] }
        var identifiers = predicate.calendarIdentifiers
        if identifiers == nil, _sourceIdentifiers != nil { identifiers = calendars(for: .event).map(\.calendarIdentifier) }
        if let identifiers, identifiers.isEmpty { return [] }
        let calendars = Dictionary(self.calendars(for: .event).map { ($0.calendarIdentifier, $0) }, uniquingKeysWith: { a, _ in a })
        return querying.events(from: predicate.start.timeIntervalSince1970, to: predicate.end.timeIntervalSince1970,
                               calendarIdentifiers: identifiers)
            .map { EKEvent(record: $0, store: self, calendar: calendars[$0.calendarIdentifier], isOccurrence: true) }
            .sorted { $0.startDate < $1.startDate }
    }

    /// Calls `block` with each matching event, in order, until it sets its flag.
    open func enumerateEvents(matching predicate: NSPredicate, using block: @escaping EKEventSearchCallback) {
        var stop: ObjCBool = false
        for event in events(matching: predicate) {
            block(event, &stop)
            if stop.boolValue { break }
        }
    }

    /// The event with the provider's ID, with its first start; nil when there's none.
    open func event(withIdentifier identifier: String) -> EKEvent? {
        guard let record = _querying?.event(identifier: identifier) else { return nil }
        return EKEvent(record: record, store: self, calendar: calendar(withIdentifier: record.calendarIdentifier), isOccurrence: false)
    }

    open func calendarItem(withIdentifier identifier: String) -> EKCalendarItem? {
        event(withIdentifier: identifier)
    }

    /// The events with this iCalendar UID (`calendarItemExternalIdentifier`), in any calendar.
    open func calendarItems(withExternalIdentifier externalIdentifier: String) -> [EKCalendarItem] {
        guard let querying = _querying else { return [] }
        return querying.events(externalIdentifier: externalIdentifier).map {
            EKEvent(record: $0, store: self, calendar: calendar(withIdentifier: $0.calendarIdentifier), isOccurrence: false)
        }
    }

    // MARK: Events

    /// Adds the event to its calendar (the default one when it has none), or saves changes to one added before.
    /// For an occurrence of a repeating event, `.thisEvent` changes only that occurrence (the provider adds an
    /// exception to the series) and `.futureEvents` the whole series, moved by as much as the occurrence was.
    /// `commit` is ignored: every change is made at once.
    open func save(_ event: EKEvent, span: EKSpan, commit: Bool) throws {
        // The calendar app's editor already added it.
        if event._savedBySystemEditor { return }
        guard let start = event.startDate else { throw EKError(.noStartDate) }
        guard let end = event.endDate else { throw EKError(.noEndDate) }
        guard end >= start else { throw EKError(.datesInverted) }
        if let calendar = event.calendar, !calendar.allowsContentModifications { throw EKError(.calendarReadOnly) }
        if event._alarms.contains(where: { $0.proximity != .none }) { throw EKError(.alarmProximityNotSupported) }
        guard let services = _services else { throw EKError(.eventStoreNotAuthorized) }
        let querying = _querying
        var draft = event._draft
        var extras = event._extras
        if let identifier = event._identifier {
            if let original = event._occurrenceStart, event._seriesRecurs, let querying {
                if span == .thisEvent {
                    switch querying.saveOccurrence(identifier: identifier, originalStart: original.timeIntervalSince1970, draft) {
                    case .success(let exception):
                        event._identifier = exception
                        event._originalIdentifier = identifier
                        event._occurrenceStart = nil
                    case .failure(let error): throw Self._error(error)
                    }
                    extras.recurrenceRule = nil
                } else {
                    // The series' own times, moved by as much as this occurrence was.
                    if let series = querying.event(identifier: identifier) {
                        draft.start = series.start + start.timeIntervalSince(original)
                        draft.end = draft.start + end.timeIntervalSince(start)
                    }
                    if case .failure(let error) = services.updateEvent(identifier: identifier, draft) { throw Self._error(error) }
                }
            } else if case .failure(let error) = services.updateEvent(identifier: identifier, draft) {
                throw Self._error(error)
            }
        } else {
            switch services.insertEvent(draft) {
            case .success(let identifier): event._identifier = identifier
            case .failure(let error): throw Self._error(error)
            }
        }
        if let querying, let identifier = event._identifier {
            if case .failure(let error) = querying.setExtras(identifier: identifier, extras) { throw Self._error(error) }
        }
        event._seriesRecurs = extras.recurrenceRule != nil
        if !event._seriesRecurs { event._occurrenceStart = nil }
        event._markSaved()
        _changed()
    }

    open func save(_ event: EKEvent, span: EKSpan) throws {
        try save(event, span: span, commit: true)
    }

    /// Removes an event added before. For an occurrence of a repeating event, `.thisEvent` cancels only that
    /// occurrence and `.futureEvents` removes the whole series.
    open func remove(_ event: EKEvent, span: EKSpan, commit: Bool) throws {
        guard let identifier = event._identifier else { return }
        guard let services = _services else { throw EKError(.eventStoreNotAuthorized) }
        if span == .thisEvent, event._seriesRecurs, let original = event._occurrenceStart, let querying = _querying {
            if case .failure(let error) = querying.removeOccurrence(identifier: identifier, originalStart: original.timeIntervalSince1970) {
                throw Self._error(error)
            }
        } else if case .failure(let error) = services.removeEvent(identifier: identifier) {
            throw Self._error(error)
        }
        event._identifier = nil
        event._savedBySystemEditor = false
        event._saved = nil
        _changed()
    }

    open func remove(_ event: EKEvent, span: EKSpan) throws {
        try remove(event, span: span, commit: true)
    }

    @available(Android, unavailable, message: "Not available on Android: Android has no reminders store")
    open func save(_ reminder: EKReminder, commit: Bool) throws {
        throw EKError(.sourceDoesNotAllowReminders)
    }

    @available(Android, unavailable, message: "Not available on Android: Android has no reminders store")
    open func remove(_ reminder: EKReminder, commit: Bool) throws {
        throw EKError(.sourceDoesNotAllowReminders)
    }

    /// Tells observers of `EKEventStoreChanged`: only for changes made through a store in this process.
    func _changed() {
        NotificationCenter.default.post(name: .EKEventStoreChanged, object: self)
    }

    static func _error(_ error: CalendarProviderError) -> EKError {
        switch error {
        case .notAuthorized: return EKError(.eventStoreNotAuthorized)
        case .noCalendar: return EKError(.noCalendar)
        case .noSuchEvent: return EKError(.internalFailure, reason: "No such event")
        case .failed("immutable"): return EKError(.calendarIsImmutable)
        case .failed(let reason): return EKError(.internalFailure, reason: reason)
        }
    }

    /// The message form of `EKEventStoreChanged`.
    public struct EventStoreChanged: NotificationCenter.MainActorMessage {
        public typealias Subject = EKEventStore

        public init() {}

        public static var name: Notification.Name { .EKEventStoreChanged }

        @preconcurrency @MainActor public static func makeMessage(_ notification: Notification) -> EKEventStore.EventStoreChanged? {
            guard notification.name == name else { return nil }
            return EventStoreChanged()
        }

        @preconcurrency @MainActor public static func makeNotification(_ message: EKEventStore.EventStoreChanged) -> Notification {
            Notification(name: name, object: nil)
        }
    }
}

extension NotificationCenter.MessageIdentifier
where Self == NotificationCenter.BaseMessageIdentifier<EKEventStore.EventStoreChanged> {
    /// Names `EKEventStore.EventStoreChanged` for `addObserver(of:for:using:)`.
    public static var changed: NotificationCenter.BaseMessageIdentifier<EKEventStore.EventStoreChanged> { .init() }
}

/// What `predicateForEvents(withStart:end:calendars:)` makes: a range and calendars, which `events(matching:)` asks
/// the provider for. Evaluated on an `EKEvent`, it says whether the event overlaps the range in those calendars.
final class EKEventPredicate: NSPredicate {
    let start: Date
    let end: Date
    let calendarIdentifiers: [String]?

    init(start: Date, end: Date, calendarIdentifiers: [String]?) {
        self.start = start
        self.end = end
        self.calendarIdentifiers = calendarIdentifiers
        super.init(value: true)
    }

    required init?(coder: NSCoder) { nil }

    override func evaluate(with object: Any?) -> Bool {
        evaluate(with: object, substitutionVariables: nil)
    }

    override func evaluate(with object: Any?, substitutionVariables bindings: [String: Any]?) -> Bool {
        guard let event = object as? EKEvent, let eventStart = event.startDate, let eventEnd = event.endDate else { return false }
        if let calendarIdentifiers, !calendarIdentifiers.contains(event.calendar?.calendarIdentifier ?? "") { return false }
        return eventStart < end && eventEnd > start
    }

    override var predicateFormat: String {
        "startDate < \(end) AND endDate > \(start)" + (calendarIdentifiers.map { " AND calendar IN \($0)" } ?? "")
    }
}

/// A calendar of the calendar provider.
open class EKCalendar: EKObject {
    open var title: String
    open var cgColor: CGColor!
    open internal(set) var allowsContentModifications: Bool
    let _isPrimary: Bool
    var _accountType: String
    var _accountName: String
    var _ownerAccount: String
    let _entityType: EKEntityType
    /// The provider's ID once saved.
    var _savedIdentifier: String?
    /// Stands in for the identifier until it's saved.
    private let _temporaryIdentifier = UUID().uuidString
    private var _savedTitle: String
    private var _savedColor: UInt32
    weak var _store: EKEventStore?

    init(info: CalendarInfo, eventStore: EKEventStore) {
        title = info.title
        _savedIdentifier = info.identifier
        allowsContentModifications = info.allowsModifications
        _isPrimary = info.isPrimary
        _accountType = info.accountType
        _accountName = info.accountName
        _ownerAccount = info.ownerAccount
        _entityType = .event
        cgColor = Self._color(info.color)
        _savedTitle = info.title
        _savedColor = info.color
        _store = eventStore
        super.init()
    }

    /// A new calendar, for `EKEventStore.saveCalendar` to add to the app's local account.
    public init(for entityType: EKEntityType, eventStore: EKEventStore) {
        title = ""
        allowsContentModifications = true
        _isPrimary = false
        _accountType = EKSource.localAccountType
        _accountName = eventStore._localSource._accountName
        _ownerAccount = ""
        _entityType = entityType
        cgColor = Self._color(0xFF3F_51B5)
        _savedTitle = ""
        _savedColor = 0xFF3F_51B5
        _store = eventStore
        super.init()
    }

    static func _color(_ c: UInt32) -> CGColor {
        CGColor(red: CGFloat((c >> 16) & 0xFF) / 255, green: CGFloat((c >> 8) & 0xFF) / 255, blue: CGFloat(c & 0xFF) / 255,
                alpha: CGFloat((c >> 24) & 0xFF) / 255)
    }

    /// The color as 0xAARRGGBB.
    var _argb: UInt32 {
        let components = cgColor.components ?? [0, 0, 0, 1]
        let rgba: [CGFloat] = components.count >= 4 ? Array(components.prefix(4))
            : components.count == 2 ? [components[0], components[0], components[0], components[1]] : [0, 0, 0, 1]
        func byte(_ value: CGFloat) -> UInt32 { UInt32(max(0, min(255, (value * 255).rounded()))) }
        return byte(rgba[3]) << 24 | byte(rgba[0]) << 16 | byte(rgba[1]) << 8 | byte(rgba[2])
    }

    open var calendarIdentifier: String { _savedIdentifier ?? _temporaryIdentifier }

    var _sourceIdentifier: String { _accountType + "/" + _accountName }

    /// The account it's in. A new calendar can only go in the app's local account.
    open var source: EKSource! {
        get { EKSource(accountType: _accountType, accountName: _accountName, store: _store) }
        set {
            guard let newValue, isNew else { return }
            _accountType = newValue._accountType
            _accountName = newValue._accountName
        }
    }

    /// Where it comes from: `.local` for a local account, `.birthday` for a contacts' birthdays calendar,
    /// `.subscription` for a subscribed one (holidays, imported), `.exchange` or `.calDAV` for synced accounts.
    open var type: EKCalendarType {
        if _ownerAccount.contains("#contacts@") || _accountType == "com.android.contacts" { return .birthday }
        if isSubscribed { return .subscription }
        switch EKSource.type(of: _accountType) {
        case .local: return .local
        case .exchange: return .exchange
        default: return .calDAV
        }
    }

    /// A subscribed calendar, such as holidays or one imported by URL.
    open var isSubscribed: Bool {
        _ownerAccount.contains("#holiday@") || _ownerAccount.contains("import.calendar.google.com")
    }

    /// Only the app's local calendars can be renamed or removed; the others belong to their accounts.
    open var isImmutable: Bool { _accountType != EKSource.localAccountType }

    /// Events only: Android's calendars have no reminders.
    open var allowedEntityTypes: EKEntityMask { _entityType == .event ? .event : .reminder }

    /// Busy, free and tentative: Android's availabilities.
    open var supportedEventAvailabilities: EKCalendarEventAvailabilityMask { [.busy, .free, .tentative] }

    open override var isNew: Bool { _savedIdentifier == nil }
    open override var hasChanges: Bool { isNew || title != _savedTitle || _argb != _savedColor }

    open override func rollback() {
        title = _savedTitle
        cgColor = Self._color(_savedColor)
    }

    /// Reads the title and color again; false when the calendar is gone.
    open override func refresh() -> Bool {
        guard let identifier = _savedIdentifier else { return true }
        guard let info = SystemAppServicesOverride.current?.calendars().first(where: { $0.identifier == identifier }) else {
            return false
        }
        _savedTitle = info.title
        _savedColor = info.color
        rollback()
        return true
    }

    func _markSaved() {
        _savedTitle = title
        _savedColor = _argb
    }

    open override func isEqual(_ object: Any?) -> Bool { (object as? EKCalendar)?.calendarIdentifier == calendarIdentifier }
    open override var hash: Int { calendarIdentifier.hashValue }
}

/// What events and reminders share.
open class EKCalendarItem: EKObject {
    /// The calendar it's in; nil puts it in the default one when saved.
    open var calendar: EKCalendar!
    open var title: String! = ""
    open var location: String?
    open var notes: String?
    /// Kept in the event's description, after the notes: Android's events have no URL field.
    open var url: URL?
    open var timeZone: TimeZone?
    /// The alarms, as copies. Android keeps each as minutes before the start.
    open var alarms: [EKAlarm]? {
        get { _alarms.isEmpty ? nil : _alarms }
        set { _alarms = (newValue ?? []).compactMap { $0.copy() as? EKAlarm } }
    }
    var _alarms: [EKAlarm] = []
    /// At most one: Android keeps one `RRULE` per event.
    open var recurrenceRules: [EKRecurrenceRule]? {
        get { _rules.isEmpty ? nil : _rules }
        set { _rules = Array((newValue ?? []).prefix(1)) }
    }
    var _rules: [EKRecurrenceRule] = []
    /// The attendees the provider lists for it; nil when there are none.
    open var attendees: [EKParticipant]? { _attendees.isEmpty ? nil : _attendees }
    var _attendees: [EKParticipant] = []

    open var hasNotes: Bool { !(notes ?? "").isEmpty }
    open var hasAlarms: Bool { !_alarms.isEmpty }
    open var hasRecurrenceRules: Bool { !_rules.isEmpty }
    open var hasAttendees: Bool { !_attendees.isEmpty }
    /// The provider's event ID once saved.
    open var calendarItemIdentifier: String { _identifier ?? "" }
    /// The iCalendar UID the provider keeps (`UID_2445`), else the provider's ID.
    open var calendarItemExternalIdentifier: String! { _externalIdentifier ?? _identifier }
    /// Always nil: Android's calendar provider doesn't keep it.
    open var creationDate: Date? { nil }
    /// Always nil: Android's calendar provider doesn't keep it.
    open var lastModifiedDate: Date? { nil }

    var _identifier: String?
    var _externalIdentifier: String?
    /// The calendar app's editor added it, so saving it again does nothing.
    var _savedBySystemEditor = false

    public override init() { super.init() }

    open func addAlarm(_ alarm: EKAlarm) {
        if let copy = alarm.copy() as? EKAlarm { _alarms.append(copy) }
    }

    /// Removes the alarm equal to this one (the same offset or date).
    open func removeAlarm(_ alarm: EKAlarm) {
        if let index = _alarms.firstIndex(where: {
            $0 === alarm || ($0.relativeOffset == alarm.relativeOffset && $0.absoluteDate == alarm.absoluteDate && $0.proximity == alarm.proximity)
        }) {
            _alarms.remove(at: index)
        }
    }

    /// Sets the rule: Android keeps one per event, so it replaces any other.
    open func addRecurrenceRule(_ rule: EKRecurrenceRule) {
        _rules = [rule]
    }

    open func removeRecurrenceRule(_ rule: EKRecurrenceRule) {
        _rules.removeAll { $0 === rule || $0.isEqual(rule) }
    }

    open override var isNew: Bool { _identifier == nil }
}

/// An event in a calendar.
open class EKEvent: EKCalendarItem {
    weak var _store: EKEventStore?

    public init(eventStore: EKEventStore) {
        _store = eventStore
        super.init()
    }

    open var startDate: Date!
    open var endDate: Date!
    open var isAllDay = false
    /// The provider's event ID once saved; nil before.
    open var eventIdentifier: String? { _identifier }
    /// Busy, free or tentative (Android has no "unavailable": it's saved as busy).
    open var availability: EKEventAvailability = .busy
    /// The place, as a structured location; its title is saved as the event's location when that's empty.
    @NSCopying open var structuredLocation: EKStructuredLocation?
    /// The provider's `STATUS`.
    open var status: EKEventStatus { _status }
    var _status: EKEventStatus = .none
    /// The organizer, from the provider's `ORGANIZER` and attendees.
    open var organizer: EKParticipant? { _organizer }
    var _organizer: EKParticipant?
    /// For an occurrence of a repeating event, its original start; else the start.
    open var occurrenceDate: Date! { _occurrenceStart ?? startDate }
    /// A changed occurrence of a repeating event.
    open var isDetached: Bool { _originalIdentifier != nil }
    /// Always nil: Android's birthday calendars don't name the contact.
    open var birthdayContactIdentifier: String? { nil }
    @available(*, deprecated, message: "Use birthdayContactIdentifier")
    open var birthdayPersonID: Int { 0 }

    /// For an occurrence from a query, its original start.
    var _occurrenceStart: Date?
    /// The series it's part of repeats.
    var _seriesRecurs = false
    var _originalIdentifier: String?
    /// The values last saved or read, for `hasChanges` and `rollback`.
    var _saved: Values?

    struct Values: Equatable {
        var title: String?, location: String?, notes: String?, url: URL?, timeZone: TimeZone?, calendar: String?
        var start: Date?, end: Date?, isAllDay: Bool, availability: EKEventAvailability
        var alarms: [Int], rule: String?
    }

    var _values: Values {
        Values(title: title, location: location, notes: notes, url: url, timeZone: timeZone, calendar: calendar?.calendarIdentifier,
               start: startDate, end: endDate, isAllDay: isAllDay, availability: availability,
               alarms: _alarms.map { $0._minutes(before: startDate) }, rule: _rules.first?._rrule)
    }

    func _markSaved() {
        _saved = _values
        _savedBySystemEditor = false
    }

    /// Orders by start; an event without one comes first.
    open func compareStartDate(with other: EKEvent) -> ComparisonResult {
        guard let mine = startDate else { return other.startDate == nil ? .orderedSame : .orderedAscending }
        guard let theirs = other.startDate else { return .orderedDescending }
        return mine.compare(theirs)
    }

    open override var hasChanges: Bool { _saved.map { $0 != _values } ?? true }

    open override func rollback() {
        guard let saved = _saved else { return }
        title = saved.title
        location = saved.location
        notes = saved.notes
        url = saved.url
        timeZone = saved.timeZone
        if saved.calendar != calendar?.calendarIdentifier { calendar = saved.calendar.flatMap { _store?.calendar(withIdentifier: $0) } }
        startDate = saved.start
        endDate = saved.end
        isAllDay = saved.isAllDay
        availability = saved.availability
        _alarms = saved.alarms.map { EKAlarm(relativeOffset: TimeInterval(-$0 * 60)) }
        _rules = saved.rule.flatMap(EKRecurrenceRule._parse).map { [$0] } ?? []
    }

    /// Reads the event again from the provider; false when it's been removed. Unsaved changes are dropped.
    open override func refresh() -> Bool {
        guard let identifier = _identifier else { return true }
        let store = _store ?? EKEventStore()
        guard let querying = store._querying else { return true }
        guard let record = querying.event(identifier: identifier) else { return false }
        let occurrence = _occurrenceStart.flatMap { _ in startDate }
        _load(record, calendar: store.calendar(withIdentifier: record.calendarIdentifier))
        // An occurrence keeps its own times.
        if let occurrence, let start = startDate, let end = endDate {
            startDate = occurrence
            endDate = occurrence.addingTimeInterval(end.timeIntervalSince(start))
            _markSaved()
        }
        return true
    }

    /// An event the provider has.
    init(record: CalendarEventRecord, store: EKEventStore, calendar: EKCalendar?, isOccurrence: Bool) {
        _store = store
        super.init()
        _load(record, calendar: calendar)
        if isOccurrence, record.recurrenceRule != nil { _occurrenceStart = startDate }
    }

    func _load(_ record: CalendarEventRecord, calendar: EKCalendar?) {
        _identifier = record.identifier
        _externalIdentifier = record.externalIdentifier
        _originalIdentifier = record.originalIdentifier
        self.calendar = calendar
        title = record.title
        startDate = Date(timeIntervalSince1970: record.start)
        endDate = Date(timeIntervalSince1970: record.end)
        isAllDay = record.isAllDay
        timeZone = record.timeZone.flatMap(TimeZone.init(identifier:))
        location = record.location
        (notes, url) = Self._split(record.notes)
        availability = record.availability == 1 ? .free : record.availability == 2 ? .tentative : .busy
        switch record.status {
        case 0: _status = .tentative
        case 1: _status = .confirmed
        case 2: _status = .canceled
        default: _status = .none
        }
        _alarms = record.alarmMinutes.map { EKAlarm(relativeOffset: TimeInterval(-$0 * 60)) }
        _rules = record.recurrenceRule.flatMap(EKRecurrenceRule._parse).map { [$0] } ?? []
        _seriesRecurs = record.recurrenceRule != nil
        let owner = calendar?._ownerAccount.lowercased() ?? ""
        func isOwner(_ email: String) -> Bool { !owner.isEmpty && email.lowercased() == owner }
        _attendees = record.attendees.filter { $0.relationship != 2 }.map { EKParticipant($0, isCurrentUser: isOwner($0.email)) }
        if let organizer = record.organizer {
            let attendee = record.attendees.first { $0.relationship == 2 || $0.email == organizer }
                ?? CalendarAttendee(name: "", email: organizer, relationship: 2, type: 0, status: 1)
            _organizer = EKParticipant(attendee, isCurrentUser: isOwner(organizer))
        } else {
            _organizer = nil
        }
        _markSaved()
    }

    /// The notes and URL a description holds: a last line that's a URL is the URL, as saving puts it there.
    static func _split(_ description: String?) -> (String?, URL?) {
        guard let description, !description.isEmpty else { return (nil, nil) }
        let lines = description.components(separatedBy: "\n")
        if let last = lines.last, !last.contains(" "), let url = URL(string: last), url.scheme != nil, url.host != nil {
            let notes = lines.dropLast().joined(separator: "\n").trimmingCharacters(in: .newlines)
            return (notes.isEmpty ? nil : notes, url)
        }
        return (description, nil)
    }

    /// What the provider gets besides the draft.
    var _extras: CalendarEventExtras {
        CalendarEventExtras(recurrenceRule: _rules.first?._rrule,
                            availability: availability == .free ? 1 : availability == .tentative ? 2 : 0,
                            alarmMinutes: _alarms.map { $0._minutes(before: startDate) })
    }
}

extension EKEvent {
    /// What the provider and the calendar app's editor get.
    @_spi(AndroidKit) public var _draft: CalendarEventDraft {
        let place = (location ?? "").isEmpty ? structuredLocation?.title : location
        return CalendarEventDraft(title: title ?? "", start: (startDate ?? Date()).timeIntervalSince1970,
                                  end: (endDate ?? startDate ?? Date()).timeIntervalSince1970, isAllDay: isAllDay,
                                  timeZone: timeZone?.identifier, location: place, notes: notes, url: url?.absoluteString,
                                  calendarIdentifier: calendar?.calendarIdentifier)
    }

    /// The calendar app's editor ended: `identifier` is the event it added, nil when it can't tell which.
    @_spi(AndroidKit) public func _savedInSystemEditor(identifier: String?) {
        if let identifier { _identifier = identifier }
        _savedBySystemEditor = true
    }
}

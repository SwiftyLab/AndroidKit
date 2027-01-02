// What EventKit reads from the calendar provider beyond adding events: queries over a range of time, the
// recurrence, alarms, availability and attendees of an event, one occurrence's changes, and the app's own local
// calendars. The platform's `SystemAppServices` provides it when it also conforms to `CalendarEventQuerying`.

/// Someone invited to an event (`CalendarContract.Attendees`).
public struct CalendarAttendee: Equatable, Sendable {
    public var name: String
    public var email: String
    /// `ATTENDEE_RELATIONSHIP`: 0 none, 1 attendee, 2 organizer, 3 performer, 4 speaker.
    public var relationship: Int
    /// `ATTENDEE_TYPE`: 0 none, 1 required, 2 optional, 3 resource.
    public var type: Int
    /// `ATTENDEE_STATUS`: 0 none, 1 accepted, 2 declined, 3 invited, 4 tentative.
    public var status: Int

    public init(name: String, email: String, relationship: Int = 1, type: Int = 1, status: Int = 0) {
        self.name = name
        self.email = email
        self.relationship = relationship
        self.type = type
        self.status = status
    }
}

/// An event as the provider has it; for a query over a range, one occurrence of it.
public struct CalendarEventRecord: Equatable, Sendable {
    public var identifier: String
    public var calendarIdentifier: String
    public var title: String
    /// Seconds since 1970: this occurrence's start and end. All-day events start and end at the device's midnights.
    public var start: Double
    public var end: Double
    public var isAllDay: Bool
    public var timeZone: String?
    public var location: String?
    /// The description.
    public var notes: String?
    /// The iCalendar `RRULE`, without the `RRULE:` prefix; nil when it doesn't repeat.
    public var recurrenceRule: String?
    /// `AVAILABILITY`: 0 busy, 1 free, 2 tentative.
    public var availability: Int
    /// `STATUS`: 0 tentative, 1 confirmed, 2 canceled; nil when it has none.
    public var status: Int?
    /// The organizer's email.
    public var organizer: String?
    /// Minutes before the start of each alarm (`CalendarContract.Reminders`).
    public var alarmMinutes: [Int]
    public var attendees: [CalendarAttendee]
    /// The iCalendar `UID` (`UID_2445`).
    public var externalIdentifier: String?
    /// The event this one is a changed occurrence of (`ORIGINAL_ID`).
    public var originalIdentifier: String?

    public init(identifier: String, calendarIdentifier: String, title: String, start: Double, end: Double,
                isAllDay: Bool = false, timeZone: String? = nil, location: String? = nil, notes: String? = nil,
                recurrenceRule: String? = nil, availability: Int = 0, status: Int? = nil, organizer: String? = nil,
                alarmMinutes: [Int] = [], attendees: [CalendarAttendee] = [], externalIdentifier: String? = nil,
                originalIdentifier: String? = nil) {
        self.identifier = identifier
        self.calendarIdentifier = calendarIdentifier
        self.title = title
        self.start = start
        self.end = end
        self.isAllDay = isAllDay
        self.timeZone = timeZone
        self.location = location
        self.notes = notes
        self.recurrenceRule = recurrenceRule
        self.availability = availability
        self.status = status
        self.organizer = organizer
        self.alarmMinutes = alarmMinutes
        self.attendees = attendees
        self.externalIdentifier = externalIdentifier
        self.originalIdentifier = originalIdentifier
    }
}

/// What `CalendarEventDraft` doesn't carry, set after an event is added or changed.
public struct CalendarEventExtras: Equatable, Sendable {
    /// The `RRULE`; nil for an event that doesn't repeat.
    public var recurrenceRule: String?
    /// `AVAILABILITY`: 0 busy, 1 free, 2 tentative.
    public var availability: Int
    /// Minutes before the start, one per alarm; replaces the event's alarms.
    public var alarmMinutes: [Int]

    public init(recurrenceRule: String? = nil, availability: Int = 0, alarmMinutes: [Int] = []) {
        self.recurrenceRule = recurrenceRule
        self.availability = availability
        self.alarmMinutes = alarmMinutes
    }
}

/// Queries and the rest of the calendar provider. Every method needs `READ_CALENDAR`, and those that change
/// something `WRITE_CALENDAR` too.
public protocol CalendarEventQuerying: AnyObject {
    /// The occurrences that overlap the range (seconds since 1970), in the calendars named or all of them.
    func events(from start: Double, to end: Double, calendarIdentifiers: [String]?) -> [CalendarEventRecord]
    /// The event with this identifier, with its first start; nil when there's none.
    func event(identifier: String) -> CalendarEventRecord?
    /// The events with this iCalendar `UID`.
    func events(externalIdentifier: String) -> [CalendarEventRecord]
    /// Sets the recurrence, availability and alarms of an event.
    func setExtras(identifier: String, _ extras: CalendarEventExtras) -> Result<Void, CalendarProviderError>
    /// Changes one occurrence of a repeating event, the one that started at `originalStart`: the provider adds an
    /// exception to the series. Returns the exception's identifier.
    func saveOccurrence(identifier: String, originalStart: Double, _ event: CalendarEventDraft) -> Result<String, CalendarProviderError>
    /// Cancels one occurrence of a repeating event.
    func removeOccurrence(identifier: String, originalStart: Double) -> Result<Void, CalendarProviderError>
    /// Adds a calendar of the app's own, on the device only (`ACCOUNT_TYPE_LOCAL`). Returns its identifier.
    func addCalendar(title: String, color: UInt32) -> Result<String, CalendarProviderError>
    /// Renames or recolors one of the app's local calendars.
    func updateCalendar(identifier: String, title: String, color: UInt32) -> Result<Void, CalendarProviderError>
    /// Deletes one of the app's local calendars, with its events.
    func removeCalendar(identifier: String) -> Result<Void, CalendarProviderError>
}

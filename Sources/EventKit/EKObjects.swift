import CoreLocation
import Foundation
import UIKitPlatform

/// What EventKit's objects share: whether they're saved, and going back to what was saved.
open class EKObject: NSObject {
    public override init() { super.init() }

    /// Changed since it was saved or read (always true for one never saved).
    open var hasChanges: Bool { false }
    /// Never saved.
    open var isNew: Bool { false }

    /// Reads it again from the store; false when it's no longer there.
    open func refresh() -> Bool { true }
    /// Drops unsaved changes and reads it again.
    open func reset() {
        rollback()
        _ = refresh()
    }
    /// Drops unsaved changes.
    open func rollback() {}
}

/// A place, with an optional position and radius.
///
/// Android's events keep the location as text, so saving an event keeps the title (as its `location` when that's
/// empty); the position and radius stay with the object.
open class EKStructuredLocation: EKObject, NSCopying {
    open var title: String?
    open var geoLocation: CLLocation?
    /// Meters; 0 for the default.
    open var radius: Double = 0

    public override init() { super.init() }

    public convenience init(title: String) {
        self.init()
        self.title = title
    }

    open func copy(with zone: NSZone? = nil) -> Any {
        let copy = EKStructuredLocation()
        copy.title = title
        copy.geoLocation = geoLocation
        copy.radius = radius
        return copy
    }
}

/// An alarm: a time before (or after) the start, or a date.
///
/// Android's reminders are minutes before the start, so an alarm after the start goes off at the start, a date
/// becomes the minutes from it to the start when saved, and proximity alarms can't be saved
/// (`EKError.Code.alarmProximityNotSupported`).
open class EKAlarm: EKObject, NSCopying {
    /// Seconds from the start; negative is before it. Setting it clears `absoluteDate`.
    open var relativeOffset: TimeInterval = 0 {
        didSet { if _settingBoth == false { _absoluteDate = nil } }
    }

    private var _absoluteDate: Date?
    private var _settingBoth = false
    /// The date it goes off at. Setting it sets `relativeOffset` to 0.
    open var absoluteDate: Date? {
        get { _absoluteDate }
        set {
            _settingBoth = true
            relativeOffset = 0
            _settingBoth = false
            _absoluteDate = newValue
        }
    }

    open var structuredLocation: EKStructuredLocation? {
        get { _structuredLocation }
        set { _structuredLocation = newValue?.copy() as? EKStructuredLocation }
    }
    private var _structuredLocation: EKStructuredLocation?
    open var proximity: EKAlarmProximity = .none

    public override init() { super.init() }

    public convenience init(relativeOffset offset: TimeInterval) {
        self.init()
        relativeOffset = offset
    }

    public convenience init(absoluteDate date: Date) {
        self.init()
        absoluteDate = date
    }

    open func copy(with zone: NSZone? = nil) -> Any {
        let copy = EKAlarm()
        copy.relativeOffset = relativeOffset
        copy._absoluteDate = _absoluteDate
        copy._structuredLocation = _structuredLocation
        copy.proximity = proximity
        return copy
    }

    /// Minutes before an event starting at `start`, as the provider keeps them.
    func _minutes(before start: Date?) -> Int {
        let offset: TimeInterval
        if let absoluteDate, let start { offset = absoluteDate.timeIntervalSince(start) } else { offset = relativeOffset }
        return max(0, Int((-offset / 60).rounded()))
    }
}

/// Someone invited to an event, as the calendar provider lists them.
open class EKParticipant: EKObject, NSCopying {
    let _attendee: CalendarAttendee
    let _isCurrentUser: Bool

    init(_ attendee: CalendarAttendee, isCurrentUser: Bool) {
        _attendee = attendee
        _isCurrentUser = isCurrentUser
        super.init()
    }

    /// A `mailto:` URL of their email.
    open var url: URL {
        URL(string: "mailto:" + (_attendee.email.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? _attendee.email))
            ?? URL(string: "mailto:")!
    }

    open var name: String? { _attendee.name.isEmpty ? nil : _attendee.name }

    open var participantStatus: EKParticipantStatus {
        switch _attendee.status {
        case 1: return .accepted
        case 2: return .declined
        case 3: return .pending
        case 4: return .tentative
        default: return .unknown
        }
    }

    open var participantRole: EKParticipantRole {
        if _attendee.relationship == 2 { return .chair }
        switch _attendee.type {
        case 1: return .required
        case 2: return .optional
        case 3: return .nonParticipant
        default: return .unknown
        }
    }

    open var participantType: EKParticipantType {
        _attendee.type == 3 ? .resource : .person
    }

    /// Their email is the calendar owner's.
    open var isCurrentUser: Bool { _isCurrentUser }

    open func copy(with zone: NSZone? = nil) -> Any { EKParticipant(_attendee, isCurrentUser: _isCurrentUser) }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? EKParticipant else { return false }
        return other._attendee == _attendee
    }

    open override var hash: Int { _attendee.email.hashValue }
}

/// An account calendars come from: the calendar provider's account name and type.
open class EKSource: EKObject {
    let _accountType: String
    let _accountName: String
    weak var _store: EKEventStore?

    init(accountType: String, accountName: String, store: EKEventStore?) {
        _accountType = accountType
        _accountName = accountName
        _store = store
        super.init()
    }

    /// The account type and name, as "type/name".
    open var sourceIdentifier: String { _accountType + "/" + _accountName }
    open var title: String { _accountName.isEmpty ? _accountType : _accountName }

    /// `LOCAL` accounts are `.local`, Exchange ones `.exchange`, and the other synced ones `.calDAV`.
    open var sourceType: EKSourceType { Self.type(of: _accountType) }

    /// Always false on Android: it has no delegated accounts.
    open var isDelegate: Bool { false }

    open func calendars(for entityType: EKEntityType) -> Set<EKCalendar> {
        guard let store = _store else { return [] }
        return Set(store.calendars(for: entityType).filter { $0._accountType == _accountType && $0._accountName == _accountName })
    }

    static func type(of accountType: String) -> EKSourceType {
        if accountType == localAccountType { return .local }
        if accountType.lowercased().contains("exchange") || accountType.lowercased().contains("eas") { return .exchange }
        return .calDAV
    }

    static let localAccountType = "LOCAL"

    open override func isEqual(_ object: Any?) -> Bool {
        (object as? EKSource)?.sourceIdentifier == sourceIdentifier
    }

    open override var hash: Int { sourceIdentifier.hashValue }
}

// MARK: Recurrence

/// A day of the week in a recurrence, optionally the nth one of the month or year (negative counts from the end).
open class EKRecurrenceDayOfWeek: NSObject, NSCopying {
    open private(set) var dayOfTheWeek: EKWeekday
    /// 0 for every such day.
    open private(set) var weekNumber: Int

    public init(dayOfTheWeek: EKWeekday, weekNumber: Int) {
        self.dayOfTheWeek = dayOfTheWeek
        self.weekNumber = weekNumber
        super.init()
    }

    public convenience init(_ dayOfTheWeek: EKWeekday) {
        self.init(dayOfTheWeek: dayOfTheWeek, weekNumber: 0)
    }

    public convenience init(_ dayOfTheWeek: EKWeekday, weekNumber: Int) {
        self.init(dayOfTheWeek: dayOfTheWeek, weekNumber: weekNumber)
    }

    open func copy(with zone: NSZone? = nil) -> Any { EKRecurrenceDayOfWeek(dayOfTheWeek: dayOfTheWeek, weekNumber: weekNumber) }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? EKRecurrenceDayOfWeek else { return false }
        return other.dayOfTheWeek == dayOfTheWeek && other.weekNumber == weekNumber
    }

    open override var hash: Int { dayOfTheWeek.rawValue * 100 + weekNumber }

    open override var description: String { _rrule }

    static let codes = ["SU", "MO", "TU", "WE", "TH", "FR", "SA"]

    var _rrule: String {
        (weekNumber != 0 ? String(weekNumber) : "") + Self.codes[dayOfTheWeek.rawValue - 1]
    }

    static func parse(_ text: Substring) -> EKRecurrenceDayOfWeek? {
        guard text.count >= 2, let index = codes.firstIndex(of: String(text.suffix(2))),
              let day = EKWeekday(rawValue: index + 1) else { return nil }
        let number = text.dropLast(2)
        return EKRecurrenceDayOfWeek(dayOfTheWeek: day, weekNumber: number.isEmpty ? 0 : (Int(number) ?? 0))
    }
}

/// When a recurrence ends: on a date, or after a number of occurrences.
open class EKRecurrenceEnd: NSObject, NSCopying {
    open private(set) var endDate: Date?
    /// 0 when it ends on a date.
    open private(set) var occurrenceCount: Int

    private init(endDate: Date?, occurrenceCount: Int) {
        self.endDate = endDate
        self.occurrenceCount = occurrenceCount
        super.init()
    }

    public convenience init(end endDate: Date) {
        self.init(endDate: endDate, occurrenceCount: 0)
    }

    public convenience init(occurrenceCount: Int) {
        self.init(endDate: nil, occurrenceCount: occurrenceCount)
    }

    open func copy(with zone: NSZone? = nil) -> Any { EKRecurrenceEnd(endDate: endDate, occurrenceCount: occurrenceCount) }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? EKRecurrenceEnd else { return false }
        return other.endDate == endDate && other.occurrenceCount == occurrenceCount
    }

    open override var hash: Int { occurrenceCount }
}

/// How an event repeats, kept in the calendar provider as an iCalendar `RRULE`.
open class EKRecurrenceRule: EKObject, NSCopying {
    /// Always "gregorian".
    open private(set) var calendarIdentifier: String = "gregorian"
    @NSCopying open var recurrenceEnd: EKRecurrenceEnd?
    open private(set) var frequency: EKRecurrenceFrequency
    open private(set) var interval: Int
    /// 1 (Sunday) to 7; 0 when not set.
    open private(set) var firstDayOfTheWeek: Int = 0
    open private(set) var daysOfTheWeek: [EKRecurrenceDayOfWeek]?
    open private(set) var daysOfTheMonth: [NSNumber]?
    open private(set) var daysOfTheYear: [NSNumber]?
    open private(set) var weeksOfTheYear: [NSNumber]?
    open private(set) var monthsOfTheYear: [NSNumber]?
    open private(set) var setPositions: [NSNumber]?

    public init(recurrenceWith type: EKRecurrenceFrequency, interval: Int, end: EKRecurrenceEnd?) {
        frequency = type
        self.interval = max(1, interval)
        recurrenceEnd = end
        super.init()
    }

    public init(recurrenceWith type: EKRecurrenceFrequency, interval: Int, daysOfTheWeek days: [EKRecurrenceDayOfWeek]?,
                daysOfTheMonth monthDays: [NSNumber]?, monthsOfTheYear months: [NSNumber]?, weeksOfTheYear: [NSNumber]?,
                daysOfTheYear: [NSNumber]?, setPositions: [NSNumber]?, end: EKRecurrenceEnd?) {
        frequency = type
        self.interval = max(1, interval)
        recurrenceEnd = end
        daysOfTheWeek = days
        // As on iOS, the lists only apply to the frequencies they make sense for.
        daysOfTheMonth = type == .monthly ? monthDays : nil
        monthsOfTheYear = type == .yearly ? months : nil
        self.weeksOfTheYear = type == .yearly ? weeksOfTheYear : nil
        self.daysOfTheYear = type == .yearly ? daysOfTheYear : nil
        self.setPositions = setPositions
        super.init()
    }

    open func copy(with zone: NSZone? = nil) -> Any {
        Self._parse(_rrule) ?? EKRecurrenceRule(recurrenceWith: frequency, interval: interval, end: recurrenceEnd)
    }

    open override func isEqual(_ object: Any?) -> Bool {
        (object as? EKRecurrenceRule)?._rrule == _rrule
    }

    open override var hash: Int { _rrule.hashValue }

    open override var description: String { "RRULE " + _rrule }

    // MARK: RRULE

    private static let frequencies = ["DAILY", "WEEKLY", "MONTHLY", "YEARLY"]

    private static func until(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        return formatter.string(from: date)
    }

    private static func date(_ text: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        for format in ["yyyyMMdd'T'HHmmss'Z'", "yyyyMMdd'T'HHmmss", "yyyyMMdd"] {
            formatter.dateFormat = format
            if let date = formatter.date(from: text) { return date }
        }
        return nil
    }

    /// The rule as an iCalendar `RRULE` value, e.g. `FREQ=WEEKLY;INTERVAL=2;BYDAY=MO,WE`.
    var _rrule: String {
        var parts = ["FREQ=" + Self.frequencies[frequency.rawValue]]
        if interval > 1 { parts.append("INTERVAL=\(interval)") }
        if let end = recurrenceEnd {
            if let date = end.endDate { parts.append("UNTIL=" + Self.until(date)) } else if end.occurrenceCount > 0 {
                parts.append("COUNT=\(end.occurrenceCount)")
            }
        }
        func list(_ name: String, _ numbers: [NSNumber]?) {
            guard let numbers, !numbers.isEmpty else { return }
            parts.append(name + "=" + numbers.map { String($0.intValue) }.joined(separator: ","))
        }
        if let days = daysOfTheWeek, !days.isEmpty { parts.append("BYDAY=" + days.map(\._rrule).joined(separator: ",")) }
        list("BYMONTHDAY", daysOfTheMonth)
        list("BYYEARDAY", daysOfTheYear)
        list("BYWEEKNO", weeksOfTheYear)
        list("BYMONTH", monthsOfTheYear)
        list("BYSETPOS", setPositions)
        if firstDayOfTheWeek >= 1 && firstDayOfTheWeek <= 7 {
            parts.append("WKST=" + EKRecurrenceDayOfWeek.codes[firstDayOfTheWeek - 1])
        }
        return parts.joined(separator: ";")
    }

    /// A rule from an `RRULE` value; nil when it has no frequency EventKit knows (secondly to hourly ones).
    static func _parse(_ rrule: String) -> EKRecurrenceRule? {
        var fields: [String: String] = [:]
        let text = rrule.hasPrefix("RRULE:") ? String(rrule.dropFirst(6)) : rrule
        for part in text.split(separator: ";") {
            let pair = part.split(separator: "=", maxSplits: 1)
            guard pair.count == 2 else { continue }
            fields[pair[0].uppercased()] = String(pair[1])
        }
        guard let name = fields["FREQ"]?.uppercased(), let index = frequencies.firstIndex(of: name),
              let frequency = EKRecurrenceFrequency(rawValue: index) else { return nil }
        func numbers(_ key: String) -> [NSNumber]? {
            guard let value = fields[key] else { return nil }
            let list = value.split(separator: ",").compactMap { Int($0) }.map { NSNumber(value: $0) }
            return list.isEmpty ? nil : list
        }
        var end: EKRecurrenceEnd?
        if let until = fields["UNTIL"], let date = date(until) {
            end = EKRecurrenceEnd(end: date)
        } else if let count = fields["COUNT"].flatMap({ Int($0) }), count > 0 {
            end = EKRecurrenceEnd(occurrenceCount: count)
        }
        let days = fields["BYDAY"].map { $0.split(separator: ",").compactMap(EKRecurrenceDayOfWeek.parse) }
        let rule = EKRecurrenceRule(
            recurrenceWith: frequency, interval: fields["INTERVAL"].flatMap { Int($0) } ?? 1,
            daysOfTheWeek: (days?.isEmpty ?? true) ? nil : days, daysOfTheMonth: numbers("BYMONTHDAY"),
            monthsOfTheYear: numbers("BYMONTH"), weeksOfTheYear: numbers("BYWEEKNO"), daysOfTheYear: numbers("BYYEARDAY"),
            setPositions: numbers("BYSETPOS"), end: end)
        if let start = fields["WKST"], let index = EKRecurrenceDayOfWeek.codes.firstIndex(of: start.uppercased()) {
            rule.firstDayOfTheWeek = index + 1
        }
        return rule
    }
}

// MARK: Virtual conferences

/// A link to join a virtual conference.
open class EKVirtualConferenceURLDescriptor: NSObject, @unchecked Sendable {
    open private(set) var title: String?
    open private(set) var url: URL

    public init(title: String?, url URL: URL) {
        self.title = title
        self.url = URL
        super.init()
    }
}

/// The identifier of a kind of virtual conference room.
public typealias EKVirtualConferenceRoomTypeIdentifier = String

/// A kind of room a conferencing service offers.
open class EKVirtualConferenceRoomTypeDescriptor: NSObject, @unchecked Sendable {
    open private(set) var title: String
    open private(set) var identifier: EKVirtualConferenceRoomTypeIdentifier

    public init(title: String, identifier: EKVirtualConferenceRoomTypeIdentifier) {
        self.title = title
        self.identifier = identifier
        super.init()
    }
}

/// A virtual conference: its links and details.
open class EKVirtualConferenceDescriptor: NSObject, @unchecked Sendable {
    open private(set) var title: String?
    open private(set) var urlDescriptors: [EKVirtualConferenceURLDescriptor]
    open private(set) var conferenceDetails: String?

    public init(title: String?, urlDescriptors URLDescriptors: [EKVirtualConferenceURLDescriptor], conferenceDetails: String?) {
        self.title = title
        urlDescriptors = URLDescriptors
        self.conferenceDetails = conferenceDetails
        super.init()
    }
}

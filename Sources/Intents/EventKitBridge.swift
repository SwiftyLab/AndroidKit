// Date ranges to and from EventKit's recurrence rules, for intents that schedule repeating events.

import EventKit

extension INDateComponentsRange {
    /// A range with no start or end that repeats as `recurrenceRule` does: its interval, its frequency and, for a
    /// weekly rule, its days of the week.
    public convenience init(ekRecurrenceRule recurrenceRule: EKRecurrenceRule) {
        let frequency: INRecurrenceFrequency
        switch recurrenceRule.frequency {
        case .daily: frequency = .daily
        case .weekly: frequency = .weekly
        case .monthly: frequency = .monthly
        case .yearly: frequency = .yearly
        }
        var days: INDayOfWeekOptions = []
        if recurrenceRule.frequency == .weekly {
            for day in recurrenceRule.daysOfTheWeek ?? [] {
                days.insert(INDayOfWeekOptions(weekday: day.dayOfTheWeek))
            }
        }
        self.init(
            start: nil, end: nil,
            recurrenceRule: INRecurrenceRule(interval: recurrenceRule.interval, frequency: frequency, weeklyRecurrenceDays: days)
        )
    }

    /// The range's recurrence as an EventKit rule, without an end; nil when it doesn't repeat, or repeats more often
    /// than daily (EventKit's rules are daily at most).
    public func ekRecurrenceRule() -> EKRecurrenceRule? {
        guard let rule = recurrenceRule else { return nil }
        let frequency: EKRecurrenceFrequency
        switch rule.frequency {
        case .daily: frequency = .daily
        case .weekly: frequency = .weekly
        case .monthly: frequency = .monthly
        case .yearly: frequency = .yearly
        case .unknown, .minute, .hourly: return nil
        }
        let days = rule.frequency == .weekly ? EKWeekday.allDays.filter { rule.weeklyRecurrenceDays.contains(INDayOfWeekOptions(weekday: $0)) } : []
        return EKRecurrenceRule(
            recurrenceWith: frequency, interval: max(rule.interval, 1),
            daysOfTheWeek: days.isEmpty ? nil : days.map { EKRecurrenceDayOfWeek($0) }, daysOfTheMonth: nil,
            monthsOfTheYear: nil, weeksOfTheYear: nil, daysOfTheYear: nil, setPositions: nil, end: nil
        )
    }
}

extension INDayOfWeekOptions {
    init(weekday: EKWeekday) {
        switch weekday {
        case .sunday: self = .sunday
        case .monday: self = .monday
        case .tuesday: self = .tuesday
        case .wednesday: self = .wednesday
        case .thursday: self = .thursday
        case .friday: self = .friday
        case .saturday: self = .saturday
        }
    }
}

extension EKWeekday {
    /// Sunday to Saturday.
    static let allDays: [EKWeekday] = [.sunday, .monday, .tuesday, .wednesday, .thursday, .friday, .saturday]
}

#if os(Android)
import Android
import CAndroidNDK
import Foundation
import UIKitPlatform

/// EventKit's queries and the rest of the calendar provider, through AndroidKit's Java helper (Android/java:
/// CalendarEventsBridge). Without the class every query is empty and every change fails.
extension JNISystemApps: CalendarEventQuerying {
    nonisolated(unsafe) private static var calendarBridge: JavaClass??

    private var calendarBridge: JavaClass? {
        if let loaded = Self.calendarBridge { return loaded }
        guard let jni = JNI.current() else { return nil }
        let cls = jni.loadAppClass("com.soumyamahunt.androidkit.CalendarEventsBridge", activity: context.activity)
        if cls == nil { log(.info, "No CalendarEventsBridge in the APK: no calendar queries") }
        Self.calendarBridge = .some(cls)
        return cls
    }

    /// Calls a static `(Activity, String...) -> String` helper of CalendarEventsBridge.
    private func calendarCall(_ method: String, _ arguments: [String]) -> String? {
        guard let bridge = calendarBridge, let jni = JNI.current() else { return nil }
        return jni.withLocalFrame { () -> String? in
            var args = [jvalue(object: context.activity)]
            for argument in arguments {
                guard let s = jni.string(argument) else { return nil }
                args.append(jvalue(object: s))
            }
            let signature = "(Landroid/app/Activity;" + String(repeating: "Ljava/lang/String;", count: arguments.count) + ")Ljava/lang/String;"
            guard let result = jni.callStatic(bridge, method, signature, args, returning: .object)?.l else { return nil }
            return jni.string(result)
        }
    }

    private static func records(_ text: String?) -> [CalendarEventRecord] {
        guard let text, let list = (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [[String: Any]] else { return [] }
        return list.compactMap(record)
    }

    private static func record(_ o: [String: Any]) -> CalendarEventRecord? {
        guard let id = o["id"] as? String else { return nil }
        func s(_ key: String) -> String? { (o[key] as? String).flatMap { $0.isEmpty ? nil : $0 } }
        func n(_ key: String) -> Int { (o[key] as? NSNumber)?.intValue ?? 0 }
        func ms(_ key: String) -> Double { ((o[key] as? NSNumber)?.doubleValue ?? 0) / 1000 }
        let attendees = (o["attendees"] as? [[String: Any]] ?? []).map { a in
            CalendarAttendee(name: (a["name"] as? String) ?? "", email: (a["email"] as? String) ?? "",
                             relationship: (a["relationship"] as? NSNumber)?.intValue ?? 0,
                             type: (a["type"] as? NSNumber)?.intValue ?? 0, status: (a["status"] as? NSNumber)?.intValue ?? 0)
        }
        let status = n("status")
        return CalendarEventRecord(
            identifier: id, calendarIdentifier: s("calendar") ?? "", title: (o["title"] as? String) ?? "",
            start: ms("start"), end: ms("end"), isAllDay: (o["allDay"] as? Bool) ?? false, timeZone: s("timeZone"),
            location: s("location"), notes: s("notes"), recurrenceRule: s("rrule"), availability: n("availability"),
            status: status < 0 ? nil : status, organizer: s("organizer"),
            alarmMinutes: (o["alarms"] as? [NSNumber] ?? []).map(\.intValue), attendees: attendees,
            externalIdentifier: s("uid"), originalIdentifier: s("original"))
    }

    private static func milliseconds(_ seconds: Double) -> String { String(Int64((seconds * 1000).rounded())) }

    private func identified(_ text: String?) -> Result<String, CalendarProviderError> {
        if let error = Self.providerError(text) { return .failure(error) }
        guard let id = text.flatMap(Self.object)?["id"] as? String else { return .failure(.failed("no identifier")) }
        return .success(id)
    }

    private func done(_ text: String?) -> Result<Void, CalendarProviderError> {
        Self.providerError(text).map { .failure($0) } ?? .success(())
    }

    public func events(from start: Double, to end: Double, calendarIdentifiers: [String]?) -> [CalendarEventRecord] {
        var request: [String: Any] = ["start": Int64((start * 1000).rounded()), "end": Int64((end * 1000).rounded())]
        if let calendarIdentifiers { request["calendars"] = calendarIdentifiers }
        return Self.records(calendarCall("events", [JNIDocuments.json(request)]))
    }

    public func event(identifier: String) -> CalendarEventRecord? {
        Self.records(calendarCall("event", [identifier])).first
    }

    public func events(externalIdentifier: String) -> [CalendarEventRecord] {
        Self.records(calendarCall("eventsWithUID", [externalIdentifier]))
    }

    public func setExtras(identifier: String, _ extras: CalendarEventExtras) -> Result<Void, CalendarProviderError> {
        let request: [String: Any] = ["rrule": extras.recurrenceRule ?? "", "availability": extras.availability,
                                      "alarms": extras.alarmMinutes]
        return done(calendarCall("setExtras", [identifier, JNIDocuments.json(request)]))
    }

    public func saveOccurrence(identifier: String, originalStart: Double, _ event: CalendarEventDraft) -> Result<String, CalendarProviderError> {
        identified(calendarCall("saveOccurrence", [identifier, Self.milliseconds(originalStart), JNIDocuments.json(Self.json(event))]))
    }

    public func removeOccurrence(identifier: String, originalStart: Double) -> Result<Void, CalendarProviderError> {
        done(calendarCall("removeOccurrence", [identifier, Self.milliseconds(originalStart)]))
    }

    public func addCalendar(title: String, color: UInt32) -> Result<String, CalendarProviderError> {
        identified(calendarCall("addCalendar", [JNIDocuments.json(["title": title, "color": Int64(color)] as [String: Any])]))
    }

    public func updateCalendar(identifier: String, title: String, color: UInt32) -> Result<Void, CalendarProviderError> {
        done(calendarCall("updateCalendar", [identifier, JNIDocuments.json(["title": title, "color": Int64(color)] as [String: Any])]))
    }

    public func removeCalendar(identifier: String) -> Result<Void, CalendarProviderError> {
        done(calendarCall("removeCalendar", [identifier]))
    }
}
#endif

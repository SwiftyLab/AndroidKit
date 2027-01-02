#if os(Android)
import Android
import CAndroidNDK
import Foundation
import UIKitPlatform

/// The mail and SMS composers, the contact picker, the calendar's editor and provider, and runtime permissions,
/// through AndroidKit's Java helper (Android/java: SystemAppsBridge). Results come back through
/// `DocumentsBridge.nativeResult`, so this needs the document helpers too; without either class, `forActivity`
/// returns nil and the frameworks treat these features as unavailable.
public final class JNISystemApps: SystemAppServices {
    let context: ActivityContext
    private let bridge: JavaClass
    nonisolated(unsafe) private static let cache = PerActivityCache<JNISystemApps?>()
    nonisolated(unsafe) private static var loaded: JavaClass?

    /// The services for an activity, made once per activity; nil without the Java helpers.
    public static func forActivity(_ activity: UnsafeMutablePointer<ANativeActivity>) -> JNISystemApps? {
        cache.service(for: activity) { JNISystemApps(activity: activity) }
    }

    init?(activity: UnsafeMutablePointer<ANativeActivity>) {
        // The documents service registers the native result callback both helpers report to.
        guard JNIDocuments.forActivity(activity) != nil, let object = activity.pointee.clazz, let jni = JNI.current() else { return nil }
        if Self.loaded == nil {
            guard let cls = jni.loadAppClass("com.soumyamahunt.androidkit.SystemAppsBridge", activity: object) else {
                log(.info, "No SystemAppsBridge in the APK: no mail or SMS composer, contact picker or calendar")
                return nil
            }
            Self.loaded = cls
        }
        guard let loaded = Self.loaded else { return nil }
        context = ActivityContext(activity: object)
        bridge = loaded
    }

    // MARK: Calls

    private static let activityJSON = "(Landroid/app/Activity;Ljava/lang/String;)"
    private static let activityTokenJSON = "(Landroid/app/Activity;JLjava/lang/String;)Z"

    private func flag(_ method: String) -> Bool {
        guard let jni = JNI.current() else { return false }
        return jni.callStatic(bridge, method, "(Landroid/app/Activity;)Z", [jvalue(object: context.activity)], returning: .boolean)?.z == 1
    }

    /// Calls a static `(Activity, long, String) -> boolean` helper with a request's JSON.
    private func start(_ method: String, _ request: Any, completion: @escaping (Int32, String) -> Void) -> Bool {
        guard let jni = JNI.current() else { return false }
        let token = JNIDocuments.token(completion)
        let started = jni.withLocalFrame { () -> Bool? in
            guard let text = jni.string(JNIDocuments.json(request)) else { return false }
            return jni.callStatic(bridge, method, Self.activityTokenJSON,
                                  [jvalue(object: context.activity), jvalue(long: token), jvalue(object: text)], returning: .boolean)?.z == 1
        } ?? false
        if !started { JNIDocuments.pending[token] = nil }
        return started
    }

    /// Calls a static helper that takes the activity and strings and returns a string.
    private func text(_ method: String, _ arguments: [String]) -> String? {
        guard let jni = JNI.current() else { return nil }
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

    static func object(_ text: String) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any]
    }

    static func providerError(_ text: String?) -> CalendarProviderError? {
        guard let text else { return .failed("no calendar helper") }
        guard !text.isEmpty, let error = object(text)?["error"] as? String else { return nil }
        switch error {
        case "notAuthorized": return .notAuthorized
        case "noCalendar": return .noCalendar
        case "noSuchEvent": return .noSuchEvent
        default: return .failed(error)
        }
    }

    static func json(_ event: CalendarEventDraft) -> [String: Any] {
        ["title": event.title, "start": Int64((event.start * 1000).rounded()), "end": Int64((event.end * 1000).rounded()),
         "allDay": event.isAllDay, "timeZone": event.timeZone ?? "", "location": event.location ?? "", "notes": event.notes ?? "",
         "url": event.url ?? "", "calendar": event.calendarIdentifier ?? ""]
    }

    // MARK: Mail and messages

    public var canComposeMail: Bool { flag("canComposeMail") }
    public var canComposeTextMessage: Bool { flag("canComposeMessage") }

    public func composeMail(_ draft: MailDraft, completion: @escaping () -> Void) -> Bool {
        let attachments = draft.attachments.map { ["path": $0.path, "mime": $0.mimeType, "name": $0.fileName] }
        return start("composeMail", ["to": draft.to, "cc": draft.cc, "bcc": draft.bcc, "subject": draft.subject, "body": draft.body,
                                     "html": draft.isHTML, "attachments": attachments]) { _, _ in completion() }
    }

    public func composeTextMessage(_ draft: TextMessageDraft, completion: @escaping () -> Void) -> Bool {
        start("composeMessage", ["recipients": draft.recipients, "body": draft.body]) { _, _ in completion() }
    }

    // MARK: Permissions

    public func permissionState(_ permissions: [String]) -> RuntimePermissionState {
        guard let jni = JNI.current() else { return .notDetermined }
        let state = jni.withLocalFrame { () -> Int32? in
            guard let list = jni.string(JNIDocuments.json(permissions)) else { return nil }
            return jni.callStatic(bridge, "permissionState", Self.activityJSON + "I", [jvalue(object: context.activity), jvalue(object: list)],
                                  returning: .int)?.i
        }
        switch state {
        case 2: return .granted
        case 1: return .denied
        default: return .notDetermined
        }
    }

    public func requestPermissions(_ permissions: [String], completion: @escaping (Bool) -> Void) -> Bool {
        start("requestPermissions", permissions) { _, payload in completion(payload == "true") }
    }

    // MARK: Contacts

    public func pickContact(completion: @escaping (PickedContact?) -> Void) -> Bool {
        guard let jni = JNI.current() else { return false }
        let token = JNIDocuments.token { status, payload in
            completion(status == 0 ? Self.object(payload).flatMap(Self.contact) : nil)
        }
        let started = jni.callStatic(bridge, "pickContact", "(Landroid/app/Activity;J)Z", [jvalue(object: context.activity), jvalue(long: token)],
                                     returning: .boolean)?.z == 1
        if !started { JNIDocuments.pending[token] = nil }
        return started
    }

    public func editContact(_ contact: PickedContact, mode: ContactEditMode, completion: @escaping (ContactEditOutcome) -> Void) -> Bool {
        func labeled(_ values: [LabeledContactValue<String>]) -> [[String: Any]] {
            values.map { ["label": $0.label ?? "", "value": $0.value] }
        }
        let postal = contact.postalAddresses.map { item -> [String: Any] in
            let a = item.value
            return ["label": item.label ?? "", "value": ["street": a.street, "subLocality": a.subLocality, "city": a.city, "state": a.state,
                                                         "postalCode": a.postalCode, "country": a.country]]
        }
        let request: [String: Any] = [
            "mode": mode.rawValue, "identifier": contact.identifier, "namePrefix": contact.namePrefix, "givenName": contact.givenName,
            "middleName": contact.middleName, "familyName": contact.familyName, "nameSuffix": contact.nameSuffix,
            "nickname": contact.nickname, "organizationName": contact.organizationName, "departmentName": contact.departmentName,
            "jobTitle": contact.jobTitle, "phoneNumbers": labeled(contact.phoneNumbers), "emailAddresses": labeled(contact.emailAddresses),
            "urlAddresses": labeled(contact.urlAddresses), "postalAddresses": postal,
        ]
        return start("editContact", request) { status, payload in
            guard status == 0 else { return completion(.cancelled) }
            completion(.saved(payload == "?" ? nil : Self.object(payload).flatMap(Self.contact)))
        }
    }

    static func contact(_ o: [String: Any]) -> PickedContact? {
        guard let identifier = o["identifier"] as? String else { return nil }
        func s(_ key: String) -> String { (o[key] as? String) ?? "" }
        func labeled(_ key: String) -> [LabeledContactValue<String>] {
            ((o[key] as? [[String: Any]]) ?? []).compactMap { item in
                (item["value"] as? String).map { LabeledContactValue(label: item["label"] as? String, value: $0) }
            }
        }
        let postal = ((o["postalAddresses"] as? [[String: Any]]) ?? []).compactMap { item -> LabeledContactValue<ContactPostalAddress>? in
            guard let a = item["value"] as? [String: Any] else { return nil }
            func f(_ key: String) -> String { (a[key] as? String) ?? "" }
            return LabeledContactValue(label: item["label"] as? String,
                                       value: ContactPostalAddress(street: f("street"), subLocality: f("subLocality"), city: f("city"),
                                                                   state: f("state"), postalCode: f("postalCode"), country: f("country")))
        }
        return PickedContact(identifier: identifier, displayName: s("displayName"), namePrefix: s("namePrefix"), givenName: s("givenName"),
                             middleName: s("middleName"), familyName: s("familyName"), nameSuffix: s("nameSuffix"), nickname: s("nickname"),
                             organizationName: s("organizationName"), departmentName: s("departmentName"), jobTitle: s("jobTitle"),
                             phoneNumbers: labeled("phoneNumbers"), emailAddresses: labeled("emailAddresses"), postalAddresses: postal,
                             urlAddresses: labeled("urlAddresses"), hasDetails: (o["hasDetails"] as? Bool) ?? false)
    }

    // MARK: Calendar

    public func calendars() -> [CalendarInfo] {
        Self.calendars(json: text("calendars", []))
    }

    static func calendars(json text: String?) -> [CalendarInfo] {
        guard let text,
              let list = (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [[String: Any]] else { return [] }
        return list.compactMap { o in
            guard let id = o["id"] as? String else { return nil }
            let color = (o["color"] as? NSNumber)?.int64Value ?? 0xFF3F_51B5
            return CalendarInfo(identifier: id, title: (o["title"] as? String) ?? "", accountName: (o["account"] as? String) ?? "",
                                color: UInt32(truncatingIfNeeded: color), allowsModifications: (o["writable"] as? Bool) ?? false,
                                isPrimary: (o["primary"] as? Bool) ?? false, accountType: (o["accountType"] as? String) ?? "",
                                ownerAccount: (o["owner"] as? String) ?? "")
        }
    }

    public func insertEvent(_ event: CalendarEventDraft) -> Result<String, CalendarProviderError> {
        let result = text("insertEvent", [JNIDocuments.json(Self.json(event))])
        if let error = Self.providerError(result) { return .failure(error) }
        guard let id = result.flatMap(Self.object)?["id"] as? String else { return .failure(.failed("no event identifier")) }
        return .success(id)
    }

    public func updateEvent(identifier: String, _ event: CalendarEventDraft) -> Result<Void, CalendarProviderError> {
        Self.providerError(text("updateEvent", [identifier, JNIDocuments.json(Self.json(event))])).map { .failure($0) } ?? .success(())
    }

    public func removeEvent(identifier: String) -> Result<Void, CalendarProviderError> {
        Self.providerError(text("removeEvent", [identifier])).map { .failure($0) } ?? .success(())
    }

    public func editEvent(_ event: CalendarEventDraft, completion: @escaping (CalendarEditOutcome) -> Void) -> Bool {
        start("editEvent", Self.json(event)) { _, payload in
            switch payload {
            case "?": completion(.unknown)
            case "": completion(.cancelled)
            default: completion(.saved(identifier: payload))
            }
        }
    }
}
#endif

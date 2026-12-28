#if os(Android)
import Android
import CAndroidNDK
import Foundation
import UIKitPlatform

/// The contacts provider, through AndroidKit's Java helper (Android/java: ContactsBridge). Every call runs on the
/// calling thread. Without the class, `forActivity` returns nil and Contacts' store reads nothing.
public final class JNIContacts: ContactsProviderServices, @unchecked Sendable {
    private let context: ActivityContext
    private let bridge: JavaClass
    nonisolated(unsafe) private static let cache = PerActivityCache<JNIContacts?>()
    nonisolated(unsafe) private static var loaded: JavaClass?

    /// The provider for an activity, made once per activity; nil without the Java helper.
    public static func forActivity(_ activity: UnsafeMutablePointer<ANativeActivity>) -> JNIContacts? {
        cache.service(for: activity) { JNIContacts(activity: activity) }
    }

    init?(activity: UnsafeMutablePointer<ANativeActivity>) {
        guard let object = activity.pointee.clazz, let jni = JNI.current() else { return nil }
        if Self.loaded == nil {
            guard let cls = jni.loadAppClass("com.soumyamahunt.androidkit.ContactsBridge", activity: object) else {
                log(.info, "No ContactsBridge in the APK: no contacts provider")
                return nil
            }
            Self.loaded = cls
        }
        guard let loaded = Self.loaded else { return nil }
        context = ActivityContext(activity: object)
        bridge = loaded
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

    private static func json(_ value: Any) -> String {
        (try? JSONSerialization.data(withJSONObject: value)).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
    }

    /// The parsed answer, or its error.
    private func call(_ method: String, _ arguments: [String]) -> Result<Any, ContactsProviderError> {
        guard let text = text(method, arguments) else { return .failure(.failed("ContactsBridge.\(method) failed")) }
        guard let value = try? JSONSerialization.jsonObject(with: Data(text.utf8)) else { return .failure(.failed("Unreadable answer")) }
        if let error = (value as? [String: Any])?["error"] as? String {
            if error == "notAuthorized" { return .failure(.notAuthorized) }
            if error.hasPrefix("noSuchRecord:") { return .failure(.noSuchRecord(String(error.dropFirst("noSuchRecord:".count)))) }
            return .failure(.failed(error))
        }
        return .success(value)
    }

    // MARK: Records to and from JSON

    static func record(_ o: [String: Any]) -> ContactRecord {
        func s(_ key: String) -> String { (o[key] as? String) ?? "" }
        func labeled(_ key: String) -> [LabeledContactValue<String>] {
            ((o[key] as? [[String: Any]]) ?? []).compactMap { item in
                (item["value"] as? String).map { LabeledContactValue(label: item["label"] as? String, value: $0) }
            }
        }
        func bytes(_ key: String) -> [UInt8]? { (o[key] as? String).flatMap { Data(base64Encoded: $0) }.map { [UInt8]($0) } }
        let postal = ((o["postalAddresses"] as? [[String: Any]]) ?? []).compactMap { item -> LabeledContactValue<ContactPostalAddress>? in
            guard let a = item["value"] as? [String: Any] else { return nil }
            func f(_ key: String) -> String { (a[key] as? String) ?? "" }
            return LabeledContactValue(label: item["label"] as? String,
                                       value: ContactPostalAddress(street: f("street"), subLocality: f("subLocality"), city: f("city"),
                                                                   state: f("state"), postalCode: f("postalCode"), country: f("country")))
        }
        let messages = ((o["instantMessageAddresses"] as? [[String: Any]]) ?? []).compactMap { item -> LabeledContactValue<ContactInstantMessage>? in
            guard let a = item["value"] as? [String: Any] else { return nil }
            return LabeledContactValue(label: item["label"] as? String,
                                       value: ContactInstantMessage(username: (a["username"] as? String) ?? "", service: (a["service"] as? String) ?? ""))
        }
        return ContactRecord(
            identifier: s("identifier"), displayName: s("displayName"), namePrefix: s("namePrefix"), givenName: s("givenName"),
            middleName: s("middleName"), familyName: s("familyName"), nameSuffix: s("nameSuffix"), previousFamilyName: s("previousFamilyName"),
            nickname: s("nickname"), phoneticGivenName: s("phoneticGivenName"), phoneticMiddleName: s("phoneticMiddleName"),
            phoneticFamilyName: s("phoneticFamilyName"), organizationName: s("organizationName"),
            phoneticOrganizationName: s("phoneticOrganizationName"), departmentName: s("departmentName"), jobTitle: s("jobTitle"),
            note: s("note"), phoneNumbers: labeled("phoneNumbers"), emailAddresses: labeled("emailAddresses"), postalAddresses: postal,
            urlAddresses: labeled("urlAddresses"), instantMessageAddresses: messages, relations: labeled("relations"),
            birthday: (o["birthday"] as? String).flatMap { $0.isEmpty ? nil : $0 }, dates: labeled("dates"), imageData: bytes("imageData"),
            thumbnailImageData: bytes("thumbnailImageData"), hasImage: (o["hasImage"] as? Bool) ?? false,
            containerIdentifier: (o["containerIdentifier"] as? String) ?? "local", groupIdentifiers: (o["groupIdentifiers"] as? [String]) ?? [])
    }

    static func json(_ r: ContactRecord) -> [String: Any] {
        func labeled(_ list: [LabeledContactValue<String>]) -> [[String: Any]] {
            list.map { item in item.label.map { ["label": $0, "value": item.value] } ?? ["value": item.value] }
        }
        var o: [String: Any] = [
            "identifier": r.identifier, "namePrefix": r.namePrefix, "givenName": r.givenName, "middleName": r.middleName,
            "familyName": r.familyName, "nameSuffix": r.nameSuffix, "previousFamilyName": r.previousFamilyName, "nickname": r.nickname,
            "phoneticGivenName": r.phoneticGivenName, "phoneticMiddleName": r.phoneticMiddleName, "phoneticFamilyName": r.phoneticFamilyName,
            "organizationName": r.organizationName, "phoneticOrganizationName": r.phoneticOrganizationName,
            "departmentName": r.departmentName, "jobTitle": r.jobTitle, "note": r.note, "hasImage": r.hasImage,
            "phoneNumbers": labeled(r.phoneNumbers), "emailAddresses": labeled(r.emailAddresses), "urlAddresses": labeled(r.urlAddresses),
            "relations": labeled(r.relations), "dates": labeled(r.dates),
            "postalAddresses": r.postalAddresses.map { item -> [String: Any] in
                let a = item.value
                var o: [String: Any] = ["value": ["street": a.street, "subLocality": a.subLocality, "city": a.city, "state": a.state,
                                                  "postalCode": a.postalCode, "country": a.country]]
                if let label = item.label { o["label"] = label }
                return o
            },
            "instantMessageAddresses": r.instantMessageAddresses.map { item -> [String: Any] in
                var o: [String: Any] = ["value": ["username": item.value.username, "service": item.value.service]]
                if let label = item.label { o["label"] = label }
                return o
            },
        ]
        if let birthday = r.birthday { o["birthday"] = birthday }
        if let image = r.imageData { o["imageData"] = Data(image).base64EncodedString() }
        return o
    }

    // MARK: ContactsProviderServices

    public func contacts(matching query: ContactQuery) -> Result<[ContactRecord], ContactsProviderError> {
        var q: [String: Any] = ["images": query.includeImages]
        if let ids = query.identifiers { q["identifiers"] = ids }
        if let name = query.name { q["name"] = name }
        if let phone = query.phoneNumber { q["phone"] = phone }
        if let email = query.emailAddress { q["email"] = email }
        if let group = query.groupIdentifier { q["group"] = group }
        if let container = query.containerIdentifier { q["container"] = container }
        return call("contacts", [Self.json(q)]).map(Self.records)
    }

    static func records(_ value: Any) -> [ContactRecord] {
        ((value as? [[String: Any]]) ?? []).map(record)
    }

    public func groups() -> Result<[ContactGroupRecord], ContactsProviderError> {
        call("groups", []).map(Self.groups)
    }

    static func groups(_ value: Any) -> [ContactGroupRecord] {
        ((value as? [[String: Any]]) ?? []).compactMap { o in
            guard let id = o["id"] as? String else { return nil }
            return ContactGroupRecord(identifier: id, name: (o["name"] as? String) ?? "", containerIdentifier: (o["container"] as? String) ?? "local")
        }
    }

    public func containers() -> Result<[ContactContainerRecord], ContactsProviderError> {
        call("containers", []).map(Self.containers)
    }

    static func containers(_ value: Any) -> [ContactContainerRecord] {
        ((value as? [[String: Any]]) ?? []).compactMap { o in
            guard let id = o["id"] as? String else { return nil }
            let kind: ContactContainerRecord.Kind
            switch o["type"] as? String {
            case "local": kind = .local
            case "exchange": kind = .exchange
            case "cardDAV": kind = .cardDAV
            default: kind = .other
            }
            return ContactContainerRecord(identifier: id, name: (o["name"] as? String) ?? "", kind: kind)
        }
    }

    public func defaultContainerIdentifier() -> String {
        guard case .success(let all) = containers() else { return "local" }
        // The first account that syncs, else the device's contacts.
        return all.first(where: { $0.kind == .cardDAV })?.identifier ?? "local"
    }

    public func save(_ changes: [ContactChange]) -> Result<[String: String], ContactsProviderError> {
        let list: [[String: Any]] = changes.map { change in
            switch change {
            case let .addContact(record, temporary, container):
                var o: [String: Any] = ["op": "addContact", "contact": Self.json(record), "temporary": temporary]
                if let container { o["container"] = container }
                return o
            case .updateContact(let record): return ["op": "updateContact", "contact": Self.json(record)]
            case .deleteContact(let id): return ["op": "deleteContact", "id": id]
            case let .addGroup(name, temporary, container):
                var o: [String: Any] = ["op": "addGroup", "name": name, "temporary": temporary]
                if let container { o["container"] = container }
                return o
            case let .updateGroup(id, name): return ["op": "updateGroup", "id": id, "name": name]
            case .deleteGroup(let id): return ["op": "deleteGroup", "id": id]
            case let .addMember(contact, group): return ["op": "addMember", "contact": contact, "group": group]
            case let .removeMember(contact, group): return ["op": "removeMember", "contact": contact, "group": group]
            }
        }
        return call("save", [Self.json(list)]).map(Self.savedIdentifiers)
    }

    static func savedIdentifiers(_ value: Any) -> [String: String] {
        ((value as? [String: Any])?["ids"] as? [String: String]) ?? [:]
    }

    public func changeStamp() -> String? {
        text("changeStamp", []).flatMap { $0.isEmpty ? nil : $0 }
    }
}
#endif

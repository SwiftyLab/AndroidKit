#if os(Android)
import Foundation
import NDKPlatform
#if DEBUG && EMULATOR_COVERAGE
@testable import Security
#else
import Security
#endif
import UIKitPlatform

@MainActor
func testActivityStorage() async throws {
    try testIdentityImport()
    guard let platform = Platforms.current as? NDKPlatform,
          let apps = platform.systemApps,
          let provider = platform.contactsProvider,
          let events = apps as? any CalendarEventQuerying,
          let site = platform.webViews as? any WebSiteDataService,
          let notifications = platform.userNotifications,
          let local = platform.localNotifications,
          let calls = platform.callState else { throw CheckFailure(module: "Activity providers") }

    // Exercise provider denials only when the installed test app has no grants.
    if apps.permissionState([RuntimePermission.readContacts]) != .granted {
        func denied<T>(_ result: Result<T, ContactsProviderError>) -> Bool {
            if case .failure(.notAuthorized) = result { return true }
            return false
        }
        try check("Contacts permission", denied(provider.contacts(matching: ContactQuery(identifiers: ["fixture"])))
                  && denied(provider.groups()) && denied(provider.containers())
                  && denied(provider.save([.addGroup(name: "Art", temporaryIdentifier: "art", containerIdentifier: nil)])))
        try check("Contacts fallback", provider.changeStamp() == nil && provider.defaultContainerIdentifier() == "local")
    }
    if apps.permissionState([RuntimePermission.readCalendar]) != .granted {
        try check("Calendar permission", apps.calendars().isEmpty
                  && events.events(from: 0, to: 60, calendarIdentifiers: ["fixture"]).isEmpty
                  && events.event(identifier: "fixture") == nil && events.events(externalIdentifier: "fixture").isEmpty)
    }

    if apps.permissionState([RuntimePermission.readCalendar]) != .granted,
       apps.permissionState([RuntimePermission.writeCalendar]) != .granted {
        func rejected<T>(_ result: Result<T, CalendarProviderError>) -> Bool {
            if case .failure(.notAuthorized) = result { return true }
            return false
        }
        let id = "fixture"
        let draft = CalendarEventDraft(title: "Workshop", start: 0, end: 60)
        try check("Event writes denied", rejected(apps.insertEvent(draft))
                  && rejected(apps.updateEvent(identifier: id, draft)) && rejected(apps.removeEvent(identifier: id)))
        try check("Occurrence writes denied", rejected(events.setExtras(identifier: id, .init()))
                  && rejected(events.saveOccurrence(identifier: id, originalStart: 0, draft))
                  && rejected(events.removeOccurrence(identifier: id, originalStart: 0)))
        try check("Calendar writes denied", rejected(events.addCalendar(title: "Fixture", color: 0))
                  && rejected(events.updateCalendar(identifier: id, title: "Fixture", color: 0))
                  && rejected(events.removeCalendar(identifier: id)))
    }
    if apps.permissionState(["android.permission.ACCESS_FINE_LOCATION"]) != .granted,
       apps.permissionState(["android.permission.ACCESS_COARSE_LOCATION"]) != .granted,
       let location = platform.locationService, let regions = platform.regionMonitoringService {
        let updates = location.startUpdates(quality: .balanced, distanceFilter: 0, onLocation: { _ in }, onError: { _ in })
        updates?.stop()
        try check("Location updates denied", updates == nil)
        let failed = await withCheckedContinuation { continuation in
            location.requestLocation(quality: .balanced) { result in
                if case .failure = result { continuation.resume(returning: true) }
                else { continuation.resume(returning: false) }
            }
        }
        try check("Location request denied", failed)
        var crossings: [RegionEvent] = []
        let monitoring = regions.startMonitoring(identifier: "fixture", latitude: 0, longitude: 0, radius: 100) {
            crossings.append($0)
        }
        defer { regions.stopMonitoring(identifier: "fixture") }
        try check("Region monitoring denied", !monitoring)
        try check("Region broadcasts queued", apps.permissionState(["test.permission.REGION_EVENTS"]) == .granted)
        for _ in 0..<200 where crossings.count < 2 { try await Task.sleep(for: .milliseconds(10)) }
        try check("Queued region crossings", crossings == [.entered(identifier: "fixture"), .exited(identifier: "fixture")])
    }

    // The cookie jar belongs to the emulator test APK and the host is never loaded.
    let origin = "https://fixtures.invalid"
    let original = site.acceptsCookies
    site.acceptsCookies = true
    defer {
        site.setCookie("visit=; Max-Age=0; Path=/", for: origin)
        site.removeWebStorage(origin: origin)
        site.acceptsCookies = original
    }
    site.setCookie("visit=sample; Path=/", for: origin)
    try check("Web cookie", site.acceptsCookies && site.cookies(for: origin)?.contains("visit=sample") == true)

    let status = notifications.authorizationStatus
    let enabled = local.areNotificationsEnabled
    try check("Notification settings", (0...2).contains(status) && (status != 2 || enabled))
    let delivered = try JSONSerialization.jsonObject(with: Data(notifications.deliveredNotifications().utf8))
    try check("Delivery history", delivered is [Any])
    notifications.removeDelivered(identifiers: ["fixture-notification"])
    let call = calls.currentCallState()
    if let token = calls.addObserver({ _ in }) { calls.removeObserver(token) }
    try check("Call status", call == nil || (0...2).contains(call?.rawValue ?? -1))
    let torch = platform.captureServices?.setTorch(camera: "no-such-camera", on: false, level: 0)
    try check("Missing torch", torch == false)
    let empty = platform.textServices?.checkSpelling([], language: "en-US", suggestionLimit: 1)
    try check("Empty spelling request", empty?.isEmpty == true)
}

@MainActor
func testDirectoryProviders() throws {
    guard let apps = (Platforms.current as? NDKPlatform)?.systemApps,
          apps.permissionState(["test.permission.BEGIN_DIRECTORY"]) == .granted else {
        throw CheckFailure(module: "Directory fixture")
    }
    defer { _ = apps.permissionState(["test.permission.END_DIRECTORY"]) }
    try testCalendarProvider()
    try testContactProvider()
    try testMediaProvider()
}

@MainActor
private func testMediaProvider() throws {
    guard let media = (Platforms.current as? NDKPlatform)?.mediaServices,
          media.permission(.photoLibrary) == .granted else { throw CheckFailure(module: "Media provider") }
    let assets = media.libraryAssets(images: true, videos: true)
    guard assets.count == 2, let clip = assets.first, let photo = assets.last else {
        throw CheckFailure(module: "Media assets")
    }
    try check("Library sort and dates", clip.isVideo && clip.creationDate == 304.5 && clip.duration == 1.25
              && !photo.isVideo && photo.creationDate == 300 && photo.modificationDate == 301)
    try check("Library orientation and album", photo.pixelWidth == 32 && photo.pixelHeight == 24
              && photo.isFavorite && photo.fileSize == 912 && photo.albumName == "Art"
              && clip.albumIdentifier == "5" && clip.name == "Demo.mp4" && clip.mimeType == "video/mp4")
}

@MainActor
private func testContactProvider() throws {
    guard let contacts = (Platforms.current as? NDKPlatform)?.contactsProvider else { throw CheckFailure(module: "Contact provider") }
    let containers = try contacts.containers().get()
    let container = contacts.defaultContainerIdentifier()
    try check("Contact containers", containers.map(\.kind) == [.local, .exchange, .cardDAV]
              && containers.last?.identifier == container && containers.last?.name == "Classes")
    let groups = try contacts.groups().get()
    let records = try contacts.contacts(matching: ContactQuery(identifiers: ["pat", "unknown"])).get()
    let missing = try contacts.contacts(matching: ContactQuery(identifiers: ["unknown"])).get()
    try check("Contact lookup", records.count == 1 && missing.isEmpty && records.first?.displayName == "Pat"
              && records.first?.emailAddresses.first?.value == "pat@example.invalid"
              && records.first?.phoneNumbers.first?.value == "5550102")
    try check("Contact membership", groups == [.init(identifier: "12", name: "Art", containerIdentifier: container)]
              && records.first?.groupIdentifiers == ["12"] && records.first?.containerIdentifier == container
              && contacts.changeStamp() == "3100:1")

    let saved = try contacts.save([.addGroup(name: "Design", temporaryIdentifier: "new", containerIdentifier: container)]).get()
    guard let id = saved["new"] else { throw CheckFailure(module: "Contact group identifier") }
    let added = try contacts.groups().get()
    try check("Contact group insert", id == "13" && added.last == .init(identifier: id, name: "Design", containerIdentifier: container))
    _ = try contacts.save([.updateGroup(identifier: id, name: "Print")]).get()
    let renamed = try contacts.groups().get()
    _ = try contacts.save([.deleteGroup(identifier: id)]).get()
    let remaining = try contacts.groups().get()
    try check("Contact group changes", renamed.last?.name == "Print" && remaining == groups)
}

@MainActor
private func testCalendarProvider() throws {
    guard let platform = Platforms.current as? NDKPlatform, let apps = platform.systemApps,
          let provider = apps as? any CalendarEventQuerying else { throw CheckFailure(module: "Calendar provider") }
    let calendars = apps.calendars()
    try check("Calendar metadata", calendars.count == 1 && calendars.first?.identifier == "7"
              && calendars.first?.color == 0xff336688 && calendars.first?.isPrimary == true)
    guard let event = provider.event(identifier: "24") else { throw CheckFailure(module: "Calendar event") }
    try check("Calendar cursor", event.title == "Drawing" && event.location == "Studio" && event.notes == nil
              && event.start == 1.5 && event.end == 3601.5 && event.recurrenceRule == "FREQ=WEEKLY"
              && event.alarmMinutes == [15, 45] && event.attendees.first?.email == "pat@example.invalid")
    try check("Calendar occurrence filter", provider.events(externalIdentifier: "class-24") == [event]
              && provider.events(from: 0, to: 4000, calendarIdentifiers: ["7"]) == [event]
              && provider.events(from: 0, to: 4000, calendarIdentifiers: ["8"]).isEmpty)

    let draft = CalendarEventDraft(title: "Print", start: 100.25, end: 150.75, timeZone: "UTC",
                                   location: "Lab", notes: "Bring paper", calendarIdentifier: "7")
    let id = try apps.insertEvent(draft).get()
    let added = provider.event(identifier: id)
    try check("Event insert", id == "25" && added?.start == draft.start && added?.end == draft.end
              && added?.location == draft.location && added?.notes == draft.notes && added?.title == draft.title)
    let revised = CalendarEventDraft(title: "Exhibition", start: 200, end: 300, isAllDay: true, timeZone: "UTC")
    try apps.updateEvent(identifier: id, revised).get()
    let updated = provider.event(identifier: id)
    try check("All day event update", updated?.isAllDay == true && updated?.title == revised.title
              && updated?.timeZone == "UTC" && updated.map { $0.end - $0.start } == 86400)
    try apps.removeEvent(identifier: id).get()
    guard case .failure(.noSuchEvent) = apps.removeEvent(identifier: id),
          case .failure(.noSuchEvent) = apps.updateEvent(identifier: id, draft) else {
        throw CheckFailure(module: "Missing event result")
    }
    try check("Event deletion", provider.event(identifier: id) == nil)

    let local = try provider.addCalendar(title: "Practice", color: 0xff123456).get()
    try check("Local calendar insert", local == "9" && apps.calendars().last?.title == "Practice")
    try provider.updateCalendar(identifier: local, title: "Studio", color: 0xff778899).get()
    let changed = apps.calendars().last
    try provider.removeCalendar(identifier: local).get()
    try check("Local calendar changes", changed?.title == "Studio" && changed?.color == 0xff778899
              && apps.calendars() == calendars)
}

#if DEBUG && EMULATOR_COVERAGE
// Keep the importer's list type until it reaches the Security array adapter.
// Passing an NSArray directly takes Swift's eager [Any] conversion.
private struct ImportedPolicies: _ObjectiveCBridgeable {
    let list: NSArray

    func _bridgeToObjectiveC() -> NSArray { list }
    static func _forceBridgeFromObjectiveC(_ source: NSArray, result: inout Self?) {
        result = Self(list: source)
    }
    static func _conditionallyBridgeFromObjectiveC(_ source: NSArray, result: inout Self?) -> Bool {
        result = Self(list: source)
        return true
    }
    static func _unconditionallyBridgeFromObjectiveC(_ source: NSArray?) -> Self {
        Self(list: source ?? [])
    }
}

private func testImportedPolicies(_ chain: [SecCertificate]) throws {
    let policies = [SecPolicyCreateBasicX509(), SecPolicyCreateSSL(true, "localhost")]
    let imported = ImportedPolicies(list: policies as NSArray)
    let rules = Security.elements(of: imported)
    var created: SecTrust?
    guard SecTrustCreateWithCertificates(chain, rules, &created) == errSecSuccess, let trust = created else {
        throw CheckFailure(module: "Trust from imported policies")
    }
    var copied: Security.CFArray?
    try check("Imported policy order", SecTrustCopyPolicies(trust, &copied) == errSecSuccess
              && copied as? [SecPolicy] == policies && SecTrustGetCertificateCount(trust) == chain.count)
}
#endif

private func testIdentityImport() throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("identity.bin")
    defer { try? FileManager.default.removeItem(at: url) }
    let bytes = try Data(contentsOf: url)
    guard let split = bytes.firstIndex(of: 10) else { throw CheckFailure(module: "Identity fixture") }
    let passphrase = String(decoding: bytes[..<split], as: UTF8.self)
    let archive = Data(bytes.dropFirst(split + 1)) as NSData
    var items: Security.CFArray?
    let rejected = SecPKCS12Import(archive, [kSecImportExportPassphrase: "wrong"], &items)
    try check("Rejected identity password", rejected == errSecAuthFailed && items == nil)
    let result = SecPKCS12Import(archive, [kSecImportExportPassphrase: passphrase], &items)
    guard result == errSecSuccess, items?.count == 1, let entry = items?.first as? [AnyHashable: Any],
          let identity = entry[kSecImportItemIdentity] as? SecIdentity,
          let chain = entry[kSecImportItemCertChain] as? [SecCertificate],
          let trust = entry[kSecImportItemTrust] as? SecTrust else {
        throw CheckFailure(module: "Import identity (\(result))")
    }
    var leaf: SecCertificate?
    var key: SecKey?
    try check("PKCS12 identity and chain", entry[kSecImportItemLabel] as? String == "server" && chain.count == 1
              && SecIdentityCopyCertificate(identity, &leaf) == errSecSuccess && leaf == chain.first
              && SecIdentityCopyPrivateKey(identity, &key) == errSecSuccess && key != nil
              && SecTrustGetCertificateCount(trust) == 1)
    #if DEBUG && EMULATOR_COVERAGE
    try testImportedPolicies(chain)
    #endif
    let label = "Loopback identity"
    let lookup: Security.CFDictionary = [kSecClass: kSecClassIdentity, kSecAttrLabel: label]
    let request: Security.CFDictionary = [kSecClass: kSecClassIdentity, kSecValueRef: identity,
                                          kSecAttrLabel: label, kSecReturnRef: true]
    var stored: Security.CFTypeRef?
    try check("Insert identity", SecItemCopyMatching(lookup, nil) == errSecItemNotFound
              && SecItemAdd(request, &stored) == errSecSuccess && stored as? SecIdentity == identity)
    defer { _ = SecItemDelete(lookup) }
    try check("Duplicate identity", SecItemAdd(request, nil) == errSecDuplicateItem)
    let match: Security.CFDictionary = [kSecClass: kSecClassIdentity, kSecAttrLabel: label,
                                        kSecAttrKeyClass: kSecAttrKeyClassPrivate, kSecReturnRef: true]
    var found: Security.CFTypeRef?
    try check("Find imported identity", SecItemCopyMatching(match, &found) == errSecSuccess
              && found as? SecIdentity == identity)
    try check("Delete imported identity", SecItemDelete(lookup) == errSecSuccess
              && SecItemCopyMatching(match, nil) == errSecItemNotFound)
}
#endif

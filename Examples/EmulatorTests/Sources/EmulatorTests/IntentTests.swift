#if os(Android)
import Foundation
import NDKPlatform
import UIKitPlatform
#endif

// EmulatorTests' TestActivity rejects both direct and fragment-based activity launches.
// No request that failed to start should deliver a picker or editor result.
@MainActor
func testUnavailableIntents() throws {
#if os(Android)
    guard let platform = Platforms.current as? NDKPlatform,
          let browser = platform.browser, let sharing = platform.sharing,
          let documents = platform.documentServices, let cache = documents.cacheDirectory,
          let apps = platform.systemApps else { throw CheckFailure(module: "Intent services") }

    let tab = BrowserTabRequest(url: "https://example.invalid/", toolbarColor: 0xff214567,
                                showsTitle: true, hidesToolbarOnScroll: false)
    try check("Rejected browser tab", !browser.openTab(tab))
    try check("Rejected share sheet", !sharing.share([.url(tab.url)], subject: nil, title: "Share"))

    // Only supply paths. Nothing should be created, copied, or opened.
    let folder = URL(fileURLWithPath: cache).appendingPathComponent(UUID().uuidString, isDirectory: true)
    let file = folder.appendingPathComponent("missing.txt").path
    let second = folder.appendingPathComponent("missing.pdf").path
    var results = 0
    let picked: (PickerResult) -> Void = { _ in results += 1 }
    let open = documents.openDocuments(mimeTypes: ["text/plain", "application/pdf"], allowsMultiple: true,
                                       folders: false, initialDirectoryURI: nil, copyTo: folder.path, completion: picked)
    let directory = documents.openDocuments(mimeTypes: [], allowsMultiple: false, folders: true,
                                            initialDirectoryURI: nil, copyTo: folder.path, completion: picked)
    try check("Rejected document pickers", !open && !directory && results == 0)
    let single = documents.exportDocuments(paths: [file], mimeTypes: ["text/plain"], completion: picked)
    let batch = documents.exportDocuments(paths: [file, second], mimeTypes: ["text/plain", "application/pdf"],
                                          completion: picked)
    try check("Rejected document exports", !single && !batch && results == 0)
    let media = documents.pickMedia(images: true, videos: true, limit: 2, copyTo: folder.path, completion: picked)
    try check("Rejected media picker", !media && results == 0)
    try check("Rejected file preview", !documents.viewFile(path: file, mimeType: "text/plain", chooserTitle: nil))
    let shared = documents.shareFiles(paths: [file, second], mimeTypes: ["text/plain", "application/pdf"],
                                      text: nil, subject: nil, title: "Share files")
    try check("Rejected file sharing", !shared && !FileManager.default.fileExists(atPath: folder.path))

    let mail = apps.composeMail(MailDraft()) { results += 1 }
    let message = apps.composeTextMessage(TextMessageDraft()) { results += 1 }
    try check("Rejected blank composers", !mail && !message && results == 0)
    let attachment = MessageAttachment(path: file, mimeType: "text/plain", fileName: "Note.txt")
    let attached = apps.composeMail(MailDraft(attachments: [attachment])) { results += 1 }
    try check("Rejected attachment composer", !attached && results == 0)
    let contact = apps.pickContact { _ in results += 1 }
    try check("Rejected contact picker", !contact && results == 0)
    let missing = PickedContact(identifier: "missing-contact")
    for mode in [ContactEditMode.insert, .insertOrEdit, .edit] {
        let editor = apps.editContact(missing, mode: mode) { _ in results += 1 }
        try check("Rejected contact \(mode.rawValue)", !editor && results == 0)
    }

    // With read access, the Java editor would first look up the most recent calendar ID.
    guard apps.permissionState([RuntimePermission.readCalendar]) != .granted else {
        throw CheckFailure(module: "Calendar permission must be absent")
    }
    let event = CalendarEventDraft(title: "", start: 1_735_689_600, end: 1_735_693_200)
    let editor = apps.editEvent(event) { _ in results += 1 }
    try check("Rejected event editor", !editor && results == 0)
#endif
}

#if os(Android)
@MainActor
func testCancelledEditors() async throws {
    guard let apps = (Platforms.current as? NDKPlatform)?.systemApps else { throw CheckFailure(module: "Editors") }
    let record = PickedContact(identifier: "pat", givenName: "Pat",
                               phoneNumbers: [.init(label: nil, value: "5550102")],
                               emailAddresses: [.init(label: "Work", value: "pat@example.invalid")],
                               postalAddresses: [.init(label: nil, value: .init(street: "Studio", city: "Port"))])
    let message = TextMessageDraft(recipients: ["5550101"], body: "Draft")
    let event = CalendarEventDraft(title: "Sketch", start: 300, end: 400)
    var replies: [String] = []
    let draft = MailDraft(to: ["pat@example.invalid"], subject: "Studio", body: "<b>Sketch</b>", isHTML: true)
    let mail = apps.composeMail(draft) { replies.append("mail") }
    let sent = apps.composeTextMessage(message) { replies.append("returned") }
    let picked = apps.pickContact { replies.append($0 == nil ? "empty" : "unexpected") }
    let edited = apps.editContact(record, mode: .insertOrEdit) { replies.append($0 == .cancelled ? "contact" : "unexpected") }
    let scheduled = apps.editEvent(event) { replies.append($0 == .cancelled ? "calendar" : "unexpected") }
    try check("Local editor launches", mail && sent && picked && edited && scheduled)
    for _ in 0..<200 where replies.count < 5 { try await Task.sleep(for: .milliseconds(25)) }
    try check("Cancelled editors", replies.sorted() == ["calendar", "contact", "empty", "mail", "returned"])

    var selection: PickedContact?
    let opened = apps.pickContact { selection = $0 }
    for _ in 0..<200 where opened && selection == nil { try await Task.sleep(for: .milliseconds(25)) }
    try check("Single contact without directory access", opened && selection?.identifier == "pat"
              && selection?.displayName == "Pat" && selection?.hasDetails == false && selection?.phoneNumbers == [])
}
#endif

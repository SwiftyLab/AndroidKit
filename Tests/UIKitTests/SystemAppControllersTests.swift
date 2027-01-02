import Testing
import Foundation
import UIKitPlatform
@testable import UIKit
@testable import PassKit
import MessageUI
import Contacts
import ContactsUI
import EventKit
import EventKitUI

// PassKit, MessageUI, ContactsUI, EventKit and EventKitUI over fake system apps standing in for Android's composers,
// pickers and calendar provider (SystemAppServices in UIKitPlatform). Their value tests are in SystemAppsTests.

/// Android's other apps and providers, answering as a test says.
@MainActor final class FakeSystemApps: @preconcurrency SystemAppServices {
    var canComposeMail = true
    var canComposeTextMessage = true
    var starts = true
    var mails: [MailDraft] = []
    var messages: [TextMessageDraft] = []
    var mailDone: (() -> Void)?
    var messageDone: (() -> Void)?
    var permissions: [String: RuntimePermissionState] = [:]
    var requested: [[String]] = []
    var grants = true
    var contactPicks = 0
    var contactDone: ((PickedContact?) -> Void)?
    var calendarList: [CalendarInfo] = []
    var inserted: [CalendarEventDraft] = []
    var updated: [(String, CalendarEventDraft)] = []
    var removed: [String] = []
    var providerError: CalendarProviderError?
    var edited: [CalendarEventDraft] = []
    var editDone: ((CalendarEditOutcome) -> Void)?
    var contactEdits: [(PickedContact, ContactEditMode)] = []
    var contactEditDone: ((ContactEditOutcome) -> Void)?

    func composeMail(_ draft: MailDraft, completion: @escaping () -> Void) -> Bool {
        guard starts else { return false }
        mails.append(draft)
        mailDone = completion
        return true
    }

    func composeTextMessage(_ draft: TextMessageDraft, completion: @escaping () -> Void) -> Bool {
        guard starts else { return false }
        messages.append(draft)
        messageDone = completion
        return true
    }

    func permissionState(_ list: [String]) -> RuntimePermissionState {
        let states = list.map { permissions[$0] ?? .notDetermined }
        if states.allSatisfy({ $0 == .granted }) { return .granted }
        return states.contains(.denied) ? .denied : .notDetermined
    }

    func requestPermissions(_ list: [String], completion: @escaping (Bool) -> Void) -> Bool {
        requested.append(list)
        for p in list { permissions[p] = grants ? .granted : .denied }
        let granted = grants
        DispatchQueue.main.async { completion(granted) }
        return true
    }

    func pickContact(completion: @escaping (PickedContact?) -> Void) -> Bool {
        guard starts else { return false }
        contactPicks += 1
        contactDone = completion
        return true
    }

    func calendars() -> [CalendarInfo] { calendarList }

    func insertEvent(_ event: CalendarEventDraft) -> Result<String, CalendarProviderError> {
        if let providerError { return .failure(providerError) }
        inserted.append(event)
        return .success("\(inserted.count)")
    }

    func updateEvent(identifier: String, _ event: CalendarEventDraft) -> Result<Void, CalendarProviderError> {
        if let providerError { return .failure(providerError) }
        updated.append((identifier, event))
        return .success(())
    }

    func removeEvent(identifier: String) -> Result<Void, CalendarProviderError> {
        if let providerError { return .failure(providerError) }
        removed.append(identifier)
        return .success(())
    }

    func editEvent(_ event: CalendarEventDraft, completion: @escaping (CalendarEditOutcome) -> Void) -> Bool {
        guard starts else { return false }
        edited.append(event)
        editDone = completion
        return true
    }

    func editContact(_ contact: PickedContact, mode: ContactEditMode, completion: @escaping (ContactEditOutcome) -> Void) -> Bool {
        guard starts else { return false }
        contactEdits.append((contact, mode))
        contactEditDone = completion
        return true
    }
}

/// A wallet that takes every card, answering as a test says.
@MainActor final class FakePaymentProvider: PaymentProvider {
    var requests: [PKPaymentRequest] = []
    var session: PaymentSession?
    var shows = true

    func canMakePayments() -> Bool { true }
    func canMakePayments(usingNetworks supportedNetworks: [PKPaymentNetwork], capabilities: PKMerchantCapability) -> Bool {
        supportedNetworks.contains(.visa)
    }
    func presentPaymentSheet(for request: PKPaymentRequest, session: PaymentSession) -> Bool {
        guard shows else { return false }
        requests.append(request)
        self.session = session
        return true
    }
    func paymentButtonTitle(for type: PKPaymentButtonType) -> String { "Wallet" }
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct SystemAppControllersTests {
    init() { useTestFonts() }

    private static var kept: [UIWindow] = []

    private func window(_ root: UIViewController) -> UIWindow {
        let w = UIWindow(frame: UIScreen.main.bounds)
        Self.kept.append(w)
        w.rootViewController = root
        w.isHidden = false
        w.layoutIfNeeded()
        return w
    }

    private func wait(_ seconds: Double = 0.1) async throws {
        try await Task.sleep(for: .milliseconds(Int(seconds * 1000)))
    }

    private func withFake<T>(_ body: (FakeSystemApps) async throws -> T) async rethrows -> T {
        let fake = FakeSystemApps()
        SystemAppServicesOverride.services = fake
        defer { SystemAppServicesOverride.services = nil }
        return try await body(fake)
    }

    // MARK: MessageUI

    @MainActor final class MailLog: @preconcurrency MFMailComposeViewControllerDelegate {
        var results: [(MFMailComposeResult, (any Error)?)] = []
        func mailComposeController(_ controller: MFMailComposeViewController, didFinishWith result: MFMailComposeResult, error: (any Error)?) {
            results.append((result, error))
            controller.dismiss(animated: false)
        }
    }

    final class SilentMailDelegate: MFMailComposeViewControllerDelegate {}

    @Test func mailComposerHandsTheMailToTheMailApp() async throws {
        try await withFake { fake in
            #expect(MFMailComposeViewController.canSendMail())
            fake.canComposeMail = false
            #expect(!MFMailComposeViewController.canSendMail())

            let root = UIViewController()
            _ = window(root)
            let log = MailLog()
            let composer = MFMailComposeViewController()
            composer.mailComposeDelegate = log
            composer.setToRecipients(["a@example.com"])
            composer.setCcRecipients(["b@example.com"])
            composer.setBccRecipients(["archive@example.com"])
            composer.setSubject("Hello")
            composer.setMessageBody("<b>Hi</b>", isHTML: true)
            composer.addAttachmentData(Data("png".utf8), mimeType: "image/png", fileName: "shot.png")
            composer.addAttachmentData(Data("other".utf8), mimeType: "image/png", fileName: "shot.png")
            root.present(composer, animated: false)
            try await wait()
            let mail = try #require(fake.mails.first)
            #expect(mail.to == ["a@example.com"])
            #expect(mail.cc == ["b@example.com"])
            #expect(mail.bcc == ["archive@example.com"])
            #expect(mail.subject == "Hello")
            #expect(mail.isHTML)
            #expect(mail.attachments.map(\.fileName) == ["shot.png", "shot.png"])
            #expect(Set(mail.attachments.map(\.path)).count == 2)
            #expect(try Data(contentsOf: URL(fileURLWithPath: mail.attachments[1].path)) == Data("other".utf8))
            #expect(log.results.isEmpty)
            #expect(root.presentedViewController === composer)

            fake.mailDone?()
            try await wait()
            #expect(log.results.map(\.0) == [.sent])
            #expect(root.presentedViewController == nil)
        }
    }

    @Test func mailComposerFailsWithoutAMailApp() async throws {
        try await withFake { fake in
            fake.starts = false
            let root = UIViewController()
            _ = window(root)
            let log = MailLog()
            let composer = MFMailComposeViewController()
            composer.mailComposeDelegate = log
            root.present(composer, animated: false)
            try await wait()
            #expect(log.results.map(\.0) == [.failed])
            let error = try #require(log.results.first?.1 as? NSError)
            #expect(error.domain == MFMailComposeErrorDomain)
            #expect(error.code == MFMailComposeError.Code.sendFailed.rawValue)
            #expect(root.presentedViewController == nil)
        }
    }

    @Test func mailComposerDismissesItselfForADelegateThatDoesntHandleTheEnd() async throws {
        try await withFake { fake in
            let root = UIViewController()
            _ = window(root)
            let delegate = SilentMailDelegate()
            let composer = MFMailComposeViewController()
            composer.mailComposeDelegate = delegate
            root.present(composer, animated: false)
            try await wait()
            fake.mailDone?()
            // An animated dismissal.
            try await wait(0.8)
            #expect(root.presentedViewController == nil)
        }
    }

    @MainActor final class MessageLog: @preconcurrency MFMessageComposeViewControllerDelegate {
        var results: [MessageComposeResult] = []
        func messageComposeViewController(_ controller: MFMessageComposeViewController, didFinishWith result: MessageComposeResult) {
            results.append(result)
            controller.dismiss(animated: false)
        }
    }

    @Test func messageComposerHandsTheMessageToTheSMSApp() async throws {
        try await withFake { fake in
            #expect(MFMessageComposeViewController.canSendText())
            #expect(!MFMessageComposeViewController.canSendAttachments())
            let root = UIViewController()
            _ = window(root)
            let log = MessageLog()
            let composer = MFMessageComposeViewController()
            composer.messageComposeDelegate = log
            composer.recipients = ["+15550100", "+15550101"]
            composer.body = "See you at 8"
            #expect(!composer.addAttachmentData(Data(), typeIdentifier: "public.png", filename: "a.png"))
            root.present(composer, animated: false)
            try await wait()
            #expect(fake.messages == [TextMessageDraft(recipients: ["+15550100", "+15550101"], body: "See you at 8")])
            fake.messageDone?()
            try await wait()
            #expect(log.results == [.sent])
            #expect(root.presentedViewController == nil)

            fake.starts = false
            let failing = MFMessageComposeViewController()
            failing.messageComposeDelegate = log
            root.present(failing, animated: false)
            try await wait()
            #expect(log.results == [.sent, .failed])
        }
    }

    @Test func composersCantSendWithoutThePlatform() {
        #expect(!MFMailComposeViewController.canSendMail())
        #expect(!MFMessageComposeViewController.canSendText())
    }

    // MARK: Contacts

    @MainActor final class PickerLog: NSObject, @preconcurrency CNContactPickerDelegate {
        var picked: [CNContact] = []
        var cancelled = 0
        var presentedWhenTold: [Bool] = []
        func contactPicker(_ picker: CNContactPickerViewController, didSelect contact: CNContact) {
            picked.append(contact)
            presentedWhenTold.append(picker.presentingViewController != nil)
        }
        func contactPickerDidCancel(_ picker: CNContactPickerViewController) { cancelled += 1 }
    }

    @MainActor final class MultiplePickerLog: NSObject, @preconcurrency CNContactPickerDelegate {
        var picked: [[CNContact]] = []
        func contactPicker(_ picker: CNContactPickerViewController, didSelect contacts: [CNContact]) { picked.append(contacts) }
    }

    @MainActor final class PropertyPickerLog: NSObject, @preconcurrency CNContactPickerDelegate {
        var picked: [CNContactProperty] = []
        var cancelled = 0
        func contactPicker(_ picker: CNContactPickerViewController, didSelect contactProperty: CNContactProperty) { picked.append(contactProperty) }
        func contactPickerDidCancel(_ picker: CNContactPickerViewController) { cancelled += 1 }
    }

    @MainActor final class PropertiesPickerLog: NSObject, @preconcurrency CNContactPickerDelegate {
        var picked: [[CNContactProperty]] = []
        func contactPicker(_ picker: CNContactPickerViewController, didSelect contactProperties: [CNContactProperty]) { picked.append(contactProperties) }
    }

    @Test func contactPickerHandsBackAPropertyToPropertyDelegates() async throws {
        try await withFake { fake in
            let root = UIViewController()
            _ = window(root)
            let log = PropertyPickerLog()
            let picker = CNContactPickerViewController()
            picker.delegate = log
            picker.displayedPropertyKeys = [CNContactEmailAddressesKey, CNContactPhoneNumbersKey]
            root.present(picker, animated: false)
            try await wait()
            fake.contactDone?(PickedContact(identifier: "k1", givenName: "Ada", familyName: "Lovelace",
                                            phoneNumbers: [LabeledContactValue(label: "mobile", value: "555")]))
            try await wait()
            // No email address: the first shown key the contact has.
            #expect(log.picked.map(\.key) == [CNContactPhoneNumbersKey])
            #expect((log.picked.first?.value as? CNPhoneNumber)?.stringValue == "555")
            #expect(log.picked.first?.contact.identifier == "k1")

            // A contact without any of the keys is a cancel.
            let again = CNContactPickerViewController()
            again.delegate = log
            again.displayedPropertyKeys = [CNContactEmailAddressesKey]
            root.present(again, animated: false)
            try await wait()
            fake.contactDone?(PickedContact(identifier: "k2", displayName: "Grace Hopper", hasDetails: false))
            try await wait()
            #expect(log.cancelled == 1)
            #expect(log.picked.count == 1)

            let multiple = PropertiesPickerLog()
            let third = CNContactPickerViewController()
            third.delegate = multiple
            root.present(third, animated: false)
            try await wait()
            fake.contactDone?(PickedContact(identifier: "k3", givenName: "Ada", familyName: "Lovelace",
                                            phoneNumbers: [LabeledContactValue(label: "mobile", value: "556")]))
            try await wait()
            #expect(multiple.picked.map { $0.map(\.key) } == [[CNContactPhoneNumbersKey]])
        }
    }

    @Test func contactPickerHandsBackTheContact() async throws {
        try await withFake { fake in
            let root = UIViewController()
            _ = window(root)
            let log = PickerLog()
            let picker = CNContactPickerViewController()
            picker.delegate = log
            root.present(picker, animated: false)
            try await wait()
            #expect(fake.contactPicks == 1)
            fake.contactDone?(PickedContact(identifier: "k1", givenName: "Ada", familyName: "Lovelace",
                                            phoneNumbers: [LabeledContactValue(label: "mobile", value: "555")]))
            try await wait()
            #expect(log.picked.map(\.identifier) == ["k1"])
            #expect(log.picked.first?.phoneNumbers.first?.label == CNLabelPhoneNumberMobile)
            // Dismissed before the delegate hears, as on iOS.
            #expect(log.presentedWhenTold == [false])
            #expect(root.presentedViewController == nil)

            let again = CNContactPickerViewController()
            again.delegate = log
            root.present(again, animated: false)
            try await wait()
            fake.contactDone?(nil)
            try await wait()
            #expect(log.cancelled == 1)

            let multiple = MultiplePickerLog()
            let third = CNContactPickerViewController()
            third.delegate = multiple
            root.present(third, animated: false)
            try await wait()
            fake.contactDone?(PickedContact(identifier: "k2", displayName: "Grace Hopper", hasDetails: false))
            try await wait()
            #expect(multiple.picked.map { $0.map(\.familyName) } == [["Hopper"]])
        }
    }

    @Test func contactPickerCancelsWithoutThePlatform() async throws {
        let root = UIViewController()
        _ = window(root)
        let log = PickerLog()
        let picker = CNContactPickerViewController()
        picker.delegate = log
        root.present(picker, animated: false)
        try await wait()
        #expect(log.cancelled == 1)
        #expect(root.presentedViewController == nil)
    }

    @Test func contactStoreAsksForReadContacts() async throws {
        #expect(CNContactStore.authorizationStatus(for: .contacts) == .restricted)
        await #expect(throws: CNError.self) { try await CNContactStore().requestAccess(for: .contacts) }
        try await withFake { fake in
            #expect(CNContactStore.authorizationStatus(for: .contacts) == .notDetermined)
            #expect(try await CNContactStore().requestAccess(for: .contacts))
            #expect(fake.requested == [[RuntimePermission.readContacts, RuntimePermission.writeContacts]])
            #expect(CNContactStore.authorizationStatus(for: .contacts) == .authorized)
            fake.permissions[RuntimePermission.readContacts] = .denied
            #expect(CNContactStore.authorizationStatus(for: .contacts) == .denied)
            fake.grants = false
            let answer = Box<(Bool, (any Error)?)?>(nil)
            CNContactStore().requestAccess(for: .contacts) { granted, error in answer.value = (granted, error) }
            try await wait()
            #expect(answer.value?.0 == false)
            #expect((answer.value?.1 as? CNError)?.code == .authorizationDenied)
        }
    }

    // MARK: EventKit

    @Test func eventStoreReportsAndAsksForTheCalendarPermissions() async throws {
        #expect(EKEventStore.authorizationStatus(for: .event) == .restricted)
        #expect(try await EKEventStore().requestFullAccessToEvents() == false)
        try await withFake { fake in
            #expect(EKEventStore.authorizationStatus(for: .event) == .notDetermined)
            #expect(EKEventStore.authorizationStatus(for: .reminder) == .restricted)
            fake.permissions[RuntimePermission.writeCalendar] = .granted
            #expect(EKEventStore.authorizationStatus(for: .event) == .writeOnly)
            var granted: Bool?
            EKEventStore().requestWriteOnlyAccessToEvents { ok, _ in granted = ok }
            try await wait()
            #expect(granted == true)
            #expect(fake.requested == [[RuntimePermission.readCalendar, RuntimePermission.writeCalendar]])
            #expect(EKEventStore.authorizationStatus(for: .event) == .fullAccess)
            fake.permissions[RuntimePermission.readCalendar] = .denied
            #expect(EKEventStore.authorizationStatus(for: .event) == .denied)
            // A decline is no error, as on iOS.
            fake.grants = false
            var declined: (Bool, (any Error)?)?
            EKEventStore().requestFullAccessToEvents { declined = ($0, $1) }
            try await wait()
            #expect(declined?.0 == false)
            #expect(declined?.1 == nil)
        }
    }

    @Test func eventStoreAddsChangesAndRemovesEvents() async throws {
        try await withFake { fake in
            fake.calendarList = [
                CalendarInfo(identifier: "1", title: "Holidays", allowsModifications: false, isPrimary: true),
                CalendarInfo(identifier: "2", title: "Work", allowsModifications: true),
                CalendarInfo(identifier: "3", title: "Personal", allowsModifications: true, isPrimary: true),
            ]
            let store = EKEventStore()
            #expect(store.defaultCalendarForNewEvents?.calendarIdentifier == "3")
            #expect(store.calendars(for: .event).count == 3)
            let event = EKEvent(eventStore: store)
            event.calendar = store.defaultCalendarForNewEvents
            event.title = "Meeting"
            event.startDate = Date(timeIntervalSince1970: 3_600)
            event.endDate = Date(timeIntervalSince1970: 7_200)
            try store.save(event, span: .thisEvent)
            #expect(fake.inserted.map(\.calendarIdentifier) == ["3"])
            #expect(fake.inserted.first?.title == "Meeting")
            #expect(event.eventIdentifier == "1")

            event.title = "Longer meeting"
            try store.save(event, span: .thisEvent, commit: true)
            #expect(fake.updated.map(\.0) == ["1"])
            #expect(fake.updated.first?.1.title == "Longer meeting")
            #expect(fake.inserted.count == 1)

            try store.remove(event, span: .thisEvent)
            #expect(fake.removed == ["1"])
            #expect(event.eventIdentifier == nil)

            let holiday = EKEvent(eventStore: store)
            holiday.calendar = store.calendar(withIdentifier: "1")
            holiday.startDate = Date()
            holiday.endDate = Date()
            #expect(throws: EKError(.calendarReadOnly)) { try store.save(holiday, span: .thisEvent) }

            fake.providerError = .notAuthorized
            let other = EKEvent(eventStore: store)
            other.startDate = Date()
            other.endDate = Date()
            #expect(throws: EKError(.eventStoreNotAuthorized)) { try store.save(other, span: .thisEvent) }
            fake.providerError = .noCalendar
            #expect(throws: EKError(.noCalendar)) { try store.save(other, span: .thisEvent) }
        }
    }

    // MARK: EventKitUI

    @MainActor final class EditorLog: NSObject, @preconcurrency EKEventEditViewDelegate {
        var actions: [EKEventEditViewAction] = []
        func eventEditViewController(_ controller: EKEventEditViewController, didCompleteWith action: EKEventEditViewAction) {
            actions.append(action)
            if action == .saved, let event = controller.event { try? controller.eventStore.save(event, span: .thisEvent) }
            controller.dismiss(animated: false)
        }
    }

    @Test func eventEditorHandsTheEventToTheCalendarApp() async throws {
        try await withFake { fake in
            let root = UIViewController()
            _ = window(root)
            let log = EditorLog()
            let store = EKEventStore()
            let event = EKEvent(eventStore: store)
            event.title = "Meeting"
            event.startDate = Date(timeIntervalSince1970: 1_000)
            event.endDate = Date(timeIntervalSince1970: 8_200)
            event.location = "1 Main Street"
            event.notes = "Notes"
            let editor = EKEventEditViewController()
            editor.eventStore = store
            editor.event = event
            editor.editViewDelegate = log
            root.present(editor, animated: false)
            try await wait()
            #expect(fake.edited == [CalendarEventDraft(title: "Meeting", start: 1_000, end: 8_200, location: "1 Main Street",
                                                       notes: "Notes")])
            fake.editDone?(.saved(identifier: "42"))
            try await wait()
            #expect(log.actions == [.saved])
            #expect(event.eventIdentifier == "42")
            // The calendar app added it: saving it again adds nothing.
            #expect(fake.inserted.isEmpty)
            #expect(root.presentedViewController == nil)

            let cancelled = EKEventEditViewController()
            cancelled.editViewDelegate = log
            root.present(cancelled, animated: false)
            try await wait()
            #expect(cancelled.event != nil)
            #expect(fake.edited.count == 2)
            fake.editDone?(.cancelled)
            try await wait()
            #expect(log.actions == [.saved, .canceled])

            let unknown = EKEventEditViewController()
            unknown.editViewDelegate = log
            unknown.event = EKEvent(eventStore: store)
            root.present(unknown, animated: false)
            try await wait()
            fake.editDone?(.unknown)
            try await wait()
            #expect(log.actions == [.saved, .canceled, .saved])
            #expect(fake.inserted.isEmpty)
        }
    }

    @Test func eventEditorCancelsWithoutThePlatform() async throws {
        let root = UIViewController()
        _ = window(root)
        let log = EditorLog()
        let editor = EKEventEditViewController()
        editor.editViewDelegate = log
        root.present(editor, animated: false)
        try await wait()
        #expect(log.actions == [.canceled])
        #expect(root.presentedViewController == nil)
    }

    // MARK: PassKit

    @MainActor final class PaymentLog: @preconcurrency PKPaymentAuthorizationViewControllerDelegate {
        var payments: [PKPayment] = []
        var finished = 0
        var status: PKPaymentAuthorizationStatus = .success
        func paymentAuthorizationViewController(_ controller: PKPaymentAuthorizationViewController, didAuthorizePayment payment: PKPayment,
                                                completion: @escaping @Sendable (PKPaymentAuthorizationStatus) -> Void) {
            payments.append(payment)
            completion(status)
        }
        func paymentAuthorizationViewControllerDidFinish(_ controller: PKPaymentAuthorizationViewController) {
            finished += 1
            controller.dismiss(animated: false)
        }
    }

    /// A protocol that refines the delegate and implements it in an extension, as apps' payment services do.
    protocol Tokenizing: PKPaymentAuthorizationViewControllerDelegate {
        var tokens: [Data] { get set }
    }

    final class Tokenizer: Tokenizing {
        var tokens: [Data] = []
    }

    /// The delegate protocols aren't main-actor-isolated, as on iOS, so a conformer can be made off the main actor:
    /// from a `@Sendable` factory, say. This only compiles when they aren't.
    nonisolated static let makeTokenizer: @Sendable () -> Tokenizer = { Tokenizer() }

    private func paymentRequest() -> PKPaymentRequest {
        let request = PKPaymentRequest()
        request.merchantIdentifier = "merchant.example"
        request.countryCode = "US"
        request.currencyCode = "USD"
        request.supportedNetworks = [.visa]
        request.paymentSummaryItems = [PKPaymentSummaryItem(label: "Total", amount: NSDecimalNumber(string: "20"))]
        return request
    }

    @Test func paymentsGoThroughTheProvider() async throws {
        #expect(!PKPaymentAuthorizationViewController.canMakePayments())
        #expect(PKPaymentAuthorizationViewController(paymentRequest: paymentRequest()) == nil)
        let provider = FakePaymentProvider()
        let originalProvider = PaymentProviders.current
        PaymentProviders.current = provider
        defer { PaymentProviders.current = originalProvider }
        #expect(PKPaymentAuthorizationViewController.canMakePayments())
        #expect(PKPaymentAuthorizationViewController.canMakePayments(usingNetworks: [.visa, .amex]))
        #expect(!PKPaymentAuthorizationViewController.canMakePayments(usingNetworks: [.amex]))
        let empty = PKPaymentRequest()
        #expect(PKPaymentAuthorizationViewController(paymentRequest: empty) == nil)

        let root = UIViewController()
        _ = window(root)
        let log = PaymentLog()
        let request = paymentRequest()
        let controller = try #require(PKPaymentAuthorizationViewController(paymentRequest: request))
        controller.delegate = log
        root.present(controller, animated: false)
        try await wait()
        #expect(provider.requests.first === request)
        let session = try #require(provider.session)
        var result: PKPaymentAuthorizationResult?
        session.authorize(PKPayment(token: PKPaymentToken(paymentData: Data("{}".utf8), transactionIdentifier: "t",
                                                          paymentMethod: PKPaymentMethod()))) { result = $0 }
        #expect(log.payments.count == 1)
        #expect(result?.status == .success)
        #expect(log.finished == 0)
        session.finish()
        session.finish()
        try await wait()
        #expect(log.finished == 1)
        #expect(root.presentedViewController == nil)

        // A delegate implemented in a refining protocol's extension.
        let tokenizer = Self.makeTokenizer()
        let third = try #require(PKPaymentAuthorizationViewController(paymentRequest: request))
        third.delegate = tokenizer
        root.present(third, animated: false)
        try await wait()
        var status: PKPaymentAuthorizationStatus?
        provider.session?.authorize(PKPayment(token: PKPaymentToken(paymentData: Data("t".utf8), transactionIdentifier: "",
                                                                    paymentMethod: PKPaymentMethod()))) { status = $0.status }
        #expect(tokenizer.tokens == [Data("t".utf8)])
        #expect(status == .success)
        provider.session?.finish()
        try await wait()
        #expect(root.presentedViewController == nil)

        // A provider that can't show its sheet finishes at once.
        provider.shows = false
        let again = try #require(PKPaymentAuthorizationViewController(paymentRequest: request))
        again.delegate = log
        root.present(again, animated: false)
        try await wait()
        #expect(log.finished == 2)
    }

    @Test func paymentButtonShowsTheProvidersTitleInItsStyle() throws {
        // Without a wallet, the button says what it's for.
        let originalProvider = PaymentProviders.current
        PaymentProviders.current = UnavailablePaymentProvider()
        defer { PaymentProviders.current = originalProvider }
        let plain = PKPaymentButton(paymentButtonType: .book, paymentButtonStyle: .black)
        #expect(plain.title(for: .normal) == "Book")
        #expect(plain.backgroundColor == UIColor.black)
        #expect(plain.accessibilityLabel == "Book")
        #expect(plain.intrinsicContentSize.width >= 140)
        #expect(plain.intrinsicContentSize.height >= 30)
        plain.cornerRadius = 8
        #expect(plain.layer.cornerRadius == 8)

        let provider = FakePaymentProvider()
        PaymentProviders.current = provider
        let titled = PKPaymentButton(paymentButtonType: .plain, paymentButtonStyle: .whiteOutline)
        #expect(titled.title(for: .normal) == "Wallet")
        #expect(titled.backgroundColor == UIColor.white)
        #expect(titled.layer.borderWidth == 1)
    }

    /// Answers each event with only one form of the delegate's methods: the async ones.
    @MainActor final class AsyncPaymentLog: PKPaymentAuthorizationControllerDelegate {
        var events: [String] = []
        var finished = 0
        func paymentAuthorizationControllerDidFinish(_ controller: PKPaymentAuthorizationController) {
            finished += 1
            controller.dismiss()
        }
        func paymentAuthorizationController(_ controller: PKPaymentAuthorizationController,
                                            didAuthorizePayment payment: PKPayment) async -> PKPaymentAuthorizationResult {
            events.append("authorize \(payment.shippingMethod?.identifier ?? "-")")
            return PKPaymentAuthorizationResult(status: .failure, errors: [PKPaymentRequest.paymentCouponCodeExpiredError()])
        }
        func paymentAuthorizationController(_ controller: PKPaymentAuthorizationController,
                                            didSelectShippingMethod shippingMethod: PKShippingMethod) async -> PKPaymentRequestShippingMethodUpdate {
            events.append("method \(shippingMethod.identifier ?? "")")
            return PKPaymentRequestShippingMethodUpdate(paymentSummaryItems: [
                PKPaymentSummaryItem(label: "Shipping", amount: shippingMethod.amount),
                PKPaymentSummaryItem(label: "Total", amount: NSDecimalNumber(string: "25")),
            ])
        }
        func paymentAuthorizationController(_ controller: PKPaymentAuthorizationController,
                                            didChangeCouponCode couponCode: String) async -> PKPaymentRequestCouponCodeUpdate {
            events.append("coupon \(couponCode)")
            return PKPaymentRequestCouponCodeUpdate(errors: [PKPaymentRequest.paymentCouponCodeInvalidError()], paymentSummaryItems: [],
                                                    shippingMethods: [])
        }
    }

    /// Answers with the older completion forms only.
    @MainActor final class LegacyPaymentLog: @preconcurrency PKPaymentAuthorizationViewControllerDelegate {
        var contacts: [PKContact] = []
        func paymentAuthorizationViewControllerDidFinish(_ controller: PKPaymentAuthorizationViewController) {
            controller.dismiss(animated: false)
        }
        func paymentAuthorizationViewController(_ controller: PKPaymentAuthorizationViewController, didSelectShippingContact contact: PKContact,
                                                completion: @escaping @Sendable (PKPaymentAuthorizationStatus, [PKShippingMethod],
                                                                                 [PKPaymentSummaryItem]) -> Void) {
            contacts.append(contact)
            let express = PKShippingMethod(label: "Express", amount: NSDecimalNumber(string: "15"))
            completion(.success, [express], [PKPaymentSummaryItem(label: "Total", amount: NSDecimalNumber(string: "35"))])
        }
    }

    @Test func theViewlessControllerRelaysEventsToAsyncDelegates() async throws {
        let unavailable = PKPaymentAuthorizationController(paymentRequest: paymentRequest())
        #expect(await unavailable.present() == false)
        #expect(!PKPaymentAuthorizationController.canMakePayments())
        #expect(!PKPaymentAuthorizationController.supportsDisbursements())

        let provider = FakePaymentProvider()
        let originalProvider = PaymentProviders.current
        PaymentProviders.current = provider
        defer { PaymentProviders.current = originalProvider }
        #expect(PKPaymentAuthorizationController.canMakePayments(usingNetworks: [.visa]))
        let request = paymentRequest()
        let ground = PKShippingMethod(label: "Ground", amount: NSDecimalNumber(string: "5"))
        ground.identifier = "ground"
        request.shippingMethods = [ground]
        let log = AsyncPaymentLog()
        var controller: PKPaymentAuthorizationController? = PKPaymentAuthorizationController(paymentRequest: request)
        controller?.delegate = log
        #expect(await controller?.present() == true)
        #expect(await controller?.present() == false)
        weak let presented = controller
        controller = nil
        #expect(presented != nil)
        let session = try #require(provider.session)

        var methodUpdate: PKPaymentRequestShippingMethodUpdate?
        session.selectShippingMethod(ground) { methodUpdate = $0 }
        try await wait()
        #expect(methodUpdate?.paymentSummaryItems.map(\.label) == ["Shipping", "Total"])
        #expect(request.paymentSummaryItems.last?.amount == NSDecimalNumber(string: "25"))

        var couponUpdate: PKPaymentRequestCouponCodeUpdate?
        session.changeCouponCode("SAVE10") { couponUpdate = $0 }
        try await wait()
        #expect((couponUpdate?.errors.first as? PKPaymentError)?.code == .couponCodeInvalidError)
        #expect(request.couponCode == "SAVE10")

        var contactUpdate: PKPaymentRequestShippingContactUpdate?
        session.selectShippingContact(PKContact()) { contactUpdate = $0 }
        try await wait()
        #expect(contactUpdate?.shippingMethods.first?.identifier == "ground")

        var result: PKPaymentAuthorizationResult?
        let payment = PKPayment(token: PKPaymentToken(), billingContact: nil, shippingContact: nil, shippingMethod: ground)
        session.authorize(payment) { result = $0 }
        try await wait()
        #expect(result?.status == .failure)
        #expect((result?.errors.first as? PKPaymentError)?.code == .couponCodeExpiredError)
        #expect(log.events == ["method ground", "coupon SAVE10", "authorize ground"])
        session.finish()
        try await wait()
        #expect(log.finished == 1)
        #expect(presented == nil)
    }

    @Test func olderDelegateFormsStillAnswer() async throws {
        let provider = FakePaymentProvider()
        let originalProvider = PaymentProviders.current
        PaymentProviders.current = provider
        defer { PaymentProviders.current = originalProvider }
        let root = UIViewController()
        _ = window(root)
        let log = LegacyPaymentLog()
        let request = paymentRequest()
        let controller = try #require(PKPaymentAuthorizationViewController(paymentRequest: request))
        controller.delegate = log
        root.present(controller, animated: false)
        try await wait()
        let session = try #require(provider.session)
        var update: PKPaymentRequestShippingContactUpdate?
        let contact = PKContact()
        contact.emailAddress = "someone@example.com"
        session.selectShippingContact(contact) { update = $0 }
        #expect(log.contacts.first?.emailAddress == "someone@example.com")
        #expect(update?.shippingMethods.first?.label == "Express")
        #expect(request.shippingMethods?.first?.label == "Express")
        #expect(request.paymentSummaryItems.last?.amount == NSDecimalNumber(string: "35"))
        // Not implemented in any form: the method answers with the request as it is, the payment fails.
        var methodUpdate: PKPaymentRequestPaymentMethodUpdate?
        session.selectPaymentMethod(PKPaymentMethod()) { methodUpdate = $0 }
        try await wait()
        #expect(methodUpdate?.paymentSummaryItems.last?.amount == NSDecimalNumber(string: "35"))
        var result: PKPaymentAuthorizationResult?
        session.authorize(PKPayment()) { result = $0 }
        try await wait()
        #expect(result?.status == .failure)
        session.finish()
        try await wait()
        #expect(root.presentedViewController == nil)
    }

    @Test func aDisbursementNeedsAProviderThatPaysOut() async throws {
        let provider = FakePaymentProvider()
        let originalProvider = PaymentProviders.current
        PaymentProviders.current = provider
        defer { PaymentProviders.current = originalProvider }
        let root = UIViewController()
        _ = window(root)
        let disbursement = PKDisbursementRequest(merchantIdentifier: "merchant.example", currency: Locale.Currency("usd"),
                                                 region: Locale.Region("us"), supportedNetworks: [.visa], merchantCapabilities: [],
                                                 summaryItems: [PKDisbursementSummaryItem(label: "Payout", amount: NSDecimalNumber(string: "5"))])
        let log = PaymentLog()
        let controller = PKPaymentAuthorizationViewController(disbursementRequest: disbursement)
        controller.delegate = log
        root.present(controller, animated: false)
        try await wait()
        #expect(provider.session == nil)
        #expect(log.finished == 1)
        #expect(!PKPaymentAuthorizationViewController.supportsDisbursements(using: [.visa]))
    }

    private func passData(serial: String) -> Data {
        let json = try! JSONSerialization.data(withJSONObject: [
            "formatVersion": 1, "passTypeIdentifier": "pass.com.example.ticket", "serialNumber": serial, "teamIdentifier": "TEAM",
            "organizationName": "Example", "description": "Ticket", "eventTicket": [String: Any](),
        ] as [String: Any])
        let manifest = try! JSONSerialization.data(withJSONObject: ["pass.json": _SHA1.hex(json)])
        var archive = Data(), directory = Data()
        func le(_ v: Int, _ n: Int) -> [UInt8] { (0..<n).map { UInt8(v >> ($0 * 8) & 0xFF) } }
        let files = [("pass.json", json), ("manifest.json", manifest), ("signature", Data([1]))]
        for (name, data) in files {
            let offset = archive.count
            let header = le(0x0403_4B50, 4) + le(20, 2) + le(0, 8) + le(0, 4) + le(data.count, 4) + le(data.count, 4) + le(name.utf8.count, 2) + le(0, 2)
            archive.append(contentsOf: header + Array(name.utf8))
            archive.append(data)
            directory.append(contentsOf: le(0x0201_4B50, 4) + le(20, 2) + le(20, 2) + le(0, 8) + le(0, 4) + le(data.count, 4) + le(data.count, 4)
                + le(name.utf8.count, 2) + le(0, 12) + le(offset, 4) + Array(name.utf8))
        }
        let start = archive.count
        archive.append(directory)
        archive.append(contentsOf: le(0x0605_4B50, 4) + le(0, 4) + le(files.count, 2) + le(files.count, 2) + le(directory.count, 4) + le(start, 4) + le(0, 2))
        return archive
    }

    final class AddLog: PKAddPassesViewControllerDelegate {
        var finished = 0
        func addPassesViewControllerDidFinish(_ controller: PKAddPassesViewController) {
            finished += 1
            MainActor.assumeIsolated { controller.dismiss(animated: false) }
        }
    }

    @Test func passesGoToTheWalletApp() async throws {
        let pass = try PKPass(data: passData(serial: "T-1"))
        #expect(!PKPassLibrary.isPassLibraryAvailable())
        #expect(PKAddPassesViewController(pass: pass) == nil)
        let fake = FakeDocuments()
        DocumentServicesOverride.documents = fake
        defer { DocumentServicesOverride.documents = nil }
        #expect(PKAddPassesViewController.canAddPasses())

        let library = PKPassLibrary()
        let status = await library.addPasses([pass, try PKPass(data: passData(serial: "T-2"))])
        #expect(status == .shouldReviewPasses)
        #expect(fake.viewed.map(\.mime) == ["application/vnd.apple.pkpass", "application/vnd.apple.pkpass"])
        let opened = try #require(fake.viewed.last?.path)
        #expect(try PKPass(data: Data(contentsOf: URL(fileURLWithPath: opened))).serialNumber == "T-1")
        #expect(await library.addPasses(data: [Data("junk".utf8)]) == .didCancelAddPasses)

        let root = UIViewController()
        _ = window(root)
        let log = AddLog()
        let controller = try #require(PKAddPassesViewController(passesData: [passData(serial: "T-3")]))
        controller.delegate = log
        root.present(controller, animated: false)
        try await wait()
        #expect(fake.viewed.count == 3)
        #expect(log.finished == 0)
        NotificationCenter.default.post(name: UIApplication.willResignActiveNotification, object: nil)
        NotificationCenter.default.post(name: UIApplication.didBecomeActiveNotification, object: nil)
        try await wait()
        #expect(log.finished == 1)
        #expect(root.presentedViewController == nil)

        let button = PKAddPassButton(addPassButtonStyle: .blackOutline)
        #expect(button.title(for: .normal) == "Add to Wallet")
        #expect(button.layer.borderWidth == 1)
        button.addPassButtonStyle = .black
        #expect(button.layer.borderWidth == 0)
    }
}
}

// Not isolated, as such extensions are on iOS: the delegate protocols aren't main-actor-isolated.
extension SharedStateTests.SystemAppControllersTests.Tokenizing {
    func paymentAuthorizationViewControllerDidFinish(_ controller: PKPaymentAuthorizationViewController) {
        MainActor.assumeIsolated { controller.dismiss(animated: false) }
    }

    func paymentAuthorizationViewController(_ controller: PKPaymentAuthorizationViewController, didAuthorizePayment payment: PKPayment,
                                            completion: @escaping @Sendable (PKPaymentAuthorizationStatus) -> Void) {
        tokens.append(payment.token.paymentData)
        completion(.success)
    }
}

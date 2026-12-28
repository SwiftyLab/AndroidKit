// lint-allow: removed: the internal _edit call is replaced by tapping the Edit button.
import Testing
import Foundation
import UIKitPlatform
@testable import UIKit
@_spi(AndroidKit) import Contacts
@testable import ContactsUI
import EventKit
@testable import EventKitUI

// EventKitUI's calendar chooser and event viewer, and ContactsUI's contact card, over the fake system apps in
// SystemAppControllersTests.swift.

extension SharedStateTests {
@MainActor @Suite(.serialized) struct SystemAppViewersTests {
    init() { useTestFonts() }

    private func activate(_ item: UIBarButtonItem?) throws {
        let button = try #require(item)
        let action = try #require(button.primaryAction)
        action._perform(sender: button)
    }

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

    // MARK: EKCalendarChooser

    @MainActor final class ChooserLog: NSObject, @preconcurrency EKCalendarChooserDelegate {
        var events: [String] = []
        func calendarChooserSelectionDidChange(_ calendarChooser: EKCalendarChooser) { events.append("changed") }
        func calendarChooserDidFinish(_ calendarChooser: EKCalendarChooser) { events.append("done") }
        func calendarChooserDidCancel(_ calendarChooser: EKCalendarChooser) { events.append("cancel") }
    }

    @Test func calendarChooserListsAndPicksCalendars() async throws {
        try await withFake { fake in
            fake.calendarList = [CalendarInfo(identifier: "1", title: "Work"),
                                 CalendarInfo(identifier: "2", title: "Holidays", allowsModifications: false),
                                 CalendarInfo(identifier: "3", title: "Home", isPrimary: true)]
            let store = EKEventStore()
            let log = ChooserLog()
            let chooser = EKCalendarChooser(selectionStyle: .single, displayStyle: .writableCalendarsOnly, eventStore: store)
            chooser.delegate = log
            chooser.showsDoneButton = true
            chooser.showsCancelButton = true
            let navigation = UINavigationController(rootViewController: chooser)
            _ = window(navigation)
            try await wait()
            #expect(chooser._calendars.map(\.title) == ["Work", "Home"])
            #expect(chooser.navigationItem.rightBarButtonItem != nil && chooser.navigationItem.leftBarButtonItem != nil)

            chooser._toggle(0)
            chooser._toggle(1)
            #expect(chooser.selectedCalendars.map(\.calendarIdentifier) == ["3"])
            chooser._toggle(1)
            #expect(log.events == ["changed", "changed"])
            try activate(chooser.navigationItem.rightBarButtonItem)
            try activate(chooser.navigationItem.leftBarButtonItem)
            #expect(log.events == ["changed", "changed", "done", "cancel"])

            let all = EKCalendarChooser(selectionStyle: .multiple, displayStyle: .allCalendars, entityType: .event, eventStore: store)
            all.loadViewIfNeeded()
            #expect(all.selectionStyle == .multiple)
            #expect(all._calendars.count == 3)
            all._toggle(0)
            all._toggle(2)
            #expect(Set(all.selectedCalendars.map(\.calendarIdentifier)) == ["1", "3"])
            all._toggle(0)
            #expect(all.selectedCalendars.map(\.calendarIdentifier) == ["3"])

            let reminders = EKCalendarChooser(selectionStyle: .single, displayStyle: .allCalendars, entityType: .reminder, eventStore: store)
            reminders.loadViewIfNeeded()
            #expect(reminders._calendars.isEmpty)
        }
    }

    // MARK: EKEventViewController

    @MainActor final class ViewerLog: NSObject, @preconcurrency EKEventViewDelegate {
        var actions: [EKEventViewAction] = []
        func eventViewController(_ controller: EKEventViewController, didCompleteWith action: EKEventViewAction) { actions.append(action) }
    }

    @Test func eventViewerShowsTheEventAndDeletesIt() async throws {
        try await withFake { fake in
            fake.calendarList = [CalendarInfo(identifier: "5", title: "Personal")]
            let store = EKEventStore()
            let event = EKEvent(eventStore: store)
            event.title = "Lunch"
            event.location = "Cafe"
            event.notes = "Bring the book"
            event.url = URL(string: "https://example.com/lunch")
            event.timeZone = TimeZone(identifier: "UTC")
            event.startDate = Date(timeIntervalSince1970: 43_200)
            event.endDate = Date(timeIntervalSince1970: 46_800)
            event.calendar = store.calendars(for: .event).first
            let viewer = EKEventViewController()
            let log = ViewerLog()
            viewer.delegate = log
            viewer.event = event
            let navigation = UINavigationController(rootViewController: viewer)
            _ = window(navigation)
            try await wait()
            let rows = try #require(viewer._rows).sections
            #expect(rows.first?.map(\.text).prefix(2) == ["Lunch", "Cafe"])
            #expect(rows.first?.last?.text.contains("1970") == true)
            #expect(rows.flatMap { $0 }.contains { $0.detail == "Personal" })
            #expect(rows.flatMap { $0 }.contains { $0.detail == "Bring the book" })
            // Not saved yet: nothing to delete.
            #expect(!rows.flatMap { $0 }.contains { $0.isDelete })
            #expect(viewer.navigationItem.rightBarButtonItem != nil)

            try store.save(event, span: .thisEvent)
            viewer.event = event
            #expect(viewer._rows?.sections.last?.first?.isDelete == true)
            viewer.allowsEditing = false
            #expect(viewer._rows?.sections.last?.first?.isDelete != true)
            viewer.allowsEditing = true
            viewer._delete()
            #expect(fake.removed == ["1"])
            #expect(log.actions == [.deleted])
            try activate(viewer.navigationItem.rightBarButtonItem)
            #expect(log.actions == [.deleted, .done])
        }
    }

    @Test func eventViewerDatesAllDayEvents() {
        let event = EKEvent(eventStore: EKEventStore())
        event.timeZone = TimeZone(identifier: "UTC")
        event.isAllDay = true
        event.startDate = Date(timeIntervalSince1970: 0)
        event.endDate = Date(timeIntervalSince1970: 3_600)
        #expect(_EventRows.dates(of: event).hasSuffix("all day"))
        #expect(_EventRows.sections(for: nil, deletable: true).isEmpty)
    }

    // MARK: EKEventEditViewController's default calendar

    @MainActor final class CalendarPickingLog: NSObject, @preconcurrency EKEventEditViewDelegate {
        var asked = 0
        func eventEditViewController(_ controller: EKEventEditViewController, didCompleteWith action: EKEventEditViewAction) {
            controller.dismiss(animated: false)
        }
        func eventEditViewControllerDefaultCalendar(forNewEvents controller: EKEventEditViewController) -> EKCalendar {
            asked += 1
            return controller.eventStore.calendar(withIdentifier: "9")!
        }
    }

    @MainActor final class PlainEditorLog: NSObject, @preconcurrency EKEventEditViewDelegate {
        func eventEditViewController(_ controller: EKEventEditViewController, didCompleteWith action: EKEventEditViewAction) {
            controller.dismiss(animated: false)
        }
    }

    @Test func eventEditorAsksTheDelegateForTheCalendar() async throws {
        try await withFake { fake in
            fake.calendarList = [CalendarInfo(identifier: "8", title: "A"), CalendarInfo(identifier: "9", title: "B")]
            let root = UIViewController()
            _ = window(root)
            let log = CalendarPickingLog()
            let editor = EKEventEditViewController()
            editor.editViewDelegate = log
            root.present(editor, animated: false)
            try await wait()
            #expect(log.asked == 1)
            #expect(fake.edited.last?.calendarIdentifier == "9")
            fake.editDone?(.cancelled)
            try await wait()

            let plain = PlainEditorLog()
            let other = EKEventEditViewController()
            other.editViewDelegate = plain
            root.present(other, animated: false)
            try await wait()
            #expect(fake.edited.count == 2)
            #expect(fake.edited.last?.calendarIdentifier == nil)
            fake.editDone?(.cancelled)
            try await wait()
        }
    }

    @Test func eventKitUIConstants() {
        #expect(EKEventEditViewAction.cancelled == .canceled)
        #expect(EKUI_IS_IOS == 1 && EKUI_IS_SIMULATOR == 0)
        #expect(EventKitUIBundle() != nil)
        #expect(EKCalendarChooserSelectionStyle(rawValue: 1) == .multiple)
        #expect(EKCalendarChooserDisplayStyle(rawValue: 1) == .writableCalendarsOnly)
        #expect(EKEventViewAction(rawValue: 2) == .deleted)
    }

    // MARK: CNContactViewController

    @MainActor final class ContactLog: NSObject, @preconcurrency CNContactViewControllerDelegate {
        var completed: [CNContact?] = []
        func contactViewController(_ viewController: CNContactViewController, didCompleteWith contact: CNContact?) {
            completed.append(contact)
        }
    }

    private func sampleContact() -> CNMutableContact {
        let contact = CNMutableContact()
        contact.givenName = "Ada"
        contact.familyName = "Lovelace"
        contact.organizationName = "Engines"
        contact.phoneNumbers = [CNLabeledValue(label: CNLabelPhoneNumberMobile, value: CNPhoneNumber(stringValue: "+1 555 0100"))]
        contact.emailAddresses = [CNLabeledValue(label: CNLabelWork, value: "ada@example.com" as NSString)]
        return contact
    }

    @Test func newContactGoesToTheContactsEditor() async throws {
        try await withFake { fake in
            let root = UIViewController()
            _ = window(root)
            let log = ContactLog()
            let contact = sampleContact()
            let address = CNMutablePostalAddress()
            address.street = "7 North Lane"
            address.city = "Lakeside"
            contact.postalAddresses = [CNLabeledValue<CNPostalAddress>(label: CNLabelHome, value: address)]
            let card = CNContactViewController(forNewContact: contact)
            card.delegate = log
            root.present(UINavigationController(rootViewController: card), animated: false)
            try await wait()
            let (draft, mode) = try #require(fake.contactEdits.first)
            #expect(mode == .insert)
            #expect(draft.givenName == "Ada" && draft.organizationName == "Engines")
            #expect(draft.postalAddresses.first?.label == "home")
            #expect(draft.postalAddresses.first?.value.street == "7 North Lane")
            #expect(draft.postalAddresses.first?.value.city == "Lakeside")
            #expect(draft.phoneNumbers == [LabeledContactValue(label: "mobile", value: "+1 555 0100")])
            #expect(draft.emailAddresses == [LabeledContactValue(label: "work", value: "ada@example.com")])
            fake.contactEditDone?(.saved(PickedContact(identifier: "lookup-1", givenName: "Ada", familyName: "King")))
            try await wait()
            #expect(log.completed.count == 1)
            #expect(log.completed.first??.identifier == "lookup-1")
            #expect(card.contact.familyName == "King")

            let cancelled = CNContactViewController(forNewContact: nil)
            cancelled.delegate = log
            root.dismiss(animated: false)
            root.present(UINavigationController(rootViewController: cancelled), animated: false)
            try await wait()
            fake.contactEditDone?(.cancelled)
            try await wait()
            #expect(log.completed.count == 2)
            #expect(log.completed.last! == nil)
        }
    }

    @Test func newContactEndsWithoutThePlatform() async throws {
        let root = UIViewController()
        _ = window(root)
        let log = ContactLog()
        let card = CNContactViewController(forNewContact: nil)
        card.delegate = log
        root.present(UINavigationController(rootViewController: card), animated: false)
        try await wait()
        #expect(log.completed.count == 1 && log.completed.first! == nil)
    }

    @Test func contactCardShowsTheValuesAndActions() async throws {
        try await withFake { fake in
            let contact = sampleContact()
            let card = CNContactViewController(for: contact)
            card.message = "Met at the conference"
            _ = window(UINavigationController(rootViewController: card))
            try await wait()
            let sections = try #require(card._rows).sections
            #expect(sections.first?.first?.title == "Ada Lovelace")
            #expect(sections.first?.first?.detail == "Met at the conference")
            let phone = try #require(sections.flatMap { $0 }.first { $0.key == CNContactPhoneNumbersKey })
            #expect(phone.detail == "+1 555 0100")
            if case .open(let url)? = phone.action { #expect(url.absoluteString == "tel:+15550100") } else { Issue.record("no call action") }
            // A contact the app made isn't in the provider, so it can't be edited there.
            #expect(card.navigationItem.rightBarButtonItem == nil)

            card.displayedPropertyKeys = [CNContactEmailAddressesKey]
            #expect(!card._rows!.sections.flatMap { $0 }.contains { $0.key == CNContactPhoneNumbersKey })
            #expect(card._rows!.sections.flatMap { $0 }.contains { $0.key == CNContactEmailAddressesKey })
            card.highlightProperty(withKey: CNContactEmailAddressesKey, identifier: contact.emailAddresses[0].identifier)
            #expect(card._rows!.indexPath(key: CNContactEmailAddressesKey, identifier: contact.emailAddresses[0].identifier) != nil)

            let picked = CNContact(picked: PickedContact(identifier: "0r1-ABC", givenName: "Ada", familyName: "Lovelace"))
            let known = CNContactViewController(for: picked)
            _ = window(UINavigationController(rootViewController: known))
            try await wait()
            #expect(known.navigationItem.rightBarButtonItem != nil)
            known.allowsEditing = false
            #expect(known.navigationItem.rightBarButtonItem == nil)
            known.allowsEditing = true
            try activate(known.navigationItem.rightBarButtonItem)
            #expect(fake.contactEdits.last?.1 == .edit)
            #expect(fake.contactEdits.last?.0.identifier == "0r1-ABC")
            fake.contactEditDone?(.saved(nil))
            try await wait()
            // Saved but unreadable: the card keeps what it had.
            #expect(known.contact.givenName == "Ada")
        }
    }

    @Test func unknownContactOffersToSaveIt() async throws {
        try await withFake { fake in
            let log = ContactLog()
            let card = CNContactViewController(forUnknownContact: sampleContact())
            card.delegate = log
            card.alternateName = "Caller"
            _ = window(UINavigationController(rootViewController: card))
            try await wait()
            let last = try #require(card._rows?.sections.last)
            #expect(last.map(\.title) == ["Create New Contact", "Add to Existing Contact"])
            #expect(card.navigationItem.rightBarButtonItem == nil)
            #expect(card._edit(.insertOrEdit))
            #expect(fake.contactEdits.last?.1 == .insertOrEdit)
            fake.contactEditDone?(.saved(PickedContact(identifier: "lookup-9", givenName: "Ada", familyName: "Lovelace")))
            try await wait()
            #expect(log.completed.first??.identifier == "lookup-9")

            card.allowsActions = false
            #expect(card._rows?.sections.last?.first?.title != "Create New Contact")
        }
    }

    @Test func contactsUIExtras() {
        let keys = CNContactViewController.descriptorForRequiredKeys()
        #expect(UIApplicationShortcutIcon(contact: CNContact()) == UIApplicationShortcutIcon(type: .contact))
        #expect(_PickedContactDraft.label(CNLabelPhoneNumberiPhone) == "mobile")
        #expect(_PickedContactDraft.label(CNLabelURLAddressHomePage) == "homePage")
        #expect(_PickedContactDraft.label("Custom") == "Custom")
        #expect(_PickedContactDraft.label(nil) == nil)
    }
}
}

import Testing
import Foundation
import UIKitPlatform
@testable import UIKit
@_spi(AndroidKit) import Contacts
@testable import ContactsUI
import EventKit
@testable import EventKitUI

extension SharedStateTests {
@MainActor @Suite(.serialized) struct ContactCalendarUIJourneyTests {
    init() { useTestFonts() }

    @Test func pickerPropertiesIdentifyTheMatchingContactCardRows() throws {
        let contact = CNMutableContact()
        contact.givenName = "Ari"
        let home = CNMutablePostalAddress()
        home.street = "12 Green Lane"
        home.city = "Brookfield"
        contact.postalAddresses = [CNLabeledValue<CNPostalAddress>(label: CNLabelHome, value: home)]
        contact.urlAddresses = [CNLabeledValue(label: CNLabelWork, value: "https://example.invalid" as NSString)]
        contact.emailAddresses = [CNLabeledValue(label: CNLabelWork, value: "ari@example.invalid" as NSString)]
        let picker = CNContactPickerViewController()
        let card = CNContactViewController(for: contact)
        card.allowsActions = false
        card.loadViewIfNeeded()
        let rows = try #require(card._rows)
        for key in [CNContactEmailAddressesKey, CNContactPostalAddressesKey, CNContactUrlAddressesKey] {
            picker.displayedPropertyKeys = [CNContactPhoneNumbersKey, key]
            let property = try #require(picker._property(of: contact))
            #expect(property.key == key)
            let path = try #require(rows.indexPath(key: key, identifier: property.identifier))
            let row = rows.sections[path.section][path.row]
            #expect(row.detail?.isEmpty == false)
            #expect(row.identifier == property.identifier)
        }
    }

    final class CalendarDelegate: NSObject, EKCalendarChooserDelegate {}

    @Test func calendarRowsReflectSelectionAndEmptyProvider() throws {
        let fake = FakeSystemApps()
        SystemAppServicesOverride.services = fake
        defer { SystemAppServicesOverride.services = nil }
        let store = EKEventStore()
        let empty = EKCalendarChooser(selectionStyle: .single, displayStyle: .allCalendars, eventStore: store)
        fake.calendarList = []
        empty.loadViewIfNeeded()
        let blank = try #require(empty.view.subviews.compactMap { $0 as? UITableView }.first)
        #expect(blank.dataSource?.tableView(blank, titleForHeaderInSection: 0) == "No calendars")

        fake.calendarList = [CalendarInfo(identifier: "42", title: "Practice")]
        let chooser = EKCalendarChooser(selectionStyle: .multiple, displayStyle: .allCalendars, eventStore: store)
        let delegate = CalendarDelegate()
        chooser.delegate = delegate
        chooser.showsDoneButton = true
        chooser.showsCancelButton = true
        chooser.loadViewIfNeeded()
        let table = try #require(chooser.view.subviews.compactMap { $0 as? UITableView }.first)
        let source = try #require(table.dataSource)
        #expect(source.tableView(table, numberOfRowsInSection: 0) == 1)
        let path = IndexPath(row: 0, section: 0)
        (table.delegate as? any UITableViewDelegate)?.tableView(table, didSelectRowAt: path)
        #expect(chooser.selectedCalendars.first?.title == "Practice")
        #expect(source.tableView(table, cellForRowAt: path).accessoryType == .checkmark)
        chooser._done()
        (table.delegate as? any UITableViewDelegate)?.tableView(table, didSelectRowAt: path)
        chooser._cancel()
        #expect(chooser.selectedCalendars.isEmpty)
    }
}
}

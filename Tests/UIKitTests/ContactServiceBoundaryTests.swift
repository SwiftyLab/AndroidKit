import Contacts
@testable import ContactsUI
import Foundation
import Testing
@testable import UIKit

extension SharedStateTests {
    @MainActor @Suite struct ContactServiceBoundaryTests {
        @Test func unlabeledContactDetailsLoseTheirActionTintWhenTheViewerGoesAway() throws {
            useTestFonts()
            let contact = CNMutableContact()
            contact.givenName = "Mika"
            contact.emailAddresses = [CNLabeledValue(label: nil, value: "mika@example.invalid" as NSString)]
            let rows: _ContactRows
            let table = UITableView(frame: .zero, style: .plain)
            do {
                let viewer = CNContactViewController(for: contact)
                defer { withExtendedLifetime(viewer) {} }
                viewer.allowsActions = true
                rows = _ContactRows(viewer: viewer)
                rows.reload()
                let path = try #require(rows.indexPath(key: CNContactEmailAddressesKey, identifier: nil))
                let cell = rows.tableView(table, cellForRowAt: path)
                #expect(cell.textLabel?.text == "other")
                #expect(cell.detailTextLabel?.textColor == UIColor.tintColor)
            }
            let path = try #require(rows.indexPath(key: CNContactEmailAddressesKey, identifier: nil))
            let detached = rows.tableView(table, cellForRowAt: path)
            #expect(rows.viewer == nil)
            #expect(detached.detailTextLabel?.text == "mika@example.invalid")
            let color = try #require(detached.detailTextLabel?.textColor)
            let traits = detached.traitCollection
            #expect(color.resolvedColor(with: traits) == UIColor.label.resolvedColor(with: traits))
        }
    }
}

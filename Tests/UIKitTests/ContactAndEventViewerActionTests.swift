import Foundation
import Testing
import UIKitPlatform
@testable import UIKit
import Contacts
@testable import ContactsUI
import EventKit
@testable import EventKitUI
@testable import PhotosUI

extension SharedStateTests {
    @MainActor @Suite struct ContactAndEventViewerActionTests {
        @Test func contactCardSuppressesExternalActionsButAllowsSavingAnUnknownContact() throws {
            useTestFonts()
            let fake = FakeSystemApps()
            SystemAppServicesOverride.services = fake
            defer { SystemAppServicesOverride.services = nil }
            let contact = CNMutableContact()
            contact.givenName = "Robin"
            contact.emailAddresses = [CNLabeledValue(label: CNLabelWork, value: "robin@example.invalid" as NSString)]
            let card = CNContactViewController(forUnknownContact: contact)
            card.allowsActions = false
            card.loadViewIfNeeded()
            let table = try #require(card.view.subviews.compactMap { $0 as? UITableView }.first)
            let rows = try #require(card._rows)
            let email = try #require(rows.indexPath(key: CNContactEmailAddressesKey, identifier: contact.emailAddresses[0].identifier))
            table.selectRow(at: email, animated: false, scrollPosition: .none)
            rows.tableView(table, didSelectRowAt: email)
            #expect(table.indexPathForSelectedRow == nil)
            #expect(fake.contactEdits.isEmpty)
            card.allowsActions = true
            let section = rows.sections.count - 1
            let actions = rows.sections[section]
            #expect(actions.count == 2)
            for index in actions.indices {
                rows.tableView(table, didSelectRowAt: IndexPath(row: index, section: section))
                #expect(fake.contactEdits.last?.0.givenName == "Robin")
                fake.contactEditDone?(.cancelled)
            }
            #expect(fake.contactEdits.map { $0.1 } == [.insert, .insertOrEdit])
        }

        @Test func calendarEventDeleteRequiresConfirmationAndCancellationPreservesTheRecord() throws {
            useTestFonts()
            let fake = FakeSystemApps()
            SystemAppServicesOverride.services = fake
            defer { SystemAppServicesOverride.services = nil }
            fake.calendarList = [CalendarInfo(identifier: "7", title: "Activities")]
            let store = EKEventStore()
            let event = EKEvent(eventStore: store)
            event.calendar = store.calendars(for: .event).first
            event.title = "Open practice"
            event.startDate = Date(timeIntervalSince1970: 40000)
            event.endDate = Date(timeIntervalSince1970: 40900)
            try store.save(event, span: .thisEvent)
            let identifier = try #require(event.eventIdentifier)
            let viewer = EKEventViewController()
            viewer.event = event
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 740))
            window.rootViewController = viewer
            window.isHidden = false
            defer {
                window.isHidden = true
                window.rootViewController = nil
            }
            window.layoutIfNeeded()
            let table = try #require(viewer.view.subviews.compactMap { $0 as? UITableView }.first)
            let rows = try #require(viewer._rows)
            rows.tableView(table, didSelectRowAt: IndexPath(row: 0, section: 0))
            #expect(viewer.presentedViewController == nil)
            let section = try #require(rows.sections.firstIndex { $0.first?.isDelete == true })
            rows.tableView(table, didSelectRowAt: IndexPath(row: 0, section: section))
            let sheet = try #require(viewer.presentedViewController as? UIAlertController)
            sheet._transitionCoordinator?.completeTransition(true)
            #expect(sheet.actions.map { $0.style } == [.destructive, .cancel])
            #expect(sheet.view.accessibilityPerformEscape())
            sheet._transitionCoordinator?.completeTransition(true)
            #expect(viewer.presentedViewController == nil)
            #expect(event.eventIdentifier == identifier)
            #expect(fake.removed.isEmpty)

            rows.tableView(table, didSelectRowAt: IndexPath(row: 0, section: section))
            let retry = try #require(viewer.presentedViewController as? UIAlertController)
            retry._transitionCoordinator?.completeTransition(true)
            let confirm = try #require(retry.actions.first { $0.style == .destructive })
            retry._perform(confirm)
            retry._transitionCoordinator?.completeTransition(true)
            #expect(fake.removed == [identifier])
        }

        private final class Playback: PHLivePhotoView {
            var requests: [PHLivePhotoViewPlaybackStyle] = []
            var stops = 0
            override func startPlayback(with playbackStyle: PHLivePhotoViewPlaybackStyle) {
                requests.append(playbackStyle)
            }
            override func stopPlayback() { stops += 1 }
        }

        @Test func pressingAndReleasingTheStillRequestsFullPlaybackUntilRelease() throws {
            for terminal: UIGestureRecognizer.State in [.ended, .cancelled] {
                let photo = Playback(frame: CGRect(x: 0, y: 0, width: 160, height: 120))
                let press = try #require(photo.playbackGestureRecognizer as? UILongPressGestureRecognizer)
                press.state = .began
                press.state = .changed
                #expect(photo.requests == [.full] && photo.stops == 0)
                press.state = terminal
                #expect(photo.stops == 1)
            }
        }
    }
}

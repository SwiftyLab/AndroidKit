import AVFoundation
import AVKit
import Contacts
import ContactsUI
import CoreLocation
import EventKit
import EventKitUI
import Foundation
import GLKit
import MapKit
import MessageUI
import Messages
import PassKit
import PhotosUI
import SafariServices
import UIKit

// Several of these controllers hand off to another app in viewDidAppear. Load them offscreen.
@MainActor
func testFrameworkControllers() throws {
    try testMediaControllers()
    try testContactControllers()
    try testCalendarControllers()
    try testMessagingControllers()
    try testWalletControllers()

    let place = MKMapItem(location: CLLocation(latitude: 41.88, longitude: -87.63), address: nil)
    place.name = "Art studio"
    let details = MKMapItemDetailViewController(mapItem: nil, displaysMap: false)
    details.loadViewIfNeeded()
    details.mapItem = place
    let stack = details.view.subviews.compactMap { $0 as? UIStackView }.first
    let title = stack?.arrangedSubviews.first as? UILabel
    details.mapItem = nil
    try check("Controllers.MKMapItemDetailViewController", title?.text == place.name
              && stack?.arrangedSubviews.isEmpty == true && details.navigationItem.rightBarButtonItem != nil)

    let config = SFSafariViewController.Configuration()
    config.barCollapsingEnabled = false
    let browser = SFSafariViewController(url: URL(string: "https://example.invalid/")!, configuration: config)
    browser.loadViewIfNeeded()
    config.barCollapsingEnabled = true
    browser.configuration.barCollapsingEnabled = true
    try check("Controllers.SFSafariViewController", !browser.configuration.barCollapsingEnabled
              && browser.view.bounds.size == UIScreen.main.bounds.size && browser.view.window == nil)
}

@MainActor
private func testMediaControllers() throws {
    let player = AVPlayerViewController()
    player.loadViewIfNeeded()
    player.videoGravity = .resizeAspectFill
    player.view.frame = CGRect(x: 0, y: 0, width: 320, height: 180)
    player.view.layoutIfNeeded()
    try check("Controllers.AVPlayerViewController", (player.view.layer as? AVPlayerLayer)?.videoGravity == .resizeAspectFill
              && player.contentOverlayView?.frame == player.view.bounds && player.contentOverlayView?.isUserInteractionEnabled == false)

    let call = AVPictureInPictureVideoCallViewController()
    call.loadViewIfNeeded()
    let source = AVPictureInPictureController.ContentSource(activeVideoCallSourceView: player.view, contentViewController: call)
    try check("Controllers.AVPictureInPictureVideoCallViewController", source.activeVideoCallContentViewController === call
              && source.activeVideoCallSourceView === player.view && source.playerLayer == nil && call.view.window == nil)

    let graphics = GLKViewController()
    graphics.isPaused = true
    graphics.preferredFramesPerSecond = 0
    graphics.loadViewIfNeeded()
    try check("Controllers.GLKViewController", (graphics.view as? GLKView)?.delegate === graphics
              && graphics.framesPerSecond == UIScreen.main.maximumFramesPerSecond && graphics.framesDisplayed == 0)

    var selection = PHPickerConfiguration()
    selection.filter = .videos
    selection.selection = .ordered
    selection.selectionLimit = 4
    let picker = PHPickerViewController(configuration: selection)
    picker.loadViewIfNeeded()
    selection.filter = .images
    try check("Controllers.PHPickerViewController", picker.configuration.filter == .videos
              && picker.configuration.selection == .ordered && picker.configuration.selectionLimit == 4
              && picker.view.bounds.size == UIScreen.main.bounds.size)
}

@MainActor
private func controllerTable(_ controller: UIViewController) -> UITableView? {
    controller.view.subviews.compactMap { $0 as? UITableView }.first
}

@MainActor
private func firstCell(_ controller: UIViewController) -> UITableViewCell? {
    guard let table = controllerTable(controller), table.numberOfSections > 0,
          table.numberOfRows(inSection: 0) > 0 else { return nil }
    return table.dataSource?.tableView(table, cellForRowAt: IndexPath(row: 0, section: 0))
}

@MainActor
private func testContactControllers() throws {
    let picker = CNContactPickerViewController()
    picker.displayedPropertyKeys = [CNContactEmailAddressesKey]
    picker.loadViewIfNeeded()
    try check("Controllers.CNContactPickerViewController", picker.modalPresentationStyle == .overFullScreen
              && picker.modalTransitionStyle == .crossDissolve && picker.view.backgroundColor != nil)

    let person = CNMutableContact()
    person.givenName = "Kit"
    let email = CNLabeledValue(label: CNLabelWork, value: "kit@example.invalid" as NSString)
    person.emailAddresses = [email]
    let card = CNContactViewController(for: person)
    card.loadViewIfNeeded()
    card.displayedPropertyKeys = picker.displayedPropertyKeys
    card.message = "Workshop host"
    card.highlightProperty(withKey: CNContactEmailAddressesKey, identifier: email.identifier)
    let header = firstCell(card)
    try check("Controllers.CNContactViewController", header?.textLabel?.text == person.givenName
              && header?.detailTextLabel?.text == card.message && controllerTable(card)?.indexPathForSelectedRow == IndexPath(row: 0, section: 1))
}

@MainActor
private func testCalendarControllers() throws {
    final class LocalStore: EKEventStore {
        lazy var calendar = EKCalendar(for: .event, eventStore: self)
        override func calendars(for entityType: EKEntityType) -> [EKCalendar] { [calendar] }
    }
    final class EditorDelegate: NSObject, EKEventEditViewDelegate {
        var actions: [EKEventEditViewAction] = []
        func eventEditViewController(_ controller: EKEventEditViewController, didCompleteWith action: EKEventEditViewAction) {
            actions.append(action)
        }
    }
    let store = LocalStore()
    store.calendar.title = "Workshops"
    let chooser = EKCalendarChooser(selectionStyle: .multiple, displayStyle: .allCalendars, eventStore: store)
    chooser.loadViewIfNeeded()
    chooser.showsDoneButton = true
    chooser.selectedCalendars = [store.calendar]
    let row = firstCell(chooser)
    try check("Controllers.EKCalendarChooser", row?.textLabel?.text == store.calendar.title
              && row?.accessoryType == .checkmark && chooser.navigationItem.rightBarButtonItem != nil)

    let event = EKEvent(eventStore: store)
    event.calendar = store.calendar
    event.title = "Printmaking"
    event.startDate = Date(timeIntervalSince1970: 1_800_000_000)
    event.endDate = event.startDate.addingTimeInterval(3600)
    let details = EKEventViewController()
    details.loadViewIfNeeded()
    details.event = event
    try check("Controllers.EKEventViewController", firstCell(details)?.textLabel?.text == event.title
              && (controllerTable(details)?.numberOfSections ?? 0) > 1)

    let editor = EKEventEditViewController()
    let delegate = EditorDelegate()
    editor.editViewDelegate = delegate
    editor.eventStore = store
    editor.event = event
    editor.loadViewIfNeeded()
    editor.cancelEditing()
    editor.cancelEditing()
    try check("Controllers.EKEventEditViewController", delegate.actions == [.canceled]
              && editor.isNavigationBarHidden && event.eventIdentifier == nil)
}

@MainActor
private func testMessagingControllers() throws {
    let app = MSMessagesAppViewController()
    app.loadViewIfNeeded()
    app.requestPresentationStyle(.compact)
    let size = CGSize(width: 240, height: 120)
    try check("Controllers.MSMessagesAppViewController", app.presentationStyle == .expanded && app.activeConversation == nil
              && app.contentSizeThatFits(size) == size && app.view.window == nil)

    let stickers = MSStickerBrowserViewController(stickerSize: .large)
    stickers.loadViewIfNeeded()
    let browser = stickers.stickerBrowserView
    try check("Controllers.MSStickerBrowserViewController", stickers.view === browser && browser.dataSource === stickers
              && browser.stickerSize == .large && stickers.numberOfStickers(in: browser) == 0)

    let mail = MFMailComposeViewController()
    mail.setToRecipients(["kit@example.invalid"])
    mail.setSubject("Class notes")
    mail.setMessageBody("See the attached schedule.", isHTML: false)
    mail.addAttachmentData(Data("Friday".utf8), mimeType: "text/plain", fileName: "schedule.txt")
    mail.loadViewIfNeeded()
    try check("Controllers.MFMailComposeViewController", mail.isNavigationBarHidden && mail.modalPresentationStyle == .overFullScreen
              && mail.modalTransitionStyle == .crossDissolve && mail.view.backgroundColor != nil)

    let message = MFMessageComposeViewController()
    message.body = "Class starts at noon"
    message.loadViewIfNeeded()
    let attached = message.addAttachmentData(Data("Friday".utf8), typeIdentifier: "public.plain-text", filename: "schedule.txt")
    try check("Controllers.MFMessageComposeViewController", !attached && message.attachments == nil
              && message.body == "Class starts at noon" && message.isNavigationBarHidden)
}

@MainActor
private func testWalletControllers() throws {
    // Rejection of an invalid pass must also work on emulators without a wallet app.
    try check("Controllers.PKAddPassesViewController", PKAddPassesViewController(passes: []) == nil
              && PKAddPassesViewController(passesData: [Data("invalid".utf8)]) == nil
              && PKAddPassesViewController.canAddPasses() == PKPassLibrary.isPassLibraryAvailable())

    let payout = PKDisbursementRequest(merchantIdentifier: "merchant.example", currency: Locale.Currency("usd"),
                                       region: Locale.Region("us"), supportedNetworks: [.visa], merchantCapabilities: [],
                                       summaryItems: [PKDisbursementSummaryItem(label: "Refund", amount: NSDecimalNumber(string: "5"))])
    let sheet = PKPaymentAuthorizationViewController(disbursementRequest: payout)
    sheet.loadViewIfNeeded()
    try check("Controllers.PKPaymentAuthorizationViewController", sheet.modalPresentationStyle == .overFullScreen
              && sheet.modalTransitionStyle == .crossDissolve && sheet.view.backgroundColor != nil
              && PKPaymentAuthorizationViewController(paymentRequest: PKPaymentRequest()) == nil)
}

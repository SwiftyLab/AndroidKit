import UIKit
import AdSupport
import AppTrackingTransparency
import Contacts
import ContactsUI
import DeveloperToolsSupport
import DeviceCheck
import EventKit
import EventKitUI
import LinkPresentation
import UserNotifications
import UserNotificationsUI

extension FrameworkDemo {
    /// This group's demos, listed on the Frameworks screen.
    @MainActor static var small1: [FrameworkDemo] {
        [
            FrameworkDemo(title: "Tracking and advertising ID", subtitle: "AppTrackingTransparency, AdSupport") { TrackingDemo() },
            FrameworkDemo(title: "Device attestation", subtitle: "DeviceCheck") { DeviceCheckDemo() },
            FrameworkDemo(title: "Link previews", subtitle: "LinkPresentation: LPMetadataProvider, LPLinkView") { LinkPreviewDemo() },
            FrameworkDemo(title: "Link metadata values", subtitle: "LinkPresentation: LinkMetadata, Codable") { LinkMetadataDemo() },
            FrameworkDemo(title: "Calendar chooser", subtitle: "EventKitUI: EKCalendarChooser") { CalendarChooserDemo() },
            FrameworkDemo(title: "Event details", subtitle: "EventKitUI: EKEventViewController") { EventViewerDemo() },
            FrameworkDemo(title: "Contact card", subtitle: "ContactsUI: CNContactViewController") { ContactCardDemo() },
            FrameworkDemo(title: "Notification content extension", subtitle: "UserNotificationsUI") { ContentExtensionDemo() },
            FrameworkDemo(title: "Library items and resources", subtitle: "DeveloperToolsSupport") { LibraryItemsDemo() },
        ]
    }
}

// MARK: - AppTrackingTransparency and AdSupport

private func describe(_ status: ATTrackingManager.AuthorizationStatus) -> String {
    switch status {
    case .notDetermined: return "not determined"
    case .restricted: return "restricted"
    case .denied: return "denied"
    case .authorized: return "authorized"
    @unknown default: return "unknown"
    }
}

private final class TrackingDemo: Small1DemoScreen {
    private var status: UILabel!
    private var identifier: UILabel!

    override func build() {
        addLabel("Whether the app may track the user, and the advertising identifier it gets.", style: .subheadline,
                 color: .secondaryLabel)
        status = addResult()
        identifier = addResult()
        addButton("Request tracking authorization") { [weak self] in
            Task { @MainActor in
                let answer = await ATTrackingManager.requestTrackingAuthorization()
                self?.refresh(asked: "Asked: \(describe(answer))")
            }
        }
        addButton("Request with the expanded prompt") { [weak self] in
            if #available(iOS 27.2, *) {
                ATTrackingManager.requestTrackingAuthorization(preferExpandedInterface: true, additionalInformationAction: {
                    print("The user asked to learn more about tracking")
                }) { answer in
                    DispatchQueue.main.async { self?.refresh(asked: "Asked (expanded): \(describe(answer))") }
                }
            } else {
                self?.refresh(asked: "The expanded prompt needs iOS 27.2")
            }
        }
        refresh(asked: nil)
    }

    private func refresh(asked: String?) {
        let current = "Status: \(describe(ATTrackingManager.trackingAuthorizationStatus))"
        status.text = asked.map { "\($0)\n\(current)" } ?? current
        identifier.text = "Advertising ID: \(ASIdentifierManager.shared().advertisingIdentifier.uuidString)"
    }
}

// MARK: - DeviceCheck

private final class DeviceCheckDemo: Small1DemoScreen {
    override func build() {
        addLabel("Device tokens from Play Integrity when the app depends on its library, and App Attest keys from the Android Keystore.", style: .subheadline,
                 color: .secondaryLabel)
        addLabel("DCDevice supported: \(DCDevice.current.isSupported)")
        addLabel("App Attest supported: \(DCAppAttestService.shared.isSupported)")
        let result = addResult()
        addButton("Generate a device token") {
            DCDevice.current.generateToken { token, error in
                let text = token.map { "Token: \($0.count) bytes" } ?? "Token failed: \(Self.describe(error))"
                DispatchQueue.main.async { result.text = text }
            }
        }
        addButton("Generate and attest a key") {
            Task { @MainActor in
                do {
                    let key = try await DCAppAttestService.shared.generateKey()
                    let attestation = try await DCAppAttestService.shared.attestKey(key, clientDataHash: Data(repeating: 7, count: 32))
                    result.text = "Key \(key): attestation of \(attestation.count) bytes"
                } catch {
                    result.text = "App Attest failed: \(Self.describe(error))"
                }
            }
        }
    }

    nonisolated private static func describe(_ error: (any Error)?) -> String {
        guard let error else { return "no error" }
        if let error = error as? DCError {
            switch error.code {
            case .featureUnsupported: return "feature unsupported (DCError)"
            case .serverUnavailable: return "server unavailable (DCError)"
            default: return "DCError \(error.code.rawValue)"
            }
        }
        return error.localizedDescription
    }
}

// MARK: - LinkPresentation

/// Carries a fetch's results to the main queue.
private struct MetadataBox: @unchecked Sendable { let metadata: LPLinkMetadata? }
private struct ImageBox: @unchecked Sendable { let image: UIImage? }

private final class LinkPreviewDemo: Small1DemoScreen {
    private let field = UITextField()
    private var result: UILabel!
    private let imageView = UIImageView()
    private var linkView: LPLinkView?
    private var provider: LPMetadataProvider?

    override func build() {
        addLabel("Fetches a page and reads its title, image and icon.", style: .subheadline, color: .secondaryLabel)
        field.borderStyle = .roundedRect
        field.text = "https://www.swift.org"
        field.keyboardType = .URL
        field.autocapitalizationType = .none
        stack.addArrangedSubview(field)
        addButton("Fetch metadata") { [weak self] in self?.fetch() }
        addButton("Cancel") { [weak self] in self?.provider?.cancel() }
        result = addResult()
        imageView.contentMode = .scaleAspectFit
        imageView.heightAnchor.constraint(equalToConstant: 140).isActive = true
        stack.addArrangedSubview(imageView)
    }

    private func fetch() {
        guard let url = URL(string: field.text ?? "") else {
            result.text = "Not a URL"
            return
        }
        let provider = LPMetadataProvider()
        provider.timeout = 15
        self.provider = provider
        result.text = "Fetching…"
        imageView.image = nil
        provider.startFetchingMetadata(for: url) { [weak self] metadata, error in
            let item = MetadataBox(metadata: metadata)
            let screen = self
            DispatchQueue.main.async { screen?.show(item.metadata, error) }
        }
    }

    private func show(_ metadata: LPLinkMetadata?, _ error: (any Error)?) {
        guard let metadata else {
            if let error = error as? LPError {
                result.text = "LPError \(error.code.rawValue): \(error.localizedDescription)"
            } else {
                result.text = "Failed: \(error?.localizedDescription ?? "unknown")"
            }
            return
        }
        result.text = """
            Title: \(metadata.title ?? "none")
            URL: \(metadata.url?.absoluteString ?? "none")
            Image: \(metadata.imageProvider == nil ? "no" : "yes"), icon: \(metadata.iconProvider == nil ? "no" : "yes")
            Video: \(metadata.remoteVideoURL?.absoluteString ?? "none")
            """
        linkView?.removeFromSuperview()
        let card = LPLinkView(metadata: metadata)
        card.heightAnchor.constraint(equalToConstant: 120).isActive = true
        stack.addArrangedSubview(card)
        linkView = card
        if let image = metadata.imageProvider ?? metadata.iconProvider, image.canLoadObject(ofClass: UIImage.self) {
            _ = image.loadObject(ofClass: UIImage.self) { [weak self] object, _ in
                let loaded = ImageBox(image: object as? UIImage)
                let screen = self
                DispatchQueue.main.async { screen?.imageView.image = loaded.image }
            }
        }
    }
}

private final class LinkMetadataDemo: Small1DemoScreen {
    override func build() {
        addLabel("Link metadata as a value: fetched, encoded to JSON and decoded again.", style: .subheadline, color: .secondaryLabel)
        let result = addResult()
        addButton("Fetch as LinkMetadata") {
            guard #available(iOS 26.4, *) else {
                result.text = "LinkMetadata needs iOS 26.4"
                return
            }
            result.text = "Fetching…"
            Task { @MainActor in
                do {
                    let metadata = try await LinkMetadata(fetching: URL(string: "https://www.swift.org")!, timeout: .seconds(15))
                    let json = try JSONEncoder().encode(metadata)
                    let decoded = try JSONDecoder().decode(LinkMetadata.self, from: json)
                    result.text = """
                        Title: \(metadata.title ?? "none")
                        URL: \(metadata.url.absoluteString)
                        JSON: \(json.count) bytes, decoded title: \(decoded.title ?? "none")
                        """
                } catch {
                    result.text = "Failed: \(error.localizedDescription)"
                }
            }
        }
        addButton("Convert an LPLinkMetadata") {
            guard #available(iOS 26.4, *) else { return }
            let source = LPLinkMetadata()
            source.originalURL = URL(string: "https://example.com/short")
            source.url = URL(string: "https://example.com/article")
            source.title = "Made by hand"
            if let value = LinkMetadata(source) {
                result.text = "Converted: \(value.title ?? "") at \(value.url.absoluteString), from \(value.originalURL.absoluteString)"
            }
        }
    }
}

// MARK: - EventKitUI

private final class CalendarChooserDemo: Small1DemoScreen, EKCalendarChooserDelegate {
    private let store = EKEventStore()
    private var result: UILabel!
    private var picked: Set<EKCalendar> = []

    override func build() {
        addLabel("Pick calendars from a list of the device's calendars.", style: .subheadline, color: .secondaryLabel)
        result = addResult()
        addButton("Allow calendar access") { [weak self] in
            self?.store.requestFullAccessToEvents { granted, _ in
                DispatchQueue.main.async { self?.result.text = granted ? "Calendar access granted" : "Calendar access denied" }
            }
        }
        addButton("Choose calendars (several)") { [weak self] in self?.choose(.multiple, .allCalendars) }
        addButton("Choose one writable calendar") { [weak self] in self?.choose(.single, .writableCalendarsOnly) }
    }

    private func choose(_ selection: EKCalendarChooserSelectionStyle, _ display: EKCalendarChooserDisplayStyle) {
        let chooser = EKCalendarChooser(selectionStyle: selection, displayStyle: display, entityType: .event, eventStore: store)
        chooser.showsDoneButton = true
        chooser.showsCancelButton = true
        chooser.selectedCalendars = picked
        chooser.delegate = self
        present(UINavigationController(rootViewController: chooser), animated: true)
    }

    func calendarChooserSelectionDidChange(_ calendarChooser: EKCalendarChooser) {
        result.text = "Selected: \(calendarChooser.selectedCalendars.map(\.title).sorted().joined(separator: ", "))"
    }

    func calendarChooserDidFinish(_ calendarChooser: EKCalendarChooser) {
        picked = calendarChooser.selectedCalendars
        result.text = "Chose: \(picked.map(\.title).sorted().joined(separator: ", "))"
        calendarChooser.dismiss(animated: true)
    }

    func calendarChooserDidCancel(_ calendarChooser: EKCalendarChooser) {
        result.text = "Cancelled"
        calendarChooser.dismiss(animated: true)
    }
}

private final class EventViewerDemo: Small1DemoScreen, EKEventViewDelegate, EKEventEditViewDelegate {
    private let store = EKEventStore()
    private var result: UILabel!

    override func build() {
        addLabel("Show an event's details; a saved one can be deleted from them.", style: .subheadline, color: .secondaryLabel)
        result = addResult()
        addButton("Allow calendar access") { [weak self] in
            self?.store.requestFullAccessToEvents { granted, _ in
                DispatchQueue.main.async { self?.result.text = granted ? "Calendar access granted" : "Calendar access denied" }
            }
        }
        addButton("Show a draft event") { [weak self] in
            guard let self else { return }
            self.show(self.makeEvent(title: "Coffee with a friend"))
        }
        addButton("Save an event, then show it") { [weak self] in
            guard let self else { return }
            let event = self.makeEvent(title: "Team lunch")
            do {
                try self.store.save(event, span: .thisEvent)
                self.result.text = "Saved with identifier \(event.eventIdentifier ?? "none")"
                self.show(event)
            } catch {
                self.result.text = "Couldn't save: \(error.localizedDescription)"
            }
        }
        addButton("New event in the calendar app") { [weak self] in
            guard let self else { return }
            let editor = EKEventEditViewController()
            editor.eventStore = self.store
            editor.event = self.makeEvent(title: "Planning")
            editor.editViewDelegate = self
            self.present(editor, animated: true)
        }
    }

    private func makeEvent(title: String) -> EKEvent {
        let event = EKEvent(eventStore: store)
        event.title = title
        event.location = "Main Street 1"
        event.notes = "Made by the HelloUIKit demo"
        event.url = URL(string: "https://example.com/event")
        event.startDate = Date().addingTimeInterval(60 * 60)
        event.endDate = event.startDate.addingTimeInterval(45 * 60)
        event.calendar = store.defaultCalendarForNewEvents
        return event
    }

    private func show(_ event: EKEvent) {
        let viewer = EKEventViewController()
        viewer.event = event
        viewer.allowsEditing = true
        viewer.delegate = self
        present(UINavigationController(rootViewController: viewer), animated: true)
    }

    func eventViewController(_ controller: EKEventViewController, didCompleteWith action: EKEventViewAction) {
        switch action {
        case .done: result.text = "Viewer: done"
        case .responded: result.text = "Viewer: responded"
        case .deleted: result.text = "Viewer: deleted the event"
        @unknown default: result.text = "Viewer: \(action.rawValue)"
        }
        controller.dismiss(animated: true)
    }

    func eventEditViewController(_ controller: EKEventEditViewController, didCompleteWith action: EKEventEditViewAction) {
        switch action {
        case .saved: result.text = "Editor: saved"
        case .canceled: result.text = "Editor: cancelled"
        case .deleted: result.text = "Editor: deleted"
        @unknown default: result.text = "Editor: \(action.rawValue)"
        }
        controller.dismiss(animated: true)
    }
}

// MARK: - ContactsUI

private final class ContactCardDemo: Small1DemoScreen, CNContactViewControllerDelegate, CNContactPickerDelegate {
    private var result: UILabel!

    override func build() {
        addLabel("Contact cards; saving goes through the contacts app.", style: .subheadline, color: .secondaryLabel)
        result = addResult()
        addButton("Card for an unknown caller") { [weak self] in
            guard let self else { return }
            let card = CNContactViewController(forUnknownContact: Self.sample())
            card.alternateName = "Unknown caller"
            card.message = "Called this morning"
            card.delegate = self
            self.navigationController?.pushViewController(card, animated: true)
        }
        addButton("New contact") { [weak self] in
            guard let self else { return }
            let card = CNContactViewController(forNewContact: Self.sample())
            card.delegate = self
            self.present(UINavigationController(rootViewController: card), animated: true)
        }
        addButton("Pick a contact, then show its card") { [weak self] in
            guard let self else { return }
            let picker = CNContactPickerViewController()
            picker.delegate = self
            self.present(picker, animated: true)
        }
    }

    private static func sample() -> CNMutableContact {
        let contact = CNMutableContact()
        contact.givenName = "Robin"
        contact.familyName = "Example"
        contact.organizationName = "Example Bakery"
        contact.phoneNumbers = [CNLabeledValue(label: CNLabelPhoneNumberMobile, value: CNPhoneNumber(stringValue: "+1 555 0123"))]
        contact.emailAddresses = [CNLabeledValue(label: CNLabelWork, value: "robin@example.com" as NSString)]
        contact.urlAddresses = [CNLabeledValue(label: CNLabelURLAddressHomePage, value: "https://example.com" as NSString)]
        return contact
    }

    func contactViewController(_ viewController: CNContactViewController, didCompleteWith contact: CNContact?) {
        if let contact {
            result.text = "Saved \(contact.givenName) \(contact.familyName) (\(contact.phoneNumbers.count) numbers)"
        } else {
            result.text = "Not saved"
        }
        if viewController.navigationController?.presentingViewController != nil { viewController.dismiss(animated: true) }
    }

    func contactPicker(_ picker: CNContactPickerViewController, didSelect contact: CNContact) {
        let card = CNContactViewController(for: contact)
        card.delegate = self
        card.highlightProperty(withKey: CNContactPhoneNumbersKey, identifier: nil)
        navigationController?.pushViewController(card, animated: true)
    }

    func contactPickerDidCancel(_ picker: CNContactPickerViewController) {
        result.text = "Picker cancelled"
    }
}

// MARK: - UserNotificationsUI

/// A content extension's view controller. Android never shows one for a notification; the demo reads its defaults.
private final class SampleContentExtension: UIViewController, UNNotificationContentExtension {
    func didReceive(_ notification: UNNotification) {}
}

private final class ContentExtensionDemo: Small1DemoScreen {
    override func build() {
        addLabel("Content extensions draw a notification's expanded view on iOS. Code shared with one compiles here.",
                 style: .subheadline, color: .secondaryLabel)
        addLabel("Content extensions supported: \(UNUserNotificationCenter.current().supportsContentExtensions)")
        let sample = SampleContentExtension()
        addLabel("Default media button: \(sample.mediaPlayPauseButtonType == .none ? "none" : "shown")")
        let context = NSExtensionContext()
        context.notificationActions = [UNNotificationAction(identifier: "reply", title: "Reply", options: [])]
        addLabel("Extension actions kept: \(context.notificationActions.map(\.title).joined(separator: ", "))")
        let result = addResult()
        addButton("Open a URL through the extension context") {
            context.open(URL(string: "https://www.swift.org")!) { opened in
                DispatchQueue.main.async { result.text = opened ? "An app opened the URL" : "No app opened the URL" }
            }
        }
    }
}

// MARK: - DeveloperToolsSupport

private struct BadgeSnippet {}

/// Lists a view for Xcode's library; Xcode reads it from the source.
private struct DemoLibrary: LibraryContentProvider {
    @LibraryContentBuilder var views: [LibraryItem] {
        LibraryItem(BadgeSnippet(), title: "Badge", category: .control)
        LibraryItem(BadgeSnippet(), visible: false, title: "Hidden badge", category: .other)
    }
}

private final class LibraryItemsDemo: Small1DemoScreen {
    override func build() {
        addLabel("Library items and asset resources are plain values; previews never run.", style: .subheadline,
                 color: .secondaryLabel)
        addLabel("Library items listed: \(DemoLibrary().views.count)")
        let accent = ColorResource(name: "AccentColor", bundle: .main)
        let logos = Set([ImageResource(name: "Logo", bundle: .main), ImageResource(name: "Logo", bundle: .main)])
        addLabel("The same color resource twice is equal: \(accent == ColorResource(name: "AccentColor", bundle: .main))")
        addLabel("Two equal image resources in a set: \(logos.count)")
    }
}

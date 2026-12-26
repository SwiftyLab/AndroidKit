import UIKit
import UserNotifications

/// Asks for permission, schedules notifications with actions and a reply field, lists what's pending and shows the
/// responses that come back.
final class MediaUINotificationsDemoViewController: MediaUIDemoBase, UNUserNotificationCenterDelegate {
    private static let category = "demo.reminder"
    private let center = UNUserNotificationCenter.current()
    private var statusLabel = UILabel()
    private var pendingLabel = UILabel()
    private var responseLabel = UILabel()
    private weak var previousDelegate: (any UNUserNotificationCenterDelegate)?
    private var delay = 5

    override func viewDidLoad() {
        super.viewDidLoad()
        header("Permission")
        statusLabel = note("Checking…")
        button("Ask for permission") { [weak self] in self?.askPermission() }

        header("Schedule")
        let stepperLabel = UILabel()
        let stepper = UIStepper()
        stepper.minimumValue = 1
        stepper.maximumValue = 60
        stepper.value = Double(delay)
        stepperLabel.text = "Deliver in \(delay) s"
        stepper.addAction(UIAction { [weak self] action in
            guard let self, let stepper = action.sender as? UIStepper else { return }
            self.delay = Int(stepper.value)
            stepperLabel.text = "Deliver in \(self.delay) s"
        }, for: .valueChanged)
        let row = UIStackView(arrangedSubviews: [stepperLabel, stepper])
        row.distribution = .equalSpacing
        stack.addArrangedSubview(row)
        button("Schedule a reminder with actions") { [weak self] in self?.schedule() }
        note("Leave the app (or stay: the delegate shows it as a banner) and try the Done and Reply buttons on the notification.")
        button("Cancel all pending") { [weak self] in
            self?.center.removeAllPendingNotificationRequests()
            self?.refreshPending()
        }
        pendingLabel = note()

        header("Responses")
        responseLabel = note("No response yet.")

        let format = NSString.localizedUserNotificationString(forKey: "%@ has %d new items", arguments: ["Inbox", 3])
        note("localizedUserNotificationString: \(format)")
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        previousDelegate = center.delegate
        center.delegate = self
        let done = UNNotificationAction(identifier: "done", title: "Done", options: [])
        let open = UNNotificationAction(identifier: "open", title: "Open", options: .foreground)
        let reply = UNTextInputNotificationAction(identifier: "reply", title: "Reply", options: [],
                                                  textInputButtonTitle: "Send", textInputPlaceholder: "Your answer")
        center.setNotificationCategories([
            UNNotificationCategory(identifier: Self.category, actions: [done, reply, open], intentIdentifiers: [],
                                   options: .customDismissAction),
        ])
        refreshStatus()
        refreshPending()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if center.delegate === self { center.delegate = previousDelegate }
    }

    private func refreshStatus() {
        center.getNotificationSettings { [weak self] settings in
            let text: String
            switch settings.authorizationStatus {
            case .notDetermined: text = "Not asked yet."
            case .denied: text = "Denied: turn notifications on in Settings."
            case .authorized: text = "Authorized (alerts: \(settings.alertSetting == .enabled ? "on" : "off"), sounds: \(settings.soundSetting == .enabled ? "on" : "off"))."
            case .provisional: text = "Provisional."
            case .ephemeral: text = "Ephemeral."
            @unknown default: text = "Unknown."
            }
            DispatchQueue.main.async { self?.statusLabel.text = text }
        }
    }

    private func refreshPending() {
        center.getPendingNotificationRequests { [weak self] requests in
            let text = requests.isEmpty ? "Nothing pending." : "Pending: " + requests.map(\.content.title).joined(separator: ", ")
            DispatchQueue.main.async { self?.pendingLabel.text = text }
        }
    }

    private func askPermission() {
        center.requestAuthorization(options: [.alert, .sound, .badge]) { [weak self] granted, error in
            DispatchQueue.main.async {
                self?.statusLabel.text = granted ? "Granted." : "Not granted\(error.map { ": \($0.localizedDescription)" } ?? ".")"
                self?.refreshStatus()
            }
        }
    }

    private func schedule() {
        let content = UNMutableNotificationContent()
        content.title = "Reminder \(Date().formatted(date: .omitted, time: .standard))"
        content.subtitle = "From the notifications demo"
        content.body = "Tap Done, reply, or open the app."
        content.sound = .default
        content.categoryIdentifier = Self.category
        content.userInfo = ["scheduledAt": Date().timeIntervalSince1970]
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: TimeInterval(delay), repeats: false)
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: trigger)
        center.add(request) { [weak self] error in
            DispatchQueue.main.async {
                if let error { self?.pendingLabel.text = "Couldn't schedule: \(error.localizedDescription)" }
                self?.refreshPending()
            }
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        let title = notification.request.content.title
        Task { @MainActor [weak self] in
            self?.responseLabel.text = "Delivered in front: \(title)"
            self?.refreshPending()
        }
        completionHandler([.banner, .sound, .list])
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        var text: String
        switch response.actionIdentifier {
        case UNNotificationDefaultActionIdentifier: text = "Tapped the notification"
        case UNNotificationDismissActionIdentifier: text = "Dismissed it"
        default: text = "Chose \(response.actionIdentifier)"
        }
        if let reply = response as? UNTextInputNotificationResponse { text += ": \"\(reply.userText)\"" }
        text += " (\(response.notification.request.content.title))"
        let message = text
        Task { @MainActor [weak self] in
            self?.responseLabel.text = message
            self?.refreshPending()
        }
        completionHandler()
    }
}

import OSLog
import UIKit

/// Where each check reports: a logcat line under the `HelloUIKit` tag that reads
/// `[smoke] <check> PASS|FAIL|INFO <detail>`, and the check's row in the list.
enum Smoke {
    enum Outcome: String { case pass = "PASS", fail = "FAIL", info = "INFO" }

    static let logger = Logger(subsystem: "HelloUIKit", category: "smoke")
    static let changed = Notification.Name("HelloUIKit.resultChanged")
    @MainActor static var results: [String: (Outcome, String)] = [:]

    static func log(_ check: String, _ outcome: Outcome, _ detail: String) {
        switch outcome {
        case .fail: logger.error("\(check, privacy: .public) FAIL \(detail, privacy: .public)")
        default: logger.info("\(check, privacy: .public) \(outcome.rawValue, privacy: .public) \(detail, privacy: .public)")
        }
        Task { @MainActor in
            if outcome != .info || results[check] == nil { results[check] = (outcome, detail) }
            NotificationCenter.default.post(name: changed, object: check)
        }
    }
}

/// The list of checks. Tapping a row runs its check; the row shows the last result.
final class ChecksViewController: UITableViewController {
    struct Check {
        let name: String
        let title: String
        /// Runs when the Checks screen first opens, as it asks for nothing and shows nothing.
        let automatic: Bool
        let run: @MainActor (ChecksViewController) -> Void
    }

    /// The query of the URL that ran the current check, if any.
    var parameters: [String: String] = [:]

    var checks: [Check] { Self.all }

    /// Every check, in the list's order.
    static let all: [Check] = [
        Check(name: "oslog", title: "OSLog and os_log to logcat", automatic: true) { _ in OSLogCheck.run() },
        Check(name: "crypto", title: "CryptoKit and CommonCrypto hashes", automatic: true) { _ in CryptoCheck.run() },
        Check(name: "locale", title: "Locale.current follows the device", automatic: true) { _ in LocaleCheck.run() },
        Check(name: "keychain", title: "Keychain items across launches", automatic: true) { _ in KeychainCheck.run() },
        Check(name: "network", title: "NWPathMonitor", automatic: true) { _ in NetworkCheck.shared.run() },
        Check(name: "urlsession", title: "URLSession over HTTPS", automatic: true) { _ in URLSessionCheck.run() },
        Check(name: "avplayer", title: "AVPlayer plays a generated sound", automatic: true) { _ in PlayerCheck.shared.run() },
        Check(name: "location", title: "CoreLocation: authorize, locate, geocode", automatic: false) { _ in LocationCheck.shared.run() },
        Check(name: "notifications", title: "UserNotifications with an action", automatic: false) { _ in NotificationsCheck.shared.run() },
        Check(name: "webkit", title: "WKWebView: load, script, messages", automatic: false) {
            $0.push(WebKitCheckViewController(url: $0.parameters["url"].flatMap(URL.init(string:))))
        },
        Check(name: "safari", title: "SFSafariViewController", automatic: false) { SafariCheck.shared.run(from: $0) },
        Check(name: "map", title: "MKMapView tiles", automatic: false) { $0.push(MapCheckViewController(tileTemplate: $0.parameters["tiles"])) },
        Check(name: "swiftui", title: "SwiftUI in a UIHostingController", automatic: false) { $0.push(SwiftUICheck.make()) },
        Check(name: "photos", title: "Photos authorization and PHPicker", automatic: false) { PhotosCheck.shared.run(from: $0) },
        Check(name: "imagepicker", title: "UIImagePickerController", automatic: false) { PhotosCheck.shared.runImagePicker(from: $0) },
        Check(name: "avkit", title: "AVPlayerViewController", automatic: false) { PlayerCheck.shared.present(from: $0) },
    ]

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Checks"
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "check")
        observer = NotificationCenter.default.addObserver(forName: Smoke.changed, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.tableView.reloadData() }
        }
        if !Self.ranAutomatic {
            Self.ranAutomatic = true
            runAutomatic()
        }
    }

    /// The automatic checks run once a launch, the first time the screen opens, rather than at launch, so opening
    /// the app for the other demos plays no sound and makes no request.
    private static var ranAutomatic = false

    private var observer: NSObjectProtocol?

    func runAutomatic() {
        for check in checks where check.automatic { check.run(self) }
    }

    func run(named name: String, parameters: [String: String] = [:]) -> Bool {
        self.parameters = parameters
        defer { self.parameters = [:] }
        guard let check = checks.first(where: { $0.name == name }) else {
            Smoke.log(name, .fail, "no such check")
            return false
        }
        if navigationController?.topViewController !== self || presentedViewController != nil {
            dismiss(animated: false)
            navigationController?.popToViewController(self, animated: false)
        }
        check.run(self)
        return true
    }

    func push(_ controller: UIViewController) {
        navigationController?.pushViewController(controller, animated: true)
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { checks.count }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let check = checks[indexPath.row]
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: "check")
        cell.textLabel?.text = check.title
        if let (outcome, detail) = Smoke.results[check.name] {
            cell.detailTextLabel?.text = "\(outcome.rawValue): \(detail)"
            cell.detailTextLabel?.textColor = outcome == .fail ? .systemRed : outcome == .pass ? .systemGreen : .secondaryLabel
        } else {
            cell.detailTextLabel?.text = check.automatic ? "running" : "tap to run"
            cell.detailTextLabel?.textColor = .secondaryLabel
        }
        cell.detailTextLabel?.numberOfLines = 0
        cell.accessibilityIdentifier = check.name
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        checks[indexPath.row].run(self)
    }
}

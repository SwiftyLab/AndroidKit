import UIKit

/// A screen that shows a framework other than UIKit at work, listed on the Frameworks screen.
struct FrameworkDemo {
    let title: String
    let subtitle: String
    let make: @MainActor () -> UIViewController
}

extension FrameworkDemo {
    /// Every framework demo by group, smallest frameworks first. Each group's demos are in its own file.
    @MainActor static var sections: [(title: String, demos: [FrameworkDemo])] {
        [
            ("Ads, tracking, attestation and links", small1),
            ("Age range, compression, mail and logging", small2),
            ("Safari, Messages, symbols and telephony", small3),
            ("Photo picker, notifications and video player", mediaUI),
            ("Widgets and accessibility", widgetsAccessibility),
            ("Calendars and location", places),
            ("GLKit and Spotlight", glSpotlight),
            ("Contacts and photos", contactsPhotos),
            ("CryptoKit and Core Image", cryptoImage),
            ("MetricKit and maps", metricsMaps),
            ("Apple Pay and Wallet", passKit),
            ("Keychain and certificates", security),
            ("Combine and web views", combineWebKit),
            ("Core Data", coreData),
            ("StoreKit", storeKit),
            ("Google Play libraries", playLibraries),
            ("Network", network),
            ("Intents", intents),
            ("Core Text", coreText),
            ("Core Media", coreMedia),
            ("App Intents", appIntents),
            ("SwiftUI: views and modifiers", swiftUIViews),
            ("SwiftUI: controls, text and containers", swiftUIControls),
            ("SwiftUI: graphics, animation and layout", swiftUIGraphics),
            ("AVFoundation: assets and playback", avFoundationAssets),
            ("AVFoundation: capture and audio", avFoundationCapture),
        ].filter { !$0.demos.isEmpty }
    }
}

/// Lists the framework demos by group; a row pushes its demo.
final class FrameworksViewController: UITableViewController {
    private let sections = FrameworkDemo.sections

    init() { super.init(style: .insetGrouped) }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Frameworks"
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "demo")
    }

    override func numberOfSections(in tableView: UITableView) -> Int { sections.count }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        sections[section].demos.count
    }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        sections[section].title
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "demo", for: indexPath)
        let demo = sections[indexPath.section].demos[indexPath.row]
        var content = cell.defaultContentConfiguration()
        content.text = demo.title
        content.secondaryText = demo.subtitle
        cell.contentConfiguration = content
        cell.accessoryType = .disclosureIndicator
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        navigationController?.pushViewController(demoController(at: indexPath), animated: true)
    }

    /// The screen of the demo at `indexPath`, titled with the demo's name if it has no title of its own.
    func demoController(at indexPath: IndexPath) -> UIViewController {
        let demo = sections[indexPath.section].demos[indexPath.row]
        let controller = demo.make()
        if controller.title == nil { controller.title = demo.title }
        return controller
    }
}

import Network
import UIKit

extension FrameworkDemo {
    /// This group's demos, listed on the Frameworks screen.
    @MainActor static var network: [FrameworkDemo] {
        [
            FrameworkDemo(title: "Path monitor", subtitle: "NWPathMonitor: the network, live") { NetworkPathDemoViewController() },
            FrameworkDemo(title: "TCP and UDP echo", subtitle: "NWListener and NWConnection on this device") { NetworkEchoDemoViewController() },
            FrameworkDemo(title: "TLS request", subtitle: "NWConnection with NWParameters.tls to a web server") { NetworkTLSDemoViewController() },
            FrameworkDemo(title: "WebSocket chat", subtitle: "NWProtocolWebSocket: a local server and client") { NetworkWebSocketDemoViewController() },
            FrameworkDemo(title: "Structured API", subtitle: "NetworkListener, NetworkConnection, TLV, Coder, multicast, nw_*") { NetworkStructuredDemoViewController() },
            FrameworkDemo(title: "Addresses and TXT records", subtitle: "IPv4Address, IPv6Address, NWEndpoint, NWTXTRecord") { NetworkValuesDemoViewController() },
            FrameworkDemo(title: "Bonjour", subtitle: "NWListener.service, NWBrowser with TXT records, connecting to a service") { NetworkBonjourDemoViewController() },
        ]
    }
}

/// A scrolling column of controls with a log at the bottom, which the Network demos build on.
class NetworkDemoScreen: UIViewController {
    let stack = UIStackView()
    let logView = UITextView()
    private let scrollView = UIScrollView()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemGroupedBackground
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)
        stack.axis = .vertical
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(stack)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            stack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -16),
            stack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -16),
        ])
        logView.isEditable = false
        logView.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        logView.backgroundColor = .secondarySystemGroupedBackground
        logView.layer.cornerRadius = 8
        logView.heightAnchor.constraint(equalToConstant: 260).isActive = true
    }

    func heading(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = .preferredFont(forTextStyle: .headline)
        return label
    }

    func note(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.numberOfLines = 0
        label.font = .preferredFont(forTextStyle: .footnote)
        label.textColor = .secondaryLabel
        return label
    }

    func field(_ placeholder: String, text: String) -> UITextField {
        let field = UITextField()
        field.borderStyle = .roundedRect
        field.placeholder = placeholder
        field.text = text
        field.autocapitalizationType = .none
        field.autocorrectionType = .no
        return field
    }

    func button(_ title: String, action: @escaping () -> Void) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.contentHorizontalAlignment = .leading
        button.addAction(UIAction { _ in action() }, for: .touchUpInside)
        return button
    }

    func row(_ views: [UIView]) -> UIStackView {
        let row = UIStackView(arrangedSubviews: views)
        row.axis = .horizontal
        row.spacing = 12
        row.distribution = .fillEqually
        return row
    }

    /// Adds a line to the log, from any thread.
    nonisolated func log(_ line: String) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            let stamp = Self.formatter.string(from: Date())
            self.logView.text = (self.logView.text.isEmpty ? "" : self.logView.text + "\n") + "\(stamp) \(line)"
            let end = NSRange(location: (self.logView.text as NSString).length, length: 0)
            self.logView.scrollRangeToVisible(end)
        }
    }

    private static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter
    }()
}

/// The device's network as `NWPathMonitor` reports it, updated on every change; a second monitor watches Wi-Fi only.
final class NetworkPathDemoViewController: NetworkDemoScreen {
    private let monitor = NWPathMonitor()
    private let wifiMonitor = NWPathMonitor(requiredInterfaceType: .wifi)
    private let statusLabel = UILabel()
    private let detailsLabel = UILabel()
    private let wifiLabel = UILabel()
    private var changes = 0

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Path monitor"
        statusLabel.font = .preferredFont(forTextStyle: .title2)
        detailsLabel.numberOfLines = 0
        detailsLabel.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
        wifiLabel.numberOfLines = 0
        stack.addArrangedSubview(heading("Default network"))
        stack.addArrangedSubview(statusLabel)
        stack.addArrangedSubview(detailsLabel)
        stack.addArrangedSubview(heading("Wi-Fi only monitor"))
        stack.addArrangedSubview(wifiLabel)
        stack.addArrangedSubview(note("Turn on airplane mode, switch Wi-Fi off or turn on Data Saver: each change is reported here and logged."))
        stack.addArrangedSubview(button("Read currentPath now") { [weak self] in
            guard let self else { return }
            self.log("currentPath: \(self.monitor.currentPath.debugDescription)")
        })
        stack.addArrangedSubview(logView)

        monitor.pathUpdateHandler = { [weak self] path in
            DispatchQueue.main.async { [weak self] in self?.show(path) }
        }
        wifiMonitor.pathUpdateHandler = { [weak self] path in
            DispatchQueue.main.async { [weak self] in
                self?.wifiLabel.text = path.status == .satisfied ? "Wi-Fi is up" : "No Wi-Fi path (\(path.unsatisfiedReason))"
            }
        }
        monitor.start(queue: DispatchQueue(label: "demo.network.path"))
        wifiMonitor.start(queue: DispatchQueue(label: "demo.network.wifi"))
    }

    deinit {
        monitor.cancel()
        wifiMonitor.cancel()
    }

    private func show(_ path: NWPath) {
        changes += 1
        switch path.status {
        case .satisfied: statusLabel.text = "Online"; statusLabel.textColor = .systemGreen
        case .unsatisfied: statusLabel.text = "Offline"; statusLabel.textColor = .systemRed
        case .requiresConnection: statusLabel.text = "Needs a connection"; statusLabel.textColor = .systemOrange
        @unknown default: statusLabel.text = "Unknown"
        }
        let interfaces = path.availableInterfaces.map { "\($0.name.isEmpty ? "?" : $0.name) (\($0.type))" }
        detailsLabel.text = [
            "interfaces: \(interfaces.isEmpty ? "none" : interfaces.joined(separator: ", "))",
            "expensive: \(path.isExpensive)   constrained: \(path.isConstrained)",
            "IPv4: \(path.supportsIPv4)   IPv6: \(path.supportsIPv6)   DNS: \(path.supportsDNS)",
            "over Wi-Fi: \(path.usesInterfaceType(.wifi))   cellular: \(path.usesInterfaceType(.cellular))",
            "updates: \(changes)",
        ].joined(separator: "\n")
        log("path: \(path.debugDescription)")
    }
}

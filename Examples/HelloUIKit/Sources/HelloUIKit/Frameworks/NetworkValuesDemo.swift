import Network
import UIKit

/// Network's value types: an address typed in, parsed as IPv4 or IPv6 with what kind of address it is, and a DNS-SD
/// TXT record encoded to its wire form and decoded back.
final class NetworkValuesDemoViewController: NetworkDemoScreen {
    private let addressField = UITextField()
    private let addressLabel = UILabel()
    private let txtField = UITextField()
    private let txtLabel = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Addresses and TXT records"
        for (target, template) in [(addressField, field("Address or host", text: "fe80::1")), (txtField, field("key=value, …", text: "path=/api, version=2, secure"))] {
            target.borderStyle = template.borderStyle
            target.text = template.text
            target.autocapitalizationType = .none
            target.autocorrectionType = .no
        }
        addressLabel.numberOfLines = 0
        addressLabel.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
        txtLabel.numberOfLines = 0
        txtLabel.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
        addressField.addAction(UIAction { [weak self] _ in self?.parseAddress() }, for: .editingChanged)
        txtField.addAction(UIAction { [weak self] _ in self?.encodeRecord() }, for: .editingChanged)

        stack.addArrangedSubview(heading("IP addresses"))
        stack.addArrangedSubview(addressField)
        stack.addArrangedSubview(row([
            button("Loopback") { [weak self] in self?.addressField.text = "127.0.0.1"; self?.parseAddress() },
            button("mDNS group") { [weak self] in self?.addressField.text = IPv4Address.mdnsGroup.debugDescription; self?.parseAddress() },
            button("Mapped v4") { [weak self] in self?.addressField.text = "::ffff:192.0.2.7"; self?.parseAddress() },
        ]))
        stack.addArrangedSubview(addressLabel)
        stack.addArrangedSubview(heading("TXT record"))
        stack.addArrangedSubview(txtField)
        stack.addArrangedSubview(txtLabel)
        parseAddress()
        encodeRecord()
    }

    private func parseAddress() {
        let text = addressField.text ?? ""
        var lines: [String] = []
        if let address = IPv4Address(text) {
            lines = ["IPv4 \(address.debugDescription)", "bytes: \(address.rawValue.map(String.init).joined(separator: "."))",
                     "loopback: \(address.isLoopback)  link-local: \(address.isLinkLocal)  multicast: \(address.isMulticast)"]
        } else if let address = IPv6Address(text) {
            lines = ["IPv6 \(address.debugDescription)",
                     "loopback: \(address.isLoopback)  link-local: \(address.isLinkLocal)  multicast: \(address.isMulticast)",
                     "unique local: \(address.isUniqueLocal)  6to4: \(address.is6to4)  any: \(address.isAny)",
                     "IPv4-mapped: \(address.isIPv4Mapped) → \(address.asIPv4?.debugDescription ?? "-")",
                     "multicast scope: \(address.multicastScope.map { "\($0)" } ?? "-")"]
        } else {
            let host = NWEndpoint.Host(text)
            lines = ["Not an address: a host name", "endpoint: \(NWEndpoint.hostPort(host: host, port: .https).debugDescription)"]
        }
        addressLabel.text = lines.joined(separator: "\n")
    }

    private func encodeRecord() {
        var record = NWTXTRecord()
        for part in (txtField.text ?? "").split(separator: ",") {
            let pair = part.trimmingCharacters(in: .whitespaces)
            if let equals = pair.firstIndex(of: "=") {
                record.setEntry(.string(String(pair[pair.index(after: equals)...])), for: String(pair[..<equals]))
            } else if !pair.isEmpty {
                record.setEntry(.none, for: pair)
            }
        }
        let wire = record.data
        let decoded = NWTXTRecord(wire)
        txtLabel.text = [
            "\(record.count) entries, \(wire.count) bytes on the wire",
            wire.map { String(format: "%02x", $0) }.joined(separator: " "),
            "decoded: " + decoded.map { "\($0.key) → \($0.value.debugDescription)" }.joined(separator: ", "),
            "round trip equal: \(decoded == record)",
        ].joined(separator: "\n")
    }
}

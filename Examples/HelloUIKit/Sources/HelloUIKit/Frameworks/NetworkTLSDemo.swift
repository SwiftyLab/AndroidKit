import Network
import UIKit

/// An HTTPS request by hand: `NWConnection` with `NWParameters.tls` to a host, an HTTP/1.1 `HEAD` written to it
/// and the response's head read back. A host with a bad certificate fails with a TLS error.
final class NetworkTLSDemoViewController: NetworkDemoScreen {
    private let queue = DispatchQueue(label: "demo.network.tls")
    private let hostField = UITextField()
    private let resultLabel = UILabel()
    private var connection: NWConnection?

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "TLS request"
        let template = field("Host", text: "example.com")
        hostField.borderStyle = template.borderStyle
        hostField.text = template.text
        hostField.autocapitalizationType = .none
        hostField.autocorrectionType = .no
        hostField.keyboardType = .URL
        resultLabel.numberOfLines = 0
        resultLabel.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        stack.addArrangedSubview(heading("HTTPS by hand"))
        stack.addArrangedSubview(note("Connects to port 443 with TLS (the system checks the certificate), sends a HEAD request and shows the response's head."))
        stack.addArrangedSubview(hostField)
        stack.addArrangedSubview(row([
            button("Request") { [weak self] in self?.request(self?.hostField.text ?? "") },
            button("Bad certificate") { [weak self] in
                self?.hostField.text = "expired.badssl.com"
                self?.request("expired.badssl.com")
            },
        ]))
        stack.addArrangedSubview(resultLabel)
        stack.addArrangedSubview(logView)
    }

    deinit { connection?.cancel() }

    private func request(_ host: String) {
        guard !host.isEmpty else { return }
        connection?.cancel()
        resultLabel.text = "Connecting…"
        let connection = NWConnection(host: NWEndpoint.Host(host), port: .https, using: .tls)
        let started = Date()
        connection.stateUpdateHandler = { [weak self, weak connection] state in
            self?.log("\(host): \(state)")
            switch state {
            case .ready:
                let milliseconds = Int(Date().timeIntervalSince(started) * 1000)
                self?.log("TLS handshake done in \(milliseconds) ms")
                connection.map { self?.sendHead(on: $0, host: host) }
            case .failed(let error), .waiting(let error):
                DispatchQueue.main.async { [weak self] in self?.resultLabel.text = "Failed: \(error.localizedDescription)\n\(error.debugDescription)" }
                connection?.cancel()
            default: break
            }
        }
        connection.start(queue: queue)
        self.connection = connection
    }

    private func sendHead(on connection: NWConnection, host: String) {
        let request = "HEAD / HTTP/1.1\r\nHost: \(host)\r\nConnection: close\r\nUser-Agent: HelloUIKit\r\n\r\n"
        connection.send(content: Data(request.utf8), completion: .contentProcessed { [weak self] error in
            if let error { self?.log("send failed: \(error)") }
        })
        connection.receiveMessage { [weak self] data, _, _, error in
            let text = data.map { String(decoding: $0, as: UTF8.self) } ?? ""
            let head = text.components(separatedBy: "\r\n\r\n").first ?? text
            DispatchQueue.main.async { [weak self] in
                self?.resultLabel.text = error.map { "Failed: \($0)" } ?? (head.isEmpty ? "(empty response)" : head)
            }
            connection.cancel()
        }
    }
}

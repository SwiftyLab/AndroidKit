import Network
import UIKit

/// A TCP and a UDP echo server on this device (`NWListener`), and connections to them (`NWConnection`): what's sent
/// comes back reversed, with the connection's states, endpoints and reports in the log.
final class NetworkEchoDemoViewController: NetworkDemoScreen {
    private let queue = DispatchQueue(label: "demo.network.echo")
    private var tcpListener: NWListener?
    private var udpListener: NWListener?
    private var connection: NWConnection?
    private let messageField = UITextField()
    private let stateLabel = UILabel()
    private let replyLabel = UILabel()
    private var useUDP = false

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "TCP and UDP echo"
        let message = field("Message", text: "Hello, Network")
        messageField.borderStyle = message.borderStyle
        messageField.text = message.text
        messageField.placeholder = message.placeholder
        stateLabel.numberOfLines = 0
        replyLabel.numberOfLines = 0
        replyLabel.font = .preferredFont(forTextStyle: .title3)
        let transport = UISegmentedControl(items: ["TCP", "UDP"])
        transport.selectedSegmentIndex = 0
        transport.addAction(UIAction { [weak self, weak transport] _ in
            self?.useUDP = transport?.selectedSegmentIndex == 1
            self?.connect()
        }, for: .valueChanged)

        stack.addArrangedSubview(heading("Local echo servers"))
        stack.addArrangedSubview(note("Two listeners on loopback ports the system picks; each connection they accept echoes what it receives, reversed."))
        stack.addArrangedSubview(transport)
        stack.addArrangedSubview(stateLabel)
        stack.addArrangedSubview(messageField)
        stack.addArrangedSubview(row([
            button("Send") { [weak self] in self?.send() },
            button("Reconnect") { [weak self] in self?.connect() },
            button("Reports") { [weak self] in self?.reports() },
        ]))
        stack.addArrangedSubview(heading("Reply"))
        stack.addArrangedSubview(replyLabel)
        stack.addArrangedSubview(logView)
        startServers()
    }

    deinit {
        connection?.cancel()
        tcpListener?.cancel()
        udpListener?.cancel()
    }

    private func startServers() {
        do {
            let tcp = try NWListener(using: .tcp)
            let udp = try NWListener(using: .udp)
            for (name, listener) in [("TCP", tcp), ("UDP", udp)] {
                listener.stateUpdateHandler = { [weak self, weak listener] state in
                    self?.log("\(name) server: \(state)" + (state == .ready ? " on port \(listener?.port?.rawValue ?? 0)" : ""))
                    if state == .ready, name == "TCP" { DispatchQueue.main.async { [weak self] in self?.connect() } }
                }
                listener.newConnectionHandler = { [weak self] client in
                    self?.log("\(name) server accepted \(client.endpoint)")
                    client.start(queue: self?.queue ?? .main)
                    Self.echo(client, datagrams: name == "UDP")
                }
                listener.start(queue: queue)
            }
            tcpListener = tcp
            udpListener = udp
        } catch {
            log("Couldn't make the listeners: \(error)")
        }
    }

    /// Echoes what `client` sends, reversed, until it ends.
    nonisolated private static func echo(_ client: NWConnection, datagrams: Bool) {
        let handle: @Sendable (Data?, NWConnection.ContentContext?, Bool, NWError?) -> Void = { data, _, isComplete, error in
            if let data, !data.isEmpty {
                client.send(content: Data(data.reversed()), completion: .idempotent)
            }
            if error != nil || (isComplete && !datagrams) {
                client.cancel()
            } else {
                echo(client, datagrams: datagrams)
            }
        }
        if datagrams { client.receiveMessage(completion: handle) } else { client.receive(minimumIncompleteLength: 1, maximumLength: 4096, completion: handle) }
    }

    private func connect() {
        connection?.cancel()
        guard let port = (useUDP ? udpListener : tcpListener)?.port else {
            stateLabel.text = "Waiting for the server…"
            return
        }
        let connection = NWConnection(host: "127.0.0.1", port: port, using: useUDP ? .udp : .tcp)
        connection.stateUpdateHandler = { [weak self, weak connection] state in
            self?.log("client: \(state)")
            DispatchQueue.main.async { [weak self, weak connection] in
                var text = "Client: \(state)"
                if state == .ready, let path = connection?.currentPath {
                    text += "\nlocal \(path.localEndpoint.map { "\($0)" } ?? "?") → remote \(path.remoteEndpoint.map { "\($0)" } ?? "?")"
                }
                self?.stateLabel.text = text
            }
        }
        connection.start(queue: queue)
        self.connection = connection
    }

    private func send() {
        guard let connection, let text = messageField.text, !text.isEmpty else { return }
        connection.send(content: Data(text.utf8), completion: .contentProcessed { [weak self] error in
            self?.log(error.map { "send failed: \($0)" } ?? "sent \(text.utf8.count) bytes")
        })
        let reply: @Sendable (Data?, NWConnection.ContentContext?, Bool, NWError?) -> Void = { [weak self] data, _, _, error in
            let text = data.map { String(decoding: $0, as: UTF8.self) } ?? "(nothing)"
            self?.log(error.map { "receive failed: \($0)" } ?? "received \(data?.count ?? 0) bytes")
            DispatchQueue.main.async { [weak self] in self?.replyLabel.text = text }
        }
        if useUDP {
            connection.receiveMessage(completion: reply)
        } else {
            connection.receive(minimumIncompleteLength: text.utf8.count, maximumLength: 4096, completion: reply)
        }
    }

    private func reports() {
        guard let connection else { return }
        connection.requestEstablishmentReport(queue: queue) { [weak self] report in
            guard let report else { self?.log("no establishment report yet"); return }
            self?.log("established in \(Int(report.duration * 1000)) ms, attempts before: \(report.previousAttemptCount), handshakes: \(report.handshakes.map(\.definition.name))")
        }
        let pending = connection.startDataTransferReport()
        queue.asyncAfter(deadline: .now() + 1) { [weak self] in
            pending.collect(queue: .main) { report in
                self?.log("in the last second: \(report.aggregatePathReport.sentApplicationByteCount) bytes sent, \(report.aggregatePathReport.receivedApplicationByteCount) received")
            }
        }
    }
}

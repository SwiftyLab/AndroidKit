import Foundation
import Network
import UIKit

/// A note the demo's client and server send each other as JSON.
private struct DemoNote: Codable, Sendable {
    var text: String
    var count: Int
}

/// The structured API on this device: a `NetworkListener` of typed messages (`TLV { TCP() }`) and one of JSON values
/// (`Coder { TCP() }`), connections to them, a multicast group that hears itself, and the nw_* C API.
final class NetworkStructuredDemoViewController: NetworkDemoScreen {
    private var servers: [Task<Void, Never>] = []
    private var tlvPort: NWEndpoint.Port?
    private var coderPort: NWEndpoint.Port?
    private var group: NWConnectionGroup?
    private let messageField = UITextField()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Structured API"
        let message = field("Message", text: "Hello, structured Network")
        messageField.borderStyle = message.borderStyle
        messageField.text = message.text
        messageField.placeholder = message.placeholder

        stack.addArrangedSubview(heading("NetworkListener and NetworkConnection"))
        stack.addArrangedSubview(note("Two listeners on loopback: one answers each TLV message with the next type and the text reversed, the other a JSON note with its count plus one."))
        stack.addArrangedSubview(messageField)
        stack.addArrangedSubview(row([
            button("Send TLV") { [weak self] in self?.sendTLV() },
            button("Send JSON") { [weak self] in self?.sendJSON() },
        ]))
        stack.addArrangedSubview(heading("Multicast and the C API"))
        stack.addArrangedSubview(row([
            button("Multicast") { [weak self] in self?.multicast() },
            button("C endpoints") { [weak self] in self?.cEndpoints() },
        ]))
        stack.addArrangedSubview(logView)
        startServers()
    }

    deinit {
        for server in servers { server.cancel() }
        group?.cancel()
    }

    private func startServers() {
        do {
            let tlv = try NetworkListener { TLV { TCP() } }
            let coder = try NetworkListener { Coder(DemoNote.self, using: .json) { TCP() } }
            servers.append(Task { [weak self] in
                do {
                    try await tlv.run { connection in
                        for try await (content, metadata) in connection.messages {
                            try await connection.send(Data(content.reversed()), type: metadata.type + 1)
                        }
                    }
                } catch {
                    self?.log("TLV listener: \(error)")
                }
            })
            servers.append(Task { [weak self] in
                do {
                    try await coder.run { connection in
                        for try await (note, _) in connection.messages {
                            try await connection.send(DemoNote(text: note.text, count: note.count + 1))
                        }
                    }
                } catch {
                    self?.log("JSON listener: \(error)")
                }
            })
            Task { [weak self] in
                for _ in 0..<100 {
                    if let tlvPort = tlv.port, let coderPort = coder.port {
                        self?.tlvPort = tlvPort
                        self?.coderPort = coderPort
                        self?.log("Listening: TLV on \(tlvPort), JSON on \(coderPort)")
                        return
                    }
                    try? await Task.sleep(nanoseconds: 50_000_000)
                }
                self?.log("The listeners didn't get ports")
            }
        } catch {
            log("Couldn't make the listeners: \(error)")
        }
    }

    private func sendTLV() {
        guard let port = tlvPort else { return log("No TLV listener yet") }
        let text = messageField.text ?? ""
        Task { [weak self] in
            do {
                try await withNetworkConnection(to: .hostPort(host: "127.0.0.1", port: port), using: { TLV { TCP() } }) { connection in
                    try await connection.send(Data(text.utf8), type: 1)
                    let (reply, metadata) = try await connection.receive()
                    self?.log("TLV type \(metadata.type), \(metadata.length) bytes: \(String(decoding: reply, as: UTF8.self))")
                }
            } catch {
                self?.log("TLV: \(error)")
            }
        }
    }

    private func sendJSON() {
        guard let port = coderPort else { return log("No JSON listener yet") }
        let text = messageField.text ?? ""
        Task { [weak self] in
            do {
                let connection = NetworkConnection(to: .hostPort(host: "127.0.0.1", port: port)) { Coder(DemoNote.self, using: .json) { TCP() } }
                try await connection.send(DemoNote(text: text, count: 41))
                let (note, _) = try await connection.receive()
                self?.log("JSON reply: \(note.text) (\(note.count))")
                let report = try await connection.dataTransferReport()
                self?.log("Sent \(report.aggregatePathReport.sentApplicationByteCount) bytes, received \(report.aggregatePathReport.receivedApplicationByteCount)")
            } catch {
                self?.log("JSON: \(error)")
            }
        }
    }

    private func multicast() {
        group?.cancel()
        do {
            let port = NWEndpoint.Port(rawValue: UInt16.random(in: 40_000...50_000))!
            let descriptor = try NWMulticastGroup(for: [.hostPort(host: "239.255.42.42", port: port)])
            let group = NWConnectionGroup(with: descriptor, using: .udp)
            group.setReceiveHandler { [weak self] message, content, _ in
                self?.log("Group heard \(String(decoding: content ?? Data(), as: UTF8.self)) from \(message.remoteEndpoint.map { "\($0)" } ?? "?")")
            }
            group.stateUpdateHandler = { [weak self, weak group] state in
                self?.log("Group: \(state)")
                if state == .ready {
                    group?.send(content: Data("ping".utf8)) { error in self?.log("Sent to the group: \(error.map { "\($0)" } ?? "ok")") }
                }
            }
            group.start(queue: .main)
            self.group = group
        } catch {
            log("Multicast: \(error)")
        }
    }

    private func cEndpoints() {
        let endpoint = nw_endpoint_create_host("127.0.0.1", "8080")
        let address = nw_endpoint_copy_address_string(endpoint)
        log("nw_endpoint: \(String(cString: address)) port \(nw_endpoint_get_port(endpoint)), type \(nw_endpoint_get_type(endpoint) == nw_endpoint_type_address ? "address" : "other")")
        free(address)
        let parameters = nw_parameters_create_secure_tcp(_nw_parameters_configure_protocol_disable, _nw_parameters_configure_protocol_default_configuration)
        log("nw_parameters: \(parameters)")
    }
}

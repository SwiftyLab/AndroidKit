import Network
import UIKit

/// A WebSocket server on this device (`NWListener` with `NWProtocolWebSocket`) that answers each text message,
/// and a client connection to it; pings get pongs.
final class NetworkWebSocketDemoViewController: NetworkDemoScreen {
    private let queue = DispatchQueue(label: "demo.network.websocket")
    private var listener: NWListener?
    private var client: NWConnection?
    private let messageField = UITextField()
    private let transcript = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "WebSocket chat"
        let template = field("Message", text: "Hi, server")
        messageField.borderStyle = template.borderStyle
        messageField.text = template.text
        transcript.numberOfLines = 0
        stack.addArrangedSubview(heading("Local WebSocket server"))
        stack.addArrangedSubview(note("The server picks the \"chat\" subprotocol the client offers and answers every text message in upper case."))
        stack.addArrangedSubview(messageField)
        stack.addArrangedSubview(row([
            button("Send text") { [weak self] in self?.sendText() },
            button("Ping") { [weak self] in self?.ping() },
            button("Close") { [weak self] in self?.close() },
        ]))
        stack.addArrangedSubview(heading("Transcript"))
        stack.addArrangedSubview(transcript)
        stack.addArrangedSubview(logView)
        startServer()
    }

    deinit {
        client?.cancel()
        listener?.cancel()
    }

    private func append(_ line: String) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.transcript.text = ((self.transcript.text ?? "").isEmpty ? "" : self.transcript.text! + "\n") + line
        }
    }

    private func startServer() {
        let parameters = NWParameters.tcp
        let options = NWProtocolWebSocket.Options()
        options.autoReplyPing = true
        options.setClientRequestHandler(queue) { subprotocols, _ in
            NWProtocolWebSocket.Response(status: .accept, subprotocol: subprotocols.contains("chat") ? "chat" : nil)
        }
        parameters.defaultProtocolStack.applicationProtocols.insert(options, at: 0)
        do {
            let listener = try NWListener(using: parameters)
            listener.stateUpdateHandler = { [weak self, weak listener] state in
                self?.log("server: \(state)")
                if state == .ready, let port = listener?.port { DispatchQueue.main.async { [weak self] in self?.connect(port) } }
            }
            listener.newConnectionHandler = { [weak self] connection in
                self?.log("server accepted \(connection.endpoint)")
                connection.start(queue: self?.queue ?? .main)
                Self.serve(connection)
            }
            listener.start(queue: queue)
            self.listener = listener
        } catch {
            log("Couldn't listen: \(error)")
        }
    }

    nonisolated private static func serve(_ connection: NWConnection) {
        connection.receiveMessage { data, context, _, error in
            guard error == nil, let data else { return }
            let opcode = (context?.protocolMetadata(definition: NWProtocolWebSocket.definition) as? NWProtocolWebSocket.Metadata)?.opcode
            if opcode == .close { connection.cancel(); return }
            let answer = String(decoding: data, as: UTF8.self).uppercased()
            let metadata = NWProtocolWebSocket.Metadata(opcode: .text)
            connection.send(content: Data(answer.utf8), contentContext: NWConnection.ContentContext(identifier: "reply", metadata: [metadata]),
                            isComplete: true, completion: .idempotent)
            serve(connection)
        }
    }

    private func connect(_ port: NWEndpoint.Port) {
        let parameters = NWParameters.tcp
        let options = NWProtocolWebSocket.Options()
        options.setSubprotocols(["chat"])
        parameters.defaultProtocolStack.applicationProtocols.insert(options, at: 0)
        let client = NWConnection(to: .url(URL(string: "ws://127.0.0.1:\(port.rawValue)/chat")!), using: parameters)
        client.stateUpdateHandler = { [weak self, weak client] state in
            self?.log("client: \(state)")
            if state == .ready {
                let metadata = client?.metadata(definition: NWProtocolWebSocket.definition) as? NWProtocolWebSocket.Metadata
                self?.log("subprotocol: \(metadata?.selectedSubprotocol ?? "none")")
                client.map { self?.listen($0) }
            }
        }
        client.start(queue: queue)
        self.client = client
    }

    private func listen(_ client: NWConnection) {
        client.receiveMessage { [weak self] data, context, _, error in
            guard let self, error == nil, let data else { return }
            let metadata = context?.protocolMetadata(definition: NWProtocolWebSocket.definition) as? NWProtocolWebSocket.Metadata
            if metadata?.opcode == .close {
                self.append("closed: \(metadata?.closeCode ?? .protocolCode(.normalClosure))")
                return
            }
            self.append("server: \(String(decoding: data, as: UTF8.self))")
            self.listen(client)
        }
    }

    private func sendText() {
        guard let client, let text = messageField.text, !text.isEmpty else { return }
        append("me: \(text)")
        let metadata = NWProtocolWebSocket.Metadata(opcode: .text)
        client.send(content: Data(text.utf8), contentContext: NWConnection.ContentContext(identifier: "text", metadata: [metadata]),
                    isComplete: true, completion: .contentProcessed { [weak self] error in
                        if let error { self?.log("send failed: \(error)") }
                    })
    }

    private func ping() {
        guard let client else { return }
        let metadata = NWProtocolWebSocket.Metadata(opcode: .ping)
        let sent = Date()
        metadata.setPongHandler(queue) { [weak self] error in
            self?.log(error.map { "no pong: \($0)" } ?? "pong after \(Int(Date().timeIntervalSince(sent) * 1000)) ms")
        }
        client.send(content: Data(), contentContext: NWConnection.ContentContext(identifier: "ping", metadata: [metadata]),
                    isComplete: true, completion: .idempotent)
    }

    private func close() {
        guard let client else { return }
        let metadata = NWProtocolWebSocket.Metadata(opcode: .close)
        metadata.closeCode = .protocolCode(.goingAway)
        client.send(content: nil, contentContext: NWConnection.ContentContext(identifier: "close", metadata: [metadata]),
                    isComplete: true, completion: .contentProcessed { [weak self] _ in self?.log("close sent") })
    }
}

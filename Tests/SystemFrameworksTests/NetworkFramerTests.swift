import Dispatch
import Foundation
@testable import Network
import Testing
#if canImport(Glibc)
import Glibc
#elseif canImport(Android)
import Android
#endif

/// Frames each message as a 4-byte big-endian length and the bytes, and carries a 1-byte tag from the message.
final class LengthPrefixFramer: NWProtocolFramerImplementation {
    static let definition = NWProtocolFramer.Definition(implementation: LengthPrefixFramer.self)
    static var label: String { "LengthPrefix" }

    required init(framer: NWProtocolFramer.Instance) {}

    func start(framer: NWProtocolFramer.Instance) -> NWProtocolFramer.StartResult { .ready }

    func wakeup(framer: NWProtocolFramer.Instance) {}

    func stop(framer: NWProtocolFramer.Instance) -> Bool { true }

    func cleanup(framer: NWProtocolFramer.Instance) {}

    func handleOutput(framer: NWProtocolFramer.Instance, message: NWProtocolFramer.Message, messageLength: Int, isComplete: Bool) {
        let tag = (message["tag"] as? UInt8) ?? 0
        var header = withUnsafeBytes(of: UInt32(messageLength).bigEndian) { Data($0) }
        header.append(tag)
        framer.writeOutput(data: header)
        try? framer.writeOutputNoCopy(length: messageLength)
    }

    func handleInput(framer: NWProtocolFramer.Instance) -> Int {
        while true {
            var length = 0
            var tag: UInt8 = 0
            let parsed = framer.parseInput(minimumIncompleteLength: 5, maximumLength: 5) { buffer, _ in
                guard let buffer, buffer.count >= 5 else { return 0 }
                length = Int(UInt32(buffer[0]) << 24 | UInt32(buffer[1]) << 16 | UInt32(buffer[2]) << 8 | UInt32(buffer[3]))
                tag = buffer[4]
                return 5
            }
            guard parsed else { return 5 }
            let message = NWProtocolFramer.Message(definition: Self.definition)
            message["tag"] = tag
            if !framer.deliverInputNoCopy(length: length, message: message, isComplete: true) { return 0 }
        }
    }
}

private func framedParameters() -> NWParameters {
    let parameters = NWParameters.tcp
    parameters.defaultProtocolStack.applicationProtocols.insert(NWProtocolFramer.Options(definition: LengthPrefixFramer.definition), at: 0)
    return parameters
}

@Suite(.serialized) struct NetworkFramerTests {
    let queue = DispatchQueue(label: "test.network.framer")

    /// A listener that echoes each framed message back with its tag plus one.
    private func echoListener() throws -> (NWListener, NWEndpoint.Port) {
        let listener = try NWListener(using: framedParameters(), on: .any)
        let ready = Inbox<NWListener.State>()
        listener.stateUpdateHandler = { ready.put($0) }
        listener.newConnectionHandler = { [queue] connection in
            connection.start(queue: queue)
            @Sendable func loop() {
                connection.receiveMessage { data, context, _, error in
                    guard let data, error == nil else { return }
                    let incoming = context?.protocolMetadata(definition: LengthPrefixFramer.definition) as? NWProtocolFramer.Message
                    let reply = NWProtocolFramer.Message(definition: LengthPrefixFramer.definition)
                    reply["tag"] = ((incoming?["tag"] as? UInt8) ?? 0) &+ 1
                    let replyContext = NWConnection.ContentContext(identifier: "reply", metadata: [reply])
                    connection.send(content: data, contentContext: replyContext, isComplete: true, completion: .idempotent)
                    loop()
                }
            }
            loop()
        }
        listener.start(queue: queue)
        #expect(ready.wait { $0 == .ready } == .ready)
        return (listener, try #require(listener.port))
    }

    @Test func messagesKeepTheirBoundariesAndMetadata() throws {
        let (listener, port) = try echoListener()
        defer { listener.cancel() }
        let connection = NWConnection(host: "127.0.0.1", port: port, using: framedParameters())
        let states = Inbox<NWConnection.State>()
        connection.stateUpdateHandler = { states.put($0) }
        connection.start(queue: queue)
        #expect(states.wait { $0 == .ready } == .ready)
        #expect(connection.metadata(definition: LengthPrefixFramer.definition) is NWProtocolFramer.Message)

        let big = Data((0..<200_000).map { UInt8(truncatingIfNeeded: $0) })
        let payloads = [Data("one".utf8), Data("second message".utf8), big]
        for (index, payload) in payloads.enumerated() {
            let message = NWProtocolFramer.Message(definition: LengthPrefixFramer.definition)
            message["tag"] = UInt8(index * 10)
            let context = NWConnection.ContentContext(identifier: "m\(index)", metadata: [message])
            connection.send(content: payload, contentContext: context, isComplete: true, completion: .idempotent)
        }
        let replies = Inbox<(index: Int, data: Data?, tag: UInt8?)>()
        @Sendable func receive(_ index: Int) {
            guard index < payloads.count else { return }
            connection.receiveMessage { data, context, _, _ in
                let message = context?.protocolMetadata(definition: LengthPrefixFramer.definition) as? NWProtocolFramer.Message
                replies.put((index, data, message?["tag"] as? UInt8))
                receive(index + 1)
            }
        }
        receive(0)
        #expect(replies.wait(timeout: 20) { $0.index == payloads.count - 1 } != nil)
        let received = replies.all
        #expect(received.map(\.data) == payloads)
        #expect(received.map(\.tag) == [1, 11, 21])
        connection.cancel()
        #expect(states.wait { $0 == .cancelled } == .cancelled)
    }

    @Test func aFramerThatFailsFailsTheConnection() throws {
        final class Refusing: NWProtocolFramerImplementation {
            static let definition = NWProtocolFramer.Definition(implementation: Refusing.self)
            static var label: String { "Refusing" }
            required init(framer: NWProtocolFramer.Instance) {}
            func start(framer: NWProtocolFramer.Instance) -> NWProtocolFramer.StartResult {
                framer.async { framer.markFailed(error: .posix(.EPROTO)) }
                return .willMarkReady
            }
            func handleInput(framer: NWProtocolFramer.Instance) -> Int { 0 }
            func handleOutput(framer: NWProtocolFramer.Instance, message: NWProtocolFramer.Message, messageLength: Int, isComplete: Bool) {}
            func wakeup(framer: NWProtocolFramer.Instance) {}
            func stop(framer: NWProtocolFramer.Instance) -> Bool { true }
            func cleanup(framer: NWProtocolFramer.Instance) {}
        }
        let listener = try NWListener(using: .tcp, on: .any)
        let ready = Inbox<NWListener.State>()
        listener.stateUpdateHandler = { ready.put($0) }
        listener.newConnectionHandler = { $0.cancel() }
        listener.start(queue: queue)
        #expect(ready.wait { $0 == .ready } == .ready)
        defer { listener.cancel() }

        let parameters = NWParameters.tcp
        parameters.defaultProtocolStack.applicationProtocols.insert(NWProtocolFramer.Options(definition: Refusing.definition), at: 0)
        let connection = NWConnection(host: "127.0.0.1", port: try #require(listener.port), using: parameters)
        let states = Inbox<NWConnection.State>()
        connection.stateUpdateHandler = { states.put($0) }
        connection.start(queue: queue)
        #expect(states.wait { if case .failed = $0 { true } else { false } } == .failed(.posix(.EPROTO)))
        connection.cancel()
    }

    @Test func optionsAndMessagesStoreValues() {
        let options = NWProtocolFramer.Options(definition: LengthPrefixFramer.definition)
        options["key"] = "value"
        #expect(options["key"] as? String == "value")
        #expect(LengthPrefixFramer.definition.name == "LengthPrefix")
        let message = NWProtocolFramer.Message(definition: LengthPrefixFramer.definition)
        message["n"] = 3
        #expect(message["n"] as? Int == 3)
        message["n"] = nil
        #expect(message["n"] == nil)
    }
}

@Suite(.serialized) struct NetworkConnectionGroupTests {
    let queue = DispatchQueue(label: "test.network.group")

    @Test func multicastGroupsNeedMulticastAddresses() throws {
        #expect(throws: NWError.self) { try NWMulticastGroup(for: [.hostPort(host: "127.0.0.1", port: 5353)]) }
        let group = try NWMulticastGroup(for: [.hostPort(host: "239.255.42.99", port: 5000)], disableUnicast: true)
        #expect(group.members == [.hostPort(host: "239.255.42.99", port: 5000)])
        #expect(group.isUnicastDisabled)
        #expect(group.sourceFilter == nil)
        let both = try NWMulticastGroup(for: [.hostPort(host: "239.255.42.99", port: 5000), .hostPort(host: "ff02::fb", port: 5000)])
        #expect(both.members.count == 2)
    }

    @Test func aGroupReceivesAndReplies() throws {
        let port = NWEndpoint.Port(rawValue: UInt16.random(in: 40_000...50_000))!
        let descriptor = try NWMulticastGroup(for: [.hostPort(host: "239.255.42.99", port: port)])
        let group = NWConnectionGroup(with: descriptor, using: .udp)
        let states = Inbox<NWConnectionGroup.State>()
        group.stateUpdateHandler = { states.put($0) }
        let received = Inbox<String>()
        group.setReceiveHandler { message, content, isComplete in
            received.put(String(decoding: content ?? Data(), as: UTF8.self))
            #expect(isComplete)
            #expect(message.remoteEndpoint != nil)
            message.reply(content: Data("pong".utf8))
        }
        group.start(queue: queue)
        #expect(states.wait { $0 == .ready } == .ready)

        // A plain UDP connection to the group's port reaches it, and gets the reply.
        let connection = NWConnection(host: "127.0.0.1", port: port, using: .udp)
        let connectionStates = Inbox<NWConnection.State>()
        connection.stateUpdateHandler = { connectionStates.put($0) }
        connection.start(queue: queue)
        #expect(connectionStates.wait { $0 == .ready } == .ready)
        connection.send(content: Data("ping".utf8), completion: .idempotent)
        #expect(received.wait() == "ping")
        let reply = Inbox<String>()
        connection.receiveMessage { data, _, _, _ in reply.put(String(decoding: data ?? Data(), as: UTF8.self)) }
        #expect(reply.wait() == "pong")
        connection.cancel()
        group.cancel()
        #expect(states.wait { $0 == .cancelled } == .cancelled)
    }
}

@Suite(.serialized) struct NetworkCAPITests {
    @Test func endpointsAndParameters() {
        let endpoint = nw_endpoint_create_host("127.0.0.1", "8080")
        #expect(nw_endpoint_get_type(endpoint) == nw_endpoint_type_address)
        #expect(nw_endpoint_get_port(endpoint) == 8080)
        let address = nw_endpoint_copy_address_string(endpoint)
        #expect(String(cString: address) == "127.0.0.1")
        free(address)
        let named = nw_endpoint_create_host("example.com", "443")
        #expect(nw_endpoint_get_type(named) == nw_endpoint_type_host)
        #expect(String(cString: nw_endpoint_get_hostname(named)) == "example.com")

        let plain = nw_parameters_create_secure_tcp(_nw_parameters_configure_protocol_disable, _nw_parameters_configure_protocol_default_configuration)
        let tls = nw_parameters_create_secure_tcp(_nw_parameters_configure_protocol_default_configuration) { tcp in
            nw_tcp_options_set_no_delay(tcp, true)
        }
        #expect((nwUnwrap(plain) as NWParameters).tlsOptions == nil)
        let secure: NWParameters = nwUnwrap(tls)
        #expect(secure.tlsOptions != nil)
        #expect((secure.defaultProtocolStack.transportProtocol as? NWProtocolTCP.Options)?.noDelay == true)
        #expect(nw_connection_state_ready != nw_connection_state_failed)
    }

    @Test func connectionsSendAndReceive() throws {
        let queue = DispatchQueue(label: "test.network.c")
        let listener = try #require(nw_listener_create(nw_parameters_create_secure_tcp(_nw_parameters_configure_protocol_disable,
                                                                                      _nw_parameters_configure_protocol_default_configuration)))
        nw_listener_set_queue(listener, queue)
        let listenerReady = Inbox<Bool>()
        nw_listener_set_state_changed_handler(listener) { state, _ in if state == nw_listener_state_ready { listenerReady.put(true) } }
        nw_listener_set_new_connection_handler(listener) { connection in
            nw_connection_set_queue(connection, queue)
            nw_connection_start(connection)
            // TCP may split the message: wait for all of it, so the echo is whole.
            nw_connection_receive(connection, UInt32("hi there".utf8.count), 100) { content, context, _, _ in
                nw_connection_send(connection, content, context ?? _nw_content_context_default_message, true, _nw_connection_send_idempotent_content)
            }
        }
        nw_listener_start(listener)
        #expect(listenerReady.wait() == true)
        let port = nw_listener_get_port(listener)
        #expect(port != 0)

        let parameters = nw_parameters_create_secure_tcp(_nw_parameters_configure_protocol_disable, _nw_parameters_configure_protocol_default_configuration)
        let connection = nw_connection_create(nw_endpoint_create_host("127.0.0.1", "\(port)"), parameters)
        nw_connection_set_queue(connection, queue)
        let ready = Inbox<Bool>()
        nw_connection_set_state_changed_handler(connection) { state, _ in if state == nw_connection_state_ready { ready.put(true) } }
        nw_connection_start(connection)
        #expect(ready.wait() == true)
        let bytes = Data("hi there".utf8)
        let sent = Inbox<Bool>()
        bytes.withUnsafeBytes { raw in
            nw_connection_send(connection, DispatchData(bytes: raw), _nw_content_context_default_message, true) { error in sent.put(error == nil) }
        }
        #expect(sent.wait() == true)
        let echoed = Inbox<String>()
        nw_connection_receive(connection, UInt32(bytes.count), 100) { content, _, _, _ in
            echoed.put(content.map { String(decoding: Data($0), as: UTF8.self) } ?? "")
        }
        #expect(echoed.wait() == "hi there")
        nw_connection_cancel(connection)
        nw_listener_cancel(listener)
    }

    @Test func privacyContextsAndProxies() throws {
        let context = NWParameters.PrivacyContext(description: "tests")
        context.requireEncryptedNameResolution(true, fallbackResolver: nil)
        var socks = ProxyConfiguration(socksv5Proxy: .hostPort(host: "127.0.0.1", port: 1080))
        socks.matchDomains = ["example.com"]
        context.proxyConfigurations = [socks]
        #expect(context.proxyConfigurations.count == 1)
        #expect(context.proxyConfigurations.first?.matchDomains == ["example.com"])
        let parameters = NWParameters.tcp
        parameters.setPrivacyContext(context)
        #expect(parameters.privacyContext === context)
        #expect(parameters.copy().privacyContext === context)
    }
}

private struct Point: Codable, Equatable, Sendable {
    var x: Int
    var y: Int
}

/// Waits (up to 10 s) for a listener to have its port.
private func readyPort<P>(_ listener: NetworkListener<P>) async throws -> NWEndpoint.Port {
    for _ in 0..<200 {
        if let port = listener.port, port != .any { return port }
        try await Task.sleep(nanoseconds: 50_000_000)
    }
    throw NWError.posix(.ETIMEDOUT)
}

@Suite(.serialized) struct NetworkStructuredTests {
    @Test func stacksMakeParameters() throws {
        let secure = NWParametersBuilder.parameters { TLS { TCP { IP().hopLimit(9) }.noDelay(true).connectionTimeout(4) } }.parameters
        #expect(secure.tlsOptions != nil)
        let tcp = try #require(secure.defaultProtocolStack.transportProtocol as? NWProtocolTCP.Options)
        #expect(tcp.noDelay && tcp.connectionTimeout == 4)
        #expect((secure.defaultProtocolStack.internetProtocol as? NWProtocolIP.Options)?.hopLimit == 9)

        let socket = NWParametersBuilder.parameters { WebSocket { TCP() }.autoReplyPing(true).subprotocols(["chat"]) }.parameters
        #expect(socket.webSocketOptions?.autoReplyPing == true)
        #expect(socket.defaultProtocolStack.transportProtocol is NWProtocolTCP.Options)

        let datagrams = NWParametersBuilder.parameters { UDP().noChecksumPreferred(true) }.parameters.expensivePathsProhibited(true)
        #expect((datagrams.defaultProtocolStack.transportProtocol as? NWProtocolUDP.Options)?.preferNoChecksum == true)
        #expect(datagrams.prohibitExpensivePaths)

        let framed = NWParametersBuilder.parameters { TLV { TCP() } }.parameters
        #expect(framed.framerOptions.count == 1)
        #expect(UnexpectedEndpointType(endpoint: .hostPort(host: "::1", port: 1)).endpoint == .hostPort(host: "::1", port: 1))
        #expect(NetworkChannel<TCP>.State.failed(.posix(.EIO)) == .failed(.posix(.EIO)))
        #expect(NetworkChannel<TCP>.State.ready != .cancelled)
    }

    @Test func streamsSendAndReceive() async throws {
        let listener = try NetworkListener { TCP() }
        let server = Task {
            try await listener.run { connection in
                while true {
                    let (data, metadata) = try await connection.receive(atMost: 1024)
                    if !data.isEmpty { try await connection.send(data) }
                    if metadata.endOfStream { break }
                }
            }
        }
        defer { server.cancel() }
        let port = try await readyPort(listener)

        try await withNetworkConnection(to: .hostPort(host: "127.0.0.1", port: port), using: { TCP().noDelay(true) }) { connection in
            try await connection.send(Data("hello".utf8))
            let (text, _) = try await connection.receive(exactly: 5)
            #expect(String(decoding: text, as: UTF8.self) == "hello")
            try await connection.send(UInt32(0x0102_0304))
            let (value, _) = try await connection.receive(as: UInt32.self)
            #expect(value == 0x0102_0304)
            #expect(connection.state == .ready)
            #expect(connection.remoteEndpoint == .hostPort(host: "127.0.0.1", port: port))
            let report = try await connection.establishmentReport()
            #expect(report.handshakes.first?.definition == NWProtocolTCP.definition)
            let transfer = try await connection.dataTransferReport()
            #expect(transfer.aggregatePathReport.sentApplicationByteCount == 9)
        }
    }

    @Test func tlvMessagesKeepTheirTypes() async throws {
        let listener = try NetworkListener { TLV { TCP() } }
        let server = Task {
            try await listener.run { connection in
                for try await (content, metadata) in connection.messages {
                    try await connection.send(content, type: metadata.type + 1)
                }
            }
        }
        defer { server.cancel() }
        let port = try await readyPort(listener)
        let connection = NetworkConnection(to: .hostPort(host: "127.0.0.1", port: port)) { TLV { TCP() } }
        try await connection.send(Data("first".utf8), type: 7)
        try await connection.send(Data(), type: 1)
        let (first, firstMetadata) = try await connection.receive()
        let (second, secondMetadata) = try await connection.receive()
        #expect(String(decoding: first, as: UTF8.self) == "first")
        #expect(firstMetadata.type == 8 && firstMetadata.length == 5)
        #expect(second.isEmpty && secondMetadata.type == 2)
    }

    @Test func codersSendValues() async throws {
        let listener = try NetworkListener { Coder(Point.self, using: .json) { TCP() } }
        let server = Task {
            try await listener.run { connection in
                let (point, _) = try await connection.receive()
                try await connection.send(Point(x: point.y, y: point.x))
            }
        }
        defer { server.cancel() }
        let port = try await readyPort(listener)
        let connection = NetworkConnection(to: .hostPort(host: "127.0.0.1", port: port)) { Coder(Point.self, using: .json) { TCP() } }
        try await connection.send(Point(x: 1, y: 2))
        let (swapped, _) = try await connection.receive()
        #expect(swapped == Point(x: 2, y: 1))

        let datagrams = try NetworkListener { Coder(Point.self, using: NetworkPropertyListCoder()) { UDP() } }
        let datagramServer = Task {
            try await datagrams.run { connection in
                for try await (point, _) in connection.messages { try await connection.send(Point(x: point.x * 10, y: point.y * 10)) }
            }
        }
        defer { datagramServer.cancel() }
        let datagramPort = try await readyPort(datagrams)
        let client = NetworkConnection(to: .hostPort(host: "127.0.0.1", port: datagramPort)) { Coder(Point.self, using: NetworkPropertyListCoder()) { UDP() } }
        try await client.send(Point(x: 3, y: 4))
        let (scaled, _) = try await client.receive()
        #expect(scaled == Point(x: 30, y: 40))
    }

    @Test func framersCarryMessages() async throws {
        struct Length: FramerProtocol {
            static var definition: NWProtocolFramer.Definition { LengthPrefixFramer.definition }
        }
        let listener = try NetworkListener { Framer<Length> { TCP() } }
        let server = Task {
            try await listener.run { connection in
                let (content, metadata) = try await connection.receive()
                let reply = NWProtocolFramer.Message(definition: LengthPrefixFramer.definition)
                reply["tag"] = ((metadata.framer["tag"] as? UInt8) ?? 0) &+ 1
                try await connection.send(content + content, metadata: reply)
            }
        }
        defer { server.cancel() }
        let port = try await readyPort(listener)
        let connection = NetworkConnection(to: .hostPort(host: "127.0.0.1", port: port)) { Framer<Length> { TCP() } }
        let message = NWProtocolFramer.Message(definition: LengthPrefixFramer.definition)
        message["tag"] = UInt8(40)
        try await connection.send(Data("ab".utf8), metadata: message)
        let (content, metadata) = try await connection.receive()
        #expect(content == Data("abab".utf8))
        #expect(metadata.framer["tag"] as? UInt8 == 41)
    }

    @Test func unusableConnectablesFail() async throws {
        struct Elsewhere: Connectable {}
        let connection = NetworkConnection(to: Elsewhere()) { TCP() }
        await #expect(throws: NWError.self) { try await connection.send(Data([1])) }
        #expect(connection.state == .failed(.posix(.EAFNOSUPPORT)))
    }
}

/// A proxy on loopback that answers the SOCKSv5 or HTTP CONNECT handshake, records the target asked for, and then
/// echoes what comes through the tunnel itself.
private func tunnelEcho(http: Bool, queue: DispatchQueue, targets: Inbox<String>) throws -> (NWListener, NWEndpoint.Port) {
    // On loopback's IPv4 address, which the proxy configurations name, so no other socket can answer for it.
    let parameters = NWParameters.tcp
    parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
    let listener = try NWListener(using: parameters)
    let ready = Inbox<NWListener.State>()
    listener.stateUpdateHandler = { ready.put($0) }
    listener.newConnectionHandler = { connection in
        connection.start(queue: queue)
        @Sendable func read(_ count: Int, _ then: @escaping @Sendable ([UInt8]) -> Void) {
            connection.receive(minimumIncompleteLength: count, maximumLength: count) { data, _, _, _ in
                if let data, data.count == count { then(Array(data)) }
            }
        }
        @Sendable func echo() {
            connection.receive(minimumIncompleteLength: 1, maximumLength: 1024) { data, _, isComplete, error in
                if let data, !data.isEmpty { connection.send(content: data, completion: .idempotent) }
                if !isComplete, error == nil { echo() }
            }
        }
        if http {
            connection.receive(minimumIncompleteLength: 1, maximumLength: 4096) { data, _, _, _ in
                let request = String(decoding: data ?? Data(), as: UTF8.self)
                targets.put(String(request.split(separator: " ").dropFirst().first ?? ""))
                connection.send(content: Data("HTTP/1.1 200 Connection established\r\n\r\n".utf8), completion: .idempotent)
                echo()
            }
            return
        }
        read(3) { _ in
            connection.send(content: Data([5, 0]), completion: .idempotent)
            read(5) { head in
                let length = Int(head[4])
                read(length + 2) { rest in
                    let name = String(decoding: rest.prefix(length), as: UTF8.self)
                    targets.put("\(name):\(Int(rest[length]) << 8 | Int(rest[length + 1]))")
                    connection.send(content: Data([5, 0, 0, 1, 0, 0, 0, 0, 0, 0]), completion: .idempotent)
                    echo()
                }
            }
        }
    }
    listener.start(queue: queue)
    #expect(ready.wait { $0 == .ready } == .ready)
    return (listener, try #require(listener.port))
}

@Suite(.serialized) struct NetworkProxyTests {
    let queue = DispatchQueue(label: "test.network.proxy")

    private func echoThrough(_ proxy: ProxyConfiguration) throws -> String? {
        let context = NWParameters.PrivacyContext(description: "proxy test")
        context.proxyConfigurations = [proxy]
        let parameters = NWParameters.tcp
        parameters.setPrivacyContext(context)
        let connection = NWConnection(host: "service.example", port: 4242, using: parameters)
        let states = Inbox<NWConnection.State>()
        connection.stateUpdateHandler = { states.put($0) }
        connection.start(queue: queue)
        defer { connection.cancel() }
        // Stop at the first state that settles the attempt, so a failure shows its error.
        let settled = states.wait { state in
            switch state {
            case .ready, .failed, .waiting, .cancelled: true
            default: false
            }
        }
        #expect(settled == .ready)
        connection.send(content: Data("through".utf8), completion: .idempotent)
        let reply = Inbox<String>()
        connection.receive(minimumIncompleteLength: 7, maximumLength: 7) { data, _, _, _ in reply.put(String(decoding: data ?? Data(), as: UTF8.self)) }
        return reply.wait()
    }

    @Test func socksProxiesTunnelConnections() throws {
        let targets = Inbox<String>()
        let (listener, port) = try tunnelEcho(http: false, queue: queue, targets: targets)
        defer { listener.cancel() }
        #expect(try echoThrough(ProxyConfiguration(socksv5Proxy: .hostPort(host: "127.0.0.1", port: port))) == "through")
        #expect(targets.wait() == "service.example:4242")
    }

    @Test func httpConnectProxiesTunnelConnections() throws {
        let targets = Inbox<String>()
        let (listener, port) = try tunnelEcho(http: true, queue: queue, targets: targets)
        defer { listener.cancel() }
        #expect(try echoThrough(ProxyConfiguration(httpCONNECTProxy: .hostPort(host: "127.0.0.1", port: port))) == "through")
        #expect(targets.wait() == "service.example:4242")
    }

    @Test func domainRulesChooseTheProxy() {
        var proxy = ProxyConfiguration(socksv5Proxy: .hostPort(host: "127.0.0.1", port: 1080))
        proxy.matchDomains = ["example.com"]
        proxy.excludedDomains = ["direct.example.com"]
        #expect(proxy.state.applies(to: "www.example.com"))
        #expect(!proxy.state.applies(to: "direct.example.com"))
        #expect(!proxy.state.applies(to: "example.org"))
        let context = NWParameters.PrivacyContext(description: "rules")
        context.proxyConfigurations = [proxy]
        let parameters = NWParameters.tcp
        parameters.setPrivacyContext(context)
        #expect(Connector.proxy(for: "www.example.com", parameters: parameters) != nil)
        #expect(Connector.proxy(for: "www.example.com", parameters: .tls) == nil)
    }
}

extension NetworkProxyTests {
    @Test func implicitTCPStackEstablishesAndUsesALocalTunnel() throws {
        let targets = Inbox<String>()
        let (listener, port) = try tunnelEcho(http: true, queue: queue, targets: targets)
        defer { listener.cancel() }
        let context = NWParameters.PrivacyContext(description: "Default transport")
        var proxy = ProxyConfiguration(httpCONNECTProxy: .hostPort(host: .ipv4(.loopback), port: port))
        proxy.allowFailover = false
        context.proxyConfigurations = [proxy]
        let parameters = NWParameters()
        parameters.setPrivacyContext(context)
        #expect(parameters.defaultProtocolStack.transportProtocol == nil)
        let client = NWConnection(host: "localhost", port: 4271, using: parameters)
        let states = Inbox<NWConnection.State>()
        client.stateUpdateHandler = { states.put($0) }
        defer { client.cancel() }
        client.start(queue: queue)
        try #require(states.wait { $0 == .ready } == .ready)
        #expect(targets.wait() == "localhost:4271")
        let responses = Inbox<Data>()
        let message = Data("local echo".utf8)
        client.receive(minimumIncompleteLength: message.count, maximumLength: message.count) { data, _, _, _ in
            if let data { responses.put(data) }
        }
        client.send(content: message, completion: .idempotent)
        #expect(responses.wait() == message)
    }

    @Test func localhostResolutionKeepsDistinctLoopbackAddressesAndRequestedPort() throws {
        for datagram in [false, true] {
            let candidates = try Connector.resolve(.name("localhost", nil), port: 4271, datagram: datagram, version: .any).get()
            try #require(!candidates.isEmpty)
            for (index, address) in candidates.enumerated() {
                #expect(address.port == 4271)
                #expect(address.host.isLoopback)
                #expect(!candidates.prefix(index).contains { $0.matches(address) })
            }
        }
    }
}

extension NetworkConnectionGroupTests {
    @Test func rejectedDefaultDestinationDoesNotBreakLoopbackDelivery() throws {
        let descriptor = try NWMulticastGroup(for: [.hostPort(host: "239.255.42.99", port: .any)])
        let group = NWConnectionGroup(with: descriptor, using: .udp)
        let states = Inbox<NWConnectionGroup.State>()
        let packets = Inbox<Data>()
        group.stateUpdateHandler = { states.put($0) }
        group.setReceiveHandler { _, data, complete in
            if complete, let data { packets.put(data) }
        }
        defer { group.cancel() }
        group.start(queue: queue)
        try #require(states.wait { $0 == .ready } == .ready)
        guard case .hostPort(_, let port)? = group.currentPath?.localEndpoint else {
            Issue.record("Expected a bound UDP port")
            return
        }
        #expect(port.rawValue != 0)
        // Port zero requests an ephemeral local bind but is invalid as a UDP destination.
        let rejected = Inbox<NWError>()
        group.send(content: Data([1])) { if let error = $0 { rejected.put(error) } }
        try #require(rejected.wait() == .posix(.EINVAL))
        #expect(group.state == .ready)
        let message = Data([2, 4, 6])
        group.send(content: message, to: .hostPort(host: .ipv4(.loopback), port: port)) { error in
            #expect(error == nil)
        }
        #expect(packets.wait() == message)
    }
}

extension NetworkConnectionGroupTests {
    /// Only local addresses are used as sources. All destinations stay on IPv4 loopback.
    private func localIPv4Sources() -> [IPv4Address] {
        var sources: [IPv4Address] = [.loopback]
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0, let first = list else { return sources }
        defer { freeifaddrs(first) }
        var cursor = list
        while let item = cursor {
            defer { cursor = item.pointee.ifa_next }
            guard let pointer = item.pointee.ifa_addr, Int32(pointer.pointee.sa_family) == AF_INET,
                  let socket = SocketAddress(pointer, length: socklen_t(MemoryLayout<sockaddr_in>.size)),
                  case .ipv4(let address) = socket.host else { continue }
            let bytes = [UInt8](address.rawValue)
            if bytes[0] == 10 || (bytes[0] == 172 && (16...31).contains(bytes[1])) || (bytes[0] == 192 && bytes[1] == 168) {
                if !sources.contains(address) { sources.append(address) }
            }
        }
        return sources
    }

    @Test func localOnlyListenersAcceptTheSameDeviceOverNativeAndMappedIPv4() throws {
        let mapped = try #require(IPv6Address("::ffff:127.0.0.1"))
        let hosts: [NWEndpoint.Host] = [.ipv4(.loopback), .ipv6(mapped)]
        let sources = localIPv4Sources()
        for host in hosts {
            let parameters = NWParameters.tcp
            parameters.acceptLocalOnly = true
            parameters.requiredLocalEndpoint = .hostPort(host: host, port: .any)
            let listener = try NWListener(using: parameters, on: .any)
            defer { listener.cancel() }
            let accepted = Inbox<NWConnection>()
            defer { for peer in accepted.all { peer.cancel() } }
            listener.newConnectionHandler = { accepted.put($0) }
            listener.start(queue: queue)
            if case .failed = listener.state, host == .ipv6(mapped) { continue }
            let port = try #require(listener.port)
            let destination = NWEndpoint.hostPort(host: .ipv4(.loopback), port: port)
            for source in sources {
                let options = NWProtocolTCP.Options()
                options.connectionTimeout = 2
                let client = NWParameters(tls: nil, tcp: options)
                client.preferNoProxies = true
                client.requiredLocalEndpoint = .hostPort(host: .ipv4(source), port: .any)
                let result = Connector.connect(to: destination, using: client, isCancelled: { false })
                // A device policy may forbid routing from a non-loopback interface to loopback.
                if case .failure = result, !source.isLoopback { continue }
                let channel = try result.get().channel
                defer { channel.close() }
                let peer = accepted.wait { connection in
                    guard case .hostPort(let remote, _) = connection.endpoint else { return false }
                    switch remote {
                    case .ipv4(let native): return native == source
                    case .ipv6(let mapped): return mapped.isIPv4Mapped && mapped.asIPv4 == source
                    default: return false
                    }
                }
                try #require(peer != nil)
            }
        }
    }
}

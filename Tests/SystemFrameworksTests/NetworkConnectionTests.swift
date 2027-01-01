// lint-allow: description: Network's addresses and endpoints describe themselves in the form iOS prints.
#if canImport(Android)
import Android
#endif
import Dispatch
import Foundation
@testable import Network
import Testing
import UIKitPlatform

/// Collects values from handlers that run on other queues, and waits for them.
final class Inbox<Value: Sendable>: @unchecked Sendable {
    private let condition = NSCondition()
    private var values: [Value] = []

    func put(_ value: Value) {
        condition.withLock {
            values.append(value)
            condition.broadcast()
        }
    }

    /// The first value matching `predicate`, waiting up to `timeout` seconds for it.
    func wait(timeout: TimeInterval = 10, where predicate: (Value) -> Bool = { _ in true }) -> Value? {
        let deadline = Date().addingTimeInterval(timeout)
        return condition.withLock {
            while true {
                if let found = values.first(where: predicate) { return found }
                guard condition.wait(until: deadline) else { return values.first(where: predicate) }
            }
        }
    }

    var all: [Value] { condition.withLock { values } }
}

typealias Received = (data: Data?, isComplete: Bool, error: NWError?, metadata: [NWProtocolMetadata])

/// A listener on a free loopback port that echoes what each connection sends.
private func echoListener(_ parameters: NWParameters, queue: DispatchQueue, received: Inbox<String>? = nil) throws -> (NWListener, NWEndpoint.Port) {
    let listener = try NWListener(using: parameters, on: .any)
    let ready = Inbox<NWListener.State>()
    listener.stateUpdateHandler = { ready.put($0) }
    listener.newConnectionHandler = { connection in
        connection.start(queue: queue)
        @Sendable func loop() {
            connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { data, context, isComplete, error in
                if let data, !data.isEmpty {
                    received?.put(String(decoding: data, as: UTF8.self))
                    let metadata = context?.protocolMetadata ?? []
                    let reply = NWConnection.ContentContext(identifier: "echo", metadata: metadata)
                    connection.send(content: data, contentContext: reply, isComplete: true, completion: .idempotent)
                }
                if isComplete, context?.isFinal == true || data == nil {
                    connection.send(content: nil, contentContext: .finalMessage, isComplete: true, completion: .idempotent)
                    return
                }
                if error == nil { loop() }
            }
        }
        loop()
    }
    listener.start(queue: queue)
    #expect(ready.wait { $0 == .ready } == .ready)
    let port = try #require(listener.port)
    #expect(port != .any)
    return (listener, port)
}

private func waitReady(_ connection: NWConnection, queue: DispatchQueue) -> Inbox<NWConnection.State> {
    let states = Inbox<NWConnection.State>()
    connection.stateUpdateHandler = { states.put($0) }
    connection.start(queue: queue)
    return states
}

@Suite struct NetworkValueTests {
    @Test func ipv4Addresses() throws {
        let address = try #require(IPv4Address("192.168.1.20"))
        #expect(address.rawValue == Data([192, 168, 1, 20]))
        #expect(address.debugDescription == "192.168.1.20")
        #expect(!address.isLoopback && !address.isMulticast)
        #expect(IPv4Address.loopback.isLoopback)
        #expect(IPv4Address("169.254.3.4")?.isLinkLocal == true)
        #expect(IPv4Address.mdnsGroup.isMulticast)
        #expect(IPv4Address("256.1.1.1") == nil)
        #expect(IPv4Address("example.com") == nil)
        #expect(IPv4Address(Data([10, 0, 0, 1])) == IPv4Address("10.0.0.1"))
        #expect(IPv4Address(Data([1, 2, 3])) == nil)
        #expect(Set([IPv4Address.any, IPv4Address("0.0.0.0")!]).count == 1)
    }

    @Test func ipv6Addresses() throws {
        let loopback = try #require(IPv6Address("::1"))
        #expect(loopback == .loopback && loopback.isLoopback)
        #expect(IPv6Address.any.isAny)
        #expect(IPv6Address("fe80::1")?.isLinkLocal == true)
        #expect(IPv6Address("fd12:3456::1")?.isUniqueLocal == true)
        #expect(IPv6Address("2002:c000:204::1")?.is6to4 == true)
        let mapped = try #require(IPv6Address("::ffff:192.0.2.1"))
        #expect(mapped.isIPv4Mapped)
        #expect(mapped.asIPv4 == IPv4Address("192.0.2.1"))
        #expect(IPv6Address("ff02::fb")?.multicastScope == .linkLocal)
        #expect(IPv6Address("ff0e::1")?.multicastScope == .global)
        #expect(IPv6Address.linkLocalNodes.debugDescription == "ff02::1")
        #expect(IPv6Address("2001:db8::1")?.multicastScope == nil)
        #expect(IPv6Address("1.2.3.4") == nil)
        #expect(IPv6Address.Scope(rawValue: 8) == .organizationLocal)
    }

    @Test func endpoints() {
        #expect(NWEndpoint.Host("10.1.2.3") == .ipv4(IPv4Address("10.1.2.3")!))
        #expect(NWEndpoint.Host("::1") == .ipv6(.loopback))
        #expect(NWEndpoint.Host("example.com") == .name("example.com", nil))
        let literal: NWEndpoint.Host = "example.org"
        #expect(literal.debugDescription == "example.org")
        #expect(NWEndpoint.Port("443") == .https)
        #expect(NWEndpoint.Port("https") == 443)
        #expect(NWEndpoint.Port("ssh")?.rawValue == 22)
        #expect(NWEndpoint.Port("no-such-service-name") == nil)
        let endpoint = NWEndpoint.hostPort(host: "::1", port: 8080)
        #expect(endpoint.debugDescription == "[::1]:8080")
        #expect(NWEndpoint.hostPort(host: "example.com", port: .http).debugDescription == "example.com:80")
        #expect(NWEndpoint(copying: endpoint, newPort: 9090) == .hostPort(host: "::1", port: 9090))
        #expect(NWEndpoint(copying: .unix(path: "/tmp/socket"), newPort: 1) == nil)
        #expect(Set([endpoint, endpoint, .url(URL(string: "wss://example.com")!)]).count == 2)
    }

    /// A service endpoint reads "name.type.domain." as Apple's Network writes it, with one dot between the
    /// parts however the type and domain end (values measured on macOS).
    @Test(arguments: [
        ("_demo._tcp", "local.", "Demo._demo._tcp.local."),
        ("_demo._tcp.", "local.", "Demo._demo._tcp.local."),
        ("_demo._tcp", "local", "Demo._demo._tcp.local."),
        ("_demo._tcp", "", "Demo._demo._tcp"),
        ("_demo._tcp", "example.com.", "Demo._demo._tcp.example.com."),
    ])
    func serviceEndpointsReadAsOnIOS(type: String, domain: String, expected: String) {
        #expect(NWEndpoint.service(name: "Demo", type: type, domain: domain, interface: nil).debugDescription == expected)
    }

    @Test func errors() {
        let error = NWError.posix(.ECONNREFUSED)
        #expect(error.errorCode == Int(POSIXErrorCode.ECONNREFUSED.rawValue))
        #expect(NWError.tls(-9807) != NWError.tls(-9808))
        #expect((error as NSError).domain == NWError.errorDomain)
    }

    @Test func txtRecords() throws {
        var record = NWTXTRecord(["path": "/index", "version": "2"])
        record.setEntry(.none, for: "flag")
        record.setEntry(.empty, for: "blank")
        #expect(record["path"] == "/index")
        #expect(record["PATH"] == "/index")
        #expect(record.getEntry(for: "flag") == NWTXTRecord.Entry.none)
        #expect(record.count == 4)
        let parsed = NWTXTRecord(record.data)
        #expect(parsed == record)
        #expect(parsed.getEntry(for: "blank") == .empty)
        #expect(parsed.dictionary["version"] == "2")
        let badKey = record.setEntry(.string("x"), for: "a=b")
        #expect(!badKey)
        let removed = record.removeEntry(key: "flag")
        let removedAgain = record.removeEntry(key: "flag")
        #expect(removed && !removedAgain)
        record["version"] = nil
        #expect(record.count == 2)
        // One length byte, then "key=value".
        #expect(NWTXTRecord(["k": "v"]).data == Data([3, UInt8(ascii: "k"), UInt8(ascii: "="), UInt8(ascii: "v")]))
    }

    @Test func parameters() {
        let parameters = NWParameters.tcp
        #expect(parameters.defaultProtocolStack.transportProtocol is NWProtocolTCP.Options)
        #expect(NWParameters.udp.defaultProtocolStack.transportProtocol is NWProtocolUDP.Options)
        #expect(NWParameters.tls.defaultProtocolStack.applicationProtocols.first is NWProtocolTLS.Options)
        let built = NWParameters.tcp.expensivePathsProhibited(true).localEndpointReuseAllowed(true).serviceClass(.background)
        #expect(built.prohibitExpensivePaths && built.allowLocalEndpointReuse && built.serviceClass == .background)
        let copy = built.copy()
        copy.prohibitExpensivePaths = false
        #expect(built.prohibitExpensivePaths)
        #expect(!copy.prohibitExpensivePaths && copy.allowLocalEndpointReuse)
        #expect(NWProtocolTCP.definition == NWProtocolTCP.definition)
        #expect(NWProtocolTCP.definition != NWProtocolUDP.definition)
        let socket = NWProtocolWebSocket.Options()
        socket.autoReplyPing = true
        parameters.defaultProtocolStack.applicationProtocols.insert(socket, at: 0)
        #expect(parameters.webSocketOptions === socket)
    }

    @Test func parametersProviders() {
        struct Holder: NWParametersProvider {
            let parameters = NWParameters.udp
        }
        let holder = Holder().localOnly(true).constrainedPathsProhibited(true).localPort(5353)
        #expect(holder.parameters.acceptLocalOnly && holder.parameters.prohibitConstrainedPaths)
        #expect(holder.parameters.requiredLocalEndpoint == .hostPort(host: .ipv6(.any), port: 5353))
        #expect(NW_LISTENER_INFINITE_CONNECTION_LIMIT == UInt32.max)
        #expect(NWListener.InfiniteConnectionLimit == Int(UInt32.max))
    }

    @Test func webSocketCloseCodes() throws {
        #expect(try NWProtocolWebSocket.CloseCode(rawValue: 1000) == .protocolCode(.normalClosure))
        #expect(try NWProtocolWebSocket.CloseCode(rawValue: 3001) == .applicationCode(3001))
        #expect(try NWProtocolWebSocket.CloseCode(rawValue: 4001) == .privateCode(4001))
        #expect(throws: NWError.self) { try NWProtocolWebSocket.CloseCode(rawValue: 2000) }
    }

    @Test func webSocketAcceptKey() {
        // RFC 6455's example.
        #expect(WebSocketChannel.acceptValue(for: "dGhlIHNhbXBsZSBub25jZQ==") == "s3pPLMBiTxaQ9kYGzzhZRbK+xOo=")
        #expect(SHA1.hash(Array("abc".utf8)).map { String(format: "%02x", $0) }.joined() == "a9993e364706816aba3e25717850c26c9cd0d89d")
    }
}

@Suite(.serialized) struct NetworkConnectionTests {
    let queue = DispatchQueue(label: "test.network.connections")

    @Test func tcpEchoesAndEnds() throws {
        let received = Inbox<String>()
        let (listener, port) = try echoListener(.tcp, queue: queue, received: received)
        defer { listener.cancel() }
        let connection = NWConnection(host: "127.0.0.1", port: port, using: .tcp)
        let states = waitReady(connection, queue: queue)
        #expect(states.wait { $0 == .ready } == .ready)
        #expect(connection.currentPath?.remoteEndpoint == .hostPort(host: "127.0.0.1", port: port))
        #expect(connection.currentPath?.usesInterfaceType(.loopback) == true)

        let sent = Inbox<NWError?>()
        connection.send(content: Data("hello".utf8), completion: .contentProcessed { sent.put($0) })
        #expect(sent.wait() == .some(nil))
        let replies = Inbox<Received>()
        connection.receive(minimumIncompleteLength: 5, maximumLength: 5) { data, context, isComplete, error in
            replies.put((data, isComplete, error, context?.protocolMetadata ?? []))
        }
        let reply = try #require(replies.wait())
        #expect(reply.data.map { String(decoding: $0, as: UTF8.self) } == "hello")
        #expect(!reply.isComplete)
        #expect(received.wait() == "hello")
        #expect((connection.metadata(definition: NWProtocolTCP.definition) as? NWProtocolTCP.Metadata) != nil)

        // Ending the sending side makes the echo server end too.
        connection.send(content: nil, contentContext: .finalMessage, isComplete: true, completion: .idempotent)
        let end = Inbox<Received>()
        connection.receive(minimumIncompleteLength: 1, maximumLength: 100) { data, _, isComplete, error in end.put((data, isComplete, error, [])) }
        let last = try #require(end.wait())
        #expect(last.isComplete && last.data == nil && last.error == nil)

        let report = Inbox<NWConnection.EstablishmentReport?>()
        connection.requestEstablishmentReport(queue: queue) { report.put($0) }
        #expect(report.wait()??.handshakes.first?.definition == NWProtocolTCP.definition)
        connection.cancel()
        #expect(states.wait { $0 == .cancelled } == .cancelled)
    }

    @Test func receiveMessageOnTCPReadsToTheEnd() throws {
        let listener = try NWListener(using: .tcp)
        listener.newConnectionHandler = { [queue] connection in
            connection.start(queue: queue)
            connection.send(content: Data("one ".utf8), isComplete: false, completion: .idempotent)
            connection.send(content: Data("two".utf8), contentContext: .finalMessage, isComplete: true, completion: .idempotent)
        }
        let ready = Inbox<NWListener.State>()
        listener.stateUpdateHandler = { ready.put($0) }
        listener.start(queue: queue)
        defer { listener.cancel() }
        _ = ready.wait { $0 == .ready }
        let connection = NWConnection(host: "localhost", port: try #require(listener.port), using: .tcp)
        let states = waitReady(connection, queue: queue)
        #expect(states.wait { $0 == .ready } == .ready)
        let message = Inbox<Received>()
        connection.receiveMessage { data, _, isComplete, error in message.put((data, isComplete, error, [])) }
        let whole = try #require(message.wait())
        #expect(whole.data.map { String(decoding: $0, as: UTF8.self) } == "one two")
        #expect(whole.isComplete)
        connection.cancel()
    }

    @Test func udpDatagrams() throws {
        let received = Inbox<String>()
        let listener = try NWListener(using: .udp)
        listener.newConnectionHandler = { [queue] connection in
            connection.start(queue: queue)
            @Sendable func loop() {
                connection.receiveMessage { data, _, _, error in
                    guard let data, error == nil else { return }
                    received.put(String(decoding: data, as: UTF8.self))
                    connection.send(content: Data(data.reversed()), completion: .idempotent)
                    loop()
                }
            }
            loop()
        }
        let ready = Inbox<NWListener.State>()
        listener.stateUpdateHandler = { ready.put($0) }
        listener.start(queue: queue)
        defer { listener.cancel() }
        #expect(ready.wait { $0 == .ready } == .ready)

        let connection = NWConnection(host: .ipv4(.loopback), port: try #require(listener.port), using: .udp)
        let states = waitReady(connection, queue: queue)
        #expect(states.wait { $0 == .ready } == .ready)
        #expect(connection.maximumDatagramSize == 65_507)
        connection.send(content: Data("abc".utf8), completion: .idempotent)
        connection.send(content: Data("xyz".utf8), completion: .idempotent)
        let replies = Inbox<String>()
        for _ in 0..<2 {
            connection.receiveMessage { data, _, isComplete, _ in
                if let data, isComplete { replies.put(String(decoding: data, as: UTF8.self)) }
            }
        }
        #expect(replies.wait { $0 == "cba" } == "cba")
        #expect(replies.wait { $0 == "zyx" } == "zyx")
        #expect(received.all.sorted() == ["abc", "xyz"])

        let pending = connection.startDataTransferReport()
        connection.send(content: Data(count: 10), completion: .idempotent)
        connection.receiveMessage { _, _, _, _ in }
        Thread.sleep(forTimeInterval: 0.3)
        let report = Inbox<NWConnection.DataTransferReport>()
        pending.collect(queue: queue) { report.put($0) }
        #expect(report.wait()?.aggregatePathReport.sentApplicationByteCount == 10)
        connection.cancel()
    }

    @Test func webSocketMessages() throws {
        let parameters = NWParameters.tcp
        let serverOptions = NWProtocolWebSocket.Options()
        serverOptions.autoReplyPing = true
        serverOptions.setClientRequestHandler(queue) { subprotocols, _ in
            NWProtocolWebSocket.Response(status: .accept, subprotocol: subprotocols.first)
        }
        parameters.defaultProtocolStack.applicationProtocols.insert(serverOptions, at: 0)
        let received = Inbox<String>()
        let (listener, port) = try echoListenerForMessages(parameters, received: received)
        defer { listener.cancel() }

        let client = NWParameters.tcp
        let clientOptions = NWProtocolWebSocket.Options()
        clientOptions.setSubprotocols(["chat"])
        client.defaultProtocolStack.applicationProtocols.insert(clientOptions, at: 0)
        let connection = NWConnection(to: .url(URL(string: "ws://127.0.0.1:\(port.rawValue)/socket")!), using: client)
        let states = waitReady(connection, queue: queue)
        #expect(states.wait { $0 == .ready } == .ready)
        let socket = connection.metadata(definition: NWProtocolWebSocket.definition) as? NWProtocolWebSocket.Metadata
        #expect(socket?.selectedSubprotocol == "chat")

        let text = NWConnection.ContentContext(identifier: "text", metadata: [NWProtocolWebSocket.Metadata(opcode: .text)])
        connection.send(content: Data("hi there".utf8), contentContext: text, isComplete: true, completion: .idempotent)
        let replies = Inbox<Received>()
        connection.receiveMessage { data, context, isComplete, error in replies.put((data, isComplete, error, context?.protocolMetadata ?? [])) }
        let reply = try #require(replies.wait())
        #expect(reply.data.map { String(decoding: $0, as: UTF8.self) } == "hi there")
        #expect((reply.metadata.first as? NWProtocolWebSocket.Metadata)?.opcode == .text)
        #expect(received.wait() == "hi there")

        // The server answers pings itself.
        let pong = Inbox<NWError?>()
        let ping = NWProtocolWebSocket.Metadata(opcode: .ping)
        ping.setPongHandler(queue) { pong.put($0) }
        connection.send(content: Data(), contentContext: NWConnection.ContentContext(identifier: "ping", metadata: [ping]),
                        isComplete: true, completion: .idempotent)
        connection.receiveMessage { _, _, _, _ in }
        #expect(pong.wait() == .some(nil))
        connection.cancel()
    }

    private func echoListenerForMessages(_ parameters: NWParameters, received: Inbox<String>) throws -> (NWListener, NWEndpoint.Port) {
        let listener = try NWListener(using: parameters)
        let ready = Inbox<NWListener.State>()
        listener.stateUpdateHandler = { ready.put($0) }
        listener.newConnectionHandler = { [queue] connection in
            connection.start(queue: queue)
            @Sendable func loop() {
                connection.receiveMessage { data, context, _, error in
                    guard let data, error == nil else { return }
                    received.put(String(decoding: data, as: UTF8.self))
                    let echo = NWConnection.ContentContext(identifier: "echo", metadata: context?.protocolMetadata ?? [])
                    connection.send(content: data, contentContext: echo, isComplete: true, completion: .idempotent)
                    loop()
                }
            }
            loop()
        }
        listener.start(queue: queue)
        #expect(ready.wait { $0 == .ready } == .ready)
        return (listener, try #require(listener.port))
    }

    @Test func refusedConnectionsWait() throws {
        // A port that was just free.
        let listener = try NWListener(using: .tcp)
        let ready = Inbox<NWListener.State>()
        listener.stateUpdateHandler = { ready.put($0) }
        listener.newConnectionHandler = { _ in }
        listener.start(queue: queue)
        _ = ready.wait { $0 == .ready }
        let port = try #require(listener.port)
        listener.cancel()
        Thread.sleep(forTimeInterval: 0.1)

        let connection = NWConnection(host: "127.0.0.1", port: port, using: .tcp)
        let states = waitReady(connection, queue: queue)
        let waiting = states.wait { if case .waiting = $0 { return true } else { return false } }
        #expect(waiting == .waiting(.posix(.ECONNREFUSED)))
        let receive = Inbox<NWError?>()
        connection.cancel()
        connection.receive(minimumIncompleteLength: 1, maximumLength: 1) { _, _, _, error in receive.put(error) }
        #expect(states.wait { $0 == .cancelled } == .cancelled)
        #expect(receive.wait() == .some(.posix(.ECANCELED)))
    }

    @Test func unresolvableNamesWait() {
        let connection = NWConnection(host: "no-such-host.invalid", port: 80, using: .tcp)
        let states = waitReady(connection, queue: queue)
        let waiting = states.wait(timeout: 20) { if case .waiting = $0 { return true } else { return false } }
        if case .waiting(let error)? = waiting {
            if case .dns = error {} else if case .posix = error {} else { Issue.record("unexpected \(error)") }
        } else {
            Issue.record("didn't wait: \(states.all)")
        }
        connection.cancel()
    }

    @Test func tlsWithoutThePlatformFails() {
        let saved = NetworkServices.tlsOverride
        NetworkServices.tlsOverride = nil
        defer { NetworkServices.tlsOverride = saved }
        let connection = NWConnection(host: "127.0.0.1", port: 443, using: .tls)
        let states = waitReady(connection, queue: queue)
        let failed = states.wait { if case .failed = $0 { return true } else { return false } }
        #expect(failed == .failed(.tls(-9810)))
        #expect(throws: NWError.self) { try NWListener(using: .tls) }
    }

    @Test func tlsGoesThroughThePlatform() throws {
        let saved = NetworkServices.tlsOverride
        let service = PlainStreams()
        NetworkServices.tlsOverride = service
        defer { NetworkServices.tlsOverride = saved }
        let (listener, port) = try echoListener(.tcp, queue: queue)
        defer { listener.cancel() }
        let connection = NWConnection(host: "127.0.0.1", port: port, using: .tls)
        let states = waitReady(connection, queue: queue)
        #expect(states.wait { $0 == .ready } == .ready)
        #expect(service.opened.all.first == "127.0.0.1:\(port.rawValue)")
        connection.send(content: Data("secure".utf8), completion: .idempotent)
        let reply = Inbox<String>()
        connection.receive(minimumIncompleteLength: 6, maximumLength: 6) { data, _, _, _ in
            reply.put(data.map { String(decoding: $0, as: UTF8.self) } ?? "")
        }
        #expect(reply.wait() == "secure")
        connection.cancel()

        service.failure = TLSStreamError(.certificate, "untrusted")
        let rejected = NWConnection(host: "127.0.0.1", port: port, using: .tls)
        let rejectedStates = waitReady(rejected, queue: queue)
        #expect(rejectedStates.wait { if case .failed = $0 { return true } else { return false } } == .failed(.tls(-9807)))
    }
}

/// A TLS service that opens plain TCP streams, standing in for the platform's.
final class PlainStreams: TLSService, @unchecked Sendable {
    let opened = Inbox<String>()
    var failure: TLSStreamError?

    func open(host: String, port: UInt16, timeout: Int) throws(TLSStreamError) -> any TLSStream {
        if let failure { throw failure }
        opened.put("\(host):\(port)")
        let fd = socket(AF_INET, Socket.stream, 0)
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = port.bigEndian
        inet_pton(AF_INET, host, &address.sin_addr)
        let result = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
        }
        guard result == 0 else { throw TLSStreamError(.refused, "connect") }
        return PlainStream(fd: fd)
    }
}

final class PlainStream: TLSStream, @unchecked Sendable {
    let fd: Int32
    init(fd: Int32) { self.fd = fd }

    func read(maximum: Int) throws(TLSStreamError) -> [UInt8]? {
        var buffer = [UInt8](repeating: 0, count: maximum)
        let count = recv(fd, &buffer, maximum, 0)
        if count < 0 { throw TLSStreamError(.io, "recv") }
        return count == 0 ? nil : Array(buffer[0..<count])
    }

    func write(_ bytes: [UInt8]) throws(TLSStreamError) {
        if send(fd, bytes, bytes.count, Int32(MSG_NOSIGNAL)) < 0 { throw TLSStreamError(.io, "send") }
    }

    func close() {
        shutdown(fd, Int32(SHUT_RDWR))
        #if canImport(Android)
        Android.close(fd)
        #else
        Glibc.close(fd)
        #endif
    }

    var localAddress: (host: String, port: UInt16)? { nil }
    var remoteAddress: (host: String, port: UInt16)? { ("127.0.0.1", 0) }
}

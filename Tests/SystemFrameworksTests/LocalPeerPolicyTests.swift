#if canImport(Android)
import Android
#else
import Glibc
#endif
import Dispatch
import Foundation
@testable import Network
import Testing

@Suite struct LocalPeerPolicyTests {
    // The emulator assigns site-local IPv6 addresses to its virtual interfaces.
    // These are outside the loopback, link-local and unique-local ranges accepted
    // by NWListener. Use only addresses already bound to this machine.
    private func siteLocalSource() -> IPv6Address? {
        var first: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&first) == 0, let head = first else { return nil }
        defer { freeifaddrs(head) }
        var cursor = first
        while let entry = cursor {
            defer { cursor = entry.pointee.ifa_next }
            guard let pointer = entry.pointee.ifa_addr, Int32(pointer.pointee.sa_family) == AF_INET6,
                  let socket = SocketAddress(pointer, length: socklen_t(MemoryLayout<sockaddr_in6>.size)),
                  case .ipv6(let address) = socket.host else { continue }
            let bytes = [UInt8](address.rawValue)
            if bytes[0] == 0xfe && bytes[1] & 0xc0 == 0xc0 { return address }
        }
        return nil
    }

    @Test func rejectingASiteLocalPeerRestoresTheOnlySlotForLoopback() throws {
        let options = NWParameters.tcp
        options.acceptLocalOnly = true
        options.requiredLocalEndpoint = .hostPort(host: .ipv6(.loopback), port: .any)
        let listener = try NWListener(using: options)
        let accepted = Inbox<NWConnection>()
        listener.newConnectionLimit = 1
        listener.newConnectionHandler = { accepted.put($0) }
        listener.start(queue: DispatchQueue(label: "local-peer-policy"))
        defer {
            listener.cancel()
            for peer in accepted.all { peer.cancel() }
        }
        let port = try #require(listener.port)
        let destination = NWEndpoint.hostPort(host: .ipv6(.loopback), port: port)
        func connect(from source: IPv6Address) throws -> any Channel {
            let tcp = NWProtocolTCP.Options()
            tcp.connectionTimeout = 3
            let client = NWParameters(tls: nil, tcp: tcp)
            client.preferNoProxies = true
            client.requiredLocalEndpoint = .hostPort(host: .ipv6(source), port: .any)
            return try Connector.connect(to: destination, using: client, isCancelled: { false }).get().channel
        }
        if let source = siteLocalSource() {
            let rejected = try connect(from: source)
            defer { rejected.close() }
            var event = pollfd(fd: try #require(rejected.descriptor), events: Int16(POLLIN), revents: 0)
            try #require(poll(&event, 1, 5000) == 1)
            guard case .end = rejected.read(maximum: 1) else {
                Issue.record("Listener did not close the rejected connection")
                return
            }
            #expect(accepted.all.isEmpty)
        }
        let client = try connect(from: .loopback)
        defer { client.close() }
        let peer = try #require(accepted.wait())
        #expect(peer.endpoint == client.localEndpoint)
        #expect(accepted.all.count == 1 && listener.newConnectionLimit == 0)
    }
}

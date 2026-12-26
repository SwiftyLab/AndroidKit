#if canImport(Glibc)
import Glibc
#elseif canImport(Android)
import Android
#endif
import Foundation
import UIKitPlatform

/// Resolves an endpoint and connects to it, trying each address in turn; blocking, on a connection's setup thread.
enum Connector {
    struct Outcome {
        var channel: any Channel
        var resolution: NWConnection.EstablishmentReport.Resolution?
        var attempts: Int
        /// The host and port a `.service` endpoint resolved to.
        var resolvedService: NWEndpoint? = nil
    }

    /// The host and port an endpoint names, and the WebSocket path a URL does.
    static func target(of endpoint: NWEndpoint) -> (host: NWEndpoint.Host, port: UInt16, path: String)? {
        switch endpoint {
        case .hostPort(let host, let port): return (host, port.rawValue, "/")
        case .url(let url):
            guard let name = url.host else { return nil }
            let scheme = url.scheme?.lowercased() ?? ""
            let port = url.port.map { UInt16(clamping: $0) } ?? (["https", "wss"].contains(scheme) ? 443 : 80)
            var path = url.path.isEmpty ? "/" : url.path
            if let query = url.query { path += "?" + query }
            return (NWEndpoint.Host(name), port, path)
        default: return nil
        }
    }

    static func connect(to endpoint: NWEndpoint, using parameters: NWParameters, isCancelled: @escaping () -> Bool) -> Result<Outcome, NWError> {
        if case .unix(let path) = endpoint { return connectUnix(path, datagram: parameters.transport == .udp) }
        if case .service = endpoint {
            switch resolveService(endpoint, isCancelled: isCancelled) {
            case .success(let resolved):
                return connect(to: resolved, using: parameters, isCancelled: isCancelled).map {
                    var outcome = $0
                    outcome.resolvedService = resolved
                    return outcome
                }
            case .failure(let error): return .failure(error)
            }
        }
        guard let (host, port, _) = target(of: endpoint) else { return .failure(.unknownDNS) }
        if parameters.usesDTLS { return .failure(.tls(-9810)) }
        if let proxy = proxy(for: host, parameters: parameters) {
            let tunnelled = connectThroughProxy(proxy, host: host, port: port, parameters: parameters, isCancelled: isCancelled)
            // A proxy that fails is passed over when it allows failover.
            if case .success = tunnelled { return tunnelled }
            if !proxy.lock.withLock({ proxy.allowFailover }) { return tunnelled }
        }
        let timeout = (parameters.defaultProtocolStack.transportProtocol as? NWProtocolTCP.Options)?.connectionTimeout ?? 0
        if parameters.tlsOptions != nil {
            guard let service = NetworkServices.tls else { return .failure(.tls(-9810)) } // errSSLInternal
            let name: String
            switch host {
            case .name(let text, _): name = text
            case .ipv4(let address): name = address.debugDescription
            case .ipv6(let address): name = address.debugDescription
            }
            let started = Date()
            do {
                let stream = try service.open(host: name, port: port, timeout: timeout)
                let channel = TLSChannel(stream)
                let resolution = channel.remoteEndpoint.map {
                    NWConnection.EstablishmentReport.Resolution(source: .query, duration: Date().timeIntervalSince(started),
                                                                endpointCount: 1, successfulEndpoint: $0, preferredEndpoint: $0)
                }
                return .success(Outcome(channel: channel, resolution: resolution, attempts: 1))
            } catch {
                return .failure(NWError(error))
            }
        }
        let datagram = parameters.transport == .udp
        let started = Date()
        let addresses: [SocketAddress]
        switch resolve(host, port: port, datagram: datagram, version: parameters.ipOptions?.version ?? .any) {
        case .success(let found): addresses = found
        case .failure(let error): return .failure(error)
        }
        let resolved = Date().timeIntervalSince(started)
        var lastError = NWError.posix(.ECONNREFUSED)
        for (offset, address) in addresses.enumerated() {
            if isCancelled() { return .failure(.cancelled) }
            switch open(address, datagram: datagram, parameters: parameters, timeout: timeout, isCancelled: isCancelled) {
            case .success(let fd):
                let resolution = NWConnection.EstablishmentReport.Resolution(
                    source: .query, duration: resolved, endpointCount: addresses.count,
                    successfulEndpoint: address.endpoint, preferredEndpoint: addresses[0].endpoint)
                return .success(Outcome(channel: SocketChannel(fd: fd, datagram: datagram), resolution: resolution, attempts: offset + 1))
            case .failure(let error):
                lastError = error
                if error == .posix(.ETIMEDOUT) { return .failure(error) }
            }
        }
        return .failure(lastError)
    }

    /// How long resolving a DNS-SD service may take.
    static let serviceResolutionTimeout: TimeInterval = 10

    /// A `.service` endpoint's address and port, through the platform's service discovery (Android's `NsdManager`).
    /// Blocks until it answers, the connection is cancelled or the timeout passes.
    static func resolveService(_ endpoint: NWEndpoint, isCancelled: () -> Bool) -> Result<NWEndpoint, NWError> {
        guard case .service(let name, let type, let domain, _) = endpoint else { return .failure(.unknownDNS) }
        // kDNSServiceErr_ServiceNotRunning without a service to ask.
        guard let discovery = NetworkServices.serviceDiscovery else { return .failure(.dns(-65563)) }
        let done = DispatchSemaphore(value: 0)
        let box = ResolutionBox()
        let service = DiscoveredService(name: name, type: NWBrowser.normalized(type), domain: domain.isEmpty ? "local." : domain)
        discovery.resolve(service) { outcome in
            box.set(outcome)
            done.signal()
        }
        let deadline = Date().addingTimeInterval(serviceResolutionTimeout)
        while done.wait(timeout: .now() + 0.1) == .timedOut {
            if isCancelled() { return .failure(.cancelled) }
            if Date() >= deadline { return .failure(.dns(ServiceDiscoveryError.timeout.code)) }
        }
        switch box.get() {
        case .success(let resolved)?:
            ServiceTXTRecords.set(NWTXTRecord(attributes: resolved.attributes), for: endpoint)
            guard let port = NWEndpoint.Port(rawValue: resolved.port) else { return .failure(.noSuchRecord) }
            return .success(.hostPort(host: NWEndpoint.Host(resolved.host), port: port))
        case .failure(let error)?: return .failure(.dns(error.code))
        case nil: return .failure(.unknownDNS)
        }
    }

    private final class ResolutionBox: @unchecked Sendable {
        private let lock = NSLock()
        private var outcome: Result<ResolvedService, ServiceDiscoveryError>?
        func set(_ value: Result<ResolvedService, ServiceDiscoveryError>) { lock.withLock { outcome = value } }
        func get() -> Result<ResolvedService, ServiceDiscoveryError>? { lock.withLock { outcome } }
    }

    /// The addresses a host has, through the system's resolver for names.
    static func resolve(_ host: NWEndpoint.Host, port: UInt16, datagram: Bool,
                        version: NWProtocolIP.Options.Version) -> Result<[SocketAddress], NWError> {
        switch host {
        case .ipv4, .ipv6:
            return .success([SocketAddress(host: host, port: port)])
        case .name(let name, _):
            var hints = addrinfo()
            hints.ai_family = version == .v4 ? AF_INET : version == .v6 ? AF_INET6 : AF_UNSPEC
            hints.ai_socktype = datagram ? Socket.datagram : Socket.stream
            var list: UnsafeMutablePointer<addrinfo>?
            let status = getaddrinfo(name, String(port), &hints, &list)
            guard status == 0, let first = list else {
                if status == EAI_NONAME { return .failure(.noSuchRecord) }
                if status == EAI_SYSTEM { return .failure(.posix(Socket.lastError)) }
                return .failure(.unknownDNS)
            }
            defer { freeaddrinfo(list) }
            var found: [SocketAddress] = []
            var cursor: UnsafeMutablePointer<addrinfo>? = first
            while let entry = cursor {
                defer { cursor = entry.pointee.ai_next }
                guard let address = entry.pointee.ai_addr, let socketAddress = SocketAddress(address, length: entry.pointee.ai_addrlen) else { continue }
                if !found.contains(where: { $0.matches(socketAddress) }) { found.append(socketAddress) }
            }
            return found.isEmpty ? .failure(.noSuchRecord) : .success(found)
        }
    }

    /// A socket of the address's family with the parameters' options, bound where they say.
    static func makeSocket(family: Int32, datagram: Bool, parameters: NWParameters) -> Result<Int32, NWError> {
        let fd = socket(family, (datagram ? Socket.datagram : Socket.stream) | Socket.closeOnExec, 0)
        guard fd >= 0 else { return .failure(.posix(Socket.lastError)) }
        if parameters.allowLocalEndpointReuse {
            Socket.setOption(fd, SOL_SOCKET, SO_REUSEADDR, 1)
            if datagram { Socket.setOption(fd, SOL_SOCKET, SO_REUSEPORT, 1) }
        }
        if family == AF_INET6 { Socket.setOption(fd, Int32(IPPROTO_IPV6), IPV6_V6ONLY, 0) }
        if !datagram, let tcp = parameters.defaultProtocolStack.transportProtocol as? NWProtocolTCP.Options { tcp.apply(to: fd) }
        if datagram, family == AF_INET, (parameters.defaultProtocolStack.transportProtocol as? NWProtocolUDP.Options)?.preferNoChecksum == true {
            Socket.setOption(fd, SOL_SOCKET, 11 /* SO_NO_CHECK */, 1)
        }
        parameters.ipOptions?.apply(to: fd, family: family)
        return .success(fd)
    }

    private static func closeSocket(_ fd: Int32) {
        #if canImport(Glibc)
        _ = Glibc.close(fd)
        #else
        _ = Android.close(fd)
        #endif
    }

    /// Binds a socket to the parameters' local endpoint, if they have one.
    static func bindLocal(_ fd: Int32, family: Int32, parameters: NWParameters) -> NWError? {
        guard case .hostPort(let host, let port)? = parameters.requiredLocalEndpoint else { return nil }
        var local = SocketAddress(host: host, port: port.rawValue)
        if local.family != family {
            // An unspecified address of the other family means any address of this one.
            local = SocketAddress(host: family == AF_INET6 ? .ipv6(.any) : .ipv4(.any), port: port.rawValue)
        }
        let result = local.withPointer { bind(fd, $0, $1) }
        return result == 0 ? nil : .posix(Socket.lastError)
    }

    private static func open(_ address: SocketAddress, datagram: Bool, parameters: NWParameters, timeout: Int,
                             isCancelled: () -> Bool) -> Result<Int32, NWError> {
        let fd: Int32
        switch makeSocket(family: address.family, datagram: datagram, parameters: parameters) {
        case .success(let made): fd = made
        case .failure(let error): return .failure(error)
        }
        if let error = bindLocal(fd, family: address.family, parameters: parameters) {
            closeSocket(fd)
            return .failure(error)
        }
        if datagram {
            let result = address.withPointer { systemConnect(fd, $0, $1) }
            if result != 0 {
                let error = NWError.posix(Socket.lastError)
                closeSocket(fd)
                return .failure(error)
            }
            return .success(fd)
        }
        Socket.setBlocking(fd, false)
        let result = address.withPointer { systemConnect(fd, $0, $1) }
        if result != 0, errno != EINPROGRESS {
            let error = NWError.posix(Socket.lastError)
            closeSocket(fd)
            return .failure(error)
        }
        if result != 0 {
            let deadline = timeout > 0 ? Date().addingTimeInterval(TimeInterval(timeout)) : nil
            while true {
                if isCancelled() { closeSocket(fd); return .failure(.cancelled) }
                if let deadline, Date() >= deadline { closeSocket(fd); return .failure(.posix(.ETIMEDOUT)) }
                var entry = pollfd(fd: fd, events: Int16(POLLOUT), revents: 0)
                let ready = poll(&entry, 1, 100)
                if ready < 0, errno != EINTR { let error = NWError.posix(Socket.lastError); closeSocket(fd); return .failure(error) }
                if ready > 0 { break }
            }
            let code = Socket.intOption(fd, SOL_SOCKET, SO_ERROR) ?? EIO
            if code != 0 {
                closeSocket(fd)
                return .failure(.posix(POSIXErrorCode(rawValue: code) ?? .EIO))
            }
        }
        Socket.setBlocking(fd, true)
        return .success(fd)
    }

    private static func connectUnix(_ path: String, datagram: Bool) -> Result<Outcome, NWError> {
        let fd = socket(AF_UNIX, (datagram ? Socket.datagram : Socket.stream) | Socket.closeOnExec, 0)
        guard fd >= 0 else { return .failure(.posix(Socket.lastError)) }
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8)
        let capacity = MemoryLayout.size(ofValue: address.sun_path)
        guard bytes.count < capacity else { closeSocket(fd); return .failure(.posix(.ENAMETOOLONG)) }
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: bytes) }
        let result = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { systemConnect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        guard result == 0 else {
            let error = NWError.posix(Socket.lastError)
            closeSocket(fd)
            return .failure(error)
        }
        return .success(Outcome(channel: SocketChannel(fd: fd, datagram: datagram), resolution: nil, attempts: 1))
    }
}

/// `connect(2)`, which the name of `NWConnection`'s members would otherwise hide.
@inline(__always)
func systemConnect(_ fd: Int32, _ address: UnsafePointer<sockaddr>, _ length: socklen_t) -> Int32 {
    connect(fd, address, length)
}

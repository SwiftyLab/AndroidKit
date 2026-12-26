#if canImport(Glibc)
import Glibc
#elseif canImport(Android)
import Android
#endif
import Foundation

// Plain TCP connections through a privacy context's proxy: SOCKSv5 (RFC 1928, with RFC 1929's user name and
// password) or HTTP CONNECT. The tunnel is set up over the socket to the proxy, which then carries the connection.

extension Connector {
    /// The proxy a connection to `host` uses, if any: the first of the context's that covers it.
    static func proxy(for host: NWEndpoint.Host, parameters: NWParameters) -> ProxyState? {
        guard !parameters.preferNoProxies, parameters.tlsOptions == nil, !parameters.usesDTLS, parameters.transport != .udp else { return nil }
        return parameters.privacyContext.proxyConfigurations.lazy.map(\.state).first { proxy in
            if case .httpConnect(_, tls: true) = proxy.kind { return false } // A TLS hop to the proxy isn't possible here.
            return proxy.applies(to: host)
        }
    }

    /// Connects to the proxy and asks it for a tunnel to `host` and `port`.
    static func connectThroughProxy(_ proxy: ProxyState, host: NWEndpoint.Host, port: UInt16, parameters: NWParameters,
                                    isCancelled: @escaping () -> Bool) -> Result<Outcome, NWError> {
        let endpoint: NWEndpoint
        switch proxy.kind {
        case .socks(let address): endpoint = address
        case .httpConnect(let address, _): endpoint = address
        }
        let direct = parameters.copy()
        direct.preferNoProxies = true
        let outcome: Outcome
        switch connect(to: endpoint, using: direct, isCancelled: isCancelled) {
        case .success(let made): outcome = made
        case .failure(let error): return .failure(error)
        }
        let channel = outcome.channel
        let timeout = (parameters.defaultProtocolStack.transportProtocol as? NWProtocolTCP.Options)?.connectionTimeout ?? 0
        if let fd = channel.descriptor { setReceiveTimeout(fd, seconds: timeout > 0 ? timeout : 30) }
        let credential = proxy.lock.withLock { proxy.credential }
        let result: NWError?
        switch proxy.kind {
        case .socks: result = socksHandshake(channel, host: host, port: port, credential: credential)
        case .httpConnect: result = httpConnect(channel, host: host, port: port, credential: credential)
        }
        if let fd = channel.descriptor { setReceiveTimeout(fd, seconds: 0) }
        if let result {
            channel.close()
            return .failure(result)
        }
        return .success(outcome)
    }

    private static func setReceiveTimeout(_ fd: Int32, seconds: Int) {
        var value = timeval(tv_sec: seconds, tv_usec: 0)
        _ = setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &value, socklen_t(MemoryLayout<timeval>.size))
    }

    /// Exactly `count` bytes from the channel.
    private static func read(_ channel: any Channel, _ count: Int) -> Result<[UInt8], NWError> {
        var bytes: [UInt8] = []
        while bytes.count < count {
            switch channel.read(maximum: count - bytes.count) {
            case .data(let data):
                if data.isEmpty { return .failure(.posix(.ECONNRESET)) }
                bytes += data
            case .end: return .failure(.posix(.ECONNRESET))
            case .failed(let error):
                if error == .posix(.EAGAIN) || error == .posix(.EWOULDBLOCK) { return .failure(.posix(.ETIMEDOUT)) }
                return .failure(error)
            }
        }
        return .success(bytes)
    }

    static func socksHandshake(_ channel: any Channel, host: NWEndpoint.Host, port: UInt16,
                               credential: (user: String, password: String)?) -> NWError? {
        let methods: [UInt8] = credential == nil ? [0x00] : [0x00, 0x02]
        if let error = channel.write(Data([0x05, UInt8(methods.count)] + methods)) { return error }
        guard case .success(let choice) = read(channel, 2), choice[0] == 0x05 else { return .posix(.EPROTO) }
        switch choice[1] {
        case 0x00: break
        case 0x02:
            guard let (user, password) = credential else { return .posix(.EACCES) }
            let name = Array(user.utf8.prefix(255)), secret = Array(password.utf8.prefix(255))
            if let error = channel.write(Data([0x01, UInt8(name.count)] + name + [UInt8(secret.count)] + secret)) { return error }
            guard case .success(let status) = read(channel, 2) else { return .posix(.EPROTO) }
            if status[1] != 0x00 { return .posix(.EACCES) }
        default:
            return .posix(.EACCES)
        }
        var request: [UInt8] = [0x05, 0x01, 0x00]
        switch host {
        case .ipv4(let address): request += [0x01] + address.rawValue
        case .ipv6(let address): request += [0x04] + address.rawValue
        case .name(let name, _):
            let bytes = Array(name.utf8.prefix(255))
            request += [0x03, UInt8(bytes.count)] + bytes
        }
        request += [UInt8(port >> 8), UInt8(port & 0xFF)]
        if let error = channel.write(Data(request)) { return error }
        guard case .success(let reply) = read(channel, 4), reply[0] == 0x05 else { return .posix(.EPROTO) }
        switch reply[1] {
        case 0x00: break
        case 0x02: return .posix(.EACCES)
        case 0x03: return .posix(.ENETUNREACH)
        case 0x04: return .posix(.EHOSTUNREACH)
        case 0x05: return .posix(.ECONNREFUSED)
        case 0x06: return .posix(.ETIMEDOUT)
        default: return .posix(.ECONNABORTED)
        }
        // The address the proxy bound, which the tunnel doesn't need.
        let addressLength: Int
        switch reply[3] {
        case 0x01: addressLength = 4
        case 0x04: addressLength = 16
        case 0x03:
            guard case .success(let length) = read(channel, 1) else { return .posix(.EPROTO) }
            addressLength = Int(length[0])
        default: return .posix(.EPROTO)
        }
        guard case .success = read(channel, addressLength + 2) else { return .posix(.EPROTO) }
        return nil
    }

    static func httpConnect(_ channel: any Channel, host: NWEndpoint.Host, port: UInt16,
                            credential: (user: String, password: String)?) -> NWError? {
        let authority: String
        switch host {
        case .name(let name, _): authority = "\(name):\(port)"
        case .ipv4(let address): authority = "\(address.debugDescription):\(port)"
        case .ipv6(let address): authority = "[\(address.debugDescription)]:\(port)"
        }
        var request = "CONNECT \(authority) HTTP/1.1\r\nHost: \(authority)\r\n"
        if let (user, password) = credential {
            request += "Proxy-Authorization: Basic \(Data("\(user):\(password)".utf8).base64EncodedString())\r\n"
        }
        request += "\r\n"
        if let error = channel.write(Data(request.utf8)) { return error }
        // The response's head, a byte at a time so nothing of the tunnel is read.
        var head: [UInt8] = []
        while !head.suffix(4).elementsEqual([13, 10, 13, 10]) {
            guard head.count < 16_384, case .success(let byte) = read(channel, 1) else { return .posix(.EPROTO) }
            head += byte
        }
        let statusLine = String(decoding: head.prefix { $0 != 13 }, as: UTF8.self).split(separator: " ")
        guard statusLine.count >= 2, statusLine[0].hasPrefix("HTTP/"), let status = Int(statusLine[1]) else { return .posix(.EPROTO) }
        switch status {
        case 200..<300: return nil
        case 407: return .posix(.EACCES)
        default: return .posix(.ECONNREFUSED)
        }
    }
}

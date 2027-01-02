import Foundation

/// WebSocket messages over a stream channel (RFC 6455): the opening handshake, then framed messages.
final class WebSocketChannel: Channel, @unchecked Sendable {
    enum Role { case client, server }

    let base: any Channel
    let isDatagram = true
    let connectionMetadata: NWProtocolWebSocket.Metadata
    private let role: Role
    private let options: NWProtocolWebSocket.Options
    private let readLock = NSLock()
    private let writeLock = NSLock()
    private var buffer: [UInt8]
    private var closeSent = false
    private var closeReceived = false
    private var pongHandlers: [(queue: DispatchQueue, handler: @Sendable (NWError?) -> Void)] = []

    private init(base: any Channel, role: Role, options: NWProtocolWebSocket.Options, leftover: [UInt8], metadata: NWProtocolWebSocket.Metadata) {
        self.base = base
        self.role = role
        self.options = options
        buffer = leftover
        connectionMetadata = metadata
    }

    var descriptor: Int32? { base.descriptor }
    var localEndpoint: NWEndpoint? { base.localEndpoint }
    var remoteEndpoint: NWEndpoint? { base.remoteEndpoint }

    private static let guid = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"

    static func acceptValue(for key: String) -> String {
        Data(SHA1.hash(Array((key + guid).utf8))).base64EncodedString()
    }

    /// Runs the opening handshake over a connected channel. Blocking.
    static func handshake(over base: any Channel, role: Role, options: NWProtocolWebSocket.Options, path: String,
                          host: String) -> Result<any Channel, NWError> {
        let metadata = NWProtocolWebSocket.Metadata(opcode: .cont)
        if options.skipHandshake {
            return .success(WebSocketChannel(base: base, role: role, options: options, leftover: [], metadata: metadata))
        }
        switch role {
        case .client:
            let key = Data((0..<16).map { _ in UInt8.random(in: 0...255) }).base64EncodedString()
            var request = "GET \(path) HTTP/1.1\r\nHost: \(host)\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n"
            request += "Sec-WebSocket-Key: \(key)\r\nSec-WebSocket-Version: 13\r\n"
            if !options.subprotocols.isEmpty { request += "Sec-WebSocket-Protocol: \(options.subprotocols.joined(separator: ", "))\r\n" }
            for header in options.additionalHeaders { request += "\(header.name): \(header.value)\r\n" }
            request += "\r\n"
            if let error = base.write(Data(request.utf8)) { return .failure(error) }
            guard case .success(let (head, leftover)) = readHead(base) else { return .failure(.posix(.ECONNRESET)) }
            let (status, headers) = parseHead(head)
            guard status.hasPrefix("HTTP/1.1 101"),
                  headers.first(where: { $0.0.lowercased() == "sec-websocket-accept" })?.1 == acceptValue(for: key) else {
                base.close()
                return .failure(.posix(.EPROTO))
            }
            metadata.subprotocol = headers.first { $0.0.lowercased() == "sec-websocket-protocol" }?.1
            metadata.serverHeaders = headers
            return .success(WebSocketChannel(base: base, role: role, options: options, leftover: leftover, metadata: metadata))
        case .server:
            guard case .success(let (head, leftover)) = readHead(base) else { return .failure(.posix(.ECONNRESET)) }
            let (requestLine, headers) = parseHead(head)
            guard requestLine.hasPrefix("GET "), let key = headers.first(where: { $0.0.lowercased() == "sec-websocket-key" })?.1 else {
                _ = base.write(Data("HTTP/1.1 400 Bad Request\r\nContent-Length: 0\r\n\r\n".utf8))
                base.close()
                return .failure(.posix(.EPROTO))
            }
            let offered = headers.first { $0.0.lowercased() == "sec-websocket-protocol" }?.1
                .split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) } ?? []
            var response = NWProtocolWebSocket.Response(status: .accept, subprotocol: nil, additionalHeaders: options.additionalHeaders)
            if let decide = options.clientRequestHandler {
                let named = headers.map { (name: $0.0, value: $0.1) }
                response = decide.queue.sync { decide.handler(offered, named) }
            }
            guard response.status == .accept else {
                _ = base.write(Data("HTTP/1.1 400 Bad Request\r\nContent-Length: 0\r\n\r\n".utf8))
                base.close()
                return .failure(.posix(.ECONNREFUSED))
            }
            var reply = "HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n"
            reply += "Sec-WebSocket-Accept: \(acceptValue(for: key))\r\n"
            if let chosen = response.subprotocol { reply += "Sec-WebSocket-Protocol: \(chosen)\r\n" }
            for header in response.additionalHeaders ?? [] { reply += "\(header.name): \(header.value)\r\n" }
            reply += "\r\n"
            if let error = base.write(Data(reply.utf8)) { return .failure(error) }
            metadata.subprotocol = response.subprotocol
            metadata.serverHeaders = response.additionalHeaders?.map { ($0.name, $0.value) }
            return .success(WebSocketChannel(base: base, role: role, options: options, leftover: leftover, metadata: metadata))
        }
    }

    /// Reads up to the blank line that ends an HTTP head; returns the head and the bytes after it.
    private static func readHead(_ base: any Channel) -> Result<(String, [UInt8]), NWError> {
        var bytes: [UInt8] = []
        let end: [UInt8] = [13, 10, 13, 10]
        while true {
            if let range = bytes.firstRange(of: end) {
                return .success((String(decoding: bytes[..<range.lowerBound], as: UTF8.self), Array(bytes[range.upperBound...])))
            }
            if bytes.count > 65_536 { return .failure(.posix(.EMSGSIZE)) }
            switch base.read(maximum: 4096) {
            case .data(let data): bytes += data
            case .end: return .failure(.posix(.ECONNRESET))
            case .failed(let error): return .failure(error)
            }
        }
    }

    private static func parseHead(_ head: String) -> (String, [(String, String)]) {
        let lines = head.components(separatedBy: "\r\n")
        var headers: [(String, String)] = []
        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { continue }
            headers.append((String(line[..<colon]).trimmingCharacters(in: .whitespaces),
                            String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespaces)))
        }
        return (lines.first ?? "", headers)
    }

    // MARK: Frames

    /// Why no frame came: the stream ended (nil) or failed.
    private struct Stop: Error {
        var error: NWError?
    }

    private func fill(_ count: Int) -> Stop? {
        while buffer.count < count {
            switch base.read(maximum: max(count - buffer.count, 4096)) {
            case .data(let data): buffer += data
            case .end: return Stop(error: nil)
            case .failed(let error): return Stop(error: error)
            }
        }
        return nil
    }

    private func take(_ count: Int) -> [UInt8] {
        let part = Array(buffer.prefix(count))
        buffer.removeFirst(count)
        return part
    }

    /// The next frame, or why there's none (nil error: the stream ended).
    private func readFrame() -> Result<(fin: Bool, opcode: UInt8, payload: [UInt8]), Stop> {
        if let stop = fill(2) { return .failure(stop) }
        let first = take(2)
        let masked = first[1] & 0x80 != 0
        var length = UInt64(first[1] & 0x7F)
        if length == 126 {
            if let stop = fill(2) { return .failure(stop) }
            let bytes = take(2)
            length = UInt64(bytes[0]) << 8 | UInt64(bytes[1])
        } else if length == 127 {
            if let stop = fill(8) { return .failure(stop) }
            length = take(8).reduce(0) { $0 << 8 | UInt64($1) }
        }
        if options.maximumMessageSize > 0, length > UInt64(options.maximumMessageSize) { return .failure(Stop(error: .posix(.EMSGSIZE))) }
        guard length < UInt64(Int32.max) else { return .failure(Stop(error: .posix(.EMSGSIZE))) }
        var mask: [UInt8] = []
        if masked {
            if let stop = fill(4) { return .failure(stop) }
            mask = take(4)
        }
        if let stop = fill(Int(length)) { return .failure(stop) }
        var payload = take(Int(length))
        if masked { for index in payload.indices { payload[index] ^= mask[index % 4] } }
        return .success((first[0] & 0x80 != 0, first[0] & 0x0F, payload))
    }

    private func writeFrame(opcode: UInt8, payload: [UInt8]) -> NWError? {
        var frame: [UInt8] = [0x80 | opcode]
        let maskBit: UInt8 = role == .client ? 0x80 : 0
        if payload.count < 126 {
            frame.append(maskBit | UInt8(payload.count))
        } else if payload.count <= 0xFFFF {
            frame.append(maskBit | 126)
            frame += [UInt8(payload.count >> 8), UInt8(payload.count & 0xFF)]
        } else {
            frame.append(maskBit | 127)
            frame += (0..<8).reversed().map { UInt8(truncatingIfNeeded: UInt64(payload.count) >> (UInt64($0) * 8)) }
        }
        if role == .client {
            let mask = (0..<4).map { _ in UInt8.random(in: 0...255) }
            frame += mask
            frame += payload.enumerated().map { $0.element ^ mask[$0.offset % 4] }
        } else {
            frame += payload
        }
        return writeLock.withLock { base.write(Data(frame)) }
    }

    /// The next message, with its opcode as metadata. Pings are answered when the options say so.
    func readMessage() -> (ChannelRead, [NWProtocolMetadata]) {
        readLock.withLock {
            if closeReceived { return (.end, []) }
            var message: [UInt8] = []
            var opcode: UInt8?
            while true {
                switch readFrame() {
                case .failure(let stop):
                    return (stop.error.map { .failed($0) } ?? .end, [])
                case .success(let frame):
                    switch frame.opcode {
                    case 0x9:
                        if options.autoReplyPing {
                            _ = writeFrame(opcode: 0xA, payload: frame.payload)
                            continue
                        }
                        return (.data(Data(frame.payload)), [NWProtocolWebSocket.Metadata(opcode: .ping)])
                    case 0xA:
                        let waiting = writeLock.withLock { pongHandlers.isEmpty ? nil : pongHandlers.removeFirst() }
                        if let waiting {
                            waiting.queue.async { waiting.handler(nil) }
                            continue
                        }
                        return (.data(Data(frame.payload)), [NWProtocolWebSocket.Metadata(opcode: .pong)])
                    case 0x8:
                        closeReceived = true
                        let metadata = NWProtocolWebSocket.Metadata(opcode: .close)
                        var reason = Data()
                        if frame.payload.count >= 2 {
                            let code = UInt16(frame.payload[0]) << 8 | UInt16(frame.payload[1])
                            metadata.closeCode = (try? NWProtocolWebSocket.CloseCode(rawValue: code)) ?? .protocolCode(.protocolError)
                            reason = Data(frame.payload.dropFirst(2))
                        } else {
                            metadata.closeCode = .protocolCode(.noStatusReceived)
                        }
                        let reply = writeLock.withLock { () -> Bool in
                            defer { closeSent = true }
                            return !closeSent
                        }
                        if reply { _ = writeFrame(opcode: 0x8, payload: Array(frame.payload.prefix(2))) }
                        return (.data(reason), [metadata])
                    default:
                        if opcode == nil { opcode = frame.opcode }
                        message += frame.payload
                        if options.maximumMessageSize > 0, message.count > options.maximumMessageSize { return (.failed(.posix(.EMSGSIZE)), []) }
                        if frame.fin {
                            let kind = NWProtocolWebSocket.Opcode(rawValue: opcode ?? 0x2) ?? .binary
                            return (.data(Data(message)), [NWProtocolWebSocket.Metadata(opcode: kind)])
                        }
                    }
                }
            }
        }
    }

    /// Sends a message with the opcode its WebSocket metadata gives (binary without one).
    func writeMessage(_ data: Data, metadata: [NWProtocolMetadata]) -> NWError? {
        let socketMetadata = metadata.lazy.compactMap { $0 as? NWProtocolWebSocket.Metadata }.first
        let opcode = socketMetadata?.opcode ?? .binary
        var payload = [UInt8](data)
        switch opcode {
        case .close:
            let code = socketMetadata?.closeCode.rawValue ?? 1000
            payload = [UInt8(code >> 8), UInt8(code & 0xFF)] + payload
            let first = writeLock.withLock { () -> Bool in
                defer { closeSent = true }
                return !closeSent
            }
            guard first else { return nil }
        case .ping:
            if let handler = socketMetadata?.pongHandler { writeLock.withLock { pongHandlers.append(handler) } }
        default: break
        }
        return writeFrame(opcode: opcode.rawValue, payload: payload)
    }

    func read(maximum: Int) -> ChannelRead { readMessage().0 }
    func write(_ data: Data) -> NWError? { writeMessage(data, metadata: []) }
    func shutdownWrite() {}

    func close() {
        let handlers = writeLock.withLock { () -> [(queue: DispatchQueue, handler: @Sendable (NWError?) -> Void)] in
            defer { pongHandlers = [] }
            return pongHandlers
        }
        for waiting in handlers { waiting.queue.async { waiting.handler(.cancelled) } }
        base.close()
    }
}

/// SHA-1, for the handshake's `Sec-WebSocket-Accept` only.
enum SHA1 {
    static func hash(_ message: [UInt8]) -> [UInt8] {
        var h: [UInt32] = [0x67452301, 0xEFCDAB89, 0x98BADCFE, 0x10325476, 0xC3D2E1F0]
        var bytes = message
        let bitLength = UInt64(message.count) * 8
        bytes.append(0x80)
        while bytes.count % 64 != 56 { bytes.append(0) }
        bytes += (0..<8).reversed().map { UInt8(truncatingIfNeeded: bitLength >> (UInt64($0) * 8)) }
        var w = [UInt32](repeating: 0, count: 80)
        for chunk in stride(from: 0, to: bytes.count, by: 64) {
            for i in 0..<16 {
                let j = chunk + i * 4
                w[i] = UInt32(bytes[j]) << 24 | UInt32(bytes[j + 1]) << 16 | UInt32(bytes[j + 2]) << 8 | UInt32(bytes[j + 3])
            }
            for i in 16..<80 {
                let x = w[i - 3] ^ w[i - 8] ^ w[i - 14] ^ w[i - 16]
                w[i] = x << 1 | x >> 31
            }
            var (a, b, c, d, e) = (h[0], h[1], h[2], h[3], h[4])
            for i in 0..<80 {
                let (f, k): (UInt32, UInt32)
                switch i {
                case 0..<20: (f, k) = ((b & c) | (~b & d), 0x5A827999)
                case 20..<40: (f, k) = (b ^ c ^ d, 0x6ED9EBA1)
                case 40..<60: (f, k) = ((b & c) | (b & d) | (c & d), 0x8F1BBCDC)
                default: (f, k) = (b ^ c ^ d, 0xCA62C1D6)
                }
                let temp = (a << 5 | a >> 27) &+ f &+ e &+ k &+ w[i]
                (e, d, c, b, a) = (d, c, b << 30 | b >> 2, a, temp)
            }
            h[0] = h[0] &+ a; h[1] = h[1] &+ b; h[2] = h[2] &+ c; h[3] = h[3] &+ d; h[4] = h[4] &+ e
        }
        return h.flatMap { value in (0..<4).reversed().map { UInt8(truncatingIfNeeded: value >> (UInt32($0) * 8)) } }
    }
}

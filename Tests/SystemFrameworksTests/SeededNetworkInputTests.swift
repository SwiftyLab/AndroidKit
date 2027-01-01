import Dispatch
import Foundation
@testable import Network
import Testing
#if canImport(Glibc)
import Glibc
#elseif canImport(Android)
import Android
#endif

// Seeded random input for Network's parsers. A framer sees the same messages however the bytes arrive: one at a
// time, in large bursts, or split across a header. Addresses and TXT records either parse or are refused, never
// crash, and what parses reads back the same.

/// SplitMix64, so a failing seed reproduces.
struct NetworkSeededGenerator: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

@Suite(.serialized) struct SeededNetworkInputTests {
    let queue = DispatchQueue(label: "test.network.seeded")

    @Test(arguments: [UInt64(7), 42, 1999])
    func framedMessagesSurviveAnySplitOfTheStream(seed: UInt64) throws {
        var rng = NetworkSeededGenerator(seed: seed)
        let payloads = (0..<24).map { _ in
            Data((0..<Int.random(in: 0...2_500, using: &rng)).map { _ in UInt8.random(in: 0...255, using: &rng) })
        }
        let tags = payloads.indices.map { UInt8(truncatingIfNeeded: $0 * 3) }
        var stream = Data()
        for (payload, tag) in zip(payloads, tags) {
            stream.append(contentsOf: withUnsafeBytes(of: UInt32(payload.count).bigEndian) { Array($0) })
            stream.append(tag)
            stream.append(payload)
        }

        // The listener frames; the client sends raw bytes in random pieces.
        let framed = NWParameters.tcp
        framed.defaultProtocolStack.applicationProtocols.insert(NWProtocolFramer.Options(definition: LengthPrefixFramer.definition), at: 0)
        let listener = try NWListener(using: framed, on: .any)
        defer { listener.cancel() }
        let ready = Inbox<NWListener.State>()
        let received = Inbox<(data: Data, tag: UInt8?)>()
        listener.stateUpdateHandler = { ready.put($0) }
        listener.newConnectionHandler = { [queue] connection in
            connection.start(queue: queue)
            @Sendable func loop() {
                connection.receiveMessage { data, context, _, error in
                    guard error == nil else { return }
                    let message = context?.protocolMetadata(definition: LengthPrefixFramer.definition) as? NWProtocolFramer.Message
                    received.put((data ?? Data(), message?["tag"] as? UInt8))
                    loop()
                }
            }
            loop()
        }
        listener.start(queue: queue)
        // Deadlines are generous: the full test run loads the machine.
        #expect(ready.wait(timeout: 30) { $0 == .ready } == .ready, "seed \(seed): the listener went \(ready.all)")
        let port = try #require(listener.port)

        let raw = NWConnection(host: "127.0.0.1", port: port, using: .tcp)
        let states = Inbox<NWConnection.State>()
        raw.stateUpdateHandler = { states.put($0) }
        raw.start(queue: queue)
        #expect(states.wait(timeout: 30) { $0 == .ready } == .ready, "seed \(seed): the connection went \(states.all)")
        var offset = 0
        while offset < stream.count {
            // Mostly small pieces, so headers split, with now and then a large burst.
            let size = Int.random(in: 0..<8, using: &rng) == 0 ? Int.random(in: 1...9_000, using: &rng) : Int.random(in: 1...7, using: &rng)
            let piece = stream[offset..<min(stream.count, offset + size)]
            raw.send(content: Data(piece), completion: .idempotent)
            offset += piece.count
        }
        let deadline = Date().addingTimeInterval(30)
        while received.all.count < payloads.count && Date() < deadline { usleep(10_000) }
        #expect(received.all.count == payloads.count, "seed \(seed): \(received.all.count) of \(payloads.count) messages arrived")
        let all = received.all
        #expect(all.map(\.data) == payloads, "seed \(seed)")
        #expect(all.map(\.tag) == tags.map { Optional($0) }, "seed \(seed)")
        raw.cancel()
    }

    @Test func addressesParseOrAreRefusedAndReadBackTheSame() {
        var rng = NetworkSeededGenerator(seed: 11)
        let alphabet = Array("0123456789abcdefABCDEF:.%/ -x")
        var parsed4 = 0, parsed6 = 0
        for round in 0..<20_000 {
            let length = Int.random(in: 0...40, using: &rng)
            var text = String((0..<length).map { _ in alphabet.randomElement(using: &rng)! })
            // Every few rounds, a well-formed address with one edit, so the parsers see near misses too.
            if round % 4 == 0 {
                text = round % 8 == 0 ? (0..<4).map { _ in String(Int.random(in: 0...300, using: &rng)) }.joined(separator: ".")
                    : (0..<8).map { _ in String(Int.random(in: 0...0xFFFF, using: &rng), radix: 16) }.joined(separator: ":")
            }
            if let address = IPv4Address(text) {
                parsed4 += 1
                #expect(address.rawValue.count == 4)
                #expect(IPv4Address(address.rawValue) == address)
                // lint-allow: description: an address's text is its dotted form on iOS, which reads back as the address
                #expect(IPv4Address(address.debugDescription)?.rawValue == address.rawValue, "\(text)")
            }
            if let address = IPv6Address(text) {
                parsed6 += 1
                #expect(address.rawValue.count == 16)
                #expect(IPv6Address(address.rawValue)?.rawValue == address.rawValue)
            }
        }
        #expect(parsed4 > 100 && parsed6 > 100)
        #expect(IPv4Address("256.1.1.1") == nil && IPv4Address("10.0.0.1") != nil && IPv6Address("::1") != nil)
    }

    @Test func txtRecordsFromAnyBytesKeepTheirEntries() {
        var rng = NetworkSeededGenerator(seed: 5)
        for _ in 0..<5_000 {
            let bytes = Data((0..<Int.random(in: 0...120, using: &rng)).map { _ in UInt8.random(in: 0...255, using: &rng) })
            let record = NWTXTRecord(bytes)
            // Whatever it read, writing it out and reading it again gives the same entries.
            let again = NWTXTRecord(record.data)
            #expect(again.dictionary == record.dictionary)
            // And so does a record changed after it was read, which is written out again.
            var edited = record
            edited["seen"] = "1"
            #expect(NWTXTRecord(edited.data).dictionary == edited.dictionary)
        }
        var built = NWTXTRecord()
        built["path"] = "/workshops"
        built["v"] = "2"
        #expect(NWTXTRecord(built.data).dictionary == ["path": "/workshops", "v": "2"])
    }
}

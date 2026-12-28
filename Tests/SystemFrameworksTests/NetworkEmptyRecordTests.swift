import Dispatch
import Foundation
import Network
import Testing

extension NetworkConnectionTests {
    @Test(.sharedState) func emptyTXTRecordSurvivesAUDPRequestAndReply() throws {
        let record = nw_txt_record_create_dictionary()
        let byte: [UInt8] = [1]
        try #require(nw_txt_record_set_key(record, "flag", nil, 0))
        try #require(nw_txt_record_set_key(record, "empty", byte, 0))
        var keys: [String] = []
        let applied = nw_txt_record_apply(record) { key, kind, bytes, count in
            let name = String(cString: key)
            keys.append(name)
            let expected = name == "flag" ? nw_txt_record_find_key_no_value : nw_txt_record_find_key_empty_value
            return kind == expected && UnsafeBufferPointer(start: bytes, count: count).isEmpty
        }
        #expect(applied)
        #expect(keys == ["flag", "empty"])
        try #require(nw_txt_record_remove_key(record, "flag"))
        try #require(nw_txt_record_remove_key(record, "empty"))
        var wire: Data?
        let accessed = nw_txt_record_access_bytes(record) { bytes, count in
            wire = Data(bytes: bytes, count: count)
            return nw_txt_record_is_equal(record, nw_txt_record_create_with_bytes(bytes, count))
        }
        try #require(accessed)
        let payload = try #require(wire)
        #expect(payload.isEmpty)

        let callbacks = DispatchQueue(label: "record.datagram")
        let parameters = NWParameters.udp.localEndpoint(.hostPort(host: .ipv4(.loopback), port: .any))
        let listener = try NWListener(using: parameters, on: .any)
        let states = Inbox<NWListener.State>()
        let accepted = Inbox<NWConnection>()
        listener.stateUpdateHandler = { states.put($0) }
        listener.newConnectionHandler = { accepted.put($0) }
        listener.start(queue: callbacks)
        defer { listener.cancel() }
        try #require(states.wait(where: { $0 == .ready }) != nil)
        let client = NWConnection(host: .ipv4(.loopback), port: try #require(listener.port), using: .udp)
        client.start(queue: callbacks)
        defer { client.cancel() }
        client.send(content: payload, completion: .idempotent)
        let peer = try #require(accepted.wait())
        peer.start(queue: callbacks)
        defer { peer.cancel() }
        let reply = Inbox<Data>()
        peer.receiveMessage { data, _, complete, error in
            guard let data, complete, error == nil else {
                Issue.record("The empty request was mistaken for end of stream")
                return
            }
            peer.send(content: data, completion: .idempotent)
        }
        client.receiveMessage { data, _, complete, error in
            if let data, complete, error == nil { reply.put(data) }
        }
        #expect(reply.wait() == payload)
    }
}

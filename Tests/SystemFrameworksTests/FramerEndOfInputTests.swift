import Dispatch
import Foundation
@testable import Network
import Testing

@Suite struct FramerEndOfInputTests {
    private final class Pipe: Channel, @unchecked Sendable {
        let descriptor: Int32? = nil
        let localEndpoint: NWEndpoint? = nil
        let remoteEndpoint: NWEndpoint? = nil
        let isDatagram = false
        let writes = Inbox<Data>()
        let events = Inbox<String>()
        private let lock = NSLock()
        private var parts: [ChannelRead]

        init(_ parts: [ChannelRead]) { self.parts = parts }
        func read(maximum: Int) -> ChannelRead {
            lock.withLock { parts.isEmpty ? .end : parts.removeFirst() }
        }
        func write(_ data: Data) -> NWError? { writes.put(data); return nil }
        func shutdownWrite() { events.put("shutdown") }
        func close() { events.put("closed") }
    }

    @Test func trailingBytesBecomeACompleteFrameAtEndOfInputAndCleanupRunsOnce() throws {
        let stream = Pipe([.data(Data([2, 41, 42]))])
        let seen = Inbox<Data>()
        let definition = NWProtocolFramer.Definition(label: "trailer") { instance in
            instance.handlers.input = { framer in
                let header = seen.all.isEmpty
                _ = framer.parseInput(minimumIncompleteLength: 1, maximumLength: header ? 1 : 2) { buffer, complete in
                    guard let buffer else { return 0 }
                    let bytes = Data(buffer)
                    seen.put(bytes)
                    if complete { framer.deliverInput(data: bytes, message: .init(instance: framer), isComplete: true) }
                    return bytes.count
                }
                return 3
            }
            instance.handlers.stop = { _ in stream.events.put("stopping"); return false }
            instance.handlers.cleanup = { _ in stream.events.put("cleanup") }
            return .ready
        }
        let channel = FramerChannel(base: stream, options: .init(definition: definition), parameters: .tcp)
        try #require(channel.start() == nil)
        let (payload, metadata) = channel.readMessage()
        if case .data(let data) = payload {
            #expect(data == Data([41, 42]))
            #expect(metadata.first?.definition == definition)
        } else {
            Issue.record("The trailer was discarded at end of input")
        }
        #expect(seen.all == [Data([2]), Data([41, 42])])
        channel.close()
        channel.close()
        try #require(stream.events.wait { $0 == "closed" } != nil)
        #expect(stream.events.all == ["stopping", "cleanup", "closed"])
    }

    @Test func missingFramerFailureCodeBecomesAnAbortAndStopsTheTransport() {
        let stream = Pipe([])
        let definition = NWProtocolFramer.Definition(label: "aborted") { instance in
            instance.markFailed(error: nil)
            return .ready
        }
        let channel = FramerChannel(base: stream, options: .init(definition: definition), parameters: .tcp)
        #expect(channel.start() == .posix(.ECONNABORTED))
        #expect(channel.write(Data([1])) == .posix(.ECONNABORTED))
        #expect(stream.writes.all.isEmpty)
        #expect(stream.events.all == ["closed"])
        channel.close()
    }

    @Test func disconnectedProxyAbortsTheHandshakeWithoutWritingAConnectRequest() {
        let pipe = Pipe([.failed(.posix(.ECONNRESET))])
        let failure = Connector.socksHandshake(pipe, host: .ipv4(.loopback), port: 8000, credential: nil)
        #expect(failure == .posix(.EPROTO))
        #expect(pipe.writes.all == [Data([5, 1, 0])])
    }

    @Test func failedProxyHonorsFailoverAndCancellationBeforeAnyDirectConnection() {
        let params = NWParameters.tcp
        params.defaultProtocolStack.internetProtocol = nil
        let context = NWParameters.PrivacyContext(description: "offline")
        let target = NWEndpoint.hostPort(host: .ipv4(.loopback), port: 4321)
        for failover in [false, true] {
            var proxy = ProxyConfiguration(socksv5Proxy: .unix(path: String(repeating: "x", count: 512)))
            proxy.allowFailover = failover
            context.proxyConfigurations = [proxy]
            params.setPrivacyContext(context)
            switch Connector.connect(to: target, using: params, isCancelled: { true }) {
            case .failure(let error):
                #expect(error == (failover ? NWError.cancelled : .posix(.ENAMETOOLONG)))
            case .success(let result):
                result.channel.close()
                Issue.record("A cancelled fallback must not create a connection")
            }
        }
    }

    @Test func groupCallbackWrapsTheSuppliedGroupWithoutOpeningItsSocket() throws {
        let listener = try NWListener(using: .udp)
        let bridge = NWCObject(NWCListener(listener))
        let group = try NWMulticastGroup(for: [.hostPort(host: "239.1.2.3", port: 4321)])
        let incoming = NWConnectionGroup(with: group, using: .udp)
        let delivered = Inbox<Bool>()
        nw_listener_set_new_connection_group_handler(bridge) { raw in
            let wrapped: NWCGroup = nwUnwrap(raw)
            delivered.put(wrapped.group === incoming)
        }
        let forward = try #require(listener.newConnectionGroupHandler)
        forward(incoming)
        #expect(delivered.all == [true])
        nw_listener_set_new_connection_group_handler(bridge, nil)
        #expect(listener.newConnectionGroupHandler == nil && incoming.state == .setup)
    }
}

extension FramerEndOfInputTests {
    @Test func emptyStreamProvidesACompleteZeroLengthWindowOnlyWhenTheMinimumAllowsIt() throws {
        let pipe = Pipe([])
        let events = Inbox<String>()
        let definition = NWProtocolFramer.Definition(label: "empty") { instance in
            instance.handlers.input = { framer in
                let available = framer.parseInput(minimumIncompleteLength: 0, maximumLength: 2) { window, complete in
                    if complete && window?.count == 0 { events.put("empty") }
                    return 0
                }
                let more = framer.parseInput(minimumIncompleteLength: 1, maximumLength: 2) { window, complete in
                    if complete && window == nil { events.put("missing") }
                    return 0
                }
                if available && !more { events.put("done") }
                return 1
            }
            return .ready
        }
        let channel = FramerChannel(base: pipe, options: .init(definition: definition), parameters: .tcp)
        defer { channel.close() }
        try #require(channel.start() == nil)
        if case .end = channel.read(maximum: 1) {
            #expect(events.all == ["empty", "missing", "done"])
        } else {
            Issue.record("Empty input should have reached EOF")
        }
    }

    @Test func aRemovedBrowseResultDoesNotAdvertiseStaleRecordsOrInterfaces() {
        let empty = NWCObject(NWCBrowseResult(result: nil))
        #expect(nw_browse_result_copy_txt_record_object(empty) == nil)
        #expect(nw_browse_result_get_interfaces_count(empty) == 0)
        var count = 0
        nw_browse_result_enumerate_interfaces(empty) { _ in count += 1; return true }
        #expect(count == 0)
        #expect(nw_browse_result_get_changes(empty, nil) == nw_browse_result_change_t(nw_browse_result_change_invalid))
    }
}

extension FramerEndOfInputTests {
    private final class FixedGroup: NWGroupDescriptor {
        let members: [NWEndpoint] = [.hostPort(host: "239.2.3.4", port: 4040)]
    }

    @Test func fixedGroupRejectsAdditionalMembersAndHasNoPathBeforeStartup() {
        let descriptor = FixedGroup()
        let connection = NWConnectionGroup(with: descriptor, using: .udp)
        let group = NWCObject(NWCGroup(connection))
        let copy = nw_connection_group_copy_descriptor(group)
        let addition = nw_endpoint_create_host("239.2.3.5", "4040")
        #expect(!nw_group_descriptor_add_endpoint(copy, addition))
        #expect(descriptor.members.count == 1)
        let context = nw_content_context_create("unsent")
        #expect(nw_connection_group_copy_path_for_message(group, context) == nil)
        #expect(nw_connection_group_copy_local_endpoint_for_message(group, context) == nil)
    }
}

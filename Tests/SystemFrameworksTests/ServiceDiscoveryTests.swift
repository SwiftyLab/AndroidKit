import Dispatch
import Foundation
@testable import Network
import Testing
import UIKitPlatform

/// Service discovery that the test drives: browses report what `emit` sends, resolves answer from `resolved`.
final class FakeServiceDiscovery: ServiceDiscoveryService, @unchecked Sendable {
    private let lock = NSLock()
    private var browsers: [Int: @Sendable (ServiceBrowseEvent) -> Void] = [:]
    private var registrations: [Int: (DiscoveredService, @Sendable (ServiceRegistrationEvent) -> Void)] = [:]
    private var next = 1
    var resolved: [DiscoveredService: ResolvedService] = [:]
    private(set) var stopped: [Int] = []
    private(set) var registered: [(name: String?, type: String, port: UInt16, attributes: [(String, Data?)])] = []
    private(set) var unregistered: [Int] = []

    func browse(type: String, domain: String?, handler: @escaping @Sendable (ServiceBrowseEvent) -> Void) -> Int {
        let token = lock.withLock { () -> Int in
            defer { next += 1 }
            browsers[next] = handler
            return next
        }
        handler(.started)
        return token
    }

    func stopBrowsing(_ token: Int) {
        lock.withLock {
            browsers[token] = nil
            stopped.append(token)
        }
    }

    func emit(_ event: ServiceBrowseEvent) {
        for handler in lock.withLock({ Array(browsers.values) }) { handler(event) }
    }

    func resolve(_ service: DiscoveredService, completion: @escaping @Sendable (Result<ResolvedService, ServiceDiscoveryError>) -> Void) {
        let answer = lock.withLock { resolved[service] }
        DispatchQueue.global().async { completion(answer.map { .success($0) } ?? .failure(.noSuchName)) }
    }

    func register(name: String?, type: String, domain: String?, port: UInt16, attributes: [(String, Data?)],
                  handler: @escaping @Sendable (ServiceRegistrationEvent) -> Void) -> Int {
        let service = DiscoveredService(name: name ?? "Device", type: type)
        let token = lock.withLock { () -> Int in
            defer { next += 1 }
            registrations[next] = (service, handler)
            registered.append((name, type, port, attributes))
            return next
        }
        handler(.registered(service))
        return token
    }

    func unregister(_ token: Int) {
        let entry = lock.withLock { () -> (DiscoveredService, @Sendable (ServiceRegistrationEvent) -> Void)? in
            unregistered.append(token)
            return registrations.removeValue(forKey: token)
        }
        if let (service, handler) = entry { handler(.unregistered(service)) }
    }
}

@Suite(.serialized) struct ServiceDiscoveryTests {
    typealias Report = (results: Set<NWBrowser.Result>, changes: Set<NWBrowser.Result.Change>)

    private func withDiscovery(_ discovery: FakeServiceDiscovery?, _ body: () throws -> Void) rethrows {
        NetworkServices.serviceDiscoveryOverride = discovery
        defer { NetworkServices.serviceDiscoveryOverride = nil }
        try body()
    }

    @Test func browsingReportsFoundAndLostServices() throws {
        let discovery = FakeServiceDiscovery()
        try withDiscovery(discovery) {
            let browser = NWBrowser(for: .bonjour(type: "_demo._tcp", domain: nil), using: .tcp)
            let states = Inbox<NWBrowser.State>()
            let reports = Inbox<Report>()
            browser.stateUpdateHandler = { states.put($0) }
            browser.browseResultsChangedHandler = { reports.put(($0, $1)) }
            browser.start(queue: DispatchQueue(label: "browser"))
            #expect(states.wait { $0 == .ready } == .ready)

            let printer = DiscoveredService(name: "Printer", type: "_demo._tcp.")
            discovery.emit(.found(printer))
            let added = try #require(reports.wait { !$0.results.isEmpty })
            let result = try #require(added.results.first)
            #expect(result.endpoint == .service(name: "Printer", type: "_demo._tcp", domain: "local.", interface: nil))
            #expect(result.metadata == .none)
            #expect(added.changes == [.added(result)])
            #expect(browser.browseResults == [result])

            discovery.emit(.lost(printer))
            let removed = try #require(reports.wait { $0.results.isEmpty })
            #expect(removed.changes == [.removed(result)])
            browser.cancel()
            #expect(states.wait { $0 == .cancelled } == .cancelled)
            #expect(discovery.stopped.count == 1)
        }
    }

    @Test func browsingWithTXTRecordsResolvesEachService() throws {
        let discovery = FakeServiceDiscovery()
        let service = DiscoveredService(name: "Lamp", type: "_demo._tcp")
        discovery.resolved[service] = ResolvedService(host: "192.0.2.4", port: 8080, attributes: ["model": Data("A1".utf8), "flag": nil])
        try withDiscovery(discovery) {
            let browser = NWBrowser(for: .bonjourWithTXTRecord(type: "_demo._tcp", domain: "local."), using: .tcp)
            let reports = Inbox<Report>()
            browser.browseResultsChangedHandler = { reports.put(($0, $1)) }
            browser.start(queue: DispatchQueue(label: "browser"))
            discovery.emit(.found(service))
            let report = try #require(reports.wait { !$0.results.isEmpty })
            let result = try #require(report.results.first)
            guard case .bonjour(let record) = result.metadata else {
                Issue.record("no TXT record: \(result.metadata)")
                return
            }
            #expect(record["model"] == "A1")
            #expect(record.getEntry(for: "flag") == NWTXTRecord.Entry.none)
            #expect(result.endpoint.txtRecord == record)
            browser.cancel()
        }
    }

    @Test func withoutServiceDiscoveryABrowserFails() {
        withDiscovery(nil) {
            let browser = NWBrowser(for: .bonjour(type: "_demo._tcp", domain: nil), using: .tcp)
            let states = Inbox<NWBrowser.State>()
            browser.stateUpdateHandler = { states.put($0) }
            browser.start(queue: DispatchQueue(label: "browser"))
            #expect(states.wait { if case .failed = $0 { true } else { false } } == .failed(.dns(-65563)))
        }
    }

    @Test func changesBetweenResults() {
        let endpoint = NWEndpoint.service(name: "A", type: "_demo._tcp", domain: "local.", interface: nil)
        let plain = NWBrowser.Result(endpoint: endpoint, metadata: .none)
        let withRecord = NWBrowser.Result(endpoint: endpoint, metadata: .bonjour(NWTXTRecord(["k": "v"])))
        #expect(NWBrowser.Result.Change(between: nil, plain) == .added(plain))
        #expect(NWBrowser.Result.Change(between: plain, nil) == .removed(plain))
        #expect(NWBrowser.Result.Change(between: plain, plain) == .identical)
        #expect(NWBrowser.Result.Change(between: plain, withRecord) == .changed(old: plain, new: withRecord, flags: .metadataChanged))
        #expect(Set([plain, withRecord]).count == 2)
    }

    @Test func aListenerAdvertisesItsServiceWhileReady() throws {
        let discovery = FakeServiceDiscovery()
        try withDiscovery(discovery) {
            var record = NWTXTRecord()
            record["path"] = "/status"
            let listener = try NWListener(service: NWListener.Service(name: "Demo", type: "_demo._tcp", txtRecord: record), using: .tcp)
            let changes = Inbox<String>()
            let states = Inbox<NWListener.State>()
            listener.stateUpdateHandler = { states.put($0) }
            listener.serviceRegistrationUpdateHandler = { change in
                switch change {
                case .add(let endpoint): changes.put("add \(endpoint)")
                case .remove(let endpoint): changes.put("remove \(endpoint)")
                }
            }
            listener.newConnectionHandler = { $0.cancel() }
            listener.start(queue: DispatchQueue(label: "listener"))
            #expect(states.wait { $0 == .ready } == .ready)
            #expect(changes.wait { $0.hasPrefix("add") } == "add Demo._demo._tcp.local.")
            let registered = try #require(discovery.registered.first)
            #expect(registered.name == "Demo")
            #expect(registered.type == "_demo._tcp")
            #expect(registered.port == listener.port?.rawValue)
            #expect(registered.attributes.first?.0 == "path")
            #expect(registered.attributes.first?.1 == Data("/status".utf8))
            listener.cancel()
            #expect(discovery.unregistered.count == 1)
            #expect(changes.wait { $0.hasPrefix("remove") } != nil)
        }
    }

    @Test func aConnectionToABrowsedServiceResolvesIt() throws {
        let discovery = FakeServiceDiscovery()
        try withDiscovery(discovery) {
            let queue = DispatchQueue(label: "service-connection")
            let listener = try NWListener(using: .tcp, on: .any)
            let ready = Inbox<NWListener.State>()
            let accepted = Inbox<Bool>()
            listener.stateUpdateHandler = { ready.put($0) }
            listener.newConnectionHandler = { connection in
                accepted.put(true)
                connection.start(queue: queue)
            }
            listener.start(queue: queue)
            #expect(ready.wait { $0 == .ready } == .ready)
            let port = try #require(listener.port)
            discovery.resolved[DiscoveredService(name: "Echo", type: "_demo._tcp")] = ResolvedService(host: "127.0.0.1", port: port.rawValue)

            let connection = NWConnection(to: .service(name: "Echo", type: "_demo._tcp", domain: "local.", interface: nil), using: .tcp)
            let states = Inbox<NWConnection.State>()
            connection.stateUpdateHandler = { states.put($0) }
            connection.start(queue: queue)
            #expect(states.wait { $0 == .ready } == .ready)
            #expect(accepted.wait() == true)
            connection.cancel()

            let missing = NWConnection(to: .service(name: "Nobody", type: "_demo._tcp", domain: "local.", interface: nil), using: .tcp)
            let missingStates = Inbox<NWConnection.State>()
            missing.stateUpdateHandler = { missingStates.put($0) }
            missing.start(queue: queue)
            #expect(missingStates.wait { if case .waiting = $0 { true } else { false } } == .waiting(.dns(-65538)))
            missing.cancel()
            listener.cancel()
        }
    }

    // The C API: TXT records as dictionaries and wire bytes, and a browser over the same discovery.
    @Test func cTXTRecordsKeepKeysAndBytes() {
        let record = nw_txt_record_create_dictionary()
        #expect(nw_txt_record_is_dictionary(record))
        let value: [UInt8] = Array("on".utf8)
        #expect(nw_txt_record_set_key(record, "mode", value, value.count))
        #expect(nw_txt_record_set_key(record, "flag", nil, 0))
        #expect(nw_txt_record_set_key(record, "blank", value, 0))
        #expect(!nw_txt_record_set_key(record, "bad=key", value, value.count))
        #expect(nw_txt_record_get_key_count(record) == 3)
        #expect(nw_txt_record_find_key(record, "mode") == nw_txt_record_find_key_non_empty_value)
        #expect(nw_txt_record_find_key(record, "flag") == nw_txt_record_find_key_no_value)
        #expect(nw_txt_record_find_key(record, "blank") == nw_txt_record_find_key_empty_value)
        #expect(nw_txt_record_find_key(record, "absent") == nw_txt_record_find_key_not_present)
        var read: String?
        #expect(nw_txt_record_access_key(record, "mode") { _, _, bytes, count in
            read = bytes.map { String(decoding: UnsafeBufferPointer(start: $0, count: count), as: UTF8.self) }
            return true
        })
        #expect(read == "on")
        var keys: [String] = []
        #expect(nw_txt_record_apply(record) { key, _, _, _ in
            keys.append(String(cString: key))
            return true
        })
        #expect(Set(keys) == ["mode", "flag", "blank"])

        var wire: [UInt8] = []
        _ = nw_txt_record_access_bytes(record) { bytes, count in
            wire = Array(UnsafeBufferPointer(start: bytes, count: count))
            return true
        }
        let parsed = nw_txt_record_create_with_bytes(wire, wire.count)
        #expect(nw_txt_record_is_equal(record, parsed))
        let copy = nw_txt_record_copy(record)
        #expect(nw_txt_record_remove_key(record, "flag"))
        #expect(nw_txt_record_get_key_count(record) == 2)
        #expect(nw_txt_record_get_key_count(copy) == 3)

        let endpoint = nw_endpoint_create_bonjour_service("Printer", "_demo._tcp", "local.")
        defer { withExtendedLifetime(endpoint) {} }
        #expect(String(cString: nw_endpoint_get_bonjour_service_name(endpoint)) == "Printer")
        #expect(String(cString: nw_endpoint_get_bonjour_service_type(endpoint)) == "_demo._tcp")
        #expect(String(cString: nw_endpoint_get_bonjour_service_domain(endpoint)) == "local.")

        let descriptor = nw_browse_descriptor_create_bonjour_service("_demo._tcp", nil)
        defer { withExtendedLifetime(descriptor) {} }
        nw_browse_descriptor_set_include_txt_record(descriptor, true)
        #expect(nw_browse_descriptor_get_include_txt_record(descriptor))
        #expect(String(cString: nw_browse_descriptor_get_bonjour_service_type(descriptor)) == "_demo._tcp")
        #expect(nw_browse_descriptor_get_bonjour_service_domain(descriptor) == nil)
    }

    @Test func cBrowsersReportEachChange() throws {
        let discovery = FakeServiceDiscovery()
        try withDiscovery(discovery) {
            let browser = nw_browser_create(nw_browse_descriptor_create_bonjour_service("_demo._tcp", nil), nil)
            let states = Inbox<Int>()
            let changes = Inbox<String>()
            nw_browser_set_queue(browser, DispatchQueue(label: "c-browser"))
            nw_browser_set_state_changed_handler(browser) { state, _ in states.put(Int(state.rawValue)) }
            nw_browser_set_browse_results_changed_handler(browser) { old, new, complete in
                let change = nw_browse_result_get_changes(old, new)
                let endpoint = change == nw_browse_result_change_t(nw_browse_result_change_result_removed) ? old : new
                // The name lives as long as the endpoint does.
                let service = nw_browse_result_copy_endpoint(endpoint)
                let name = withExtendedLifetime(service) { String(cString: nw_endpoint_get_bonjour_service_name(service)) }
                changes.put("\(change) \(name) \(complete)")
            }
            nw_browser_start(browser)
            #expect(states.wait { $0 == Int(nw_browser_state_ready.rawValue) } != nil)
            let printer = DiscoveredService(name: "Printer", type: "_demo._tcp.")
            discovery.emit(.found(printer))
            #expect(changes.wait { $0.hasPrefix("\(nw_browse_result_change_result_added) ") } == "2 Printer true")
            discovery.emit(.lost(printer))
            #expect(changes.wait { $0.hasPrefix("\(nw_browse_result_change_result_removed) ") } == "4 Printer true")
            nw_browser_cancel(browser)
            #expect(states.wait { $0 == Int(nw_browser_state_cancelled.rawValue) } != nil)
        }
    }
}

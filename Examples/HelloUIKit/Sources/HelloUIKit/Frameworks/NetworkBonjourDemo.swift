import Network
import UIKit

/// Bonjour on the local network: a listener advertised as a service (`NWListener.service`), a browser for that
/// type with TXT records (`NWBrowser`), and a connection to a service it found, which resolves it.
final class NetworkBonjourDemoViewController: NetworkDemoScreen {
    private static let serviceType = "_akdemo._tcp"
    private let queue = DispatchQueue(label: "demo.network.bonjour")
    private var listener: NWListener?
    private var browser: NWBrowser?
    private var connection: NWConnection?
    private var cBrowser: nw_browser_t?
    private var results: [NWBrowser.Result] = []
    private let advertisedLabel = UILabel()
    private let resultsLabel = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Bonjour"
        advertisedLabel.numberOfLines = 0
        resultsLabel.numberOfLines = 0
        resultsLabel.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
        stack.addArrangedSubview(heading("Advertise"))
        stack.addArrangedSubview(note("A TCP listener advertised as \(Self.serviceType) with a TXT record. Other devices on the network browsing for the type see it too."))
        stack.addArrangedSubview(advertisedLabel)
        stack.addArrangedSubview(row([
            button("Advertise") { [weak self] in self?.advertise() },
            button("Stop") { [weak self] in self?.stopAdvertising() },
        ]))
        stack.addArrangedSubview(heading("Browse"))
        stack.addArrangedSubview(note("Services of the type with their TXT records, as they come and go."))
        stack.addArrangedSubview(resultsLabel)
        stack.addArrangedSubview(row([
            button("Browse") { [weak self] in self?.browse() },
            button("Connect to first") { [weak self] in self?.connectToFirst() },
        ]))
        stack.addArrangedSubview(heading("C API"))
        stack.addArrangedSubview(note("The same browse through nw_browser_* with each result's nw_txt_record, and a TXT record built with nw_txt_record_set_key."))
        stack.addArrangedSubview(row([
            button("Browse in C") { [weak self] in self?.browseInC() },
            button("Build a TXT record") { [weak self] in self?.buildTXTRecord() },
        ]))
        stack.addArrangedSubview(logView)
        advertisedLabel.text = "Not advertised"
        resultsLabel.text = "Not browsing"
        advertise()
        browse()
    }

    deinit {
        if let cBrowser { nw_browser_cancel(cBrowser) }
        connection?.cancel()
        browser?.cancel()
        listener?.cancel()
    }

    private func advertise() {
        stopAdvertising()
        do {
            var record = NWTXTRecord()
            record["model"] = UIDevice.current.model
            record["version"] = "1"
            let listener = try NWListener(service: NWListener.Service(name: "AndroidKit demo", type: Self.serviceType, txtRecord: record), using: .tcp)
            listener.stateUpdateHandler = { [weak self] state in self?.log("Listener: \(state)") }
            listener.serviceRegistrationUpdateHandler = { [weak self] change in
                switch change {
                case .add(let endpoint):
                    self?.log("Advertised as \(endpoint)")
                    DispatchQueue.main.async { self?.advertisedLabel.text = "Advertised: \(endpoint)" }
                case .remove(let endpoint):
                    self?.log("No longer advertised: \(endpoint)")
                    DispatchQueue.main.async { self?.advertisedLabel.text = "Not advertised" }
                }
            }
            listener.newConnectionHandler = { [weak self] client in
                self?.log("Accepted \(client.endpoint)")
                client.start(queue: self?.queue ?? .main)
                client.send(content: Data("Hello from the advertised service\n".utf8), completion: .contentProcessed { _ in client.cancel() })
            }
            listener.start(queue: queue)
            self.listener = listener
        } catch {
            log("Couldn't make the listener: \(error)")
        }
    }

    private func stopAdvertising() {
        listener?.cancel()
        listener = nil
    }

    private func browse() {
        browser?.cancel()
        let browser = NWBrowser(for: .bonjourWithTXTRecord(type: Self.serviceType, domain: nil), using: .tcp)
        browser.stateUpdateHandler = { [weak self] state in self?.log("Browser: \(state)") }
        browser.browseResultsChangedHandler = { [weak self] results, changes in
            for change in changes {
                switch change {
                case .added(let result): self?.log("Found \(result.endpoint)")
                case .removed(let result): self?.log("Lost \(result.endpoint)")
                case .changed(_, let new, _): self?.log("Changed \(new.endpoint)")
                case .identical: break
                }
            }
            let sorted = results.sorted { "\($0.endpoint)" < "\($1.endpoint)" }
            DispatchQueue.main.async { self?.show(sorted) }
        }
        browser.start(queue: queue)
        self.browser = browser
    }

    private func browseInC() {
        if let cBrowser { nw_browser_cancel(cBrowser) }
        let descriptor = nw_browse_descriptor_create_bonjour_service(Self.serviceType, nil)
        nw_browse_descriptor_set_include_txt_record(descriptor, true)
        let browser = nw_browser_create(descriptor, nil)
        nw_browser_set_queue(browser, queue)
        nw_browser_set_state_changed_handler(browser) { [weak self] state, error in
            self?.log("C browser state \(state.rawValue)\(error.map { ", error \(nw_error_get_error_code($0))" } ?? "")")
        }
        nw_browser_set_browse_results_changed_handler(browser) { [weak self] old, new, _ in
            let change = nw_browse_result_get_changes(old, new)
            let removed = change & nw_browse_result_change_t(nw_browse_result_change_result_removed) != 0
            let endpoint = nw_browse_result_copy_endpoint(removed ? old : new)
            let name = withExtendedLifetime(endpoint) { String(cString: nw_endpoint_get_bonjour_service_name(endpoint)) }
            var keys: [String] = []
            if let record = nw_browse_result_copy_txt_record_object(new) {
                nw_txt_record_apply(record) { key, _, _, _ in
                    keys.append(String(cString: key))
                    return true
                }
            }
            self?.log("C: \(removed ? "lost" : "found") \(name)\(keys.isEmpty ? "" : " keys \(keys.sorted())")")
        }
        nw_browser_start(browser)
        cBrowser = browser
    }

    private func buildTXTRecord() {
        let record = nw_txt_record_create_dictionary()
        let version = Array("2".utf8)
        nw_txt_record_set_key(record, "version", version, version.count)
        nw_txt_record_set_key(record, "beta", nil, 0)
        var size = 0
        nw_txt_record_access_bytes(record) { _, count in
            size = count
            return true
        }
        let found = nw_txt_record_find_key(record, "version") == nw_txt_record_find_key_non_empty_value
        log("TXT record: \(nw_txt_record_get_key_count(record)) keys, \(size) wire bytes, version \(found ? "set" : "missing")")
    }

    private func show(_ results: [NWBrowser.Result]) {
        self.results = results
        guard !results.isEmpty else {
            resultsLabel.text = "Nothing found yet"
            return
        }
        resultsLabel.text = results.map { result in
            var line = "\(result.endpoint)"
            if case .bonjour(let record) = result.metadata {
                line += "\n  " + record.dictionary.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: " ")
            }
            return line
        }.joined(separator: "\n")
    }

    private func connectToFirst() {
        guard let first = results.first else {
            log("Browse first: nothing to connect to")
            return
        }
        connection?.cancel()
        let connection = NWConnection(to: first.endpoint, using: .tcp)
        connection.stateUpdateHandler = { [weak self] state in
            self?.log("Connection: \(state)")
            if state == .ready { self?.log("Resolved to \(connection.currentPath?.remoteEndpoint.map { "\($0)" } ?? "?")") }
        }
        connection.receive(minimumIncompleteLength: 1, maximumLength: 1024) { [weak self] data, _, _, _ in
            if let data { self?.log("Received: \(String(decoding: data, as: UTF8.self))") }
        }
        connection.start(queue: queue)
        self.connection = connection
    }
}

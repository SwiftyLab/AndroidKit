import Foundation
import UIKitPlatform

/// Browses the local network for DNS-SD (Bonjour) services of a type, through the platform's service discovery
/// (Android's `NsdManager`). The results and their changes go to `browseResultsChangedHandler` on the browser's
/// queue; with `.bonjourWithTXTRecord` each service is resolved first, so its result carries its TXT record.
public final class NWBrowser: CustomDebugStringConvertible, @unchecked Sendable {
    /// What to browse for.
    public enum Descriptor: @unchecked Sendable {
        /// Services of `type` (`_http._tcp`) in `domain` (nil or `local.`).
        case bonjour(type: String, domain: String?)
        /// The same, with each result's TXT record.
        case bonjourWithTXTRecord(type: String, domain: String?)
        /// A Wi-Fi Aware application service. Android's service discovery doesn't browse these: a browser for one
        /// fails with `kDNSServiceErr_Unsupported`.
        case applicationService(name: String)
    }

    /// A service the browser sees.
    public struct Result: Hashable, Sendable {
        /// A `.service` endpoint, which a connection resolves when it starts.
        public let endpoint: NWEndpoint
        /// Empty: Android doesn't say which interface a service was seen on.
        public let interfaces: [NWInterface]
        public let metadata: NWBrowser.Result.Metadata

        init(endpoint: NWEndpoint, metadata: Metadata) {
            self.endpoint = endpoint
            interfaces = []
            self.metadata = metadata
        }

        public static func == (lhs: Result, rhs: Result) -> Bool {
            lhs.endpoint == rhs.endpoint && lhs.interfaces == rhs.interfaces && lhs.metadata == rhs.metadata
        }

        public func hash(into hasher: inout Hasher) {
            hasher.combine(endpoint)
        }
    }

    public enum State: Equatable, @unchecked Sendable {
        case setup
        case ready
        case waiting(NWError)
        case failed(NWError)
        case cancelled

        public static func == (lhs: State, rhs: State) -> Bool {
            switch (lhs, rhs) {
            case (.setup, .setup), (.ready, .ready), (.cancelled, .cancelled): true
            case (.waiting(let a), .waiting(let b)), (.failed(let a), .failed(let b)): a == b
            default: false
            }
        }
    }

    public final let descriptor: NWBrowser.Descriptor
    public final let parameters: NWParameters

    private let lock = NSLock()
    private var currentState: State = .setup
    private var startedQueue: DispatchQueue?
    private var stateHandler: (@Sendable (State) -> Void)?
    private var resultsHandler: (@Sendable (Set<Result>, Set<Result.Change>) -> Void)?
    private var results: [NWEndpoint: Result] = [:]
    /// Services found and being resolved for their TXT record.
    private var resolving: Set<DiscoveredService> = []
    private var browse: (service: any ServiceDiscoveryService, token: Int)?

    public init(for descriptor: NWBrowser.Descriptor, using parameters: NWParameters) {
        self.descriptor = descriptor
        self.parameters = parameters
    }

    public final var state: NWBrowser.State { lock.withLock { currentState } }
    public final var queue: DispatchQueue? { lock.withLock { startedQueue } }
    public final var browseResults: Set<NWBrowser.Result> { lock.withLock { Set(results.values) } }

    @preconcurrency
    public final var stateUpdateHandler: (@Sendable (NWBrowser.State) -> Void)? {
        get { lock.withLock { stateHandler } }
        set { lock.withLock { stateHandler = newValue } }
    }

    @preconcurrency
    public final var browseResultsChangedHandler: (@Sendable (Set<NWBrowser.Result>, Set<NWBrowser.Result.Change>) -> Void)? {
        get { lock.withLock { resultsHandler } }
        set { lock.withLock { resultsHandler = newValue } }
    }

    public final var debugDescription: String {
        switch descriptor {
        case .bonjour(let type, let domain), .bonjourWithTXTRecord(let type, let domain):
            "<NWBrowser \(type).\(domain ?? "local.") \(state)>"
        case .applicationService(let name):
            "<NWBrowser application service \(name) \(state)>"
        }
    }

    /// Starts browsing; the state and the results come on `queue`. A browser starts once.
    public final func start(queue: DispatchQueue) {
        let begin = lock.withLock { () -> Bool in
            guard startedQueue == nil, currentState == .setup else { return false }
            startedQueue = queue
            return true
        }
        guard begin else { return }
        let type: String, domain: String?
        switch descriptor {
        case .bonjour(let t, let d), .bonjourWithTXTRecord(let t, let d): (type, domain) = (t, d)
        case .applicationService: return transition(to: .failed(.dns(ServiceDiscoveryError.unsupported.code)))
        }
        guard let service = NetworkServices.serviceDiscovery else {
            // kDNSServiceErr_ServiceNotRunning: there's no service discovery to ask.
            return transition(to: .failed(.dns(-65563)))
        }
        let token = service.browse(type: type, domain: domain) { [weak self] event in self?.handle(event) }
        let cancelled = lock.withLock { () -> Bool in
            browse = (service, token)
            return currentState == .cancelled
        }
        if cancelled { service.stopBrowsing(token) }
    }

    /// Stops browsing. The state becomes `.cancelled`; no more results are reported.
    public final func cancel() {
        let running = lock.withLock { () -> (any ServiceDiscoveryService, Int)? in
            defer { browse = nil }
            return browse
        }
        if let (service, token) = running { service.stopBrowsing(token) }
        transition(to: .cancelled)
    }

    private var includesTXTRecord: Bool {
        if case .bonjourWithTXTRecord = descriptor { return true }
        return false
    }

    private func endpoint(for found: DiscoveredService) -> NWEndpoint {
        let type: String
        switch descriptor {
        case .bonjour(let t, _), .bonjourWithTXTRecord(let t, _): type = Self.normalized(t)
        case .applicationService: type = found.type
        }
        return .service(name: found.name, type: type, domain: found.domain, interface: nil)
    }

    /// A type without the trailing dot DNS-SD names may have (`_http._tcp.` is `_http._tcp`).
    static func normalized(_ type: String) -> String {
        var type = type
        while type.hasSuffix(".") { type.removeLast() }
        return type
    }

    private func handle(_ event: ServiceBrowseEvent) {
        switch event {
        case .started:
            transition(to: .ready)
        case .failed(let code):
            cancelBrowse()
            transition(to: .failed(.dns(code)))
        case .found(let found):
            if includesTXTRecord {
                let first = lock.withLock { resolving.insert(found).inserted }
                guard first, let service = lock.withLock({ browse?.service }) else { return }
                service.resolve(found) { [weak self] outcome in
                    guard let self else { return }
                    let wanted = lock.withLock { resolving.remove(found) != nil }
                    guard wanted else { return }
                    let record: NWTXTRecord
                    switch outcome {
                    case .success(let resolved): record = NWTXTRecord(attributes: resolved.attributes)
                    case .failure: record = NWTXTRecord()
                    }
                    let endpoint = endpoint(for: found)
                    ServiceTXTRecords.set(record, for: endpoint)
                    update(Result(endpoint: endpoint, metadata: .bonjour(record)))
                }
            } else {
                update(Result(endpoint: endpoint(for: found), metadata: .none))
            }
        case .lost(let lost):
            _ = lock.withLock { resolving.remove(lost) }
            let endpoint = endpoint(for: lost)
            let removed = lock.withLock { () -> Result? in
                guard currentState != .cancelled else { return nil }
                return results.removeValue(forKey: endpoint)
            }
            if let removed { report([.removed(removed)]) }
        }
    }

    private func update(_ result: Result) {
        let change = lock.withLock { () -> Result.Change? in
            guard currentState != .cancelled else { return nil }
            let old = results[result.endpoint]
            results[result.endpoint] = result
            let change = Result.Change(between: old, result)
            if case .identical = change { return nil }
            return change
        }
        if let change { report([change]) }
    }

    private func report(_ changes: Set<Result.Change>) {
        let (queue, handler, snapshot) = lock.withLock { (startedQueue, resultsHandler, Set(results.values)) }
        guard let queue, let handler else { return }
        queue.async { handler(snapshot, changes) }
    }

    private func cancelBrowse() {
        let running = lock.withLock { () -> (any ServiceDiscoveryService, Int)? in
            defer { browse = nil }
            return browse
        }
        if let (service, token) = running { service.stopBrowsing(token) }
    }

    private func transition(to next: State) {
        let (queue, handler) = lock.withLock { () -> (DispatchQueue?, (@Sendable (State) -> Void)?) in
            if currentState == .cancelled || currentState == next { return (nil, nil) }
            if case .failed = currentState, next != .cancelled { return (nil, nil) }
            currentState = next
            return (startedQueue, stateHandler)
        }
        if let queue, let handler { queue.async { handler(next) } }
    }
}

extension NWBrowser.Result {
    /// What a result carries besides its endpoint.
    public enum Metadata: Equatable, CustomDebugStringConvertible, @unchecked Sendable {
        /// The service's TXT record (browsing `.bonjourWithTXTRecord`).
        case bonjour(NWTXTRecord)
        case none

        public var debugDescription: String {
            switch self {
            case .bonjour(let record): record.debugDescription
            case .none: "none"
            }
        }

        public static func == (lhs: Metadata, rhs: Metadata) -> Bool {
            switch (lhs, rhs) {
            case (.none, .none): true
            case (.bonjour(let a), .bonjour(let b)): a == b
            default: false
            }
        }
    }

    /// How a result changed between two reports.
    public enum Change: Hashable, @unchecked Sendable {
        case identical
        case added(NWBrowser.Result)
        case removed(NWBrowser.Result)
        case changed(old: NWBrowser.Result, new: NWBrowser.Result, flags: NWBrowser.Result.Change.Flags)

        /// The change from `old` to `new`: added without an old one, removed without a new one, identical when
        /// they're equal, else changed with what differs.
        public init(between old: NWBrowser.Result?, _ new: NWBrowser.Result?) {
            switch (old, new) {
            case (nil, nil): self = .identical
            case (nil, let new?): self = .added(new)
            case (let old?, nil): self = .removed(old)
            case (let old?, let new?):
                if old == new { self = .identical; return }
                var flags: Flags = []
                if old.metadata != new.metadata { flags.insert(.metadataChanged) }
                let before = Set(old.interfaces), after = Set(new.interfaces)
                if !after.subtracting(before).isEmpty { flags.insert(.interfaceAdded) }
                if !before.subtracting(after).isEmpty { flags.insert(.interfaceRemoved) }
                self = .changed(old: old, new: new, flags: flags)
            }
        }

        public static func == (lhs: Change, rhs: Change) -> Bool {
            switch (lhs, rhs) {
            case (.identical, .identical): true
            case (.added(let a), .added(let b)), (.removed(let a), .removed(let b)): a == b
            case (.changed(let a, let b, let f), .changed(let c, let d, let g)): a == c && b == d && f == g
            default: false
            }
        }

        public func hash(into hasher: inout Hasher) {
            switch self {
            case .identical: hasher.combine(0)
            case .added(let result): hasher.combine(1); hasher.combine(result)
            case .removed(let result): hasher.combine(2); hasher.combine(result)
            case .changed(let old, let new, let flags): hasher.combine(3); hasher.combine(old); hasher.combine(new); hasher.combine(flags)
            }
        }
    }
}

extension NWBrowser.Result.Change {
    /// What changed in a `.changed` result.
    public struct Flags: OptionSet, Hashable, Sendable {
        public var rawValue: UInt8
        public init(rawValue: UInt8) { self.rawValue = rawValue }
        public static let identical = Flags(rawValue: 1 << 0)
        public static let interfaceAdded = Flags(rawValue: 1 << 1)
        public static let interfaceRemoved = Flags(rawValue: 1 << 2)
        public static let metadataChanged = Flags(rawValue: 1 << 3)
    }
}

extension NWTXTRecord {
    /// A record of a service's attributes as the platform reports them (a nil value is a key alone), sorted by key.
    init(attributes: [String: Data?]) {
        self.init()
        for key in attributes.keys.sorted() { _ = setEntry(Entry(attributes[key] ?? nil), for: key) }
    }

    /// The record's keys and values for the platform to advertise.
    var attributes: [(String, Data?)] { map { ($0.key, $0.value.data) } }
}

/// The TXT records browsers have seen, by service endpoint, for `NWEndpoint.txtRecord`.
enum ServiceTXTRecords {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var records: [NWEndpoint: NWTXTRecord] = [:]

    static func set(_ record: NWTXTRecord, for endpoint: NWEndpoint) {
        lock.withLock { records[endpoint] = record }
    }

    static func record(for endpoint: NWEndpoint) -> NWTXTRecord? {
        lock.withLock { records[endpoint] }
    }
}

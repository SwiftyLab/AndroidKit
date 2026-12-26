import Foundation

/// A proxy for a privacy context's connections. SOCKSv5 and HTTP CONNECT proxies carry plain TCP connections
/// (and WebSocket over them); see `Connector.connectThroughProxy`.
public struct ProxyConfiguration: CustomDebugStringConvertible, Sendable {
    let state: ProxyState

    /// The configuration a C API proxy object stands for.
    public init(_nw: nw_proxy_config_t) { state = nwUnwrap(_nw) }

    /// The C API's object for the configuration.
    public var _nw: nw_proxy_config_t { NWCObject(state) }

    public init(socksv5Proxy: NWEndpoint) { state = ProxyState(.socks(socksv5Proxy)) }

    /// `tlsOptions` secures the hop to the proxy, which Android can't layer under a connection: such a proxy is
    /// skipped (see `allowFailover`).
    public init(httpCONNECTProxy: NWEndpoint, tlsOptions: NWProtocolTLS.Options? = nil) {
        state = ProxyState(.httpConnect(httpCONNECTProxy, tls: tlsOptions != nil))
    }

    public var debugDescription: String { state.debugDescription }

    /// Whether connections go direct when the proxy can't be reached (true by default).
    public var allowFailover: Bool {
        get { state.lock.withLock { state.allowFailover } }
        set { state.lock.withLock { state.allowFailover = newValue } }
    }

    /// The domains whose connections use the proxy; empty means all.
    public var matchDomains: [String] {
        get { state.lock.withLock { state.matchDomains } }
        set { state.lock.withLock { state.matchDomains = newValue } }
    }

    /// The domains whose connections never use the proxy.
    public var excludedDomains: [String] {
        get { state.lock.withLock { state.excludedDomains } }
        set { state.lock.withLock { state.excludedDomains = newValue } }
    }

    /// The user name and password the proxy asks for (SOCKSv5's, or HTTP's Basic authentication).
    public func applyCredential(username: String, password: String) {
        state.lock.withLock { state.credential = (username, password) }
    }
}

/// A proxy's settings, shared by the copies of a `ProxyConfiguration` and its C object.
final class ProxyState: CustomDebugStringConvertible, @unchecked Sendable {
    enum Kind {
        case socks(NWEndpoint)
        case httpConnect(NWEndpoint, tls: Bool)
    }

    let kind: Kind
    let lock = NSLock()
    var allowFailover = true
    var matchDomains: [String] = []
    var excludedDomains: [String] = []
    var credential: (user: String, password: String)?

    init(_ kind: Kind) { self.kind = kind }

    var debugDescription: String {
        switch kind {
        case .socks(let endpoint): "SOCKSv5 proxy \(endpoint.debugDescription)"
        case .httpConnect(let endpoint, _): "HTTP CONNECT proxy \(endpoint.debugDescription)"
        }
    }

    /// Whether a connection to `host` goes through this proxy, by the domain rules.
    func applies(to host: NWEndpoint.Host) -> Bool {
        let (match, excluded) = lock.withLock { (matchDomains, excludedDomains) }
        guard case .name(let name, _) = host else { return match.isEmpty }
        func covers(_ domain: String) -> Bool {
            let domain = domain.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
            let lowered = name.lowercased()
            return lowered == domain || lowered.hasSuffix("." + domain)
        }
        if excluded.contains(where: covers) { return false }
        return match.isEmpty || match.contains(where: covers)
    }
}

extension NWParameters {
    /// Which network settings connections use: their proxies, and how names are resolved. Android has one
    /// resolver for the app, so the encrypted name resolution and the cache are the system's (Private DNS).
    public class PrivacyContext: CustomDebugStringConvertible, @unchecked Sendable {
        /// How names are resolved with encryption.
        public enum ResolverConfiguration: CustomDebugStringConvertible, Sendable {
            case tls(_: NWEndpoint, serverAddresses: [NWEndpoint])
            case https(_: URL, serverAddresses: [NWEndpoint])

            public var debugDescription: String {
                switch self {
                case .tls(let server, let addresses): "DNS over TLS \(server.debugDescription) \(addresses.map(\.debugDescription))"
                case .https(let url, let addresses): "DNS over HTTPS \(url.absoluteString) \(addresses.map(\.debugDescription))"
                }
            }
        }

        /// The context connections use unless their parameters set one.
        public static let `default` = PrivacyContext(description: "default")

        let name: String
        private let lock = NSLock()
        private var proxies: [ProxyConfiguration] = []
        private var loggingDisabled = false
        private var encryptedResolution: (required: Bool, fallback: ResolverConfiguration?) = (false, nil)

        public init(description: String) { name = description }

        public var debugDescription: String { "privacy context \(name)" }

        /// Kept: Android's resolver cache is the system's, which apps can't flush.
        public func flushCache() {}

        /// Network's own logging of the context's connections, which AndroidKit doesn't log anyway.
        public func disableLogging() { lock.withLock { loggingDisabled = true } }

        /// Kept: Android's Private DNS setting decides whether names are resolved with encryption.
        public func requireEncryptedNameResolution(_ requireEncryption: Bool, fallbackResolver: NWParameters.PrivacyContext.ResolverConfiguration?) {
            lock.withLock { encryptedResolution = (requireEncryption, fallbackResolver) }
        }

        public var proxyConfigurations: [ProxyConfiguration] {
            get { lock.withLock { proxies } }
            set { lock.withLock { proxies = newValue } }
        }
    }
}

// MARK: The C API

// What the C headers' NW_DEFAULT_PRIVACY_CONTEXT names.
nonisolated(unsafe) public let _nw_privacy_context_default_context: nw_privacy_context_t = NWCObject(NWParameters.PrivacyContext.default)

@discardableResult public func nw_privacy_context_create(_ description: UnsafePointer<CChar>) -> nw_privacy_context_t {
    NWCObject(NWParameters.PrivacyContext(description: String(cString: description)))
}

private func contextOf(_ object: nw_privacy_context_t, _ function: String = #function) -> NWParameters.PrivacyContext { nwUnwrap(object, function) }

public func nw_privacy_context_flush_cache(_ privacy_context: nw_privacy_context_t) { contextOf(privacy_context).flushCache() }
public func nw_privacy_context_disable_logging(_ privacy_context: nw_privacy_context_t) { contextOf(privacy_context).disableLogging() }

public func nw_privacy_context_require_encrypted_name_resolution(_ privacy_context: nw_privacy_context_t, _ require_encrypted_name_resolution: Bool,
                                                                 _ fallback_resolver_config: nw_resolver_config_t?) {
    let fallback = fallback_resolver_config.map { nwUnwrap($0, as: NWCResolverConfig.self).configuration }
    contextOf(privacy_context).requireEncryptedNameResolution(require_encrypted_name_resolution, fallbackResolver: fallback)
}

public func nw_privacy_context_add_proxy(_ privacy_context: nw_privacy_context_t, _ proxy_config: nw_proxy_config_t) {
    contextOf(privacy_context).proxyConfigurations.append(ProxyConfiguration(_nw: proxy_config))
}

public func nw_privacy_context_clear_proxies(_ privacy_context: nw_privacy_context_t) { contextOf(privacy_context).proxyConfigurations = [] }

/// A C resolver configuration, which gathers server addresses after it's made.
final class NWCResolverConfig: @unchecked Sendable {
    enum Server {
        case tls(NWEndpoint)
        case https(URL)
    }

    let server: Server
    var addresses: [NWEndpoint] = []

    init(_ server: Server) { self.server = server }

    var configuration: NWParameters.PrivacyContext.ResolverConfiguration {
        switch server {
        case .tls(let endpoint): .tls(endpoint, serverAddresses: addresses)
        case .https(let url): .https(url, serverAddresses: addresses)
        }
    }
}

@discardableResult public func nw_resolver_config_create_tls(_ server_endpoint: nw_endpoint_t) -> nw_resolver_config_t {
    NWCObject(NWCResolverConfig(.tls(NWEndpoint(nwObject: server_endpoint))))
}

@discardableResult public func nw_resolver_config_create_https(_ url_endpoint: nw_endpoint_t) -> nw_resolver_config_t {
    let endpoint = NWEndpoint(nwObject: url_endpoint)
    let url: URL
    if case .url(let given) = endpoint { url = given } else { url = URL(string: "https://\(endpoint.debugDescription)/dns-query")! }
    return NWCObject(NWCResolverConfig(.https(url)))
}

public func nw_resolver_config_add_server_address(_ config: nw_resolver_config_t, _ server_address: nw_endpoint_t) {
    nwUnwrap(config, as: NWCResolverConfig.self).addresses.append(NWEndpoint(nwObject: server_address))
}

private func proxyOf(_ object: nw_proxy_config_t, _ function: String = #function) -> ProxyState { nwUnwrap(object, function) }

@discardableResult public func nw_proxy_config_create_socksv5(_ proxy_endpoint: nw_endpoint_t) -> nw_proxy_config_t {
    ProxyConfiguration(socksv5Proxy: NWEndpoint(nwObject: proxy_endpoint))._nw
}

@discardableResult public func nw_proxy_config_create_http_connect(_ proxy_endpoint: nw_endpoint_t, _ proxy_tls_options: nw_protocol_options_t?) -> nw_proxy_config_t {
    let tls = proxy_tls_options.flatMap { nwUnwrap($0, as: NWProtocolOptions.self) as? NWProtocolTLS.Options }
    return ProxyConfiguration(httpCONNECTProxy: NWEndpoint(nwObject: proxy_endpoint), tlsOptions: tls)._nw
}

public func nw_proxy_config_set_username_and_password(_ proxy_config: nw_proxy_config_t, _ username: UnsafePointer<CChar>, _ password: UnsafePointer<CChar>?) {
    let state = proxyOf(proxy_config)
    let user = String(cString: username)
    let secret = password.map { String(cString: $0) } ?? ""
    state.lock.withLock { state.credential = (user, secret) }
}

public func nw_proxy_config_set_failover_allowed(_ proxy_config: nw_proxy_config_t, _ failover_allowed: Bool) {
    let state = proxyOf(proxy_config)
    state.lock.withLock { state.allowFailover = failover_allowed }
}

@discardableResult public func nw_proxy_config_get_failover_allowed(_ proxy_config: nw_proxy_config_t) -> Bool {
    let state = proxyOf(proxy_config)
    return state.lock.withLock { state.allowFailover }
}

public func nw_proxy_config_add_match_domain(_ config: nw_proxy_config_t, _ match_domain: UnsafePointer<CChar>) {
    let state = proxyOf(config)
    let domain = String(cString: match_domain)
    state.lock.withLock { state.matchDomains.append(domain) }
}

public func nw_proxy_config_clear_match_domains(_ config: nw_proxy_config_t) {
    let state = proxyOf(config)
    state.lock.withLock { state.matchDomains = [] }
}

public func nw_proxy_config_add_excluded_domain(_ config: nw_proxy_config_t, _ excluded_domain: UnsafePointer<CChar>) {
    let state = proxyOf(config)
    let domain = String(cString: excluded_domain)
    state.lock.withLock { state.excludedDomains.append(domain) }
}

public func nw_proxy_config_clear_excluded_domains(_ config: nw_proxy_config_t) {
    let state = proxyOf(config)
    state.lock.withLock { state.excludedDomains = [] }
}

public func nw_proxy_config_enumerate_match_domains(_ config: nw_proxy_config_t, _ enumerator: (UnsafePointer<CChar>) -> Void) {
    let state = proxyOf(config)
    for domain in state.lock.withLock({ state.matchDomains }) { domain.withCString(enumerator) }
}

public func nw_proxy_config_enumerate_excluded_domains(_ config: nw_proxy_config_t, _ enumerator: (UnsafePointer<CChar>) -> Void) {
    let state = proxyOf(config)
    for domain in state.lock.withLock({ state.excludedDomains }) { domain.withCString(enumerator) }
}

import Foundation

/// How a connection or listener is set up: its protocols, and which paths and interfaces it may use.
public final class NWParameters: CustomDebugStringConvertible, @unchecked Sendable {
    /// What traffic the connection carries. Android doesn't take it: kept for the app.
    public enum ServiceClass: Hashable, Sendable {
        case bestEffort, background, interactiveVideo, interactiveVoice, responsiveData, signaling
    }

    /// Multipath TCP. Android doesn't offer it to apps: kept, and connections are single-path TCP.
    public enum MultipathServiceType: Hashable, Sendable {
        case disabled, handover, interactive, aggregate
    }

    /// Whether answers past their DNS lifetime may be used. Android's resolver decides: kept for the app.
    public enum ExpiredDNSBehavior: Hashable, Sendable {
        case systemDefault, allow, prohibit, persistent
    }

    /// Who the traffic is for.
    public enum Attribution: Hashable, Sendable {
        case developer, user
    }

    /// The protocols, from the application's down to IP.
    public class ProtocolStack: @unchecked Sendable {
        /// Protocols over the transport, outermost first: TLS, WebSocket.
        public var applicationProtocols: [NWProtocolOptions]
        /// TCP or UDP.
        public var transportProtocol: NWProtocolOptions?
        /// IP.
        public var internetProtocol: NWProtocolOptions?

        init(applicationProtocols: [NWProtocolOptions], transportProtocol: NWProtocolOptions?, internetProtocol: NWProtocolOptions?) {
            self.applicationProtocols = applicationProtocols
            self.transportProtocol = transportProtocol
            self.internetProtocol = internetProtocol
        }

        func copy() -> ProtocolStack {
            ProtocolStack(applicationProtocols: applicationProtocols, transportProtocol: transportProtocol, internetProtocol: internetProtocol)
        }
    }

    private struct Values {
        var requiredInterface: NWInterface?
        var requiredInterfaceType: NWInterface.InterfaceType = .other
        var prohibitedInterfaces: [NWInterface]?
        var prohibitedInterfaceTypes: [NWInterface.InterfaceType]?
        var prohibitExpensivePaths = false
        var prohibitConstrainedPaths = false
        var allowUltraConstrainedPaths = false
        var preferNoProxies = false
        var requiredLocalEndpoint: NWEndpoint?
        var allowLocalEndpointReuse = false
        var acceptLocalOnly = false
        var includePeerToPeer = false
        var requiresDNSSECValidation = false
        var serviceClass: ServiceClass = .bestEffort
        var multipathServiceType: MultipathServiceType = .disabled
        var allowFastOpen = false
        var expiredDNSBehavior: ExpiredDNSBehavior = .systemDefault
        var attribution: Attribution = .developer
        var privacyContext: PrivacyContext?
    }

    private let lock = NSLock()
    private var values = Values()
    public final let defaultProtocolStack: NWParameters.ProtocolStack

    /// No protocols set; connections then use TCP.
    public init() {
        defaultProtocolStack = ProtocolStack(applicationProtocols: [], transportProtocol: nil, internetProtocol: NWProtocolIP.Options())
    }

    private init(stack: ProtocolStack, values: Values) {
        defaultProtocolStack = stack
        self.values = values
    }

    /// TCP, with TLS over it unless `tls` is nil.
    public convenience init(tls: NWProtocolTLS.Options?, tcp: NWProtocolTCP.Options = NWProtocolTCP.Options()) {
        self.init()
        defaultProtocolStack.transportProtocol = tcp
        if let tls { defaultProtocolStack.applicationProtocols = [tls] }
    }

    /// UDP, with DTLS over it unless `dtls` is nil. Android has no DTLS: a connection with it fails with
    /// `NWError.tls`.
    public convenience init(dtls: NWProtocolTLS.Options?, udp: NWProtocolUDP.Options = NWProtocolUDP.Options()) {
        self.init()
        defaultProtocolStack.transportProtocol = udp
        if let dtls { defaultProtocolStack.applicationProtocols = [DTLSOptions(dtls)] }
    }

    public final class var tls: NWParameters { NWParameters(tls: NWProtocolTLS.Options()) }
    public final class var tcp: NWParameters { NWParameters(tls: nil) }
    public final class var udp: NWParameters { NWParameters(dtls: nil) }
    @available(Android, unavailable, message: "Not available on Android: the platform has no DTLS")
    public final class var dtls: NWParameters { NWParameters(dtls: NWProtocolTLS.Options()) }

    public final func copy() -> NWParameters {
        NWParameters(stack: defaultProtocolStack.copy(), values: lock.withLock { values })
    }

    private func get<T>(_ key: KeyPath<Values, T>) -> T { lock.withLock { values[keyPath: key] } }
    private func set<T>(_ key: WritableKeyPath<Values, T>, _ value: T) { lock.withLock { values[keyPath: key] = value } }

    /// Connections use only this interface.
    public final var requiredInterface: NWInterface? {
        get { get(\.requiredInterface) }
        set { set(\.requiredInterface, newValue) }
    }

    /// Connections use only this kind of interface; `.other` means any.
    public final var requiredInterfaceType: NWInterface.InterfaceType {
        get { get(\.requiredInterfaceType) }
        set { set(\.requiredInterfaceType, newValue) }
    }

    public final var prohibitedInterfaces: [NWInterface]? {
        get { get(\.prohibitedInterfaces) }
        set { set(\.prohibitedInterfaces, newValue) }
    }

    public final var prohibitedInterfaceTypes: [NWInterface.InterfaceType]? {
        get { get(\.prohibitedInterfaceTypes) }
        set { set(\.prohibitedInterfaceTypes, newValue) }
    }

    /// Connections wait instead of using a metered network.
    public final var prohibitExpensivePaths: Bool {
        get { get(\.prohibitExpensivePaths) }
        set { set(\.prohibitExpensivePaths, newValue) }
    }

    /// Connections wait instead of using the network while Data Saver restricts the app.
    public final var prohibitConstrainedPaths: Bool {
        get { get(\.prohibitConstrainedPaths) }
        set { set(\.prohibitConstrainedPaths, newValue) }
    }

    public final var allowUltraConstrainedPaths: Bool {
        get { get(\.allowUltraConstrainedPaths) }
        set { set(\.allowUltraConstrainedPaths, newValue) }
    }

    /// Kept; connections never go through a proxy on Android.
    public final var preferNoProxies: Bool {
        get { get(\.preferNoProxies) }
        set { set(\.preferNoProxies, newValue) }
    }

    /// The local address and port connections bind to, or a listener listens on.
    public final var requiredLocalEndpoint: NWEndpoint? {
        get { get(\.requiredLocalEndpoint) }
        set { set(\.requiredLocalEndpoint, newValue) }
    }

    /// `SO_REUSEADDR` (and `SO_REUSEPORT` for UDP).
    public final var allowLocalEndpointReuse: Bool {
        get { get(\.allowLocalEndpointReuse) }
        set { set(\.allowLocalEndpointReuse, newValue) }
    }

    /// A listener accepts only peers on the local network (link-local, private and loopback addresses).
    public final var acceptLocalOnly: Bool {
        get { get(\.acceptLocalOnly) }
        set { set(\.acceptLocalOnly, newValue) }
    }

    /// Kept; Android has no peer-to-peer interfaces like AWDL.
    public final var includePeerToPeer: Bool {
        get { get(\.includePeerToPeer) }
        set { set(\.includePeerToPeer, newValue) }
    }

    /// Kept; Android's resolver doesn't validate DNSSEC for apps.
    public final var requiresDNSSECValidation: Bool {
        get { get(\.requiresDNSSECValidation) }
        set { set(\.requiresDNSSECValidation, newValue) }
    }

    public final var serviceClass: NWParameters.ServiceClass {
        get { get(\.serviceClass) }
        set { set(\.serviceClass, newValue) }
    }

    public final var multipathServiceType: NWParameters.MultipathServiceType {
        get { get(\.multipathServiceType) }
        set { set(\.multipathServiceType, newValue) }
    }

    public final var allowFastOpen: Bool {
        get { get(\.allowFastOpen) }
        set { set(\.allowFastOpen, newValue) }
    }

    public final var expiredDNSBehavior: NWParameters.ExpiredDNSBehavior {
        get { get(\.expiredDNSBehavior) }
        set { set(\.expiredDNSBehavior, newValue) }
    }

    public final var attribution: NWParameters.Attribution {
        get { get(\.attribution) }
        set { set(\.attribution, newValue) }
    }

    /// The proxies and name resolution settings connections use.
    public final func setPrivacyContext(_ privacyContext: NWParameters.PrivacyContext) { set(\.privacyContext, privacyContext) }

    var privacyContext: PrivacyContext { self.get(\.privacyContext) ?? .default }

    // The builder methods, which set a value and return the parameters.

    public func requiredInterface(_ interface: NWInterface) -> Self { requiredInterface = interface; return self }
    public func requiredInterfaceType(_ type: NWInterface.InterfaceType) -> Self { requiredInterfaceType = type; return self }
    public func prohibitedInterfaces(_ interfaces: [NWInterface]) -> Self { prohibitedInterfaces = interfaces; return self }
    public func prohibitedInterfaceTypes(_ types: [NWInterface.InterfaceType]) -> Self { prohibitedInterfaceTypes = types; return self }
    public func expensivePathsProhibited(_ prohibited: Bool) -> Self { prohibitExpensivePaths = prohibited; return self }
    public func constrainedPathsProhibited(_ prohibited: Bool) -> Self { prohibitConstrainedPaths = prohibited; return self }
    public func noProxiesPreferred(_ noProxies: Bool) -> Self { preferNoProxies = noProxies; return self }
    public func localEndpoint(_ endpoint: NWEndpoint?) -> Self { requiredLocalEndpoint = endpoint; return self }
    public func localPort(_ port: NWEndpoint.Port) -> Self {
        requiredLocalEndpoint = .hostPort(host: .ipv6(.any), port: port)
        return self
    }
    public func localEndpointReuseAllowed(_ allowed: Bool) -> Self { allowLocalEndpointReuse = allowed; return self }
    public func localOnly(_ local: Bool) -> Self { acceptLocalOnly = local; return self }
    public func peerToPeerIncluded(_ included: Bool) -> Self { includePeerToPeer = included; return self }
    public func dnssecValidationRequired(_ required: Bool) -> Self { requiresDNSSECValidation = required; return self }
    public func serviceClass(_ serviceClass: NWParameters.ServiceClass) -> Self { self.serviceClass = serviceClass; return self }
    public func multipathServiceType(_ type: NWParameters.MultipathServiceType) -> Self { multipathServiceType = type; return self }
    public func fastOpenAllowed(_ allowed: Bool) -> Self { allowFastOpen = allowed; return self }
    public func expiredDNSBehavior(_ behavior: NWParameters.ExpiredDNSBehavior) -> Self { expiredDNSBehavior = behavior; return self }
    public func ultraConstrainedPathsAllowed(_ val: Bool) -> Self { allowUltraConstrainedPaths = val; return self }

    /// The parameters themselves.
    public final var parameters: NWParameters { self }

    public final var debugDescription: String {
        var parts: [String] = []
        for options in defaultProtocolStack.applicationProtocols { parts.append(options.definition.name) }
        if let transport = defaultProtocolStack.transportProtocol { parts.append(transport.definition.name) }
        if let required = requiredInterface { parts.append("interface: \(required.name)") }
        if prohibitExpensivePaths { parts.append("no expensive") }
        if prohibitConstrainedPaths { parts.append("no constrained") }
        if let local = requiredLocalEndpoint { parts.append("local: \(local.debugDescription)") }
        return parts.joined(separator: ", ")
    }

    // MARK: What connections read

    var transport: Transport {
        if defaultProtocolStack.transportProtocol is NWProtocolUDP.Options { return .udp }
        return .tcp
    }

    var tlsOptions: NWProtocolTLS.Options? {
        defaultProtocolStack.applicationProtocols.lazy.compactMap { $0 as? NWProtocolTLS.Options }.first
    }

    var usesDTLS: Bool { defaultProtocolStack.applicationProtocols.contains { $0 is DTLSOptions } }

    var webSocketOptions: NWProtocolWebSocket.Options? {
        defaultProtocolStack.applicationProtocols.lazy.compactMap { $0 as? NWProtocolWebSocket.Options }.first
    }

    var ipOptions: NWProtocolIP.Options? { defaultProtocolStack.internetProtocol as? NWProtocolIP.Options }

    enum Transport { case tcp, udp }

    /// Whether a path may be used, by the interface rules.
    func allows(_ path: NWPath) -> Bool {
        if prohibitExpensivePaths, path.isExpensive { return false }
        if prohibitConstrainedPaths, path.isConstrained { return false }
        let types = path.availableInterfaces.map(\.type)
        if requiredInterfaceType != .other, !types.isEmpty, !types.contains(requiredInterfaceType) { return false }
        if let prohibited = prohibitedInterfaceTypes, let first = types.first, prohibited.contains(first) { return false }
        return true
    }
}

/// DTLS in a stack: TLS's options, for UDP.
final class DTLSOptions: NWProtocolOptions, @unchecked Sendable {
    let tls: NWProtocolTLS.Options
    init(_ tls: NWProtocolTLS.Options) {
        self.tls = tls
        super.init(definition: .dtls)
    }
}

/// Something that carries `NWParameters` and sets them with chained calls.
public protocol NWParametersProvider {
    var parameters: NWParameters { get }
    func requiredInterface(_ interface: NWInterface) -> Self
    func requiredInterfaceType(_ type: NWInterface.InterfaceType) -> Self
    func prohibitedInterfaces(_ interfaces: [NWInterface]) -> Self
    func prohibitedInterfaceTypes(_ types: [NWInterface.InterfaceType]) -> Self
    func expensivePathsProhibited(_ prohibited: Bool) -> Self
    func constrainedPathsProhibited(_ prohibited: Bool) -> Self
    func noProxiesPreferred(_ preferred: Bool) -> Self
    func localEndpoint(_ endpoint: NWEndpoint?) -> Self
    func localPort(_ port: NWEndpoint.Port) -> Self
    func localEndpointReuseAllowed(_ allowed: Bool) -> Self
    func localOnly(_ local: Bool) -> Self
    func peerToPeerIncluded(_ included: Bool) -> Self
    func dnssecValidationRequired(_ required: Bool) -> Self
    func serviceClass(_ serviceClass: NWParameters.ServiceClass) -> Self
    func multipathServiceType(_ type: NWParameters.MultipathServiceType) -> Self
    func fastOpenAllowed(_ allowed: Bool) -> Self
    func expiredDNSBehavior(_ behavior: NWParameters.ExpiredDNSBehavior) -> Self
    func ultraConstrainedPathsAllowed(_ allowed: Bool) -> Self
}

// Each sets the value on `parameters` (a reference) and returns the provider.
extension NWParametersProvider {
    public func requiredInterface(_ interface: NWInterface) -> Self { parameters.requiredInterface = interface; return self }
    public func requiredInterfaceType(_ type: NWInterface.InterfaceType) -> Self { parameters.requiredInterfaceType = type; return self }
    public func prohibitedInterfaces(_ interfaces: [NWInterface]) -> Self { parameters.prohibitedInterfaces = interfaces; return self }
    public func prohibitedInterfaceTypes(_ types: [NWInterface.InterfaceType]) -> Self { parameters.prohibitedInterfaceTypes = types; return self }
    public func expensivePathsProhibited(_ prohibited: Bool) -> Self { parameters.prohibitExpensivePaths = prohibited; return self }
    public func constrainedPathsProhibited(_ prohibited: Bool) -> Self { parameters.prohibitConstrainedPaths = prohibited; return self }
    public func noProxiesPreferred(_ noProxies: Bool) -> Self { parameters.preferNoProxies = noProxies; return self }
    public func localEndpoint(_ endpoint: NWEndpoint?) -> Self { parameters.requiredLocalEndpoint = endpoint; return self }
    public func localPort(_ port: NWEndpoint.Port) -> Self { _ = parameters.localPort(port); return self }
    public func localEndpointReuseAllowed(_ allowed: Bool) -> Self { parameters.allowLocalEndpointReuse = allowed; return self }
    public func localOnly(_ local: Bool) -> Self { parameters.acceptLocalOnly = local; return self }
    public func peerToPeerIncluded(_ included: Bool) -> Self { parameters.includePeerToPeer = included; return self }
    public func dnssecValidationRequired(_ required: Bool) -> Self { parameters.requiresDNSSECValidation = required; return self }
    public func serviceClass(_ serviceClass: NWParameters.ServiceClass) -> Self { parameters.serviceClass = serviceClass; return self }
    public func multipathServiceType(_ type: NWParameters.MultipathServiceType) -> Self { parameters.multipathServiceType = type; return self }
    public func fastOpenAllowed(_ allowed: Bool) -> Self { parameters.allowFastOpen = allowed; return self }
    public func expiredDNSBehavior(_ behavior: NWParameters.ExpiredDNSBehavior) -> Self { parameters.expiredDNSBehavior = behavior; return self }
    public func ultraConstrainedPathsAllowed(_ val: Bool) -> Self { parameters.allowUltraConstrainedPaths = val; return self }
}

extension NWParameters: NWParametersProvider {}

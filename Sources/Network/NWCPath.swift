#if canImport(Glibc)
import Glibc
#elseif canImport(Android)
import Android
#endif
import Foundation

// The C API's endpoints, interfaces, paths and path monitors, over `NWEndpoint`, `NWInterface`, `NWPath` and
// `NWPathMonitor`.

// MARK: Endpoints

private func endpointOf(_ object: nw_endpoint_t) -> NWEndpoint { NWEndpoint(nwObject: object) }

@discardableResult public func nw_endpoint_create_host(_ hostname: UnsafePointer<CChar>, _ port: UnsafePointer<CChar>) -> nw_endpoint_t {
    let number = NWEndpoint.Port(String(cString: port)) ?? .any
    return NWEndpoint.hostPort(host: NWEndpoint.Host(String(cString: hostname)), port: number).nwObject
}

@discardableResult public func nw_endpoint_create_url(_ url: UnsafePointer<CChar>) -> nw_endpoint_t {
    let text = String(cString: url)
    return NWEndpoint.url(URL(string: text) ?? URL(string: "about:blank")!).nwObject
}

@discardableResult public func nw_endpoint_get_type(_ endpoint: nw_endpoint_t) -> nw_endpoint_type_t {
    switch endpointOf(endpoint) {
    case .hostPort(.name, _): nw_endpoint_type_host
    case .hostPort, .unix: nw_endpoint_type_address
    case .service: nw_endpoint_type_bonjour_service
    case .url: nw_endpoint_type_url
    case .opaque: nw_endpoint_type_invalid
    }
}

@discardableResult public func nw_endpoint_get_hostname(_ endpoint: nw_endpoint_t) -> UnsafePointer<CChar> {
    let text: String
    switch endpointOf(endpoint) {
    case .hostPort(.name(let name, _), _): text = name
    case .hostPort(let host, _): text = host.debugDescription
    case .url(let url): text = url.host ?? ""
    default: text = ""
    }
    return nwBox(endpoint, as: NWEndpoint.self).cString("hostname", text)
}

@discardableResult public func nw_endpoint_get_port(_ endpoint: nw_endpoint_t) -> UInt16 {
    switch endpointOf(endpoint) {
    case .hostPort(_, let port): return port.rawValue
    case .url(let url): return Connector.target(of: .url(url))?.port ?? 0
    default: return 0
    }
}

@discardableResult public func nw_endpoint_copy_port_string(_ endpoint: nw_endpoint_t) -> UnsafeMutablePointer<CChar> {
    strdup(String(nw_endpoint_get_port(endpoint)))!
}

@discardableResult public func nw_endpoint_copy_address_string(_ endpoint: nw_endpoint_t) -> UnsafeMutablePointer<CChar> {
    switch endpointOf(endpoint) {
    case .hostPort(.ipv4(let address), _): return strdup(address.debugDescription)!
    case .hostPort(.ipv6(let address), _): return strdup(address.debugDescription)!
    case .unix(let path): return strdup(path)!
    default: return strdup("")!
    }
}

@discardableResult public func nw_endpoint_get_url(_ endpoint: nw_endpoint_t) -> UnsafePointer<CChar> {
    guard case .url(let url) = endpointOf(endpoint) else { return nwBox(endpoint, as: NWEndpoint.self).cString("url", "") }
    return nwBox(endpoint, as: NWEndpoint.self).cString("url", url.absoluteString)
}

/// Endpoints from AndroidKit carry no signature: nil, with a length of 0.
@discardableResult public func nw_endpoint_get_signature(_ endpoint: nw_endpoint_t, _ out_signature_length: UnsafeMutablePointer<Int>) -> UnsafePointer<UInt8>? {
    out_signature_length.pointee = 0
    return nil
}

// MARK: Interfaces

@discardableResult public func nw_interface_get_type(_ interface: nw_interface_t) -> nw_interface_type_t {
    nwUnwrap(interface, as: NWInterface.self).type.nwType
}

@discardableResult public func nw_interface_get_name(_ interface: nw_interface_t) -> UnsafePointer<CChar> {
    nwBox(interface, as: NWInterface.self).cString("name", nwUnwrap(interface, as: NWInterface.self).name)
}

@discardableResult public func nw_interface_get_index(_ interface: nw_interface_t) -> UInt32 {
    UInt32(clamping: nwUnwrap(interface, as: NWInterface.self).index)
}

// MARK: Paths

private func pathOf(_ object: nw_path_t, _ function: String = #function) -> NWPath { nwUnwrap(object, function) }

@discardableResult public func nw_path_get_status(_ path: nw_path_t) -> nw_path_status_t {
    switch pathOf(path).status {
    case .satisfied: nw_path_status_satisfied
    case .unsatisfied: nw_path_status_unsatisfied
    case .requiresConnection: nw_path_status_satisfiable
    }
}

@discardableResult public func nw_path_get_unsatisfied_reason(_ path: nw_path_t) -> nw_path_unsatisfied_reason_t {
    switch pathOf(path).unsatisfiedReason {
    case .notAvailable: nw_path_unsatisfied_reason_not_available
    case .cellularDenied: nw_path_unsatisfied_reason_cellular_denied
    case .wifiDenied: nw_path_unsatisfied_reason_wifi_denied
    case .localNetworkDenied: nw_path_unsatisfied_reason_local_network_denied
    case .vpnInactive: nw_path_unsatisfied_reason_vpn_inactive
    }
}

@discardableResult public func nw_path_is_expensive(_ path: nw_path_t) -> Bool { pathOf(path).isExpensive }
@discardableResult public func nw_path_is_constrained(_ path: nw_path_t) -> Bool { pathOf(path).isConstrained }
@discardableResult public func nw_path_is_ultra_constrained(_ path: nw_path_t) -> Bool { pathOf(path).isUltraConstrained }
@discardableResult public func nw_path_has_ipv4(_ path: nw_path_t) -> Bool { pathOf(path).supportsIPv4 }
@discardableResult public func nw_path_has_ipv6(_ path: nw_path_t) -> Bool { pathOf(path).supportsIPv6 }
@discardableResult public func nw_path_has_dns(_ path: nw_path_t) -> Bool { pathOf(path).supportsDNS }

@discardableResult public func nw_path_is_equal(_ path: nw_path_t, _ other_path: nw_path_t) -> Bool { pathOf(path) == pathOf(other_path) }

@discardableResult public func nw_path_uses_interface_type(_ path: nw_path_t, _ interface_type: nw_interface_type_t) -> Bool {
    pathOf(path).usesInterfaceType(NWInterface.InterfaceType(nw: interface_type))
}

@discardableResult public func nw_path_get_link_quality(_ path: nw_path_t) -> nw_link_quality_t {
    switch pathOf(path).linkQuality {
    case .unknown: nw_link_quality_unknown
    case .minimal: nw_link_quality_minimal
    case .moderate: nw_link_quality_moderate
    case .good: nw_link_quality_good
    }
}

public func nw_path_enumerate_interfaces(_ path: nw_path_t, _ enumerate_block: (nw_interface_t) -> Bool) {
    for interface in pathOf(path).availableInterfaces where !enumerate_block(NWCObject(interface)) { break }
}

public func nw_path_enumerate_gateways(_ path: nw_path_t, _ enumerate_block: (nw_endpoint_t) -> Bool) {
    for gateway in pathOf(path).gateways where !enumerate_block(gateway.nwObject) { break }
}

@discardableResult public func nw_path_copy_effective_local_endpoint(_ path: nw_path_t) -> nw_endpoint_t? { pathOf(path).localEndpoint?.nwObject }
@discardableResult public func nw_path_copy_effective_remote_endpoint(_ path: nw_path_t) -> nw_endpoint_t? { pathOf(path).remoteEndpoint?.nwObject }

// MARK: Path monitors

/// A C path monitor: its interface rules and handlers until it starts, then the monitor.
final class NWCPathMonitor: @unchecked Sendable {
    var required: NWInterface.InterfaceType?
    var prohibited: [NWInterface.InterfaceType] = []
    var queue: DispatchQueue?
    var update: NWCBlock<nw_path_monitor_update_handler_t>?
    var cancelled: NWCBlock<nw_path_monitor_cancel_handler_t>?
    var monitor: NWPathMonitor?
}

private func monitorOf(_ object: nw_path_monitor_t, _ function: String = #function) -> NWCPathMonitor { nwUnwrap(object, function) }

@discardableResult public func nw_path_monitor_create() -> nw_path_monitor_t { NWCObject(NWCPathMonitor()) }

@discardableResult public func nw_path_monitor_create_with_type(_ required_interface_type: nw_interface_type_t) -> nw_path_monitor_t {
    let box = NWCPathMonitor()
    box.required = NWInterface.InterfaceType(nw: required_interface_type)
    return NWCObject(box)
}

public func nw_path_monitor_prohibit_interface_type(_ monitor: nw_path_monitor_t, _ interface_type: nw_interface_type_t) {
    monitorOf(monitor).prohibited.append(NWInterface.InterfaceType(nw: interface_type))
}

public func nw_path_monitor_set_queue(_ monitor: nw_path_monitor_t, _ queue: dispatch_queue_t) { monitorOf(monitor).queue = queue }

public func nw_path_monitor_set_update_handler(_ monitor: nw_path_monitor_t, _ update_handler: @escaping nw_path_monitor_update_handler_t) {
    let box = monitorOf(monitor)
    box.update = NWCBlock(update_handler)
    if let started = box.monitor, let block = box.update { started.pathUpdateHandler = { block.call(NWCObject($0)) } }
}

public func nw_path_monitor_set_cancel_handler(_ monitor: nw_path_monitor_t, _ cancel_handler: @escaping nw_path_monitor_cancel_handler_t) {
    let box = monitorOf(monitor)
    box.cancelled = NWCBlock(cancel_handler)
    if let started = box.monitor, let block = box.cancelled { started.cancelHandler = { block.call() } }
}

public func nw_path_monitor_start(_ monitor: nw_path_monitor_t) {
    let box = monitorOf(monitor)
    guard let queue = box.queue else { fatalError("nw_path_monitor_start: call nw_path_monitor_set_queue first") }
    guard box.monitor == nil else { return }
    let made: NWPathMonitor
    if let required = box.required { made = NWPathMonitor(requiredInterfaceType: required) }
    else if !box.prohibited.isEmpty { made = NWPathMonitor(prohibitedInterfaceTypes: box.prohibited) }
    else { made = NWPathMonitor() }
    if let block = box.update { made.pathUpdateHandler = { block.call(NWCObject($0)) } }
    if let block = box.cancelled { made.cancelHandler = { block.call() } }
    box.monitor = made
    made.start(queue: queue)
}

public func nw_path_monitor_cancel(_ monitor: nw_path_monitor_t) { monitorOf(monitor).monitor?.cancel() }

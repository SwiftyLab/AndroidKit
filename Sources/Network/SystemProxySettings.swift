#if canImport(Glibc)
import Glibc
#elseif canImport(Android)
import Android
#endif
import Foundation

// CFNetwork's proxy settings call, which iOS's Foundation (and so Network) brings along.

/// The system's proxy settings, as iOS's CFNetwork gives them: `HTTPEnable`, `HTTPProxy` and `HTTPPort` (and
/// the `HTTPS` ones) for a proxy, and under `__SCOPED__` an entry for each network interface that's up (`wlan0`,
/// `rmnet0`, `tun0` for a VPN, …). Take the value with `takeRetainedValue()` and cast it to `[String: Any]`.
///
/// Android gives native code no proxy setting, so the proxy keys come from the `http_proxy` and `https_proxy`
/// environment variables when they're set (Linux), and say there's none otherwise. The scoped interfaces are
/// read from the system.
@discardableResult
public func CFNetworkCopySystemProxySettings() -> Unmanaged<NSDictionary>? {
    let settings = _proxySettings(environment: ProcessInfo.processInfo.environment, interfaces: _interfacesThatAreUp())
    return Unmanaged.passRetained(NSDictionary(dictionary: settings))
}

/// The settings for proxy variables `environment` and the interfaces that are up.
func _proxySettings(environment: [String: String], interfaces: [String]) -> [String: Any] {
    var settings: [String: Any] = ["HTTPEnable": 0, "HTTPSEnable": 0]
    for (variable, prefix) in [("http_proxy", "HTTP"), ("https_proxy", "HTTPS")] {
        guard let value = environment[variable] ?? environment[variable.uppercased()], !value.isEmpty,
              let url = URL(string: value.contains("://") ? value : "http://" + value), let host = url.host else { continue }
        settings["\(prefix)Enable"] = 1
        settings["\(prefix)Proxy"] = host
        settings["\(prefix)Port"] = url.port ?? 80
    }
    var scoped: [String: Any] = [:]
    for name in interfaces where !name.hasPrefix("lo") {
        scoped[name] = ["HTTPEnable": settings["HTTPEnable"]!, "HTTPSEnable": settings["HTTPSEnable"]!]
    }
    settings["__SCOPED__"] = scoped
    return settings
}

/// The names of the interfaces that are up and running.
private func _interfacesThatAreUp() -> [String] {
    // IFF_UP and IFF_RUNNING (see InterfaceScan.swift).
    let up: UInt32 = 0x1, running: UInt32 = 0x40
    var list: UnsafeMutablePointer<ifaddrs>?
    guard getifaddrs(&list) == 0, let first = list else { return [] }
    defer { freeifaddrs(list) }
    var names: [String] = []
    var cursor: UnsafeMutablePointer<ifaddrs>? = first
    while let entry = cursor {
        defer { cursor = entry.pointee.ifa_next }
        let flags = UInt32(entry.pointee.ifa_flags)
        guard flags & up != 0, flags & running != 0, let raw = entry.pointee.ifa_name else { continue }
        let name = String(cString: raw)
        if !names.contains(name) { names.append(name) }
    }
    return names
}

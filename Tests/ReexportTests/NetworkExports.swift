import Network

// This file imports only Network, which on iOS brings Dispatch and Security (its C headers include them) but not
// Foundation. It doesn't import Testing (see ReexportTests.swift).

/// Values made with Dispatch's and Security's names, through `import Network`.
func dispatchAndSecurityThroughNetwork() -> [String] {
    let queue = DispatchQueue(label: "reexport.network")
    let status: OSStatus = errSecSuccess
    let endpoint = NWEndpoint.hostPort(host: "127.0.0.1", port: .http)
    return [queue.label, String(status), endpoint.debugDescription]
}

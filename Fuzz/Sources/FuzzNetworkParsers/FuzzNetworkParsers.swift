import Foundation
import Network

// Any bytes as the address text, raw addresses and TXT records a network hands an app. What parses must read back the
// same; nothing may crash.
@_cdecl("LLVMFuzzerTestOneInput")
public func fuzz(_ bytes: UnsafeRawPointer, _ count: Int) -> CInt {
    let data = Data(bytes: bytes, count: count)
    if let text = String(data: data, encoding: .utf8) {
        if let address = IPv4Address(text), IPv4Address(address.rawValue)?.rawValue != address.rawValue { fatalError("IPv4 \(text) doesn't read back") }
        if let address = IPv6Address(text), IPv6Address(address.rawValue)?.rawValue != address.rawValue { fatalError("IPv6 \(text) doesn't read back") }
        _ = NWEndpoint.Host(text)
    }
    _ = IPv4Address(data)
    _ = IPv6Address(data)
    let record = NWTXTRecord(data)
    if NWTXTRecord(record.data).dictionary != record.dictionary { fatalError("A TXT record doesn't read back") }
    var edited = record
    edited["fuzz"] = "1"
    if NWTXTRecord(edited.data).dictionary != edited.dictionary { fatalError("A changed TXT record doesn't read back") }
    return 0
}

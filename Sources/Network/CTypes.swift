#if canImport(Glibc)
import Glibc
#elseif canImport(Android)
import Android
#endif
import Foundation

// C API declarations the stub generator can't write: it doesn't see the C library's `sockaddr`, and Ethernet channels
// have no type for their states to be.

/// Makes an endpoint for a socket address. Not implemented on Android yet: stops the app.
@discardableResult public func nw_endpoint_create_address(_ address: UnsafePointer<sockaddr>) -> nw_endpoint_t {
    _unimplemented("nw_endpoint_create_address(_:)")
}

/// An endpoint's socket address. Not implemented on Android yet: stops the app.
@discardableResult public func nw_endpoint_get_address(_ endpoint: nw_endpoint_t) -> UnsafePointer<sockaddr> {
    _unimplemented("nw_endpoint_get_address(_:)")
}

/// The state of an Ethernet channel.
@available(Android, unavailable, message: "Not available on Android: apps cannot send raw Ethernet frames")
public struct nw_ethernet_channel_state_t: RawRepresentable, Hashable, Equatable, Sendable {
    public var rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }
    public init(_ rawValue: UInt32) { self.rawValue = rawValue }
}

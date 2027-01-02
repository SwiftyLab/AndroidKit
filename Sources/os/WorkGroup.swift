// os's workgroups and trace payloads, which Android can't provide: workgroups schedule real-time threads (audio
// rendering) through Darwin's thread scheduler and Mach ports, and trace payloads are XPC objects. Declared so code
// that uses them fails to build for Android with the reason.

private let workgroups = "Not available on Android: workgroups are Darwin's real-time thread scheduling over Mach ports; Android has no counterpart"

/// A Mach port name.
@available(Android, unavailable, message: "Not available on Android: Mach ports are Darwin's")
public typealias mach_port_t = UInt32

/// A trace payload, an XPC object.
@available(Android, unavailable, message: "Not available on Android: XPC is Darwin's")
public typealias os_trace_payload_object_t = xpc_object_t

/// Threads that work together on a deadline.
@available(Android, unavailable, message: "Not available on Android: workgroups are Darwin's real-time thread scheduling over Mach ports; Android has no counterpart")
open class WorkGroup {
    /// What `join()` returns, for `leave(token:)`.
    public struct JoinToken {}
    public typealias Index = UInt32

    init() { fatalError(workgroups) }
    public convenience init?(port: mach_port_t, name: String? = nil) { fatalError(workgroups) }
    open func copyPort() -> mach_port_t { fatalError(workgroups) }
    open func copy(name: String? = nil) -> WorkGroup? { fatalError(workgroups) }
    open func join() -> WorkGroup.JoinToken { fatalError(workgroups) }
    open func leave(token: WorkGroup.JoinToken) { fatalError(workgroups) }
    open func cancel() { fatalError(workgroups) }
    open var isCancelled: Bool { fatalError(workgroups) }
    open var maxParallelThreads: Int { fatalError(workgroups) }
    open func setWorkingArena(arena: UnsafeMutableRawPointer?, max_workers: UInt32, destruct: (UnsafeMutableRawPointer?) -> Void) { fatalError(workgroups) }
    open var workingArena: (UnsafeMutableRawPointer?, WorkGroup.Index) { fatalError(workgroups) }
    open func start(at timestamp: UInt64, deadline: UInt64) { fatalError(workgroups) }
    open func updateDeadline(deadline: UInt64) { fatalError(workgroups) }
    open func finish() { fatalError(workgroups) }
}

/// A workgroup of threads working in parallel, without a deadline.
@available(Android, unavailable, message: "Not available on Android: workgroups are Darwin's real-time thread scheduling over Mach ports; Android has no counterpart")
open class WorkGroupParallel: WorkGroup {
    public convenience init?(name: String? = nil) { fatalError(workgroups) }
}

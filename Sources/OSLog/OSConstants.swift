// The `os` module's C constants and the old `os_trace` checks, as Swift sees them on iOS.

/// The most arguments one log message can carry on Apple's platforms. Messages here aren't limited.
public var maxOSLogArgumentCount: UInt8 { 48 }

/// The section Apple's compilers put format strings in. Nothing reads it on Android.
public var OS_LOG_STRING_SECTION: String { "__TEXT,__oslogstring,cstring_literals" }

/// Whether the logging features of each Apple OS release are there: all are, as far as this module has them.
public var OS_LOG_TARGET_HAS_10_12_FEATURES: Int32 { 1 }
public var OS_LOG_TARGET_HAS_10_13_FEATURES: Int32 { 1 }
public var OS_LOG_TARGET_HAS_10_14_FEATURES: Int32 { 1 }
public var OS_LOG_TARGET_HAS_10_15_FEATURES: Int32 { 1 }

/// Whether `os/atomic.h` uses C++ atomics: not from Swift.
public var OS_ATOMIC_USES_CXX: Int32 { 0 }

/// The `os_trace` message types.
public var OS_TRACE_TYPE_RELEASE: UInt32 { 1 << 0 }
public var OS_TRACE_TYPE_DEBUG: UInt32 { 1 << 1 }
public var OS_TRACE_TYPE_INFO: UInt32 { 1 << 2 }

/// Whether `os_trace` messages of `type` (an `OS_TRACE_TYPE_*` value) would be written, as
/// ``OSLogSettings/minimumType`` decides.
@available(*, deprecated, message: "Use os_log_type_enabled")
public func os_trace_type_enabled(_ type: UInt8) -> Bool {
    let level: OSLogType = switch UInt32(type) {
    case OS_TRACE_TYPE_DEBUG: .debug
    case OS_TRACE_TYPE_INFO: .info
    default: .default
    }
    return OSLog.default.isEnabled(type: level)
}

/// Whether info messages would be written.
@available(*, deprecated, message: "Use os_log_type_enabled")
public func os_trace_info_enabled() -> Bool { OSLog.default.isEnabled(type: .info) }

/// Whether debug messages would be written.
@available(*, deprecated, message: "Use os_log_type_enabled")
public func os_trace_debug_enabled() -> Bool { OSLog.default.isEnabled(type: .debug) }

// The reports MetricKit's Swift API delivers: `MetricReport` with its entries, `DiagnosticReport` with its
// diagnostics and call stacks, and the identifiers and states they carry. Plain Codable values.

import Foundation

// MARK: Identifiers

/// An operating system release.
public struct OSVersion: Sendable, Codable, Hashable {
    public let buildNumber: String
    public let number: String
    public let platform: String

    init(buildNumber: String, number: String, platform: String) {
        self.buildNumber = buildNumber
        self.number = number
        self.platform = platform
    }
}

/// A name for one of the launch tasks `MetricManager.trackLaunchTask` measures.
public struct LaunchTaskID: RawRepresentable, Hashable, Sendable, CustomStringConvertible, ExpressibleByStringLiteral {
    public typealias RawValue = String
    public typealias StringLiteralType = String
    public typealias ExtendedGraphemeClusterLiteralType = String
    public typealias UnicodeScalarLiteralType = String

    public let rawValue: String

    public init(rawValue: String) { self.rawValue = rawValue }
    public init(stringLiteral value: String) { rawValue = value }
    public init(extendedGraphemeClusterLiteral value: Self.StringLiteralType) { rawValue = value }
    public init(unicodeScalarLiteral value: Self.ExtendedGraphemeClusterLiteralType) { rawValue = value }

    public var description: String { rawValue }
}

/// A family of app states that reports break their metrics down by.
public struct StateReportingDomain: RawRepresentable, Hashable, Sendable, Codable, CustomStringConvertible,
    ExpressibleByStringLiteral, CodingKeyRepresentable {
    public typealias RawValue = String
    public typealias StringLiteralType = String
    public typealias ExtendedGraphemeClusterLiteralType = String
    public typealias UnicodeScalarLiteralType = String

    public let rawValue: String

    public init(rawValue: String) { self.rawValue = rawValue }
    public init(stringLiteral value: String) { rawValue = value }
    public init(extendedGraphemeClusterLiteral value: Self.StringLiteralType) { rawValue = value }
    public init(unicodeScalarLiteral value: Self.ExtendedGraphemeClusterLiteralType) { rawValue = value }

    public var description: String { rawValue }

    private struct Key: CodingKey {
        var stringValue: String
        var intValue: Int? { nil }
        init(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }

    public var codingKey: any CodingKey { Key(stringValue: rawValue) }

    public init?<T>(codingKey: T) where T: CodingKey { rawValue = codingKey.stringValue }
}

/// A signpost interval recorded around a diagnostic.
public struct SignpostRecord: Sendable, Codable, Hashable {
    public let category: String
    public let interval: DateInterval
    public let name: String
    public let subsystem: String

    init(category: String, interval: DateInterval, name: String, subsystem: String) {
        self.category = category
        self.interval = interval
        self.name = name
        self.subsystem = subsystem
    }
}

// MARK: Call stacks

/// One frame of a sampled call stack, with the frames it called.
public struct CallStackFrame: Sendable, Codable, Hashable {
    public let address: UInt64?
    public let binaryUUID: UUID?
    public let offsetIntoBinaryTextSegment: UInt64?
    public let sampleCount: Int?
    public let subFrames: ContiguousArray<CallStackFrame>

    init(address: UInt64? = nil, binaryUUID: UUID? = nil, offsetIntoBinaryTextSegment: UInt64? = nil,
         sampleCount: Int? = nil, subFrames: ContiguousArray<CallStackFrame> = []) {
        self.address = address
        self.binaryUUID = binaryUUID
        self.offsetIntoBinaryTextSegment = offsetIntoBinaryTextSegment
        self.sampleCount = sampleCount
        self.subFrames = subFrames
    }

    /// The name of the binary the frame is in, looked up in the tree's binaries.
    public func binaryName(from tree: CallStackTree) -> String? {
        guard let binaryUUID else { return nil }
        return tree.binaryInfo[binaryUUID]?.name
    }
}

/// The call stacks of one thread.
public struct CallStackThread: Sendable, Codable, Hashable {
    public let rootFrames: ContiguousArray<CallStackFrame>
    public let threadAttributed: Bool?

    init(rootFrames: ContiguousArray<CallStackFrame>, threadAttributed: Bool? = nil) {
        self.rootFrames = rootFrames
        self.threadAttributed = threadAttributed
    }
}

/// Sampled call stacks, by thread, with the binaries their frames are in.
public struct CallStackTree: Sendable, Codable, Hashable {
    /// A binary that frames point into.
    public struct BinaryInfo: Sendable, Codable, Hashable {
        public let name: String
        public let uuid: UUID

        init(name: String, uuid: UUID) {
            self.name = name
            self.uuid = uuid
        }
    }

    public let binaryInfo: [UUID: CallStackTree.BinaryInfo]
    public let callStackPerThread: Bool
    public let callStackThreads: ContiguousArray<CallStackThread>

    init(binaryInfo: [UUID: CallStackTree.BinaryInfo] = [:], callStackPerThread: Bool = true,
         callStackThreads: ContiguousArray<CallStackThread> = []) {
        self.binaryInfo = binaryInfo
        self.callStackPerThread = callStackPerThread
        self.callStackThreads = callStackThreads
    }

    /// Calls `body` with every frame of every thread, each frame before the frames it called.
    public func forEachFrame(_ body: (CallStackFrame) throws -> Void) rethrows {
        func visit(_ frame: CallStackFrame) throws {
            try body(frame)
            for sub in frame.subFrames { try visit(sub) }
        }
        for thread in callStackThreads {
            for frame in thread.rootFrames { try visit(frame) }
        }
    }
}

// MARK: Diagnostics

/// A launch that took too long.
public struct AppLaunchDiagnostic: Sendable, Codable, Hashable {
    public let callStackTree: CallStackTree
    public let launchDuration: Measurement<UnitDuration>
}

/// The app used too much CPU.
public struct CPUExceptionDiagnostic: Sendable, Codable, Hashable {
    public let callStackTree: CallStackTree
    public let totalCPUTime: Measurement<UnitDuration>
    public let totalSampledTime: Measurement<UnitDuration>
}

/// The app wrote too much to storage.
public struct DiskWriteExceptionDiagnostic: Sendable, Codable, Hashable {
    public let callStackTree: CallStackTree
    public let totalBytesWritten: Measurement<UnitInformationStorage>
}

/// The main thread stopped responding.
public struct HangDiagnostic: Sendable, Codable, Hashable {
    public let callStackTree: CallStackTree
    public let hangDuration: Measurement<UnitDuration>
}

/// The app used more memory than it may.
public struct MemoryExceptionDiagnostic: Sendable, Codable, Hashable {
    public let callStackTree: CallStackTree
}

/// The app crashed.
public struct CrashDiagnostic: Sendable, Codable, Hashable {
    /// The uncaught exception that ended the process.
    public struct ObjectiveCExceptionReason: Sendable, Codable, Hashable {
        public let arguments: [String]
        public let className: String
        public let composedMessage: String
        public let exceptionName: String
        public let exceptionType: String
        public let formatString: String
    }

    /// The broad kind of a termination.
    public struct TerminationCategory: RawRepresentable, Hashable, Sendable, Codable, CustomStringConvertible {
        public typealias RawValue = String
        public let rawValue: String

        public init(rawValue: String) { self.rawValue = rawValue }

        public var description: String { rawValue }

        public static let abnormal = TerminationCategory(rawValue: "abnormal")
        public static let badAccess = TerminationCategory(rawValue: "badAccess")
        public static let fileLock = TerminationCategory(rawValue: "fileLock")
        public static let illegalInstruction = TerminationCategory(rawValue: "illegalInstruction")
        public static let taskTimeout = TerminationCategory(rawValue: "taskTimeout")
        public static let watchdog = TerminationCategory(rawValue: "watchdog")
    }

    /// The system's reason for a termination.
    public struct TerminationReason: RawRepresentable, Hashable, Sendable, Codable, CustomStringConvertible {
        public typealias RawValue = String
        public let rawValue: String

        public init(rawValue: String) { self.rawValue = rawValue }

        public var description: String { rawValue }
    }

    public let callStackTree: CallStackTree
    public let exceptionCode: UInt64?
    public let exceptionReason: CrashDiagnostic.ObjectiveCExceptionReason?
    public let exceptionType: Int?
    public let signal: Int?
    public let terminationCategory: CrashDiagnostic.TerminationCategory?
    public let terminationReason: CrashDiagnostic.TerminationReason?
    public let virtualMemoryRegionInfo: String?
}

/// What a diagnostic report found.
public enum DiagnosticResult: Sendable, Codable, Hashable {
    case appLaunch(AppLaunchDiagnostic)
    case cpuException(CPUExceptionDiagnostic)
    case crash(CrashDiagnostic)
    case diskWriteException(DiskWriteExceptionDiagnostic)
    case hang(HangDiagnostic)
    case memoryException(MemoryExceptionDiagnostic)
}

/// One diagnostic, with the app and device it happened on.
public struct DiagnosticReport: Sendable, Codable, Hashable {
    /// The app and device a diagnostic happened on.
    public struct Environment: Sendable, Codable, Hashable {
        public let applicationBuildVersion: String
        public let applicationVersion: String
        public let bundleIdentifier: String
        public let deviceType: String
        public let isTestFlightApp: Bool
        public let lowPowerModeEnabled: Bool
        public let osVersion: OSVersion
        public let pid: pid_t?
        public let platformArchitecture: String
        public let regionFormat: String
        public let signpostData: [SignpostRecord]
        public let states: [MetricManager.ReportedState]
    }

    public let environment: DiagnosticReport.Environment
    public let result: DiagnosticResult
    public let timeRange: DateInterval
}

// MARK: Metric reports

/// The metrics of one reporting period, overall and by app state.
public struct MetricReport: Sendable, Codable, Hashable {
    /// How `encode(to:)` lays out the state entries; set it in the encoder's `userInfo` under `encodingFormatKey`.
    public enum EncodingFormat: Sendable, Hashable {
        /// The entries as a list.
        case `default`
        /// The entries keyed by their state's domain.
        case byStateReportingDomain
    }

    /// The app and device the metrics come from.
    public struct Environment: Sendable, Codable, Hashable {
        public let applicationBuildVersion: String
        public let bundleIdentifier: String
        public let deviceType: String
        public let hasExceededStateLimit: Bool
        public let includesMultipleApplicationVersions: Bool
        public let isTestFlightApp: Bool
        public let latestApplicationVersion: String
        public let lowPowerModeEnabled: Bool
        public let osVersion: OSVersion
        public let platformArchitecture: String
        public let regionFormat: String
    }

    /// Metrics for a stretch of the period and the states the app was in then.
    public struct IntervalEntry: Sendable, Codable, Hashable {
        public let duration: Measurement<UnitDuration>
        public let states: [MetricManager.ReportedState]
        public let values: [MetricResult]
    }

    /// Metrics for the time the app spent in one state.
    public struct StateEntry: Sendable, Codable, Hashable {
        public let state: MetricManager.ReportedState
        public let values: [MetricResult]
    }

    /// The `userInfo` key whose value (an `EncodingFormat`) picks how reports encode.
    public static let encodingFormatKey = CodingUserInfoKey(rawValue: "MetricReport.encodingFormat")!

    public let environment: MetricReport.Environment?
    public let intervalEntries: [MetricReport.IntervalEntry]
    public let stateEntries: [MetricReport.StateEntry]
    public let timeRange: DateInterval

    init(environment: MetricReport.Environment?, intervalEntries: [MetricReport.IntervalEntry],
         stateEntries: [MetricReport.StateEntry], timeRange: DateInterval) {
        self.environment = environment
        self.intervalEntries = intervalEntries
        self.stateEntries = stateEntries
        self.timeRange = timeRange
    }

    private enum CodingKeys: String, CodingKey {
        case environment, intervalEntries, stateEntries, timeRange
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        environment = try container.decodeIfPresent(MetricReport.Environment.self, forKey: .environment)
        intervalEntries = try container.decode([MetricReport.IntervalEntry].self, forKey: .intervalEntries)
        timeRange = try container.decode(DateInterval.self, forKey: .timeRange)
        if let list = try? container.decode([MetricReport.StateEntry].self, forKey: .stateEntries) {
            stateEntries = list
        } else {
            let byDomain = try container.decode([String: [MetricReport.StateEntry]].self, forKey: .stateEntries)
            stateEntries = byDomain.keys.sorted().flatMap { byDomain[$0]! }
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(environment, forKey: .environment)
        try container.encode(intervalEntries, forKey: .intervalEntries)
        try container.encode(timeRange, forKey: .timeRange)
        if encoder.userInfo[Self.encodingFormatKey] as? EncodingFormat == .byStateReportingDomain {
            let byDomain = Dictionary(grouping: stateEntries, by: \.state.domain)
            try container.encode(byDomain, forKey: .stateEntries)
        } else {
            try container.encode(stateEntries, forKey: .stateEntries)
        }
    }
}

extension MetricManager {
    /// A state the app was in for part of a reporting period.
    public struct ReportedState: Sendable, Codable, Hashable {
        public let domain: String
        public let duration: Measurement<UnitDuration>
        public let label: String
    }
}

extension Array where Element == MetricReport.StateEntry {
    /// The entries grouped by their state's domain.
    public var byStateReportingDomain: [StateReportingDomain: [MetricReport.StateEntry]] {
        Dictionary(grouping: self) { StateReportingDomain(rawValue: $0.state.domain) }
    }
}

extension Array where Element == MetricReport.IntervalEntry {
    /// The states of all the entries grouped by domain.
    public var byStateReportingDomain: [StateReportingDomain: [MetricManager.ReportedState]] {
        Dictionary(grouping: flatMap(\.states)) { StateReportingDomain(rawValue: $0.domain) }
    }

    /// The entry for the whole period: the one with no states, else all the entries' values in one entry.
    public var fullDayEntry: MetricReport.IntervalEntry {
        if let whole = first(where: { $0.states.isEmpty }) { return whole }
        let seconds = map { $0.duration.converted(to: .seconds).value }.reduce(0, +)
        return MetricReport.IntervalEntry(duration: Measurement(value: seconds, unit: .seconds), states: [],
                                          values: flatMap(\.values))
    }
}

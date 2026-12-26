// Where MetricKit's reports come from on Android. Android doesn't collect MetricKit's metrics for apps, so the
// module makes them itself:
// - Diagnostics: the exit records Android keeps for the app (`ApplicationExitInfo`, see UIKitPlatform's
//   AppExitServices.swift). A native crash becomes a crash diagnostic with its signal, a Java crash one with the
//   system's description as its termination reason, and an ANR a hang diagnostic. Each record is reported once:
//   the newest timestamp reported is kept in the user defaults.
// - Metrics: once a day (the first time right away), a report for the time since the last one, with what the
//   process can measure of itself (CPU time and peak memory from `getrusage`, logical writes from
//   `/proc/self/io`, storage from the file system, the app's files) and the termination counts of the exit
//   records in that time, by foreground and background. Launch tasks the app tracked add an extended launch
//   histogram.

#if canImport(Glibc)
import Glibc
#elseif canImport(Android)
import Android
#endif
import Foundation
import UIKitPlatform

final class MetricReportingCenter: @unchecked Sendable {
    static let shared = MetricReportingCenter()

    private let defaults: UserDefaults
    private let exitRecords: @MainActor () -> [AppExitRecord]
    private let now: @Sendable () -> Date
    private let measuresProcess: Bool
    private let launchDeadline: TimeInterval
    private let lock = NSLock()

    private var metricReports: [MetricReport] = []
    private var diagnosticReports: [DiagnosticReport] = []
    private var metricContinuations: [UUID: AsyncStream<MetricReport>.Continuation] = [:]
    private var diagnosticContinuations: [UUID: AsyncStream<DiagnosticReport>.Continuation] = [:]
    private var observers: [UUID: @Sendable ([MetricReport], [DiagnosticReport]) -> Void] = [:]
    private var refreshing: Task<Void, Never>?
    private var scheduled: Task<Void, Never>?

    // Launch tasks.
    private var activeLaunchTasks: [String: Date] = [:]
    private var launchTaskCount = 0
    private var launchTaskDurations: [TimeInterval] = []
    private var launchMeasurementEnded = false

    static let reportInterval: TimeInterval = 24 * 60 * 60
    private static let lastMetricKey = "AndroidKit.MetricKit.lastMetricReportEnd"
    private static let lastExitKey = "AndroidKit.MetricKit.lastReportedExit"
    /// How many launch tasks one launch may track.
    static let maximumLaunchTasks = 16
    /// How long after the process starts a launch task may begin.
    static let launchTaskDeadline: TimeInterval = 60

    init(defaults: UserDefaults = .standard,
         exitRecords: @escaping @MainActor () -> [AppExitRecord] = { AppExitServices.current?.exitRecords() ?? [] },
         now: @escaping @Sendable () -> Date = { Date() }, measuresProcess: Bool = true,
         launchDeadline: TimeInterval = MetricReportingCenter.launchTaskDeadline) {
        self.defaults = defaults
        self.exitRecords = exitRecords
        self.now = now
        self.measuresProcess = measuresProcess
        self.launchDeadline = launchDeadline
    }

    // MARK: Streams

    func metricStream() -> AsyncStream<MetricReport> {
        let id = UUID()
        let (stream, continuation) = AsyncStream<MetricReport>.makeStream()
        let past = lock.withLock {
            metricContinuations[id] = continuation
            return metricReports
        }
        for report in past { continuation.yield(report) }
        continuation.onTermination = { [weak self] _ in
            guard let self else { return }
            _ = self.lock.withLock { self.metricContinuations.removeValue(forKey: id) }
        }
        start()
        return stream
    }

    func diagnosticStream() -> AsyncStream<DiagnosticReport> {
        let id = UUID()
        let (stream, continuation) = AsyncStream<DiagnosticReport>.makeStream()
        let past = lock.withLock {
            diagnosticContinuations[id] = continuation
            return diagnosticReports
        }
        for report in past { continuation.yield(report) }
        continuation.onTermination = { [weak self] _ in
            guard let self else { return }
            _ = self.lock.withLock { self.diagnosticContinuations.removeValue(forKey: id) }
        }
        start()
        return stream
    }

    /// Calls `handler` with each batch of new reports; returns a token for `removeObserver`.
    func addObserver(_ handler: @escaping @Sendable ([MetricReport], [DiagnosticReport]) -> Void) -> UUID {
        let id = UUID()
        lock.withLock { observers[id] = handler }
        start()
        return id
    }

    func removeObserver(_ id: UUID) {
        _ = lock.withLock { observers.removeValue(forKey: id) }
    }

    var pastMetricReports: [MetricReport] { lock.withLock { metricReports } }
    var pastDiagnosticReports: [DiagnosticReport] { lock.withLock { diagnosticReports } }

    /// Looks for new reports now (once at a time), and keeps looking once an hour.
    func start() {
        lock.withLock {
            if scheduled == nil {
                scheduled = Task.detached { [weak self] in
                    while !Task.isCancelled {
                        try? await Task.sleep(nanoseconds: 3_600_000_000_000)
                        await self?.refresh()
                    }
                }
            }
        }
        Task.detached { [weak self] in await self?.refresh() }
    }

    /// Makes the reports that are due and delivers them.
    func refresh() async {
        let task: Task<Void, Never> = lock.withLock {
            if let refreshing { return refreshing }
            let made = Task { [weak self] in
                guard let self else { return }
                await self.collect()
            }
            refreshing = made
            return made
        }
        await task.value
        lock.withLock { refreshing = nil }
    }

    private func collect() async {
        let records = await MainActor.run { exitRecords() }.sorted { $0.timestamp < $1.timestamp }
        let environment = MetricEnvironment.current()
        var newDiagnostics: [DiagnosticReport] = []
        let lastExit = defaults.object(forKey: Self.lastExitKey) as? Double
        for record in records where lastExit.map({ record.timestamp.timeIntervalSince1970 > $0 }) ?? true {
            if let diagnostic = Self.diagnostic(for: record, environment: environment) { newDiagnostics.append(diagnostic) }
        }
        if let newest = records.last { defaults.set(newest.timestamp.timeIntervalSince1970, forKey: Self.lastExitKey) }

        var newMetrics: [MetricReport] = []
        let end = now()
        let lastEnd = (defaults.object(forKey: Self.lastMetricKey) as? Double).map(Date.init(timeIntervalSince1970:))
        if lastEnd.map({ end.timeIntervalSince($0) >= Self.reportInterval }) ?? true {
            let start = lastEnd ?? end.addingTimeInterval(-Self.reportInterval)
            let range = DateInterval(start: start, end: max(start, end))
            let exits = records.filter { range.contains($0.timestamp) }
            let launches = lock.withLock { launchTaskDurations }
            newMetrics.append(makeReport(range: range, exits: exits, launchDurations: launches, environment: environment))
            defaults.set(end.timeIntervalSince1970, forKey: Self.lastMetricKey)
        }
        guard !newMetrics.isEmpty || !newDiagnostics.isEmpty else { return }
        let (metricTargets, diagnosticTargets, observerTargets) = lock.withLock {
            metricReports += newMetrics
            diagnosticReports += newDiagnostics
            return (Array(metricContinuations.values), Array(diagnosticContinuations.values), Array(observers.values))
        }
        for report in newMetrics { for target in metricTargets { target.yield(report) } }
        for report in newDiagnostics { for target in diagnosticTargets { target.yield(report) } }
        for observer in observerTargets { observer(newMetrics, newDiagnostics) }
    }

    // MARK: Launch tasks

    enum LaunchTaskFailure: Error { case invalidID, maxCount, pastDeadline, duplicated, unknown }

    func beginLaunchTask(_ id: String) throws(LaunchTaskFailure) {
        lock.lock()
        defer { lock.unlock() }
        do {
            guard !id.isEmpty else { throw .invalidID }
            guard !launchMeasurementEnded, MetricEnvironment.processUptime() < launchDeadline else { throw .pastDeadline }
            guard activeLaunchTasks[id] == nil else { throw .duplicated }
            guard launchTaskCount < Self.maximumLaunchTasks else { throw .maxCount }
            launchTaskCount += 1
            activeLaunchTasks[id] = now()
        }
    }

    func endLaunchTask(_ id: String) throws(LaunchTaskFailure) {
        lock.lock()
        defer { lock.unlock() }
        do {
            guard activeLaunchTasks.removeValue(forKey: id) != nil else { throw .unknown }
            if activeLaunchTasks.isEmpty {
                // The launch, measured from the process's start, ends with its last task.
                launchTaskDurations.append(MetricEnvironment.processUptime())
                launchMeasurementEnded = true
            }
        }
    }

    // MARK: Reports

    private func makeReport(range: DateInterval, exits: [AppExitRecord], launchDurations: [TimeInterval],
                            environment: MetricEnvironment) -> MetricReport {
        var values: [MetricResult] = []
        if measuresProcess { values += ProcessMeasurements.measure() }
        values.append(.foregroundTermination(Self.foregroundTerminations(exits.filter(\.wasForeground))))
        values.append(.backgroundTermination(Self.backgroundTerminations(exits.filter { !$0.wasForeground })))
        if !launchDurations.isEmpty {
            values.append(.extendedLaunch(ExtendedLaunchMetric(histogram: Histogram(durations: launchDurations, width: 0.1))))
        }
        let entry = MetricReport.IntervalEntry(duration: Measurement(value: range.duration, unit: .seconds), states: [],
                                               values: values)
        return MetricReport(environment: environment.metricEnvironment, intervalEntries: [entry], stateEntries: [],
                            timeRange: range)
    }

    enum TerminationKind { case normal, abnormal, badAccess, illegalInstruction, memory, pressure, cpu, watchdog }

    static func kind(of record: AppExitRecord) -> TerminationKind {
        switch record.reason {
        case .exitSelf: return record.status == 0 ? .normal : .abnormal
        case .userRequested, .userStopped, .permissionChange, .packageUpdated, .packageStateChange, .freezer: return .normal
        case .anr: return .watchdog
        case .lowMemory: return record.wasForeground ? .memory : .pressure
        case .excessiveResourceUsage: return .cpu
        case .crashNative, .signaled:
            switch record.status {
            case SIGSEGV, SIGBUS: return .badAccess
            case SIGILL: return .illegalInstruction
            default: return .abnormal
            }
        case .crash, .initializationFailure, .dependencyDied, .other, .unknown: return .abnormal
        }
    }

    static func foregroundTerminations(_ exits: [AppExitRecord]) -> ForegroundTerminationMetric {
        let kinds = exits.map(kind(of:))
        func count(_ wanted: TerminationKind...) -> Int { kinds.filter { wanted.contains($0) }.count }
        return ForegroundTerminationMetric(abnormalTerminationCount: count(.abnormal, .cpu, .pressure),
                                           badAccessTerminationCount: count(.badAccess),
                                           illegalInstructionTerminationCount: count(.illegalInstruction),
                                           memoryLimitTerminationCount: count(.memory),
                                           normalTerminationCount: count(.normal),
                                           watchdogTerminationCount: count(.watchdog))
    }

    static func backgroundTerminations(_ exits: [AppExitRecord]) -> BackgroundTerminationMetric {
        let kinds = exits.map(kind(of:))
        func count(_ wanted: TerminationKind...) -> Int { kinds.filter { wanted.contains($0) }.count }
        return BackgroundTerminationMetric(abnormalTerminationCount: count(.abnormal), badAccessTerminationCount: count(.badAccess),
                                           fileLockTerminationCount: 0, highCPUTerminationCount: count(.cpu),
                                           illegalInstructionTerminationCount: count(.illegalInstruction),
                                           memoryLimitTerminationCount: count(.memory), normalTerminationCount: count(.normal),
                                           systemPressureTerminationCount: count(.pressure), taskTimeoutTerminationCount: 0,
                                           watchdogTerminationCount: count(.watchdog))
    }

    /// The hang Android reports as an ANR lasted at least this long (its input dispatch timeout).
    static let anrDuration: TimeInterval = 5

    static func diagnostic(for record: AppExitRecord, environment: MetricEnvironment) -> DiagnosticReport? {
        let result: DiagnosticResult
        switch record.reason {
        case .crash:
            result = .crash(CrashDiagnostic(callStackTree: CallStackTree(), exceptionCode: nil, exceptionReason: nil,
                                            exceptionType: nil, signal: nil, terminationCategory: .abnormal,
                                            terminationReason: CrashDiagnostic.TerminationReason(rawValue: record.description ?? "crash"),
                                            virtualMemoryRegionInfo: nil))
        case .crashNative:
            let category: CrashDiagnostic.TerminationCategory
            switch kind(of: record) {
            case .badAccess: category = .badAccess
            case .illegalInstruction: category = .illegalInstruction
            default: category = .abnormal
            }
            result = .crash(CrashDiagnostic(callStackTree: CallStackTree(), exceptionCode: nil, exceptionReason: nil,
                                            exceptionType: nil, signal: Int(record.status), terminationCategory: category,
                                            terminationReason: record.description.map(CrashDiagnostic.TerminationReason.init(rawValue:)),
                                            virtualMemoryRegionInfo: nil))
        case .anr:
            result = .hang(HangDiagnostic(callStackTree: CallStackTree(),
                                          hangDuration: Measurement(value: anrDuration, unit: .seconds)))
        default:
            return nil
        }
        return DiagnosticReport(environment: environment.diagnosticEnvironment(pid: record.pid), result: result,
                                timeRange: DateInterval(start: record.timestamp, duration: 0))
    }
}

/// The app and device, as reports describe them.
struct MetricEnvironment: Sendable {
    var applicationBuildVersion: String
    var applicationVersion: String
    var bundleIdentifier: String
    var deviceType: String
    var osVersion: OSVersion
    var platformArchitecture: String
    var regionFormat: String

    static func current() -> MetricEnvironment {
        let info = Bundle.main.infoDictionary ?? [:]
        var name = utsname()
        uname(&name)
        func text<T>(_ value: T) -> String {
            withUnsafeBytes(of: value) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        }
        let machine = text(name.machine)
        #if os(Android)
        let os = OSVersion(buildNumber: systemProperty("ro.build.id"), number: systemProperty("ro.build.version.release"),
                           platform: "Android")
        let device = systemProperty("ro.product.model")
        #else
        let version = ProcessInfo.processInfo.operatingSystemVersion
        let os = OSVersion(buildNumber: text(name.version),
                           number: "\(version.majorVersion).\(version.minorVersion).\(version.patchVersion)", platform: "Linux")
        let device = machine
        #endif
        return MetricEnvironment(applicationBuildVersion: info["CFBundleVersion"] as? String ?? "",
                                 applicationVersion: info["CFBundleShortVersionString"] as? String ?? "",
                                 bundleIdentifier: Bundle.main.bundleIdentifier ?? "", deviceType: device, osVersion: os,
                                 platformArchitecture: machine == "aarch64" ? "arm64" : machine,
                                 regionFormat: Locale.current.region?.identifier ?? "")
    }

    #if os(Android)
    /// libc's `__system_property_get`, which the Swift Android module doesn't declare.
    nonisolated(unsafe) private static let propertyGet: (@convention(c) (UnsafePointer<CChar>, UnsafeMutablePointer<CChar>) -> Int32)? =
        dlopen("libc.so", RTLD_NOW).flatMap { dlsym($0, "__system_property_get") }.map {
            unsafeBitCast($0, to: (@convention(c) (UnsafePointer<CChar>, UnsafeMutablePointer<CChar>) -> Int32).self)
        }

    private static func systemProperty(_ name: String) -> String {
        guard let propertyGet else { return "" }
        var buffer = [CChar](repeating: 0, count: 92) // PROP_VALUE_MAX
        let length = buffer.withUnsafeMutableBufferPointer { propertyGet(name, $0.baseAddress!) }
        return length > 0 ? String(decoding: buffer.prefix(Int(length)).map { UInt8(bitPattern: $0) }, as: UTF8.self) : ""
    }
    #endif

    var metricEnvironment: MetricReport.Environment {
        MetricReport.Environment(applicationBuildVersion: applicationBuildVersion, bundleIdentifier: bundleIdentifier,
                                 deviceType: deviceType, hasExceededStateLimit: false,
                                 includesMultipleApplicationVersions: false, isTestFlightApp: false,
                                 latestApplicationVersion: applicationVersion, lowPowerModeEnabled: false,
                                 osVersion: osVersion, platformArchitecture: platformArchitecture, regionFormat: regionFormat)
    }

    func diagnosticEnvironment(pid: Int32) -> DiagnosticReport.Environment {
        DiagnosticReport.Environment(applicationBuildVersion: applicationBuildVersion, applicationVersion: applicationVersion,
                                     bundleIdentifier: bundleIdentifier, deviceType: deviceType, isTestFlightApp: false,
                                     lowPowerModeEnabled: false, osVersion: osVersion, pid: pid_t(pid),
                                     platformArchitecture: platformArchitecture, regionFormat: regionFormat,
                                     signpostData: [], states: [])
    }

    /// Seconds since the process started, from `/proc/self/stat` and the boot time; since MetricKit was first
    /// used when those can't be read.
    static func processUptime() -> TimeInterval {
        if let started = processStart { return Date().timeIntervalSince(started) }
        return Date().timeIntervalSince(firstUse)
    }

    private static let firstUse = Date()

    private static let processStart: Date? = {
        guard let stat = try? String(contentsOfFile: "/proc/self/stat", encoding: .utf8),
              let close = stat.lastIndex(of: ")"),
              let boot = try? String(contentsOfFile: "/proc/stat", encoding: .utf8)
                .split(separator: "\n").first(where: { $0.hasPrefix("btime ") })?.split(separator: " ").last
                .flatMap({ Double($0) })
        else { return nil }
        // Fields after the command: state is field 3, starttime field 22.
        let fields = stat[stat.index(after: close)...].split(separator: " ")
        guard fields.count > 19, let ticks = Double(fields[19]) else { return nil }
        let hertz = Double(sysconf(Int32(_SC_CLK_TCK)))
        guard hertz > 0 else { return nil }
        return Date(timeIntervalSince1970: boot + ticks / hertz)
    }()
}

/// What the process measures of itself for a metric report.
enum ProcessMeasurements {
    static func measure() -> [MetricResult] {
        var values: [MetricResult] = []
        var usage = rusage()
        #if canImport(Glibc)
        let who = __rusage_who_t(RUSAGE_SELF.rawValue)
        #else
        let who = RUSAGE_SELF
        #endif
        if getrusage(who, &usage) == 0 {
            let cpu = Double(usage.ru_utime.tv_sec) + Double(usage.ru_utime.tv_usec) / 1e6
                + Double(usage.ru_stime.tv_sec) + Double(usage.ru_stime.tv_usec) / 1e6
            values.append(.cpuTime(CPUTimeMetric(value: Measurement(value: cpu, unit: .seconds))))
            // Linux reports the peak resident set size in kilobytes.
            values.append(.peakMemory(PeakMemoryMetric(value: Measurement(value: Double(usage.ru_maxrss) * 1024, unit: .bytes))))
        }
        if let io = try? String(contentsOfFile: "/proc/self/io", encoding: .utf8),
           let line = io.split(separator: "\n").first(where: { $0.hasPrefix("wchar:") }),
           let written = Double(line.dropFirst("wchar:".count).trimmingCharacters(in: .whitespaces)) {
            values.append(.logicalDiskWrites(LogicalDiskWritesMetric(value: Measurement(value: written, unit: .bytes))))
        }
        let files = FileManager.default
        if let attributes = try? files.attributesOfFileSystem(forPath: NSHomeDirectory()),
           let size = (attributes[.systemSize] as? NSNumber)?.doubleValue,
           let free = (attributes[.systemFreeSize] as? NSNumber)?.doubleValue {
            values.append(.totalDiskSpaceCapacity(TotalDiskSpaceCapacityMetric(
                capacity: Measurement(value: size, unit: .bytes), spaceUsed: Measurement(value: size - free, unit: .bytes))))
        }
        let caches = files.urls(for: .cachesDirectory, in: .userDomainMask)
        let data = files.urls(for: .documentDirectory, in: .userDomainMask)
            + files.urls(for: .applicationSupportDirectory, in: .userDomainMask)
        let cache = caches.reduce((0, 0)) { sum, url in add(sum, tally(url)) }
        let stored = data.reduce((0, 0)) { sum, url in add(sum, tally(url)) }
        let binary = binaries()
        values.append(.totalFileSize(TotalFileSizeMetric(binaryFileSize: Measurement(value: Double(binary.bytes), unit: .bytes),
                                                         cacheFolderSize: Measurement(value: Double(cache.0), unit: .bytes),
                                                         cloneSize: Measurement(value: 0, unit: .bytes),
                                                         dataFileSize: Measurement(value: Double(stored.0), unit: .bytes))))
        values.append(.totalFileCount(TotalFileCountMetric(binaryFileCount: binary.count, dataFileCount: stored.1)))
        return values
    }

    private static func add(_ a: (Int, Int), _ b: (Int, Int)) -> (Int, Int) { (a.0 + b.0, a.1 + b.1) }

    /// The bytes and count of the files under a folder, up to 20,000 files.
    private static func tally(_ folder: URL) -> (Int, Int) {
        guard let enumerator = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey])
        else { return (0, 0) }
        var bytes = 0, count = 0
        while count < 20_000, let url = enumerator.nextObject() as? URL {
            guard let values = try? url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]), values.isRegularFile == true
            else { continue }
            bytes += values.fileSize ?? 0
            count += 1
        }
        return (bytes, count)
    }

    /// The executable and the shared libraries beside it (an Android app's native libraries).
    private static func binaries() -> (bytes: Int, count: Int) {
        guard let executable = Bundle.main.executableURL else { return (0, 0) }
        let folder = executable.deletingLastPathComponent()
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        var bytes = 0, count = 0
        for name in names where name == executable.lastPathComponent || name.hasSuffix(".so") {
            let size = (try? FileManager.default.attributesOfItem(atPath: folder.appendingPathComponent(name).path))?[.size] as? NSNumber
            bytes += size?.intValue ?? 0
            count += 1
        }
        return (bytes, count)
    }
}

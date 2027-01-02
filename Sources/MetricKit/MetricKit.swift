import Foundation
import os

/// Receives the metric and diagnostic reports MXMetricManager delivers. Both methods are optional.
public protocol MXMetricManagerSubscriber: NSObjectProtocol {
    func didReceive(_ payloads: [MXMetricPayload])
    func didReceive(_ payloads: [MXDiagnosticPayload])
}

extension MXMetricManagerSubscriber {
    public func didReceive(_ payloads: [MXMetricPayload]) {}
    public func didReceive(_ payloads: [MXDiagnosticPayload]) {}
}

/// Where apps subscribe to the daily metrics and the diagnostics of earlier processes.
///
/// The payloads are those `MetricManager` delivers (see docs/frameworks/system-frameworks.md, "MetricKit"), in this
/// older shape: subscribers (kept weakly) get each new batch on a background thread, and `pastPayloads` and
/// `pastDiagnosticPayloads` hold those delivered in this process.
open class MXMetricManager: NSObject, @unchecked Sendable {
    private static let sharedManager = MXMetricManager(center: .shared)

    open class var shared: MXMetricManager { sharedManager }

    private let lock = NSLock()
    private var subscribers: [WeakSubscriber] = []
    private let center: MetricReportingCenter
    private var observer: UUID?

    private struct WeakSubscriber {
        weak var value: (any MXMetricManagerSubscriber)?
    }

    public override convenience init() { self.init(center: .shared) }

    init(center: MetricReportingCenter) {
        self.center = center
        super.init()
    }

    deinit {
        if let observer { center.removeObserver(observer) }
    }

    /// The metric payloads delivered in this process.
    open var pastPayloads: [MXMetricPayload] { center.pastMetricReports.map(MXMetricPayload.init(report:)) }

    /// The diagnostic payloads delivered in this process.
    open var pastDiagnosticPayloads: [MXDiagnosticPayload] {
        let reports = center.pastDiagnosticReports
        return reports.isEmpty ? [] : [MXDiagnosticPayload(reports: reports)]
    }

    /// Keeps the subscriber (weakly); it gets each new batch of payloads.
    open func add(_ subscriber: any MXMetricManagerSubscriber) {
        let start: Bool = lock.withLock {
            subscribers.removeAll { $0.value == nil || $0.value === subscriber }
            subscribers.append(WeakSubscriber(value: subscriber))
            return observer == nil
        }
        guard start else { return }
        let token = center.addObserver { [weak self] metrics, diagnostics in self?.deliver(metrics, diagnostics) }
        lock.withLock { observer = token }
    }

    open func remove(_ subscriber: any MXMetricManagerSubscriber) {
        lock.withLock { subscribers.removeAll { $0.value == nil || $0.value === subscriber } }
    }

    /// The subscribers still alive, in the order they were added.
    var currentSubscribers: [any MXMetricManagerSubscriber] {
        lock.withLock { subscribers.compactMap(\.value) }
    }

    private func deliver(_ metrics: [MetricReport], _ diagnostics: [DiagnosticReport]) {
        let targets = currentSubscribers
        guard !targets.isEmpty else { return }
        let metricPayloads = metrics.map(MXMetricPayload.init(report:))
        let diagnosticPayloads = diagnostics.isEmpty ? [] : [MXDiagnosticPayload(reports: diagnostics)]
        for subscriber in targets {
            if !metricPayloads.isEmpty { subscriber.didReceive(metricPayloads) }
            if !diagnosticPayloads.isEmpty { subscriber.didReceive(diagnosticPayloads) }
        }
    }

    /// A log whose signposts MetricKit counts.
    open class func makeLogHandle(category: String) -> OSLog { MetricManager.logHandle(category: category) }

    /// Starts counting a launch task as part of the launch.
    open class func extendLaunchMeasurement(forTaskID taskID: MXLaunchTaskID) throws {
        do { try MetricReportingCenter.shared.beginLaunchTask(taskID.rawValue) } catch { throw MXError(code(error)) }
    }

    /// Stops counting a launch task.
    open class func finishExtendedLaunchMeasurement(forTaskID taskID: MXLaunchTaskID) throws {
        do { try MetricReportingCenter.shared.endLaunchTask(taskID.rawValue) } catch { throw MXError(code(error)) }
    }

    private static func code(_ failure: MetricReportingCenter.LaunchTaskFailure) -> MXError.Code {
        switch failure {
        case .invalidID: return .launchTaskInvalidID
        case .maxCount: return .launchTaskMaxCount
        case .pastDeadline: return .launchTaskPastDeadline
        case .duplicated: return .launchTaskDuplicated
        case .unknown: return .launchTaskUnknown
        }
    }
}

/// The name of a launch task for `MXMetricManager.extendLaunchMeasurement(forTaskID:)`.
public struct MXLaunchTaskID: RawRepresentable, Hashable, Sendable {
    public let rawValue: String

    public init(_ rawValue: String) { self.rawValue = rawValue }
    public init(rawValue: String) { self.rawValue = rawValue }
}

/// The error domain of `MXError`.
public let MXErrorDomain: String = "MXErrorDomain"

/// An error from MetricKit's launch task measurement.
public struct MXError: CustomNSError, Hashable, Error {
    public enum Code: Int, Sendable, Hashable {
        case launchTaskInvalidID = 0
        case launchTaskMaxCount = 1
        case launchTaskPastDeadline = 2
        case launchTaskDuplicated = 3
        case launchTaskUnknown = 4
        case launchTaskInternalFailure = 5

        /// Whether `error` is an `MXError` with this code, for `catch MXError.launchTaskUnknown`.
        public static func ~= (match: Self, error: any Error) -> Bool {
            (error as? MXError)?.code == match
        }
    }

    public let code: Self.Code
    public let userInfo: [String: Any]

    public init(_ code: Self.Code, userInfo: [String: Any] = [:]) {
        self.code = code
        self.userInfo = userInfo
    }

    public static var errorDomain: String { MXErrorDomain }
    public var errorCode: Int { code.rawValue }
    public var errorUserInfo: [String: Any] { userInfo }

    public var localizedDescription: String {
        switch code {
        case .launchTaskInvalidID: return "The launch task ID isn't valid."
        case .launchTaskMaxCount: return "Too many launch tasks were tracked for this launch."
        case .launchTaskPastDeadline: return "The launch task began after the launch was measured."
        case .launchTaskDuplicated: return "The launch task is already being tracked."
        case .launchTaskUnknown: return "The launch task isn't being tracked."
        case .launchTaskInternalFailure: return "The launch task couldn't be tracked."
        }
    }

    public static var launchTaskInvalidID: MXError.Code { .launchTaskInvalidID }
    public static var launchTaskMaxCount: MXError.Code { .launchTaskMaxCount }
    public static var launchTaskPastDeadline: MXError.Code { .launchTaskPastDeadline }
    public static var launchTaskDuplicated: MXError.Code { .launchTaskDuplicated }
    public static var launchTaskUnknown: MXError.Code { .launchTaskUnknown }
    public static var launchTaskInternalFailure: MXError.Code { .launchTaskInternalFailure }

    public static func == (lhs: MXError, rhs: MXError) -> Bool { lhs.code == rhs.code }
    public func hash(into hasher: inout Hasher) { hasher.combine(code) }
}

/// JSON of a dictionary of property-list values, with sorted keys.
func metricJSON(_ object: [String: Any]) -> Data {
    (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])) ?? Data()
}

/// The dictionary a `jsonRepresentation()` describes.
func metricDictionary(_ json: Data) -> [AnyHashable: Any] {
    (try? JSONSerialization.jsonObject(with: json)) as? [AnyHashable: Any] ?? [:]
}

/// Facts about the app and device a payload was recorded on.
open class MXMetaData: NSObject, @unchecked Sendable {
    open internal(set) var applicationBuildVersion: String
    open internal(set) var osVersion: String
    open internal(set) var deviceType: String
    open internal(set) var regionFormat: String
    open internal(set) var platformArchitecture: String
    open internal(set) var bundleIdentifier: String
    open internal(set) var isTestFlightApp: Bool = false
    open internal(set) var lowPowerModeEnabled: Bool = false
    open internal(set) var pid: pid_t = 0

    init(applicationBuildVersion: String = "", osVersion: String = "", deviceType: String = "",
         regionFormat: String = "", platformArchitecture: String = "", bundleIdentifier: String = "", pid: pid_t = 0) {
        self.applicationBuildVersion = applicationBuildVersion
        self.osVersion = osVersion
        self.deviceType = deviceType
        self.regionFormat = regionFormat
        self.platformArchitecture = platformArchitecture
        self.bundleIdentifier = bundleIdentifier
        self.pid = pid
        super.init()
    }

    convenience init(_ environment: MetricReport.Environment?) {
        guard let environment else { self.init(); return }
        self.init(applicationBuildVersion: environment.applicationBuildVersion,
                  osVersion: "\(environment.osVersion.platform) \(environment.osVersion.number) (\(environment.osVersion.buildNumber))",
                  deviceType: environment.deviceType, regionFormat: environment.regionFormat,
                  platformArchitecture: environment.platformArchitecture, bundleIdentifier: environment.bundleIdentifier)
    }

    convenience init(_ environment: DiagnosticReport.Environment) {
        self.init(applicationBuildVersion: environment.applicationBuildVersion,
                  osVersion: "\(environment.osVersion.platform) \(environment.osVersion.number) (\(environment.osVersion.buildNumber))",
                  deviceType: environment.deviceType, regionFormat: environment.regionFormat,
                  platformArchitecture: environment.platformArchitecture, bundleIdentifier: environment.bundleIdentifier,
                  pid: environment.pid ?? 0)
    }

    var dictionary: [String: Any] {
        ["appBuildVersion": applicationBuildVersion, "osVersion": osVersion, "deviceType": deviceType,
         "regionFormat": regionFormat, "platformArchitecture": platformArchitecture, "bundleIdentifier": bundleIdentifier,
         "isTestFlightApp": isTestFlightApp, "lowPowerModeEnabled": lowPowerModeEnabled, "pid": Int(pid)]
    }

    open func jsonRepresentation() -> Data { metricJSON(dictionary) }
    open func dictionaryRepresentation() -> [AnyHashable: Any] { metricDictionary(jsonRepresentation()) }
}

/// A tree of sampled call stacks.
open class MXCallStackTree: NSObject, @unchecked Sendable {
    let json: Data

    init(json: Data = Data("{}".utf8)) {
        self.json = json
        super.init()
    }

    convenience init(_ tree: CallStackTree) {
        guard !tree.callStackThreads.isEmpty, let data = try? JSONEncoder().encode(tree) else { self.init(); return }
        self.init(json: data)
    }

    open func jsonRepresentation() -> Data { json }
}

/// An interval or event marked with a signpost.
open class MXSignpostRecord: NSObject, @unchecked Sendable {
    open internal(set) var subsystem: String
    open internal(set) var category: String
    open internal(set) var name: String
    open internal(set) var beginTimeStamp: Date
    open internal(set) var endTimeStamp: Date?
    open internal(set) var duration: Measurement<UnitDuration>?
    open internal(set) var isInterval: Bool

    init(_ record: SignpostRecord) {
        subsystem = record.subsystem
        category = record.category
        name = record.name
        beginTimeStamp = record.interval.start
        endTimeStamp = record.interval.end
        duration = Measurement(value: record.interval.duration, unit: .seconds)
        isInterval = true
        super.init()
    }

    open func jsonRepresentation() -> Data {
        var object: [String: Any] = ["subsystem": subsystem, "category": category, "name": name,
                                     "beginTimeStamp": ISO8601DateFormatter().string(from: beginTimeStamp),
                                     "isInterval": isInterval]
        if let endTimeStamp { object["endTimeStamp"] = ISO8601DateFormatter().string(from: endTimeStamp) }
        if let duration { object["duration"] = duration.converted(to: .milliseconds).value }
        return metricJSON(object)
    }

    open func dictionaryRepresentation() -> [AnyHashable: Any] { metricDictionary(jsonRepresentation()) }
}

/// What every diagnostic carries.
open class MXDiagnostic: NSObject, @unchecked Sendable {
    open internal(set) var metaData: MXMetaData
    open internal(set) var applicationVersion: String
    open internal(set) var signpostData: [MXSignpostRecord]?

    init(metaData: MXMetaData = MXMetaData(), applicationVersion: String = "") {
        self.metaData = metaData
        self.applicationVersion = applicationVersion
        super.init()
    }

    var dictionary: [String: Any] {
        ["diagnosticMetaData": metaData.dictionary, "version": applicationVersion]
    }

    open func jsonRepresentation() -> Data { metricJSON(dictionary) }
    open func dictionaryRepresentation() -> [AnyHashable: Any] { metricDictionary(jsonRepresentation()) }
}

/// The main thread didn't respond for a while.
open class MXHangDiagnostic: MXDiagnostic, @unchecked Sendable {
    open internal(set) var hangDuration: Measurement<UnitDuration>
    open internal(set) var callStackTree: MXCallStackTree

    init(hangDuration: Measurement<UnitDuration>, callStackTree: MXCallStackTree = MXCallStackTree(),
         metaData: MXMetaData = MXMetaData(), applicationVersion: String = "") {
        self.hangDuration = hangDuration
        self.callStackTree = callStackTree
        super.init(metaData: metaData, applicationVersion: applicationVersion)
    }

    override var dictionary: [String: Any] {
        super.dictionary.merging(["hangDuration": hangDuration.converted(to: .milliseconds).value]) { $1 }
    }
}

/// The uncaught exception that ended a crashed process.
open class MXCrashDiagnosticObjectiveCExceptionReason: NSObject, @unchecked Sendable {
    open internal(set) var composedMessage: String
    open internal(set) var formatString: String
    open internal(set) var arguments: [String]
    open internal(set) var exceptionType: String
    open internal(set) var className: String
    open internal(set) var exceptionName: String

    init(_ reason: CrashDiagnostic.ObjectiveCExceptionReason) {
        composedMessage = reason.composedMessage
        formatString = reason.formatString
        arguments = reason.arguments
        exceptionType = reason.exceptionType
        className = reason.className
        exceptionName = reason.exceptionName
        super.init()
    }

    open func jsonRepresentation() -> Data {
        metricJSON(["composedMessage": composedMessage, "formatString": formatString, "arguments": arguments,
                    "type": exceptionType, "className": className, "exceptionName": exceptionName])
    }

    open func dictionaryRepresentation() -> [AnyHashable: Any] { metricDictionary(jsonRepresentation()) }
}

/// The app crashed.
open class MXCrashDiagnostic: MXDiagnostic, @unchecked Sendable {
    open internal(set) var callStackTree: MXCallStackTree = MXCallStackTree()
    open internal(set) var terminationReason: String?
    open internal(set) var virtualMemoryRegionInfo: String?
    open internal(set) var exceptionType: NSNumber?
    open internal(set) var exceptionCode: NSNumber?
    open internal(set) var signal: NSNumber?
    open internal(set) var exceptionReason: MXCrashDiagnosticObjectiveCExceptionReason?

    override var dictionary: [String: Any] {
        var object = super.dictionary
        object["terminationReason"] = terminationReason
        object["virtualMemoryRegionInfo"] = virtualMemoryRegionInfo
        object["signal"] = signal?.intValue
        object["exceptionType"] = exceptionType?.intValue
        object["exceptionCode"] = exceptionCode?.intValue
        return object
    }
}

/// The app used too much CPU.
open class MXCPUExceptionDiagnostic: MXDiagnostic, @unchecked Sendable {
    open internal(set) var callStackTree: MXCallStackTree = MXCallStackTree()
    open internal(set) var totalCPUTime: Measurement<UnitDuration> = Measurement(value: 0, unit: .seconds)
    open internal(set) var totalSampledTime: Measurement<UnitDuration> = Measurement(value: 0, unit: .seconds)
}

/// The app wrote too much to storage.
open class MXDiskWriteExceptionDiagnostic: MXDiagnostic, @unchecked Sendable {
    open internal(set) var callStackTree: MXCallStackTree = MXCallStackTree()
    open internal(set) var totalWritesCaused: Measurement<UnitInformationStorage> = Measurement(value: 0, unit: .bytes)
}

/// A launch that took too long.
open class MXAppLaunchDiagnostic: MXDiagnostic, @unchecked Sendable {
    open internal(set) var callStackTree: MXCallStackTree = MXCallStackTree()
    open internal(set) var launchDuration: Measurement<UnitDuration> = Measurement(value: 0, unit: .seconds)
}

/// The diagnostics of one reporting period.
open class MXDiagnosticPayload: NSObject, @unchecked Sendable {
    open internal(set) var timeStampBegin: Date
    open internal(set) var timeStampEnd: Date
    open internal(set) var hangDiagnostics: [MXHangDiagnostic]?
    open internal(set) var crashDiagnostics: [MXCrashDiagnostic]?
    open internal(set) var cpuExceptionDiagnostics: [MXCPUExceptionDiagnostic]?
    open internal(set) var diskWriteExceptionDiagnostics: [MXDiskWriteExceptionDiagnostic]?
    open internal(set) var appLaunchDiagnostics: [MXAppLaunchDiagnostic]?

    init(timeStampBegin: Date, timeStampEnd: Date, hangDiagnostics: [MXHangDiagnostic]? = nil,
         crashDiagnostics: [MXCrashDiagnostic]? = nil) {
        self.timeStampBegin = timeStampBegin
        self.timeStampEnd = timeStampEnd
        self.hangDiagnostics = hangDiagnostics
        self.crashDiagnostics = crashDiagnostics
        super.init()
    }

    /// The reports' diagnostics in one payload spanning their times.
    convenience init(reports: [DiagnosticReport]) {
        let begin = reports.map(\.timeRange.start).min() ?? Date()
        let end = reports.map(\.timeRange.end).max() ?? begin
        self.init(timeStampBegin: begin, timeStampEnd: end)
        var hangs: [MXHangDiagnostic] = [], crashes: [MXCrashDiagnostic] = []
        var cpu: [MXCPUExceptionDiagnostic] = [], disk: [MXDiskWriteExceptionDiagnostic] = []
        var launches: [MXAppLaunchDiagnostic] = []
        for report in reports {
            let meta = MXMetaData(report.environment)
            let version = report.environment.applicationVersion
            switch report.result {
            case .hang(let hang):
                hangs.append(MXHangDiagnostic(hangDuration: hang.hangDuration, callStackTree: MXCallStackTree(hang.callStackTree),
                                              metaData: meta, applicationVersion: version))
            case .crash(let crash):
                let diagnostic = MXCrashDiagnostic(metaData: meta, applicationVersion: version)
                diagnostic.callStackTree = MXCallStackTree(crash.callStackTree)
                diagnostic.terminationReason = crash.terminationReason?.rawValue
                diagnostic.virtualMemoryRegionInfo = crash.virtualMemoryRegionInfo
                diagnostic.signal = crash.signal.map { NSNumber(value: $0) }
                diagnostic.exceptionType = crash.exceptionType.map { NSNumber(value: $0) }
                diagnostic.exceptionCode = crash.exceptionCode.map { NSNumber(value: $0) }
                diagnostic.exceptionReason = crash.exceptionReason.map(MXCrashDiagnosticObjectiveCExceptionReason.init)
                crashes.append(diagnostic)
            case .cpuException(let exception):
                let diagnostic = MXCPUExceptionDiagnostic(metaData: meta, applicationVersion: version)
                diagnostic.callStackTree = MXCallStackTree(exception.callStackTree)
                diagnostic.totalCPUTime = exception.totalCPUTime
                diagnostic.totalSampledTime = exception.totalSampledTime
                cpu.append(diagnostic)
            case .diskWriteException(let exception):
                let diagnostic = MXDiskWriteExceptionDiagnostic(metaData: meta, applicationVersion: version)
                diagnostic.callStackTree = MXCallStackTree(exception.callStackTree)
                diagnostic.totalWritesCaused = exception.totalBytesWritten
                disk.append(diagnostic)
            case .appLaunch(let launch):
                let diagnostic = MXAppLaunchDiagnostic(metaData: meta, applicationVersion: version)
                diagnostic.callStackTree = MXCallStackTree(launch.callStackTree)
                diagnostic.launchDuration = launch.launchDuration
                launches.append(diagnostic)
            case .memoryException:
                break
            }
        }
        hangDiagnostics = hangs.isEmpty ? nil : hangs
        crashDiagnostics = crashes.isEmpty ? nil : crashes
        cpuExceptionDiagnostics = cpu.isEmpty ? nil : cpu
        diskWriteExceptionDiagnostics = disk.isEmpty ? nil : disk
        appLaunchDiagnostics = launches.isEmpty ? nil : launches
    }

    open func jsonRepresentation() -> Data {
        let formatter = ISO8601DateFormatter()
        var object: [String: Any] = [
            "timeStampBegin": formatter.string(from: timeStampBegin),
            "timeStampEnd": formatter.string(from: timeStampEnd),
        ]
        if let hangDiagnostics { object["hangDiagnostics"] = hangDiagnostics.map(\.dictionary) }
        if let crashDiagnostics { object["crashDiagnostics"] = crashDiagnostics.map(\.dictionary) }
        if let cpuExceptionDiagnostics { object["cpuExceptionDiagnostics"] = cpuExceptionDiagnostics.map(\.dictionary) }
        if let diskWriteExceptionDiagnostics {
            object["diskWriteExceptionDiagnostics"] = diskWriteExceptionDiagnostics.map(\.dictionary)
        }
        if let appLaunchDiagnostics { object["appLaunchDiagnostics"] = appLaunchDiagnostics.map(\.dictionary) }
        return metricJSON(object)
    }

    open func dictionaryRepresentation() -> [AnyHashable: Any] { metricDictionary(jsonRepresentation()) }
}

/// The metrics of one reporting period.
open class MXMetricPayload: NSObject, @unchecked Sendable {
    open internal(set) var timeStampBegin: Date
    open internal(set) var timeStampEnd: Date
    open internal(set) var latestApplicationVersion: String
    open internal(set) var includesMultipleApplicationVersions: Bool = false
    open internal(set) var metaData: MXMetaData?
    open internal(set) var cpuMetrics: MXCPUMetric?
    open internal(set) var gpuMetrics: MXGPUMetric?
    open internal(set) var cellularConditionMetrics: MXCellularConditionMetric?
    open internal(set) var applicationTimeMetrics: MXAppRunTimeMetric?
    open internal(set) var locationActivityMetrics: MXLocationActivityMetric?
    open internal(set) var networkTransferMetrics: MXNetworkTransferMetric?
    open internal(set) var applicationLaunchMetrics: MXAppLaunchMetric?
    open internal(set) var applicationResponsivenessMetrics: MXAppResponsivenessMetric?
    open internal(set) var diskIOMetrics: MXDiskIOMetric?
    open internal(set) var memoryMetrics: MXMemoryMetric?
    open internal(set) var displayMetrics: MXDisplayMetric?
    open internal(set) var animationMetrics: MXAnimationMetric?
    open internal(set) var applicationExitMetrics: MXAppExitMetric?
    open internal(set) var diskSpaceUsageMetrics: MXDiskSpaceUsageMetric?
    open internal(set) var signpostMetrics: [MXSignpostMetric]?

    init(timeStampBegin: Date, timeStampEnd: Date, latestApplicationVersion: String = "") {
        self.timeStampBegin = timeStampBegin
        self.timeStampEnd = timeStampEnd
        self.latestApplicationVersion = latestApplicationVersion
        super.init()
    }

    /// A `MetricReport`'s whole-period values in the older classes.
    convenience init(report: MetricReport) {
        self.init(timeStampBegin: report.timeRange.start, timeStampEnd: report.timeRange.end,
                  latestApplicationVersion: report.environment?.latestApplicationVersion ?? "")
        metaData = MXMetaData(report.environment)
        includesMultipleApplicationVersions = report.environment?.includesMultipleApplicationVersions ?? false
        var size: TotalFileSizeMetric?, count: TotalFileCountMetric?, capacity: TotalDiskSpaceCapacityMetric?
        for value in report.intervalEntries.fullDayEntry.values {
            switch value {
            case .cpuTime(let metric): cpuMetrics = MXCPUMetric(cpuTime: metric.value)
            case .peakMemory(let metric): memoryMetrics = MXMemoryMetric(peak: metric.value)
            case .logicalDiskWrites(let metric): diskIOMetrics = MXDiskIOMetric(writes: metric.value)
            case .totalFileSize(let metric): size = metric
            case .totalFileCount(let metric): count = metric
            case .totalDiskSpaceCapacity(let metric): capacity = metric
            case .foregroundTermination(let metric):
                let exits = applicationExitMetrics ?? MXAppExitMetric()
                exits.foregroundExitData = MXForegroundExitData(metric)
                applicationExitMetrics = exits
            case .backgroundTermination(let metric):
                let exits = applicationExitMetrics ?? MXAppExitMetric()
                exits.backgroundExitData = MXBackgroundExitData(metric)
                applicationExitMetrics = exits
            case .extendedLaunch(let metric):
                let launch = MXAppLaunchMetric()
                launch.histogrammedExtendedLaunch = MXHistogram(metric.histogram)
                applicationLaunchMetrics = launch
            default: break
            }
        }
        if size != nil || count != nil || capacity != nil {
            diskSpaceUsageMetrics = MXDiskSpaceUsageMetric(size: size, count: count, capacity: capacity)
        }
    }

    open func jsonRepresentation() -> Data {
        let formatter = ISO8601DateFormatter()
        var object: [String: Any] = [
            "timeStampBegin": formatter.string(from: timeStampBegin),
            "timeStampEnd": formatter.string(from: timeStampEnd),
            "latestApplicationVersion": latestApplicationVersion,
        ]
        if includesMultipleApplicationVersions { object["includesMultipleApplicationVersions"] = true }
        if let metaData { object["metaData"] = metaData.dictionary }
        let metrics: [(String, MXMetric?)] = [
            ("cpuMetrics", cpuMetrics), ("gpuMetrics", gpuMetrics), ("cellularConditionMetrics", cellularConditionMetrics),
            ("applicationTimeMetrics", applicationTimeMetrics), ("locationActivityMetrics", locationActivityMetrics),
            ("networkTransferMetrics", networkTransferMetrics), ("applicationLaunchMetrics", applicationLaunchMetrics),
            ("applicationResponsivenessMetrics", applicationResponsivenessMetrics), ("diskIOMetrics", diskIOMetrics),
            ("memoryMetrics", memoryMetrics), ("displayMetrics", displayMetrics), ("animationMetrics", animationMetrics),
            ("applicationExitMetrics", applicationExitMetrics), ("diskSpaceUsageMetrics", diskSpaceUsageMetrics),
        ]
        for (key, metric) in metrics { if let metric { object[key] = metric.dictionary } }
        if let signpostMetrics { object["signpostMetrics"] = signpostMetrics.map(\.dictionary) }
        return metricJSON(object)
    }

    open func dictionaryRepresentation() -> [AnyHashable: Any] { metricDictionary(jsonRepresentation()) }
}

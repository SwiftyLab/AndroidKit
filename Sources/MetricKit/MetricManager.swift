import Foundation
import os

/// Delivers the app's metric and diagnostic reports as asynchronous sequences, and measures launch tasks.
///
/// On Android the reports come from what the app can measure of itself and from the exit records Android keeps
/// (see docs/frameworks/system-frameworks.md, "MetricKit"): a metric report once a day, the first right away, and a
/// diagnostic report for each crash or ANR of an earlier process.
public final class MetricManager: Sendable {
    private let domains: Set<StateReportingDomain>
    let center: MetricReportingCenter

    /// The state domains reports break their metrics down by.
    public final var enabledStateReportingDomains: Set<StateReportingDomain> { domains }

    public convenience init() {
        self.init(enabledStateReportingDomains: [])
    }

    public init(enabledStateReportingDomains: Set<StateReportingDomain>) {
        domains = enabledStateReportingDomains
        center = .shared
    }

    init(enabledStateReportingDomains: Set<StateReportingDomain>, center: MetricReportingCenter) {
        domains = enabledStateReportingDomains
        self.center = center
    }

    /// The metric reports delivered in this process so far, then each new one.
    public final var metricReports: some AsyncSequence<MetricReport, Never> { center.metricStream() }

    /// The diagnostic reports delivered in this process so far, then each new one.
    public final var diagnosticReports: some AsyncSequence<DiagnosticReport, Never> { center.diagnosticStream() }

    /// A log whose signposts MetricKit counts.
    public static func logHandle(category: String) -> OSLog {
        OSLog(subsystem: "MetricKit", category: category)
    }

    /// Why a launch task couldn't be tracked. The task still runs.
    public struct LaunchTaskError: Error, Sendable {
        public enum Reason: Int, Sendable, Hashable {
            public typealias RawValue = Int
            case invalidID, maxCountExceeded, pastDeadline, duplicateTask, taskUnknown, internalFailure
        }

        public let reason: MetricManager.LaunchTaskError.Reason
        public let taskID: LaunchTaskID

        public var localizedDescription: String {
            switch reason {
            case .invalidID: return "The launch task ID \"\(taskID)\" isn't valid."
            case .maxCountExceeded: return "Too many launch tasks were tracked for this launch."
            case .pastDeadline: return "The launch task \"\(taskID)\" began after the launch was measured."
            case .duplicateTask: return "The launch task \"\(taskID)\" is already being tracked."
            case .taskUnknown: return "The launch task \"\(taskID)\" isn't being tracked."
            case .internalFailure: return "The launch task \"\(taskID)\" couldn't be tracked."
            }
        }
    }

    /// Runs `operation`, counting the time it takes as part of the launch.
    @MainActor
    public final func trackLaunchTask<Result, Failure>(id: LaunchTaskID,
                                                       onTrackingError: ((MetricManager.LaunchTaskError) -> Void)? = nil,
                                                       _ operation: () async throws(Failure) -> Result) async throws(Failure) -> Result
        where Failure: Error {
        let tracked = begin(id, onTrackingError)
        defer { if tracked { end(id, onTrackingError) } }
        return try await operation()
    }

    /// Runs `operation`, counting the time it takes as part of the launch.
    @MainActor
    public final func trackLaunchTask<Result, Failure>(id: LaunchTaskID,
                                                       onTrackingError: ((MetricManager.LaunchTaskError) -> Void)? = nil,
                                                       _ operation: () throws(Failure) -> Result) throws(Failure) -> Result
        where Failure: Error {
        let tracked = begin(id, onTrackingError)
        defer { if tracked { end(id, onTrackingError) } }
        return try operation()
    }

    private func begin(_ id: LaunchTaskID, _ onError: ((LaunchTaskError) -> Void)?) -> Bool {
        do {
            try center.beginLaunchTask(id.rawValue)
            return true
        } catch {
            onError?(LaunchTaskError(reason: Self.reason(error), taskID: id))
            return false
        }
    }

    private func end(_ id: LaunchTaskID, _ onError: ((LaunchTaskError) -> Void)?) {
        do {
            try center.endLaunchTask(id.rawValue)
        } catch {
            onError?(LaunchTaskError(reason: Self.reason(error), taskID: id))
        }
    }

    static func reason(_ failure: MetricReportingCenter.LaunchTaskFailure) -> LaunchTaskError.Reason {
        switch failure {
        case .invalidID: return .invalidID
        case .maxCount: return .maxCountExceeded
        case .pastDeadline: return .pastDeadline
        case .duplicated: return .duplicateTask
        case .unknown: return .taskUnknown
        }
    }
}

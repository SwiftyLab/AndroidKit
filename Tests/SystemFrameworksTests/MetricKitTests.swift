// lint-allow: description: a signpost identifier's description is its raw value.
import Foundation
@testable import MetricKit
import Testing
import UIKitPlatform

/// A subscriber that implements only the diagnostics method, as apps do.
final class HangSubscriber: NSObject, MXMetricManagerSubscriber, @unchecked Sendable {
    private let lock = NSLock()
    private var diagnostics: [MXDiagnosticPayload] = []
    var received: [MXDiagnosticPayload] { lock.withLock { diagnostics } }
    func didReceive(_ payloads: [MXDiagnosticPayload]) { lock.withLock { diagnostics += payloads } }
}

/// A clock a test moves.
final class TestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Date
    init(_ value: Date) { self.value = value }
    var now: Date { lock.withLock { value } }
    func advance(by seconds: TimeInterval) { lock.withLock { value.addTimeInterval(seconds) } }
}

/// A center on its own user defaults and exit records, with a clock the test moves.
private func makeCenter(exits: [AppExitRecord], clock: TestClock, launchDeadline: TimeInterval = 3600)
    -> (MetricReportingCenter, UserDefaults) {
    let defaults = UserDefaults(suiteName: "MetricKitTests.\(UUID().uuidString)")!
    let center = MetricReportingCenter(defaults: defaults, exitRecords: { exits }, now: { clock.now },
                                       measuresProcess: true, launchDeadline: launchDeadline)
    return (center, defaults)
}

private let base = Date(timeIntervalSince1970: 1_800_000_000)

private let sampleExits = [
    AppExitRecord(timestamp: base.addingTimeInterval(-3600), reason: .crashNative, status: 11, importance: 100,
                  description: "crash", pid: 41),
    AppExitRecord(timestamp: base.addingTimeInterval(-1800), reason: .crash, importance: 100,
                  description: "java.lang.IllegalStateException", pid: 42),
    AppExitRecord(timestamp: base.addingTimeInterval(-900), reason: .anr, importance: 100, pid: 43),
    AppExitRecord(timestamp: base.addingTimeInterval(-600), reason: .lowMemory, importance: 400, pid: 44),
    AppExitRecord(timestamp: base.addingTimeInterval(-300), reason: .userRequested, importance: 100, pid: 45),
]

@Suite struct MetricKitTests {
    @Test func valueTypes() throws {
        let histogram = Histogram<UnitDuration>(durations: [0.05, 0.08, 0.25], width: 0.1)
        #expect(histogram.buckets.map(\.count) == [2, 1])
        #expect(histogram.buckets[1].lowerBound.converted(to: .milliseconds).value.rounded() == 200)

        let id: LaunchTaskID = "loadCatalog"
        #expect(id.rawValue == "loadCatalog" && id.description == "loadCatalog")
        let domain: StateReportingDomain = "screen"
        struct Key: CodingKey {
            var stringValue: String
            var intValue: Int? { nil }
            init(stringValue: String) { self.stringValue = stringValue }
            init?(intValue: Int) { nil }
        }
        #expect(domain.codingKey.stringValue == "screen" && StateReportingDomain(codingKey: Key(stringValue: "screen")) == domain)
        #expect(MetricResult.cpuTime(CPUTimeMetric(value: Measurement(value: 1, unit: .seconds))).metricGroup == .cpu)
        #expect(MetricResult.foregroundTermination(MetricReportingCenter.foregroundTerminations([])).metricGroup == .appTermination)
        #expect(HitchTimeRatio.baseUnit() === HitchTimeRatio.baseUnit())
        #expect(Measurement(value: 3, unit: SignalBars.baseUnit()).value == 3)

        let leaf = CallStackFrame(address: 2, binaryUUID: UUID(uuidString: "00000000-0000-0000-0000-000000000001"))
        let root = CallStackFrame(address: 1, subFrames: [leaf])
        let tree = CallStackTree(binaryInfo: [leaf.binaryUUID!: .init(name: "libapp.so", uuid: leaf.binaryUUID!)],
                                 callStackThreads: [CallStackThread(rootFrames: [root], threadAttributed: true)])
        var addresses: [UInt64] = []
        tree.forEachFrame { addresses.append($0.address ?? 0) }
        #expect(addresses == [1, 2])
        #expect(leaf.binaryName(from: tree) == "libapp.so" && root.binaryName(from: tree) == nil)
    }

    @Test func reportsEncodeInBothFormats() throws {
        let state = MetricManager.ReportedState(domain: "screen", duration: Measurement(value: 60, unit: .seconds), label: "home")
        let values: [MetricResult] = [.peakMemory(PeakMemoryMetric(value: Measurement(value: 1024, unit: .bytes)))]
        let report = MetricReport(environment: nil,
                                  intervalEntries: [.init(duration: Measurement(value: 60, unit: .seconds), states: [state], values: values)],
                                  stateEntries: [.init(state: state, values: values)],
                                  timeRange: DateInterval(start: base, duration: 60))
        let plain = try JSONDecoder().decode(MetricReport.self, from: JSONEncoder().encode(report))
        #expect(plain == report)
        let encoder = JSONEncoder()
        encoder.userInfo[MetricReport.encodingFormatKey] = MetricReport.EncodingFormat.byStateReportingDomain
        let keyed = try encoder.encode(report)
        let object = try JSONSerialization.jsonObject(with: keyed) as? [String: Any]
        #expect(object?["stateEntries"] is [String: Any])
        #expect(try JSONDecoder().decode(MetricReport.self, from: keyed) == report)
        #expect(report.stateEntries.byStateReportingDomain["screen"]?.count == 1)
        #expect(report.intervalEntries.byStateReportingDomain["screen"] == [state])
        #expect(report.intervalEntries.fullDayEntry.values == values)
    }

    @Test func exitRecordsBecomeDiagnosticsOnce() async throws {
        let clock = TestClock(base)
        let (center, defaults) = makeCenter(exits: sampleExits, clock: clock)
        await center.refresh()
        let reports = center.pastDiagnosticReports
        #expect(reports.count == 3)
        guard reports.count == 3, case .crash(let native) = reports[0].result, case .crash(let java) = reports[1].result,
              case .hang(let hang) = reports[2].result else {
            Issue.record("unexpected results \(reports.map(\.result))")
            return
        }
        #expect(native.signal == 11 && native.terminationCategory == .badAccess)
        #expect(java.signal == nil && java.terminationReason?.rawValue == "java.lang.IllegalStateException")
        #expect(hang.hangDuration.converted(to: .seconds).value == 5)
        #expect(reports[0].environment.pid == 41)
        #expect(reports[0].timeRange.start == base.addingTimeInterval(-3600))

        // The same records aren't reported again, by this center or the next process's.
        await center.refresh()
        #expect(center.pastDiagnosticReports.count == 3)
        let again = MetricReportingCenter(defaults: defaults, exitRecords: { sampleExits }, now: { clock.now })
        await again.refresh()
        #expect(again.pastDiagnosticReports.isEmpty)
    }

    @Test func dailyMetricReports() async throws {
        let clock = TestClock(base)
        let (center, _) = makeCenter(exits: sampleExits, clock: clock)
        await center.refresh()
        let first = try #require(center.pastMetricReports.first)
        #expect(first.timeRange == DateInterval(start: base.addingTimeInterval(-86_400), end: base))
        var foreground: ForegroundTerminationMetric?, background: BackgroundTerminationMetric?
        var cpu: CPUTimeMetric?, memory: PeakMemoryMetric?
        for value in first.intervalEntries.fullDayEntry.values {
            switch value {
            case .foregroundTermination(let metric): foreground = metric
            case .backgroundTermination(let metric): background = metric
            case .cpuTime(let metric): cpu = metric
            case .peakMemory(let metric): memory = metric
            default: break
            }
        }
        #expect(foreground?.badAccessTerminationCount == 1)
        #expect(foreground?.abnormalTerminationCount == 1)
        #expect(foreground?.watchdogTerminationCount == 1)
        #expect(foreground?.normalTerminationCount == 1)
        #expect(background?.systemPressureTerminationCount == 1)
        #expect((cpu?.value.value ?? 0) > 0)
        #expect((memory?.value.value ?? 0) > 0)

        // Nothing new within the day; the next report starts where the last ended.
        clock.advance(by: 3600)
        await center.refresh()
        #expect(center.pastMetricReports.count == 1)
        clock.advance(by: 86_400)
        await center.refresh()
        #expect(center.pastMetricReports.count == 2)
        #expect(center.pastMetricReports.last?.timeRange.start == base)
    }

    @Test func managerSequencesDeliverPastAndNewReports() async throws {
        let clock = TestClock(base)
        let (center, _) = makeCenter(exits: sampleExits, clock: clock)
        let manager = MetricManager(enabledStateReportingDomains: ["screen"], center: center)
        #expect(manager.enabledStateReportingDomains == ["screen"])
        var diagnostics: [DiagnosticReport] = []
        for await report in manager.diagnosticReports {
            diagnostics.append(report)
            if diagnostics.count == 3 { break }
        }
        #expect(diagnostics.count == 3)
        var metrics: [MetricReport] = []
        for await report in manager.metricReports {
            metrics.append(report)
            break
        }
        #expect(metrics.first?.timeRange.end == base)
    }

    @Test func olderAPIGetsTheSamePayloads() async throws {
        let clock = TestClock(base)
        let (center, _) = makeCenter(exits: sampleExits, clock: clock)
        let manager = MXMetricManager(center: center)
        var subscriber: HangSubscriber? = HangSubscriber()
        manager.add(subscriber!)
        manager.add(subscriber!)
        #expect(manager.currentSubscribers.count == 1)
        await center.refresh()
        for _ in 0..<100 where subscriber?.received.isEmpty == true { try await Task.sleep(nanoseconds: 10_000_000) }
        let payload = try #require(subscriber?.received.first)
        #expect(payload.crashDiagnostics?.count == 2)
        #expect(payload.crashDiagnostics?.first?.signal == 11)
        #expect(payload.hangDiagnostics?.first?.hangDuration.converted(to: .milliseconds).value == 5000)
        #expect(payload.dictionaryRepresentation()["crashDiagnostics"] != nil)

        let metrics = try #require(manager.pastPayloads.first)
        #expect(metrics.applicationExitMetrics?.foregroundExitData.cumulativeBadAccessExitCount == 1)
        #expect(metrics.applicationExitMetrics?.backgroundExitData.cumulativeMemoryPressureExitCount == 1)
        #expect((metrics.cpuMetrics?.cumulativeCPUTime.value ?? 0) > 0)
        #expect(metrics.diskSpaceUsageMetrics != nil)
        #expect(metrics.timeStampEnd == base)
        #expect(manager.pastDiagnosticPayloads.first?.hangDiagnostics?.count == 1)

        subscriber = nil
        #expect(manager.currentSubscribers.isEmpty)
        let other = HangSubscriber()
        manager.add(other)
        manager.remove(other)
        #expect(manager.currentSubscribers.isEmpty)
    }

    @MainActor @Test func launchTasks() async throws {
        let clock = TestClock(base)
        let (center, _) = makeCenter(exits: [], clock: clock)
        let manager = MetricManager(enabledStateReportingDomains: [], center: center)
        var errors: [MetricManager.LaunchTaskError.Reason] = []
        let value = manager.trackLaunchTask(id: "load", onTrackingError: { errors.append($0.reason) }) {
            manager.trackLaunchTask(id: "load", onTrackingError: { errors.append($0.reason) }) { 1 } + 1
        }
        #expect(value == 2)
        #expect(errors == [.duplicateTask])
        // The launch ended with its last task, so a later one is past the deadline (it still runs).
        let awaited = await manager.trackLaunchTask(id: "later", onTrackingError: { errors.append($0.reason) }) { () async in 3 }
        #expect(awaited == 3 && errors == [.duplicateTask, .pastDeadline])
        await center.refresh()
        let report = try #require(center.pastMetricReports.first)
        #expect(report.intervalEntries.fullDayEntry.values.contains { if case .extendedLaunch = $0 { true } else { false } })

        #expect(throws: MXError.self) { try MXMetricManager.finishExtendedLaunchMeasurement(forTaskID: MXLaunchTaskID("never")) }
        do {
            try MXMetricManager.finishExtendedLaunchMeasurement(forTaskID: MXLaunchTaskID(rawValue: "never"))
        } catch MXError.launchTaskUnknown {
            // Matched through `MXError.Code.~=`.
        } catch {
            Issue.record("unexpected \(error)")
        }
        #expect(MXError(.launchTaskMaxCount).errorCode == 1 && MXError.errorDomain == MXErrorDomain)
    }

    @Test func payloadShapes() throws {
        let hang = MXHangDiagnostic(hangDuration: Measurement(value: 1.5, unit: .seconds),
                                    metaData: MXMetaData(applicationBuildVersion: "42", osVersion: "Android 15"),
                                    applicationVersion: "1.0")
        let payload = MXDiagnosticPayload(timeStampBegin: Date(timeIntervalSince1970: 0), timeStampEnd: Date(timeIntervalSince1970: 60),
                                          hangDiagnostics: [hang])
        let diagnostic = try #require((payload.hangDiagnostics ?? []).first)
        #expect(diagnostic.hangDuration.converted(to: .milliseconds).value == 1500)
        #expect(diagnostic.metaData.applicationBuildVersion == "42")
        #expect(diagnostic.callStackTree.jsonRepresentation() == Data("{}".utf8))
        #expect(payload.dictionaryRepresentation()["timeStampEnd"] as? String == "1970-01-01T00:01:00Z")
        #expect(MXUnitSignalBars.bars.symbol == "bars" && MXUnitAveragePixelLuminance.apl.symbol == "apl")
        let histogram = MXHistogram(Histogram<UnitDuration>(durations: [0.5], width: 1))
        #expect(histogram.totalBucketCount == 1)
        #expect((histogram.bucketEnumerator.nextObject() as? MXHistogramBucket<UnitDuration>)?.bucketCount == 1)
    }
}

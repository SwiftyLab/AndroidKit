import Foundation
import Testing
@testable import MetricKit

@Suite struct MetricExportJourneyTests {
    private let epoch = Date(timeIntervalSince1970: 1_700_000_000)

    private final class PanelBrightness: MXUnitAveragePixelLuminance, @unchecked Sendable {}
    private final class Reception: MXUnitSignalBars, @unchecked Sendable {}

    @Test func customMetricUnitsRetainTheirTypeAndScaleWhenConvertedToBaseUnits() {
        let dim = PanelBrightness(symbol: "dim", converter: UnitConverterLinear(coefficient: 0.5))
        let signal = Reception(symbol: "pair", converter: UnitConverterLinear(coefficient: 2))
        let brightness = Measurement(value: 40, unit: dim).converted(to: PanelBrightness.baseUnit())
        let bars = Measurement(value: 2, unit: signal).converted(to: Reception.baseUnit())
        #expect(brightness.unit.symbol == "apl" && brightness.value == 20)
        #expect(bars.unit.symbol == "bars" && bars.value == 4)
    }

    @Test func metricsOnlySubscriberIgnoresInterleavedDiagnostics() {
        final class DailySubscriber: NSObject, MXMetricManagerSubscriber {
            var starts: [Date] = []
            func didReceive(_ payloads: [MXMetricPayload]) { starts += payloads.map(\.timeStampBegin) }
        }
        let subscriber = DailySubscriber()
        let next = epoch.addingTimeInterval(60)
        let end = next.addingTimeInterval(60)
        subscriber.didReceive([MXMetricPayload(timeStampBegin: epoch, timeStampEnd: next)])
        subscriber.didReceive([MXDiagnosticPayload(timeStampBegin: epoch, timeStampEnd: end)])
        subscriber.didReceive([MXMetricPayload(timeStampBegin: next, timeStampEnd: end)])
        #expect(subscriber.starts == [epoch, next])
    }

    @Test func dailyValuesRoundTripThroughTheLegacyPayload() throws {
        let domain = StateReportingDomain(extendedGraphemeClusterLiteral: "A")
        #expect(domain == StateReportingDomain(unicodeScalarLiteral: "A"))
        #expect(domain.rawValue == "A")
        let interval = DateInterval(start: epoch, duration: 60)
        let duration = Measurement(value: interval.duration, unit: UnitDuration.seconds)
        let state = MetricManager.ReportedState(domain: domain.rawValue, duration: duration, label: "preview")
        let values: [MetricResult] = [
            .cpuTime(CPUTimeMetric(value: Measurement(value: 2, unit: .seconds))),
            .peakMemory(PeakMemoryMetric(value: Measurement(value: 4096, unit: .bytes)))
        ]
        let report = MetricReport(environment: nil,
                                  intervalEntries: [.init(duration: duration, states: [state], values: values)],
                                  stateEntries: [.init(state: state, values: values)], timeRange: interval)
        let restored = try JSONDecoder().decode(MetricReport.self, from: JSONEncoder().encode(report))
        let payload = MXMetricPayload(report: restored)
        let object = payload.dictionaryRepresentation()
        #expect(object["timeStampBegin"] as? String == ISO8601DateFormatter().string(from: interval.start))
        #expect(object["timeStampEnd"] as? String == ISO8601DateFormatter().string(from: interval.end))
        let cpu = try #require(payload.cpuMetrics)
        #expect(cpu.cumulativeCPUTime.converted(to: .seconds).value == 2)
        let encodedCPU = try #require(object["cpuMetrics"] as? [String: String])
        #expect(encodedCPU["cumulativeCPUTime"] == cpu.dictionaryRepresentation()["cumulativeCPUTime"] as? String)
        #expect(object["memoryMetrics"] != nil)
        let data = try JSONSerialization.jsonObject(with: payload.jsonRepresentation()) as? [String: Any]
        let decodedCPU = try #require(data?["cpuMetrics"] as? [String: String])
        #expect(decodedCPU == encodedCPU)
        #expect(try JSONSerialization.jsonObject(with: cpu.jsonRepresentation()) as? [String: String] == encodedCPU)
        #expect(MXUnitAveragePixelLuminance.baseUnit().symbol == AveragePixelLuminance.baseUnit().symbol)
        #expect(MXUnitSignalBars.baseUnit().symbol == SignalBars.baseUnit().symbol)
    }

    @Test func signpostIntervalsUseMillisecondsAndDiagnosticsKeepMetadata() throws {
        let record = SignpostRecord(category: "layout", interval: DateInterval(start: epoch, duration: 0.125),
                                    name: "prepare", subsystem: "sample")
        let signpost = MXSignpostRecord(record)
        let dictionary = signpost.dictionaryRepresentation()
        #expect(dictionary["duration"] as? Double == 125)
        #expect(dictionary["name"] as? String == "prepare")
        #expect(dictionary["isInterval"] as? Bool == true)
        let metadata = MXMetaData(applicationBuildVersion: "42", osVersion: "14", deviceType: "sample")
        let diagnostic = MXDiagnostic(metaData: metadata, applicationVersion: "2.0")
        let snapshot = diagnostic.dictionaryRepresentation()
        #expect(snapshot["version"] as? String == "2.0")
        let details = try #require(snapshot["diagnosticMetaData"] as? [String: Any])
        #expect(details["appBuildVersion"] as? String == "42")
        #expect(details["deviceType"] as? String == metadata.dictionaryRepresentation()["deviceType"] as? String)
        let reason = CrashDiagnostic.ObjectiveCExceptionReason(arguments: ["7"], className: "Grid", composedMessage: "Row 7",
                                                               exceptionName: "RowError", exceptionType: "Bounds", formatString: "Row %d")
        let exported = MXCrashDiagnosticObjectiveCExceptionReason(reason).dictionaryRepresentation()
        #expect(exported["className"] as? String == reason.className)
        #expect(exported["arguments"] as? [String] == reason.arguments)
        #expect(exported["composedMessage"] as? String == reason.composedMessage)
    }

    @MainActor @Test func invalidLaunchTrackingPreservesTheOperationAndReportsItsError() throws {
        #expect(MXMetricManager.shared === MXMetricManager.shared)
        #expect(MXMetricManager() !== MXMetricManager.shared)
        #expect(MXMetricManager.makeLogHandle(category: "launch").signpostsEnabled)
        #expect(MetricManager.logHandle(category: "launch").signpostsEnabled)
        let task = LaunchTaskID(rawValue: "")
        #expect(LaunchTaskID(extendedGraphemeClusterLiteral: "X") == LaunchTaskID(unicodeScalarLiteral: "X"))
        let manager = MetricManager()
        var trackingError: MetricManager.LaunchTaskError?
        let result = manager.trackLaunchTask(id: task, onTrackingError: { trackingError = $0 }) { 17 }
        #expect(result == 17)
        #expect(trackingError?.reason == .invalidID)
        #expect(trackingError?.localizedDescription.contains("valid") == true)
        do {
            try MXMetricManager.extendLaunchMeasurement(forTaskID: MXLaunchTaskID(task.rawValue))
            Issue.record("An empty task identifier should fail validation")
        } catch let error as MXError {
            #expect(error.code == MXError.launchTaskInvalidID)
        }
        let codes = [MXError.launchTaskInvalidID, MXError.launchTaskMaxCount, MXError.launchTaskPastDeadline,
                     MXError.launchTaskDuplicated, MXError.launchTaskUnknown, MXError.launchTaskInternalFailure]
        let errors = codes.map { MXError($0, userInfo: ["task": "test"]) }
        #expect(Set(errors + errors).count == codes.count)
        #expect(Set(errors.map(\.localizedDescription)).count == codes.count)
        for error in errors {
            #expect((error as NSError).domain == MXErrorDomain)
            #expect(error.errorUserInfo["task"] as? String == "test")
        }
    }
}

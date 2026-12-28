import Foundation
@testable import MetricKit
import Testing
import UIKitPlatform

@Suite struct DiagnosticTransportRecoveryTests {
    @Test func rejectedMeasurementsDoNotPoisonTheNextExport() {
        let invalid = metricJSON(["seconds": Double.nan])
        #expect(invalid.isEmpty)
        #expect(metricDictionary(invalid).isEmpty)
        #expect(metricDictionary(Data("[1,2]".utf8)).isEmpty)
        let next = metricDictionary(metricJSON(["seconds": 2]))
        #expect(next["seconds"] as? Int == 2)
    }

    @Test func stateDomainKeysAreStringsEvenWhenTheyLookLikeNumbers() throws {
        let key = StateReportingDomain(rawValue: "17")
        let codingKey = key.codingKey
        #expect(codingKey.intValue == nil)
        let numeric = type(of: codingKey).init(intValue: 17)
        #expect(numeric == nil)
        let encoded = try JSONEncoder().encode([key: 3])
        let restored = try JSONDecoder().decode([StateReportingDomain: Int].self, from: encoded)
        #expect(restored[key] == 3)
    }

    @Test func anExitWithoutDetailsStillHasADiagnosticReason() throws {
        let exit = AppExitRecord(timestamp: Date(timeIntervalSince1970: 300), reason: .crash, importance: 100, pid: 7)
        let report = try #require(MetricReportingCenter.diagnostic(for: exit, environment: .current()))
        let payload = MXDiagnosticPayload(reports: [report])
        let event = try #require(payload.crashDiagnostics?.first)
        #expect(event.terminationReason == "crash")
        #expect(event.signal == nil)
    }
}

extension DiagnosticTransportRecoveryTests {
    @Test func aBackgroundOnlyReportCreatesExitCountersWithoutAForegroundEntry() throws {
        let interval = DateInterval(start: Date(timeIntervalSince1970: 300), duration: 60)
        let background = MetricReportingCenter.backgroundTerminations([
            AppExitRecord(timestamp: interval.start, reason: .lowMemory, importance: 400, pid: 18)
        ])
        let report = MetricReport(environment: nil,
            intervalEntries: [.init(duration: Measurement(value: 60, unit: .seconds), states: [],
                                    values: [.backgroundTermination(background)])],
            stateEntries: [], timeRange: interval)
        let serialized = try JSONEncoder().encode(report)
        let payload = MXMetricPayload(report: try JSONDecoder().decode(MetricReport.self, from: serialized))
        let exits = try #require(payload.applicationExitMetrics)
        #expect(exits.backgroundExitData.cumulativeMemoryPressureExitCount == 1)
        #expect(exits.foregroundExitData.cumulativeBadAccessExitCount == 0)
    }

    @Test func reportingWithoutAnExitServiceStillProducesOneDailySnapshot() async throws {
        try await _SharedStateLock.run {
            try await verifyDailyReport()
        }
    }

    @MainActor private func verifyDailyReport() async throws {
        let name = "Reporting-" + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: name))
        let oldPlatform = Platforms.current
        let oldService = AppExitServices.override
        Platforms.current = HeadlessPlatform()
        AppExitServices.override = nil
        defer {
            AppExitServices.override = oldService
            Platforms.current = oldPlatform
            defaults.removePersistentDomain(forName: name)
        }
        let center = MetricReportingCenter(defaults: defaults, measuresProcess: false)
        await center.refresh()
        await center.refresh()
        #expect(center.pastDiagnosticReports.isEmpty)
        try #require(center.pastMetricReports.count == 1)
        let report = center.pastMetricReports[0]
        #expect(abs(report.timeRange.duration - MetricReportingCenter.reportInterval) < 0.01)
        #expect(MXMetricPayload(report: report).timeStampEnd == report.timeRange.end)
    }
}

import Foundation
@testable import MetricKit
import Testing

@Suite struct ReportingIntervalJourneyTests {
    private let start = Date(timeIntervalSince1970: 1_700_000_000)

    @Test func freshMetricIntervalDistinguishesZeroMeasurementsFromMissingCounters() throws {
        let payload = MXMetricPayload(timeStampBegin: start, timeStampEnd: start.addingTimeInterval(60))
        #expect(payload.dictionaryRepresentation()["gpuMetrics"] == nil)
        let gpu = MXGPUMetric(), runtime = MXAppRunTimeMetric(), location = MXLocationActivityMetric()
        let network = MXNetworkTransferMetric(), animation = MXAnimationMetric()
        let launch = MXAppLaunchMetric(), responses = MXAppResponsivenessMetric()
        let radio = MXCellularConditionMetric()
        let durations = [
            gpu.cumulativeGPUTime, runtime.cumulativeForegroundTime, runtime.cumulativeBackgroundTime,
            runtime.cumulativeBackgroundAudioTime, runtime.cumulativeBackgroundLocationTime,
            location.cumulativeBestAccuracyTime, location.cumulativeBestAccuracyForNavigationTime,
            location.cumulativeNearestTenMetersAccuracyTime, location.cumulativeHundredMetersAccuracyTime,
            location.cumulativeKilometerAccuracyTime, location.cumulativeThreeKilometersAccuracyTime
        ]
        #expect(durations.allSatisfy { $0.value == 0 && $0.unit == .seconds })
        let traffic = [network.cumulativeWifiUpload, network.cumulativeWifiDownload,
                       network.cumulativeCellularUpload, network.cumulativeCellularDownload]
        #expect(traffic.allSatisfy { $0.value == 0 && $0.unit == .bytes })
        #expect(animation.scrollHitchTimeRatio.value == 0 && animation.hitchTimeRatio.value == 0)
        #expect(animation.scrollHitchTimeRatio.unit.symbol == animation.hitchTimeRatio.unit.symbol)
        let histograms = [
            launch.histogrammedApplicationResumeTime, launch.histogrammedExtendedLaunch,
            launch.histogrammedOptimizedTimeToFirstDraw, launch.histogrammedTimeToFirstDraw,
            responses.histogrammedApplicationHangTime
        ]
        #expect(histograms.allSatisfy { $0.totalBucketCount == 0 && $0.bucketEnumerator.nextObject() == nil })
        #expect(radio.histogrammedCellularConditionTime.totalBucketCount == 0)
        payload.gpuMetrics = gpu
        payload.applicationTimeMetrics = runtime
        payload.locationActivityMetrics = location
        payload.networkTransferMetrics = network
        payload.animationMetrics = animation
        payload.applicationLaunchMetrics = launch
        payload.applicationResponsivenessMetrics = responses
        payload.cellularConditionMetrics = radio
        let keys = ["gpuMetrics", "applicationTimeMetrics", "locationActivityMetrics", "networkTransferMetrics",
                    "animationMetrics", "applicationLaunchMetrics", "applicationResponsivenessMetrics", "cellularConditionMetrics"]
        let data = payload.dictionaryRepresentation()
        #expect(keys.allSatisfy { data[$0] != nil } && data["signpostMetrics"] == nil)
    }

    @Test func signpostExportCountsIntervalsAndKeepsTheSuppliedLabel() throws {
        let metric = MXSignpostMetric(), interval = MXSignpostIntervalData()
        #expect(metric.signpostName.isEmpty && metric.signpostCategory.isEmpty && metric.totalCount == 0)
        #expect(interval.histogrammedSignpostDuration.totalBucketCount == 0 && interval.cumulativeCPUTime == nil)
        let timings = [0.1, 0.2, 1.5]
        interval.histogrammedSignpostDuration = MXHistogram(Histogram<UnitDuration>(durations: timings, width: 1))
        metric.signpostIntervalData = interval
        metric.signpostName = "Build preview"
        metric.signpostCategory = "Rendering"
        metric.totalCount = timings.count
        let payload = MXMetricPayload(timeStampBegin: start, timeStampEnd: start.addingTimeInterval(5))
        payload.signpostMetrics = [metric]
        let rows = try #require(payload.dictionaryRepresentation()["signpostMetrics"] as? [[String: Any]])
        let row = try #require(rows.first)
        #expect(row["signpostName"] as? String == "Build preview" && row["signpostCategory"] as? String == "Rendering")
        let buckets = interval.histogrammedSignpostDuration.buckets
        #expect(row["totalCount"] as? Int == buckets.reduce(0) { $0 + $1.bucketCount })
    }

    @Test func mixedDiagnosticsAreGroupedAcrossTheEntireReportingWindow() throws {
        let environment = DiagnosticReport.Environment(
            applicationBuildVersion: "42", applicationVersion: "2.1", bundleIdentifier: "example.library",
            deviceType: "Test", isTestFlightApp: false, lowPowerModeEnabled: false,
            osVersion: OSVersion(buildNumber: "1", number: "15", platform: "Android"),
            pid: nil, platformArchitecture: "test", regionFormat: "en_US", signpostData: [], states: [])
        let tree = CallStackTree()
        let results: [DiagnosticResult] = [
            .appLaunch(.init(callStackTree: tree, launchDuration: .init(value: 2, unit: .seconds))),
            .cpuException(.init(callStackTree: tree, totalCPUTime: .init(value: 3, unit: .seconds),
                                totalSampledTime: .init(value: 5, unit: .seconds))),
            .diskWriteException(.init(callStackTree: tree, totalBytesWritten: .init(value: 2048, unit: .bytes)))
        ]
        let reports = results.enumerated().map { index, result in
            DiagnosticReport(environment: environment, result: result,
                             timeRange: DateInterval(start: start.addingTimeInterval(Double(index * 10)), duration: 10))
        }
        let payload = MXDiagnosticPayload(reports: Array(reports.reversed()))
        #expect(payload.timeStampBegin == start && payload.timeStampEnd == start.addingTimeInterval(30))
        let cpu = try #require(payload.cpuExceptionDiagnostics?.first)
        let disk = try #require(payload.diskWriteExceptionDiagnostics?.first)
        let launch = try #require(payload.appLaunchDiagnostics?.first)
        #expect(cpu.totalCPUTime.value == 3 && cpu.totalSampledTime.value == 5)
        #expect(disk.totalWritesCaused.value == 2048 && launch.launchDuration.value == 2)
        let stacks = [cpu.callStackTree, disk.callStackTree, launch.callStackTree]
        #expect(stacks.allSatisfy { $0.jsonRepresentation() == Data("{}".utf8) })
        let output = payload.dictionaryRepresentation()
        for name in ["appLaunchDiagnostics", "cpuExceptionDiagnostics", "diskWriteExceptionDiagnostics"] {
            let rows = try #require(output[name] as? [[String: Any]])
            #expect(rows.count == 1 && rows.first?["version"] as? String == "2.1")
        }
    }
}

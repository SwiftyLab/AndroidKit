import Foundation
@testable import MetricKit
import Testing

@Suite struct CrashReportArchivingTests {
    @Test func archivedCrashReportsRetainExceptionMetadataInLegacyPayloads() throws {
        let environment = DiagnosticReport.Environment(
            applicationBuildVersion: "17", applicationVersion: "2", bundleIdentifier: "org.example.metrics",
            deviceType: "test", isTestFlightApp: false, lowPowerModeEnabled: false,
            osVersion: OSVersion(buildNumber: "1", number: "15", platform: "Android"),
            pid: nil, platformArchitecture: "arm64", regionFormat: "en_US", signpostData: [], states: [])
        let reason = CrashDiagnostic.ObjectiveCExceptionReason(
            arguments: ["7"], className: "Page", composedMessage: "Invalid page 7", exceptionName: "PageRange",
            exceptionType: "Range", formatString: "Invalid page %@")
        let crash = CrashDiagnostic(callStackTree: CallStackTree(), exceptionCode: 17, exceptionReason: reason,
                                    exceptionType: 3, signal: 6, terminationCategory: .abnormal,
                                    terminationReason: nil, virtualMemoryRegionInfo: nil)
        let range = DateInterval(start: Date(timeIntervalSince1970: 100), duration: 2)
        let report = DiagnosticReport(environment: environment, result: .crash(crash), timeRange: range)
        let decoded = try JSONDecoder().decode(DiagnosticReport.self, from: JSONEncoder().encode(report))
        let payload = MXDiagnosticPayload(reports: [decoded])
        let event = try #require(payload.crashDiagnostics?.first)
        #expect(event.exceptionCode?.uint64Value == 17 && event.exceptionType?.intValue == 3)
        let info = try #require(event.exceptionReason)
        #expect(info.arguments == ["7"] && info.composedMessage == reason.composedMessage)
        #expect(info.dictionaryRepresentation()["className"] as? String == "Page")
        let empty = MXDiagnosticPayload(reports: [])
        #expect(empty.crashDiagnostics == nil)
    }
}

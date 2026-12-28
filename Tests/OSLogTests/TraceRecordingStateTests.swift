import Foundation
@_spi(Testing) @testable import OSLog
import Testing

extension OSLogTests {
    @Suite struct TraceRecordingStateTests {
        @Test func localSignpostsReportTheSystemTraceStateEvenWithoutARecorder() throws {
            let recording = _traceEnabled()
            #if !os(Android)
            #expect(!recording)
            #endif
            let subsystem = "org.example.trace.\(UUID().uuidString)"
            let signposter = OSSignposter(subsystem: subsystem, category: "timeline")
            let identifier = signposter.makeSignpostID()
            _ = captured {
                let interval = signposter.beginInterval("Refresh", id: identifier)
                signposter.emitEvent("TraceState", id: identifier, "recording \(recording ? 1 : 0)")
                signposter.endInterval("Refresh", interval)
            }
            let entries = try OSLogStore(scope: .currentProcessIdentifier).getEntries()
                .compactMap { $0 as? OSLogEntrySignpost }.filter { $0.subsystem == subsystem }
            #expect(entries.map(\.signpostType) == [.intervalBegin, .event, .intervalEnd])
            #expect(entries.map(\.signpostName) == ["Refresh", "TraceState", "Refresh"])
            #expect(entries.allSatisfy { $0.signpostIdentifier == identifier.rawValue })
            let event = try #require(entries.first { $0.signpostType == .event })
            #expect(event.composedMessage == (recording ? "recording 1" : "recording 0"))
        }
    }
}

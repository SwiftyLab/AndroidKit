import Foundation
import Testing
@_spi(Testing) @testable import OSLog

extension OSLogTests {
    @Suite struct WideColumnAndSignpostFormattingTests {
        @Test func wideColumnsPreserveArgumentOrderAndPointerMetadata() throws {
            let parts = _formatLogMessageParts("%*d|%p|%.*f", [160, 42, UInt64(4096), 2, 4.5],
                                               revealingPrivateValues: true)
            let expected = String(repeating: " ", count: 158) + "42|0x1000|4.50"
            #expect(parts.text == expected)
            try #require(parts.components.count == 3)
            if case .unsigned(let value) = parts.components[1].argument {
                #expect(value == 4096)
            } else {
                Issue.record("Missing pointer value")
            }
            let invalid = _formatLogMessageParts("%u|%f|%p|%c", ["bad", "amount", "unknown", 0x110000],
                                                 revealingPrivateValues: true)
            #expect(invalid.text == "bad|amount|unknown|1114112")
            try #require(invalid.components.count == 4)
            if case .undefined = invalid.components[2].argument {} else {
                Issue.record("Invalid pointer was treated as an address")
            }
        }

        @Test func duplicateEndDoesNotOverwriteIntervalMetadata() throws {
            let subsystem = "org.example.measurement"
            let store = try OSLogStore(scope: .currentProcessIdentifier)
            let position = store.position(date: Date())
            let marks = OSSignposter(subsystem: subsystem, category: .pointsOfInterest)
            _ = captured {
                let interval = marks.beginInterval("decode")
                marks.endInterval("decode", interval, "rows \(17)")
                marks.endInterval("decode", interval, "rows \(99)")
            }
            let entries = try store.getEntries(at: position).compactMap { $0 as? OSLogEntrySignpost }
                .filter { $0.subsystem == subsystem }
            #expect(entries.count == 2)
            #expect(entries.last?.composedMessage == "rows 17")
            #expect(entries.last?.components.first?.argumentInt64Value == 17)
        }
    }
}

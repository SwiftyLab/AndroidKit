// os_log with printf-style formats: conversions, privacy keywords, widths and precisions, missing
// arguments, and the interpolated os_log form.

import Foundation
import Testing
@_spi(Testing) import OSLog

private let log = OSLog(subsystem: "org.example.legacy", category: "content")

extension OSLogTests {
    @Suite struct FormatStringTests {
        @Test func publicAndPrivateObjects() {
            let name = "Ada"
            let message = capturedMessage {
                os_log("a %{public}@ b %{private}@ c %@ d %{ public }@", log: log, type: .debug, name, name, name, name)
            }
            #expect(message == "[content] a Ada b <private> c <private> d Ada")
        }

        @Test func noArgumentsAndTheDefaultLog() {
            let records = captured { os_log("Started") }
            #expect(records.first?.tag == "OSLog")
            #expect(records.first?.message == "Started")
            #expect(records.first?.type == .default)
            #expect(records.first?.priority == 4)
        }

        @Test func integersAreShownAndStringsHiddenByDefault() {
            let optional: String? = "high"
            let message = capturedMessage {
                os_log("value=%d, level=%@, other=%@", type: .debug, 32, optional ?? "none", "none")
            }
            #expect(message == "value=32, level=<private>, other=<private>")
            let revealed = capturedMessage(revealing: true) {
                os_log("value=%d, level=%@, other=%@", type: .debug, -1, optional ?? "none", "none")
            }
            #expect(revealed == "value=-1, level=high, other=none")
        }

        @Test func errorTypeWritesAtErrorPriority() {
            let records = captured { os_log("failed: %{public}@", log: log, type: .error, "timeout") }
            #expect(records.first?.priority == 6)
            #expect(records.first?.message == "[content] failed: timeout")
        }

        @Test func integerConversions() {
            let message = capturedMessage {
                os_log("%d %i %u %x %X %o %5d|%-4d|%04d %ld %lld %hhd %c", 1, Int32(-2), UInt(3), 255, 255, 8, 42, 7, 9, Int64(10), Int64.max, Int8(5), 65)
            }
            #expect(message == "1 -2 3 ff FF 10    42|7   |0009 10 9223372036854775807 5 A")
        }

        @Test func floatingPointConversions() {
            let message = capturedMessage { os_log("%f %.2f %e %g %8.3f|%a", 1.5, 3.14159, 1234.5, 0.0001, 2.0, 1.0) }
            #expect(message == "1.500000 3.14 1.234500e+03 0.0001    2.000|0x1p+0")
        }

        @Test func stringConversions() {
            let message = capturedMessage(revealing: true) {
                "C string".withCString { pointer in
                    os_log("[%s] [%{public}s] [%.3s] [%6s] [%-6s] [%.*s]", pointer, "swift", "abcdef", "ab", "ab", 2, "xyz")
                }
            }
            #expect(message == "[C string] [swift] [abc] [    ab] [ab    ] [xy]")
        }

        @Test func scalarsCanBeMadePrivateAndStringsPublic() {
            let message = capturedMessage { os_log("%{private}d %{public}s %{private, mask.hash}d", 5, "open", 5) }
            #expect(message?.hasPrefix("<private> open <mask.hash: '") == true)
        }

        @Test func hiddenValuesKeepTheirWidth() {
            #expect(capturedMessage { os_log("[%12@]", "secret") } == "[   <private>]")
        }

        @Test func boolKeywords() {
            #expect(capturedMessage { os_log("%{bool}d %{BOOL}d %{public, bool}d", 1, 0, 0) } == "true NO false")
        }

        @Test func percentLiteralsMissingArgumentsAndUnknownConversions() {
            #expect(capturedMessage { os_log("100%% %d %d", 1) } == "100% 1 <missing>")
            #expect(capturedMessage { os_log("rate %y") } == "rate %y")
            // As in printf, "% o" is a conversion: octal with the space flag.
            #expect(capturedMessage { os_log("50% off") } == "50<missing>ff")
            #expect(capturedMessage { os_log("trailing %") } == "trailing %")
        }

        @Test func objectsAndNumbersForStringConversions() {
            let message = capturedMessage(revealing: true) { os_log("%@ %@ %d", 12, 2.5, "text") }
            #expect(message == "12 2.5 text")
        }

        @Test func pointers() {
            let message = capturedMessage { os_log("%p", 0x1f) }
            #expect(message == "0x1f")
        }

        @Test func disabledLogAndTypeEnabled() {
            #expect(captured { os_log("x", log: .disabled) }.isEmpty)
            #expect(!os_log_type_enabled(.disabled, .fault))
            #expect(os_log_type_enabled(log, .debug))
            let previous = OSLogSettings.minimumType
            OSLogSettings.minimumType = .error
            defer { OSLogSettings.minimumType = previous }
            #expect(!os_log_type_enabled(log, .info))
            #expect(log.isEnabled(type: .fault))
        }

        @Test func interpolatedForm() {
            let count = 4
            let records = captured { os_log(.info, log: log, "loaded \(count) of \("many", privacy: .public)") }
            #expect(records.first?.type == .info)
            #expect(records.first?.message == "[content] loaded 4 of many")
        }

        @Test func typeFirstFormatForm() {
            let records = captured {
                os_log(.error, log: log, "count %d", 3)
                os_log(.info, "literal")
            }
            #expect(records.map(\.type) == [.error, .info])
            #expect(records.map(\.message) == ["[content] count 3", "literal"])
        }

        @Test func interpolatedFormsWithoutALevel() {
            let value = 9
            let records = captured {
                os_log("value \(value)")
                os_log(log: log, "value \(value)")
            }
            #expect(records.map(\.type) == [.default, .default])
            #expect(records.map(\.message) == ["value 9", "[content] value 9"])
        }

        @Test func shortLengthModifiersTruncate() {
            let message = capturedMessage { os_log("%hhd %hhu %hd %hu %hhx %hx %d", 300, -1, 40000, 70000, 0x1ff, 0x12345, 70000) }
            #expect(message == "44 255 -25536 4464 ff 2345 70000")
        }

        @Test func specialCategoriesAndSignposts() {
            let points = OSLog(subsystem: "org.example.legacy", category: .pointsOfInterest)
            // Signposts go to the system trace and the store.
            #expect(points.signpostsEnabled)
            #expect(!OSLog.disabled.signpostsEnabled)
            #expect(OSLog.Category.dynamicTracing.rawValue == "DynamicTracing")
            let records = captured { os_log("mark", log: points) }
            #expect(records.first?.message == "[PointsOfInterest] mark")
        }
    }
}

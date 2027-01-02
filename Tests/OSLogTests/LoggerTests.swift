// lint-allow: description: OSLogType's description is the level name, as on iOS.
// Logger: levels and their logcat priorities, tags, category prefixes, disabled logs and the minimum level.

import Dispatch
import Testing
@_spi(Testing) import OSLog

extension Logger {
    fileprivate static let sample = Logger(subsystem: "org.example.sample", category: "network")
    fileprivate static let `default` = Logger(subsystem: "org.example.sample", category: "default")
}

extension OSLogTests {
    @Suite struct LoggerTests {
        @Test func eachMethodWritesAtItsLevelAndPriority() {
            let records = captured {
                Logger.sample.trace("t")
                Logger.sample.debug("d")
                Logger.sample.info("i")
                Logger.sample.notice("n")
                Logger.sample.log("l")
                Logger.sample.warning("w")
                Logger.sample.error("e")
                Logger.sample.critical("c")
                Logger.sample.fault("f")
                Logger.sample.log(level: .info, "li")
            }
            let expected: [(OSLogType, Int32, String)] = [
                (.debug, 3, "t"), (.debug, 3, "d"), (.info, 4, "i"), (.default, 4, "n"), (.default, 4, "l"),
                (.error, 6, "w"), (.error, 6, "e"), (.fault, 7, "c"), (.fault, 7, "f"), (.info, 4, "li"),
            ]
            #expect(records.count == expected.count)
            for (record, (type, priority, text)) in zip(records, expected) {
                #expect(record.type == type)
                #expect(record.priority == priority)
                #expect(record.message == "[network] \(text)")
                #expect(record.entries == ["[network] \(text)"])
                #expect(record.tag == "org.example.sample")
            }
        }

        @Test func backtickedStaticMemberWorks() {
            #expect(capturedMessage { Logger.`default`.notice("hello") } == "[default] hello")
        }

        @Test func loggerWithoutSubsystemIsTaggedOSLog() {
            let records = captured {
                Logger().info("plain")
                Logger(subsystem: "", category: "cat").info("with category")
            }
            #expect(records.map(\.tag) == ["OSLog", "OSLog"])
            #expect(records.map(\.message) == ["plain", "[cat] with category"])
        }

        @Test func loggerFromOSLogSharesItsSubsystemAndCategory() {
            let log = OSLog(subsystem: "org.example.other", category: "ui")
            let records = captured { Logger(log).debug("x") }
            #expect(records.first?.tag == "org.example.other")
            #expect(records.first?.message == "[ui] x")
        }

        @Test func disabledLogWritesNothingAndEvaluatesNothing() {
            var evaluated = 0
            func value() -> Int {
                evaluated += 1
                return 1
            }
            let records = captured { Logger(OSLog.disabled).fault("\(value())") }
            #expect(records.isEmpty)
            #expect(evaluated == 0)
        }

        @Test func levelsBelowTheMinimumAreDroppedUnevaluated() {
            var evaluated: [String] = []
            func note(_ name: String) -> String {
                evaluated.append(name)
                return name
            }
            let records = captured(minimumType: .error) {
                Logger.sample.debug("\(note("debug"))")
                Logger.sample.info("\(note("info"))")
                Logger.sample.notice("\(note("notice"))")
                Logger.sample.error("\(note("error"))")
                Logger.sample.fault("\(note("fault"))")
            }
            #expect(records.map(\.type) == [.error, .fault])
            #expect(evaluated == ["error", "fault"])
        }

        @Test func loggingFromManyThreadsAtOnce() {
            let logger = Logger.sample
            let records = captured {
                DispatchQueue.concurrentPerform(iterations: 64) { index in logger.info("thread \(index, privacy: .public)") }
            }
            #expect(records.count == 64)
            #expect(Set(records.map(\.message)).count == 64)
        }

        @Test func typeDescriptionsAndRawValues() {
            #expect(OSLogType.debug.description == "debug")
            #expect(OSLogType.fault.description == "fault")
            #expect(OSLogType(rawValue: 0x10) == .error)
            #expect(OSLogType.default.rawValue == 0)
        }
    }
}

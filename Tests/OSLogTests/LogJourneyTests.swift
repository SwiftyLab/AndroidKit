import Foundation
import Testing
@_spi(Testing) @testable import OSLog

extension OSLogTests {
    @Suite struct LogJourneyTests {
        @Test func typedNumbersAndSignpostsSurviveStoreRetrieval() throws {
            let subsystem = "org.example.logjourney"
            let logger = Logger(subsystem: subsystem, category: "measurements")
            let store = try OSLogStore(scope: .currentProcessIdentifier)
            let start = Date()
            let position = store.position(date: start)
            #expect(Set([position, store.position(date: start)]).count == 1)
            let marks = OSSignposter(subsystem: subsystem, category: .pointsOfInterest)
            _ = captured {
                let load = marks.beginAnimationInterval("load", "step \(1)")
                logger.notice("hex \(UInt16(31), format: .hex(uppercase: true, minDigits: 4)) oct \(Int16(8), format: .octal(minDigits: 3))")
                logger.info("\(Int8(-1)) \(Int32(2)) \(Int64(3)) \(UInt(4)) \(UInt32(5)) \(UInt64(6))")
                logger.info("\(Double(20), format: .exponential) \(Float(3), format: .exponential(uppercase: true), attributes: "x")")
                logger.info("value \(Double(12.5), format: .hybrid(precision: 4))")
                marks.emitEvent("done", "count \(6)")
                marks.endInterval("load", load)
                let draw = marks.beginAnimationInterval("draw")
                marks.endInterval("draw", draw)
            }
            let entries = try store.getEntries(at: position).filter { ($0 as? OSLogEntryWithPayload)?.subsystem == subsystem }
            let logs = entries.compactMap { $0 as? OSLogEntryLog }
            let events = entries.compactMap { $0 as? OSLogEntrySignpost }
            try #require(logs.count == 4 && events.count == 5)
            let first = logs[0]
            #expect(first.composedMessage == "hex 001F oct 010")
            #expect(first.components.first?.argumentUInt64Value == 31 && first.components.first?.argumentDataValue == nil)
            #expect(logs[1].composedMessage == "-1 2 3 4 5 6")
            #expect(logs[3].composedMessage.contains("12.5"))
            #expect(events.map(\.signpostName) == ["load", "done", "load", "draw", "draw"])
            for event in events {
                #expect(event.activityIdentifier == first.activityIdentifier && event.sender == first.sender)
                #expect(event.process == first.process && event.processIdentifier == first.processIdentifier)
                #expect(event.threadIdentifier == first.threadIdentifier)
            }
            #expect(events[1].components.first?.argumentInt64Value == 6)
            #expect(OSSignpostType(rawValue: 0) == .event && OSSignposter().isEnabled)
        }

        @Test func loggingFeatureFlags() {
            #expect(OS_LOG_STRING_SECTION.contains("__oslogstring"))
            #expect([OS_LOG_TARGET_HAS_10_12_FEATURES, OS_LOG_TARGET_HAS_10_13_FEATURES, OS_LOG_TARGET_HAS_10_14_FEATURES] == [1, 1, 1])
            #expect(OS_ATOMIC_USES_CXX == 0)
        }
    }
}

extension OSLogTests.LogJourneyTests {
    @Test func publicBuffersAreCopiedIntoMessageComponents() throws {
        let subsystem = "org.example.bufferjourney"
        let logger = Logger(subsystem: subsystem, category: "data")
        let bytes = Data([1, 3, 5, 7])
        let store = try OSLogStore(scope: .currentProcessIdentifier)
        let position = store.position(date: Date())
        try bytes.withUnsafeBytes { (buffer: UnsafeRawBufferPointer) in
            let pointer = try #require(buffer.baseAddress)
            _ = captured {
                logger.info("\(buffer, privacy: .public, attributes: "bytes") \(pointer, bytes: 2, privacy: .public, attributes: "prefix")")
                logger.info("\(Int32(0), format: .secondsSince1970, attributes: "date") \(Data.self, privacy: .public, attributes: "type")")
            }
        }
        let logs = try store.getEntries(at: position).compactMap { $0 as? OSLogEntryLog }.filter { $0.subsystem == subsystem }
        try #require(logs.count == 2 && logs[0].components.count >= 2)
        #expect(logs[0].components[0].argumentDataValue == bytes)
        #expect(logs[0].components[1].argumentDataValue == Data([1, 3]))
        #expect(logs[1].composedMessage.contains("1970") && logs[1].composedMessage.contains("Data"))
    }
}

extension OSLogTests.LogJourneyTests {
    @Test func annotatedMessagesPreserveAlignmentAndObjectDescriptions() {
        struct Ticket: CustomStringConvertible { let description = "A3" }
        enum DeliveryError: Error { case late }
        let object: NSObject = NSString(string: "seat")
        let error: any Error = DeliveryError.late
        let logger = Logger(subsystem: "org.example.annotations", category: "booking")
        let message = capturedMessage {
            logger.info("[\(Ticket(), align: .right(columns: 4), privacy: .public, attributes: "id")] \(object, privacy: .public, attributes: "type") [\(error, align: .left(columns: 6), privacy: .public, attributes: "status")]")
        }
        #expect(message?.hasSuffix("[  A3] seat [late  ]") == true)
    }

    @Test func animationIntervalsKeepLiteralMessagesAndProcessMetadata() throws {
        let subsystem = "org.example.animation"
        let log = OSLog(subsystem: subsystem, category: "navigation")
        let store = try OSLogStore(scope: .currentProcessIdentifier)
        let position = store.position(date: Date())
        let cluster = AnimationFormatString.OSLogMessage(extendedGraphemeClusterLiteral: "é")
        let scalar = AnimationFormatString.OSLogMessage(unicodeScalarLiteral: "Z")
        _ = captured {
            os_signpost(.animationBegin, log: log, name: "slide", cluster)
            os_signpost(.end, log: log, name: "slide")
            os_signpost(.animationBegin, log: log, name: "fade", scalar)
            os_signpost(.end, log: log, name: "fade")
            os_signpost(.animationBegin, log: log, name: "close")
            os_signpost(.end, log: log, name: "close")
        }
        let intervals = try store.getEntries(at: position).compactMap { $0 as? OSLogEntrySignpost }
            .filter { $0.subsystem == subsystem && $0.signpostType == .intervalBegin }
        #expect(intervals.map(\.signpostName) == ["slide", "fade", "close"])
        #expect(intervals.map(\.composedMessage) == ["é", "Z", ""])
        let first = try #require(intervals.first)
        // The process store emits signposts only. Check the matching activity metadata separately.
        let activity = OSLogEntryActivity(date: first.date, composedMessage: first.composedMessage)
        #expect(activity.process == first.process && activity.sender == first.sender)
        #expect(activity.processIdentifier == first.processIdentifier && activity.threadIdentifier == 0)
        #expect(activity.parentActivityIdentifier == 0 && activity.activityIdentifier == first.activityIdentifier)
    }
}

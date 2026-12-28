// OSLogStore reading back what the process logged, signposts, and the smaller additions of the os module.

import Foundation
import Testing
@_spi(Testing) import OSLog

/// Runs `body` on an empty store with everything written and private values hidden, and returns the entries.
private func storeEntries(revealing: Bool = false, _ body: () throws -> Void) throws -> [OSLogEntry] {
    OSLogStore._removeAllEntries()
    defer { OSLogStore._removeAllEntries() }
    _ = try captured(revealing: revealing, body)
    return try ours(OSLogStore(scope: .currentProcessIdentifier).getEntries())
}

/// The entries these tests wrote (all test targets share the process, and so the store).
private func ours(_ entries: AnySequence<OSLogEntry>) -> [OSLogEntry] {
    entries.filter { ($0 as? OSLogEntryWithPayload)?.subsystem.hasPrefix("org.example.store") ?? false }
}

private final class Token {}

extension OSLogTests {
    @Suite struct StoreTests {
        let logger = Logger(subsystem: "org.example.store", category: "sync")

        @Test func loggedMessagesAreReadBack() throws {
            let entries = try storeEntries {
                logger.info("Synced \(3) items for \("someone", privacy: .private) in \(1.5, format: .fixed(precision: 1))s")
                logger.error("Failed")
            }
            let logs = entries.compactMap { $0 as? OSLogEntryLog }
            #expect(logs.count == 2)
            let first = try #require(logs.first)
            #expect(first.composedMessage == "Synced 3 items for <private> in 1.5s")
            #expect(first.level == .info)
            #expect(first.subsystem == "org.example.store")
            #expect(first.category == "sync")
            #expect(first.formatString == "Synced %lld items for %{private}s in %fs")
            #expect(first.processIdentifier == ProcessInfo.processInfo.processIdentifier)
            #expect(!first.process.isEmpty)
            #expect(first.storeCategory == .shortTerm)
            let components = first.components
            #expect(components.map(\.placeholder) == ["%lld", "%{private}s", "%f", ""])
            #expect(components.map(\.formatSubstring) == ["Synced ", " items for ", " in ", "s"])
            #expect(components[0].argumentCategory == .int64)
            #expect(components[0].argumentInt64Value == 3)
            #expect(components[0].argumentNumberValue == NSNumber(value: Int64(3)))
            // Hidden values aren't kept.
            #expect(components[1].argumentCategory == .undefined)
            #expect(components[1].argumentStringValue == nil)
            #expect(components[2].argumentDoubleValue == 1.5)
            #expect(logs[1].level == .error)
        }

        @Test func revealedValuesAreKept() throws {
            let entries = try storeEntries(revealing: true) {
                logger.debug("user \("someone") count \(UInt8(7))")
            }
            let log = try #require(entries.first as? OSLogEntryLog)
            #expect(log.composedMessage == "user someone count 7")
            #expect(log.level == .debug)
            #expect(log.components[0].argumentStringValue == "someone")
            if case .unsigned(let value) = log.components[1].argument { #expect(value == 7) } else { Issue.record("Not unsigned") }
        }

        @Test func osLogFormatsAreSplitIntoComponents() throws {
            let entries = try storeEntries {
                os_log("%d of %{public}@ done", log: OSLog(subsystem: "org.example.store", category: "legacy"), type: .fault, 2, "job")
            }
            let log = try #require(entries.first as? OSLogEntryLog)
            #expect(log.composedMessage == "2 of job done")
            #expect(log.level == .fault)
            #expect(log.formatString == "%d of %{public}@ done")
            #expect(log.components.map(\.placeholder) == ["%d", "%{public}@", ""])
            #expect(log.components[0].argumentInt64Value == 2)
            #expect(log.components[1].argumentStringValue == "job")
        }

        @Test func disabledAndFilteredMessagesAreNotKept() throws {
            let entries = try storeEntries {
                Logger.disabled.error("never")
                Logger(OSLog.disabled).fault("never")
                let previous = OSLogSettings.minimumType
                OSLogSettings.minimumType = .error
                defer { OSLogSettings.minimumType = previous }
                logger.info("dropped")
                logger.error("kept")
            }
            #expect(entries.map(\.composedMessage) == ["kept"])
        }

        @Test func positionsReverseAndPredicates() throws {
            OSLogStore._removeAllEntries()
            defer { OSLogStore._removeAllEntries() }
            _ = captured {
                logger.info("one")
                logger.info("two")
            }
            let middle = Date()
            Thread.sleep(forTimeInterval: 0.01)
            _ = captured { logger.notice("three") }
            let store = try OSLogStore(scope: .currentProcessIdentifier)
            #expect(ours(try store.getEntries()).map(\.composedMessage) == ["one", "two", "three"])
            #expect(ours(try store.getEntries(with: .reverse)).map(\.composedMessage) == ["three", "two", "one"])
            #expect(ours(try store.getEntries(at: store.position(date: middle))).map(\.composedMessage) == ["three"])
            #expect(ours(try store.getEntries(with: [.reverse], at: store.position(date: middle))).map(\.composedMessage) == ["two", "one"])
            #expect(ours(try store.getEntries(at: store.position(timeIntervalSinceEnd: 60))).isEmpty)
            #expect(ours(try store.getEntries(at: store.position(timeIntervalSinceLatestBoot: 0))).count == 3)
            let predicate = NSPredicate { entry, _ in (entry as? OSLogEntryLog)?.level == .notice }
            #expect(ours(try store.getEntries(matching: predicate)).map(\.composedMessage) == ["three"])
            // The sequence can be read again.
            let sequence = try store.getEntries()
            #expect(ours(sequence).count == 3 && ours(sequence).count == 3)
        }

        @Test func theStoreKeepsTheNewestUpToItsCapacity() throws {
            let previous = OSLogSettings.storeCapacity
            defer { OSLogSettings.storeCapacity = previous }
            OSLogSettings.storeCapacity = 3
            let entries = try storeEntries {
                for index in 1...5 { logger.info("m\(index)") }
            }
            #expect(entries.map(\.composedMessage) == ["m3", "m4", "m5"])
            OSLogSettings.storeCapacity = 0
            #expect(try storeEntries { logger.info("none") }.isEmpty)
        }
    }

    @Suite struct SignpostTests {
        let signposter = OSSignposter(subsystem: "org.example.store", category: "perf")

        @Test func intervalsAndEventsAreRecorded() throws {
            var id = OSSignpostID.null
            let entries = try storeEntries {
                id = signposter.makeSignpostID()
                let state = signposter.beginInterval("load", id: id, "page \(2)")
                signposter.emitEvent("tap")
                signposter.endInterval("load", state)
                // Ending twice records nothing more.
                signposter.endInterval("load", state, "again")
            }
            let signposts = entries.compactMap { $0 as? OSLogEntrySignpost }
            #expect(signposts.map(\.signpostType) == [.intervalBegin, .event, .intervalEnd])
            #expect(signposts.map(\.signpostName) == ["load", "tap", "load"])
            #expect(signposts[0].signpostIdentifier == id.rawValue)
            #expect(signposts[1].signpostIdentifier == OSSignpostID.exclusive.rawValue)
            #expect(signposts[0].composedMessage == "page 2")
            #expect(signposts[0].category == "perf")
            #expect(signposts[0].formatString == "page %lld")
        }

        @Test func withIntervalSignpostWrapsTheTask() throws {
            var result = 0
            let entries = try storeEntries {
                result = signposter.withIntervalSignpost("work") { 41 + 1 }
                _ = try? signposter.withIntervalSignpost("failing", "attempt \(1)") { () throws -> Int in throw CocoaError(.fileNoSuchFile) }
            }
            #expect(result == 42)
            let types = entries.compactMap { ($0 as? OSLogEntrySignpost).map { "\($0.signpostName):\($0.signpostType)" } }
            #expect(types == ["work:intervalBegin", "work:intervalEnd", "failing:intervalBegin", "failing:intervalEnd"])
        }

        @Test func disabledSignpostersRecordNothing() throws {
            let disabled = OSSignposter.disabled
            #expect(!disabled.isEnabled)
            #expect(signposter.isEnabled)
            #expect(OSSignposter(logger: .disabled).isEnabled == false)
            #expect(OSSignposter(logHandle: OSLog(subsystem: "a", category: "b")).isEnabled)
            let entries = try storeEntries {
                disabled.emitEvent("nothing")
                let state = disabled.beginInterval("nothing")
                disabled.endInterval("nothing", state)
                #expect(disabled.makeSignpostID() == .null)
            }
            #expect(entries.isEmpty)
        }

        @Test func signpostIDs() throws {
            let first = signposter.makeSignpostID()
            let second = signposter.makeSignpostID()
            #expect(first != second)
            #expect(first != .null && first != .invalid && first != .exclusive)
            let token = Token()
            #expect(signposter.makeSignpostID(from: token) == signposter.makeSignpostID(from: token))
            #expect(OSSignpostID(log: .disabled) == .null)
            #expect(OSSignpostID(log: .default, object: token) == signposter.makeSignpostID(from: token))
            #expect(OSSignpostID(5) < OSSignpostID(6))
            #expect(OSSignpostID.exclusive.rawValue == 0xEEEE_B0B5_B2B2_EEEE)
            #expect(OSSignpostID.invalid.rawValue == UInt64.max)
            #expect(OSSignpostType.begin.rawValue == 1 && OSSignpostType(2) == .end && OSSignpostType.event.rawValue == 0)
        }

        @Test func intervalStateIsCodable() throws {
            let state = OSSignpostIntervalState.beginState(id: OSSignpostID(77))
            let data = try JSONEncoder().encode(state)
            let decoded = try JSONDecoder().decode(OSSignpostIntervalState.self, from: data)
            let entries = try storeEntries { signposter.endInterval("remote", decoded) }
            #expect((entries.first as? OSLogEntrySignpost)?.signpostIdentifier == 77)
        }

        @Test func osSignpostFunctions() throws {
            let log = OSLog(subsystem: "org.example.store", category: "legacy")
            let id = OSSignpostID(log: log)
            let entries = try storeEntries {
                os_signpost(.begin, log: log, name: "fetch", signpostID: id, "%d rows", 12)
                os_signpost(.end, log: log, name: "fetch", signpostID: id)
                os_signpost(.event, log: log, name: "ping")
                os_signpost(.animationBegin, log: log, name: "slide", signpostID: id, "frame %d", 1)
                os_signpost(.begin, log: .disabled, name: "never")
            }
            let signposts = entries.compactMap { $0 as? OSLogEntrySignpost }
            #expect(signposts.map(\.signpostType) == [.intervalBegin, .intervalEnd, .event, .intervalBegin])
            #expect(signposts[0].composedMessage == "12 rows")
            #expect(signposts[0].signpostIdentifier == id.rawValue)
            #expect(signposts[3].composedMessage == "frame 1")
        }
    }

    @Suite struct OSAdditionsTests {
        @Test func loggerIsEnabledAndDisabled() {
            let logger = Logger(subsystem: "org.example.store", category: "flags")
            #expect(logger.isEnabled(type: .debug))
            #expect(!Logger.disabled.isEnabled(type: .fault))
            let previous = OSLogSettings.minimumType
            OSLogSettings.minimumType = .error
            defer { OSLogSettings.minimumType = previous }
            #expect(!logger.isEnabled(type: .info))
            #expect(logger.isEnabled(type: .fault))
            #expect(captured { Logger.disabled.fault("x") }.isEmpty)
        }

        @Test func typesAndConstants() {
            #expect(OSLogType(0x10) == .error)
            var type = OSLogType.info
            type.rawValue = 0x11
            #expect(type == .fault)
            #expect(maxOSLogArgumentCount == 48)
            #expect(OS_TRACE_TYPE_RELEASE == 1 && OS_TRACE_TYPE_DEBUG == 2 && OS_TRACE_TYPE_INFO == 4)
            #expect(OS_LOG_TARGET_HAS_10_15_FEATURES == 1)
            #expect(OSLogEnumerator.Options.reverse.rawValue == 1)
            #expect(OSLogEntryLog.Level(rawValue: 3) == .notice)
            #expect(OSLogMessageComponent.ArgumentCategory(rawValue: 4) == .string)
            #expect(OSLogStore.Scope(rawValue: 1) == .currentProcessIdentifier)
            let flags: OSAllocatedUnfairLockFlags.ArrayLiteralElement = .adaptiveSpin
            #expect(flags.rawValue == 1 << 18)
        }

        @Test func formattingArgumentsAreReadWhenWritten() {
            var digits = 2
            let message: OSLogMessage = "\(7, format: .decimal(minDigits: digits)) \(5, format: .hex(includePrefix: true)) \("x", align: .right(columns: digits), privacy: .public)"
            digits = 4
            let text = capturedMessage { Logger().info(message) }
            #expect(text == "0007 0x5    x")
            #expect(message.bufferSize == 2 + 3 * 10)
            #expect(("plain" as OSLogMessage).bufferSize == 2)
        }

        @Test func objectsAndBooleanFormats() {
            let object: NSObject = NSNumber(value: 12)
            let optional: NSObject? = nil
            let text = capturedMessage(revealing: true) {
                Logger().info("\(object) \(optional) \(true, format: .answer) \(OSLogBoolFormat.truth == .truth)")
            }
            #expect(text == "12 (null) YES true")
            #expect(Set([OSLogBoolFormat.truth, .answer, .truth]).count == 2)
        }

        @Test @available(*, deprecated) func traceChecks() {
            let previous = OSLogSettings.minimumType
            defer { OSLogSettings.minimumType = previous }
            OSLogSettings.minimumType = .info
            #expect(!os_trace_debug_enabled())
            #expect(os_trace_info_enabled())
            #expect(!os_trace_type_enabled(UInt8(OS_TRACE_TYPE_DEBUG)))
            #expect(os_trace_type_enabled(UInt8(OS_TRACE_TYPE_RELEASE)))
        }
    }
}

#if os(Android)
import Dispatch
import Foundation
@_spi(Testing) @testable import OSLog
import Testing

private let isolatedCaptureRun = ProcessInfo.processInfo.environment["ANDROIDKIT_ISOLATED_JNI_TESTS"] == "1"

extension OSLogTests {
    // Overlapping captures that unwind out of order restore a stale capture buffer.
    // Use the device runner's short-lived service process so no later logger test inherits it.
    @Suite(.enabled(if: isolatedCaptureRun)) struct IsolatedServiceLifecycleTests {
        @Test func overlappingCapturesDoNotReplayEarlierMessagesWhenTheFirstScopeEnds() throws {
            let arguments = CommandLine.arguments
            try #require(arguments.contains("--no-parallel"))
            try #require(arguments.filter { $0 == "--filter" }.count == 1)
            let index = try #require(arguments.firstIndex(of: "--filter"))
            try #require(arguments.dropFirst(index + 1).first == "IsolatedServiceLifecycleTests")

            let entered = DispatchSemaphore(value: 0)
            let release = DispatchSemaphore(value: 0)
            let finished = DispatchSemaphore(value: 0)
            let last = _Locked<[_OSLogRecord]?>(nil)
            let logger = Logger(subsystem: "org.example.capture", category: "default")
            let first = _OSLogOutput.capturing {
                logger.notice("earlier")
                DispatchQueue.global().async {
                    defer { finished.signal() }
                    let records = _OSLogOutput.capturing {
                        logger.notice("later")
                        entered.signal()
                        _ = release.wait(timeout: .now() + 10)
                    }
                    last.current = records
                }
                #expect(entered.wait(timeout: .now() + 5) == .success)
            }
            release.signal()
            try #require(finished.wait(timeout: .now() + 5) == .success)
            #expect(first.map(\.message) == ["[default] later"])
            let second = try #require(last.current)
            #expect(second.isEmpty)
        }
    }
}
#endif

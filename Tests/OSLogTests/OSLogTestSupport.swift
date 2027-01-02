// The serialized parent suite every OSLog test belongs to (they share the global settings and the
// capture), and helpers for capturing what's written.

import Testing
@_spi(Testing) import OSLog

@Suite(.serialized) struct OSLogTests {}

/// Runs `body` with private values hidden and every level written, and returns what it logged.
func captured(revealing: Bool = false, minimumType: OSLogType = .debug, _ body: () throws -> Void) rethrows -> [_OSLogRecord] {
    let previousReveal = OSLogSettings.revealsPrivateValues
    let previousMinimum = OSLogSettings.minimumType
    OSLogSettings.revealsPrivateValues = revealing
    OSLogSettings.minimumType = minimumType
    defer {
        OSLogSettings.revealsPrivateValues = previousReveal
        OSLogSettings.minimumType = previousMinimum
    }
    return try _OSLogOutput.capturing(body)
}

/// The text (category prefix included) of the one message `body` logs.
func capturedMessage(revealing: Bool = false, _ body: () -> Void) -> String? {
    let records = captured(revealing: revealing, body)
    #expect(records.count == 1)
    return records.first?.message
}

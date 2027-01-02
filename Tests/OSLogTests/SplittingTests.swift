// Splitting long messages into logcat-sized entries on line and character boundaries.

import Testing
@_spi(Testing) import OSLog

extension OSLogTests {
    @Suite struct SplittingTests {
        @Test func shortMessagesAreOneEntry() {
            #expect(_OSLogOutput.split("hello", prefix: "[c] ", limit: 100) == ["[c] hello"])
        }

        @Test func splitsAtLineBreaksWhenTheyFit() {
            let pieces = _OSLogOutput.split("aaaa\nbbbb\ncccc", prefix: "", limit: 11)
            #expect(pieces == ["aaaa\nbbbb", "cccc"])
        }

        @Test func everyEntryHasThePrefixAndFits() {
            let message = String(repeating: "x", count: 250)
            let pieces = _OSLogOutput.split(message, prefix: "[cat] ", limit: 100)
            #expect(pieces.allSatisfy { $0.hasPrefix("[cat] ") && $0.utf8.count <= 100 })
            #expect(pieces.map { $0.dropFirst(6) }.joined() == message)
        }

        @Test func neverSplitsInsideACharacter() {
            // Each is 4 bytes in UTF-8; a family emoji is one character of several scalars.
            let message = String(repeating: "😀", count: 30) + String(repeating: "👨‍👩‍👧", count: 5)
            let pieces = _OSLogOutput.split(message, prefix: "", limit: 10)
            #expect(pieces.allSatisfy { $0.utf8.count <= 10 })
            #expect(pieces.joined() == message)
            #expect(pieces.first == "😀😀")
        }

        @Test func oversizedCharacterIsCutBetweenScalars() {
            let family = "👨‍👩‍👧‍👦" // 25 bytes, one character
            let pieces = _OSLogOutput.split(family, prefix: "", limit: 8)
            #expect(pieces.allSatisfy { $0.utf8.count <= 8 })
            #expect(pieces.joined() == family)
        }

        @Test func nulsAreReplaced() {
            #expect(_OSLogOutput.split("a\0b", prefix: "", limit: 100) == ["a\u{FFFD}b"])
        }

        @Test func longLoggerMessagesBecomeSeveralEntries() {
            let body = String(repeating: "0123456789", count: 1000)
            let records = captured {
                Logger(subsystem: "org.example.split", category: "big").info("\(body, privacy: .public)")
            }
            let entries = records.first?.entries ?? []
            #expect(entries.count == 3)
            #expect(entries.allSatisfy { $0.hasPrefix("[big] ") && $0.utf8.count + "org.example.split".utf8.count + 2 <= _OSLogOutput.maximumEntryBytes })
            #expect(entries.map { $0.dropFirst(6) }.joined() == body)
            #expect(records.first?.message == "[big] " + body)
        }

        @Test func crlfBreaksAreDropped() {
            #expect(_OSLogOutput.split("aaaaaaaaaa\r\nbbbbbbbbbb", prefix: "", limit: 15) == ["aaaaaaaaaa", "bbbbbbbbbb"])
        }

        @Test func prefixLongerThanTheLimitIsCut() {
            let pieces = _OSLogOutput.split("abcdefgh", prefix: "[pfx] ", limit: 8)
            #expect(pieces == ["[pfxabcd", "[pfxefgh"])
        }

        @Test func longCategoryEntriesStillFit() {
            let tag = "org.example.split"
            let category = String(repeating: "c", count: 5000)
            let records = captured { Logger(subsystem: tag, category: category).info("hello") }
            let entries = records.first?.entries ?? []
            #expect(!entries.isEmpty)
            #expect(entries.allSatisfy { $0.utf8.count + tag.utf8.count + 2 <= _OSLogOutput.maximumEntryBytes })
            #expect(entries.last?.hasSuffix("hello") == true)
        }
    }
}

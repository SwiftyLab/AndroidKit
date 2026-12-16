import Foundation
import FoundationNetworking
import CoreGraphics
import QuartzCore
import UIKitFoundationShims
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport

// MARK: - Text segmentation

extension _TK2 {
    /// `NSString.EnumerationOptions.byWords` and `.bySentences`, which Foundation on Linux and Android marks
    /// unavailable (its `NSString` can't enumerate them); TextKit 2's `enumerateSubstrings` takes them.
    static let byWords = NSString.EnumerationOptions(rawValue: 3)
    static let bySentences = NSString.EnumerationOptions(rawValue: 4)

    enum SegmentKind {
        case lines, paragraphs, composed, words, sentences

        init(_ options: NSString.EnumerationOptions) {
            switch options.rawValue & 0xFF {
            case 0: self = .lines
            case 1: self = .paragraphs
            case 3: self = .words
            case 4: self = .sentences
            default: self = .composed // composed characters, caret positions, deletion clusters
            }
        }
    }

    /// One paragraph's segments of a kind, in UTF-16 offsets: each one's own range and its enclosing range
    /// (with the space or separator after it), as `NSString.enumerateSubstrings` gives them.
    static func segments(_ text: String, _ kind: SegmentKind) -> [(substring: NSRange, enclosing: NSRange)] {
        let length = text.utf16.count
        let content = length - separatorLength(text)
        switch kind {
        case .lines, .paragraphs:
            return length == 0 ? [] : [(NSRange(location: 0, length: content), NSRange(location: 0, length: length))]
        case .composed:
            var result: [(NSRange, NSRange)] = []
            var offset = 0
            for c in text {
                let r = NSRange(location: offset, length: c.utf16.count)
                result.append((r, r))
                offset += r.length
            }
            return result
        case .words:
            let words = wordRuns(text)
            return words.enumerated().map { i, w in
                let next = i + 1 < words.count ? words[i + 1].location : length
                return (w, NSRange(location: w.location, length: next - w.location))
            }
        case .sentences:
            return sentences(text, content: content, length: length)
        }
    }

    private static func isWordCharacter(_ c: Character) -> Bool {
        c.isLetter || c.isNumber || c == "_" || (c.unicodeScalars.first?.properties.isAlphabetic ?? false)
    }

    /// Runs of letters and digits (with an apostrophe or a period between two of them, as in "don't" or "3.5").
    static func wordRuns(_ text: String) -> [NSRange] {
        var chars: [(location: Int, length: Int, character: Character, isWord: Bool)] = []
        var offset = 0
        for c in text {
            chars.append((offset, c.utf16.count, c, isWordCharacter(c)))
            offset += c.utf16.count
        }
        if chars.count > 2 {
            for i in 1..<(chars.count - 1) where !chars[i].isWord && chars[i - 1].isWord && chars[i + 1].isWord {
                let c = chars[i].character
                if c == "'" || c == "\u{2019}" || (c == "." && chars[i - 1].character.isNumber && chars[i + 1].character.isNumber) {
                    chars[i].isWord = true
                }
            }
        }
        var runs: [NSRange] = []
        var start: Int?
        for c in chars {
            if c.isWord { if start == nil { start = c.location } } else if let s = start {
                runs.append(NSRange(location: s, length: c.location - s))
                start = nil
            }
        }
        if let s = start { runs.append(NSRange(location: s, length: offset - s)) }
        return runs
    }

    /// The word at `offset`, the word just before it, or else the space between words around it.
    static func wordRange(in text: String, at offset: Int) -> NSRange {
        let words = wordRuns(text)
        if let w = words.first(where: { offset >= $0.location && offset < NSMaxRange($0) }) { return w }
        if let w = words.first(where: { NSMaxRange($0) == offset }) { return w }
        let content = text.utf16.count - separatorLength(text)
        let start = words.last(where: { NSMaxRange($0) <= offset }).map { NSMaxRange($0) } ?? 0
        let end = words.first(where: { $0.location > offset })?.location ?? content
        return NSRange(location: min(start, content), length: max(0, min(end, content) - min(start, content)))
    }

    private static func sentences(_ text: String, content: Int, length: Int) -> [(substring: NSRange, enclosing: NSRange)] {
        let chars = Array(text)
        var offsets: [Int] = []
        var o = 0
        for c in chars { offsets.append(o); o += c.utf16.count }
        offsets.append(o)
        let terminators: Set<Character> = [".", "!", "?", "\u{2026}", "\u{3002}"]
        let closers: Set<Character> = [".", "!", "?", "\u{2026}", "\"", "'", "\u{201D}", "\u{2019}", ")", "]"]
        var result: [(NSRange, NSRange)] = []
        var enclosingStart = 0
        var i = 0
        let n = chars.count
        while i < n && offsets[i] < content {
            guard terminators.contains(chars[i]) else { i += 1; continue }
            var j = i + 1
            while j < n, offsets[j] < content, closers.contains(chars[j]) { j += 1 }
            guard j >= n || offsets[j] >= content || chars[j].isWhitespace else { i = j; continue }
            let end = offsets[j]
            var k = j
            while k < n, offsets[k] < content, chars[k].isWhitespace { k += 1 }
            let enclosingEnd = k >= n || offsets[k] >= content ? length : offsets[k]
            result.append(sentence(chars, offsets, enclosingStart, end, enclosingEnd))
            enclosingStart = enclosingEnd
            i = k
        }
        if enclosingStart < content {
            result.append(sentence(chars, offsets, enclosingStart, content, length))
        } else if let last = result.popLast() {
            result.append((last.0, NSRange(location: last.1.location, length: length - last.1.location)))
        }
        return result
    }

    /// A sentence from `start` to `end` without its leading and trailing spaces, enclosed by `start..<enclosingEnd`.
    private static func sentence(_ chars: [Character], _ offsets: [Int], _ start: Int, _ end: Int, _ enclosingEnd: Int) -> (NSRange, NSRange) {
        var s = start, e = end
        if let i = offsets.firstIndex(of: s) {
            var i = i
            while i < chars.count, offsets[i] < e, chars[i].isWhitespace { i += 1; s = offsets[i] }
        }
        if let i = offsets.firstIndex(of: e) {
            var i = i
            while i > 0, offsets[i - 1] >= s, chars[i - 1].isWhitespace { i -= 1; e = offsets[i] }
        }
        return (NSRange(location: s, length: max(0, e - s)), NSRange(location: start, length: enclosingEnd - start))
    }
}

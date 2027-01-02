import Foundation
import CoreGraphics
import UIKitFoundationShims
import FoundationNetworking
import QuartzCore
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport

/// Text-unit boundaries for any `UITextInput`, from its plain text (`text(in:)`) and positions (offsets from
/// `beginningOfDocument`, in UTF-16 units). Characters are grapheme clusters; words are runs of letters and
/// digits (with inner apostrophes and hyphens); sentences end at `.`, `!`, `?` or `…` (with closing quotes and
/// brackets) followed by a space or the end of a paragraph; paragraphs end at line breaks; lines come from the
/// text input's caret rects, so they follow its wrapping.
@preconcurrency @MainActor open class UITextInputStringTokenizer: NSObject, UITextInputTokenizer {
    private weak var _textInput: (any UIResponder & UITextInput)?

    public init(textInput: any UIResponder & UITextInput) {
        _textInput = textInput
        super.init()
    }

    public override init() { super.init() }

    // MARK: The text

    @MainActor private struct Snapshot {
        let input: any UITextInput
        let text: NSString

        func offset(_ position: UITextPosition) -> Int {
            max(0, min(text.length, input.offset(from: input.beginningOfDocument, to: position)))
        }

        func position(_ offset: Int) -> UITextPosition? {
            input.position(from: input.beginningOfDocument, offset: max(0, min(text.length, offset)))
        }
    }

    private var snapshot: Snapshot? {
        guard let input = _textInput,
              let all = input.textRange(from: input.beginningOfDocument, to: input.endOfDocument) else { return nil }
        return Snapshot(input: input, text: (input.text(in: all) ?? "") as NSString)
    }

    // MARK: Units

    /// The units of a granularity, in order, as UTF-16 ranges.
    private func units(_ granularity: UITextGranularity, in s: Snapshot) -> [NSRange] {
        let text = s.text
        switch granularity {
        case .character:
            var out: [NSRange] = []
            var i = 0
            while i < text.length {
                let r = text.rangeOfComposedCharacterSequence(at: i)
                out.append(r)
                i = r.location + max(1, r.length)
            }
            return out
        case .word:
            return _Words.ranges(in: text, within: NSRange(location: 0, length: text.length))
        case .sentence:
            return Self.sentences(in: text)
        case .paragraph:
            return Self.paragraphs(in: text)
        case .line:
            return lines(in: s)
        case .document:
            return [NSRange(location: 0, length: text.length)]
        }
    }

    static func paragraphs(in text: NSString) -> [NSRange] {
        var out: [NSRange] = []
        var start = 0
        for i in 0..<text.length where text.character(at: i) == 10 || text.character(at: i) == 0x2029 {
            out.append(NSRange(location: start, length: i - start))
            start = i + 1
        }
        out.append(NSRange(location: start, length: text.length - start))
        return out
    }

    static func sentences(in text: NSString) -> [NSRange] {
        let enders: Set<unichar> = [46, 33, 63, 0x2026, 0x3002, 0xFF01, 0xFF1F] // . ! ? … 。！？
        let closers: Set<unichar> = [34, 39, 41, 93, 125, 0x2019, 0x201D, 0xBB] // " ' ) ] } ’ ” »
        var out: [NSRange] = []
        for p in paragraphs(in: text) {
            var start = p.location
            let end = p.location + p.length
            // Skip leading spaces.
            func skipSpaces(_ i: Int) -> Int {
                var i = i
                while i < end, let scalar = Unicode.Scalar(text.character(at: i)), scalar.properties.isWhitespace { i += 1 }
                return i
            }
            start = skipSpaces(start)
            var i = start
            while i < end {
                if enders.contains(text.character(at: i)) {
                    var j = i + 1
                    while j < end, enders.contains(text.character(at: j)) || closers.contains(text.character(at: j)) { j += 1 }
                    if j == end || Unicode.Scalar(text.character(at: j)).map({ $0.properties.isWhitespace }) == true {
                        if j > start { out.append(NSRange(location: start, length: j - start)) }
                        start = skipSpaces(j)
                        i = start
                        continue
                    }
                    i = j
                    continue
                }
                i += 1
            }
            if end > start { out.append(NSRange(location: start, length: end - start)) }
        }
        return out
    }

    /// Visual lines, from where the caret's rect moves down a line. Text inputs without caret geometry (a
    /// zero rect everywhere) get one line per paragraph.
    private func lines(in s: Snapshot) -> [NSRange] {
        var out: [NSRange] = []
        for p in Self.paragraphs(in: s.text) {
            var start = p.location
            var lastY: CGFloat?
            var i = p.location
            while i < p.location + p.length {
                let r = s.text.rangeOfComposedCharacterSequence(at: i)
                if let pos = s.position(i) {
                    let y = s.input.caretRect(for: pos).minY
                    if let lastY, y > lastY + 0.5, i > start {
                        out.append(NSRange(location: start, length: i - start))
                        start = i
                    }
                    lastY = y
                }
                i = r.location + max(1, r.length)
            }
            out.append(NSRange(location: start, length: p.location + p.length - start))
        }
        return out
    }

    private static func isForward(_ direction: UITextDirection) -> Bool {
        switch direction.rawValue {
        case UITextStorageDirection.forward.rawValue, UITextLayoutDirection.right.rawValue, UITextLayoutDirection.down.rawValue: return true
        default: return false
        }
    }

    // MARK: UITextInputTokenizer

    open func isPosition(_ position: UITextPosition, atBoundary granularity: UITextGranularity, inDirection direction: UITextDirection) -> Bool {
        guard let s = snapshot else { return false }
        let o = s.offset(position)
        let forward = Self.isForward(direction)
        if granularity == .character { return o == s.text.length || s.text.rangeOfComposedCharacterSequence(at: o).location == o }
        return units(granularity, in: s).contains { forward ? $0.location + $0.length == o : $0.location == o }
    }

    open func isPosition(_ position: UITextPosition, withinTextUnit granularity: UITextGranularity, inDirection direction: UITextDirection) -> Bool {
        guard let s = snapshot else { return false }
        let o = s.offset(position)
        let forward = Self.isForward(direction)
        return units(granularity, in: s).contains { u in
            forward ? (u.location <= o && o < u.location + u.length) : (u.location < o && o <= u.location + u.length)
        }
    }

    open func position(from position: UITextPosition, toBoundary granularity: UITextGranularity, inDirection direction: UITextDirection) -> UITextPosition? {
        guard let s = snapshot else { return nil }
        let o = s.offset(position)
        let all = units(granularity, in: s)
        if Self.isForward(direction) {
            guard let end = all.map({ $0.location + $0.length }).first(where: { $0 > o }) else { return nil }
            return s.position(end)
        } else {
            guard let start = all.map(\.location).last(where: { $0 < o }) else { return nil }
            return s.position(start)
        }
    }

    open func rangeEnclosingPosition(_ position: UITextPosition, with granularity: UITextGranularity, inDirection direction: UITextDirection) -> UITextRange? {
        guard let s = snapshot else { return nil }
        let o = s.offset(position)
        let forward = Self.isForward(direction)
        let all = units(granularity, in: s)
        let hit = all.first { u in
            forward ? (u.location <= o && o < u.location + u.length) : (u.location < o && o <= u.location + u.length)
        } ?? (granularity == .paragraph || granularity == .line || granularity == .document
              ? all.first { $0.location <= o && o <= $0.location + $0.length } : nil)
        guard let hit, let a = s.position(hit.location), let b = s.position(hit.location + hit.length) else { return nil }
        return s.input.textRange(from: a, to: b)
    }

    // MARK: @generated stubs begin UITextInputStringTokenizer
    // MARK: @generated stubs end
}

import Foundation

// Foundation's `NSAttributedString` outside Apple's platforms crashes when two threads read one's attributes at
// once, even if nobody changes it. Apps share such strings between threads (measuring off the main thread what a
// label then shows), so UIKit reads the strings it's given through these, one at a time.

/// Recursive, as a subclass's `attributes(at:effectiveRange:)` may measure text. Held only while Foundation (or
/// that subclass) is asked for attributes, never while fonts load or text is laid out.
let _attributedStringReadLock = NSRecursiveLock()
private let readLock = _attributedStringReadLock

extension NSAttributedString {
    struct _Run {
        var attributes: [NSAttributedString.Key: Any]
        var range: NSRange
    }

    /// The whole string's attribute runs.
    var _runs: [_Run] {
        readLock.lock()
        defer { readLock.unlock() }
        var runs: [_Run] = []
        enumerateAttributes(in: NSRange(location: 0, length: length), options: []) { attributes, range, _ in
            runs.append(_Run(attributes: attributes, range: range))
        }
        return runs
    }

    /// Runs `body`, which has Foundation read this string's attributes.
    func _whileReading<R>(_ body: () throws -> R) rethrows -> R {
        readLock.lock()
        defer { readLock.unlock() }
        return try body()
    }

    /// A copy that's the caller's alone.
    func _ownCopy() -> NSMutableAttributedString {
        readLock.lock()
        defer { readLock.unlock() }
        return NSMutableAttributedString(attributedString: self)
    }

    /// `_ownCopy()`, for callers that hand it out: an app can't change it by casting.
    func _ownImmutableCopy() -> NSAttributedString { _whileReading { NSAttributedString(attributedString: self) } }

    /// `attributedSubstring(from:)`, for a string other threads may be reading.
    func _ownSubstring(from range: NSRange) -> NSAttributedString {
        readLock.lock()
        defer { readLock.unlock() }
        return attributedSubstring(from: range)
    }

    static func _equal(_ a: NSAttributedString?, _ b: NSAttributedString?) -> Bool {
        guard let a, let b else { return a === b }
        if a === b { return true }
        readLock.lock()
        defer { readLock.unlock() }
        return a.isEqual(to: b)
    }
}

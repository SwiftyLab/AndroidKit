import Foundation
import UIKitFoundationShims

/// A small stand-in for `NSDataDetector` (which swift-corelibs-foundation doesn't have): finds web links,
/// email addresses and phone numbers in plain text, for `UITextView.dataDetectorTypes`. Addresses, dates,
/// flight and tracking numbers, money and physical values aren't detected.
enum _LinkDetector {
    nonisolated(unsafe) private static let url = try! NSRegularExpression(
        pattern: #"\b(?:(?:https?|ftp)://|www\.)[^\s<>"]+"#, options: [.caseInsensitive])
    nonisolated(unsafe) private static let email = try! NSRegularExpression(
        pattern: #"\b[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}\b"#, options: [.caseInsensitive])
    nonisolated(unsafe) private static let phone = try! NSRegularExpression(
        pattern: #"(?<![\w+])\+?\(?\d[\d\s().-]{5,}\d(?!\w)"#, options: [])

    /// The links found in `string`, by range, for the detector types asked for.
    static func links(in string: String, types: UIDataDetectorTypes) -> [(range: NSRange, url: URL)] {
        let ns = string as NSString
        let full = NSRange(location: 0, length: ns.length)
        var found: [(range: NSRange, url: URL)] = []
        func taken(_ r: NSRange) -> Bool { found.contains { NSIntersectionRange($0.range, r).length > 0 } }
        if types.contains(.link) {
            for m in url.matches(in: string, range: full) {
                var r = m.range
                // Sentence punctuation after a link isn't part of it.
                while r.length > 0, let last = Unicode.Scalar(ns.character(at: NSMaxRange(r) - 1)),
                      ".,;:!?)]}'\"".unicodeScalars.contains(last) {
                    r.length -= 1
                }
                var s = ns.substring(with: r)
                if !s.contains("://") { s = "http://" + s }
                if r.length > 0, let u = URL(string: s) { found.append((r, u)) }
            }
            for m in email.matches(in: string, range: full) where !taken(m.range) {
                if let u = URL(string: "mailto:" + ns.substring(with: m.range)) { found.append((m.range, u)) }
            }
        }
        if types.contains(.phoneNumber) {
            for m in phone.matches(in: string, range: full) where !taken(m.range) {
                let text = ns.substring(with: m.range)
                let digits = text.filter { $0.isASCII && $0.isNumber }
                guard digits.count >= 7, digits.count <= 15 else { continue }
                let number = (text.hasPrefix("+") ? "+" : "") + digits
                if let u = URL(string: "tel:" + number) { found.append((m.range, u)) }
            }
        }
        return found.sorted { $0.range.location < $1.range.location }
    }
}

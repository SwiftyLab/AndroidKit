import Foundation

/// Rewrites Swift source so it compiles without the ObjC runtime and so generated code can reach its outlets:
///
/// - `@IBOutlet` is removed: without ObjC interop an outlet of class type is a compile error ("'@IBOutlet'
///   property cannot have non-'@objc' class type"). What's left is a plain stored property, which the code
///   generated from the document sets.
/// - `@IBAction` is removed from methods that don't take exactly one argument (`tap()`, `tap(_:forEvent:)`),
///   which Swift rejects without the ObjC runtime ("@IBAction methods must have 1 argument"). The generated
///   code calls them directly, so nothing else changes.
/// - `private` and `fileprivate` on outlets, `@IBInspectable` properties, `@IBAction` and `@IBSegueAction`
///   methods are removed (the declarations become internal), as the generated code lives in other files of the
///   module, and sets inspectable properties where iOS uses key-value coding. Those in a `private` or
///   `fileprivate` extension move to an extension of the same type without the modifier, written after it (or,
///   when they're all the extension has, the extension loses its `private`): `internal` on them would conflict
///   with the extension's access, which Swift warns about, and builds that treat warnings as errors reject. One
///   that can't be moved as a whole (inside an `#if` in the extension, or sharing a line with other code) gets
///   `internal` instead.
///
/// Other `@IBAction`s, `@IBSegueAction`, `@IBInspectable` and `@IBDesignable` compile on Linux and Android as
/// they are and stay. Comments and string literals are left alone.
///
/// With `keepingAttributesIf: "_runtime(_ObjC)"`, the attributes that would be removed are kept for the
/// platforms where the condition holds, inside `#if` (on lines of their own, before the declaration's other
/// attributes), so the same file still connects to its nibs on iOS. A declaration that doesn't start its line
/// gets its attributes removed instead.
public enum OutletStripper {
    public struct Result {
        public var text: String
        public var outlets = 0
        public var madeInternal = 0
        /// `@IBAction`s removed from methods without exactly one argument.
        public var actions = 0
        public var changed: Bool { outlets > 0 || madeInternal > 0 || actions > 0 }
    }

    private static let modifier = #"(?:weak|unowned(?:\((?:safe|unsafe)\))?|lazy|final|override|dynamic|nonisolated(?:\(unsafe\))?|public|internal|open|package|private(?:\(set\))?|fileprivate(?:\(set\))?|static|class|@[A-Za-z_][A-Za-z0-9_]*(?:\([^)]*\))?)"#

    public static func rewrite(_ source: String, keepingAttributesIf condition: String? = nil) -> Result {
        var result = Result(text: "")
        // Comments and string literals are masked (kept the same length), so declarations are found in code
        // only while a parameter's default string can't hide its commas or parentheses.
        var masked = ""
        for (isCode, chunk) in segments(source) {
            if isCode {
                masked += chunk
            } else {
                let fill: Character = chunk.hasPrefix("\"") ? "_" : " "
                masked += String(repeating: fill, count: (chunk as NSString).length)
            }
        }
        let original = source as NSString
        let ns = masked as NSString
        guard ns.length == original.length else { result.text = source; return result }

        let pattern = #"((?:"# + modifier + #"\s+)*)(var|let|func)\b"#
        let extensionPattern = #"((?:@[A-Za-z_][A-Za-z0-9_.]*(?:\([^)]*\))?\s+)*)\b(?:file)?private\s+(extension\b)[^{}]*\{"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let extensionRegex = try? NSRegularExpression(pattern: extensionPattern) else {
            result.text = source
            return result
        }
        let all = NSRange(location: 0, length: ns.length)
        // `private extension` and `fileprivate extension` bodies, by their opening braces.
        var privateExtensions: [Int: PrivateExtension] = [:]
        for match in extensionRegex.matches(in: masked, range: all) {
            let open = match.range.location + match.range.length - 1
            let start = match.range(at: 1).location
            let keyword = NSRange(location: start + match.range(at: 1).length, length: match.range(at: 2).location - start - match.range(at: 1).length)
            privateExtensions[open] = PrivateExtension(
                start: start, keyword: keyword, open: open, close: closingBrace(of: open, in: ns),
                indent: indentation(before: start, in: original) ?? ""
            )
        }
        // For each position, the private extension it's directly in: brace depth, with each level's extension.
        var stack: [Int?] = []
        var scanned = 0
        func privateExtension(at location: Int) -> Int? {
            while scanned < location {
                switch ns.character(at: scanned) {
                case 0x7B: stack.append(privateExtensions[scanned] == nil ? nil : scanned)  // {
                case 0x7D: _ = stack.popLast()                                              // }
                default: break
                }
                scanned += 1
            }
            return stack.last ?? nil
        }

        var edits: [(NSRange, String)] = []
        /// The members to move out of each private extension, by its opening brace: their ranges, and their text
        /// as rewritten.
        var moves: [Int: [(NSRange, String)]] = [:]
        for match in regex.matches(in: masked, range: all) {
            let prefixRange = match.range(at: 1)
            guard prefixRange.length > 0 else { continue }
            let prefix = ns.substring(with: prefixRange)
            // A comment between the attributes: left alone.
            guard prefix == original.substring(with: prefixRange) else { continue }
            let isOutlet = prefix.contains("@IBOutlet")
            let isAction = prefix.contains("@IBAction") || prefix.contains("@IBSegueAction")
            let isInspectable = prefix.contains("@IBInspectable") && ns.substring(with: match.range(at: 2)) == "var"
            guard isOutlet || isAction || isInspectable else { continue }
            var rewritten = prefix
            /// The attributes taken out, which `condition` keeps.
            var removed: [String] = []
            func remove(_ pattern: String) {
                guard let regex = try? NSRegularExpression(pattern: pattern) else { return }
                let current = rewritten as NSString
                for found in regex.matches(in: rewritten, range: NSRange(location: 0, length: current.length)) {
                    removed.append(current.substring(with: found.range(at: 1)))
                }
                rewritten = regex.stringByReplacingMatches(
                    in: rewritten, range: NSRange(location: 0, length: current.length), withTemplate: ""
                )
            }
            if isOutlet {
                remove(#"(@IBOutletCollection(?:\([^)]*\))?)\s*"#)
                remove(#"(@IBOutlet)\b\s*"#)
                result.outlets += 1
            }
            if prefix.contains("@IBAction"), ns.substring(with: match.range(at: 2)) == "func",
               argumentCount(after: match.range.location + match.range.length, in: ns) != 1 {
                remove(#"(@IBAction)\b\s*"#)
                result.actions += 1
            }
            let before = rewritten
            rewritten = rewritten.replacingOccurrences(of: #"\b(?:file)?private(?:\(set\))?\s+"#, with: "", options: .regularExpression)
            // A member of a private extension is file-private unless it says otherwise: it moves to an extension
            // without the modifier, or else gets `internal` (which Swift honors, with a warning that it conflicts
            // with the extension's access).
            var move: (Int, NSRange)?
            if let open = privateExtension(at: match.range.location),
               rewritten.range(of: #"\b(?:internal|public|open|package)\b"#, options: .regularExpression) == nil {
                if let ext = privateExtensions[open], ext.close != nil,
                   let range = memberRange(prefix: prefixRange, keywordEnd: match.range.location + match.range.length, in: ext, masked: ns, original: original) {
                    move = (open, range)
                } else {
                    rewritten += "internal "
                }
            }
            if rewritten != before || move != nil { result.madeInternal += 1 }
            if let condition, !removed.isEmpty, let indent = indentation(before: prefixRange.location, in: original) {
                rewritten = "#if \(condition)\n" + removed.map { indent + $0 + "\n" }.joined() + indent + "#endif\n" + indent
                    + rewritten
            }
            if let (open, range) = move {
                let head = original.substring(with: NSRange(location: range.location, length: prefixRange.location - range.location))
                let tailStart = prefixRange.location + prefixRange.length
                let tail = original.substring(with: NSRange(location: tailStart, length: range.location + range.length - tailStart))
                moves[open, default: []].append((range, head + rewritten + tail))
            } else {
                edits.append((prefixRange, rewritten))
            }
        }
        for (open, members) in moves {
            guard let ext = privateExtensions[open], let close = ext.close else { continue }
            // When nothing else is left in the extension (comments aside), it loses its `private` instead.
            var rest = ns.substring(with: NSRange(location: open + 1, length: close - open - 1)) as NSString
            for (range, _) in members.reversed() {
                rest = rest.replacingCharacters(in: NSRange(location: range.location - open - 1, length: range.length), with: "") as NSString
            }
            if (rest as String).allSatisfy(\.isWhitespace) {
                edits.append((ext.keyword, ""))
                edits += members
                continue
            }
            // Members with only blank lines between them go as one.
            var runs: [NSRange] = []
            for (range, _) in members {
                if let last = runs.last, last.location + last.length <= range.location,
                   isBlank(original.substring(with: NSRange(location: last.location + last.length, length: range.location - last.location - last.length))) {
                    runs[runs.count - 1] = NSRange(location: last.location, length: range.location + range.length - last.location)
                } else {
                    runs.append(range)
                }
            }
            var removedUpTo = open + 1
            for run in runs {
                let removed = removal(of: run, in: ext, after: removedUpTo, text: original)
                edits.append((removed, ""))
                removedUpTo = removed.location + removed.length
            }
            let header = original.substring(with: NSRange(location: ext.start, length: open + 1 - ext.start)) as NSString
            let plain = header.replacingCharacters(in: NSRange(location: ext.keyword.location - ext.start, length: ext.keyword.length), with: "")
            let added = "\n\n" + ext.indent + plain + "\n" + members.map(\.1).joined(separator: "\n") + ext.indent + "}"
            edits.append((NSRange(location: close + 1, length: 0), added))
        }
        var text = source
        for (range, replacement) in edits.sorted(by: { $0.0.location > $1.0.location }) {
            text = (text as NSString).replacingCharacters(in: range, with: replacement)
        }
        result.text = text
        return result
    }

    /// A `private` or `fileprivate` extension: where it starts (with its attributes), its access keyword with the
    /// space after it, its braces and its indentation.
    struct PrivateExtension {
        var start: Int
        var keyword: NSRange
        var open: Int
        var close: Int?
        var indent: String
    }

    /// The `}` that closes the `{` at `open`, in masked text.
    static func closingBrace(of open: Int, in text: NSString) -> Int? {
        var depth = 0
        var i = open
        while i < text.length {
            switch text.character(at: i) {
            case 0x7B: depth += 1
            case 0x7D:
                depth -= 1
                if depth == 0 { return i }
            default: break
            }
            i += 1
        }
        return nil
    }

    /// The lines of a member of `ext` that can move: from the comment lines just above it to the end of the line its
    /// body ends on. Nil when it doesn't start its line, its body shares its last line with other code, or it's
    /// inside an `#if` of the extension.
    static func memberRange(prefix: NSRange, keywordEnd: Int, in ext: PrivateExtension, masked: NSString, original: NSString) -> NSRange? {
        guard let indent = indentation(before: prefix.location, in: original) else { return nil }
        var start = prefix.location - (indent as NSString).length
        guard start > ext.open else { return nil }
        // Comment lines directly above (blank once masked, but not in the original).
        while start > ext.open + 1 {
            let previous = lineRange(endingBefore: start, in: masked)
            guard previous.location > ext.open,
                  isBlank(masked.substring(with: previous)), !isBlank(original.substring(with: previous)) else { break }
            start = previous.location
        }
        // The body: the first `{` outside parentheses and brackets, to its `}`.
        var i = keywordEnd
        var depth = 0
        var bodyEnd: Int?
        while i < masked.length, bodyEnd == nil {
            switch masked.character(at: i) {
            case 0x28, 0x5B: depth += 1
            case 0x29, 0x5D: depth -= 1
            case 0x7B where depth == 0: bodyEnd = closingBrace(of: i, in: masked).map { $0 + 1 }
            case 0x7D where depth == 0: return nil
            default: break
            }
            i += 1
        }
        guard var end = bodyEnd, end <= ext.close ?? 0 else { return nil }
        while end < masked.length, masked.character(at: end) != 0x0A {
            guard masked.character(at: end) == 0x20 || masked.character(at: end) == 0x09 || masked.character(at: end) == 0x0D else {
                return nil
            }
            end += 1
        }
        guard end < masked.length else { return nil }
        end += 1
        // Inside an `#if` of the extension, it can't leave it.
        var conditions = 0
        for line in masked.substring(with: NSRange(location: ext.open + 1, length: start - ext.open - 1)).split(separator: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("#if") { conditions += 1 } else if trimmed.hasPrefix("#endif") { conditions -= 1 }
        }
        guard conditions == 0 else { return nil }
        return NSRange(location: start, length: end - start)
    }

    /// What to remove for a member that moves: its lines, with a blank line next to them where it would leave two, or
    /// one next to a brace. Not before `limit`, where the previous removal ends.
    static func removal(of range: NSRange, in ext: PrivateExtension, after limit: Int, text: NSString) -> NSRange {
        var start = range.location, end = range.location + range.length
        let previous = start > limit ? lineRange(endingBefore: start, in: text) : nil
        let previousBlank = previous.map { $0.location >= limit && isBlank(text.substring(with: $0)) } ?? false
        let previousOpens = previous.map { $0.location <= ext.open } ?? false
        let next = text.lineRange(for: NSRange(location: min(end, text.length), length: 0))
        let nextBlank = end < text.length && isBlank(text.substring(with: next))
        let nextCloses = end <= ext.close ?? 0 && next.location + next.length > ext.close ?? 0
        if nextBlank && (previousBlank || previousOpens) {
            end = next.location + next.length
        } else if previousBlank && nextCloses, let previous {
            start = previous.location
        }
        return NSRange(location: start, length: end - start)
    }

    /// The line before the one starting at `location`, with its newline.
    static func lineRange(endingBefore location: Int, in text: NSString) -> NSRange {
        text.lineRange(for: NSRange(location: max(0, location - 1), length: 0))
    }

    static func isBlank(_ line: String) -> Bool {
        line.allSatisfy(\.isWhitespace)
    }

    /// The spaces and tabs between the start of the line and `location`, or nil when something else comes first.
    static func indentation(before location: Int, in text: NSString) -> String? {
        var start = location
        while start > 0 {
            let c = text.character(at: start - 1)
            if c == 0x0A || c == 0x0D { break }
            guard c == 0x20 || c == 0x09 else { return nil }
            start -= 1
        }
        return text.substring(with: NSRange(location: start, length: location - start))
    }

    /// How many parameters the function declared after `location` (its name, then the parameter list) takes.
    static func argumentCount(after location: Int, in text: NSString) -> Int? {
        var i = location
        while i < text.length, text.character(at: i) != 0x28 /* ( */ { i += 1 }
        guard i < text.length else { return nil }
        var depth = 0
        var commas = 0
        var sawContent = false
        var previous: unichar = 0
        while i < text.length {
            let c = text.character(at: i)
            defer { previous = c }
            if c == 0x3E && previous == 0x2D { i += 1; continue }  // the > of ->
            switch c {
            case 0x28, 0x5B, 0x3C: depth += 1          // ( [ <
            case 0x29, 0x5D, 0x3E:                     // ) ] >
                depth -= 1
                if depth == 0 { return sawContent ? commas + 1 : 0 }
            case 0x2C where depth == 1: commas += 1    // ,
            case 0x20, 0x0A, 0x09, 0x0D: break
            default: if depth >= 1 { sawContent = true }
            }
            i += 1
        }
        return nil
    }

    /// Splits source into code and non-code (comments, string literals), in order.
    static func segments(_ s: String) -> [(Bool, String)] {
        var out: [(Bool, String)] = []
        var current = ""
        var i = s.startIndex
        func flush(_ isCode: Bool) {
            if !current.isEmpty { out.append((isCode, current)); current = "" }
        }
        func hasPrefix(_ p: String, at idx: String.Index) -> Bool { s[idx...].hasPrefix(p) }
        while i < s.endIndex {
            if hasPrefix("//", at: i) {
                flush(true)
                let end = s[i...].firstIndex(of: "\n") ?? s.endIndex
                out.append((false, String(s[i..<end])))
                i = end
            } else if hasPrefix("/*", at: i) {
                flush(true)
                var depth = 0
                var j = i
                while j < s.endIndex {
                    if hasPrefix("/*", at: j) { depth += 1; j = s.index(j, offsetBy: 2); continue }
                    if hasPrefix("*/", at: j) { depth -= 1; j = s.index(j, offsetBy: 2); if depth == 0 { break }; continue }
                    j = s.index(after: j)
                }
                out.append((false, String(s[i..<j])))
                i = j
            } else if s[i] == "\"" {
                flush(true)
                let delimiter = hasPrefix("\"\"\"", at: i) ? "\"\"\"" : "\""
                var j = s.index(i, offsetBy: delimiter.count)
                while j < s.endIndex {
                    if s[j] == "\\" { j = s.index(j, offsetBy: 2, limitedBy: s.endIndex) ?? s.endIndex; continue }
                    if hasPrefix(delimiter, at: j) { j = s.index(j, offsetBy: delimiter.count); break }
                    j = s.index(after: j)
                }
                out.append((false, String(s[i..<j])))
                i = j
            } else {
                current.append(s[i])
                i = s.index(after: i)
            }
        }
        flush(true)
        return out
    }
}

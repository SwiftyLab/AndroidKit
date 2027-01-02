// Objective-C style method names, worked out the way the Swift compiler names `@objc` members, so a selector
// built on Android has the same name as on iOS (and matches names typed as strings, such as "copy:").

/// Builds selector names from Swift declaration names.
enum SelectorNaming {
    /// Words that make the compiler leave out "With" when they start the first argument label or end the base
    /// name: `move(to:)` is "moveTo:" and `moveTo(point:)` "moveToPoint:", while `move(point:)` is
    /// "moveWithPoint:". Checked on Xcode's compiler, word by word.
    static let prepositions: Set<String> = [
        "above", "after", "along", "alongside", "as", "at", "before", "below", "by", "following", "for", "from",
        "given", "in", "including", "inside", "into", "matching", "of", "on", "passing", "preceding", "since", "to",
        "until", "using", "via", "when", "with", "within",
    ]

    /// The name of a method with base name `base` and argument labels `labels` (nil or "_" for none):
    /// `f()` is "f", `f(_:)` "f:", `f(bar:)` "fWithBar:", `f(to:)` "fTo:", `fAt(bar:)` "fAtBar:",
    /// `f(_:bar:)` "f:bar:".
    static func method(base: String, labels: [String?]) -> String {
        let labels = labels.map { label -> String in
            guard let label, label != "_" else { return "" }
            return unescaped(label)
        }
        let base = unescaped(base)
        guard let first = labels.first else { return base }
        var name = base
        if !first.isEmpty {
            if !prepositions.contains(firstWord(of: first).lowercased()),
               !prepositions.contains(lastWord(of: base).lowercased()) {
                name += "With"
            }
            name += sentenceCased(first)
        }
        name += ":"
        for label in labels.dropFirst() { name += label + ":" }
        return name
    }

    /// The getter's name, which is the property's name.
    static func getter(_ property: String) -> String { unescaped(property) }

    /// The setter's name: "set", the property name with its first letter capitalised, and a colon.
    static func setter(_ property: String) -> String { "set" + sentenceCased(unescaped(property)) + ":" }

    /// `name` without the backticks that let a keyword be used as a name.
    static func unescaped(_ name: String) -> String {
        name.count > 1 && name.hasPrefix("`") && name.hasSuffix("`") ? String(name.dropFirst().dropLast()) : name
    }

    /// `word` with its first character upper-cased if it's an ASCII letter (as the compiler does: "iOS" becomes
    /// "IOS", "é" stays as it is).
    static func sentenceCased(_ word: String) -> String {
        guard let first = word.unicodeScalars.first, ("a"..."z").contains(first) else { return word }
        return String(first).uppercased() + String(word.unicodeScalars.dropFirst())
    }

    /// The first camel-case word of an identifier: "forKey" gives "for", "for_x" "for", "URLFor" "URL",
    /// "Into" "Into". A leading underscore makes the whole identifier one word.
    static func firstWord(of identifier: String) -> String {
        let scalars = Array(identifier.unicodeScalars)
        guard let first = scalars.first, first != "_" else { return identifier }
        func isUpper(_ s: Unicode.Scalar) -> Bool { ("A"..."Z").contains(s) }
        func isLower(_ s: Unicode.Scalar) -> Bool { ("a"..."z").contains(s) }
        var end = 1
        if isUpper(first) {
            // An acronym runs until the last capital before a lower-case letter ("URLFor" -> "URL").
            while end < scalars.count, isUpper(scalars[end]) { end += 1 }
            if end > 1, end < scalars.count, isLower(scalars[end]) { end -= 1 }
            if end == 1 { while end < scalars.count, isLower(scalars[end]) { end += 1 } }
        } else {
            while end < scalars.count, !isUpper(scalars[end]), scalars[end] != "_" { end += 1 }
        }
        var word = String.UnicodeScalarView()
        word.append(contentsOf: scalars[..<end])
        return String(word)
    }

    /// The last camel-case word of an identifier: "scrollTo" gives "To", "handleWith" "With", "loadURL" "URL",
    /// "scroll_to" "to", "at" "at".
    static func lastWord(of identifier: String) -> String {
        let scalars = Array(identifier.unicodeScalars)
        guard let last = scalars.last, last != "_" else { return identifier }
        func isUpper(_ s: Unicode.Scalar) -> Bool { ("A"..."Z").contains(s) }
        var start = scalars.count - 1
        if isUpper(last) {
            // An acronym at the end ("loadURL" -> "URL").
            while start > 0, isUpper(scalars[start - 1]) { start -= 1 }
        } else {
            while start > 0, !isUpper(scalars[start - 1]), scalars[start - 1] != "_" { start -= 1 }
            // The capital that starts the word belongs to it.
            if start > 0, isUpper(scalars[start - 1]) { start -= 1 }
        }
        var word = String.UnicodeScalarView()
        word.append(contentsOf: scalars[start...])
        return String(word)
    }
}

import Foundation

/// A declaration reduced to what decides overriding: name, parameter types and result, without
/// attributes, modifiers or default arguments.
enum Signature {
    static let noise = ["@MainActor ", "nonisolated ", "convenience ", "required ", "open ", "public ", "final ",
                        "override ", "@discardableResult ", "weak ", "unowned(unsafe) ", "class ", "static ",
                        "@preconcurrency ", "mutating ", "dynamic ", "optional ", "@objc ", "@NSCopying "]

    static func of(_ s: Symbol) -> String {
        var t = Declaration(s).externalText
        for n in noise { t = t.replacingOccurrences(of: n, with: "") }
        t = t.replacingOccurrences(of: "init?", with: "init").replacingOccurrences(of: "init!", with: "init")
        t = t.replacingOccurrences(of: "let ", with: "var ")
        return stripDefaults(t).replacingOccurrences(of: " ", with: "")
    }

    static func withoutResult(_ s: Symbol) -> String {
        let sig = of(s)
        guard let arrow = topLevelArrow(sig) else { return sig }
        return String(sig[..<arrow])
    }

    private static func topLevelArrow(_ t: String) -> String.Index? {
        var depth = 0
        var i = t.startIndex
        while i < t.endIndex {
            let c = t[i]
            if c == "(" || c == "<" || c == "[" { depth += 1 }
            if c == ")" || c == "]" { depth -= 1 }
            if c == ">" {
                if i > t.startIndex && t[t.index(before: i)] == "-" {
                    if depth == 0 { return t.index(before: i) }
                } else {
                    depth -= 1
                }
            }
            i = t.index(after: i)
        }
        return nil
    }

    /// Removes ` = value` default arguments from a declaration's parameter clause.
    static func stripDefaults(_ text: String) -> String {
        var out = ""
        var depth = 0
        var skipping = false
        var skipDepth = 0
        var chars = Array(text)
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if skipping {
                if c == "(" || c == "[" || c == "{" { skipDepth += 1 }
                if c == ")" || c == "]" || c == "}" {
                    if skipDepth == 0 { skipping = false; depth -= 1; out.append(c); i += 1; continue }
                    skipDepth -= 1
                }
                if c == "," && skipDepth == 0 { skipping = false; out.append(c) }
                i += 1
                continue
            }
            if c == "(" { depth += 1 }
            if c == ")" { depth -= 1 }
            if depth >= 1, c == " ", i + 2 < chars.count, chars[i + 1] == "=", chars[i + 2] == " " {
                skipping = true
                skipDepth = 0
                i += 3
                continue
            }
            out.append(c)
            i += 1
        }
        chars = []
        return out
    }
}

import Foundation

/// Turns a symbol's declaration fragments into Swift source that compiles without the ObjC runtime.
struct Declaration {
    /// The declaration without accessor block, access modifier or body, e.g.
    /// `@MainActor func layoutIfNeeded()` or `var frame: CGRect`.
    var text: String
    /// `text` without internal parameter names, for comparing signatures.
    var externalText: String = ""
    /// The accessor block that followed a property or subscript, e.g. `{ get set }`.
    var accessors: String?

    static let droppedAttributes: Set<String> = [
        "@objc", "@preconcurrency", "@NSCopying", "@nonobjc", "@IBOutlet", "@IBAction", "@IBInspectable",
        "@GKInspectable", "@_hasMissingDesignatedInitializers", "@usableFromInline", "@inlinable",
        "@_alwaysEmitIntoClient", "@backDeployed", "@frozen",
    ]
    /// Attributes spelled with their arguments in one fragment: `@export(implementation)`, `@backDeployed(before: …)`.
    static let droppedAttributePrefixes = ["@export(", "@backDeployed(", "@_originallyDefinedIn(", "@_spi("]
    static let droppedKeywords: Set<String> = ["optional", "dynamic"]

    /// Type names a UIKit nested type shadows (e.g. `UIAccessibility.Notification` hides Foundation's
    /// `Notification`); references to the outer type get its module prefix.
    nonisolated(unsafe) static var shadowedNames: Set<String> = []
    /// Top-level type names an AndroidKit module declares that Android's SDK declares too (Security's
    /// `tls_ciphersuite_t` and Linux FoundationNetworking's), mapped to that module: references get its prefix,
    /// since an unqualified one is ambiguous wherever both are imported.
    nonisolated(unsafe) static var moduleQualifiedNames: [String: String] = [:]

    init(_ symbol: Symbol) {
        var parts: [String] = []
        var external: [String] = []
        var internalNames = Set<String>()
        var fragments = symbol.declarationFragments[...]
        while let f = fragments.popFirst() {
            // Some attributes come as a text fragment of their own, arguments and line break included.
            if f.kind == "text", Self.droppedAttributePrefixes.contains(where: { f.spelling.hasPrefix($0) }) { continue }
            if f.kind == "attribute" {
                var spelling = f.spelling.trimmingCharacters(in: .whitespaces)
                if spelling == "@", let next = fragments.first, next.kind == "attribute" || next.kind == "typeIdentifier" {
                    spelling += next.spelling
                    fragments.removeFirst()
                }
                if Self.droppedAttributes.contains(spelling) || Self.droppedAttributePrefixes.contains(where: { spelling.hasPrefix($0) }) {
                    // Skip an argument list such as @objc(name) and the following space.
                    if let next = fragments.first, next.kind == "text", next.spelling.hasPrefix("(") {
                        fragments.removeFirst()
                    }
                    if let next = fragments.first, next.kind == "text", next.spelling.trimmingCharacters(in: .whitespaces).isEmpty {
                        fragments.removeFirst()
                    }
                    continue
                }
                parts.append(f.spelling == "@" ? spelling : f.spelling)
                continue
            }
            if f.kind == "typeIdentifier", Self.shadowedNames.contains(f.spelling), let usr = f.preciseIdentifier,
               !(parts.last?.hasSuffix(".") ?? false) {
                if usr.hasPrefix("s:10Foundation") || usr.hasPrefix("c:objc(cs)NS") { parts.append("Foundation." + f.spelling); continue }
                if usr.hasPrefix("s:s") || usr.hasPrefix("s:S") { parts.append("Swift." + f.spelling); continue }
            }
            if f.kind == "typeIdentifier", let owner = Self.moduleQualifiedNames[f.spelling],
               !(parts.last?.hasSuffix(".") ?? false) {
                parts.append(owner + "." + f.spelling)
                external.append(owner + "." + f.spelling)
                continue
            }
            if f.kind == "internalParam" {
                // ObjC allows `left state:` and `right state:`; Swift needs distinct names.
                var name = f.spelling
                var n = 2
                while internalNames.contains(name) { name = f.spelling + String(n); n += 1 }
                internalNames.insert(name)
                parts.append(name)
                if external.last == " " { external.removeLast() }
                continue
            }
            if f.kind == "keyword", Self.droppedKeywords.contains(f.spelling) {
                if let next = fragments.first, next.kind == "text", next.spelling.hasPrefix(" ") {
                    fragments[fragments.startIndex].spelling.removeFirst()
                }
                continue
            }
            parts.append(f.spelling)
            external.append(f.spelling)
        }
        var ext = external.joined()
        if let open = ext.lastIndex(of: "{"), ext.hasSuffix("}") { ext = String(ext[..<open]) }
        externalText = ext.trimmingCharacters(in: .whitespaces)
        var text = parts.joined()
        text = text.replacingOccurrences(of: "@MainActor", with: "@MainActor ")
            .replacingOccurrences(of: "@MainActor  ", with: "@MainActor ")
        text = Self.markingPreconcurrency(text)
        var accessors: String?
        let isAccessorKind = ["swift.property", "swift.type.property", "swift.subscript", "swift.type.subscript", "swift.var"].contains(symbol.kindID)
        if isAccessorKind, text.hasSuffix("}"), let open = text.lastIndex(of: "{") {
            accessors = String(text[open...])
            text = String(text[..<open])
        }
        while text.contains("  ") { text = text.replacingOccurrences(of: "  ", with: " ") }
        self.text = text.trimmingCharacters(in: .whitespaces)
        self.accessors = accessors
    }

    /// Writes `@preconcurrency` before a leading `@MainActor`. UIKit's Objective-C declarations reach iOS
    /// apps as pre-concurrency API: Swift 5 code may use them from nonisolated code with no diagnostic, and
    /// Swift 6 code is warned rather than stopped. A Swift module only gets that leniency from the attribute.
    /// Only the declaration's own attributes count, not a `@MainActor` inside a closure type it names.
    static func markingPreconcurrency(_ text: String) -> String {
        var rest = text[...]
        while rest.hasPrefix("@") {
            if rest.hasPrefix("@MainActor ") || rest == "@MainActor" {
                let at = rest.startIndex
                return String(text[..<at]) + "@preconcurrency " + String(text[at...])
            }
            // Skip this attribute, with any argument list, and the space after it.
            var i = rest.index(after: rest.startIndex)
            var depth = 0
            while i < rest.endIndex {
                let c = rest[i]
                if c == "(" { depth += 1 } else if c == ")" { depth -= 1 } else if c == " " && depth == 0 { break }
                i = rest.index(after: i)
            }
            rest = rest[i...].drop(while: { $0 == " " })
        }
        return text
    }

    var isSettable: Bool { accessors?.contains("set") ?? !text.contains("let ") }
    var isStatic: Bool { text.range(of: #"\b(static|class) (var|let|func|subscript)\b"#, options: .regularExpression) != nil }

    /// Inserts `modifiers` (e.g. "public override") before the first keyword, after attributes.
    func withModifiers(_ modifiers: String) -> String {
        guard !modifiers.isEmpty else { return text }
        let keywords = ["static ", "class ", "func ", "var ", "let ", "init", "subscript", "convenience ", "required ",
                        "final ", "weak ", "unowned", "mutating ", "nonmutating ", "struct ", "enum ", "protocol ",
                        "typealias ", "associatedtype ", "case ", "indirect "]
        var best: String.Index?
        for k in keywords {
            var searchStart = text.startIndex
            while let r = text.range(of: k, range: searchStart..<text.endIndex) {
                // Must start a token.
                if r.lowerBound == text.startIndex || text[text.index(before: r.lowerBound)] == " " {
                    if best == nil || r.lowerBound < best! { best = r.lowerBound }
                    break
                }
                searchStart = r.upperBound
            }
        }
        guard let at = best else { return modifiers + " " + text }
        return String(text[..<at]) + modifiers + " " + String(text[at...])
    }

    /// The declared type of a property, e.g. `CGRect` for `var frame: CGRect`.
    var propertyType: String? {
        guard let colon = text.firstIndex(of: ":") else { return nil }
        return text[text.index(after: colon)...].trimmingCharacters(in: .whitespaces)
    }
}

extension String {
    /// `UIView.layoutIfNeeded()` style label used in the trap message.
    var swiftStringLiteral: String {
        var out = "\""
        for scalar in unicodeScalars {
            switch scalar {
            case "\\": out += "\\\\"
            case "\"": out += "\\\""
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            default:
                // Control characters (UIKeyCommand.inputDelete is "\u{8}") can't appear raw in source.
                if scalar.value < 0x20 || scalar.value == 0x7F || (0xF700...0xF8FF).contains(scalar.value) {
                    out += "\\u{" + String(scalar.value, radix: 16) + "}"
                } else {
                    out.unicodeScalars.append(scalar)
                }
            }
        }
        return out + "\""
    }
}

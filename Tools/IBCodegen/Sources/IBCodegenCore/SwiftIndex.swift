import Foundation

/// What the generator knows of the Swift declarations behind a document's custom classes: each type's module,
/// access, superclass and members, read from the app's source (and optionally a framework's) with a light scan,
/// not a compiler. iOS resolves a document's classes and runtime attributes at run time; the generated code has
/// to name them at compile time, so this lets it do what iOS would do instead of failing to compile:
///
/// - a custom class that doesn't exist in its module is built as the element's UIKit class, as iOS does after
///   logging "Unknown class in Interface Builder file";
/// - a class from a module the generated code can't import is looked up by name at run time;
/// - a runtime attribute that key-value coding can't set on iOS (a property that isn't `@objc`, or none at all)
///   is left out, as iOS logs "Failed to set user defined inspected property" and goes on;
/// - outlets, actions and runtime attributes that another module's document reaches but that aren't public are
///   reported;
/// - members marked `@available(Android, unavailable)` (or declared in a type or extension marked so), which
///   code built for Android can't use, are left out with a warning.
///
/// Decisions are only made where the index knows the class's whole superclass chain; anything else is
/// generated as before.
public struct SwiftIndex {
    public enum Access: Int, Comparable, Sendable {
        case `private`, `fileprivate`, `internal`, `package`, `public`, `open`
        public static func < (a: Access, b: Access) -> Bool { a.rawValue < b.rawValue }
        init?(keyword: String) {
            switch keyword {
            case "private": self = .private
            case "fileprivate": self = .fileprivate
            case "internal": self = .internal
            case "package": self = .package
            case "public": self = .public
            case "open": self = .open
            default: return nil
            }
        }
    }

    public struct Member: Equatable, Sendable {
        public var name: String
        public var isFunction: Bool
        public var access: Access
        /// Who can assign it: the access, or less with `private(set)` and the like. `let`s are `.private`.
        public var setterAccess: Access
        /// Whether key-value coding reaches it on iOS: it's `@objc`, `@IBInspectable`, `@IBOutlet`, `@NSManaged`,
        /// `dynamic` or an `override` (of an ObjC member), or its class is `@objcMembers`, or it's a framework's.
        public var isKeyValueCoded: Bool
        /// Its declared type's name, without optionality (`CALayer` for `var layer: CALayer?`).
        public var type: String?
        /// The module that declares it (an extension's members may come from another module than the type).
        public var module: String
        /// Whether every declaration of the name is marked `@available(Android, unavailable)`, itself or through
        /// the type or extension that holds it, so code built for Android can't use it.
        public var isUnavailableOnAndroid: Bool

        public init(name: String, isFunction: Bool, access: Access, setterAccess: Access, isKeyValueCoded: Bool,
                    type: String?, module: String, isUnavailableOnAndroid: Bool = false) {
            self.name = name
            self.isFunction = isFunction
            self.access = access
            self.setterAccess = setterAccess
            self.isKeyValueCoded = isKeyValueCoded
            self.type = type
            self.module = module
            self.isUnavailableOnAndroid = isUnavailableOnAndroid
        }
    }

    public struct TypeInfo: Equatable, Sendable {
        /// The Swift name; nested types are qualified (`Outer.Inner`).
        public var name: String
        public var module: String
        public var access: Access
        public var isClass: Bool
        public var isProtocol: Bool
        public var isGeneric: Bool
        /// The first name the declaration inherits from: the superclass of a class that has one.
        public var inherited: String?
        /// The ObjC name an `@objc(Name)` gives it, which is what a document saves.
        public var objcName: String?
        public var isFramework: Bool
        public var members: [String: Member] = [:]
    }

    /// Types by module, then Swift name.
    public private(set) var modules: [String: [String: TypeInfo]] = [:]
    /// Members that extensions add, by the extended type's name (for types declared elsewhere too, like `UIView`).
    public private(set) var extensionMembers: [String: [String: Member]] = [:]
    /// The modules whose source was read as a framework's (where every type is public and key-value coded).
    public private(set) var frameworkModules: Set<String> = []

    public init() {}

    public var isEmpty: Bool { modules.isEmpty && extensionMembers.isEmpty }

    /// Whether the index read the module's source, so a class missing from it doesn't exist.
    public func knows(module: String) -> Bool { modules[module] != nil }

    // MARK: Reading source

    /// Reads every .swift file under the paths as part of `module`.
    public mutating func scan(paths: [String], module: String, framework: Bool = false) {
        if modules[module] == nil { modules[module] = [:] }
        if framework { frameworkModules.insert(module) }
        for file in SourceFiles.find(paths, extensions: ["swift"]) {
            if let text = try? String(contentsOfFile: file, encoding: .utf8) { add(text, module: module, framework: framework) }
        }
    }

    private static let typeRegex = try! NSRegularExpression(
        pattern: #"\b(class|struct|enum|protocol|extension|actor)\s+([A-Za-z_][A-Za-z0-9_]*(?:\.[A-Za-z_][A-Za-z0-9_]*)*)"#)
    /// A member's name may be a keyword in backticks (`` func `continue`() ``).
    private static let memberRegex = try! NSRegularExpression(pattern: #"\b(var|let|func)\s+`?([A-Za-z_][A-Za-z0-9_]*)"#)
    /// Words after `class` that make it a modifier (`class func`), not a declaration.
    private static let notTypeNames: Set<String> = ["func", "var", "let", "override", "final", "public", "open", "private",
                                                     "fileprivate", "internal", "package", "static", "subscript", "init", "deinit"]

    /// Reads one file's declarations.
    public mutating func add(_ source: String, module: String, framework: Bool = false) {
        if modules[module] == nil { modules[module] = [:] }
        if framework { frameworkModules.insert(module) }
        let masked = Self.masked(source) as NSString
        let length = masked.length
        guard length > 0 else { return }

        // Each brace's partner and the brace that encloses each one.
        var close = [Int: Int]()
        var stack: [Int] = []
        var enclosing = [Int: Int]()
        for i in 0..<length {
            switch masked.character(at: i) {
            case 0x7B: // {
                if let top = stack.last { enclosing[i] = top }
                stack.append(i)
            case 0x7D: // }
                if let open = stack.popLast() { close[open] = i }
            default: break
            }
        }
        let openings = close.keys.sorted()
        var position = [Int: Int]()
        for (i, open) in openings.enumerated() { position[open] = i }
        /// The innermost brace open at `location`.
        func innermost(at location: Int) -> Int? {
            // The last opening before the location whose body includes it.
            var lo = 0, hi = openings.count
            while lo < hi {
                let mid = (lo + hi) / 2
                if openings[mid] < location { lo = mid + 1 } else { hi = mid }
            }
            var i = lo - 1
            while i >= 0 {
                let open = openings[i]
                if let end = close[open], end > location { return open }
                // Skip to the brace that encloses this one: anything between is closed too.
                if let outer = enclosing[open], let index = position[outer] { i = index; continue }
                return nil
            }
            return nil
        }

        struct Context {
            var typeName: String; var isExtension: Bool; var defaultAccess: Access; var objcMembers: Bool
            var unavailable = false
        }
        var contexts: [Int: Context] = [:]   // by body brace
        let all = NSRange(location: 0, length: length)

        for match in Self.typeRegex.matches(in: masked as String, range: all) {
            let keyword = masked.substring(with: match.range(at: 1))
            let name = masked.substring(with: match.range(at: 2))
            if keyword == "class" && Self.notTypeNames.contains(name) { continue }
            // The header runs to the body's brace; a declaration without one (`protocol P: class`) isn't one.
            var i = match.range.location + match.range.length
            var angle = 0
            var header = ""
            var open: Int?
            while i < length {
                let c = masked.character(at: i)
                if c == 0x3C { angle += 1 }           // <
                if c == 0x3E && angle > 0 { angle -= 1 } // >
                if c == 0x7B && angle == 0 { open = i; break }  // {
                if c == 0x7D || c == 0x3B { break } // } ;
                header.append(Character(UnicodeScalar(c) ?? " "))
                i += 1
            }
            guard let body = open, close[body] != nil else { continue }
            let prefix = Self.prefix(before: match.range.location, in: masked)
            let modifiers = Self.modifiers(prefix)
            let parent = innermost(at: match.range.location).flatMap { contexts[$0] }
            let unavailable = Self.isUnavailableOnAndroid(prefix) || parent?.unavailable == true
            if keyword == "extension" {
                let extended = Self.resolveNested(name, parent: parent?.typeName)
                contexts[body] = Context(typeName: extended, isExtension: true, defaultAccess: modifiers.access ?? .internal,
                                         objcMembers: prefix.contains("@objc") || prefix.contains("@objcMembers"),
                                         unavailable: unavailable)
                continue
            }
            let qualified = parent.map { "\($0.typeName).\(name)" } ?? name
            let trimmed = header.trimmingCharacters(in: .whitespacesAndNewlines)
            let isGeneric = trimmed.hasPrefix("<")
            var inherited: String?
            if let colon = Self.topLevelColon(trimmed) {
                let list = String(trimmed[trimmed.index(after: colon)...])
                let first = list.split(separator: ",").first.map { String($0) } ?? ""
                let cleaned = first.components(separatedBy: " where ").first ?? first
                inherited = Self.leadingTypeName(cleaned)
            }
            var objcName: String?
            if let r = prefix.range(of: #"@objc\(\s*[A-Za-z_][A-Za-z0-9_]*\s*\)"#, options: .regularExpression) {
                objcName = String(prefix[r]).dropFirst(6).dropLast().trimmingCharacters(in: .whitespaces)
            }
            var access = modifiers.access ?? .internal
            if let parentAccess = parent.map({ $0.isExtension ? $0.defaultAccess : .internal }), modifiers.access == nil {
                access = min(access, parentAccess)
            }
            let info = TypeInfo(name: qualified, module: module, access: access, isClass: keyword == "class",
                                isProtocol: keyword == "protocol", isGeneric: isGeneric, inherited: inherited, objcName: objcName,
                                isFramework: framework)
            if var existing = modules[module]?[qualified] {
                if existing.access <= .fileprivate && info.access > .fileprivate {
                    // A file's own type of the same name doesn't hide the module's.
                    modules[module]?[qualified] = info
                } else {
                    // A type declared under two `#if` branches: keep what's known of both.
                    existing.inherited = existing.inherited ?? info.inherited
                    existing.objcName = existing.objcName ?? info.objcName
                    modules[module]?[qualified] = existing
                }
            } else {
                modules[module]?[qualified] = info
            }
            contexts[body] = Context(typeName: qualified, isExtension: false, defaultAccess: .internal,
                                     objcMembers: prefix.contains("@objcMembers"), unavailable: unavailable)
            if keyword == "protocol" { contexts[body] = nil }
        }

        for match in Self.memberRegex.matches(in: masked as String, range: all) {
            guard let brace = innermost(at: match.range.location), let context = contexts[brace] else { continue }
            let keyword = masked.substring(with: match.range(at: 1))
            let name = masked.substring(with: match.range(at: 2))
            let prefix = Self.prefix(before: match.range.location, in: masked)
            let modifiers = Self.modifiers(prefix)
            if modifiers.isStatic { continue }
            var access = modifiers.access ?? (context.isExtension ? min(context.defaultAccess, .public) : .internal)
            if context.isExtension, modifiers.access == nil, context.defaultAccess == .open { access = .public }
            var setter = modifiers.setterAccess.map { min($0, access) } ?? access
            if keyword == "let" { setter = .private }
            let kvc = framework || context.objcMembers || modifiers.isKeyValueCoded
            var type: String?
            if keyword != "func" {
                let after = masked.substring(from: match.range.location + match.range.length)
                if let colon = after.firstIndex(where: { !$0.isWhitespace }), after[colon] == ":" {
                    type = Self.leadingTypeName(String(after[after.index(after: colon)...].prefix(200)))
                }
            }
            // What a framework keeps to itself isn't API the app's documents can use.
            if framework && access < .public { continue }
            let member = Member(name: name, isFunction: keyword == "func", access: access, setterAccess: setter,
                                isKeyValueCoded: kvc, type: type, module: module,
                                isUnavailableOnAndroid: context.unavailable || Self.isUnavailableOnAndroid(prefix))
            if context.isExtension {
                if let existing = extensionMembers[context.typeName]?[name] {
                    // An overload Android has keeps the name usable.
                    if existing.isUnavailableOnAndroid && !member.isUnavailableOnAndroid {
                        extensionMembers[context.typeName]?[name]?.isUnavailableOnAndroid = false
                    }
                } else {
                    extensionMembers[context.typeName, default: [:]][name] = member
                }
            } else if let existing = modules[module]?[context.typeName]?.members[name] {
                if existing.isUnavailableOnAndroid && !member.isUnavailableOnAndroid {
                    modules[module]?[context.typeName]?.members[name]?.isUnavailableOnAndroid = false
                }
            } else {
                modules[module]?[context.typeName]?.members[name] = member
            }
        }
    }

    /// A nested name an extension in a type's body means (`extension Inner` in `Outer` is `Outer.Inner`) is left
    /// as written: extensions are almost always at the top level.
    private static func resolveNested(_ name: String, parent: String?) -> String { name }

    /// The source with comments blanked and string literals filled with `_`, keeping every offset.
    static func masked(_ source: String) -> String {
        var masked = ""
        for (isCode, chunk) in OutletStripper.segments(source) {
            if isCode {
                masked += chunk
            } else {
                // Keep line breaks, so attributes found by line stay on their lines.
                let fill: Character = chunk.hasPrefix("\"") ? "_" : " "
                masked += String(chunk.utf16.map { $0 == 0x0A ? "\n" : fill })
            }
        }
        return (masked as NSString).length == (source as NSString).length ? masked : source
    }

    /// The modifiers and attributes before a declaration: on its own line, and on the lines just above that hold
    /// only attributes or `#if` / `#endif` (as `objc-migrate` writes `@IBOutlet` in shared code).
    static func prefix(before location: Int, in text: NSString) -> String {
        var lineStart = location
        while lineStart > 0, text.character(at: lineStart - 1) != 0x0A { lineStart -= 1 }
        var result = text.substring(with: NSRange(location: lineStart, length: location - lineStart))
        // The same line may hold the end of something else (`} var x`): only what follows a brace or semicolon.
        if let cut = result.lastIndex(where: { $0 == "{" || $0 == "}" || $0 == ";" }) {
            result = String(result[result.index(after: cut)...])
        }
        var end = lineStart
        while end > 0 {
            var start = end - 1
            while start > 0, text.character(at: start - 1) != 0x0A { start -= 1 }
            let line = text.substring(with: NSRange(location: start, length: end - 1 - start)).trimmingCharacters(in: .whitespaces)
            let isAttributes = line.range(of: #"^(@[A-Za-z_][A-Za-z0-9_]*(\([^()]*\))?\s*)+$"#, options: .regularExpression) != nil
            guard isAttributes || line.hasPrefix("#if") || line.hasPrefix("#endif") || line.hasPrefix("#else") else { break }
            result = line + " " + result
            end = start
        }
        return result
    }

    private static let unavailableRegex = try! NSRegularExpression(pattern: #"@available\(\s*Android\s*,\s*unavailable\b"#)

    /// Whether a declaration's attributes include `@available(Android, unavailable…)`.
    static func isUnavailableOnAndroid(_ prefix: String) -> Bool {
        unavailableRegex.firstMatch(in: prefix, range: NSRange(prefix.startIndex..., in: prefix)) != nil
    }

    struct Modifiers {
        var access: Access?
        var setterAccess: Access?
        var isStatic = false
        var isKeyValueCoded = false
    }

    static func modifiers(_ prefix: String) -> Modifiers {
        var m = Modifiers()
        let words = prefix.replacingOccurrences(of: "(set)", with: "_set").split(whereSeparator: { " \t\n(".contains($0) })
        for w in words {
            let word = String(w)
            if word.hasSuffix("_set"), let a = Access(keyword: String(word.dropLast(4))) {
                m.setterAccess = a
            } else if let a = Access(keyword: word) {
                m.access = a
            } else if word == "static" || word == "class" {
                m.isStatic = true
            } else if ["@objc", "@IBInspectable", "@IBOutlet", "@IBOutletCollection", "@NSManaged", "dynamic", "override",
                        "@IBAction", "@IBSegueAction"].contains(word) || word.hasPrefix("@objc") {
                m.isKeyValueCoded = true
            }
        }
        return m
    }

    /// Where an inheritance clause starts: the first `:` outside angle brackets.
    static func topLevelColon(_ header: String) -> String.Index? {
        var depth = 0
        for i in header.indices {
            switch header[i] {
            case "<": depth += 1
            case ">": depth -= 1
            case ":" where depth == 0: return i
            default: break
            }
        }
        return nil
    }

    /// The type name a declaration's text starts with: `UIView` in ` UIView, Proto`, `CALayer` in `CALayer? {`.
    static func leadingTypeName(_ text: String) -> String? {
        var s = Substring(text).drop(while: { $0.isWhitespace })
        for word in ["any ", "some ", "@MainActor "] where s.hasPrefix(word) { s = s.dropFirst(word.count) }
        let name = s.prefix(while: { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "." })
        return name.isEmpty ? nil : String(name)
    }

    // MARK: Lookups

    /// A type by the name a document or a declaration gives it, in `module` (any module when nil): its Swift
    /// name, its `@objc` name, or the last part of a nested name.
    public func type(named name: String, in module: String?) -> TypeInfo? {
        let candidates: [[String: TypeInfo]] = module.map { modules[$0].map { [$0] } ?? [] }
            ?? modules.keys.sorted().compactMap { modules[$0] }
        for types in candidates {
            if let t = types[name] { return t }
        }
        for types in candidates {
            if let t = types.values.first(where: { $0.objcName == name }) { return t }
        }
        return nil
    }

    /// A class by the name code in `module` uses for it: that module's (unless a file keeps it to itself), a
    /// framework's, or any module's.
    public func classType(named name: String, in module: String?) -> TypeInfo? {
        func usable(_ t: TypeInfo?) -> TypeInfo? { t.flatMap { $0.isClass && $0.access > .fileprivate ? $0 : nil } }
        if let module, let own = usable(modules[module]?[name]) { return own }
        for m in frameworkModules.sorted() { if let f = usable(modules[m]?[name]) { return f } }
        for m in modules.keys.sorted() { if let t = usable(modules[m]?[name]) { return t } }
        return nil
    }

    /// The type a declaration inherits from first: its superclass, or a protocol when it has none.
    func superclass(of t: TypeInfo) -> TypeInfo? {
        guard let name = t.inherited else { return nil }
        if let c = classType(named: name, in: t.module), c.name != t.name || c.module != t.module { return c }
        return type(named: name, in: t.module).flatMap { $0.isProtocol ? $0 : nil }
            ?? type(named: name, in: nil).flatMap { $0.isProtocol ? $0 : nil }
    }

    public enum MemberLookup: Equatable {
        /// The class or one of its superclasses (or an extension of one) declares it.
        case found(Member, owner: TypeInfo)
        /// The index knows the whole superclass chain, up to a framework root class, and none declares it.
        case absent
        /// Part of the chain isn't in the index.
        case unknown
    }

    /// Roots of the class hierarchy whose members (other than those of extensions) don't matter here.
    static let rootClasses: Set<String> = ["NSObject"]

    /// Finds a member on a class or its superclasses.
    public func member(_ name: String, ofClass className: String, in module: String?) -> MemberLookup {
        guard var current = classType(named: className, in: module) ?? type(named: className, in: module) else {
            if Self.rootClasses.contains(className), extensionMembers[className]?[name] == nil, !frameworkModules.isEmpty { return .absent }
            return .unknown
        }
        var seen = Set<String>()
        while seen.insert(current.module + "." + current.name).inserted {
            if let m = current.members[name] { return .found(m, owner: current) }
            if let m = extensionMembers[current.name]?[name] { return .found(m, owner: current) }
            if !current.isClass { return current.isProtocol ? .unknown : .absent }
            if let next = superclass(of: current) {
                if next.isProtocol {
                    // A class whose first inherited name is a protocol has no superclass.
                    return frameworkModules.isEmpty ? .unknown : .absent
                }
                current = next
                continue
            }
            guard let inherited = current.inherited else { return .absent }  // a Swift root class
            if Self.rootClasses.contains(inherited) {
                if let m = extensionMembers[inherited]?[name] { return .found(m, owner: current) }
                // NSObject's own members are only known when a framework's source was read.
                return frameworkModules.isEmpty ? .unknown : .absent
            }
            return .unknown
        }
        return .unknown
    }
}

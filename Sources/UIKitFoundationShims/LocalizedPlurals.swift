import Foundation

// Plural rules from `.stringsdict` files, which Foundation on Android doesn't apply. BundlePacker packs each table's
// entries twice: their "other" form in the `.strings` table, which is what `NSLocalizedString` and
// `Bundle.localizedString(forKey:value:table:)` return, and the rules themselves beside it, in a
// `<Table>.androidkit-plurals` file, by that "other" form. Formatting that "other" form (with
// `String.localizedStringWithFormat`, `String(format:)`, `String(localized:)` or SwiftUI's `Text`) then picks the
// form each number needs, with the CLDR plural rules of the table's language, as iOS does.

/// The `.stringsdict` rules a bundle's packed tables have, and the formatting that applies them.
public enum _LocalizedPlurals {
    /// The extension of the files BundlePacker writes beside each `.strings` table.
    public static let fileExtension = "androidkit-plurals"

    /// One packed entry: the `.stringsdict` entry and the language of the table it came from.
    struct Rule {
        var entry: [String: Any]
        var language: String
    }

    private static let lock = NSLock()
    nonisolated(unsafe) private static var tables: [String: [String: Rule]] = [:]

    /// Forgets the tables read so far, for tests that change a bundle's files.
    public static func _reset() { lock.withLock { tables = [:] } }

    /// The bundle the `String` overloads read in place of `Bundle.main`: for tests.
    nonisolated(unsafe) public static var _mainBundle: Bundle?

    static var mainBundle: Bundle { _mainBundle ?? .main }

    /// The rule packed for `format` in `bundle`'s tables, read once a bundle.
    static func rule(for format: String, in bundle: Bundle) -> Rule? {
        guard format.contains("%") else { return nil }
        return table(bundle)[format]
    }

    private static func table(_ bundle: Bundle) -> [String: Rule] {
        let key = bundle.bundlePath
        if let known = lock.withLock({ tables[key] }) { return known }
        let made = read(bundle)
        lock.withLock { tables[key] = made }
        return made
    }

    /// The bundle's rule files, the first entry for a format winning: its localizations' folders in order of
    /// preference, then the development region's and `Base`, then any other Foundation finds.
    private static func read(_ bundle: Bundle) -> [String: Rule] {
        var result: [String: Rule] = [:]
        // Not `developmentLocalization`, which traps on Linux for a bundle without one.
        // `infoDictionary` too: on Android, `object(forInfoDictionaryKey:)` gives nil for the main bundle's keys.
        let development = (bundle.object(forInfoDictionaryKey: "CFBundleDevelopmentRegion")
            ?? bundle.infoDictionary?["CFBundleDevelopmentRegion"]) as? String ?? "en"
        // The localization folders in order of preference, then whatever else Foundation's lookup finds.
        var paths: [String] = []
        func add(_ path: String) {
            let path = URL(fileURLWithPath: path).standardizedFileURL.path
            if !paths.contains(path) { paths.append(path) }
        }
        let manager = FileManager.default
        for localization in bundle.preferredLocalizations + [development, "Base"] {
            for folder in [bundle.resourcePath ?? bundle.bundlePath, bundle.bundlePath] {
                let lproj = (folder as NSString).appendingPathComponent(localization + ".lproj")
                for file in ((try? manager.contentsOfDirectory(atPath: lproj)) ?? []).sorted() where file.hasSuffix("." + fileExtension) {
                    add((lproj as NSString).appendingPathComponent(file))
                }
            }
        }
        for url in bundle.urls(forResourcesWithExtension: fileExtension, subdirectory: nil) ?? [] {
            // `NSURL` on Linux, whose path is optional.
            let path: String? = url.path
            if let path { add(path) }
        }
        let urls = paths.map { URL(fileURLWithPath: $0) }
        for url in urls {
            guard let data = try? Data(contentsOf: url),
                  let plist = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any]
            else { continue }
            let folder = url.deletingLastPathComponent().lastPathComponent
            let language = folder.hasSuffix(".lproj") && folder != "Base.lproj" ? String(folder.dropLast(6)) : development
            for (format, value) in plist where result[format] == nil {
                if let entry = value as? [String: Any] { result[format] = Rule(entry: entry, language: language) }
            }
        }
        return result
    }

    // MARK: Formatting

    /// `format` with `arguments`, its plural variables given the forms their numbers need, when `bundle` packed
    /// rules for it; nil when it didn't, for Foundation to format it as usual.
    public static func format(_ format: String, locale: Locale?, arguments: [any CVarArg],
                              bundle: Bundle? = nil) -> String? {
        guard let rule = rule(for: format, in: bundle ?? mainBundle) else { return nil }
        let expanded = expand(rule) { position in
            position < arguments.count ? operands(arguments[position]) : nil
        }
        return fill(expanded, locale: locale, arguments: arguments)
    }

    /// `format` with each plural variable replaced by the form its argument needs, and every format specifier
    /// given its argument's position (`%2$@`), when `bundle` packed rules for it; nil when it didn't. `value` gives
    /// the argument at a position (from 0), as a number or its text.
    public static func resolvedFormat(_ format: String, bundle: Bundle? = nil, value: (Int) -> Any?) -> String? {
        guard let rule = rule(for: format, in: bundle ?? mainBundle) else { return nil }
        return expand(rule) { value($0).flatMap(operands) }
    }

    private static let token = try! NSRegularExpression(pattern:
        "%%|%(?:(\\d+)\\$)?#@([A-Za-z0-9_]+)@|%(?:(\\d+)\\$)?([-+ #0']*\\d*(?:\\.\\d+)?(?:hh|h|ll|l|q|z|t|j|L)?[diouxXeEfFgGcCsSpaA@])")

    static func expand(_ rule: Rule, operands: (Int) -> PluralOperands?) -> String {
        guard let format = rule.entry["NSStringLocalizedFormatKey"] as? String else {
            return (rule.entry["NSStringVariableWidthRuleType"] as? [String: Any]).flatMap(widest) ?? ""
        }
        var next = 0
        return expand(format, rule: rule, depth: 0, next: &next, inherited: nil, operands: operands)
    }

    private static func widest(_ widths: [String: Any]) -> String? {
        widths.compactMap { key, value in Int(key).map { ($0, value as? String) } }.max { $0.0 < $1.0 }?.1
    }

    /// `format` with its variables' forms in place and positions on every specifier. `next` counts the arguments
    /// that unpositioned specifiers take; a variable's form refers to the variable's argument with its first
    /// unpositioned specifier (`inherited`).
    private static func expand(_ format: String, rule: Rule, depth: Int, next: inout Int, inherited: Int?,
                               operands: (Int) -> PluralOperands?) -> String {
        let text = format as NSString
        var result = ""
        var last = 0
        var inherited = inherited
        func take(_ explicit: Int?) -> Int {
            if let explicit { return explicit }
            if let position = inherited { inherited = nil; return position }
            next += 1
            return next
        }
        for match in token.matches(in: format, range: NSRange(location: 0, length: text.length)) {
            result += text.substring(with: NSRange(location: last, length: match.range.location - last))
            last = match.range.location + match.range.length
            func group(_ index: Int) -> String? {
                match.range(at: index).location == NSNotFound ? nil : text.substring(with: match.range(at: index))
            }
            if let name = group(2) {
                // A variable: its argument is the next one unless it says which.
                guard depth < 4, let variable = rule.entry[name] as? [String: Any] else {
                    result += text.substring(with: match.range)
                    continue
                }
                let position = group(1).flatMap { Int($0) } ?? { next += 1; return next }()
                let form = choose(variable, operands: operands(position - 1), language: rule.language)
                result += expand(form, rule: rule, depth: depth + 1, next: &next, inherited: position, operands: operands)
            } else if let spec = group(4) {
                result += "%\(take(group(3).flatMap { Int($0) }))$\(spec)"
            } else {
                result += "%%"
            }
        }
        result += text.substring(from: last)
        return result
    }

    /// The variable's form for its number: `zero` for 0 when the rule has it (as iOS uses it in every language),
    /// else the language's CLDR category, else `other`.
    private static func choose(_ variable: [String: Any], operands: PluralOperands?, language: String) -> String {
        if let widths = variable["NSStringVariableWidthRuleType"] as? [String: Any] { return widest(widths) ?? "" }
        func form(_ key: String) -> String? { variable[key] as? String }
        let fallback = form("other") ?? form("many") ?? form("few") ?? form("two") ?? form("one") ?? form("zero") ?? ""
        guard let operands else { return fallback }
        if operands.n == 0, let zero = form("zero") { return zero }
        return form(category(operands, language: language).rawValue) ?? fallback
    }

    /// `format`'s specifiers, each with an explicit position, filled in one at a time: Foundation's formatting needs
    /// every argument up to the last position it's given, and a form may leave its number out ("a photo").
    static func fill(_ format: String, locale: Locale?, arguments: [any CVarArg]) -> String {
        let text = format as NSString
        var result = ""
        var last = 0
        for match in token.matches(in: format, range: NSRange(location: 0, length: text.length)) {
            result += text.substring(with: NSRange(location: last, length: match.range.location - last))
            last = match.range.location + match.range.length
            if match.range(at: 4).location != NSNotFound {
                let spec = text.substring(with: match.range(at: 4))
                let position = match.range(at: 3).location == NSNotFound ? nil : Int(text.substring(with: match.range(at: 3)))
                guard let position, position >= 1, position <= arguments.count else { continue }
                result += String(format: "%" + spec, locale: locale, arguments: [arguments[position - 1]])
            } else if match.range(at: 2).location != NSNotFound {
                result += text.substring(with: match.range)
            } else {
                result += "%"
            }
        }
        result += text.substring(from: last)
        return result
    }

    // MARK: Plural rules

    /// CLDR's plural operands of a number: its absolute value `n`, integer digits `i`, the count of visible fraction
    /// digits `v`, and those digits `f` (`t` without trailing zeros).
    struct PluralOperands: Equatable {
        var n: Double
        var i: Int
        var v = 0
        var f = 0
        var t = 0

        init(integer: Int) {
            n = Double(integer.magnitude)
            i = Int(clamping: integer.magnitude)
        }

        init(_ value: Double) {
            let magnitude = abs(value)
            n = magnitude
            i = magnitude < 1e15 ? Int(magnitude) : Int.max
            guard magnitude != magnitude.rounded(), magnitude < 1e15 else { return }
            let digits = "\(magnitude)"
            if !digits.contains("e"), let dot = digits.firstIndex(of: ".") {
                let fraction = digits[digits.index(after: dot)...]
                v = fraction.count
                f = Int(fraction) ?? 0
                t = Int(String(fraction.reversed().drop { $0 == "0" }.reversed())) ?? 0
            }
        }

        init?(text: String) {
            let trimmed = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: "")
            if let integer = Int(trimmed) { self.init(integer: integer) }
            else if let double = Double(trimmed) {
                self.init(double)
                // The text shows its fraction digits, which a Double loses ("1.50").
                if let dot = trimmed.firstIndex(of: "."), !trimmed.contains("e"), !trimmed.contains("E") {
                    let fraction = trimmed[trimmed.index(after: dot)...]
                    v = fraction.count
                    f = Int(fraction) ?? 0
                    t = Int(String(fraction.reversed().drop { $0 == "0" }.reversed())) ?? 0
                }
            } else { return nil }
        }
    }

    /// A number argument's operands: Swift's integers and floating-point numbers, `NSNumber`, and text that reads
    /// as a number (SwiftUI's `Text` keeps its values as text).
    static func operands(_ value: Any) -> PluralOperands? {
        switch value {
        case let value as Int: return PluralOperands(integer: value)
        case let value as any BinaryInteger: return PluralOperands(integer: Int(clamping: value))
        case let value as Double: return PluralOperands(value)
        case let value as Float: return PluralOperands(Double(value))
        case let value as CGFloat: return PluralOperands(Double(value))
        case let value as NSNumber:
            let double = value.doubleValue
            return double == double.rounded() && abs(double) < 1e15 ? PluralOperands(integer: Int(double)) : PluralOperands(double)
        case let value as String: return PluralOperands(text: value)
        case let value as NSString: return PluralOperands(text: value as String)
        default: return nil
        }
    }

    enum Category: String { case zero, one, two, few, many, other }

    /// The CLDR cardinal plural category of a number in `language` (a BCP 47 tag or an `.lproj` name).
    static func category(_ o: PluralOperands, language: String) -> Category {
        let tag = language.replacingOccurrences(of: "_", with: "-").lowercased()
        let code = String(tag.split(separator: "-").first ?? "")
        let n = o.n, i = o.i, v = o.v, f = o.f, t = o.t
        let integral = n == n.rounded()
        let i10 = i % 10, i100 = i % 100, f10 = f % 10, f100 = f % 100
        let n10 = integral ? Int(n.truncatingRemainder(dividingBy: 10)) : -1
        let n100 = integral ? Int(n.truncatingRemainder(dividingBy: 100)) : -1
        // Romance languages' "many" for whole millions.
        let millions = v == 0 && i != 0 && i % 1_000_000 == 0
        switch code {
        case "ja", "zh", "ko", "th", "vi", "id", "in", "ms", "my", "lo", "km", "yue", "bo", "dz", "ig", "ii", "jv",
             "kea", "ses", "sg", "su", "to", "wo", "yo", "sah":
            return .other
        case "fr":
            if i == 0 || i == 1 { return .one }
            return millions ? .many : .other
        case "pt":
            if tag.hasPrefix("pt-pt") {
                if i == 1 && v == 0 { return .one }
            } else if i == 0 || i == 1 { return .one }
            return millions ? .many : .other
        case "es", "it", "ca":
            if code == "es" ? n == 1 : (i == 1 && v == 0) { return .one }
            return millions ? .many : .other
        case "hy", "kab", "ff":
            return i == 0 || i == 1 ? .one : .other
        case "hi", "bn", "gu", "kn", "fa", "zu", "am", "as", "pcm":
            return i == 0 || n == 1 ? .one : .other
        case "ak", "bho", "guw", "ln", "mg", "nso", "pa", "ti", "wa":
            return integral && (n == 0 || n == 1) ? .one : .other
        case "si":
            return n == 0 || n == 1 || (i == 0 && f == 1) ? .one : .other
        case "da":
            return n == 1 || (t != 0 && (i == 0 || i == 1)) ? .one : .other
        case "is":
            return (t == 0 && i10 == 1 && i100 != 11) || (t % 10 == 1 && t % 100 != 11) ? .one : .other
        case "mk":
            return (v == 0 && i10 == 1 && i100 != 11) || (f10 == 1 && f100 != 11) ? .one : .other
        case "fil", "tl":
            let one = (v == 0 && [1, 2, 3].contains(i)) || (v == 0 && ![4, 6, 9].contains(i10)) || (v != 0 && ![4, 6, 9].contains(f10))
            return one ? .one : .other
        case "ru", "uk", "be":
            guard v == 0 else { return .other }
            if i10 == 1 && i100 != 11 { return .one }
            if (2...4).contains(i10) && !(12...14).contains(i100) { return .few }
            return .many
        case "pl":
            guard v == 0 else { return .other }
            if i == 1 { return .one }
            if (2...4).contains(i10) && !(12...14).contains(i100) { return .few }
            return .many
        case "cs", "sk":
            if i == 1 && v == 0 { return .one }
            if (2...4).contains(i) && v == 0 { return .few }
            return v != 0 ? .many : .other
        case "hr", "sr", "bs", "sh":
            if (v == 0 && i10 == 1 && i100 != 11) || (f10 == 1 && f100 != 11) { return .one }
            if (v == 0 && (2...4).contains(i10) && !(12...14).contains(i100))
                || ((2...4).contains(f10) && !(12...14).contains(f100)) { return .few }
            return .other
        case "sl":
            guard v == 0 else { return .few }
            switch i100 {
            case 1: return .one
            case 2: return .two
            case 3, 4: return .few
            default: return .other
            }
        case "lt":
            if f != 0 { return .many }
            if n10 == 1 && !(11...19).contains(n100) { return .one }
            if (2...9).contains(n10) && !(11...19).contains(n100) { return .few }
            return .other
        case "lv":
            if n10 == 0 || (11...19).contains(n100) || (v == 2 && (11...19).contains(f100)) { return .zero }
            if (n10 == 1 && n100 != 11) || (v == 2 && f10 == 1 && f100 != 11) || (v != 2 && f10 == 1) { return .one }
            return .other
        case "ro", "mo":
            if i == 1 && v == 0 { return .one }
            if v != 0 || n == 0 || (n != 1 && (1...19).contains(n100)) { return .few }
            return .other
        case "ar":
            if n == 0 { return .zero }
            if n == 1 { return .one }
            if n == 2 { return .two }
            if (3...10).contains(n100) { return .few }
            if (11...99).contains(n100) { return .many }
            return .other
        case "he", "iw":
            if (i == 1 && v == 0) || (i == 0 && v != 0) { return .one }
            if i == 2 && v == 0 { return .two }
            return .other
        case "ga":
            if n == 1 { return .one }
            if n == 2 { return .two }
            if integral && (3...6).contains(Int(n)) { return .few }
            if integral && (7...10).contains(Int(n)) { return .many }
            return .other
        case "cy":
            switch n {
            case 0: return .zero
            case 1: return .one
            case 2: return .two
            case 3: return .few
            case 6: return .many
            default: return .other
            }
        case "mt":
            if n == 1 { return .one }
            if n == 2 { return .two }
            if n == 0 || (3...10).contains(n100) { return .few }
            if (11...19).contains(n100) { return .many }
            return .other
        case "gd":
            if n == 1 || n == 11 { return .one }
            if n == 2 || n == 12 { return .two }
            if integral && ((3...10).contains(Int(n)) || (13...19).contains(Int(n))) { return .few }
            return .other
        case "en", "de", "nl", "sv", "fi", "et", "gl", "ur", "sw", "fy", "ia", "io", "yi", "ji", "lij", "sc", "scn":
            return i == 1 && v == 0 ? .one : .other
        default:
            // Most other languages (Greek, Hungarian, Turkish, Norwegian, Bulgarian and more): one for exactly 1.
            return n == 1 ? .one : .other
        }
    }
}

// MARK: - Formatting with plural rules

// Overloads of Foundation's formatting for one to three arguments, which Swift prefers to Foundation's variadic
// ones: they apply the rules BundlePacker packed for the format (from Bundle.main), and otherwise format as Foundation
// does. A call with more arguments, or with an `any CVarArg` value, uses Foundation's and keeps the "other" form.
extension String {
    public static func localizedStringWithFormat(_ format: String, _ a: Int) -> String {
        _pluralFormatted(format, locale: .current, [a])
    }

    public static func localizedStringWithFormat(_ format: String, _ a: Double) -> String {
        _pluralFormatted(format, locale: .current, [a])
    }

    public static func localizedStringWithFormat<A: CVarArg>(_ format: String, _ a: A) -> String {
        _pluralFormatted(format, locale: .current, [a])
    }

    public static func localizedStringWithFormat(_ format: String, _ a: Int, _ b: Int) -> String {
        _pluralFormatted(format, locale: .current, [a, b])
    }

    public static func localizedStringWithFormat<A: CVarArg>(_ format: String, _ a: A, _ b: Int) -> String {
        _pluralFormatted(format, locale: .current, [a, b])
    }

    public static func localizedStringWithFormat<B: CVarArg>(_ format: String, _ a: Int, _ b: B) -> String {
        _pluralFormatted(format, locale: .current, [a, b])
    }

    public static func localizedStringWithFormat<A: CVarArg, B: CVarArg>(_ format: String, _ a: A, _ b: B) -> String {
        _pluralFormatted(format, locale: .current, [a, b])
    }

    public static func localizedStringWithFormat<A: CVarArg, B: CVarArg, C: CVarArg>(
        _ format: String, _ a: A, _ b: B, _ c: C
    ) -> String {
        _pluralFormatted(format, locale: .current, [a, b, c])
    }

    public init(format: String, _ a: Int) { self = Self._pluralFormatted(format, locale: nil, [a]) }
    public init(format: String, _ a: Double) { self = Self._pluralFormatted(format, locale: nil, [a]) }
    public init<A: CVarArg>(format: String, _ a: A) { self = Self._pluralFormatted(format, locale: nil, [a]) }
    public init(format: String, _ a: Int, _ b: Int) { self = Self._pluralFormatted(format, locale: nil, [a, b]) }
    public init<A: CVarArg>(format: String, _ a: A, _ b: Int) { self = Self._pluralFormatted(format, locale: nil, [a, b]) }
    public init<B: CVarArg>(format: String, _ a: Int, _ b: B) { self = Self._pluralFormatted(format, locale: nil, [a, b]) }
    public init<A: CVarArg, B: CVarArg>(format: String, _ a: A, _ b: B) {
        self = Self._pluralFormatted(format, locale: nil, [a, b])
    }
    public init<A: CVarArg, B: CVarArg, C: CVarArg>(format: String, _ a: A, _ b: B, _ c: C) {
        self = Self._pluralFormatted(format, locale: nil, [a, b, c])
    }

    public init(format: String, locale: Locale?, _ a: Int) { self = Self._pluralFormatted(format, locale: locale, [a]) }
    public init<A: CVarArg>(format: String, locale: Locale?, _ a: A) {
        self = Self._pluralFormatted(format, locale: locale, [a])
    }
    public init<A: CVarArg, B: CVarArg>(format: String, locale: Locale?, _ a: A, _ b: B) {
        self = Self._pluralFormatted(format, locale: locale, [a, b])
    }

    static func _pluralFormatted(_ format: String, locale: Locale?, _ arguments: [any CVarArg]) -> String {
        _LocalizedPlurals.format(format, locale: locale, arguments: arguments)
            ?? String(format: format, locale: locale, arguments: arguments)
    }
}

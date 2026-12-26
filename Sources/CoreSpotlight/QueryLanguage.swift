// The query strings of CSSearchQuery: comparisons of attributes with values, joined with `&&`, `||` and `!`.
//
//     title == "Notes*"cd && contentCreationDate > $time.today(-7)
//     InRange(rating, 3, 5) || keywords == "travel"
//
// Strings take `*` (any run) and `?` (one character) wildcards and the modifiers `c` (any case), `d` (any accents)
// and `w` (match words). Values are strings, numbers and `$time.now`, `$time.today`, `$time.yesterday`,
// `$time.this_week`, `$time.this_month`, `$time.this_year` (each with an optional offset in its own unit, seconds
// for `now`) and `$time.iso(2024-01-31T10:00:00Z)`. `*` as the attribute matches any text attribute. Attribute
// names are CSSearchableItemAttributeSet's properties, Spotlight's `kMDItem` names, or custom keys.

import Foundation

indirect enum SpotlightQuery {
    case all
    case none
    case not(SpotlightQuery)
    case and(SpotlightQuery, SpotlightQuery)
    case or(SpotlightQuery, SpotlightQuery)
    case compare(attribute: String, op: Operator, value: Value, modifiers: Set<Character>)
    case inRange(attribute: String, low: Value, high: Value)

    enum Operator: String {
        case equal = "==", notEqual = "!=", less = "<", greater = ">", lessOrEqual = "<=", greaterOrEqual = ">="
    }

    enum Value {
        case string(String)
        case number(Double)
        case date(Date)
    }

    struct ParseError: Error {}

    /// The parsed query, or nil when the string isn't a query.
    static func parse(_ string: String) -> SpotlightQuery? {
        var parser = Parser(Array(string.unicodeScalars))
        guard let query = try? parser.parseOr() else { return nil }
        parser.skipSpace()
        return parser.atEnd ? query : nil
    }

    // MARK: Evaluation

    func matches(_ item: CSSearchableItem) -> Bool {
        switch self {
        case .all: return true
        case .none: return false
        case .not(let query): return !query.matches(item)
        case .and(let a, let b): return a.matches(item) && b.matches(item)
        case .or(let a, let b): return a.matches(item) || b.matches(item)
        case .inRange(let attribute, let low, let high):
            return Self.values(of: attribute, in: item).contains {
                Self.compare($0, low, op: .greaterOrEqual, modifiers: []) && Self.compare($0, high, op: .lessOrEqual, modifiers: [])
            }
        case .compare(let attribute, let op, let value, let modifiers):
            let values = Self.values(of: attribute, in: item)
            if op == .notEqual {
                return !values.isEmpty && !values.contains { Self.compare($0, value, op: .equal, modifiers: modifiers) }
            }
            return values.contains { Self.compare($0, value, op: op, modifiers: modifiers) }
        }
    }

    /// The attribute's values on the item, arrays flattened. `*` and `**` are all the text values.
    static func values(of attribute: String, in item: CSSearchableItem) -> [Any] {
        let set = item.attributeSet
        if attribute == "*" || attribute == "**" {
            return set.attributes.values.flatMap(flatten).filter { $0 is String }
                + set.customValues.values.flatMap(flatten).filter { $0 is String }
        }
        var name = attribute
        if name.hasPrefix("kMDItem"), name.count > 7 {
            let rest = name.dropFirst(7)
            name = rest.prefix(1).lowercased() + rest.dropFirst()
        }
        switch name {
        case "uniqueIdentifier": return [item.uniqueIdentifier]
        case "domainIdentifier" where set.attributes["domainIdentifier"] == nil:
            return item.domainIdentifier.map { [$0] } ?? []
        default: break
        }
        if let value = set.attributes[name] { return flatten(value) }
        if let value = set.customValues[attribute] { return flatten(value) }
        return []
    }

    private static func flatten(_ value: Any) -> [Any] {
        switch value {
        case let array as [Any]: return array.flatMap(flatten)
        case let person as CSPerson: return [person.displayName as Any].compactMap { $0 as? String } + person.handles
        case let url as URL: return [url.absoluteString]
        case let type as UTType: return [type.identifier]
        case let string as NSString: return [String(describing: string)]
        default: return [value]
        }
    }

    private static func compare(_ attribute: Any, _ value: Value, op: Operator, modifiers: Set<Character>) -> Bool {
        switch (attribute, value) {
        case (let text as String, .string(let pattern)):
            if op == .equal || op == .notEqual {
                let matched = match(text, pattern, modifiers: modifiers)
                return op == .equal ? matched : !matched
            }
            return ordered(fold(text, modifiers).compare(fold(pattern, modifiers)), op)
        case (let date as Date, _):
            guard let other = value.date else { return false }
            return ordered(date.compare(other), op)
        case (let number as NSNumber, _):
            guard let other = value.number else { return false }
            let a = number.doubleValue
            return ordered(a == other ? .orderedSame : a < other ? .orderedAscending : .orderedDescending, op)
        default:
            return false
        }
    }

    private static func ordered(_ result: ComparisonResult, _ op: Operator) -> Bool {
        switch op {
        case .equal: return result == .orderedSame
        case .notEqual: return result != .orderedSame
        case .less: return result == .orderedAscending
        case .greater: return result == .orderedDescending
        case .lessOrEqual: return result != .orderedDescending
        case .greaterOrEqual: return result != .orderedAscending
        }
    }

    static func fold(_ text: String, _ modifiers: Set<Character>) -> String {
        var options: String.CompareOptions = []
        if modifiers.contains("c") { options.insert(.caseInsensitive) }
        if modifiers.contains("d") { options.insert(.diacriticInsensitive) }
        return options.isEmpty ? text : text.folding(options: options, locale: nil)
    }

    /// Whether `text` matches the wildcard pattern; with `w`, whether any of its words does.
    static func match(_ text: String, _ pattern: String, modifiers: Set<Character>) -> Bool {
        let p = Array(fold(pattern, modifiers))
        if wildcard(Array(fold(text, modifiers)), p) { return true }
        guard modifiers.contains("w") else { return false }
        return words(fold(text, modifiers)).contains { wildcard(Array($0), p) }
    }

    static func words(_ text: String) -> [String] {
        text.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
    }

    private static func wildcard(_ text: [Character], _ pattern: [Character]) -> Bool {
        var t = 0, p = 0, star = -1, mark = 0
        while t < text.count {
            if p < pattern.count, pattern[p] == "?" || pattern[p] == text[t] {
                t += 1
                p += 1
            } else if p < pattern.count, pattern[p] == "*" {
                star = p
                mark = t
                p += 1
            } else if star >= 0 {
                p = star + 1
                mark += 1
                t = mark
            } else {
                return false
            }
        }
        while p < pattern.count, pattern[p] == "*" { p += 1 }
        return p == pattern.count
    }
}

extension SpotlightQuery.Value {
    var date: Date? {
        switch self {
        case .date(let date): return date
        case .number(let seconds): return Date(timeIntervalSinceReferenceDate: seconds)
        case .string(let string): return ISO8601DateFormatter().date(from: string)
        }
    }

    var number: Double? {
        switch self {
        case .number(let number): return number
        case .date(let date): return date.timeIntervalSinceReferenceDate
        case .string(let string): return Double(string)
        }
    }
}

private struct Parser {
    let s: [Unicode.Scalar]
    var i = 0

    init(_ s: [Unicode.Scalar]) { self.s = s }

    var atEnd: Bool { i >= s.count }
    var peek: Unicode.Scalar? { i < s.count ? s[i] : nil }

    mutating func skipSpace() {
        while let c = peek, CharacterSet.whitespacesAndNewlines.contains(c) { i += 1 }
    }

    mutating func eat(_ token: String) -> Bool {
        skipSpace()
        let t = Array(token.unicodeScalars)
        guard i + t.count <= s.count, Array(s[i..<(i + t.count)]) == t else { return false }
        i += t.count
        return true
    }

    mutating func parseOr() throws -> SpotlightQuery {
        var left = try parseAnd()
        while eat("||") { left = .or(left, try parseAnd()) }
        return left
    }

    mutating func parseAnd() throws -> SpotlightQuery {
        var left = try parseUnary()
        while eat("&&") { left = .and(left, try parseUnary()) }
        return left
    }

    mutating func parseUnary() throws -> SpotlightQuery {
        skipSpace()
        if peek == "!", i + 1 < s.count, s[i + 1] != "=" {
            i += 1
            return .not(try parseUnary())
        }
        if eat("(") {
            let inner = try parseOr()
            guard eat(")") else { throw SpotlightQuery.ParseError() }
            return inner
        }
        let name = try identifier()
        if name == "true" { return .all }
        if name == "false" { return .none }
        if name == "InRange" {
            guard eat("(") else { throw SpotlightQuery.ParseError() }
            let attribute = try identifier()
            guard eat(",") else { throw SpotlightQuery.ParseError() }
            let low = try value().0
            guard eat(",") else { throw SpotlightQuery.ParseError() }
            let high = try value().0
            guard eat(")") else { throw SpotlightQuery.ParseError() }
            return .inRange(attribute: attribute, low: low, high: high)
        }
        let op = try comparison()
        let (value, modifiers) = try value()
        return .compare(attribute: name, op: op, value: value, modifiers: modifiers)
    }

    mutating func identifier() throws -> String {
        skipSpace()
        if eat("**") { return "**" }
        if eat("*") { return "*" }
        var name = ""
        while let c = peek, CharacterSet.alphanumerics.contains(c) || c == "_" || c == "." || c == "-" || c == ":" {
            name.unicodeScalars.append(c)
            i += 1
        }
        guard !name.isEmpty else { throw SpotlightQuery.ParseError() }
        return name
    }

    mutating func comparison() throws -> SpotlightQuery.Operator {
        for op in ["==", "!=", "<=", ">=", "<", ">", "="] where eat(op) {
            return op == "=" ? .equal : SpotlightQuery.Operator(rawValue: op)!
        }
        throw SpotlightQuery.ParseError()
    }

    mutating func value() throws -> (SpotlightQuery.Value, Set<Character>) {
        skipSpace()
        if peek == "\"" || peek == "'" {
            let quote = peek!
            i += 1
            var text = ""
            while let c = peek, c != quote {
                if c == "\\", i + 1 < s.count {
                    i += 1
                    text.unicodeScalars.append(s[i])
                } else {
                    text.unicodeScalars.append(c)
                }
                i += 1
            }
            guard peek == quote else { throw SpotlightQuery.ParseError() }
            i += 1
            var modifiers = Set<Character>()
            while let c = peek, "cdwt".unicodeScalars.contains(c) {
                modifiers.insert(Character(c))
                i += 1
            }
            return (.string(text), modifiers)
        }
        if eat("$time.") { return (.date(try time()), []) }
        var number = ""
        while let c = peek, CharacterSet.decimalDigits.contains(c) || "+-.eE".unicodeScalars.contains(c) {
            number.unicodeScalars.append(c)
            i += 1
        }
        guard let value = Double(number) else { throw SpotlightQuery.ParseError() }
        return (.number(value), [])
    }

    /// A `$time.` value, after the prefix.
    mutating func time() throws -> Date {
        var name = ""
        while let c = peek, CharacterSet.letters.contains(c) || c == "_" {
            name.unicodeScalars.append(c)
            i += 1
        }
        var argument: String?
        if peek == "(" {
            i += 1
            var text = ""
            while let c = peek, c != ")" {
                text.unicodeScalars.append(c)
                i += 1
            }
            guard peek == ")" else { throw SpotlightQuery.ParseError() }
            i += 1
            argument = text.trimmingCharacters(in: .whitespaces)
        }
        let calendar = Calendar.current
        let now = Date()
        let offset = Int(argument ?? "0") ?? 0
        func start(_ component: Calendar.Component) -> Date {
            calendar.dateInterval(of: component, for: now)?.start ?? now
        }
        switch name {
        case "now": return now.addingTimeInterval(TimeInterval(offset))
        case "today": return calendar.date(byAdding: .day, value: offset, to: start(.day)) ?? now
        case "yesterday": return calendar.date(byAdding: .day, value: offset - 1, to: start(.day)) ?? now
        case "this_week": return calendar.date(byAdding: .weekOfYear, value: offset, to: start(.weekOfYear)) ?? now
        case "this_month": return calendar.date(byAdding: .month, value: offset, to: start(.month)) ?? now
        case "this_year": return calendar.date(byAdding: .year, value: offset, to: start(.year)) ?? now
        case "iso":
            guard let argument else { throw SpotlightQuery.ParseError() }
            let formatter = ISO8601DateFormatter()
            if let date = formatter.date(from: argument) { return date }
            formatter.formatOptions = [.withFullDate]
            if let date = formatter.date(from: argument) { return date }
            throw SpotlightQuery.ParseError()
        default:
            throw SpotlightQuery.ParseError()
        }
    }
}

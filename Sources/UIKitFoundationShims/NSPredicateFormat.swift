// Format-string predicates and key-based sort descriptors. Android's Foundation has neither (it marks
// `NSPredicate(format:)` and `NSSortDescriptor(key:ascending:)` unavailable, as it has no key-value coding), so
// these declarations take their place: they parse the format here and build block predicates and comparator
// sort descriptors that read values by key, through `value(forKey:)`.
import Foundation

#if !canImport(Darwin)
extension NSPredicate {
    /// A predicate parsed from `predicateFormat`, with `%@`, `%K`, `%d`, `%f` and the other specifiers filled from
    /// `args` in order.
    ///
    /// Differs from iOS: the arguments are `Any`, as Android's Foundation can't pass arrays, sets, dates or UUIDs as
    /// `CVarArg`. A format that doesn't parse stops the app, as iOS raises an exception.
    public convenience init(format predicateFormat: String, _ args: Any...) {
        self.init(format: predicateFormat, argumentArray: args)
    }

    /// A predicate parsed from `predicateFormat`, with its specifiers filled from `arguments` in order.
    public convenience init(format predicateFormat: String, argumentArray arguments: [Any]?) {
        let node: _PredicateNode
        do {
            var parser = _PredicateParser(predicateFormat, arguments: arguments ?? [])
            node = try parser.parse()
        } catch {
            preconditionFailure("Unable to parse the format string \"\(predicateFormat)\": \(error)")
        }
        self.init { object, bindings in node.evaluate(object, bindings ?? [:]) }
        _ShimOrigins.record(self, "format:\(predicateFormat) args:\(arguments ?? [])")
    }
}

extension NSSortDescriptor {
    /// Sorts by the value at `key` (a dotted key path), read with `value(forKey:)`, compared with `compare:`.
    /// Missing values sort first.
    public convenience init(key: String?, ascending: Bool) {
        self.init(key: key, ascending: ascending, selector: nil)
    }

    /// Sorts by the value at `key`, compared by `selector`: `compare:`, `caseInsensitiveCompare:`,
    /// `localizedCompare:`, `localizedCaseInsensitiveCompare:` or `localizedStandardCompare:`. Other selectors
    /// compare as `compare:` does, as nothing can look a method up by name here.
    public convenience init(key: String?, ascending: Bool, selector: Selector?) {
        let path = key.map(_PredicateKeyPath.components) ?? []
        let method = selector?.name ?? "compare:"
        self.init(keyPath: \NSObject.self, ascending: ascending) { a, b in
            let left: Any? = path.isEmpty ? a : _PredicateKeyPath.value(of: a, path: path)
            let right: Any? = path.isEmpty ? b : _PredicateKeyPath.value(of: b, path: path)
            return _PredicateValues.sortOrder(left, right, selector: method)
        }
        _ShimOrigins.record(self, "key:\(key ?? "") ascending:\(ascending) selector:\(method)")
    }

    /// Sorts by the value at `key` with `cmptr`.
    public convenience init(key: String?, ascending: Bool, comparator cmptr: @escaping Comparator) {
        let path = key.map(_PredicateKeyPath.components) ?? []
        self.init(keyPath: \NSObject.self, ascending: ascending) { a, b in
            let left: Any? = path.isEmpty ? a : _PredicateKeyPath.value(of: a, path: path)
            let right: Any? = path.isEmpty ? b : _PredicateKeyPath.value(of: b, path: path)
            switch (left, right) {
            case (nil, nil): return .orderedSame
            case (nil, _): return .orderedAscending
            case (_, nil): return .orderedDescending
            case let (l?, r?): return cmptr(l, r)
            }
        }
    }
}
#endif

/// What the predicates and sort descriptors above were made from (their format and arguments, or key and order),
/// so that two made the same way can be told apart from different ones, as iOS compares them.
public enum _ShimOrigins {
    private final class Entry {
        weak var object: AnyObject?
        let origin: String
        init(_ object: AnyObject, _ origin: String) {
            self.object = object
            self.origin = origin
        }
    }

    private static let lock = NSLock()
    nonisolated(unsafe) private static var entries: [ObjectIdentifier: Entry] = [:]
    nonisolated(unsafe) private static var pruneAt = 256

    static func record(_ object: AnyObject, _ origin: String) {
        lock.lock()
        defer { lock.unlock() }
        entries[ObjectIdentifier(object)] = Entry(object, origin)
        if entries.count >= pruneAt {
            entries = entries.filter { $0.value.object != nil }
            pruneAt = max(256, entries.count * 2)
        }
    }

    /// What `object` was made from, if it's a format predicate or key sort descriptor.
    public static func origin(of object: AnyObject) -> String? {
        lock.lock()
        defer { lock.unlock() }
        guard let entry = entries[ObjectIdentifier(object)], entry.object === object else { return nil }
        return entry.origin
    }
}

/// A value that predicates compare as another value: managed objects compare by their object IDs, so that
/// `SELF == %@` matches an object or its ID.
public protocol _PredicateComparableValue {
    var _predicateComparisonValue: AnyHashable { get }
}

// MARK: Key paths

/// Reading values along key paths the way key-value coding does, including through collections (`items.name`
/// gives every item's name) and the `@count`, `@sum`, `@avg`, `@min`, `@max` and `@distinctUnionOfObjects`
/// operators.
public enum _PredicateKeyPath {
    public static func components(_ keyPath: String) -> [String] {
        keyPath.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
    }

    /// The value at `path` from `object`. A step through a collection gives an array of the elements' values.
    public static func value(of object: Any?, path: [String]) -> Any? {
        var current: Any? = object
        for (index, key) in path.enumerated() {
            guard let value = current else { return nil }
            if key == "SELF" || key == "self" { continue }
            if key.hasPrefix("@") {
                let elements = _PredicateValues.collection(value) ?? [value]
                let rest = Array(path[(index + 1)...])
                return collectionOperator(key, elements, rest)
            }
            if let elements = _PredicateValues.collection(value) {
                current = elements.flatMap { element -> [Any] in
                    guard let v = self.value(forKey: key, of: element) else { return [] }
                    return _PredicateValues.collection(v) ?? [v]
                }
            } else {
                current = self.value(forKey: key, of: value)
            }
        }
        return current
    }

    private static func collectionOperator(_ name: String, _ elements: [Any], _ rest: [String]) -> Any? {
        let values = rest.isEmpty ? elements : elements.compactMap { value(of: $0, path: rest) }
        switch name.lowercased() {
        case "@count": return values.count
        case "@sum":
            return values.reduce(0.0) { $0 + (_PredicateValues.number($1) ?? 0) }
        case "@avg":
            let numbers = values.compactMap(_PredicateValues.number)
            return numbers.isEmpty ? nil : numbers.reduce(0, +) / Double(numbers.count)
        case "@min":
            return values.min { _PredicateValues.order($0, $1, []) == .orderedAscending }
        case "@max":
            return values.max { _PredicateValues.order($0, $1, []) == .orderedAscending }
        case "@distinctunionofobjects":
            var seen: [Any] = []
            for v in values where !seen.contains(where: { _PredicateValues.equal($0, v, []) }) { seen.append(v) }
            return seen
        case "@unionofobjects": return values
        default: return nil
        }
    }

    /// One step: dictionaries' entries, else the object's `value(forKey:)` (key-value coding).
    public static func value(forKey key: String, of object: Any) -> Any? {
        switch object {
        case let dictionary as [String: Any]: return dictionary[key].flatMap(KeyValueCoding.unwrapped)
        case let dictionary as [AnyHashable: Any]: return dictionary[key].flatMap(KeyValueCoding.unwrapped)
        case let dictionary as NSDictionary: return dictionary.object(forKey: key).flatMap(KeyValueCoding.unwrapped)
        case is NSNull: return nil
        case let object as NSObjectProtocol: return object.value(forKey: key).flatMap(KeyValueCoding.unwrapped)
        default:
            if let found = KeyValueCoding.reflectedValue(of: object, forKey: key) { return found }
            return nil
        }
    }
}

// MARK: Comparing

public struct _PredicateOptions: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let caseInsensitive = _PredicateOptions(rawValue: 1)
    public static let diacriticInsensitive = _PredicateOptions(rawValue: 2)
    public static let normalized = _PredicateOptions(rawValue: 4)
}

/// How predicates and sort descriptors compare values: numbers by value whatever their type, strings with the
/// `[cd]` options, and dates, UUIDs, data and objects by equality.
public enum _PredicateValues {
    /// The elements of an array, set, ordered set or their Foundation classes; nil for anything else.
    public static func collection(_ value: Any) -> [Any]? {
        switch value {
        case is String, is NSString: return nil
        case let set as NSSet: return set.allObjects
        case let set as NSOrderedSet: return set.array
        case let array as NSArray: return array.map { $0 }
        case let array as [Any]: return array
        default:
            let mirror = Mirror(reflecting: value)
            if mirror.displayStyle == .set || mirror.displayStyle == .collection {
                return mirror.children.map(\.value)
            }
            return nil
        }
    }

    /// A number's value, for numbers and booleans of any type.
    public static func number(_ value: Any) -> Double? {
        switch value {
        case let v as Bool: return v ? 1 : 0
        case let v as Int: return Double(v)
        case let v as Int8: return Double(v)
        case let v as Int16: return Double(v)
        case let v as Int32: return Double(v)
        case let v as Int64: return Double(v)
        case let v as UInt: return Double(v)
        case let v as UInt8: return Double(v)
        case let v as UInt16: return Double(v)
        case let v as UInt32: return Double(v)
        case let v as UInt64: return Double(v)
        case let v as Double: return v
        case let v as Float: return Double(v)
        case let v as CGFloat: return Double(v)
        case let v as Decimal: return NSDecimalNumber(decimal: v).doubleValue
        case let v as NSNumber: return v.doubleValue
        default: return nil
        }
    }

    static func string(_ value: Any) -> String? {
        switch value {
        case let s as String: return s
        case let s as NSString: return s as String
        case let s as Substring: return String(s)
        default: return nil
        }
    }

    static func fold(_ s: String, _ options: _PredicateOptions) -> String {
        var result = s
        if options.contains(.diacriticInsensitive) {
            result = result.folding(options: .diacriticInsensitive, locale: nil)
        }
        if options.contains(.caseInsensitive) { result = result.lowercased() }
        return result
    }

    private static func comparable(_ value: Any) -> Any {
        if let convertible = value as? _PredicateComparableValue { return convertible._predicateComparisonValue }
        return value
    }

    /// Whether `a` and `b` are equal.
    public static func equal(_ a: Any?, _ b: Any?, _ options: _PredicateOptions) -> Bool {
        let a = a.flatMap { $0 is NSNull ? nil : $0 }, b = b.flatMap { $0 is NSNull ? nil : $0 }
        guard let a, let b else { return a == nil && b == nil }
        if let x = number(a), let y = number(b) { return x == y }
        if let x = string(a), let y = string(b) { return fold(x, options) == fold(y, options) }
        let l = comparable(a), r = comparable(b)
        switch (l, r) {
        case let (x as Date, y as Date): return x == y
        case let (x as UUID, y as UUID): return x == y
        case let (x as Data, y as Data): return x == y
        case let (x as URL, y as URL): return x == y
        default: break
        }
        if let x = l as? AnyHashable, let y = r as? AnyHashable, x == y { return true }
        if let x = l as? NSObject, let y = r as? NSObject { return x.isEqual(y) }
        if type(of: l) is AnyClass, type(of: r) is AnyClass { return (l as AnyObject) === (r as AnyObject) }
        return false
    }

    /// The order of `a` and `b`, or nil when they can't be ordered.
    public static func order(_ a: Any?, _ b: Any?, _ options: _PredicateOptions) -> ComparisonResult? {
        guard let a, let b else { return nil }
        if let x = number(a), let y = number(b) {
            return x < y ? .orderedAscending : x > y ? .orderedDescending : .orderedSame
        }
        if let x = string(a), let y = string(b) {
            let l = fold(x, options), r = fold(y, options)
            return l < r ? .orderedAscending : l > r ? .orderedDescending : .orderedSame
        }
        switch (a, b) {
        case let (x as Date, y as Date): return x < y ? .orderedAscending : x > y ? .orderedDescending : .orderedSame
        case let (x as UUID, y as UUID):
            return x.uuidString < y.uuidString ? .orderedAscending : x.uuidString > y.uuidString ? .orderedDescending : .orderedSame
        default: return nil
        }
    }

    /// The order a sort descriptor gives `a` and `b` with the comparison `selector` names. Missing values first.
    public static func sortOrder(_ a: Any?, _ b: Any?, selector: String) -> ComparisonResult {
        let a = a.flatMap { $0 is NSNull ? nil : $0 }, b = b.flatMap { $0 is NSNull ? nil : $0 }
        switch (a, b) {
        case (nil, nil): return .orderedSame
        case (nil, _): return .orderedAscending
        case (_, nil): return .orderedDescending
        default: break
        }
        if let x = a.flatMap(string), let y = b.flatMap(string) {
            switch selector {
            case "caseInsensitiveCompare:": return x.caseInsensitiveCompare(y)
            case "localizedCompare:": return x.compare(y, locale: Locale.current)
            case "localizedCaseInsensitiveCompare:": return x.compare(y, options: .caseInsensitive, locale: Locale.current)
            case "localizedStandardCompare:":
                return x.compare(y, options: [.caseInsensitive, .numeric], locale: Locale.current)
            default: return x.compare(y)
            }
        }
        return order(a, b, []) ?? .orderedSame
    }
}

// MARK: Parsed predicates

enum _PredicateQuantifier { case none, any, all, noneOf }

enum _PredicateOperator: Equatable {
    case equal, notEqual, less, lessOrEqual, greater, greaterOrEqual
    case beginsWith, endsWith, contains, like, matches, `in`, between
}

indirect enum _PredicateExpression {
    case constant(Any?)
    case keyPath([String])
    case variable(String, [String])
    case aggregate([_PredicateExpression])
    case subquery(_PredicateExpression, String, _PredicateNode, [String])

    func value(_ object: Any?, _ variables: [String: Any]) -> Any? {
        switch self {
        case .constant(let value): return value
        case .keyPath(let path): return _PredicateKeyPath.value(of: object, path: path)
        case .variable(let name, let path):
            let base = variables[name]
            return path.isEmpty ? base : _PredicateKeyPath.value(of: base, path: path)
        case .aggregate(let items): return items.map { $0.value(object, variables) ?? NSNull() }
        case .subquery(let collection, let name, let predicate, let path):
            let elements = collection.value(object, variables).flatMap(_PredicateValues.collection) ?? []
            let matching: [Any] = elements.filter { element in
                var inner = variables
                inner[name] = element
                return predicate.evaluate(element, inner)
            }
            return path.isEmpty ? matching : _PredicateKeyPath.value(of: matching, path: path)
        }
    }
}

indirect enum _PredicateNode {
    case constant(Bool)
    case and([_PredicateNode])
    case or([_PredicateNode])
    case not(_PredicateNode)
    case comparison(_PredicateExpression, _PredicateOperator, _PredicateExpression, _PredicateQuantifier, _PredicateOptions)

    func evaluate(_ object: Any?, _ variables: [String: Any]) -> Bool {
        switch self {
        case .constant(let value): return value
        case .and(let nodes): return nodes.allSatisfy { $0.evaluate(object, variables) }
        case .or(let nodes): return nodes.contains { $0.evaluate(object, variables) }
        case .not(let node): return !node.evaluate(object, variables)
        case let .comparison(left, op, right, quantifier, options):
            let lhs = left.value(object, variables), rhs = right.value(object, variables)
            let elements = lhs.flatMap(_PredicateValues.collection)
            switch quantifier {
            case .any: return (elements ?? []).contains { Self.compare($0, op, rhs, options) }
            case .all: return (elements ?? []).allSatisfy { Self.compare($0, op, rhs, options) }
            case .noneOf: return !(elements ?? []).contains { Self.compare($0, op, rhs, options) }
            case .none:
                // A to-many key path on the left is compared element by element, as with ANY.
                if let elements, op != .contains, op != .in, op != .between {
                    return elements.contains { Self.compare($0, op, rhs, options) }
                }
                return Self.compare(lhs, op, rhs, options)
            }
        }
    }

    static func compare(_ lhs: Any?, _ op: _PredicateOperator, _ rhs: Any?, _ options: _PredicateOptions) -> Bool {
        typealias V = _PredicateValues
        switch op {
        case .equal: return V.equal(lhs, rhs, options)
        case .notEqual: return !V.equal(lhs, rhs, options)
        case .less: return V.order(lhs, rhs, options) == .orderedAscending
        case .lessOrEqual: return [.orderedAscending, .orderedSame].contains(V.order(lhs, rhs, options))
        case .greater: return V.order(lhs, rhs, options) == .orderedDescending
        case .greaterOrEqual: return [.orderedDescending, .orderedSame].contains(V.order(lhs, rhs, options))
        case .beginsWith, .endsWith:
            guard let l = lhs.flatMap(V.string), let r = rhs.flatMap(V.string) else { return false }
            let a = V.fold(l, options), b = V.fold(r, options)
            return op == .beginsWith ? a.hasPrefix(b) : a.hasSuffix(b)
        case .contains:
            if let l = lhs.flatMap(V.string), let r = rhs.flatMap(V.string) {
                let b = V.fold(r, options)
                return b.isEmpty || V.fold(l, options).contains(b)
            }
            if let elements = lhs.flatMap(V.collection) { return elements.contains { V.equal($0, rhs, options) } }
            return false
        case .in:
            if let elements = rhs.flatMap(V.collection) { return elements.contains { V.equal(lhs, $0, options) } }
            if let l = lhs.flatMap(V.string), let r = rhs.flatMap(V.string) {
                return V.fold(r, options).contains(V.fold(l, options))
            }
            return false
        case .between:
            guard let bounds = rhs.flatMap(V.collection), bounds.count == 2 else { return false }
            return [.orderedDescending, .orderedSame].contains(V.order(lhs, bounds[0], options))
                && [.orderedAscending, .orderedSame].contains(V.order(lhs, bounds[1], options))
        case .like, .matches:
            guard let l = lhs.flatMap(V.string), let r = rhs.flatMap(V.string) else { return false }
            var pattern = r
            if op == .like {
                pattern = NSRegularExpression.escapedPattern(for: r)
                    .replacingOccurrences(of: "\\*", with: ".*").replacingOccurrences(of: "\\?", with: ".")
            }
            let subject = options.contains(.diacriticInsensitive) ? V.fold(l, [.diacriticInsensitive]) : l
            if options.contains(.diacriticInsensitive) { pattern = V.fold(pattern, [.diacriticInsensitive]) }
            let regexOptions: NSRegularExpression.Options = options.contains(.caseInsensitive) ? [.caseInsensitive] : []
            guard let regex = try? NSRegularExpression(pattern: "^(?:" + pattern + ")$", options: regexOptions) else {
                return false
            }
            let range = NSRange(subject.startIndex..., in: subject)
            return regex.firstMatch(in: subject, options: [], range: range) != nil
        }
    }
}

// MARK: Parsing

struct _PredicateParseError: Error, CustomStringConvertible {
    var description: String
}

struct _PredicateParser {
    enum Token: Equatable {
        case word(String)
        case string(String)
        case number(String)
        case symbol(String)
        case specifier(String)
        case variable(String)
        case end
    }

    private var tokens: [Token] = []
    private var position = 0
    private var arguments: [Any]
    private var argumentIndex = 0

    init(_ format: String, arguments: [Any]) {
        self.arguments = arguments
        tokens = Self.tokenize(Array(format))
    }

    mutating func parse() throws -> _PredicateNode {
        if case .error(let message)? = tokenizeError { throw _PredicateParseError(description: message) }
        let node = try parseOr()
        guard peek == .end else { throw _PredicateParseError(description: "unexpected \(peek)") }
        return node
    }

    private enum TokenizeError { case error(String) }
    private var tokenizeError: TokenizeError? {
        if case .symbol(let s)? = tokens.last, s.hasPrefix("!error:") { return .error(String(s.dropFirst(7))) }
        return nil
    }

    private static func tokenize(_ chars: [Character]) -> [Token] {
        var tokens: [Token] = []
        var i = 0
        func isWordStart(_ c: Character) -> Bool { c.isLetter || c == "_" || c == "@" || c == "#" }
        func isWord(_ c: Character) -> Bool { c.isLetter || c.isNumber || c == "_" || c == "@" || c == "#" }
        while i < chars.count {
            let c = chars[i]
            if c.isWhitespace { i += 1; continue }
            if c == "\"" || c == "'" {
                var value = ""
                i += 1
                while i < chars.count, chars[i] != c {
                    if chars[i] == "\\", i + 1 < chars.count {
                        i += 1
                        switch chars[i] {
                        case "n": value.append("\n")
                        case "t": value.append("\t")
                        case "r": value.append("\r")
                        default: value.append(chars[i])
                        }
                    } else {
                        value.append(chars[i])
                    }
                    i += 1
                }
                if i >= chars.count { return tokens + [.symbol("!error:unterminated string")] }
                i += 1
                tokens.append(.string(value))
                continue
            }
            if c.isNumber || (c == "." && i + 1 < chars.count && chars[i + 1].isNumber) {
                var value = ""
                if c == "0", i + 1 < chars.count, chars[i + 1] == "x" || chars[i + 1] == "X" {
                    i += 2
                    while i < chars.count, chars[i].isHexDigit { value.append(chars[i]); i += 1 }
                    tokens.append(.number(String(Int(value, radix: 16) ?? 0)))
                    continue
                }
                while i < chars.count, chars[i].isNumber || chars[i] == "." || chars[i] == "e" || chars[i] == "E"
                    || ((chars[i] == "-" || chars[i] == "+") && (value.last == "e" || value.last == "E")) {
                    value.append(chars[i]); i += 1
                }
                tokens.append(.number(value))
                continue
            }
            if c == "%" {
                i += 1
                var spec = ""
                while i < chars.count, "lhqzjt".contains(chars[i]) { i += 1 }
                if i < chars.count { spec = String(chars[i]); i += 1 }
                tokens.append(spec == "%" ? .symbol("%") : .specifier(spec))
                continue
            }
            if c == "$" {
                i += 1
                var name = ""
                while i < chars.count, isWord(chars[i]) { name.append(chars[i]); i += 1 }
                tokens.append(.variable(name))
                continue
            }
            if isWordStart(c) {
                var word = ""
                while i < chars.count, isWord(chars[i]) { word.append(chars[i]); i += 1 }
                tokens.append(.word(word))
                continue
            }
            let two = i + 1 < chars.count ? String([c, chars[i + 1]]) : ""
            if ["==", "!=", "<>", "<=", "=<", ">=", "=>", "&&", "||"].contains(two) {
                tokens.append(.symbol(two)); i += 2; continue
            }
            if "=<>!(){},.[]".contains(c) { tokens.append(.symbol(String(c))); i += 1; continue }
            return tokens + [.symbol("!error:unexpected character \(c)")]
        }
        tokens.append(.end)
        return tokens
    }

    private var peek: Token { position < tokens.count ? tokens[position] : .end }
    private mutating func next() -> Token {
        defer { position += 1 }
        return peek
    }

    private func isKeyword(_ token: Token, _ names: String...) -> Bool {
        if case .word(let w) = token { return names.contains(w.uppercased()) }
        return false
    }

    private mutating func parseOr() throws -> _PredicateNode {
        var nodes = [try parseAnd()]
        while isKeyword(peek, "OR") || peek == .symbol("||") {
            _ = next()
            nodes.append(try parseAnd())
        }
        return nodes.count == 1 ? nodes[0] : .or(nodes)
    }

    private mutating func parseAnd() throws -> _PredicateNode {
        var nodes = [try parseNot()]
        while isKeyword(peek, "AND") || peek == .symbol("&&") {
            _ = next()
            nodes.append(try parseNot())
        }
        return nodes.count == 1 ? nodes[0] : .and(nodes)
    }

    private mutating func parseNot() throws -> _PredicateNode {
        if isKeyword(peek, "NOT") || peek == .symbol("!") {
            _ = next()
            return .not(try parseNot())
        }
        return try parsePrimary()
    }

    private mutating func parsePrimary() throws -> _PredicateNode {
        if peek == .symbol("(") {
            _ = next()
            let node = try parseOr()
            guard next() == .symbol(")") else { throw _PredicateParseError(description: "expected )") }
            return node
        }
        if isKeyword(peek, "TRUEPREDICATE") { _ = next(); return .constant(true) }
        if isKeyword(peek, "FALSEPREDICATE") { _ = next(); return .constant(false) }
        var quantifier = _PredicateQuantifier.none
        if isKeyword(peek, "ANY", "SOME") { _ = next(); quantifier = .any }
        else if isKeyword(peek, "ALL") { _ = next(); quantifier = .all }
        else if isKeyword(peek, "NONE") { _ = next(); quantifier = .noneOf }
        let left = try parseExpression()
        var negate = false
        if isKeyword(peek, "NOT") { _ = next(); negate = true }
        let op = try parseOperator()
        var options: _PredicateOptions = []
        if peek == .symbol("[") {
            _ = next()
            if case .word(let flags) = next() {
                for flag in flags.lowercased() {
                    switch flag {
                    case "c": options.insert(.caseInsensitive)
                    case "d": options.insert(.diacriticInsensitive)
                    case "n": options.insert(.normalized)
                    default: break
                    }
                }
            }
            guard next() == .symbol("]") else { throw _PredicateParseError(description: "expected ]") }
        }
        let right = try parseExpression()
        let node = _PredicateNode.comparison(left, op, right, quantifier, options)
        return negate ? .not(node) : node
    }

    private mutating func parseOperator() throws -> _PredicateOperator {
        let token = next()
        switch token {
        case .symbol("="), .symbol("=="): return .equal
        case .symbol("!="), .symbol("<>"): return .notEqual
        case .symbol("<"): return .less
        case .symbol("<="), .symbol("=<"): return .lessOrEqual
        case .symbol(">"): return .greater
        case .symbol(">="), .symbol("=>"): return .greaterOrEqual
        case .word(let w):
            switch w.uppercased() {
            case "BEGINSWITH": return .beginsWith
            case "ENDSWITH": return .endsWith
            case "CONTAINS": return .contains
            case "LIKE": return .like
            case "MATCHES": return .matches
            case "IN": return .in
            case "BETWEEN": return .between
            default: break
            }
        default: break
        }
        throw _PredicateParseError(description: "expected an operator, found \(token)")
    }

    private mutating func nextArgument() throws -> Any? {
        guard argumentIndex < arguments.count else { throw _PredicateParseError(description: "too few arguments") }
        defer { argumentIndex += 1 }
        let value = arguments[argumentIndex]
        return KeyValueCoding.unwrapped(value)
    }

    private mutating func parseKeyPathSuffix() throws -> [String] {
        var path: [String] = []
        while peek == .symbol(".") {
            _ = next()
            switch next() {
            case .word(let w): path.append(w.hasPrefix("#") ? String(w.dropFirst()) : w)
            case .specifier("K"):
                path += _PredicateKeyPath.components((try nextArgument()).map { "\($0)" } ?? "")
            case let token: throw _PredicateParseError(description: "expected a key after ., found \(token)")
            }
        }
        return path
    }

    private mutating func parseExpression() throws -> _PredicateExpression {
        let token = next()
        switch token {
        case .string(let s): return .constant(s)
        case .number(let n):
            // Unwrap before erasing to Any. A boxed Int.none would bypass the floating-point fallback.
            if let integer = Int(n) { return .constant(integer) }
            return .constant(Double(n) ?? 0)
        case .variable(let name): return .variable(name, try parseKeyPathSuffix())
        case .specifier(let spec):
            let value = try nextArgument()
            switch spec {
            case "K":
                let path = _PredicateKeyPath.components(value.map { "\($0)" } ?? "")
                return .keyPath(path + (try parseKeyPathSuffix()))
            case "@", "s", "S", "c": return .constant(value)
            default: return .constant(value)
            }
        case .symbol("{"):
            var items: [_PredicateExpression] = []
            if peek != .symbol("}") {
                items.append(try parseExpression())
                while peek == .symbol(",") {
                    _ = next()
                    items.append(try parseExpression())
                }
            }
            guard next() == .symbol("}") else { throw _PredicateParseError(description: "expected }") }
            return .aggregate(items)
        case .word(let word):
            switch word.uppercased() {
            case "NIL", "NULL": return .constant(nil)
            case "YES", "TRUE": return .constant(true)
            case "NO", "FALSE": return .constant(false)
            case "SUBQUERY" where peek == .symbol("("):
                _ = next()
                let collection = try parseExpression()
                guard next() == .symbol(","), case .variable(let name) = next(), next() == .symbol(",") else {
                    throw _PredicateParseError(description: "malformed SUBQUERY")
                }
                let predicate = try parseOr()
                guard next() == .symbol(")") else { throw _PredicateParseError(description: "expected ) after SUBQUERY") }
                return .subquery(collection, name, predicate, try parseKeyPathSuffix())
            default:
                let first = word.hasPrefix("#") ? String(word.dropFirst()) : word
                return .keyPath([first.uppercased() == "SELF" ? "SELF" : first] + (try parseKeyPathSuffix()))
            }
        default:
            throw _PredicateParseError(description: "expected a value, found \(token)")
        }
    }
}

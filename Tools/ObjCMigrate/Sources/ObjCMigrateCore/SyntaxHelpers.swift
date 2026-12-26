// Questions about syntax that the index and the rewriter both ask: which platform an `#if` clause is for, which
// attributes a declaration has, and how a method is named.
import SwiftParser
import SwiftSyntax

/// Which platforms some code is compiled for, as far as its `#if` clauses tell.
enum Platform {
    /// Both, or can't tell: rewritten to build on both.
    case shared
    /// Only where the ObjC runtime is (`#if _runtime(_ObjC)`, `#if os(iOS)`), or nowhere (`#if os(Linux)`):
    /// left as it is.
    case apple
    /// Only without it (`#if !_runtime(_ObjC)`, `#if os(Android)`): rewritten for Android only.
    case android

    /// Whether code can be compiled for Android, and for some platform with the ObjC runtime.
    var reach: (android: Bool, apple: Bool) {
        switch self {
        case .shared: return (true, true)
        case .apple: return (false, true)
        case .android: return (true, false)
        }
    }

    init(android: Bool, apple: Bool) {
        self = android ? (apple ? .shared : .android) : .apple
    }

    /// A condition's value: true, false, or unknown (`DEBUG`, `os(iOS)` among the Apple platforms).
    enum Value {
        case yes, no, unknown

        static prefix func ! (value: Value) -> Value {
            switch value {
            case .yes: return .no
            case .no: return .yes
            case .unknown: return .unknown
            }
        }

        static func && (lhs: Value, rhs: Value) -> Value {
            if lhs == .no || rhs == .no { return .no }
            return lhs == .yes && rhs == .yes ? .yes : .unknown
        }

        static func || (lhs: Value, rhs: Value) -> Value {
            if lhs == .yes || rhs == .yes { return .yes }
            return lhs == .no && rhs == .no ? .no : .unknown
        }
    }

    /// The two kinds of platform a condition is weighed on.
    enum World { case android, apple }

    /// What each condition is on Android (`os(Android)` true, `os(Linux)` false), and on the platforms with the
    /// ObjC runtime, where `_runtime(_ObjC)` is true and which of them it is isn't known. `canImport(ObjectiveC)`
    /// holds on Android too, with AndroidKit's module (the migration has made the others `_runtime(_ObjC)` by now).
    private static let atoms: [String: (android: Value, apple: Value)] = {
        var table: [String: (android: Value, apple: Value)] = [
            "canImport(ObjectiveC)": (.yes, .yes), "canImport(Darwin)": (.no, .yes), "_runtime(_ObjC)": (.no, .yes),
            "_runtime(_Native)": (.yes, .no), "os(Android)": (.yes, .no), "canImport(Android)": (.yes, .no),
            "targetEnvironment(macCatalyst)": (.no, .unknown), "targetEnvironment(simulator)": (.no, .unknown),
            "true": (.yes, .yes), "false": (.no, .no),
        ]
        for os in ["iOS", "macOS", "OSX", "tvOS", "watchOS", "visionOS", "xrOS"] { table["os(\(os))"] = (.no, .unknown) }
        for os in ["Linux", "Windows", "FreeBSD", "OpenBSD", "WASI", "Cygwin", "Haiku", "PS4", "none"] {
            table["os(\(os))"] = (.no, .no)
        }
        return table
    }()

    static func value(of condition: ExprSyntax, in world: World) -> Value {
        evaluate(condition.trimmedDescription.filter { !$0.isWhitespace }, in: world)
    }

    private static func evaluate(_ text: String, in world: World) -> Value {
        var text = text
        while text.hasPrefix("("), text.hasSuffix(")"), balanced(String(text.dropFirst().dropLast())) {
            text = String(text.dropFirst().dropLast())
        }
        if let parts = split(text, on: "||") {
            return parts.map { evaluate($0, in: world) }.reduce(.no, ||)
        }
        if let parts = split(text, on: "&&") {
            return parts.map { evaluate($0, in: world) }.reduce(.yes, &&)
        }
        if text.hasPrefix("!") { return !evaluate(String(text.dropFirst()), in: world) }
        guard let atom = atoms[text] else { return .unknown }
        return world == .android ? atom.android : atom.apple
    }

    private static func balanced(_ text: String) -> Bool {
        var depth = 0
        for c in text {
            if c == "(" { depth += 1 } else if c == ")" { depth -= 1; if depth < 0 { return false } }
        }
        return depth == 0
    }

    /// The operands of `op` at the top level of `text`, or nil when it isn't there.
    private static func split(_ text: String, on op: String) -> [String]? {
        var parts: [String] = []
        var depth = 0
        var current = ""
        var i = text.startIndex
        while i < text.endIndex {
            let c = text[i]
            if c == "(" { depth += 1 } else if c == ")" { depth -= 1 }
            if depth == 0, text[i...].hasPrefix(op) {
                parts.append(current)
                current = ""
                i = text.index(i, offsetBy: op.count)
                continue
            }
            current.append(c)
            i = text.index(after: i)
        }
        guard !parts.isEmpty else { return nil }
        return parts + [current]
    }

    /// The platform of the code in `clause`, inside code for `outer`: the clause's condition with the earlier
    /// clauses' ruled out (`#else` of `#if os(iOS)` is compiled for Android and for macOS), weighed on each kind
    /// of platform. Code no platform compiles counts as `.apple`, which is left as it is.
    static func of(clause: IfConfigClauseSyntax, outer: Platform) -> Platform {
        var conditions: [(ExprSyntax, negated: Bool)] = []
        if let clauses = clause.parent?.as(IfConfigClauseListSyntax.self) {
            for earlier in clauses {
                if earlier.id == clause.id { break }
                if let condition = earlier.condition { conditions.append((condition, true)) }
            }
        }
        if let condition = clause.condition { conditions.append((condition, false)) }
        func reaches(_ world: World) -> Bool {
            let value = conditions.reduce(Value.yes) { result, item in
                let value = Platform.value(of: item.0, in: world)
                return result && (item.negated ? !value : value)
            }
            return value != .no
        }
        let outer = outer.reach
        return Platform(android: outer.android && reaches(.android), apple: outer.apple && reaches(.apple))
    }
}

enum Syntaxes {
    static func name(of attribute: AttributeSyntax) -> String {
        attribute.attributeName.trimmedDescription
    }

    /// The attributes directly in `list` and in its `#if` clauses.
    static func allAttributes(_ list: AttributeListSyntax) -> [AttributeSyntax] {
        var result: [AttributeSyntax] = []
        for element in list {
            switch element {
            case .attribute(let attribute): result.append(attribute)
            case .ifConfigDecl(let ifConfig):
                for clause in ifConfig.clauses {
                    if case .attributes(let nested)? = clause.elements { result += allAttributes(nested) }
                }
            }
        }
        return result
    }

    static func has(_ names: Set<String>, in list: AttributeListSyntax, nested: Bool = true) -> Bool {
        let attributes = nested ? allAttributes(list) : list.compactMap { element -> AttributeSyntax? in
            if case .attribute(let attribute) = element { return attribute }
            return nil
        }
        return attributes.contains { names.contains(name(of: $0)) }
    }

    static func hasModifier(_ keyword: Keyword, in modifiers: DeclModifierListSyntax) -> Bool {
        modifiers.contains { $0.name.tokenKind == .keyword(keyword) }
    }

    static func isStatic(_ modifiers: DeclModifierListSyntax) -> Bool {
        hasModifier(.static, in: modifiers) || hasModifier(.class, in: modifiers)
    }

    /// `private` or `fileprivate` (not `private(set)`).
    static func isFilePrivate(_ modifiers: DeclModifierListSyntax) -> Bool {
        modifiers.contains {
            ($0.name.tokenKind == .keyword(.private) || $0.name.tokenKind == .keyword(.fileprivate)) && $0.detail == nil
        }
    }

    static func accessModifier(_ modifiers: DeclModifierListSyntax) -> String? {
        for modifier in modifiers where modifier.detail == nil {
            switch modifier.name.tokenKind {
            case .keyword(.public), .keyword(.open), .keyword(.package), .keyword(.internal),
                 .keyword(.private), .keyword(.fileprivate):
                return modifier.name.text
            default: continue
            }
        }
        return nil
    }

    /// A method's argument labels, nil for `_`.
    static func labels(of parameters: FunctionParameterListSyntax) -> [String?] {
        parameters.map { $0.firstName.tokenKind == .wildcard ? nil : $0.firstName.text }
    }

    /// The full Swift name: `load(data:)`, `tapped(_:)`, `close()`.
    static func swiftName(base: String, labels: [String?]) -> String {
        base + "(" + labels.map { ($0 ?? "_") + ":" }.joined() + ")"
    }

    /// The argument labels of a call.
    static func labels(of arguments: LabeledExprListSyntax) -> [String?] {
        arguments.map { $0.label?.text }
    }

    /// Whether the type is a function type, optional or not: `((Int) -> Void)?`, `@escaping () -> Void`.
    static func isFunctionType(_ type: TypeSyntax) -> Bool {
        if type.is(FunctionTypeSyntax.self) { return true }
        if let optional = type.as(OptionalTypeSyntax.self) { return isFunctionType(optional.wrappedType) }
        if let iuo = type.as(ImplicitlyUnwrappedOptionalTypeSyntax.self) { return isFunctionType(iuo.wrappedType) }
        if let attributed = type.as(AttributedTypeSyntax.self) { return isFunctionType(attributed.baseType) }
        if let tuple = type.as(TupleTypeSyntax.self), tuple.elements.count == 1, let only = tuple.elements.first {
            return isFunctionType(only.type)
        }
        if let identifier = type.as(IdentifierTypeSyntax.self), identifier.name.text == "Optional",
           let argument = identifier.genericArgumentClause?.arguments.first?.argument.as(TypeSyntax.self) {
            return isFunctionType(argument)
        }
        return false
    }

    /// The last component of a type's name: `Outer.Inner` gives `Inner`, `Base<T>` `Base`.
    static func simpleName(_ type: TypeSyntax) -> String {
        if let identifier = type.as(IdentifierTypeSyntax.self) { return identifier.name.text }
        if let member = type.as(MemberTypeSyntax.self) { return member.name.text }
        if let attributed = type.as(AttributedTypeSyntax.self) { return simpleName(attributed.baseType) }
        return type.trimmedDescription
    }

    /// A type's name without generic arguments: `Outer.Inner<T>` gives `Outer.Inner`.
    static func qualifiedName(_ type: TypeSyntax) -> String {
        if let identifier = type.as(IdentifierTypeSyntax.self) { return identifier.name.text }
        if let member = type.as(MemberTypeSyntax.self) { return qualifiedName(member.baseType) + "." + member.name.text }
        if let attributed = type.as(AttributedTypeSyntax.self) { return qualifiedName(attributed.baseType) }
        return type.trimmedDescription
    }

    /// The method a `#selector` or `#Selector` names: its base name, its labels when written, and the type it's
    /// named through (`Type.method`), if any. Nil for references that aren't plain names.
    static func selectorReference(_ expression: ExprSyntax) -> (base: String, labels: [String?]?, qualifier: String?)? {
        var expression = expression
        if let asExpr = expression.as(AsExprSyntax.self) { expression = asExpr.expression }
        if let sequence = expression.as(SequenceExprSyntax.self), let first = sequence.elements.first {
            expression = first
        }
        if let reference = expression.as(DeclReferenceExprSyntax.self) {
            return (reference.baseName.text, reference.argumentNames.map(labels(of:)), nil)
        }
        if let member = expression.as(MemberAccessExprSyntax.self) {
            let qualifier = member.base?.trimmedDescription
            return (member.declName.baseName.text, member.declName.argumentNames.map(labels(of:)), qualifier)
        }
        if let keyPath = expression.as(KeyPathExprSyntax.self), let last = keyPath.components.last,
           case .property(let property) = last.component {
            return (property.declName.baseName.text, nil, keyPath.root?.trimmedDescription)
        }
        return nil
    }

    /// The selector `#selector` gives a method without a name of its own: `load(data:)` is "loadWithData:",
    /// `tapped(_:)` "tapped:", `close()` "close". (A label that starts with a lowercase letter is capitalized after
    /// "With"; the first label `_` adds nothing.)
    static func selectorName(base: String, labels: [String?]) -> String {
        guard let first = labels.first else { return base }
        var name = base
        if let label = first {
            name += "With" + label.prefix(1).uppercased() + label.dropFirst()
        }
        name += ":"
        for label in labels.dropFirst() { name += (label ?? "") + ":" }
        return name
    }

    /// The name `@objc(name:)` or `@SelectorName("name:")` gives a method, looking into `#if` among its
    /// attributes.
    static func customSelectorName(_ list: AttributeListSyntax) -> String? {
        for attribute in allAttributes(list) {
            switch name(of: attribute) {
            case "objc":
                if case .objCName(let pieces)? = attribute.arguments {
                    return pieces.map { ($0.name?.text ?? "") + ($0.colon == nil ? "" : ":") }.joined()
                }
            case "SelectorName", "ObjectiveC.SelectorName":
                if case .argumentList(let list)? = attribute.arguments, let first = list.first, first.label == nil,
                   let value = first.expression.as(StringLiteralExprSyntax.self)?.representedLiteralValue {
                    return value
                }
            default: continue
            }
        }
        return nil
    }

    static func labels(of names: DeclNameArgumentsSyntax) -> [String?] {
        names.arguments.map { $0.name.tokenKind == .wildcard ? nil : $0.name.text }
    }

    /// The whitespace that starts the line `position` is on.
    static func lineIndentation(at position: AbsolutePosition, in text: [UInt8]) -> String {
        var start = min(position.utf8Offset, text.count)
        while start > 0, text[start - 1] != UInt8(ascii: "\n") { start -= 1 }
        var end = start
        while end < text.count, text[end] == UInt8(ascii: " ") || text[end] == UInt8(ascii: "\t") { end += 1 }
        return String(decoding: text[start..<end], as: UTF8.self)
    }

    /// The indentation at the end of some leading trivia (after its last newline), and whether it has a newline.
    static func indentation(of trivia: Trivia) -> (indent: String, startsLine: Bool) {
        var indent = ""
        var startsLine = false
        for piece in trivia {
            switch piece {
            case .newlines, .carriageReturns, .carriageReturnLineFeeds:
                indent = ""
                startsLine = true
            case .spaces(let n): indent += String(repeating: " ", count: n)
            case .tabs(let n): indent += String(repeating: "\t", count: n)
            default: indent = ""
            }
        }
        return (indent, startsLine)
    }

    /// A new line, then `indent`.
    static func newline(then indent: String) -> Trivia {
        var pieces: [TriviaPiece] = [.newlines(1)]
        for c in indent { pieces.append(c == "\t" ? .tabs(1) : .spaces(1)) }
        return Trivia(pieces: pieces)
    }

    // MARK: Parsing pieces back

    /// Parses member declarations, as in a type's body.
    static func parseMembers(_ text: String) -> MemberBlockItemListSyntax {
        let file = Parser.parse(source: "class _ObjCMigrate {" + text + "\n}")
        guard let decl = file.statements.first?.item.as(ClassDeclSyntax.self) else { return [] }
        return decl.memberBlock.members
    }

    /// Parses statements, as in a function's body.
    static func parseStatements(_ text: String) -> CodeBlockItemListSyntax {
        let file = Parser.parse(source: "func _objCMigrate() {" + text + "\n}")
        guard let decl = file.statements.first?.item.as(FunctionDeclSyntax.self), let body = decl.body else { return [] }
        return body.statements
    }

    /// Parses top-level code.
    static func parseTopLevel(_ text: String) -> CodeBlockItemListSyntax {
        Parser.parse(source: text).statements
    }

    /// Parses a property's accessor block, `{ didSet { ... } }`.
    static func accessorBlock(_ text: String) -> AccessorBlockSyntax? {
        let members = parseMembers("\nvar _objCMigrate: Int = 0 " + text)
        return members.first?.decl.as(VariableDeclSyntax.self)?.bindings.first?.accessorBlock?.with(\.leadingTrivia, [])
    }

    static func parseExpression(_ text: String) -> ExprSyntax {
        let items = parseStatements(" " + text)
        if let item = items.first, case .expr(let expression) = item.item { return expression.trimmed }
        return ExprSyntax(DeclReferenceExprSyntax(baseName: .identifier(text)))
    }
}

// `@SelectorTarget`: writes a class's `perform(_:with:)` and `responds(to:)` from the methods and properties
// declared in its body, so target-action, notification and timer selectors reach them without the ObjC runtime.
import SwiftDiagnostics
import SwiftSyntax
import SwiftSyntaxBuilder
import SwiftSyntaxMacros

public struct SelectorTargetMacro: MemberMacro, ExtensionMacro {
    static let performingProtocol = "SelectorPerforming"
    static let respondingProtocol = "SelectorResponding"

    // MARK: Members

    public static func expansion(
        of node: AttributeSyntax,
        providingMembersOf declaration: some DeclGroupSyntax,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        guard let classDecl = declaration.as(ClassDeclSyntax.self) else {
            throw DiagnosticsError(diagnostics: [SelectorDiagnostic.notAClass.diagnose(at: Syntax(node))])
        }
        if let existing = declaredDispatchMember(in: classDecl.memberBlock) {
            throw DiagnosticsError(diagnostics: [SelectorDiagnostic.performDeclared.diagnose(at: existing)])
        }
        // The compiler lists the protocols the class doesn't conform to yet: one its superclass already conforms
        // to (because it's annotated too) means the members here override the superclass's.
        let missing = Set(protocols.map { lastComponent($0) })
        let declared = Set(classDecl.inheritanceClause?.inheritedTypes.map { lastComponent($0.type) } ?? [])
        // Declaring `SelectorResponding` (say, as `@preconcurrency`) brings `SelectorPerforming` with it.
        let performIsRoot = missing.contains(performingProtocol) || declared.contains(performingProtocol)
            || declared.contains(respondingProtocol)
        let respondsIsRoot = missing.contains(respondingProtocol) || declared.contains(respondingProtocol)

        var diagnostics: [Diagnostic] = []
        let entries = collectEntries(in: classDecl.memberBlock.members, diagnostics: &diagnostics)
        diagnostics.forEach { context.diagnose($0) }

        let access = accessModifier(of: classDecl)
        let names = Names(entries: entries)
        // In a subclass, a bare name may already be one of the superclass's full selectors (its `refresh()`
        // is "refresh"): the alias then answers only when the superclass doesn't.
        let aliasGuard = respondsIsRoot ? nil : "!super.responds(to: selector)"
        let classIsMainActor = isMainActor(classDecl.attributes)
        return [
            performDecl(
                entries: entries, names: names, access: access, isRoot: performIsRoot, aliasGuard: aliasGuard,
                classIsMainActor: classIsMainActor
            ),
            respondsDecl(entries: entries, names: names, access: access, isRoot: respondsIsRoot, aliasGuard: aliasGuard),
        ]
    }

    // MARK: Conformance

    public static func expansion(
        of node: AttributeSyntax,
        attachedTo declaration: some DeclGroupSyntax,
        providingExtensionsOf type: some TypeSyntaxProtocol,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [ExtensionDeclSyntax] {
        guard let classDecl = declaration.as(ClassDeclSyntax.self) else { return [] }
        // Leave out what the class declares itself. When it declares one of them `@preconcurrency` (a main-actor
        // class in the Swift 6 language mode), the other gets the same.
        let inherited = classDecl.inheritanceClause?.inheritedTypes.map(\.type) ?? []
        let declared = Set(inherited.map { lastComponent($0) })
        let preconcurrency = asksForPreconcurrency(node) || inherited.contains { type in
            guard let attributed = type.as(AttributedTypeSyntax.self),
                  [performingProtocol, respondingProtocol].contains(lastComponent(type))
            else { return false }
            return attributed.attributes.contains {
                $0.as(AttributeSyntax.self)?.attributeName.trimmedDescription == "preconcurrency"
            }
        }
        let needed = protocols.filter { !declared.contains(lastComponent($0)) }
        guard !needed.isEmpty else { return [] }
        let list = needed.map { (preconcurrency ? "@preconcurrency " : "") + $0.trimmedDescription }.joined(separator: ", ")
        return [try ExtensionDeclSyntax("extension \(type.trimmed): \(raw: list) {}")]
    }

    /// Whether the attribute is `@SelectorTarget(preconcurrency: true)`, which declares the conformances
    /// `@preconcurrency` as a main-actor class needs in the Swift 6 language mode, in place of naming
    /// `@preconcurrency SelectorResponding` in the inheritance clause (which code shared with iOS can't do, as iOS
    /// has no `SelectorResponding`).
    static func asksForPreconcurrency(_ node: AttributeSyntax) -> Bool {
        guard case .argumentList(let list)? = node.arguments else { return false }
        return list.contains {
            $0.label?.text == "preconcurrency" && $0.expression.as(BooleanLiteralExprSyntax.self)?.literal.tokenKind == .keyword(.true)
        }
    }

    // MARK: Collecting the targets

    /// One way a selector can reach the class.
    struct Entry {
        enum Kind {
            /// A method taking the sender as its first argument (or nothing): its call on a receiver, with an
            /// argument standing for the sender (cast to `parameterType`, nil for none).
            case method(parameterType: TypeSyntax?, call: (_ receiver: String, _ argument: String) -> String)
            case getter(property: String)
            case setter(property: String, type: TypeSyntax)
        }
        var selector: String
        /// The base name, which a bare `#Selector(name)` produces.
        var baseName: String?
        var kind: Kind
        /// The `#if` clauses the declaration sits in, outermost first.
        var conditions: [Condition]
        /// Whether the declaration is marked `@MainActor` itself, so a call from `perform` needs to say it's
        /// on the main actor (unless the whole class is).
        var mainActor = false
    }

    /// The condition under which a clause of an `#if` block is compiled, with the earlier clauses of the same
    /// block ruled out, so it can guard a `case` on its own.
    struct Condition: Equatable {
        var expression: String
    }

    static func collectEntries(
        in members: MemberBlockItemListSyntax,
        conditions: [Condition] = [],
        diagnostics: inout [Diagnostic]
    ) -> [Entry] {
        var entries: [Entry] = []
        for item in members {
            let decl = item.decl
            if let ifConfig = decl.as(IfConfigDeclSyntax.self) {
                var previous: [String] = []
                for clause in ifConfig.clauses {
                    let expression: String
                    if let condition = clause.condition?.trimmedDescription {
                        expression = previous.isEmpty ? condition : "!(\(previous.joined(separator: " || "))) && (\(condition))"
                        previous.append("(\(condition))")
                    } else {
                        expression = previous.isEmpty ? "true" : "!(\(previous.joined(separator: " || ")))"
                    }
                    if case .decls(let nested)? = clause.elements {
                        entries += collectEntries(
                            in: nested, conditions: conditions + [Condition(expression: expression)],
                            diagnostics: &diagnostics
                        )
                    }
                }
            } else if let function = decl.as(FunctionDeclSyntax.self) {
                if let entry = methodEntry(function, conditions: conditions, diagnostics: &diagnostics) {
                    entries.append(entry)
                }
            } else if let variable = decl.as(VariableDeclSyntax.self) {
                entries += propertyEntries(variable, conditions: conditions)
            }
        }
        return entries
    }

    static func isStatic(_ modifiers: DeclModifierListSyntax) -> Bool {
        modifiers.contains { $0.name.tokenKind == .keyword(.static) || $0.name.tokenKind == .keyword(.class) }
    }

    /// The name given with `@SelectorName("...")`, `@SelectorName(sameAs: "method(_:)")` or `@objc(...)`, which
    /// replaces the derived one. An `@objc(...)` inside `#if` (`#if _runtime(_ObjC) @objc(name:) #endif`, as
    /// code shared with iOS keeps it) counts too: the name is the same on every platform.
    static func customName(_ attributes: AttributeListSyntax, diagnostics: inout [Diagnostic]) -> String? {
        for element in attributes {
            switch element {
            case .attribute(let attribute):
                let name = attribute.attributeName.trimmedDescription
                if name == "SelectorName" || name == "ObjectiveC.SelectorName" {
                    guard case .argumentList(let list)? = attribute.arguments, list.count == 1,
                          let argument = list.first,
                          let literal = argument.expression.as(StringLiteralExprSyntax.self),
                          let value = literal.representedLiteralValue, !value.isEmpty
                    else {
                        diagnostics.append(SelectorDiagnostic.invalidSelectorName.diagnose(at: Syntax(attribute)))
                        return nil
                    }
                    guard argument.label?.text == "sameAs" else { return value }
                    guard let selector = selectorName(ofSwiftName: value) else {
                        diagnostics.append(SelectorDiagnostic.invalidSelectorName.diagnose(at: Syntax(attribute)))
                        return nil
                    }
                    return selector
                }
                if name == "objc", case .objCName(let pieces)? = attribute.arguments {
                    return pieces.map { ($0.name?.text ?? "") + ($0.colon == nil ? "" : ":") }.joined()
                }
            case .ifConfigDecl(let ifConfig):
                for clause in ifConfig.clauses {
                    if case .attributes(let nested)? = clause.elements,
                       let name = customName(nested, diagnostics: &diagnostics) {
                        return name
                    }
                }
            }
        }
        return nil
    }

    /// For `@SelectorName(sameAs: "load(data:)")`, the base name "load", which a bare `#Selector(load)` gives and
    /// the forwarder answers to as the method would; nil for other names and methods without arguments.
    static func forwardedBaseName(_ attributes: AttributeListSyntax) -> String? {
        for case .attribute(let attribute) in attributes {
            guard ["SelectorName", "ObjectiveC.SelectorName"].contains(attribute.attributeName.trimmedDescription),
                  case .argumentList(let list)? = attribute.arguments, let argument = list.first,
                  argument.label?.text == "sameAs",
                  let value = argument.expression.as(StringLiteralExprSyntax.self)?.representedLiteralValue,
                  let open = value.firstIndex(of: "("), value[value.index(after: open)...] != ")"
            else { continue }
            return SelectorNaming.unescaped(String(value[..<open]))
        }
        return nil
    }

    /// The selector of the method a full Swift name such as "load(data:)" or "tapped(_:)" names, as `#Selector`
    /// gives it ("loadWithData:", "tapped:"); nil when it isn't a name with its argument labels.
    public static func selectorName(ofSwiftName swiftName: String) -> String? {
        guard swiftName.hasSuffix(")"), let open = swiftName.firstIndex(of: "(") else { return nil }
        let base = String(swiftName[..<open])
        let inside = swiftName[swiftName.index(after: open)..<swiftName.index(before: swiftName.endIndex)]
        func isIdentifier(_ text: Substring) -> Bool {
            guard let first = text.unicodeScalars.first, !("0"..."9").contains(first) else { return false }
            return text.unicodeScalars.allSatisfy { $0 == "_" || $0.properties.isAlphabetic || ("0"..."9").contains($0) }
        }
        guard isIdentifier(Substring(base)) else { return nil }
        guard inside.isEmpty || inside.hasSuffix(":") else { return nil }
        let labels = inside.split(separator: ":", omittingEmptySubsequences: false).dropLast()
        guard labels.allSatisfy({ isIdentifier($0) }) else { return nil }
        return SelectorNaming.method(base: base, labels: labels.map { $0 == "_" ? nil : String($0) })
    }

    static func methodEntry(
        _ function: FunctionDeclSyntax, conditions: [Condition], diagnostics: inout [Diagnostic]
    ) -> Entry? {
        guard case .identifier = function.name.tokenKind else { return nil }
        let baseName = function.name.text
        if baseName == "perform" || baseName == "responds" { return nil }
        let parameters = Array(function.signature.parameterClause.parameters)
        let custom = customName(function.attributes, diagnostics: &diagnostics)
        /// Leaves the method out, with a warning when it was given a selector name (and so is meant for one).
        func skip(_ reason: String) -> Entry? {
            if let custom {
                diagnostics.append(Diagnostic(
                    node: Syntax(function.name), message: SkippedMemberWarning(name: custom, reason: reason)
                ))
            }
            return nil
        }
        if isStatic(function.modifiers) { return skip("it's static") }
        if function.genericParameterClause != nil { return skip("it's generic") }
        if function.signature.effectSpecifiers?.asyncSpecifier != nil { return skip("it's async") }
        if function.signature.effectSpecifiers?.throwsClause != nil { return skip("it throws") }
        if isUnavailable(function.attributes) { return skip("it's unavailable") }

        var firstType: TypeSyntax?
        if let first = parameters.first {
            guard first.ellipsis == nil, let type = plainType(first.type) else {
                return skip("its first parameter is variadic or inout")
            }
            if hasOpaqueType(type) { return skip("its first parameter has an opaque (some) type") }
            firstType = type
        }
        // The rest get nil (when optional) or their default.
        var rest: [String] = []
        for parameter in parameters.dropFirst() {
            guard parameter.ellipsis == nil, plainType(parameter.type) != nil else {
                return skip("a parameter is variadic or inout")
            }
            let label = parameter.firstName.tokenKind == .wildcard ? nil : parameter.firstName.text
            if parameter.defaultValue != nil { continue }
            guard optionalWrapped(parameter.type) != nil, !hasOpaqueType(parameter.type) else {
                return skip("a parameter after the first is neither optional nor defaulted")
            }
            rest.append(label.map { "\($0): nil" } ?? "nil")
        }
        let firstLabel = parameters.first.flatMap { $0.firstName.tokenKind == .wildcard ? nil : $0.firstName.text }
        let selector = custom ?? SelectorNaming.method(
            base: baseName,
            labels: parameters.map { $0.firstName.tokenKind == .wildcard ? nil : $0.firstName.text }
        )
        let call: (String, String) -> String = { receiver, argument in
            var arguments: [String] = []
            if parameters.first != nil { arguments.append(firstLabel.map { "\($0): \(argument)" } ?? argument) }
            arguments += rest
            return "\(receiver).\(baseName)(\(arguments.joined(separator: ", ")))"
        }
        return Entry(
            selector: selector,
            baseName: custom == nil
                ? (parameters.isEmpty ? nil : SelectorNaming.unescaped(baseName))
                : forwardedBaseName(function.attributes),
            kind: .method(parameterType: firstType, call: call),
            conditions: conditions,
            mainActor: isMainActor(function.attributes)
        )
    }

    /// Getter and setter entries for the properties with a type annotation (the type of `var count = 0` isn't
    /// known to a macro). Static and unavailable properties, and those whose getter is `async` or `throws`, are
    /// left out.
    static func propertyEntries(_ variable: VariableDeclSyntax, conditions: [Condition]) -> [Entry] {
        guard !isStatic(variable.modifiers), !isUnavailable(variable.attributes) else { return [] }
        let isVar = variable.bindingSpecifier.tokenKind == .keyword(.var)
        let mainActor = isMainActor(variable.attributes)
        var entries: [Entry] = []
        for binding in variable.bindings {
            guard let pattern = binding.pattern.as(IdentifierPatternSyntax.self),
                  let type = binding.typeAnnotation?.type,
                  !hasEffectfulGetter(binding.accessorBlock)
            else { continue }
            let name = pattern.identifier.text
            entries.append(Entry(
                selector: SelectorNaming.getter(name), baseName: nil, kind: .getter(property: name),
                conditions: conditions, mainActor: mainActor
            ))
            if isVar && isSettable(binding.accessorBlock) {
                entries.append(Entry(
                    selector: SelectorNaming.setter(name), baseName: nil,
                    kind: .setter(property: name, type: type.trimmed), conditions: conditions, mainActor: mainActor
                ))
            }
        }
        return entries
    }

    /// A `get async` or `get throws` accessor, which `perform` can't call.
    static func hasEffectfulGetter(_ block: AccessorBlockSyntax?) -> Bool {
        guard case .accessors(let accessors)? = block?.accessors else { return false }
        return accessors.contains { accessor in
            accessor.accessorSpecifier.tokenKind == .keyword(.get)
                && (accessor.effectSpecifiers?.asyncSpecifier != nil || accessor.effectSpecifiers?.throwsClause != nil)
        }
    }

    /// `@available(*, unavailable)` (or unavailable on a platform): calling it wouldn't compile.
    static func isUnavailable(_ attributes: AttributeListSyntax) -> Bool {
        attributes.contains { element in
            guard case .attribute(let attribute) = element, attribute.attributeName.trimmedDescription == "available",
                  let arguments = attribute.arguments
            else { return false }
            return arguments.tokens(viewMode: .sourceAccurate).contains { $0.tokenKind == .keyword(.unavailable) || $0.text == "unavailable" }
        }
    }

    /// `@MainActor` written on the declaration.
    static func isMainActor(_ attributes: AttributeListSyntax) -> Bool {
        attributes.contains { element in
            guard case .attribute(let attribute) = element else { return false }
            let name = attribute.attributeName.trimmedDescription
            return name == "MainActor" || name == "_Concurrency.MainActor"
        }
    }

    /// Whether the type has a `some` in it, which a cast or a `nil` can't stand for.
    static func hasOpaqueType(_ type: TypeSyntax) -> Bool {
        type.tokens(viewMode: .sourceAccurate).contains { $0.tokenKind == .keyword(.some) }
    }

    /// Stored properties (with or without observers) and computed ones with a setter.
    static func isSettable(_ block: AccessorBlockSyntax?) -> Bool {
        guard let block else { return true }
        switch block.accessors {
        case .getter: return false
        case .accessors(let accessors):
            let kinds = accessors.map { $0.accessorSpecifier.tokenKind }
            if kinds.contains(.keyword(.set)) { return true }
            return !kinds.contains(.keyword(.get)) && !kinds.contains(.keyword(._read))
                && !kinds.contains(.keyword(._modify))
        }
    }

    /// The type without specifiers and attributes, or nil for an `inout` parameter (which can't take a sender).
    static func plainType(_ type: TypeSyntax) -> TypeSyntax? {
        guard let attributed = type.as(AttributedTypeSyntax.self) else { return type.trimmed }
        for case .simpleTypeSpecifier(let specifier) in attributed.specifiers
        where specifier.specifier.tokenKind == .keyword(.inout) {
            return nil
        }
        return attributed.baseType.trimmed
    }

    /// The wrapped type of `T?` or `T!`.
    static func optionalWrapped(_ type: TypeSyntax) -> TypeSyntax? {
        let type = plainType(type) ?? type
        if let optional = type.as(OptionalTypeSyntax.self) { return optional.wrappedType.trimmed }
        if let iuo = type.as(ImplicitlyUnwrappedOptionalTypeSyntax.self) { return iuo.wrappedType.trimmed }
        if let identifier = type.as(IdentifierTypeSyntax.self), identifier.name.text == "Optional",
           let argument = identifier.genericArgumentClause?.arguments.first {
            return TypeSyntax(argument.argument.as(TypeSyntax.self))?.trimmed
        }
        return nil
    }

    static func isAny(_ type: TypeSyntax) -> Bool {
        let text = type.trimmedDescription
        return text == "Any" || text == "Swift.Any"
    }

    // MARK: Writing the members

    /// The names each entry answers to, after resolving clashes: base names only when one method has them,
    /// and never one that is also a full name.
    struct Names {
        var aliases: [String: String] = [:]

        init(entries: [Entry]) {
            let full = Set(entries.map(\.selector))
            var counts: [String: Set<String>] = [:]
            for entry in entries {
                if let base = entry.baseName { counts[base, default: []].insert(entry.selector) }
            }
            for (base, selectors) in counts where selectors.count == 1 && !full.contains(base) {
                aliases[selectors.first!] = base
            }
        }
    }

    /// Groups the entries by selector, in order, then by `#if` conditions.
    static func grouped(_ entries: [Entry]) -> [(selector: String, conditions: [Condition], entries: [Entry])] {
        var groups: [(selector: String, conditions: [Condition], entries: [Entry])] = []
        for entry in entries {
            if let index = groups.firstIndex(where: { $0.selector == entry.selector && $0.conditions == entry.conditions }) {
                groups[index].entries.append(entry)
            } else {
                groups.append((entry.selector, entry.conditions, [entry]))
            }
        }
        return groups
    }

    static func wrap(_ lines: [String], in conditions: [Condition]) -> [String] {
        guard !conditions.isEmpty else { return lines }
        let condition = conditions.map { $0.expression == "true" ? nil : "(\($0.expression))" }.compactMap { $0 }
        guard !condition.isEmpty else { return lines }
        return ["#if " + condition.joined(separator: " && ")] + lines + ["#endif"]
    }

    /// The `case` labels for `selector`: with its alias, or (when the alias is only taken while `aliasGuard`
    /// holds) the selector's own and then the alias's, whose bodies are the same.
    static func caseLabels(_ selector: String, names: Names, aliasGuard: String?) -> [String] {
        guard let alias = names.aliases[selector] else { return ["case \(stringLiteral(selector)):"] }
        guard let aliasGuard else { return ["case \(stringLiteral(selector)), \(stringLiteral(alias)):"] }
        return ["case \(stringLiteral(selector)):", "case \(stringLiteral(alias)) where \(aliasGuard):"]
    }

    /// The statement `make` writes from a receiver and an argument, run on `self` with `argument` (the sender
    /// as the member takes it; nil for none). A member marked `@MainActor` in a class that isn't goes through
    /// `_selectorOnMainActor`, as the `perform` requirement isn't isolated: it stops the app when the selector
    /// arrives off the main thread, as an isolated `@objc` method's check does on iOS in the Swift 6 mode.
    static func statement(
        for entry: Entry, argument: String?, classIsMainActor: Bool, _ make: (_ receiver: String, _ argument: String) -> String
    ) -> String {
        guard entry.mainActor, !classIsMainActor else { return make("self", argument ?? "") }
        let body = make("target", argument == nil ? "" : "argument")
        return "ObjectiveC._selectorOnMainActor(self, \(argument ?? "()")) { target, \(argument == nil ? "_" : "argument") in \(body) }"
    }

    static func performDecl(
        entries: [Entry], names: Names, access: String, isRoot: Bool, aliasGuard: String?, classIsMainActor: Bool
    ) -> DeclSyntax {
        var lines: [String] = []
        for group in grouped(entries) {
            var body: [String] = []
            // Overloads by sender type: the most specific first, `Any` last.
            let ordered = group.entries.enumerated().sorted { lhs, rhs in
                rank(lhs.element) != rank(rhs.element) ? rank(lhs.element) < rank(rhs.element) : lhs.offset < rhs.offset
            }.map(\.element)
            var chain: [(condition: String?, statement: String)] = []
            for entry in ordered {
                func run(_ argument: String?, _ make: (String, String) -> String) -> String {
                    statement(for: entry, argument: argument, classIsMainActor: classIsMainActor, make)
                }
                let cast = "let argument = ObjectiveC._selectorArgument(sender) as "
                switch entry.kind {
                case .method(let type?, let call) where isAny(type):
                    chain.append((nil, run("ObjectiveC._selectorAnyArgument(sender)", call)))
                case .method(let type?, let call):
                    if let wrapped = optionalWrapped(type), isAny(wrapped) {
                        chain.append((nil, run("sender", call)))
                    } else {
                        let spelled = optionalWrapped(type).map { "(\($0.trimmedDescription))?" } ?? "(\(type.trimmedDescription))"
                        chain.append((cast + spelled + "?", run("argument", call)))
                    }
                case .method(nil, let call):
                    chain.append((nil, run(nil, call)))
                case .getter(let property):
                    chain.append((nil, run(nil) { receiver, _ in "_ = \(receiver).\(property)" }))
                case .setter(let property, let type):
                    let assign: (String, String) -> String = { receiver, argument in "\(receiver).\(property) = \(argument)" }
                    if isAny(type) {
                        chain.append((nil, run("ObjectiveC._selectorAnyArgument(sender)", assign)))
                    } else if let wrapped = optionalWrapped(type), isAny(wrapped) {
                        chain.append((nil, run("sender", assign)))
                    } else {
                        let spelled = optionalWrapped(type).map { "(\($0.trimmedDescription))?" } ?? "(\(type.trimmedDescription))"
                        chain.append((cast + spelled + "?", run("argument", assign)))
                    }
                }
                if chain.last?.condition == nil { break }
            }
            for (index, link) in chain.enumerated() {
                if let condition = link.condition {
                    body.append((index == 0 ? "if " : "} else if ") + condition + " {")
                    body.append("    " + link.statement)
                } else if index == 0 {
                    body.append(link.statement)
                } else {
                    body.append("} else {")
                    body.append("    " + link.statement)
                }
            }
            if chain.last?.condition != nil {
                body.append("} else {")
                body.append("    ObjectiveC._selectorArgumentMismatch(selector, sender: sender, target: self)")
            }
            if chain.count > 1 || chain.last?.condition != nil { body.append("}") }
            let indented = body.map { "    " + $0 }
            lines += wrap(
                caseLabels(group.selector, names: names, aliasGuard: aliasGuard).flatMap { [$0] + indented },
                in: group.conditions
            )
        }
        lines.append("default:")
        lines.append(isRoot
            ? "    ObjectiveC._selectorNotRecognized(selector, sender: sender, target: self)"
            : "    super.perform(selector, with: sender)")
        let modifiers = (access.isEmpty ? "" : access + " ") + (isRoot ? "" : "override ")
        let source = """
            /// Runs the method or setter `selector` names, with `sender` as its argument (written by @SelectorTarget).
            \(modifiers)func perform(_ selector: Selector, with sender: Any?) {
                switch selector.name {
            \(lines.map { "    " + $0 }.joined(separator: "\n"))
                }
            }
            """
        return DeclSyntax(stringLiteral: source)
    }

    static func respondsDecl(entries: [Entry], names: Names, access: String, isRoot: Bool, aliasGuard: String?) -> DeclSyntax {
        var lines: [String] = []
        var seen: Set<[String]> = []
        for group in grouped(entries) {
            let key = [group.selector] + group.conditions.map(\.expression)
            guard seen.insert(key).inserted else { continue }
            lines += wrap(
                caseLabels(group.selector, names: names, aliasGuard: aliasGuard).flatMap { [$0, "    return true"] },
                in: group.conditions
            )
        }
        lines.append("default:")
        lines.append(isRoot ? "    return UIKitFoundationShims._objectResponds(self, to: selector)" : "    return super.responds(to: selector)")
        let modifiers = (access.isEmpty ? "" : access + " ") + (isRoot ? "" : "override ")
        let source = """
            /// Whether `perform(_:with:)` handles `selector` (written by @SelectorTarget).
            \(modifiers)func responds(to selector: Selector) -> Bool {
                switch selector.name {
            \(lines.map { "    " + $0 }.joined(separator: "\n"))
                }
            }
            """
        return DeclSyntax(stringLiteral: source)
    }

    /// Specific sender types first, optional ones next, `Any` and methods without a sender last.
    static func rank(_ entry: Entry) -> Int {
        switch entry.kind {
        case .method(let type?, _), .setter(_, let type):
            if isAny(type) { return 3 }
            if let wrapped = optionalWrapped(type) { return isAny(wrapped) ? 3 : 1 }
            return 0
        case .method(nil, _), .getter: return 4
        }
    }

    // MARK: Helpers

    static func stringLiteral(_ value: String) -> String {
        StringLiteralExprSyntax(content: value).trimmedDescription
    }

    static func lastComponent(_ type: TypeSyntax) -> String {
        var type = type
        if let attributed = type.as(AttributedTypeSyntax.self) { type = attributed.baseType }
        if let member = type.as(MemberTypeSyntax.self) { return member.name.text }
        if let identifier = type.as(IdentifierTypeSyntax.self) { return identifier.name.text }
        return type.trimmedDescription
    }

    /// `open` for open classes (so subclasses in other modules can override the members), `public` or
    /// `package` for those, nothing otherwise.
    static func accessModifier(of decl: ClassDeclSyntax) -> String {
        for modifier in decl.modifiers {
            switch modifier.name.tokenKind {
            case .keyword(.open): return "open"
            case .keyword(.public): return "public"
            case .keyword(.package): return "package"
            default: continue
            }
        }
        return ""
    }

    /// A `perform(_:with:)` or `responds(to:)` the class declares itself, which would clash with the macro's.
    static func declaredDispatchMember(in block: MemberBlockSyntax) -> Syntax? {
        for item in block.members {
            guard let function = item.decl.as(FunctionDeclSyntax.self), !isStatic(function.modifiers) else { continue }
            let labels = function.signature.parameterClause.parameters.map { $0.firstName.text }
            if function.name.text == "perform" && labels == ["_", "with"] { return Syntax(function.name) }
            if function.name.text == "responds" && labels == ["to"] { return Syntax(function.name) }
        }
        return nil
    }
}

/// `@SelectorName("name:")`: a marker that gives a method the selector name `@objc(name:)` gave it on iOS. It
/// adds nothing itself; `@SelectorTarget` reads it.
public struct SelectorNameMacro: PeerMacro {
    public static func expansion(
        of node: AttributeSyntax,
        providingPeersOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        []
    }
}

// The rewrite of one file. Each change is made on the syntax tree: a declaration whose attributes change is
// printed again from its own tokens and parsed back, so nothing outside code (comments, strings) is touched.
import SwiftParser
import SwiftSyntax

/// Counts and findings that the rewriters of one file share.
final class FileState {
    var changes: [Change: Int] = [:]
    var findings: [Finding] = []
    /// The file now needs `import ObjectiveC`.
    var needsObjectiveC = false
    /// The file now uses `KeyValueObservers`, which `UIKit` and `ObjectiveC` bring.
    var needsKeyValueObservers = false
    /// The file now uses `CocoaError`, which `Foundation` brings.
    var needsFoundation = false
    /// Extensions with the defaults of optional requirements, to add after their protocol.
    var protocolDefaults: [SyntaxIdentifier: String] = [:]

    func count(_ change: Change, _ n: Int = 1) { changes[change, default: 0] += n }
}

final class Rewriter: SyntaxRewriter {
    /// What a rewriter does with `#selector`.
    enum SelectorHandling {
        /// Splits the statement or member that has one into `#if _runtime(_ObjC)` and `#else` copies.
        case split
        /// Keeps it: the iOS copy of a split statement.
        case keep
        /// Writes `#Selector`.
        case convert
    }

    let plan: Plan
    let options: MigrationOptions
    let path: String
    let bytes: [UInt8]
    let converter: SourceLocationConverter
    let state: FileState
    let selectors: SelectorHandling
    var platforms: [Platform]

    init(plan: Plan, options: MigrationOptions, path: String, bytes: [UInt8], converter: SourceLocationConverter,
         state: FileState, selectors: SelectorHandling, platforms: [Platform]) {
        self.plan = plan
        self.options = options
        self.path = path
        self.bytes = bytes
        self.converter = converter
        self.state = state
        self.selectors = selectors
        self.platforms = platforms
        super.init(viewMode: .sourceAccurate)
    }

    convenience init(plan: Plan, options: MigrationOptions, path: String, tree: SourceFileSyntax, state: FileState) {
        self.init(
            plan: plan, options: options, path: path, bytes: Array(tree.description.utf8),
            converter: SourceLocationConverter(fileName: path, tree: tree), state: state,
            selectors: options.mode == .shared ? .split : .convert, platforms: [.shared]
        )
    }

    /// Where code is compiled, from the `#if` clauses around it.
    var platform: Platform { platforms.last! }
    /// Changes to declarations are made here (not in code only iOS compiles).
    var rewritesDeclarations: Bool { platform != .apple }
    /// Code written here is only compiled for Android: no `#if` is needed around the Android forms.
    var androidOnly: Bool { options.mode == .android || platform == .android }

    /// A rewriter for one copy of a split statement.
    func sibling(selectors: SelectorHandling, platform: Platform) -> Rewriter {
        Rewriter(
            plan: plan, options: options, path: path, bytes: bytes, converter: converter, state: state,
            selectors: selectors, platforms: platforms + [platform]
        )
    }

    func line(_ node: some SyntaxProtocol) -> Int { node.startLocation(converter: converter).line }

    func report(_ kind: Finding.Kind, _ node: some SyntaxProtocol, _ message: String) {
        guard platform != .apple else { return }
        let finding = Finding(kind: kind, path: path, line: line(node), message: message)
        if !state.findings.contains(finding) { state.findings.append(finding) }
    }

    // MARK: Platforms

    override func visit(_ node: IfConfigClauseSyntax) -> IfConfigClauseSyntax {
        platforms.append(Platform.of(clause: node, outer: platform))
        defer { platforms.removeLast() }
        return super.visit(node)
    }

    // MARK: Statements and members that hold a #selector

    override func visit(_ node: CodeBlockItemListSyntax) -> CodeBlockItemListSyntax {
        var items: [CodeBlockItemSyntax] = []
        let topLevel = node.parent?.is(SourceFileSyntax.self) == true
        for item in node {
            if selectors == .split, options.mode == .shared, platform == .shared, hasDirectSelector(Syntax(item)),
               let split = splitItem(item, topLevel: topLevel) {
                items.append(split)
            } else {
                items.append(rewrite(item).cast(CodeBlockItemSyntax.self))
            }
            if case .decl(let declaration) = item.item, let defaults = state.protocolDefaults.removeValue(forKey: declaration.id) {
                items += Array(Syntaxes.parseTopLevel(defaults))
            }
        }
        return CodeBlockItemListSyntax(items)
    }

    override func visit(_ node: MemberBlockItemListSyntax) -> MemberBlockItemListSyntax {
        var items: [MemberBlockItemSyntax] = []
        let coderInit = rewritesDeclarations ? Rewriter.delegateCoderInitializer(in: node) : nil
        for item in node {
            if let coderInit, item.decl.id == coderInit.id, let made = callingInit(item, coderInit) {
                items.append(made)
            } else if selectors == .split, options.mode == .shared, platform == .shared, hasDirectSelector(Syntax(item)),
               let split = splitMember(item) {
                items.append(split)
            } else {
                items.append(rewrite(item).cast(MemberBlockItemSyntax.self))
            }
            if let defaults = state.protocolDefaults.removeValue(forKey: item.decl.id) {
                items += Array(Syntaxes.parseMembers(defaults))
            }
        }
        return MemberBlockItemListSyntax(items)
    }

    // MARK: App and scene delegates' initializers

    /// The delegate classes UIKit makes from a class value.
    static let delegateProtocols: Set<String> = [
        "UIApplicationDelegate", "UISceneDelegate", "UIWindowSceneDelegate",
        "UIKit.UIApplicationDelegate", "UIKit.UISceneDelegate", "UIKit.UIWindowSceneDelegate",
    ]

    /// iOS makes the app delegate, and a scene delegate, with `init()`, through the Objective-C runtime. A Swift
    /// class value can only call a `required` initializer, so UIKit on Android makes them with `init(coder:)`,
    /// which skips a delegate's own `init()`. A delegate that has one has to declare `init(coder:)` too (it's
    /// required): this is that initializer, when it doesn't already call `self.init()`.
    static func delegateCoderInitializer(in members: MemberBlockItemListSyntax) -> InitializerDeclSyntax? {
        guard let owner = members.parent?.parent?.as(ClassDeclSyntax.self) else { return nil }
        let inherited = owner.inheritanceClause?.inheritedTypes.map(\.type.trimmedDescription) ?? []
        let isMain = Syntaxes.has(["main", "UIApplicationMain"], in: owner.attributes)
        guard isMain || inherited.contains(where: delegateProtocols.contains) else { return nil }
        let initializers = members.compactMap { $0.decl.as(InitializerDeclSyntax.self) }
        let hasOwnInit = initializers.contains {
            $0.signature.parameterClause.parameters.isEmpty && $0.optionalMark == nil
                && !Syntaxes.hasModifier(.convenience, in: $0.modifiers)
        }
        guard hasOwnInit else { return nil }
        return initializers.first { decl in
            let parameters = decl.signature.parameterClause.parameters
            return parameters.count == 1 && parameters.first?.firstName.text == "coder"
                && !Syntaxes.hasModifier(.convenience, in: decl.modifiers)
        }
    }

    /// The delegate's `init(coder:)` as a convenience initializer that calls `init()`. In shared code, iOS keeps
    /// the original. Nil when the split can't be printed.
    func callingInit(_ item: MemberBlockItemSyntax, _ decl: InitializerDeclSyntax) -> MemberBlockItemSyntax? {
        let attributes = decl.attributes.isEmpty ? "" : decl.attributes.trimmedDescription + " "
        let modifiers = decl.modifiers.map(\.trimmedDescription) + ["convenience"]
        let header = attributes + modifiers.joined(separator: " ") + " init" + (decl.optionalMark?.text ?? "")
            + decl.signature.trimmedDescription
        let android = header + " { self.init() }"
        let text: String
        if androidOnly {
            text = item.leadingTrivia.description + android + item.trailingTrivia.description
        } else {
            let ios = sibling(selectors: .keep, platform: .apple).rewrite(item)
            guard let parsed = Syntaxes.parseMembers(android).first else { return nil }
            text = splitText(item, ios: ios, android: Syntax(parsed), returns: false)
        }
        let parsed = Syntaxes.parseMembers(text)
        guard parsed.count == 1, let first = parsed.first, !first.hasError else {
            report(.runtimeFeature, item, "couldn't make this delegate's init(coder:) call init(); do it by hand")
            return nil
        }
        state.count(.delegateInitializer)
        return first
    }

    /// The text of a split: the iOS copy under `#if _runtime(_ObjC)`, the Android one under `#else`.
    func splitText(_ node: some SyntaxProtocol, ios: Syntax, android: Syntax, returns: Bool) -> String {
        let leading = node.leadingTrivia
        var (indent, startsLine) = Syntaxes.indentation(of: leading)
        let lineIndent = Syntaxes.lineIndentation(at: node.positionAfterSkippingLeadingTrivia, in: bytes)
        var prefix = leading.description
        if !startsLine {
            indent = lineIndent + "    "
            prefix += "\n" + indent
        }
        func body(_ syntax: Syntax) -> String {
            var text = syntax.with(\.leadingTrivia, []).with(\.trailingTrivia, []).description
            if returns { text = "return " + text }
            return text
        }
        var text = prefix + "#if _runtime(_ObjC)\n" + indent + body(ios) + "\n" + indent + "#else\n" + indent
            + body(android) + "\n" + indent + "#endif"
        text += node.trailingTrivia.description
        return text
    }

    /// A split that didn't start its line ends with one, so what follows (a closure's `}`) isn't on `#endif`'s.
    func endingLine<S: SyntaxProtocol>(_ split: S, like node: some SyntaxProtocol) -> S {
        guard !Syntaxes.indentation(of: node.leadingTrivia).startsLine else { return split }
        let lineIndent = Syntaxes.lineIndentation(at: node.positionAfterSkippingLeadingTrivia, in: bytes)
        let kept = split.trailingTrivia.allSatisfy { if case .spaces = $0 { return true }; return false } ? [] : split.trailingTrivia
        return split.with(\.trailingTrivia, kept + Syntaxes.newline(then: lineIndent))
    }

    func splitItem(_ item: CodeBlockItemSyntax, topLevel: Bool) -> CodeBlockItemSyntax? {
        let ios = sibling(selectors: .keep, platform: .apple).rewrite(item)
        let android = sibling(selectors: .convert, platform: .android).rewrite(item)
        // A single expression that a closure, function or getter returns has to say `return` inside `#if`.
        var returns = false
        // (A closure's isn't: its result may be thrown away, as a single expression's is.)
        if case .expr = item.item, let list = item.parent?.as(CodeBlockItemListSyntax.self), list.count == 1, let owner = list.parent {
            if owner.is(AccessorBlockSyntax.self) {
                returns = true
            } else if let function = owner.parent?.as(FunctionDeclSyntax.self), let result = function.signature.returnClause?.type {
                returns = !["Void", "()"].contains(result.trimmedDescription)
            } else if let accessor = owner.parent?.as(AccessorDeclSyntax.self) {
                returns = accessor.accessorSpecifier.tokenKind == .keyword(.get)
            }
        }
        let text = splitText(item, ios: ios, android: android, returns: returns)
        let parsed = topLevel ? Syntaxes.parseTopLevel(text) : Syntaxes.parseStatements(text)
        guard parsed.count == 1, let first = parsed.first, !first.hasError else {
            report(.selector, item, "couldn't keep `#selector` for iOS here; rewrite it by hand")
            return nil
        }
        return endingLine(first, like: item)
    }

    func splitMember(_ item: MemberBlockItemSyntax) -> MemberBlockItemSyntax? {
        let ios = sibling(selectors: .keep, platform: .apple).rewrite(item)
        let android = sibling(selectors: .convert, platform: .android).rewrite(item)
        let parsed = Syntaxes.parseMembers(splitText(item, ios: ios, android: android, returns: false))
        guard parsed.count == 1, let first = parsed.first, !first.hasError else {
            report(.selector, item, "couldn't keep `#selector` for iOS here; rewrite it by hand")
            return nil
        }
        return first
    }

    /// Whether the statement or member has a `#selector` or `#keyPath` of its own, not inside a nested statement
    /// or member (those are split on their own).
    /// Also an optional requirement's call, whose iOS form stays with the `@objc` protocol iOS keeps.
    func hasDirectSelector(_ item: Syntax) -> Bool {
        final class Finder: SyntaxVisitor {
            let root: SyntaxIdentifier
            let rewriter: Rewriter
            var found = false
            init(root: SyntaxIdentifier, rewriter: Rewriter) {
                self.root = root
                self.rewriter = rewriter
                super.init(viewMode: .sourceAccurate)
            }
            override func visit(_ node: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
                if rewriter.optionalCall(node) != nil { found = true }
                return found ? .skipChildren : .visitChildren
            }
            override func visit(_ node: CodeBlockItemSyntax) -> SyntaxVisitorContinueKind {
                node.id == root ? .visitChildren : .skipChildren
            }
            override func visit(_ node: MemberBlockItemSyntax) -> SyntaxVisitorContinueKind {
                node.id == root ? .visitChildren : .skipChildren
            }
            override func visit(_ node: MacroExpansionExprSyntax) -> SyntaxVisitorContinueKind {
                if node.macroName.text == "selector" || node.macroName.text == "keyPath" { found = true }
                return found ? .skipChildren : .visitChildren
            }
        }
        let finder = Finder(root: item.id, rewriter: self)
        finder.walk(item)
        return finder.found
    }

    // MARK: #selector and #keyPath

    override func visit(_ node: MacroExpansionExprSyntax) -> ExprSyntax {
        let visited = super.visit(node)
        let name = node.macroName.text
        guard name == "selector" || name == "keyPath", rewritesDeclarations,
              let macro = visited.as(MacroExpansionExprSyntax.self) else { return visited }
        guard selectors == .convert || androidOnly else {
            if selectors == .split { report(.selector, node, "`#\(name)` where it can't be kept for iOS; rewrite it by hand") }
            return visited
        }
        if name == "selector" {
            var arguments = macro.arguments
            // `#selector(getter: Type.property)` names an instance property through its type: a key path.
            if let first = arguments.first, first.label != nil, let member = first.expression.as(MemberAccessExprSyntax.self),
               let base = member.base?.as(DeclReferenceExprSyntax.self), base.baseName.text.first?.isUppercase == true {
                let keyPath = Syntaxes.parseExpression("\\" + member.trimmedDescription)
                arguments = LabeledExprListSyntax([first.with(\.expression, keyPath.with(\.leadingTrivia, first.expression.leadingTrivia))])
            }
            state.count(.selector)
            state.needsObjectiveC = true
            // A method with a name of its own (`@objc(refreshNow:)`) answers to that name, which `#selector` gives
            // on iOS and `#Selector` wouldn't.
            let location = node.startLocation(converter: converter)
            if let custom = plan.customSelectors["\(path):\(location.line):\(location.column)"] {
                return Syntaxes.parseExpression("Selector(\"\(custom)\")")
                    .with(\.leadingTrivia, macro.leadingTrivia).with(\.trailingTrivia, macro.trailingTrivia)
            }
            return ExprSyntax(macro.with(\.macroName, .identifier("Selector")).with(\.arguments, arguments))
        }
        // `#keyPath(Type.a.b)` becomes `#KeyPath(\Type.a.b)`; without a type the root isn't known.
        guard let argument = macro.arguments.first, macro.arguments.count == 1,
              argument.expression.trimmedDescription.first?.isUppercase == true else {
            report(.selector, node, "`#keyPath` without a type: write `#KeyPath(\\Type.\(macro.arguments.first?.expression.trimmedDescription ?? "property"))`")
            return visited
        }
        let keyPath = Syntaxes.parseExpression("\\" + argument.expression.trimmedDescription)
        state.count(.selector)
        state.needsObjectiveC = true
        return ExprSyntax(macro.with(\.macroName, .identifier("KeyPath")).with(\.arguments, LabeledExprListSyntax([
            argument.with(\.expression, keyPath.with(\.leadingTrivia, argument.expression.leadingTrivia)),
        ])))
    }

    // MARK: Calls

    static let swizzles: Set<String> = [
        "method_exchangeImplementations", "method_setImplementation", "class_replaceMethod", "class_addMethod",
        "imp_implementationWithBlock", "method_getImplementation", "class_getInstanceMethod", "class_getClassMethod",
    ]
    static let introspection: Set<String> = [
        "class_copyPropertyList", "class_copyMethodList", "class_copyIvarList", "class_copyProtocolList",
        "property_getName", "property_getAttributes", "ivar_getName", "method_getName", "object_getClass",
        "object_setClass", "objc_getClass", "objc_lookUpClass", "objc_getProtocol", "NSClassFromString",
        "NSProtocolFromString", "class_getName", "objc_msgSend", "objc_allocateClassPair", "objc_registerClassPair",
        "class_conformsToProtocol", "object_getIvar", "object_setIvar", "class_getSuperclass",
    ]
    static let associatedObjects: Set<String> = [
        "objc_getAssociatedObject", "objc_setAssociatedObject", "objc_removeAssociatedObjects",
    ]

    override func visit(_ node: FunctionCallExprSyntax) -> ExprSyntax {
        noteSelectorAPIs(node)
        let visited = super.visit(node)
        guard let call = visited.as(FunctionCallExprSyntax.self) else { return visited }
        return rewriteOptionalCall(original: node, call) ?? visited
    }

    /// Reports runtime calls Android lacks, and notes the selector APIs `ObjectiveC` adds.
    func noteSelectorAPIs(_ node: FunctionCallExprSyntax) {
        let labels = Syntaxes.labels(of: node.arguments)
        var base: String?
        if let reference = node.calledExpression.as(DeclReferenceExprSyntax.self) {
            base = reference.baseName.text
        } else if let member = node.calledExpression.as(MemberAccessExprSyntax.self) {
            base = member.declName.baseName.text
        }
        guard let base else { return }
        if Rewriter.swizzles.contains(base) {
            report(.swizzle, node, "`\(base)` replaces methods at run time, which Android can't; use a subclass, a closure or a delegate")
        } else if Rewriter.introspection.contains(base) {
            report(.introspection, node, "`\(base)` needs the ObjC runtime; use `Mirror`, a registry of types or a protocol")
        }
        guard platform != .apple else { return }
        if Rewriter.associatedObjects.contains(base) {
            state.needsObjectiveC = true
        }
        let selectorLabels: Set<String> = ["selector", "afterDelay", "onMainThread", "inBackground", "toTarget", "withTarget"]
        if labels.contains(where: { $0.map(selectorLabels.contains) ?? false }) || base == "detachNewThreadSelector" {
            state.needsObjectiveC = true
        }
        // `perform(_:)`'s result is an `Unmanaged` on iOS and nothing here.
        if base == "perform", labels.first == .some(nil), !labels.contains("afterDelay"), let parent = node.parent,
           parent.is(MemberAccessExprSyntax.self) || parent.is(OptionalChainingExprSyntax.self)
            || parent.is(ForceUnwrapExprSyntax.self) || parent.is(InitializerClauseSyntax.self) || parent.is(ReturnStmtSyntax.self) {
            report(.performResult, node, "the result of `perform` is used; on Android it returns nothing: call the method directly")
        }
        if base == "responds", let argument = node.arguments.first?.expression.as(MacroExpansionExprSyntax.self),
           let reference = argument.arguments.first.flatMap({ Syntaxes.selectorReference($0.expression) }),
           plan.optionalMethodBases.contains(reference.base) {
            report(.optionalRequirement, node, "`responds(to:)` asks about the optional requirement `\(reference.base)`, which now has a default: call it and use its result (nil when it isn't implemented)")
        }
    }

    /// `delegate?.method?(x)` (and `delegate.method!(x)`) on an optional requirement, which is now required with a
    /// default: `delegate?.method(x)`, or `(try? delegate?.method(x))` when it returns a value.
    func rewriteOptionalCall(original: FunctionCallExprSyntax, _ call: FunctionCallExprSyntax) -> ExprSyntax? {
        // iOS keeps the `@objc` protocol and its optional calls.
        guard platform != .apple, selectors != .keep,
              let (member, forced, kind) = optionalCall(call, reportAmbiguity: true) else { return nil }
        state.count(.optionalCall)
        let plain = call.with(\.calledExpression, ExprSyntax(member.with(\.trailingTrivia, call.calledExpression.trailingTrivia)))
        if kind == .voidMethod { return ExprSyntax(plain) }
        let inner = plain.with(\.leadingTrivia, []).with(\.trailingTrivia, []).description
        let text: String
        if original.parent?.is(CodeBlockItemSyntax.self) == true {
            text = "_ = " + (forced ? "try! " : "try? ") + inner
        } else {
            let parent = original.parent
            let continues = parent.map {
                ($0.as(MemberAccessExprSyntax.self)?.base?.id == original.id)
                    || ($0.as(FunctionCallExprSyntax.self)?.calledExpression.id == original.id)
                    || ($0.as(SubscriptCallExprSyntax.self)?.calledExpression.id == original.id)
            } ?? false
            text = "(" + (forced ? "try! " : "try? ") + inner + ")" + (continues && !forced ? "?" : "")
        }
        return Syntaxes.parseExpression(text).with(\.leadingTrivia, call.leadingTrivia).with(\.trailingTrivia, call.trailingTrivia)
    }

    /// The member, whether it's forced (`!`), and the kind of an optional requirement a call makes, if it is one.
    func optionalCall(_ call: FunctionCallExprSyntax, reportAmbiguity: Bool = false) -> (MemberAccessExprSyntax, Bool, Requirement.Kind)? {
        var member: MemberAccessExprSyntax?
        var forced = false
        if let chained = call.calledExpression.as(OptionalChainingExprSyntax.self) {
            member = chained.expression.as(MemberAccessExprSyntax.self)
        } else if let unwrapped = call.calledExpression.as(ForceUnwrapExprSyntax.self) {
            member = unwrapped.expression.as(MemberAccessExprSyntax.self)
            forced = true
        }
        guard let member, member.base != nil, member.declName.argumentNames == nil else { return nil }
        let base = member.declName.baseName.text
        let labels = Syntaxes.labels(of: call.arguments)
        var requirement = Syntaxes.swiftName(base: base, labels: labels)
        var kind = plan.optionalRequirements[requirement]
        if kind == nil, call.trailingClosure != nil {
            // A trailing closure stands for the last argument, whatever its label.
            let trailing = 1 + call.additionalTrailingClosures.count
            let found = plan.optionalRequirements.first { key, kind in
                guard kind != .property, key.hasPrefix(base + "("), let open = key.firstIndex(of: "(") else { return false }
                let keyLabels = key[key.index(after: open)..<key.index(before: key.endIndex)]
                    .split(separator: ":").map { $0 == "_" ? nil : String($0) }
                return keyLabels.count == labels.count + trailing && Array(keyLabels.prefix(labels.count)) == labels
            }
            kind = found?.value
            requirement = found?.key ?? requirement
        }
        guard let kind, kind != .property else { return nil }
        // A closure property of the same name (`worker?.finished?(3)` with `var finished: ((Int) -> Void)?`) is
        // called the same way: the receiver's declared type tells which it is.
        if plan.collidingProperties.contains(base) {
            let receiverType = member.base.flatMap { receiverDeclaredType($0) }
            switch receiverType.flatMap({ plan.isOptionalRequirement(requirement, of: $0) }) {
            case true?: break
            case false?: return nil
            case nil:
                if reportAmbiguity {
                    report(.optionalRequirement, call, "`\(base)?(...)` may call the optional requirement `\(requirement)` or a closure property of the same name: if it's the requirement, drop the `?` after `\(base)`")
                }
                return nil
            }
        }
        return (member, forced, kind)
    }

    /// The declared type of a receiver written as a property of the enclosing class or its superclasses:
    /// `delegate?`, `self.delegate!`.
    func receiverDeclaredType(_ expression: ExprSyntax) -> TypeSyntax? {
        var expression = expression
        while true {
            if let chained = expression.as(OptionalChainingExprSyntax.self) { expression = chained.expression; continue }
            if let forced = expression.as(ForceUnwrapExprSyntax.self) { expression = forced.expression; continue }
            break
        }
        let name: String
        if let reference = expression.as(DeclReferenceExprSyntax.self) {
            name = reference.baseName.text
        } else if let member = expression.as(MemberAccessExprSyntax.self), member.base?.trimmedDescription == "self" {
            name = member.declName.baseName.text
        } else {
            return nil
        }
        guard let enclosing = Rewriter.enclosingTypeName(of: Syntax(expression)), let type = plan.index.type(named: enclosing)
        else { return nil }
        return plan.index.lineage(of: type).lazy.compactMap { $0.propertyTypes[name] }.first
    }

    override func visit(_ node: MemberAccessExprSyntax) -> ExprSyntax {
        // `delegate.method?` without a call, or `delegate?.method != nil`, asks whether an optional requirement is
        // implemented; it now always is.
        if node.base != nil, plan.optionalMethodBases.contains(node.declName.baseName.text), node.declName.argumentNames == nil,
           !Rewriter.isInsideMacro(Syntax(node)) {
            let name = node.declName.baseName.text
            if let chained = node.parent?.as(OptionalChainingExprSyntax.self),
               chained.parent?.as(FunctionCallExprSyntax.self)?.calledExpression.id != chained.id {
                report(.optionalRequirement, node, "`\(name)?` asks whether an optional requirement is implemented; it now always has an implementation")
            } else if let sequence = node.parent?.as(ExprListSyntax.self), sequence.count == 3,
                      sequence.contains(where: { $0.is(NilLiteralExprSyntax.self) }),
                      sequence.contains(where: { ["==", "!="].contains($0.as(BinaryOperatorExprSyntax.self)?.operator.text ?? "") }) {
                report(.optionalRequirement, node, "comparing `\(name)` with nil asks whether an optional requirement is implemented; it now always has an implementation")
            }
        }
        return super.visit(node)
    }

    static func isInsideMacro(_ node: Syntax) -> Bool {
        var current = node.parent
        while let node = current {
            if node.is(MacroExpansionExprSyntax.self) { return true }
            if node.is(CodeBlockItemSyntax.self) || node.is(MemberBlockItemSyntax.self) { return false }
            current = node.parent
        }
        return false
    }

    override func visit(_ node: ClosureExprSyntax) -> ExprSyntax {
        let visited = super.visit(node)
        // A statement split onto lines of its own leaves no space after the brace.
        guard var closure = visited.as(ClosureExprSyntax.self), closure.signature == nil,
              let first = closure.statements.first, Syntaxes.indentation(of: first.leadingTrivia).startsLine,
              closure.leftBrace.trailingTrivia.allSatisfy({ if case .spaces = $0 { return true }; return false }),
              !closure.leftBrace.trailingTrivia.isEmpty else { return visited }
        closure.leftBrace = closure.leftBrace.with(\.trailingTrivia, [])
        return ExprSyntax(closure)
    }

    override func visit(_ node: AttributeSyntax) -> AttributeSyntax {
        let name = Syntaxes.name(of: node)
        if name == "convention", node.arguments?.trimmedDescription == "block" {
            report(.runtimeFeature, node, "`@convention(block)` needs the ObjC runtime; use a Swift closure type")
        } else if name == "NSManaged" {
            report(.runtimeFeature, node, "`@NSManaged` needs Core Data's ObjC runtime; give the property storage")
        }
        return node
    }

    // MARK: Declarations

    /// The attributes that need the ObjC runtime.
    static let objcAttributes: Set<String> = ["objc", "objcMembers", "nonobjc"]

    func isObjCAttribute(_ attribute: AttributeSyntax) -> Bool {
        Rewriter.objcAttributes.contains(Syntaxes.name(of: attribute))
    }

    func isProtocolMember(_ node: some SyntaxProtocol) -> Bool {
        Rewriter.enclosingDeclGroup(of: Syntax(node))?.is(ProtocolDeclSyntax.self) == true
    }

    override func visit(_ node: FunctionDeclSyntax) -> DeclSyntax {
        let visited = super.visit(node)
        guard rewritesDeclarations, !isProtocolMember(node), let function = visited.as(FunctionDeclSyntax.self) else { return visited }
        var androidAttributes: [String] = []
        // `@objc(name:)` names the selector: in an Android-only copy, `@SelectorName` does that.
        if androidOnly, let enclosing = Rewriter.enclosingDeclGroup(of: Syntax(node)), enclosing.is(ClassDeclSyntax.self),
           plan.targets.contains(Rewriter.qualifiedName(of: enclosing)) {
            for case .attribute(let attribute) in function.attributes where Syntaxes.name(of: attribute) == "objc" {
                if case .objCName(let pieces)? = attribute.arguments {
                    let selector = pieces.map { ($0.name?.text ?? "") + ($0.colon == nil ? "" : ":") }.joined()
                    androidAttributes.append("@SelectorName(\"\(selector)\")")
                    state.needsObjectiveC = true
                }
            }
        }
        return rewriteHeader(function, original: node, keyword: function.funcKeyword, android: androidAttributes) ?? visited
    }

    override func visit(_ node: InitializerDeclSyntax) -> DeclSyntax {
        let visited = super.visit(node)
        guard rewritesDeclarations, !isProtocolMember(node), let decl = visited.as(InitializerDeclSyntax.self) else { return visited }
        return rewriteHeader(decl, original: node, keyword: decl.initKeyword) ?? visited
    }

    override func visit(_ node: SubscriptDeclSyntax) -> DeclSyntax {
        let visited = super.visit(node)
        guard rewritesDeclarations, !isProtocolMember(node), let decl = visited.as(SubscriptDeclSyntax.self) else { return visited }
        return rewriteHeader(decl, original: node, keyword: decl.subscriptKeyword) ?? visited
    }

    override func visit(_ node: EnumDeclSyntax) -> DeclSyntax {
        let visited = super.visit(node)
        guard rewritesDeclarations, let decl = visited.as(EnumDeclSyntax.self) else { return visited }
        return rewriteHeader(decl, original: node, keyword: decl.enumKeyword) ?? visited
    }

    override func visit(_ node: ExtensionDeclSyntax) -> DeclSyntax {
        let visited = super.visit(node)
        guard rewritesDeclarations, let decl = visited.as(ExtensionDeclSyntax.self) else { return visited }
        return rewriteHeader(decl, original: node, keyword: decl.extensionKeyword) ?? visited
    }

    override func visit(_ node: VariableDeclSyntax) -> DeclSyntax {
        let visited = super.visit(node)
        guard rewritesDeclarations, !isProtocolMember(node), var decl = visited.as(VariableDeclSyntax.self) else { return visited }
        if Syntaxes.hasModifier(.dynamic, in: decl.modifiers), Rewriter.enclosingDeclGroup(of: Syntax(node))?.is(ClassDeclSyntax.self) == true {
            decl = announcingChanges(decl, original: node) ?? decl
        }
        return rewriteHeader(decl, original: node, keyword: decl.bindingSpecifier) ?? DeclSyntax(decl)
    }

    override func visit(_ node: ClassDeclSyntax) -> DeclSyntax {
        let visited = super.visit(node)
        guard rewritesDeclarations, var decl = visited.as(ClassDeclSyntax.self) else { return visited }
        let name = Rewriter.qualifiedName(of: Syntax(node))
        var android: [String] = []
        var removedModifiers: Set<Keyword> = []
        let alreadyTarget = Syntaxes.has(["SelectorTarget", "ObjectiveC.SelectorTarget"], in: decl.attributes)
        if plan.targets.contains(name) {
            state.needsObjectiveC = true
            if !alreadyTarget {
                android.append(plan.preconcurrency.contains(name) ? "@SelectorTarget(preconcurrency: true)" : "@SelectorTarget")
                state.count(.selectorTarget)
            }
            if let methods = plan.forwarders[name], !methods.isEmpty {
                decl = addingForwarders(methods, to: decl, original: node)
            }
            if let enclosing = Rewriter.enclosingDeclGroup(of: Syntax(node)), let widened = widenedPrivate(decl.modifiers) {
                // In a `private` or `fileprivate` extension, a member without a modifier is already file-private,
                // and `fileprivate` would be redundant (a warning): the `private` is dropped instead.
                if let ext = enclosing.as(ExtensionDeclSyntax.self), Syntaxes.isFilePrivate(ext.modifiers) {
                    removedModifiers.insert(.private)
                } else {
                    decl.modifiers = widened
                }
                state.count(.widenedAccess)
            }
        }
        return rewriteHeader(decl, original: node, keyword: decl.classKeyword, android: android, removeModifiers: removedModifiers)
            ?? DeclSyntax(decl)
    }

    /// `@SelectorTarget` adds its conformances in an extension at file scope, where a `private` nested type can't be
    /// named, so a nested target's `private` becomes `fileprivate` (or, directly in a `private` or `fileprivate`
    /// extension, is dropped): the same file sees it, as before. Nil when the modifiers have no plain `private`. iOS
    /// gets the same form, which only widens the type to the rest of its file.
    func widenedPrivate(_ modifiers: DeclModifierListSyntax) -> DeclModifierListSyntax? {
        guard let index = modifiers.firstIndex(where: { $0.name.tokenKind == .keyword(.private) && $0.detail == nil }) else {
            return nil
        }
        var result = modifiers
        result[index] = modifiers[index].with(\.name, modifiers[index].name.with(\.tokenKind, .keyword(.fileprivate)))
        return result
    }

    /// Prints `decl` again without its ObjC attributes, keeping them for iOS in shared code, and with `android`
    /// attributes for Android. Nil when nothing changes.
    func rewriteHeader<D: DeclSyntaxProtocol & WithAttributesSyntax & WithModifiersSyntax>(
        _ decl: D, original: D, keyword: TokenSyntax, android: [String] = [], removeAll: Bool = false,
        removeModifiers: Set<Keyword> = []
    ) -> DeclSyntax? {
        var elements: [Syntax] = []
        var removed: [String] = []
        var keep: [Bool] = []
        /// `#if` blocks among the attributes whose `@objc` changed, printed again (empty when nothing is left).
        var replaced: [Int: String] = [:]
        let elementIndent = Syntaxes.indentation(of: decl.leadingTrivia).startsLine
            ? Syntaxes.indentation(of: decl.leadingTrivia).indent
            : Syntaxes.lineIndentation(at: original.positionAfterSkippingLeadingTrivia, in: bytes)
        var removedInIfs = 0
        for element in decl.attributes {
            elements.append(Syntax(element))
            switch element {
            case .attribute(let attribute) where isObjCAttribute(attribute):
                removed.append(attribute.trimmedDescription)
                keep.append(false)
            case .ifConfigDecl(let ifConfig):
                if let (text, count) = attributeIfConfig(ifConfig, indent: elementIndent, outer: platform), count > 0 {
                    removedInIfs += count
                    if text.isEmpty {
                        keep.append(false)
                    } else {
                        replaced[elements.count - 1] = text
                        keep.append(true)
                    }
                } else {
                    keep.append(true)
                }
            default:
                keep.append(true)
            }
        }
        for modifier in decl.modifiers {
            elements.append(Syntax(modifier))
            if case .keyword(let kw) = modifier.name.tokenKind, removeModifiers.contains(kw) {
                keep.append(false)
            } else {
                keep.append(true)
            }
        }
        let removesSomething = keep.contains(false) || !replaced.isEmpty
        guard removesSomething || !android.isEmpty else { return nil }
        state.count(.objcAttribute, removed.count + removedInIfs)

        let leading = decl.leadingTrivia
        var (indent, startsLine) = Syntaxes.indentation(of: leading)
        var prefix = leading.description
        let apple = removeAll || androidOnly ? [] : removed
        let needsLines = !apple.isEmpty || !android.isEmpty
        if needsLines && !startsLine {
            indent = Syntaxes.lineIndentation(at: original.positionAfterSkippingLeadingTrivia, in: bytes)
            prefix += "\n" + indent
        }
        var header = ""
        if !apple.isEmpty && !android.isEmpty {
            header = "#if _runtime(_ObjC)\n" + apple.map { indent + $0 + "\n" }.joined() + indent + "#else\n"
                + android.map { indent + $0 + "\n" }.joined() + indent + "#endif\n" + indent
        } else if !apple.isEmpty {
            header = "#if _runtime(_ObjC)\n" + apple.map { indent + $0 + "\n" }.joined() + indent + "#endif\n" + indent
        } else if !android.isEmpty {
            header = androidOnly
                ? android.map { $0 + "\n" + indent }.joined()
                : "#if !_runtime(_ObjC)\n" + android.map { indent + $0 + "\n" }.joined() + indent + "#endif\n" + indent
        }
        // What separates two elements: a new line where there was one, else a space; comments are kept.
        func separator(between previous: Syntax?, and next: Syntax) -> String {
            let trivia = (previous?.trailingTrivia ?? []) + next.leadingTrivia
            if trivia.contains(where: { $0.isComment }) { return trivia.description }
            return trivia.contains(where: \.isNewline) ? "\n" + indent : " "
        }
        var first = true
        var previous: Syntax?
        for (offset, (element, kept)) in zip(elements, keep).enumerated() {
            if kept {
                header += (first ? "" : separator(between: previous, and: element)) + (replaced[offset] ?? element.trimmedDescription)
                first = false
            }
            previous = element
        }
        let keywordSyntax = Syntax(keyword)
        if !first { header += separator(between: previous, and: keywordSyntax) }
        let all = Array(decl.description.utf8)
        let start = keyword.positionAfterSkippingLeadingTrivia.utf8Offset - decl.position.utf8Offset
        let rest = String(decoding: all[start...], as: UTF8.self)
        let text = prefix + header + rest
        let isMember = original.parent?.is(MemberBlockItemSyntax.self) == true
        let parsed: DeclSyntax?
        if isMember {
            let members = Syntaxes.parseMembers(text)
            parsed = members.count == 1 ? members.first?.decl : nil
        } else {
            let items = Syntaxes.parseTopLevel(text)
            parsed = items.count == 1 ? items.first?.item.as(DeclSyntax.self) : nil
        }
        guard let parsed, !parsed.hasError else {
            report(.runtimeFeature, original, "couldn't rewrite this declaration's attributes; remove `@objc` by hand")
            return nil
        }
        return parsed
    }

    /// An `#if` among a declaration's attributes (`#if DEBUG @objc #endif`), printed again with its `@objc`
    /// kept for iOS in a nested `#if _runtime(_ObjC)`, or removed where only Android compiles it; and how many
    /// it changed. Clauses only iOS compiles are left as they are. The text is empty when nothing is left.
    func attributeIfConfig(_ ifConfig: IfConfigDeclSyntax, indent: String, outer: Platform) -> (String, Int)? {
        var count = 0
        var lines: [String] = []
        var hasContent = false
        for clause in ifConfig.clauses {
            let clausePlatform = Platform.of(clause: clause, outer: outer)
            lines.append(indent + clause.poundKeyword.text + (clause.condition.map { " " + $0.trimmedDescription } ?? ""))
            guard case .attributes(let attributes)? = clause.elements else { continue }
            for element in attributes {
                switch element {
                case .attribute(let attribute):
                    if clausePlatform != .apple, isObjCAttribute(attribute) {
                        count += 1
                        if options.mode == .android || clausePlatform == .android { continue }
                        lines += [indent + "#if _runtime(_ObjC)", indent + attribute.trimmedDescription, indent + "#endif"]
                    } else {
                        lines.append(indent + attribute.trimmedDescription)
                    }
                    hasContent = true
                case .ifConfigDecl(let nested):
                    if let (text, n) = attributeIfConfig(nested, indent: indent, outer: clausePlatform), n > 0 {
                        count += n
                        if !text.isEmpty { lines.append(text); hasContent = true }
                    } else {
                        lines.append(indent + nested.trimmedDescription)
                        hasContent = true
                    }
                }
            }
        }
        guard count > 0 else { return nil }
        guard hasContent else { return ("", count) }
        lines.append(indent + "#endif")
        return (String(lines.joined(separator: "\n").dropFirst(indent.count)), count)
    }

    // MARK: Key-value observing

    /// A `dynamic` stored property announces its changes, which iOS's KVO hears of by itself.
    func announcingChanges(_ decl: VariableDeclSyntax, original: VariableDeclSyntax) -> VariableDeclSyntax? {
        guard decl.bindings.count == 1, var binding = decl.bindings.first,
              let name = binding.pattern.as(IdentifierPatternSyntax.self)?.identifier.text,
              decl.bindingSpecifier.tokenKind == .keyword(.var), !Syntaxes.isStatic(decl.modifiers) else { return nil }
        if Syntaxes.hasModifier(.lazy, in: decl.modifiers) {
            report(.dynamicKVO, original, "`\(name)` is lazy and dynamic: Android's key-value observing only hears of changes announced with `KeyValueObservers.didChange`")
            return nil
        }
        let announce = "KeyValueObservers.didChange(self, key: \"\(name)\", from: oldValue, to: \(name))"
        let indent = Syntaxes.lineIndentation(at: original.positionAfterSkippingLeadingTrivia, in: bytes)
        let accessorIndent = indent + "    "
        let lines = androidOnly ? [announce] : ["#if !_runtime(_ObjC)", announce, "#endif"]
        let statements = lines.map { "\n" + accessorIndent + "    " + $0 }.joined()
        let didSetText = "didSet {" + statements + "\n" + accessorIndent + "}"
        if let block = binding.accessorBlock {
            guard case .accessors(let accessors) = block.accessors,
                  accessors.allSatisfy({ [.keyword(.didSet), .keyword(.willSet)].contains($0.accessorSpecifier.tokenKind) })
            else {
                report(.dynamicKVO, original, "`\(name)` is a computed dynamic property: announce its changes with `KeyValueObservers.didChange` where it changes, for Android's key-value observing")
                return nil
            }
            if block.description.contains("KeyValueObservers.didChange(self, key: \"\(name)\"") { return nil }
            var list = Array(accessors)
            if let index = list.firstIndex(where: { $0.accessorSpecifier.tokenKind == .keyword(.didSet) }), let body = list[index].body {
                let added = Syntaxes.parseStatements(statements)
                var existing = Array(body.statements)
                // A body written on one line (`didSet { update() }`) gets a line per statement.
                if let first = existing.first, !Syntaxes.indentation(of: first.leadingTrivia).startsLine {
                    existing[0] = first.with(\.leadingTrivia, Syntaxes.newline(then: accessorIndent + "    "))
                }
                var newBody = body.with(\.statements, CodeBlockItemListSyntax(Array(added) + existing))
                    .with(\.leftBrace, body.leftBrace.with(\.trailingTrivia, []))
                if !Syntaxes.indentation(of: body.rightBrace.leadingTrivia).startsLine {
                    if var last = newBody.statements.last {
                        last.trailingTrivia = []
                        newBody.statements = CodeBlockItemListSyntax(Array(newBody.statements.dropLast()) + [last])
                    }
                    newBody.rightBrace = body.rightBrace.with(\.leadingTrivia, Syntaxes.newline(then: accessorIndent))
                }
                list[index] = list[index].with(\.body, newBody)
            } else {
                guard let made = Syntaxes.accessorBlock("{\n" + accessorIndent + didSetText + "\n" + indent + "}"),
                      case .accessors(let parsed) = made.accessors, let didSet = parsed.first else { return nil }
                list.append(didSet)
            }
            var block = block
            // Accessors written on one line (`{ willSet { ... } }`) get a line each.
            if !Syntaxes.indentation(of: block.rightBrace.leadingTrivia).startsLine {
                list = list.map { accessor in
                    let accessor = accessor.trailingTrivia.allSatisfy(\.isSpaceOrTab) ? accessor.with(\.trailingTrivia, []) : accessor
                    return Syntaxes.indentation(of: accessor.leadingTrivia).startsLine
                        ? accessor : accessor.with(\.leadingTrivia, Syntaxes.newline(then: accessorIndent))
                }
                block.leftBrace = block.leftBrace.with(\.trailingTrivia, [])
                block.rightBrace = block.rightBrace.with(\.leadingTrivia, Syntaxes.newline(then: indent))
            }
            binding.accessorBlock = block.with(\.accessors, .accessors(AccessorDeclListSyntax(list)))
        } else {
            guard let made = Syntaxes.accessorBlock("{\n" + accessorIndent + didSetText + "\n" + indent + "}") else { return nil }
            let trailing = binding.trailingTrivia
            binding = binding.with(\.trailingTrivia, [])
            binding.accessorBlock = made.with(\.leadingTrivia, .space).with(\.trailingTrivia, trailing)
        }
        state.count(.kvoAnnouncement)
        state.needsKeyValueObservers = true
        return decl.with(\.bindings, PatternBindingListSyntax([binding]))
    }

    // MARK: Forwarders

    /// Methods declared in extensions, which `@SelectorTarget` can't see, get a forwarder in the class body
    /// that answers to their selector.
    func addingForwarders(_ methods: [MethodInfo], to decl: ClassDeclSyntax, original: ClassDeclSyntax) -> ClassDeclSyntax {
        let classIndent = Syntaxes.lineIndentation(at: original.positionAfterSkippingLeadingTrivia, in: bytes)
        let indent = decl.memberBlock.members.first.map { Syntaxes.indentation(of: $0.leadingTrivia) }
            .flatMap { $0.startsLine ? $0.indent : nil } ?? classIndent + "    "
        var text = ""
        if !androidOnly { text += "\n\n" + indent + "#if !_runtime(_ObjC)" }
        for method in methods {
            var parameters: [String] = []
            var arguments: [String] = []
            for (i, parameter) in method.parameters.enumerated() {
                let name = "a\(i)"
                parameters.append("_ \(name): \(parameter.type)" + (parameter.defaultValue.map { " = \($0)" } ?? ""))
                let value = parameter.isInout ? "&" + name : name
                arguments.append(parameter.label.map { "\($0): \(value)" } ?? value)
            }
            let stub = method.forwarderName
            // A method with a name of its own answers to that name.
            let name = method.selectorName.map { "@SelectorName(\"\($0)\")" } ?? "@SelectorName(sameAs: \"\(method.swiftName)\")"
            text += "\n" + (androidOnly ? "\n" : "") + indent
                + "/// Answers to the selector of `\(method.swiftName)`, declared in an extension that @SelectorTarget can't see."
            text += "\n" + indent + name + " private func \(stub)("
                + parameters.joined(separator: ", ") + ")" + (method.returnType.map { " -> \($0)" } ?? "")
                + " { \(method.base)(" + arguments.joined(separator: ", ") + ") }"
            state.count(.forwarder)
        }
        if !androidOnly { text += "\n" + indent + "#endif" }
        let parsed = Syntaxes.parseMembers(text)
        guard !parsed.hasError else {
            report(.extensionTarget, original, "couldn't add forwarders for methods declared in extensions; add `@SelectorName(sameAs:)` forwarders by hand")
            return decl
        }
        let members = decl.memberBlock.members
        return decl.with(\.memberBlock, decl.memberBlock.with(\.members, MemberBlockItemListSyntax(Array(members) + Array(parsed))))
    }

    // MARK: Protocols

    override func visit(_ node: ProtocolDeclSyntax) -> DeclSyntax {
        let visited = super.visit(node)
        guard rewritesDeclarations, Syntaxes.has(["objc"], in: node.attributes, nested: false),
              var decl = visited.as(ProtocolDeclSyntax.self) else { return visited }
        let name = Rewriter.qualifiedName(of: Syntax(node))
        let hasOptional = Rewriter.members(of: node.memberBlock.members).contains {
            ($0.asProtocol(WithModifiersSyntax.self)).map { Syntaxes.hasModifier(.optional, in: $0.modifiers) } ?? false
        }
        // Shared code keeps an `@objc` protocol for iOS: with only `@objc` to drop, inside `#if`; with optional
        // requirements, whose calls differ, as a copy of its own.
        let keepsAttributesForIOS = !androidOnly && !hasOptional
        let copiesForIOS = !androidOnly && hasOptional
        let access = Syntaxes.accessModifier(decl.modifiers).flatMap { ["public", "package"].contains($0) ? $0 + " " : nil } ?? ""
        let indent = Syntaxes.lineIndentation(at: node.positionAfterSkippingLeadingTrivia, in: bytes)
        var defaults: [String] = []
        var members: [MemberBlockItemSyntax] = []
        for item in node.memberBlock.members {
            guard let (member, made) = plainRequirement(item.decl, protocolName: name, keepingAttributesForIOS: keepsAttributesForIOS) else {
                members.append(item)
                continue
            }
            members.append(item.with(\.decl, member))
            defaults += made
        }
        decl = decl.with(\.memberBlock, decl.memberBlock.with(\.members, MemberBlockItemListSyntax(members)))
        // Without `@objc` the protocol isn't class-bound by itself, and `weak var delegate: P?` needs it.
        let inherited = decl.inheritanceClause?.inheritedTypes.map { Syntaxes.simpleName($0.type) } ?? []
        if !inherited.contains(where: { ["AnyObject", "NSObjectProtocol", "class"].contains($0) }) {
            if var clause = decl.inheritanceClause {
                var types = Array(clause.inheritedTypes)
                types[types.count - 1] = types[types.count - 1].with(\.trailingComma, .commaToken(trailingTrivia: .space))
                    .with(\.type, types[types.count - 1].type.with(\.trailingTrivia, []))
                types.append(InheritedTypeSyntax(type: TypeSyntax(IdentifierTypeSyntax(name: .identifier("AnyObject"))))
                    .with(\.trailingTrivia, clause.inheritedTypes.last?.trailingTrivia ?? .space))
                clause.inheritedTypes = InheritedTypeListSyntax(types)
                decl.inheritanceClause = clause
            } else {
                decl.name = decl.name.with(\.trailingTrivia, [])
                decl.inheritanceClause = InheritanceClauseSyntax(
                    colon: .colonToken(trailingTrivia: .space),
                    inheritedTypes: InheritedTypeListSyntax([
                        InheritedTypeSyntax(type: TypeSyntax(IdentifierTypeSyntax(name: .identifier("AnyObject")))).with(\.trailingTrivia, .space),
                    ])
                )
            }
        }
        state.count(.objcProtocol)
        guard let header = rewriteHeader(decl, original: node, keyword: decl.protocolKeyword, removeAll: !keepsAttributesForIOS)
        else { return DeclSyntax(decl) }
        var extensionText = ""
        if !defaults.isEmpty {
            state.needsFoundation = state.needsFoundation || defaults.contains { $0.contains("CocoaError") }
            let body = defaults.map { "\n" + indent + "    " + access + $0 }.joined()
            extensionText = "\n\n" + indent
                + "// Stand in for the protocol's optional requirements, which Swift without Objective-C doesn't have.\n"
                + indent + "extension \(decl.name.text) {" + body + "\n" + indent + "}"
        }
        guard copiesForIOS else {
            if !extensionText.isEmpty { state.protocolDefaults[node.id] = extensionText }
            return header
        }
        let leading = node.leadingTrivia
        let text = leading.description + "#if _runtime(_ObjC)\n" + indent + node.trimmedDescription + "\n" + indent + "#else\n"
            + indent + header.trimmedDescription + extensionText + "\n" + indent + "#endif" + node.trailingTrivia.description
        let isMember = node.parent?.is(MemberBlockItemSyntax.self) == true
        let parsed: DeclSyntax? = isMember
            ? Syntaxes.parseMembers(text).first?.decl
            : Syntaxes.parseTopLevel(text).first?.item.as(DeclSyntax.self)
        guard let parsed, !parsed.hasError else {
            report(.optionalRequirement, node, "couldn't keep the `@objc` protocol for iOS; rewrite it by hand")
            return header
        }
        return parsed
    }

    static let missingRequirement = "throw CocoaError(.featureUnsupported)"

    /// A requirement without `@objc` and `optional`, and the defaults that stand in for its being optional.
    func plainRequirement(_ decl: DeclSyntax, protocolName: String, keepingAttributesForIOS: Bool) -> (DeclSyntax, [String])? {
        if let function = decl.as(FunctionDeclSyntax.self) {
            let isOptional = Syntaxes.hasModifier(.optional, in: function.modifiers)
            guard isOptional || Syntaxes.has(Rewriter.objcAttributes, in: function.attributes, nested: false),
                  var header = rewriteHeader(function, original: function, keyword: function.funcKeyword, removeAll: !keepingAttributesForIOS, removeModifiers: [.optional]),
                  var rewritten = header.as(FunctionDeclSyntax.self) else { return nil }
            guard isOptional else { return (header, []) }
            state.count(.optionalRequirement)
            let returnType = rewritten.signature.returnClause?.type.trimmedDescription
            let isVoid = returnType == nil || returnType == "Void" || returnType == "()"
            if !isVoid {
                // (One that throws already is reported by the index, for every run to see.)
                if rewritten.signature.effectSpecifiers?.throwsClause == nil {
                    rewritten = addingThrows(to: rewritten)
                    header = DeclSyntax(rewritten)
                }
            }
            let attributes = rewritten.attributes.trimmedDescription
            let signature = (attributes.isEmpty ? "" : attributes + " ")
                + (Syntaxes.isStatic(rewritten.modifiers) ? "static " : "") + "func " + rewritten.name.text
                + (rewritten.genericParameterClause?.trimmedDescription ?? "") + rewritten.signature.trimmedDescription
                + (rewritten.genericWhereClause.map { " " + $0.trimmedDescription } ?? "")
            return (header, [signature + (isVoid ? " {}" : " { \(Rewriter.missingRequirement) }")])
        }
        if let variable = decl.as(VariableDeclSyntax.self) {
            let isOptional = Syntaxes.hasModifier(.optional, in: variable.modifiers)
            guard isOptional || Syntaxes.has(Rewriter.objcAttributes, in: variable.attributes, nested: false),
                  let header = rewriteHeader(variable, original: variable, keyword: variable.bindingSpecifier, removeAll: !keepingAttributesForIOS, removeModifiers: [.optional]),
                  var rewritten = header.as(VariableDeclSyntax.self) else { return nil }
            guard isOptional, let binding = rewritten.bindings.first, let type = binding.typeAnnotation?.type,
                  let name = binding.pattern.as(IdentifierPatternSyntax.self)?.identifier.text else { return (header, []) }
            state.count(.optionalRequirement)
            let isStatic = Syntaxes.isStatic(rewritten.modifiers) ? "static " : ""
            let typeText = type.trimmedDescription
            let isOptionalType = type.is(OptionalTypeSyntax.self) || type.is(ImplicitlyUnwrappedOptionalTypeSyntax.self)
                || typeText.hasPrefix("Optional<")
            let settable = binding.accessorBlock?.description.contains("set") ?? false
            if settable {
                guard isOptionalType else { return (header, []) }
                return (header, ["\(isStatic)var \(name): \(typeText) { get { nil } set {} }"])
            }
            if isOptionalType { return (header, ["\(isStatic)var \(name): \(typeText) { nil }"]) }
            // A value the conformer may lack: reading it throws when it does, as `try?` at the call site expects.
            if let block = binding.accessorBlock, case .accessors(let accessors) = block.accessors,
               let getter = accessors.first(where: { $0.accessorSpecifier.tokenKind == .keyword(.get) }), getter.effectSpecifiers == nil {
                let index = accessors.firstIndex(where: { $0.id == getter.id })!
                var list = Array(accessors)
                list[accessors.distance(from: accessors.startIndex, to: index)] = getter
                    .with(\.accessorSpecifier, getter.accessorSpecifier.with(\.trailingTrivia, []))
                    .with(\.effectSpecifiers, AccessorEffectSpecifiersSyntax(
                        throwsClause: ThrowsClauseSyntax(throwsSpecifier: .keyword(.throws, leadingTrivia: .space, trailingTrivia: getter.accessorSpecifier.trailingTrivia))
                    ))
                rewritten.bindings = PatternBindingListSyntax([binding.with(\.accessorBlock, block.with(\.accessors, .accessors(AccessorDeclListSyntax(list))))])
            }
            return (DeclSyntax(rewritten), ["\(isStatic)var \(name): \(typeText) { get throws { \(Rewriter.missingRequirement) } }"])
        }
        return nil
    }

    /// `func f() -> T` becomes `func f() throws -> T` (after `async`, if it's there).
    func addingThrows(to function: FunctionDeclSyntax) -> FunctionDeclSyntax {
        var signature = function.signature
        var effects = signature.effectSpecifiers ?? FunctionEffectSpecifiersSyntax()
        let afterAsync = effects.asyncSpecifier != nil
        if afterAsync {
            effects.asyncSpecifier = effects.asyncSpecifier?.with(\.trailingTrivia, .space)
            effects.throwsClause = ThrowsClauseSyntax(throwsSpecifier: .keyword(.throws, trailingTrivia: .space))
            if let arrow = signature.returnClause?.arrow { signature.returnClause?.arrow = arrow.with(\.leadingTrivia, []) }
        } else {
            signature.parameterClause = signature.parameterClause.with(\.trailingTrivia, [])
            effects.throwsClause = ThrowsClauseSyntax(throwsSpecifier: .keyword(.throws, leadingTrivia: .space, trailingTrivia: .space))
            if let arrow = signature.returnClause?.arrow { signature.returnClause?.arrow = arrow.with(\.leadingTrivia, []) }
        }
        signature.effectSpecifiers = effects
        return function.with(\.signature, signature)
    }

    // MARK: Where a node is

    /// The declarations of a member list, with those in `#if` clauses.
    static func members(of list: MemberBlockItemListSyntax) -> [DeclSyntax] {
        var result: [DeclSyntax] = []
        for item in list {
            if let ifConfig = item.decl.as(IfConfigDeclSyntax.self) {
                for clause in ifConfig.clauses {
                    if case .decls(let nested)? = clause.elements { result += members(of: nested) }
                }
            } else {
                result.append(item.decl)
            }
        }
        return result
    }

    /// The type or extension a member is declared in, looking through `#if`.
    static func enclosingDeclGroup(of node: Syntax) -> Syntax? {
        var current = node.parent
        while let node = current {
            if node.is(MemberBlockSyntax.self) { return node.parent }
            if node.is(MemberBlockItemListSyntax.self) || node.is(MemberBlockItemSyntax.self) || node.is(IfConfigClauseSyntax.self)
                || node.is(IfConfigClauseListSyntax.self) || node.is(IfConfigDeclSyntax.self) {
                current = node.parent
                continue
            }
            return nil
        }
        return nil
    }

    /// The name of a type declaration with the types it's nested in: `Outer.Inner`.
    static func qualifiedName(of decl: Syntax) -> String {
        var names: [String] = []
        var current: Syntax? = decl
        while let node = current {
            if let named = node.asProtocol(NamedDeclSyntax.self),
               node.is(ClassDeclSyntax.self) || node.is(StructDeclSyntax.self) || node.is(EnumDeclSyntax.self)
                || node.is(ActorDeclSyntax.self) || node.is(ProtocolDeclSyntax.self) {
                names.insert(named.name.text, at: 0)
            } else if let ext = node.as(ExtensionDeclSyntax.self) {
                names.insert(Syntaxes.qualifiedName(ext.extendedType), at: 0)
                break
            }
            current = node.parent
        }
        return names.joined(separator: ".")
    }

    /// The class, other type or extended type that code is written in.
    static func enclosingTypeName(of node: Syntax) -> String? {
        var current = node.parent
        while let node = current {
            if node.is(ClassDeclSyntax.self) || node.is(StructDeclSyntax.self) || node.is(EnumDeclSyntax.self)
                || node.is(ActorDeclSyntax.self) || node.is(ProtocolDeclSyntax.self) || node.is(ExtensionDeclSyntax.self) {
                return qualifiedName(of: node)
            }
            current = node.parent
        }
        return nil
    }

    static func isInsideIfConfig(_ node: Syntax) -> Bool {
        var current = node.parent
        while let node = current {
            if node.is(IfConfigClauseSyntax.self) { return true }
            current = node.parent
        }
        return false
    }

    /// Whether the call a `#selector` is passed to has `self` as its target; nil when it has no target argument.
    static func targetIsSelf(forSelector node: Syntax) -> Bool? {
        guard let argument = node.parent?.as(LabeledExprSyntax.self),
              let list = argument.parent?.as(LabeledExprListSyntax.self),
              let call = list.parent?.as(FunctionCallExprSyntax.self) else { return nil }
        let targetLabels: Set<String> = ["target", "toTarget", "withTarget"]
        var target = list.first { $0.label.map { targetLabels.contains($0.text) } ?? false }
        let base = call.calledExpression.as(MemberAccessExprSyntax.self)?.declName.baseName.text
            ?? call.calledExpression.as(DeclReferenceExprSyntax.self)?.baseName.text
        if target == nil, let base, ["addTarget", "removeTarget", "addObserver", "removeObserver"].contains(base) {
            target = list.first
        }
        guard let target else { return nil }
        return target.expression.trimmedDescription == "self"
    }
}

extension TriviaPiece {
    var isSpaceOrTab: Bool {
        switch self {
        case .spaces, .tabs: return true
        default: return false
        }
    }
}

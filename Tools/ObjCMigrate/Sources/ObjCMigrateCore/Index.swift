// What the rewrite needs to know about the whole app before changing a file: its classes and extensions with
// their selector-visible methods, the `@objc` protocols with their optional requirements, and every selector
// written with `#selector`.
import SwiftSyntax

struct Parameter {
    var label: String?
    var type: String
    var isInout: Bool
    var isVariadic: Bool
    var defaultValue: String?
}

struct MethodInfo {
    var base: String
    var labels: [String?]
    var parameters: [Parameter]
    var returnType: String?
    /// `@objc`, `@IBAction`, in an `@objcMembers` class, or `dynamic`: something `#selector` can name on iOS.
    var isObjCVisible: Bool
    var isStatic: Bool
    var isAsync: Bool
    var isThrows: Bool
    var isGeneric: Bool
    var isOverride: Bool
    /// The method can't be called from another file (it, or its extension, is `private` or `fileprivate`).
    var isFilePrivate: Bool
    var file: String
    var line: Int

    /// The selector name given with `@objc(name:)` or `@SelectorName("name:")`, if any.
    var selectorName: String?

    var swiftName: String { Syntaxes.swiftName(base: base, labels: labels) }

    /// The name of the forwarder a class's body gets for it, when it's declared in an extension.
    var forwarderName: String {
        let suffix = labels.map { $0 ?? "_" }.joined(separator: "_")
        return "_forwardSelector_\(base)" + (suffix.isEmpty ? "" : "_" + suffix)
    }
}

final class TypeInfo {
    let qualifiedName: String
    let isClass: Bool
    let file: String
    /// The first inherited type: the superclass, when the class has one.
    var firstInherited: String?
    var methods: [MethodInfo] = []
    var properties: Set<String> = []
    /// The declared types of its properties that have one: `TypeSyntax.trimmedDescription` by name.
    var propertyTypes: [String: TypeSyntax] = [:]
    /// Its properties that hold a closure, which are called as methods are.
    var callableProperties: Set<String> = []
    var isObjCMembers = false
    var isMainActor = false
    /// It already has `@SelectorTarget` (from an earlier run, or by hand).
    var isSelectorTarget = false
    /// The forwarders already in its body, by function name.
    var forwarded: Set<String> = []
    /// The protocols it adopts in its own declaration.
    var adopted: [String] = []

    init(qualifiedName: String, isClass: Bool, file: String) {
        self.qualifiedName = qualifiedName
        self.isClass = isClass
        self.file = file
    }

    var simpleName: String { qualifiedName.split(separator: ".").last.map(String.init) ?? qualifiedName }
}

struct ExtensionInfo {
    var extendedType: String
    var file: String
    /// It has a `where` clause or sits in an `#if`, so its methods may not always exist.
    var isConditional: Bool
    var methods: [MethodInfo]
    var adopted: [String]
}

struct Requirement {
    enum Kind { case voidMethod, valueMethod, property }
    var base: String
    /// Argument labels, nil for a property.
    var labels: [String?]?
    var kind: Kind
    var isOptional: Bool
    var isSettable: Bool

    var key: String { labels.map { Syntaxes.swiftName(base: base, labels: $0) } ?? base }
}

struct ProtocolInfo {
    var name: String
    var file: String
    var requirements: [Requirement]
}

struct SelectorUse {
    var base: String
    var labels: [String?]?
    var qualifier: String?
    /// The class or extended type the selector is written in.
    var enclosingType: String?
    /// Whether the call it's passed to has `self` as its target: nil when there's no target argument.
    var targetIsSelf: Bool?
    var isAccessor: Bool
    var file: String
    var line: Int
    var column: Int

    /// Where it is, to find it again when rewriting.
    var key: String { "\(file):\(line):\(column)" }

    /// How it was written: `close`, `tapped(_:)`.
    var display: String { labels.map { Syntaxes.swiftName(base: base, labels: $0) } ?? base }
}

/// Everything known about the app's sources.
final class Index {
    var types: [String: TypeInfo] = [:]
    var typesBySimpleName: [String: [TypeInfo]] = [:]
    var extensions: [ExtensionInfo] = []
    var protocols: [String: ProtocolInfo] = [:]
    var selectorUses: [SelectorUse] = []
    /// Optional requirements that have no source-compatible plain-Swift form, by file. Found on the `@objc`
    /// protocol, which code shared with iOS keeps, so a run over migrated code reports them again.
    var findings: [String: [Finding]] = [:]

    func add(_ tree: SourceFileSyntax, path: String) {
        let visitor = IndexVisitor(index: self, path: path, tree: tree)
        visitor.walk(tree)
    }

    /// The class or other type a name refers to: its qualified name, or a simple name declared once.
    func type(named name: String) -> TypeInfo? {
        if let type = types[name] { return type }
        let simple = name.split(separator: ".").last.map(String.init) ?? name
        if let candidates = typesBySimpleName[simple], candidates.count == 1 { return candidates[0] }
        return nil
    }

    /// The class's superclass when it's one of the app's classes.
    func superclass(of type: TypeInfo) -> TypeInfo? {
        guard let name = type.firstInherited, let superclass = self.type(named: name), superclass.isClass,
              superclass !== type else { return nil }
        return superclass
    }

    /// The class and its superclasses among the app's classes, nearest first.
    func lineage(of type: TypeInfo) -> [TypeInfo] {
        var result: [TypeInfo] = []
        var current: TypeInfo? = type
        while let type = current, !result.contains(where: { $0 === type }) {
            result.append(type)
            current = superclass(of: type)
        }
        return result
    }

    /// The first superclass that isn't one of the app's classes (`UIViewController`), if known.
    func externalRoot(of type: TypeInfo) -> String? {
        let chain = lineage(of: type)
        guard let last = chain.last?.firstInherited, self.type(named: last) == nil else { return nil }
        return last.split(separator: ".").last.map(String.init) ?? last
    }

    private var extensionsByType: [ObjectIdentifier: [ExtensionInfo]]?

    func extensions(of type: TypeInfo) -> [ExtensionInfo] {
        if extensionsByType == nil {
            var table: [ObjectIdentifier: [ExtensionInfo]] = [:]
            for ext in extensions {
                if let owner = self.type(named: ext.extendedType) { table[ObjectIdentifier(owner), default: []].append(ext) }
            }
            extensionsByType = table
        }
        return extensionsByType![ObjectIdentifier(type)] ?? []
    }

    /// UIKit's classes that aren't main-actor isolated; every other `UI` class a class derives from makes it so.
    static let nonisolatedUIKitClasses: Set<String> = [
        "UIImage", "UIColor", "UIFont", "UIFontDescriptor", "UIBezierPath", "UIImageAsset", "UIFontMetrics",
        "UIGraphicsImageRenderer", "UIGraphicsPDFRenderer", "UIGraphicsRenderer", "UIPasteboard", "UIEvent", "UITouch",
        "UIImageSymbolConfiguration", "UIImageConfiguration", "UITraitCollection", "UIDocument", "UIPrintInfo",
        "UILocalNotification", "UIMotionEffect", "UIDragItem", "UIActivityItemProvider",
    ]

    /// Whether instances of the class are main-actor isolated, so `@SelectorTarget` needs `preconcurrency`.
    func isMainActor(_ type: TypeInfo) -> Bool {
        if lineage(of: type).contains(where: \.isMainActor) { return true }
        guard let root = externalRoot(of: type) else { return false }
        if ["NSLayoutConstraint", "CALayer", "SKView", "MKMapView", "WKWebView"].contains(root) { return true }
        return root.hasPrefix("UI") && !Index.nonisolatedUIKitClasses.contains(root)
            || root.hasPrefix("MK") && root.hasSuffix("View") || root.hasPrefix("WK") && root.hasSuffix("View")
            || root.hasPrefix("PK") && (root.hasSuffix("View") || root.hasSuffix("Controller") || root.hasSuffix("Button"))
    }
}

/// Walks one file for the index.
private final class IndexVisitor: SyntaxVisitor {
    let index: Index
    let path: String
    let converter: SourceLocationConverter
    var platforms: [Platform] = [.shared]

    init(index: Index, path: String, tree: SourceFileSyntax) {
        self.index = index
        self.path = path
        self.converter = SourceLocationConverter(fileName: path, tree: tree)
        super.init(viewMode: .sourceAccurate)
    }

    func line(_ node: some SyntaxProtocol) -> Int {
        node.startLocation(converter: converter).line
    }

    override func visit(_ node: IfConfigClauseSyntax) -> SyntaxVisitorContinueKind {
        platforms.append(Platform.of(clause: node, outer: platforms.last!))
        return .visitChildren
    }

    override func visitPost(_ node: IfConfigClauseSyntax) {
        platforms.removeLast()
    }

    // MARK: Types

    override func visit(_ node: ClassDeclSyntax) -> SyntaxVisitorContinueKind {
        record(node, isClass: true)
        return .visitChildren
    }

    override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind {
        record(node, isClass: false)
        return .visitChildren
    }

    override func visit(_ node: EnumDeclSyntax) -> SyntaxVisitorContinueKind {
        record(node, isClass: false)
        return .visitChildren
    }

    override func visit(_ node: ActorDeclSyntax) -> SyntaxVisitorContinueKind {
        record(node, isClass: false)
        return .visitChildren
    }

    func record(_ node: some DeclGroupSyntax & NamedDeclSyntax, isClass: Bool) {
        let name = Rewriter.qualifiedName(of: Syntax(node))
        let type = index.types[name] ?? TypeInfo(qualifiedName: name, isClass: isClass, file: path)
        let inherited = node.inheritanceClause?.inheritedTypes.map { Syntaxes.qualifiedName($0.type) } ?? []
        type.firstInherited = inherited.first
        type.adopted = inherited
        type.isObjCMembers = Syntaxes.has(["objcMembers"], in: node.attributes)
        type.isMainActor = Syntaxes.has(["MainActor"], in: node.attributes, nested: false)
        type.isSelectorTarget = Syntaxes.has(["SelectorTarget", "ObjectiveC.SelectorTarget"], in: node.attributes)
        index.types[name] = type
        index.typesBySimpleName[type.simpleName, default: []].append(type)
        for member in Rewriter.members(of: node.memberBlock.members) {
            if let function = member.as(FunctionDeclSyntax.self) {
                type.methods.append(method(function, objcMembers: type.isObjCMembers, filePrivate: false))
                if function.name.text.hasPrefix("_forwardSelector_") { type.forwarded.insert(function.name.text) }
            } else if let variable = member.as(VariableDeclSyntax.self) {
                for binding in variable.bindings {
                    if let pattern = binding.pattern.as(IdentifierPatternSyntax.self) {
                        type.properties.insert(pattern.identifier.text)
                        if let annotation = binding.typeAnnotation { type.propertyTypes[pattern.identifier.text] = annotation.type.trimmed }
                        if binding.typeAnnotation.map({ Syntaxes.isFunctionType($0.type) })
                            ?? binding.initializer?.value.is(ClosureExprSyntax.self) ?? false {
                            type.callableProperties.insert(pattern.identifier.text)
                        }
                    }
                }
            }
        }
    }

    override func visit(_ node: ExtensionDeclSyntax) -> SyntaxVisitorContinueKind {
        let filePrivate = Syntaxes.isFilePrivate(node.modifiers)
        let objcMembers = Syntaxes.has(["objcMembers", "objc"], in: node.attributes)
        let methods = Rewriter.members(of: node.memberBlock.members).compactMap { member -> MethodInfo? in
            guard let function = member.as(FunctionDeclSyntax.self) else { return nil }
            return method(function, objcMembers: objcMembers, filePrivate: filePrivate)
        }
        index.extensions.append(ExtensionInfo(
            extendedType: Syntaxes.qualifiedName(node.extendedType),
            file: path,
            isConditional: node.genericWhereClause != nil || platforms.count > 1 || Rewriter.isInsideIfConfig(Syntax(node)),
            methods: methods,
            adopted: node.inheritanceClause?.inheritedTypes.map { Syntaxes.qualifiedName($0.type) } ?? []
        ))
        return .visitChildren
    }

    func method(_ function: FunctionDeclSyntax, objcMembers: Bool, filePrivate: Bool) -> MethodInfo {
        let parameters = function.signature.parameterClause.parameters.map { parameter -> Parameter in
            var isInout = false
            if let attributed = parameter.type.as(AttributedTypeSyntax.self) {
                isInout = attributed.specifiers.contains {
                    if case .simpleTypeSpecifier(let specifier) = $0 { return specifier.specifier.tokenKind == .keyword(.inout) }
                    return false
                }
            }
            return Parameter(
                label: parameter.firstName.tokenKind == .wildcard ? nil : parameter.firstName.text,
                type: parameter.type.trimmedDescription,
                isInout: isInout,
                isVariadic: parameter.ellipsis != nil,
                defaultValue: parameter.defaultValue?.value.trimmedDescription
            )
        }
        let visible = objcMembers || Syntaxes.has(["objc", "IBAction", "IBSegueAction"], in: function.attributes)
            || Syntaxes.hasModifier(.dynamic, in: function.modifiers)
        return MethodInfo(
            base: function.name.text,
            labels: Syntaxes.labels(of: function.signature.parameterClause.parameters),
            parameters: parameters,
            returnType: function.signature.returnClause?.type.trimmedDescription,
            isObjCVisible: visible,
            isStatic: Syntaxes.isStatic(function.modifiers),
            isAsync: function.signature.effectSpecifiers?.asyncSpecifier != nil,
            isThrows: function.signature.effectSpecifiers?.throwsClause != nil,
            isGeneric: function.genericParameterClause != nil,
            isOverride: Syntaxes.hasModifier(.override, in: function.modifiers),
            isFilePrivate: filePrivate || Syntaxes.isFilePrivate(function.modifiers),
            file: path,
            line: line(function),
            selectorName: Syntaxes.customSelectorName(function.attributes)
        )
    }

    // MARK: Protocols

    override func visit(_ node: ProtocolDeclSyntax) -> SyntaxVisitorContinueKind {
        guard Syntaxes.has(["objc"], in: node.attributes, nested: false) else { return .visitChildren }
        // In code only iOS compiles, the protocol counts for its findings only when it's the iOS copy of a migrated
        // one (`#if _runtime(_ObjC)` with the plain protocol under `#else`).
        let reports = platforms.last! != .apple || isIOSCopy(node)
        var requirements: [Requirement] = []
        for member in Rewriter.members(of: node.memberBlock.members) {
            if let function = member.as(FunctionDeclSyntax.self) {
                let returnType = function.signature.returnClause?.type.trimmedDescription
                let isVoid = returnType == nil || returnType == "Void" || returnType == "()"
                let isOptional = Syntaxes.hasModifier(.optional, in: function.modifiers)
                requirements.append(Requirement(
                    base: function.name.text,
                    labels: Syntaxes.labels(of: function.signature.parameterClause.parameters),
                    kind: isVoid ? .voidMethod : .valueMethod,
                    isOptional: isOptional,
                    isSettable: false
                ))
                if reports, isOptional, !isVoid, function.signature.effectSpecifiers?.throwsClause != nil {
                    report(function, "`\(function.name.text)` throws and was optional: its default throws `CocoaError(.featureUnsupported)`, which callers now see")
                }
            } else if let variable = member.as(VariableDeclSyntax.self) {
                for binding in variable.bindings {
                    guard let pattern = binding.pattern.as(IdentifierPatternSyntax.self) else { continue }
                    let isOptional = Syntaxes.hasModifier(.optional, in: variable.modifiers)
                    let isSettable = binding.accessorBlock?.description.contains("set") ?? false
                    requirements.append(Requirement(
                        base: pattern.identifier.text,
                        labels: nil,
                        kind: .property,
                        isOptional: isOptional,
                        isSettable: isSettable
                    ))
                    let name = pattern.identifier.text
                    if reports, isOptional, let type = binding.typeAnnotation?.type,
                       !(type.is(OptionalTypeSyntax.self) || type.is(ImplicitlyUnwrappedOptionalTypeSyntax.self)
                           || type.trimmedDescription.hasPrefix("Optional<")) {
                        report(variable, isSettable
                            ? "the optional settable property `\(name)` is now required: there's no default to give it"
                            : "the optional property `\(name)` now throws when a conformer lacks it: read it through the protocol with `try?`")
                    }
                }
            }
        }
        let name = Rewriter.qualifiedName(of: Syntax(node))
        index.protocols[name] = ProtocolInfo(name: name, file: path, requirements: requirements)
        return .visitChildren
    }

    func report(_ node: some SyntaxProtocol, _ message: String) {
        let finding = Finding(kind: .optionalRequirement, path: path, line: line(node), message: message)
        if index.findings[path]?.contains(finding) != true { index.findings[path, default: []].append(finding) }
    }

    /// Whether the protocol is the iOS copy that the migration keeps: in `#if _runtime(_ObjC)`, with a
    /// protocol of the same name in the `#else`.
    func isIOSCopy(_ node: ProtocolDeclSyntax) -> Bool {
        var current = node.parent
        while let parent = current, !parent.is(IfConfigClauseSyntax.self) { current = parent.parent }
        guard let clause = current?.as(IfConfigClauseSyntax.self),
              clause.condition?.trimmedDescription == "_runtime(_ObjC)",
              let clauses = clause.parent?.as(IfConfigClauseListSyntax.self),
              let other = clauses.first(where: { $0.poundKeyword.tokenKind == .poundElse }) else { return false }
        let declared: [ProtocolDeclSyntax]
        switch other.elements {
        case .statements(let items)?: declared = items.compactMap { $0.item.as(ProtocolDeclSyntax.self) }
        case .decls(let members)?: declared = members.compactMap { $0.decl.as(ProtocolDeclSyntax.self) }
        default: declared = []
        }
        return declared.contains { $0.name.text == node.name.text }
    }

    // MARK: Selectors

    override func visit(_ node: MacroExpansionExprSyntax) -> SyntaxVisitorContinueKind {
        let name = node.macroName.text
        // The iOS copy of a split statement (or code only iOS compiles) has nothing for Android to answer.
        guard platforms.last! != .apple else { return .visitChildren }
        guard name == "selector" || name == "Selector", let argument = node.arguments.first,
              let reference = Syntaxes.selectorReference(argument.expression) else { return .visitChildren }
        index.selectorUses.append(SelectorUse(
            base: reference.base,
            labels: reference.labels,
            qualifier: reference.qualifier,
            enclosingType: Rewriter.enclosingTypeName(of: Syntax(node)),
            targetIsSelf: Rewriter.targetIsSelf(forSelector: Syntax(node)),
            isAccessor: argument.label != nil,
            file: path,
            line: line(node),
            column: node.startLocation(converter: converter).column
        ))
        return .visitChildren
    }
}

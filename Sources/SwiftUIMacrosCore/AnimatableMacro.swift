// `@Animatable`: gives a type an `animatableData` made of its stored `var`s (all but those marked
// `@AnimatableIgnored`), nested in `AnimatablePair`s, and the `Animatable` conformance if it doesn't have it.
// AndroidKit doesn't animate, so the property only has to be right for code that reads or sets it.
import SwiftDiagnostics
import SwiftSyntax
import SwiftSyntaxMacros

public struct AnimatableMacro: ExtensionMacro, MemberMacro {
    public static func expansion(
        of node: AttributeSyntax,
        attachedTo declaration: some DeclGroupSyntax,
        providingExtensionsOf type: some TypeSyntaxProtocol,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [ExtensionDeclSyntax] {
        // `protocols` holds only the conformances the type doesn't have yet (a `Shape` is already `Animatable`).
        guard !protocols.isEmpty, isSupported(declaration) else { return [] }
        return [try ExtensionDeclSyntax("extension \(type.trimmed): SwiftUI.Animatable {}")]
    }

    public static func expansion(
        of node: AttributeSyntax,
        providingMembersOf declaration: some DeclGroupSyntax,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        guard isSupported(declaration) else {
            throw DiagnosticsError(diagnostics: [AnimatableDiagnostic.notAStructOrClass.diagnose(at: Syntax(node))])
        }
        let values = animatedProperties(of: declaration, in: context)
        // `nonisolated` so a main-actor type such as a `View` or `ViewModifier` still meets `Animatable`'s
        // nonisolated requirement, and the type's own access so a public type's conformance is public too.
        let prefix = "\(accessModifier(of: declaration))nonisolated "
        guard let last = values.last else {
            return [
                """
                \(raw: prefix)var animatableData: SwiftUI.EmptyAnimatableData {
                    get { SwiftUI.EmptyAnimatableData() }
                    set {}
                }
                """
            ]
        }
        // One value is its own type; more nest to the right: (a, (b, c)).
        var type = last.type.description
        var getter = "self.\(last.name)"
        for value in values.dropLast().reversed() {
            type = "SwiftUI.AnimatablePair<\(value.type), \(type)>"
            getter = "SwiftUI.AnimatablePair(self.\(value.name), \(getter))"
        }
        var setters: [String] = []
        for (index, value) in values.enumerated() {
            var path = "newValue"
            if values.count > 1 {
                path += String(repeating: ".second", count: index)
                if index < values.count - 1 { path += ".first" }
            }
            setters.append("self.\(value.name) = \(path)")
        }
        return [
            """
            \(raw: prefix)var animatableData: \(raw: type) {
                get { \(raw: getter) }
                set {
                    \(raw: setters.joined(separator: "\n"))
                }
            }
            """
        ]
    }

    /// `public ` when the type is visible outside its module, as `Animatable`'s requirement must then be.
    static func accessModifier(of declaration: some DeclGroupSyntax) -> String {
        let visible: Set<TokenKind> = [.keyword(.public), .keyword(.open), .keyword(.package)]
        return declaration.modifiers.contains { visible.contains($0.name.tokenKind) && $0.detail == nil } ? "public " : ""
    }

    static func isSupported(_ declaration: some DeclGroupSyntax) -> Bool {
        declaration.is(StructDeclSyntax.self) || declaration.is(ClassDeclSyntax.self)
    }

    /// The stored instance `var`s the animatable data is made of, in order.
    static func animatedProperties(of declaration: some DeclGroupSyntax, in context: some MacroExpansionContext) -> [(name: String, type: TypeSyntax)] {
        var result: [(name: String, type: TypeSyntax)] = []
        for member in declaration.memberBlock.members {
            guard let variable = member.decl.as(VariableDeclSyntax.self), variable.bindingSpecifier.tokenKind == .keyword(.var) else { continue }
            let modifiers = variable.modifiers.map(\.name.tokenKind)
            if modifiers.contains(.keyword(.static)) || modifiers.contains(.keyword(.class)) || modifiers.contains(.keyword(.lazy)) { continue }
            // Property wrappers' values and ignored properties aren't animated.
            if !variable.attributes.isEmpty { continue }
            let bindings = Array(variable.bindings)
            for (index, binding) in bindings.enumerated() {
                guard let pattern = binding.pattern.as(IdentifierPatternSyntax.self), isStored(binding) else { continue }
                // `var a, b: CGFloat` gives both the type written last.
                let written = binding.typeAnnotation?.type ?? (binding.initializer == nil
                    ? bindings[(index + 1)...].first(where: { $0.typeAnnotation != nil })?.typeAnnotation?.type : nil)
                guard let type = written?.trimmed ?? inferredType(binding.initializer?.value) else {
                    context.diagnose(AnimatableDiagnostic.needsType.diagnose(at: Syntax(binding)))
                    continue
                }
                result.append((pattern.identifier.trimmedDescription, type))
            }
        }
        return result
    }

    /// Whether a binding stores its value: no accessors, or only observers.
    static func isStored(_ binding: PatternBindingSyntax) -> Bool {
        guard let block = binding.accessorBlock else { return true }
        guard case .accessors(let accessors) = block.accessors else { return false }
        return accessors.allSatisfy { [.keyword(.willSet), .keyword(.didSet)].contains($0.accessorSpecifier.tokenKind) }
    }

    /// The type of a literal initializer: a floating-point literal is a `Double`, `CGFloat(…)` a `CGFloat`.
    static func inferredType(_ value: ExprSyntax?) -> TypeSyntax? {
        guard var value else { return nil }
        if let prefix = value.as(PrefixOperatorExprSyntax.self), prefix.operator.text == "-" { value = prefix.expression }
        if value.is(FloatLiteralExprSyntax.self) { return "Double" }
        if let call = value.as(FunctionCallExprSyntax.self), let callee = call.calledExpression.as(DeclReferenceExprSyntax.self),
           ["CGFloat", "Double", "Float"].contains(callee.baseName.text) {
            return TypeSyntax(IdentifierTypeSyntax(name: .identifier(callee.baseName.text)))
        }
        return nil
    }
}

/// `@AnimatableIgnored`: leaves a property out of `@Animatable`'s data. It changes nothing itself.
public struct AnimatableIgnoredMacro: AccessorMacro {
    public static func expansion(
        of node: AttributeSyntax,
        providingAccessorsOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [AccessorDeclSyntax] {
        []
    }
}

enum AnimatableDiagnostic: String, DiagnosticMessage {
    case notAStructOrClass
    case needsType

    var message: String {
        switch self {
        case .notAStructOrClass: "'@Animatable' applies to a struct or a class"
        case .needsType: "'@Animatable' leaves out a property whose type it can't tell; write its type, or mark it '@AnimatableIgnored'"
        }
    }

    var diagnosticID: MessageID { MessageID(domain: "SwiftUIMacros", id: rawValue) }
    var severity: DiagnosticSeverity {
        switch self {
        case .notAStructOrClass: .error
        case .needsType: .warning
        }
    }

    func diagnose(at node: Syntax) -> Diagnostic { Diagnostic(node: node, message: self) }
}

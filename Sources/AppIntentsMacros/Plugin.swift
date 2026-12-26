// The compiler plugin that provides AppIntents' macros: the schema macros (`@AppIntent(schema:)`,
// `@AppEntity(schema:)`, `@AppEnum(schema:)`, the deprecated `@AssistantIntent(schema:)` family), the entity
// property macros (`@ComputedProperty`, `@DeferredProperty`) and `@UnionValue`. It runs on the build machine.
//
// The module and type names are iOS's, which the macro declarations name. The macros are implemented in
// AppIntentsMacrosCore, a plain library the tests use (see ObjectiveCMacros for why); these types forward
// to it.
import AppIntentsMacrosCore
import SwiftCompilerPlugin
import SwiftSyntax
import SwiftSyntaxMacros

@main
struct AppIntentsPlugin: CompilerPlugin {
    let providingMacros: [Macro.Type] = [
        AppIntentMacro.self, AppEntityMacro.self, AppEnumMacro.self,
        AssistantIntentMacros.self, AssistantEntityMacros.self, AssistantEnumMacros.self,
        EntityPropertyMacro.self, _UnionValueMacro.self,
    ]
}

public struct AppIntentMacro: ExtensionMacro, MemberAttributeMacro {
    public static func expansion(
        of node: AttributeSyntax, attachedTo declaration: some DeclGroupSyntax,
        providingExtensionsOf type: some TypeSyntaxProtocol, conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [ExtensionDeclSyntax] {
        try AppIntentsMacrosCore.AppIntentMacro.expansion(
            of: node, attachedTo: declaration, providingExtensionsOf: type, conformingTo: protocols, in: context
        )
    }

    public static func expansion(
        of node: AttributeSyntax, attachedTo declaration: some DeclGroupSyntax,
        providingAttributesFor member: some DeclSyntaxProtocol, in context: some MacroExpansionContext
    ) throws -> [AttributeSyntax] {
        try AppIntentsMacrosCore.AppIntentMacro.expansion(
            of: node, attachedTo: declaration, providingAttributesFor: member, in: context
        )
    }
}

public struct AppEntityMacro: ExtensionMacro, MemberAttributeMacro {
    public static func expansion(
        of node: AttributeSyntax, attachedTo declaration: some DeclGroupSyntax,
        providingExtensionsOf type: some TypeSyntaxProtocol, conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [ExtensionDeclSyntax] {
        try AppIntentsMacrosCore.AppEntityMacro.expansion(
            of: node, attachedTo: declaration, providingExtensionsOf: type, conformingTo: protocols, in: context
        )
    }

    public static func expansion(
        of node: AttributeSyntax, attachedTo declaration: some DeclGroupSyntax,
        providingAttributesFor member: some DeclSyntaxProtocol, in context: some MacroExpansionContext
    ) throws -> [AttributeSyntax] {
        try AppIntentsMacrosCore.AppEntityMacro.expansion(
            of: node, attachedTo: declaration, providingAttributesFor: member, in: context
        )
    }
}

public struct AppEnumMacro: ExtensionMacro {
    public static func expansion(
        of node: AttributeSyntax, attachedTo declaration: some DeclGroupSyntax,
        providingExtensionsOf type: some TypeSyntaxProtocol, conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [ExtensionDeclSyntax] {
        try AppIntentsMacrosCore.AppEnumMacro.expansion(
            of: node, attachedTo: declaration, providingExtensionsOf: type, conformingTo: protocols, in: context
        )
    }
}

public struct AssistantIntentMacros: ExtensionMacro, MemberAttributeMacro {
    public static func expansion(
        of node: AttributeSyntax, attachedTo declaration: some DeclGroupSyntax,
        providingExtensionsOf type: some TypeSyntaxProtocol, conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [ExtensionDeclSyntax] {
        try AppIntentsMacrosCore.AssistantIntentMacros.expansion(
            of: node, attachedTo: declaration, providingExtensionsOf: type, conformingTo: protocols, in: context
        )
    }

    public static func expansion(
        of node: AttributeSyntax, attachedTo declaration: some DeclGroupSyntax,
        providingAttributesFor member: some DeclSyntaxProtocol, in context: some MacroExpansionContext
    ) throws -> [AttributeSyntax] {
        try AppIntentsMacrosCore.AssistantIntentMacros.expansion(
            of: node, attachedTo: declaration, providingAttributesFor: member, in: context
        )
    }
}

public struct AssistantEntityMacros: ExtensionMacro, MemberAttributeMacro {
    public static func expansion(
        of node: AttributeSyntax, attachedTo declaration: some DeclGroupSyntax,
        providingExtensionsOf type: some TypeSyntaxProtocol, conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [ExtensionDeclSyntax] {
        try AppIntentsMacrosCore.AssistantEntityMacros.expansion(
            of: node, attachedTo: declaration, providingExtensionsOf: type, conformingTo: protocols, in: context
        )
    }

    public static func expansion(
        of node: AttributeSyntax, attachedTo declaration: some DeclGroupSyntax,
        providingAttributesFor member: some DeclSyntaxProtocol, in context: some MacroExpansionContext
    ) throws -> [AttributeSyntax] {
        try AppIntentsMacrosCore.AssistantEntityMacros.expansion(
            of: node, attachedTo: declaration, providingAttributesFor: member, in: context
        )
    }
}

public struct AssistantEnumMacros: ExtensionMacro {
    public static func expansion(
        of node: AttributeSyntax, attachedTo declaration: some DeclGroupSyntax,
        providingExtensionsOf type: some TypeSyntaxProtocol, conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [ExtensionDeclSyntax] {
        try AppIntentsMacrosCore.AssistantEnumMacros.expansion(
            of: node, attachedTo: declaration, providingExtensionsOf: type, conformingTo: protocols, in: context
        )
    }
}

public struct EntityPropertyMacro: AccessorMacro, PeerMacro {
    public static func expansion(
        of node: AttributeSyntax, providingAccessorsOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [AccessorDeclSyntax] {
        try AppIntentsMacrosCore.EntityPropertyMacro.expansion(of: node, providingAccessorsOf: declaration, in: context)
    }

    public static func expansion(
        of node: AttributeSyntax, providingPeersOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        try AppIntentsMacrosCore.EntityPropertyMacro.expansion(of: node, providingPeersOf: declaration, in: context)
    }
}

/// `@UnionValue`, named as on iOS.
public struct _UnionValueMacro: ExtensionMacro {
    public static func expansion(
        of node: AttributeSyntax, attachedTo declaration: some DeclGroupSyntax,
        providingExtensionsOf type: some TypeSyntaxProtocol, conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [ExtensionDeclSyntax] {
        try AppIntentsMacrosCore.UnionValueMacro.expansion(
            of: node, attachedTo: declaration, providingExtensionsOf: type, conformingTo: protocols, in: context
        )
    }
}

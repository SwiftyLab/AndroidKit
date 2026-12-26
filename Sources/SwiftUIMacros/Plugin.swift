// The compiler plugin that provides SwiftUI's `@Entry`, `@Animatable` and `@AnimatableIgnored` macros; the preview
// macros are DeveloperToolsSupportMacros'.
// It runs on the build machine, not on Android.
//
// The macros are implemented in SwiftUIMacrosCore, a plain library, so the tests can use it without depending on
// this macro target (see ObjectiveCMacros for why). The compiler looks a macro up by the module and type its
// declaration names, so these types forward to the implementation.
import SwiftCompilerPlugin
import SwiftSyntax
import SwiftSyntaxMacros
import SwiftUIMacrosCore

@main
struct SwiftUIPlugin: CompilerPlugin {
    let providingMacros: [Macro.Type] = [EntryMacro.self, AnimatableValuesMacro.self, AnimatableIgnoredMacro.self]
}

public struct EntryMacro: AccessorMacro, PeerMacro {
    public static func expansion(
        of node: AttributeSyntax,
        providingAccessorsOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [AccessorDeclSyntax] {
        try SwiftUIMacrosCore.EntryMacro.expansion(of: node, providingAccessorsOf: declaration, in: context)
    }

    public static func expansion(
        of node: AttributeSyntax,
        providingPeersOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        try SwiftUIMacrosCore.EntryMacro.expansion(of: node, providingPeersOf: declaration, in: context)
    }
}

/// `@Animatable`. Named as on iOS, where the macro's type is `AnimatableValuesMacro`.
public struct AnimatableValuesMacro: ExtensionMacro, MemberMacro {
    public static func expansion(
        of node: AttributeSyntax,
        attachedTo declaration: some DeclGroupSyntax,
        providingExtensionsOf type: some TypeSyntaxProtocol,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [ExtensionDeclSyntax] {
        try SwiftUIMacrosCore.AnimatableMacro.expansion(of: node, attachedTo: declaration, providingExtensionsOf: type, conformingTo: protocols, in: context)
    }

    public static func expansion(
        of node: AttributeSyntax,
        providingMembersOf declaration: some DeclGroupSyntax,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        try SwiftUIMacrosCore.AnimatableMacro.expansion(of: node, providingMembersOf: declaration, conformingTo: protocols, in: context)
    }
}

public struct AnimatableIgnoredMacro: AccessorMacro {
    public static func expansion(
        of node: AttributeSyntax,
        providingAccessorsOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [AccessorDeclSyntax] {
        try SwiftUIMacrosCore.AnimatableIgnoredMacro.expansion(of: node, providingAccessorsOf: declaration, in: context)
    }
}

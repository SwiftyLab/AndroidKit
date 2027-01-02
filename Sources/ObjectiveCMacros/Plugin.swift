// The compiler plugin that provides ObjectiveC's macros. It runs on the build machine, not on Android.
//
// The macros are implemented in ObjectiveCMacrosCore, a plain library, so the tests can use them without
// depending on this macro target. SwiftPM builds a test target that depends on a macro target, and everything
// that test target depends on, for the build machine as well, which put AndroidKit's own `os` and `OSLog`
// modules next to swift-syntax there (swift-syntax imports `os` when it can).
//
// The compiler looks a macro up by the module its declaration names (`ObjectiveCMacros`) and the name of
// a type defined in that module, so these types forward to the implementations.
import ObjectiveCMacrosCore
import SwiftCompilerPlugin
import SwiftSyntax
import SwiftSyntaxMacros

@main
struct ObjectiveCPlugin: CompilerPlugin {
    let providingMacros: [Macro.Type] = [SelectorMacro.self, SelectorTargetMacro.self, SelectorNameMacro.self, KeyPathMacro.self]
}

public struct SelectorMacro: ExpressionMacro {
    public static func expansion(
        of node: some FreestandingMacroExpansionSyntax,
        in context: some MacroExpansionContext
    ) throws -> ExprSyntax {
        try ObjectiveCMacrosCore.SelectorMacro.expansion(of: node, in: context)
    }
}

public struct SelectorTargetMacro: MemberMacro, ExtensionMacro {
    public static func expansion(
        of node: AttributeSyntax,
        providingMembersOf declaration: some DeclGroupSyntax,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        try ObjectiveCMacrosCore.SelectorTargetMacro.expansion(
            of: node, providingMembersOf: declaration, conformingTo: protocols, in: context)
    }

    public static func expansion(
        of node: AttributeSyntax,
        attachedTo declaration: some DeclGroupSyntax,
        providingExtensionsOf type: some TypeSyntaxProtocol,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [ExtensionDeclSyntax] {
        try ObjectiveCMacrosCore.SelectorTargetMacro.expansion(
            of: node, attachedTo: declaration, providingExtensionsOf: type, conformingTo: protocols, in: context)
    }
}

public struct SelectorNameMacro: PeerMacro {
    public static func expansion(
        of node: AttributeSyntax,
        providingPeersOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        try ObjectiveCMacrosCore.SelectorNameMacro.expansion(of: node, providingPeersOf: declaration, in: context)
    }
}

public struct KeyPathMacro: ExpressionMacro {
    public static func expansion(
        of node: some FreestandingMacroExpansionSyntax,
        in context: some MacroExpansionContext
    ) throws -> ExprSyntax {
        try ObjectiveCMacrosCore.KeyPathMacro.expansion(of: node, in: context)
    }
}

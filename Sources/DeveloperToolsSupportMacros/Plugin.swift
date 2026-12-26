// The compiler plugin that provides the preview macros: `#Preview`, which UIKit, SwiftUI and WidgetKit declare, and
// SwiftUI's `@Previewable`. It runs on the build machine, not on Android.
//
// The macros are implemented in DeveloperToolsSupportMacrosCore, a plain library, so the tests can use them without
// depending on this macro target (see ObjectiveCMacros for why). The compiler looks a macro up by the module
// and type its declaration names, so these types forward to the implementations.
import DeveloperToolsSupportMacrosCore
import SwiftCompilerPlugin
import SwiftSyntax
import SwiftSyntaxMacros

@main
struct DeveloperToolsSupportPlugin: CompilerPlugin {
    let providingMacros: [Macro.Type] = [PreviewMacro.self, PreviewableMacro.self]
}

public struct PreviewMacro: DeclarationMacro {
    public static func expansion(
        of node: some FreestandingMacroExpansionSyntax,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        try DeveloperToolsSupportMacrosCore.PreviewMacro.expansion(of: node, in: context)
    }
}

public struct PreviewableMacro: PeerMacro {
    public static func expansion(
        of node: AttributeSyntax,
        providingPeersOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        try DeveloperToolsSupportMacrosCore.PreviewableMacro.expansion(of: node, providingPeersOf: declaration, in: context)
    }
}

// The compiler plugin that provides `#bundle`, which UIKitFoundationShims declares. It runs on the build machine,
// not on Android.
//
// The macro is implemented in UIKitFoundationShimsMacrosCore, a plain library, so the tests can use it without
// depending on this macro target (see ObjectiveCMacros for why). The compiler looks a macro up by the module
// and type its declaration names, so this type forwards to the implementation.
import SwiftCompilerPlugin
import SwiftSyntax
import SwiftSyntaxMacros
import UIKitFoundationShimsMacrosCore

@main
struct UIKitFoundationShimsPlugin: CompilerPlugin {
    let providingMacros: [Macro.Type] = [BundleMacro.self]
}

public struct BundleMacro: ExpressionMacro {
    public static func expansion(
        of node: some FreestandingMacroExpansionSyntax,
        in context: some MacroExpansionContext
    ) -> ExprSyntax {
        UIKitFoundationShimsMacrosCore.BundleMacro.expansion(of: node, in: context)
    }
}

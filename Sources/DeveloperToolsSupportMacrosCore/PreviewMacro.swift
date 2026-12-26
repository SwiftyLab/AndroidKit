// `#Preview` and `@Previewable`. Xcode's canvas runs previews; Android has no canvas, so a preview expands to
// nothing. Its arguments are still type-checked against the macro's declaration (UIKit's, SwiftUI's or
// WidgetKit's), but its body is never compiled into the app, so preview-only code and sample data never run.
import SwiftSyntax
import SwiftSyntaxMacros

/// Every form of `#Preview`: views, view controllers, SwiftUI views and widget timelines.
public struct PreviewMacro: DeclarationMacro {
    public static func expansion(
        of node: some FreestandingMacroExpansionSyntax,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        []
    }
}

/// `@Previewable`: marks a property wrapper declared in a preview's body. Previews expand to nothing, so it does
/// nothing.
public struct PreviewableMacro: PeerMacro {
    public static func expansion(
        of node: AttributeSyntax,
        providingPeersOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        []
    }
}

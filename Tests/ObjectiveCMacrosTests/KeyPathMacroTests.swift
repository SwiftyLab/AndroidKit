// Expansion tests for `#KeyPath`: the strings must be the ones `#keyPath` gives on iOS.
import ObjectiveCMacrosCore
import SwiftSyntaxMacros
import SwiftSyntaxMacrosTestSupport
import XCTest

final class KeyPathMacroTests: XCTestCase {
    let macros: [String: Macro.Type] = ["KeyPath": KeyPathMacro.self]

    func testPropertyNames() {
        assertMacroExpansion(#"#KeyPath(\CALayer.opacity)"#, expandedSource: #""opacity""#, macros: macros)
        assertMacroExpansion(#"#KeyPath(\UIView.layer.cornerRadius)"#, expandedSource: #""layer.cornerRadius""#, macros: macros)
        assertMacroExpansion(#"#KeyPath(\Module.Item.owner?.name)"#, expandedSource: #""owner.name""#, macros: macros)
        assertMacroExpansion(#"#KeyPath(\Item.URL)"#, expandedSource: #""URL""#, macros: macros)
        assertMacroExpansion(#"#KeyPath(\Item.`default`)"#, expandedSource: #""default""#, macros: macros)
    }

    func testRejectsWhatHasNoName() {
        assertMacroExpansion(
            #"#KeyPath(\Item.values[0])"#, expandedSource: #"#KeyPath(\Item.values[0])"#,
            diagnostics: [DiagnosticSpec(
                message: "#KeyPath can only name properties; subscripts, methods and tuple elements have no key-value coding name",
                line: 1, column: 22
            )],
            macros: macros
        )
        assertMacroExpansion(
            "#KeyPath(name)", expandedSource: "#KeyPath(name)",
            diagnostics: [DiagnosticSpec(message: #"#KeyPath needs a key path with its root type, such as \CALayer.opacity"#, line: 1, column: 1)],
            macros: macros
        )
    }
}

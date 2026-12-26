// Expansion tests for `@Entry`. The preview macros' are in DeveloperToolsSupportMacrosTests.
import SwiftSyntaxMacros
import SwiftSyntaxMacrosTestSupport
@testable import SwiftUIMacrosCore
import XCTest

final class EntryMacroTests: XCTestCase {
    let macros: [String: Macro.Type] = ["Entry": EntryMacro.self]

    func testTypedEntryWithDefault() {
        assertMacroExpansion(
            """
            extension EnvironmentValues {
                @Entry var accent: Int = 3
            }
            """,
            expandedSource: """
            extension EnvironmentValues {
                var accent: Int {
                    get {
                        self[__Key_accent.self]
                    }
                    set {
                        self[__Key_accent.self] = newValue
                    }
                }

                private struct __Key_accent: SwiftUI.EnvironmentKey {
                    static var defaultValue: Int {
                        3
                    }
                }
            }
            """,
            macros: macros
        )
    }

    func testOptionalEntryDefaultsToNil() {
        assertMacroExpansion(
            """
            extension EnvironmentValues {
                @Entry var title: String?
            }
            """,
            expandedSource: """
            extension EnvironmentValues {
                var title: String? {
                    get {
                        self[__Key_title.self]
                    }
                    set {
                        self[__Key_title.self] = newValue
                    }
                }

                private struct __Key_title: SwiftUI.EnvironmentKey {
                    static var defaultValue: String? {
                        nil
                    }
                }
            }
            """,
            macros: macros
        )
    }

    func testEntryNeedsAValueOrOptionalType() {
        assertMacroExpansion(
            """
            extension EnvironmentValues {
                @Entry var count: Int
            }
            """,
            expandedSource: """
            extension EnvironmentValues {
                var count: Int
            }
            """,
            diagnostics: [
                DiagnosticSpec(message: EntryDiagnostic.needsTypeOrValue.message, line: 2, column: 5),
                DiagnosticSpec(message: EntryDiagnostic.needsTypeOrValue.message, line: 2, column: 5),
            ],
            macros: macros
        )
    }
}

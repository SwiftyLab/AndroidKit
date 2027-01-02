// Expansion tests for `#Preview` and `@Previewable`: every form expands to nothing, wherever it's written.
import DeveloperToolsSupportMacrosCore
import SwiftSyntaxMacros
import SwiftSyntaxMacrosTestSupport
import XCTest

final class PreviewMacroTests: XCTestCase {
    let macros: [String: Macro.Type] = ["Preview": PreviewMacro.self, "Previewable": PreviewableMacro.self]

    func testViewPreviewExpandsToNothing() {
        assertMacroExpansion(
            """
            #Preview {
                Text("Hi")
            }
            """,
            expandedSource: "",
            macros: macros
        )
    }

    func testNamedPreviewWithTraitsExpandsToNothing() {
        assertMacroExpansion(
            """
            #Preview("Card", traits: .sizeThatFitsLayout, .landscapeLeft) {
                let view = CardView(frame: .zero)
                view.title = "Title"
                return view
            }
            """,
            expandedSource: "",
            macros: macros
        )
    }

    func testWidgetPreviewExpandsToNothing() {
        assertMacroExpansion(
            """
            #Preview(Kind.small.title, as: .systemSmall) {
                SampleWidget()
            } timeline: {
                SampleEntry(date: .now)
                SampleEntry(date: .distantFuture)
            }
            """,
            expandedSource: "",
            macros: macros
        )
    }

    func testPreviewInATypeExpandsToNothing() {
        assertMacroExpansion(
            """
            enum Previews {
                #Preview {
                    UINavigationController(rootViewController: UIViewController())
                }
            }
            """,
            expandedSource: """
            enum Previews {
            }
            """,
            macros: macros
        )
    }

    func testPreviewableAddsNothing() {
        assertMacroExpansion(
            """
            @Previewable @State var count = 0
            """,
            expandedSource: """
            @State var count = 0
            """,
            macros: macros
        )
    }
}

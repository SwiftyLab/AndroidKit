// Expansion tests for `@Animatable` and `@AnimatableIgnored`.
import SwiftSyntaxMacros
import SwiftSyntaxMacroExpansion
import SwiftSyntaxMacrosTestSupport
@testable import SwiftUIMacrosCore
import XCTest

final class AnimatableMacroTests: XCTestCase {
    /// The macros, with `Animatable` as the conformance the type doesn't have yet.
    let macros: [String: MacroSpec] = [
        "Animatable": MacroSpec(type: AnimatableMacro.self, conformances: ["Animatable"]),
        "AnimatableIgnored": MacroSpec(type: AnimatableIgnoredMacro.self),
    ]

    func testPropertiesNestInPairsAndIgnoredOnesAreLeftOut() {
        assertMacroExpansion(
            """
            @Animatable
            struct Ring {
                var radius: CGFloat
                var width = 2.0
                var phase: Double = 0
                @AnimatableIgnored var name: String
                let fixed: CGFloat
                static var shared: CGFloat = 0
                var area: CGFloat { radius * radius }
                var observed: CGFloat = 1 {
                    didSet {}
                }
            }
            """,
            expandedSource: """
            struct Ring {
                var radius: CGFloat
                var width = 2.0
                var phase: Double = 0
                var name: String
                let fixed: CGFloat
                static var shared: CGFloat = 0
                var area: CGFloat { radius * radius }
                var observed: CGFloat = 1 {
                    didSet {}
                }

                nonisolated var animatableData: SwiftUI.AnimatablePair<CGFloat, SwiftUI.AnimatablePair<Double, SwiftUI.AnimatablePair<Double, CGFloat>>> {
                    get {
                        SwiftUI.AnimatablePair(self.radius, SwiftUI.AnimatablePair(self.width, SwiftUI.AnimatablePair(self.phase, self.observed)))
                    }
                    set {
                        self.radius = newValue.first
                        self.width = newValue.second.first
                        self.phase = newValue.second.second.first
                        self.observed = newValue.second.second.second
                    }
                }
            }

            extension Ring: SwiftUI.Animatable {
            }
            """,
            macroSpecs: macros
        )
    }

    func testAlreadyAnimatableTypeGetsNoExtension() {
        let spec = MacroSpec(type: AnimatableMacro.self, conformances: [])
        assertMacroExpansion(
            """
            @Animatable
            public struct Disc: Shape {
                public var scale: CGFloat
            }
            """,
            expandedSource: """
            public struct Disc: Shape {
                public var scale: CGFloat

                public nonisolated var animatableData: CGFloat {
                    get {
                        self.scale
                    }
                    set {
                        self.scale = newValue
                    }
                }
            }
            """,
            macroSpecs: ["Animatable": spec]
        )
    }

    func testNoPropertiesMakeEmptyDataAndUntypedOnesWarn() {
        assertMacroExpansion(
            """
            @Animatable
            struct Still {
                var label = "x"
            }
            """,
            expandedSource: """
            struct Still {
                var label = "x"

                nonisolated var animatableData: SwiftUI.EmptyAnimatableData {
                    get {
                        SwiftUI.EmptyAnimatableData()
                    }
                    set {
                    }
                }
            }

            extension Still: SwiftUI.Animatable {
            }
            """,
            diagnostics: [
                DiagnosticSpec(message: AnimatableDiagnostic.needsType.message, line: 3, column: 9, severity: .warning)
            ],
            macroSpecs: macros
        )
    }

    func testAnimatableOnAnEnumIsAnError() {
        assertMacroExpansion(
            """
            @Animatable
            enum Mode {}
            """,
            expandedSource: """
            enum Mode {}
            """,
            diagnostics: [DiagnosticSpec(message: AnimatableDiagnostic.notAStructOrClass.message, line: 1, column: 1)],
            macroSpecs: macros
        )
    }
}

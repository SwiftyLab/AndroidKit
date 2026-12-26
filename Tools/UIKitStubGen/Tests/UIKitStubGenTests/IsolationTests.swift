import Testing
@testable import UIKitStubGen

/// UIKit's main-actor isolation is emitted as pre-concurrency, as iOS apps see it through Objective-C.
struct IsolationTests {
    @Test func leadingMainActorIsMarkedPreconcurrency() {
        #expect(Declaration.markingPreconcurrency("@MainActor class Panel") == "@preconcurrency @MainActor class Panel")
        #expect(Declaration.markingPreconcurrency("@MainActor protocol PanelDelegate") == "@preconcurrency @MainActor protocol PanelDelegate")
        #expect(Declaration.markingPreconcurrency("@available(iOS 17.0, *) @MainActor func shine()")
            == "@available(iOS 17.0, *) @preconcurrency @MainActor func shine()")
        #expect(Declaration.markingPreconcurrency("@MainActor") == "@preconcurrency @MainActor")
    }

    @Test func otherDeclarationsAreLeftAlone() {
        #expect(Declaration.markingPreconcurrency("class Panel") == "class Panel")
        #expect(Declaration.markingPreconcurrency("nonisolated func shine()") == "nonisolated func shine()")
        // A closure type's isolation is part of the type, not an attribute of the declaration.
        #expect(Declaration.markingPreconcurrency("func run(_ body: @escaping @MainActor () -> Void)")
            == "func run(_ body: @escaping @MainActor () -> Void)")
        #expect(Declaration.markingPreconcurrency("@MainActorish func shine()") == "@MainActorish func shine()")
    }
}

import Testing
@testable import UIKit

/// The parent of every suite that uses UIKit's process-wide state, so only one of their tests runs at a time.
///
/// As in an app, there's one main thread, one `UIApplication`, one `Platforms.current`, one first responder, and
/// one list of open menus and active drags. The main actor alone doesn't keep tests apart: another test can run
/// wherever one awaits, and between a suite's `init` and its test. `.serialized` on a suite only orders that
/// suite's own tests, so the suites go in this one, which applies it to all of them:
///
///     extension SharedStateTests {
///     @MainActor @Suite struct MyTests {
///         @Test func works() {}
///     }
///     }
///
/// Suites that only use values and thread-safe API (the other test targets, `FontListCacheTests`) stay outside
/// and run at the same time as these.
@Suite(.serialized, .iOSTheme) enum SharedStateTests {}

/// Starts each test with the iOS theme, whose sizes and colors most suites expect. The theme suites choose their own.
struct IOSThemeTrait: SuiteTrait, TestTrait, TestScoping {
    var isRecursive: Bool { true }

    func provideScope(for test: Test, testCase: Test.Case?, performing function: @Sendable () async throws -> Void) async throws {
        if testCase != nil { await MainActor.run { UITheme.current = .iOS } }
        try await function()
    }
}

extension Trait where Self == IOSThemeTrait {
    static var iOSTheme: Self { Self() }
}

import Testing
import UIKitPlatform

/// Runs each test alone among those that use UIKit's process-wide state (the app's windows, the platform, fonts,
/// accessibility), in any target: every test target runs in one process, and UIKitTests' `SharedStateTests` and
/// SwiftUITests change that state and await while holding `_SharedStateLock`.
struct SharedStateTrait: SuiteTrait, TestTrait, TestScoping {
    var isRecursive: Bool { true }

    func provideScope(for test: Test, testCase: Test.Case?, performing function: @Sendable () async throws -> Void) async throws {
        guard testCase != nil else { return try await function() }
        try await _SharedStateLock.run(function)
    }
}

extension Trait where Self == SharedStateTrait {
    static var sharedState: Self { Self() }
}

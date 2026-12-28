import Testing
import UIKitPlatform

/// Geocoding in MapKit and CoreLocation share the same platform service override.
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

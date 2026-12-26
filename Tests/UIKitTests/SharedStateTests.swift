import Foundation
import Testing
import UIKitPlatform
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
/// `.serialized` doesn't reach past this target, yet every test target runs in the same process. So each test here
/// also holds `_SharedStateLock`, which other targets that drive UIKit (SwiftUITests) take too: while a test here
/// awaits with a platform, a font scale or a theme of its own installed, their tests wait rather than see it.
///
/// Suites that only use values and thread-safe API (most other test targets, `FontListCacheTests`) stay outside
/// and run at the same time as these.
@Suite(.serialized, .sharedState) enum SharedStateTests {}

/// Runs each test alone among those that use UIKit's process-wide state, in any target, and starts it with the iOS
/// theme, whose sizes and colors most suites expect. The theme suites choose their own.
struct SharedStateTrait: SuiteTrait, TestTrait, TestScoping {
    var isRecursive: Bool { true }

    func provideScope(for test: Test, testCase: Test.Case?, performing function: @Sendable () async throws -> Void) async throws {
        guard testCase != nil else { return try await function() }
        try await _SharedStateLock.run {
            await MainActor.run { UITheme.current = .iOSCompatible }
            try await function()
        }
    }
}

extension Trait where Self == SharedStateTrait {
    static var sharedState: Self { Self() }
}

/// The lock itself: outside `SharedStateTests`, since its tests take it themselves.
@Suite struct SharedStateLockTests {
    final class Log: @unchecked Sendable {
        private let lock = NSLock()
        private var inside = 0
        private(set) var overlapped = false
        private(set) var order: [Int] = []

        func enter(_ i: Int) { lock.withLock { inside += 1; overlapped = overlapped || inside > 1; order.append(i) } }
        func leave() { lock.withLock { inside -= 1 } }
        var entries: [Int] { lock.withLock { order } }
        var sawOverlap: Bool { lock.withLock { overlapped } }
    }

    @Test func bodiesNeverOverlapEvenWhileTheyAwait() async {
        let log = Log()
        await withTaskGroup(of: Void.self) { group in
            for i in 0..<8 {
                group.addTask {
                    await _SharedStateLock.run {
                        log.enter(i)
                        try? await Task.sleep(nanoseconds: 2_000_000)
                        await Task.yield()
                        log.leave()
                    }
                }
            }
        }
        #expect(!log.sawOverlap)
        #expect(log.entries.sorted() == Array(0..<8))
    }

    @Test func aThrowingBodyLetsTheNextOneIn() async {
        struct Failure: Error {}
        await #expect(throws: Failure.self) { try await _SharedStateLock.run { throw Failure() } }
        let log = Log()
        await _SharedStateLock.run { log.enter(1); log.leave() }
        #expect(log.entries == [1])
    }

    @Test func isHeldOnlyInTheTaskThatTookIt() async {
        #expect(!_SharedStateLock.isHeld)
        await _SharedStateLock.run {
            #expect(_SharedStateLock.isHeld)
            // A task that didn't take it (as another target's test wouldn't) doesn't see it held.
            #expect(await Task.detached { _SharedStateLock.isHeld }.value == false)
        }
        #expect(!_SharedStateLock.isHeld)
    }
}

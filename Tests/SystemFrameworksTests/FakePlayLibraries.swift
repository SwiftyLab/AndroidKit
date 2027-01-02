import Foundation
import UIKitPlatform

/// Google's Play libraries as a test sets them: which bridges are in the APK, each operation's answer, the calls
/// made, and events the test sends.
final class FakePlayLibraries: PlayLibraryService, @unchecked Sendable {
    struct Call: Equatable {
        let bridge: String
        let operation: String
        let arguments: [String: PlayJSON]
    }

    private let lock = NSLock()
    private var available: Set<String>
    private var answers: [String: (([String: PlayJSON]) -> PlayLibraryOutcome)] = [:]
    private var _calls: [Call] = []
    private var observers: [String: [@Sendable ([String: PlayJSON]) -> Void]] = [:]

    init(available: Set<String>) { self.available = available }

    var calls: [Call] { lock.withLock { _calls } }

    /// What `bridge.operation` answers; without one, `.unavailable`.
    func answer(_ bridge: String, _ operation: String, _ outcome: @escaping ([String: PlayJSON]) -> PlayLibraryOutcome) {
        lock.withLock { answers[bridge + "." + operation] = outcome }
    }

    func answer(_ bridge: String, _ operation: String, with outcome: PlayLibraryOutcome) {
        answer(bridge, operation) { _ in outcome }
    }

    /// Reports an event, as a bridge does without a call.
    func send(_ bridge: String, _ fields: [String: PlayJSON]) {
        for observer in lock.withLock({ observers[bridge] ?? [] }) { observer(fields) }
    }

    func isAvailable(_ bridge: String) -> Bool { lock.withLock { available.contains(bridge) } }

    func call(_ bridge: String, _ operation: String, arguments: [String: PlayJSON],
              completion: @escaping @Sendable (PlayLibraryOutcome) -> Void) {
        let answer = lock.withLock { () -> (([String: PlayJSON]) -> PlayLibraryOutcome)? in
            _calls.append(Call(bridge: bridge, operation: operation, arguments: arguments))
            return answers[bridge + "." + operation]
        }
        completion(answer?(arguments) ?? .unavailable("no answer for \(bridge).\(operation)"))
    }

    func observe(_ bridge: String, _ handler: @escaping @Sendable ([String: PlayJSON]) -> Void) {
        lock.withLock { observers[bridge, default: []].append(handler) }
    }
}

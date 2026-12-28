import Foundation
@testable import Intents
import Testing

// Pin the original resolver signatures. The newer overloads differ only by their result subclasses.
private protocol TaskResolvers {
    func resolveTargetTaskList(for intent: INAddTasksIntent) async -> INTaskListResolutionResult
    func resolveTemporalEventTrigger(for intent: INAddTasksIntent) async -> INTemporalEventTriggerResolutionResult
    func resolveTemporalEventTrigger(for intent: INSetTaskAttributeIntent) async -> INTemporalEventTriggerResolutionResult
}

private final class TaskHandler: NSObject, INAddTasksIntentHandling, INSetTaskAttributeIntentHandling, TaskResolvers {
    func handle(intent: INAddTasksIntent, completion: @escaping @Sendable (INAddTasksIntentResponse) -> Void) {
        completion(INAddTasksIntentResponse(code: .success, userActivity: nil))
    }

    func handle(intent: INSetTaskAttributeIntent, completion: @escaping @Sendable (INSetTaskAttributeIntentResponse) -> Void) {
        completion(INSetTaskAttributeIntentResponse(code: .success, userActivity: nil))
    }
}

@Suite struct TaskResolutionJourneyTests {
    @Test func remindersWithoutSchedulesSkipBothOptionalResolutionSteps() async {
        let handler = TaskHandler()
        let resolvers: any TaskResolvers = handler
        let create = INAddTasksIntent()
        let edit = INSetTaskAttributeIntent()
        #expect(await resolvers.resolveTargetTaskList(for: create).outcome == .notRequired)
        #expect(await resolvers.resolveTemporalEventTrigger(for: create).outcome == .notRequired)
        #expect(await resolvers.resolveTemporalEventTrigger(for: edit).outcome == .notRequired)
        #expect(await handler.handle(intent: create).code == .success)
        #expect(await handler.handle(intent: edit).code == .success)
    }
}

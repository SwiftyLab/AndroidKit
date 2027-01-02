import CoreLocation
import Foundation
@testable import Intents
import Testing

@Suite struct NotebookWorkflowJourneyTests {
    @available(*, deprecated)
    private final class Planner: NSObject, INAddTasksIntentHandling, INSetTaskAttributeIntentHandling {
        func handle(intent: INAddTasksIntent, completion: @escaping @Sendable (INAddTasksIntentResponse) -> Void) {
            completion(INAddTasksIntentResponse(code: .success, userActivity: nil))
        }

        func handle(intent: INSetTaskAttributeIntent, completion: @escaping @Sendable (INSetTaskAttributeIntentResponse) -> Void) {
            completion(INSetTaskAttributeIntentResponse(code: .success, userActivity: nil))
        }
    }

    @available(*, deprecated)
    @Test func recurringRemindersRetainListTriggerAndTaskAcrossSearch() async throws {
        let title = INSpeakableString(spokenPhrase: "Check inventory")
        let create = INCreateTaskListIntent(title: INSpeakableString(spokenPhrase: "Opening"), taskTitles: [title], groupName: nil)
        let rule = INRecurrenceRule(interval: 1, frequency: .weekly, weeklyRecurrenceDays: [.monday])
        let same = INRecurrenceRule(interval: 1, frequency: .weekly, weeklyRecurrenceDays: [.monday])
        #expect(rule.isEqual(same) && rule.hash == same.hash)
        let date = DateComponents(hour: 8)
        let schedule = INDateComponentsRange(start: date, end: nil, recurrenceRule: rule)
        let when = INTemporalEventTrigger(dateComponentsRange: schedule)
        let location = CLPlacemark(location: nil, name: "Workshop")
        let whereTo = INSpatialEventTrigger(placemark: location, event: .arrive)
        let task = INTask(title: title, status: .notCompleted, taskType: .completable, spatialEventTrigger: whereTo,
                          temporalEventTrigger: when, createdDateComponents: nil, modifiedDateComponents: date, identifier: "task-1")
        let list = INTaskList(title: try #require(create.title), tasks: [task], groupName: nil,
                              createdDateComponents: nil, modifiedDateComponents: date, identifier: "list-1")
        #expect(Set([when, INTemporalEventTrigger()]).count == 2)
        #expect(Set([whereTo, INSpatialEventTrigger()]).count == 2)
        #expect(Set([task, INTask()]).count == 2 && Set([list, INTaskList()]).count == 2)
        let request = INAddTasksIntent(targetTaskList: list, taskTitles: create.taskTitles, spatialEventTrigger: whereTo,
                                       temporalEventTrigger: when)
        let update = INSetTaskAttributeIntent(targetTask: task, status: .completed, spatialEventTrigger: nil,
                                              temporalEventTrigger: request.temporalEventTrigger)
        #expect(update.targetTask === task && update.temporalEventTrigger === when)
        #expect(request.taskTitles?.first?.spokenPhrase == title.spokenPhrase && request.targetTaskList?.modifiedDateComponents == date)
        let handler = Planner()
        #expect(await handler.handle(intent: request).code == .success)
        #expect(await handler.handle(intent: update).code == .success)
        let listChoices = INTaskListResolutionResult.disambiguation(with: [INTaskList(), list])
        let resolved = INTaskListResolutionResult.confirmationRequired(with: listChoices.values.last as? INTaskList)
        let deletion = INDeleteTasksTaskListResolutionResult(taskListResolutionResult: resolved)
        #expect(deletion.outcome == .confirmationRequired && deletion.values.first as? INTaskList === list)
        let triggerChoices = INTemporalEventTriggerResolutionResult.disambiguation(with: [when, INTemporalEventTrigger()])
        let confirm = INTemporalEventTriggerResolutionResult.confirmationRequired(with: triggerChoices.values.first as? INTemporalEventTrigger)
        let prompt = INAddTasksTemporalEventTriggerResolutionResult(temporalEventTriggerResolutionResult: confirm)
        #expect(prompt.outcome == .confirmationRequired && prompt.values.first as? INTemporalEventTrigger === when)
        let accepted = INSetTaskAttributeTemporalEventTriggerResolutionResult(temporalEventTriggerResolutionResult: .success(with: when))
        #expect(accepted.outcome == .success && accepted.values.first as? INTemporalEventTrigger === when)
        let taskChoices = INTaskResolutionResult.disambiguation(with: [task, INTask()])
        let selectedTask = INTaskResolutionResult.confirmationRequired(with: taskChoices.values.first as? INTask)
        #expect(selectedTask.values.first as? INTask === task)
        #expect(INSetTaskAttributeTemporalEventTriggerResolutionResult.unsupported(forReason: .invalidRecurrence).reason == 2)
        #expect(INSnoozeTasksTaskResolutionResult.unsupported(forReason: .noTasksFound).reason == 1)
        #expect(INDeleteTasksTaskListResolutionResult.unsupported(forReason: .noTaskListFound).reason == 1)
        let first = INSearchForNotebookItemsIntent(title: title, content: nil, itemType: .task, status: .notCompleted,
            location: location, locationSearchType: .byLocationTrigger, dateTime: schedule, dateSearchType: .byDueDate)
        let targeted = INSearchForNotebookItemsIntent(title: first.title, content: nil, itemType: .task, status: first.status,
            location: first.location, locationSearchType: first.locationSearchType, dateTime: schedule, dateSearchType: .byDueDate,
            notebookItemIdentifier: task.identifier)
        let scheduled: INTemporalEventTriggerTypeOptions = [.scheduledNonRecurring, .scheduledRecurring]
        let selection = INTemporalEventTriggerTypeOptionsResolutionResult.confirmationRequired(with: scheduled)
        let filters = try #require(selection.values.first as? INTemporalEventTriggerTypeOptions)
        let success = INTemporalEventTriggerTypeOptionsResolutionResult.success(with: filters)
        #expect(success.outcome == .success && filters.rawValue == 6)
        let query = INSearchForNotebookItemsIntent(title: targeted.title, content: nil, itemType: .task, status: targeted.status,
            location: targeted.location, locationSearchType: targeted.locationSearchType, dateTime: schedule, dateSearchType: .byDueDate,
            temporalEventTriggerTypes: filters, taskPriority: .flagged, notebookItemIdentifier: targeted.notebookItemIdentifier)
        #expect(query.title == title && query.status == .notCompleted && query.location == location)
        #expect(query.locationSearchType == .byLocationTrigger && query.temporalEventTriggerTypes == scheduled && query.taskPriority == .flagged)
        let result = INSearchForNotebookItemsIntentResponse(code: .success, userActivity: nil)
        result.taskLists = [list]
        result.tasks = [task]
        #expect(result.taskLists?.first?.tasks == result.tasks && result.tasks?.first?.identifier == query.notebookItemIdentifier)
    }

    @available(*, deprecated)
    @Test func imageAndTextNoteSurviveConfirmation() throws {
        let image = INImage(named: "floor-plan")
        let drawing = INImageNoteContent(image: image)
        #expect(drawing.image == image && INImageNoteContent().image == nil && INTextNoteContent().text == nil)
        let note = INNote(title: INSpeakableString(spokenPhrase: "Seating"), contents: [INTextNoteContent(text: "Window"), drawing],
                          groupName: nil, createdDateComponents: nil, modifiedDateComponents: nil, identifier: "note-1")
        let categories = INNotebookItemTypeResolutionResult.disambiguation(with: [.taskList, .note])
        #expect(categories.values as? [INNotebookItemType] == [.taskList, .note])
        #expect(!note.isEqual(INNote()) && Set([note, INNote()]).count == 2)
        let prompt = INNoteResolutionResult.confirmationRequired(with: note)
        let candidate = try #require(prompt.values.first as? INNote)
        let selected = INNoteResolutionResult.success(with: candidate)
        let restored = try #require(selected.values.first as? INNote)
        #expect((restored.contents.last as? INImageNoteContent)?.image == image)
    }
}

import EventKit
import Foundation
@testable import Intents
import Testing

@Suite struct ShortcutServiceEdgeTests {
    @available(*, deprecated)
    @Test func resolvingAnInheritedParameterDistinguishesMissingDataFromOtherIntentTypes() throws {
        let task = INResumeWorkoutIntent(workoutName: nil)
        let conversation = INInteraction(intent: task, response: nil)
        let phrase = INParameter(for: INIntent.self, keyPath: "suggestedInvocationPhrase")
        #expect(conversation.parameterValue(for: phrase) == nil)
        task.suggestedInvocationPhrase = "Keep walking"
        #expect(conversation.parameterValue(for: phrase) as? String == "Keep walking")
        let wrong = INParameter(for: INPauseWorkoutIntent.self, keyPath: "suggestedInvocationPhrase")
        #expect(conversation.parameterValue(for: wrong) == nil)
        let first = try #require(INShortcut(intent: task))
        let second = try #require(INShortcut(intent: INPauseWorkoutIntent(workoutName: nil)))
        #expect(first != second)
        let activity = NSUserActivity(activityType: "org.example.walk")
        #expect(activity.shortcutAvailability.isEmpty)
        activity.shortcutAvailability = .sleepYogaAndStretching
        let restored = INShortcut._unconditionallyBridgeFromObjectiveC(INShortcut(userActivity: activity)._bridgeToObjectiveC())
        #expect(restored.userActivity?.shortcutAvailability == .sleepYogaAndStretching)
    }

    @available(*, deprecated)
    @Test func missingTaskListAndUnspecifiedRepeatDaysRemainUnresolved() throws {
        let result = INAddTasksTargetTaskListResolutionResult.confirmationRequired(with: nil, forReason: .listShouldBeCreated)
        #expect(result.outcome == .confirmationRequired && result.values.isEmpty)
        let weekly = EKRecurrenceRule(recurrenceWith: .weekly, interval: 3, daysOfTheWeek: nil, daysOfTheMonth: nil,
            monthsOfTheYear: nil, weeksOfTheYear: nil, daysOfTheYear: nil, setPositions: nil, end: nil)
        let range = INDateComponentsRange(ekRecurrenceRule: weekly)
        let roundTrip = try #require(range.ekRecurrenceRule())
        #expect(roundTrip.frequency == .weekly && roundTrip.interval == 3)
        #expect(roundTrip.daysOfTheWeek == nil)
        let guest = INRestaurantGuest(nameComponents: nil, phoneNumber: "5550100", emailAddress: nil)
        #expect(guest.displayName == "5550100")
        guest.phoneNumber = nil
        #expect(guest.displayName.isEmpty)
    }

    @Test func fileBackedIntentDataTracksTheLifetimeOfTheAttachment() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let input = INFile(fileURL: url, filename: nil, typeIdentifier: "public.data")
        #expect(input.data.isEmpty)
        try Data([2, 5, 9]).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let copy = INFile(data: input.data, filename: input.filename, typeIdentifier: input.typeIdentifier)
        try FileManager.default.removeItem(at: url)
        #expect(input.data.isEmpty)
        #expect(copy.data == Data([2, 5, 9]))
    }
}

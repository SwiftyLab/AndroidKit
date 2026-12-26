// SiriKit's other domains on Android: messages, calls, payments, rides, workouts, media, lists and notes, written as
// an iOS extension writes them. The intents and values keep what they're made with, resolution results say what
// was decided, and a handler's defaults and `async` forms behave as on iOS.

import CoreLocation
import Foundation
@testable import Intents
import Testing

/// A messaging handler that implements only the required method, as many iOS extensions do.
final class SampleMessageHandler: NSObject, INSendMessageIntentHandling {
    func handle(intent: INSendMessageIntent, completion: @escaping @Sendable (INSendMessageIntentResponse) -> Void) {
        let response = INSendMessageIntentResponse(code: intent.content == nil ? .failure : .success, userActivity: nil)
        response.sentMessages = [
            INMessage(
                identifier: "m-1", content: intent.content, dateSent: nil, sender: intent.sender,
                recipients: intent.recipients
            )
        ]
        completion(response)
    }

    func resolveRecipients(
        for intent: INSendMessageIntent, with completion: @escaping @Sendable ([INSendMessageRecipientResolutionResult]) -> Void
    ) {
        let recipients = intent.recipients ?? []
        completion(recipients.isEmpty ? [.needsValue()] : recipients.map { .success(with: $0) })
    }
}

/// A workouts handler that implements the `async` forms only.
final class SampleWorkoutHandler: NSObject, INStartWorkoutIntentHandling {
    func handle(intent: INStartWorkoutIntent, completion: @escaping @Sendable (INStartWorkoutIntentResponse) -> Void) {
        completion(INStartWorkoutIntentResponse(code: .continueInApp, userActivity: nil))
    }

    func resolveWorkoutName(for intent: INStartWorkoutIntent) async -> INSpeakableStringResolutionResult {
        guard let name = intent.workoutName else { return .needsValue() }
        return .success(with: name)
    }
}

@Suite struct DomainTests {
    private func person(_ given: String, email: String) -> INPerson {
        var name = PersonNameComponents()
        name.givenName = given
        return INPerson(
            personHandle: INPersonHandle(value: email, type: .emailAddress), nameComponents: name, displayName: nil,
            image: nil, contactIdentifier: nil, customIdentifier: "id-\(given)"
        )
    }

    @Test func messageIntentKeepsItsFields() {
        let intent = INSendMessageIntent(
            recipients: [person("Sam", email: "sam@example.com")], outgoingMessageType: .outgoingMessageText,
            content: "Running late", speakableGroupName: INSpeakableString(spokenPhrase: "Team"),
            conversationIdentifier: "c-1", serviceName: "chat", sender: person("Alex", email: "alex@example.com"),
            attachments: nil
        )
        #expect(intent.content == "Running late")
        #expect(intent.recipients?.first?.displayName == "Sam")
        #expect(intent.speakableGroupName?.spokenPhrase == "Team")
        #expect(intent.outgoingMessageType == .outgoingMessageText)
        #expect(intent.identifier != nil)
        // A bare intent made with init() has its fields empty, as on iOS.
        let empty = INSendMessageIntent()
        #expect(empty.recipients == nil && empty.outgoingMessageType == .unknown)
    }

    @Test func handlersRunTheirRequiredAndDefaultForms() async {
        let handler = SampleMessageHandler()
        let intent = INSendMessageIntent(
            recipients: [person("Sam", email: "sam@example.com")], outgoingMessageType: .outgoingMessageText,
            content: "Hi", speakableGroupName: nil, conversationIdentifier: nil, serviceName: nil, sender: nil,
            attachments: nil
        )
        let response = await handler.handle(intent: intent)
        #expect(response.code == .success)
        #expect(response.sentMessages?.first?.content == "Hi")
        // Not implemented: confirm answers ready, the resolve methods say the parameter isn't needed.
        #expect(await handler.confirm(intent: intent).code == .ready)
        let content = await handler.resolveContent(for: intent)
        #expect(content.outcome == .notRequired)
        let recipients = await handler.resolveRecipients(for: intent)
        #expect(recipients.count == 1)
        #expect(recipients.first?.outcome == .success)
        #expect((recipients.first?.values.first as? INPerson)?.displayName == "Sam")
    }

    @Test func asyncOnlyImplementationsAreCalledThroughTheProtocol() async {
        let handler: any INStartWorkoutIntentHandling = SampleWorkoutHandler()
        let intent = INStartWorkoutIntent(
            workoutName: INSpeakableString(spokenPhrase: "Run"), goalValue: 5, workoutGoalUnitType: .mile,
            workoutLocationType: .outdoor, isOpenEnded: false
        )
        let name = await handler.resolveWorkoutName(for: intent)
        #expect(name.outcome == .success)
        #expect((name.values.first as? INSpeakableString)?.spokenPhrase == "Run")
        #expect(await handler.handle(intent: intent).code == .continueInApp)
        #expect(intent.goalValue == 5)
        #expect(intent.workoutGoalUnitType == .mile)
    }

    @Test func resolutionResultsCarryReasonsAndValues() {
        let unsupported = INSendMessageRecipientResolutionResult.unsupported(forReason: .noAccount)
        #expect(unsupported.outcome == .unsupported)
        #expect(unsupported.reason == INSendMessageRecipientUnsupportedReason.noAccount.rawValue)
        let confirm = INDoubleResolutionResult.confirmationRequired(with: 1.5)
        #expect(confirm.outcome == .confirmationRequired)
        #expect(confirm.values.first as? Double == 1.5)
        let none = INDoubleResolutionResult.confirmationRequired(with: nil)
        #expect(none.values.isEmpty)
        let base = INPersonResolutionResult.disambiguation(with: [person("A", email: "a@x"), person("B", email: "b@x")])
        let converted = INSendMessageRecipientResolutionResult(personResolutionResult: base)
        #expect(converted.outcome == .disambiguation)
        #expect(converted.values.count == 2)
        let items = INMediaItemResolutionResult.successes(with: [
            INMediaItem(identifier: "1", title: "One", type: .song, artwork: nil),
            INMediaItem(identifier: "2", title: "Two", type: .song, artwork: nil),
        ])
        #expect(items.map(\.outcome) == [.success, .success])
    }

    @Test func enumsAndConstantsHaveTheirSystemValues() {
        #expect(INSendMessageIntentResponseCode.failureMessageServiceNotAvailable.rawValue == 6)
        #expect(INCallCapabilityOptions.videoCall.rawValue == 2)
        #expect(INSendMessageIntentIdentifier == "INSendMessageIntent")
        #expect(INIntentErrorDomain == "IntentsErrorDomain")
        #expect(INWorkoutNameIdentifier.run.rawValue == "com.apple.intents.WorkoutNameIdentifier.Run")
        #expect(INPersonHandleLabel.home.rawValue == "com.apple.intents.PersonHandleLabel.Home")
        #expect(INCallDestinationType.normalDestination == .normal)
        #expect(INCar.ChargingConnectorType.ccs2.rawValue.hasSuffix("CCS2"))
    }

    @Test func paymentsValuesCompareByValue() {
        let five = INCurrencyAmount(amount: NSDecimalNumber(string: "5"), currencyCode: "USD")
        let alsoFive = INCurrencyAmount(amount: NSDecimalNumber(string: "5"), currencyCode: "USD")
        #expect(five == alsoFive)
        #expect(Set([five, alsoFive]).count == 1)
        let range = INPriceRange(firstPrice: NSDecimalNumber(string: "30"), secondPrice: NSDecimalNumber(string: "10"), currencyCode: "USD")
        #expect(range.minimumPrice == NSDecimalNumber(string: "10"))
        #expect(range.maximumPrice == NSDecimalNumber(string: "30"))
        let account = INPaymentAccount(
            nickname: INSpeakableString(spokenPhrase: "Everyday"), number: "1234", accountType: .checking,
            organizationName: nil, balance: nil, secondaryBalance: nil
        )
        #expect(account.accountType == .checking)
        #expect(account.nickname?.spokenPhrase == "Everyday")
        #expect(INPaymentMethod.applePay().type == .applePay)
    }

    @Test func ridesReportTheirStatus() {
        let settled = INRideCompletionStatus.completed(settled: INCurrencyAmount(amount: 12, currencyCode: "EUR"))
        #expect(settled.isCompleted && !settled.isOutstanding)
        #expect(settled.paymentAmount?.currencyCode == "EUR")
        let owed = INRideCompletionStatus.completed(outstanding: INCurrencyAmount(amount: 3, currencyCode: "EUR"))
        #expect(owed.isOutstanding)
        #expect(INRideCompletionStatus.canceledMissedPickup().isMissedPickup)
        let driver = INRideDriver(phoneNumber: "555 0100", nameComponents: nil, displayName: "Jo", image: nil, rating: "4.9")
        #expect(driver.phoneNumber == "555 0100")
        #expect(driver.personHandle?.type == .phoneNumber)
        #expect(driver.spokenPhrase == "Jo")
        let status = INRideStatus()
        status.phase = .approachingPickup
        status.driver = driver
        status.completionStatus = settled
        #expect(status.phase == .approachingPickup)
        #expect(status.driver?.rating == "4.9")
    }

    @Test func listsAndNotesKeepTheirContent() {
        let task = INTask(
            title: INSpeakableString(spokenPhrase: "Buy milk"), status: .notCompleted, taskType: .completable,
            spatialEventTrigger: nil, temporalEventTrigger: nil, createdDateComponents: nil, modifiedDateComponents: nil,
            identifier: "t-1"
        )
        let list = INTaskList(
            title: INSpeakableString(spokenPhrase: "Groceries"), tasks: [task], groupName: nil,
            createdDateComponents: nil, modifiedDateComponents: nil, identifier: "l-1"
        )
        #expect(list.tasks.first?.title.spokenPhrase == "Buy milk")
        #expect(list.tasks.first?.status == .notCompleted)
        let rule = INRecurrenceRule(interval: 2, frequency: .weekly, weeklyRecurrenceDays: [.monday, .friday])
        let range = INDateComponentsRange(start: DateComponents(hour: 9), end: nil, recurrenceRule: rule)
        #expect(range.recurrenceRule?.weeklyRecurrenceDays.contains(.friday) == true)
        let note = INNote(
            title: INSpeakableString(spokenPhrase: "Ideas"), contents: [INTextNoteContent(text: "First")],
            groupName: nil, createdDateComponents: nil, modifiedDateComponents: nil, identifier: "n-1"
        )
        #expect((note.contents.first as? INTextNoteContent)?.text == "First")
    }

    @Test func shortcutsWrapIntentsAndActivities() {
        #expect(INShortcut(intent: INIntent()) == nil)
        let intent = INStartCallIntent(
            callRecordFilter: nil, callRecordToCallBack: nil, audioRoute: .speakerphoneAudioRoute, destinationType: .normal,
            contacts: nil, callCapability: .audioCall
        )
        let shortcut = INShortcut(intent: intent)
        #expect(shortcut?.intent === intent)
        #expect(shortcut?.userActivity == nil)
        let activity = NSUserActivity(activityType: "example.open")
        activity.suggestedInvocationPhrase = "Open it"
        activity.shortcutAvailability = [.sleepMusic]
        #expect(activity.suggestedInvocationPhrase == "Open it")
        #expect(activity.shortcutAvailability == [.sleepMusic])
        let fromActivity = INShortcut(userActivity: activity)
        #expect(fromActivity == INShortcut(userActivity: activity))
        #expect(fromActivity._bridgeToObjectiveC().userActivity === activity)
        let relevant = INRelevantShortcut(shortcut: fromActivity)
        relevant.relevanceProviders = [INDailyRoutineRelevanceProvider(situation: .morning)]
        #expect((relevant.relevanceProviders.first as? INDailyRoutineRelevanceProvider)?.situation == .morning)
    }

    @Test func mediaDestinationsBridge() {
        let destination = INMediaDestination.playlist("Road trip")
        #expect(destination.playlistName == "Road trip")
        let reference = destination._bridgeToObjectiveC()
        #expect(reference.mediaDestinationType == .playlist)
        #expect(INMediaDestination._unconditionallyBridgeFromObjectiveC(reference) == destination)
        #expect(INMediaDestination._unconditionallyBridgeFromObjectiveC(.library()) == .library)
        let context = INMediaUserContext()
        context.numberOfLibraryItems = 120
        context.subscriptionStatus = .subscribed
        #expect(context.numberOfLibraryItems == 120)
    }

    @Test func errorsBridgeToNSError() {
        let error = INIntentError(.missingInformation)
        let ns = error as NSError
        #expect(ns.domain == INIntentErrorDomain)
        #expect(ns.code == 3002)
        #expect(INIntentError(_nsError: ns).code == .missingInformation)
        #expect(INIntentError.Code.missingInformation ~= error)
    }

    @Test func parametersReadTheInteractionsValues() throws {
        let intent = INSendMessageIntent(
            recipients: [person("Sam", email: "sam@example.com"), person("Kim", email: "kim@example.com")],
            outgoingMessageType: .outgoingMessageText, content: "Hello", speakableGroupName: nil,
            conversationIdentifier: nil, serviceName: nil, sender: nil, attachments: nil
        )
        let interaction = INInteraction(intent: intent, response: nil)
        let content = try #require(INParameter(keyPath: \INSendMessageIntent.content))
        #expect(ObjectIdentifier(content.parameterClass) == ObjectIdentifier(INSendMessageIntent.self))
        #expect(interaction.parameterValue(for: content) as? String == "Hello")
        let second = try #require(INParameter(keyPath: \INSendMessageIntent.recipients))
        second.setIndex(1, forSubKeyPath: second.parameterKeyPath)
        #expect((interaction.parameterValue(for: second) as? INPerson)?.displayName == "Kim")
        let recipient = INParameter(for: INSendMessageIntent.self, keyPath: "recipients")
        recipient.setIndex(1, forSubKeyPath: "recipients")
        #expect(recipient.index(forSubKeyPath: "recipients") == 1)
        #expect((interaction.parameterValue(for: recipient) as? INPerson)?.displayName == "Kim")
        #expect(INParameter(for: INStartCallIntent.self, keyPath: "contacts").index(forSubKeyPath: "x") == NSNotFound)
    }

    @Test func intentsKeepImagesForParameters() {
        let intent = INSendMessageIntent()
        #expect(intent.keyImage() == nil)
        let image = INImage(named: "avatar")
        intent.setImage(image, forParameterNamed: \.sender)
        #expect(intent.image(forParameterNamed: \.sender) == image)
        #expect(intent.keyImage() == image)
        intent.setImage(nil, forParameterNamed: \.sender)
        #expect(intent.image(forParameterNamed: \.sender) == nil)
    }

    @Test func peopleCarryRelationshipsAndCollectionsTheirSections() {
        let mother = INPerson(
            personHandle: INPersonHandle(value: "+1 555 0101", type: .phoneNumber), nameComponents: nil,
            displayName: "Mum", image: nil, contactIdentifier: nil, customIdentifier: nil, relationship: .mother
        )
        #expect(mother.relationship == .mother)
        #expect(mother.siriMatches == nil)
        #expect(!mother.isContactSuggestion)
        let collection = INObjectCollection(sections: [
            INObjectSection(title: "A", items: [INObject(identifier: "1", display: "One")]),
            INObjectSection(title: "B", items: [INObject(identifier: "2", display: "Two")]),
        ])
        #expect(collection.allItems.map(\.displayString) == ["One", "Two"])
        #expect(INObjectCollection(items: [mother]).sections.count == 1)
    }

    @Test func carsAndFilesKeepWhatTheyAreGiven() throws {
        let car = INCar(
            carIdentifier: "car-1", displayName: "Blue", year: "2024", make: "Example", model: "E", color: nil,
            headUnit: INCar.HeadUnit(bluetoothIdentifier: "AA:BB", iAP2Identifier: nil),
            supportedChargingConnectors: [.ccs2]
        )
        car.setMaximumPower(Measurement(value: 150, unit: .kilowatts), for: .ccs2)
        #expect(car.maximumPower(for: .ccs2)?.value == 150)
        #expect(car.maximumPower(for: .chaDeMo) == nil)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("intents-file-\(UUID().uuidString).txt")
        try Data("hello".utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let file = INFile(fileURL: url, filename: nil, typeIdentifier: "public.plain-text")
        #expect(file.filename == url.lastPathComponent)
        #expect(String(decoding: file.data, as: UTF8.self) == "hello")
    }

    @Test func siriSettingsReportNoSiri() async {
        #expect(INPreferences.siriAuthorizationStatus() == .restricted)
        #expect(!INPreferences.siriLanguageCode().isEmpty)
        let status: INSiriAuthorizationStatus = await withCheckedContinuation { continuation in
            INPreferences.requestSiriAuthorization { continuation.resume(returning: $0) }
        }
        #expect(status == .restricted)
        #expect(INFocusStatus(isFocused: true).isFocused == true)
        #expect(INFocusStatus().isFocused == nil)
    }

    @Test func localizedIntentsStringsFormatTheirArguments() {
        let text = NSString.deferredLocalizedIntentsString(with: "%d tables", 3)
        #expect(text as String == "3 tables")
    }
}

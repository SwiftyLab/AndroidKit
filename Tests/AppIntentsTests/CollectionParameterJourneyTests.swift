@testable import AppIntents
import CoreLocation
import Foundation
import Testing

@Suite struct CollectionParameterJourneyTests {
    private let bounds = IntentCollectionSize(min: 1, max: 3)
    private let families: [IntentWidgetFamily: IntentCollectionSize] = [.systemSmall: 1, .systemMedium: 2]

    private func verify<Value: _IntentValue & Sendable>(_ parameters: [IntentParameter<Value>]) {
        for (index, parameter) in parameters.enumerated() {
            let options = parameter._context._options
            if index.isMultiple(of: 2) {
                let limit: IntentCollectionSize? = options.value(for: "size")
                #expect(limit == bounds)
                #expect(limit?.contains(1) == true && limit?.contains(3) == true)
                #expect(limit?.contains(0) == false && limit?.contains(4) == false)
            } else {
                let limits: [IntentWidgetFamily: IntentCollectionSize]? = options.value(for: "size")
                #expect(limits == families)
                #expect(limits?[.systemMedium] == IntentCollectionSize(exactly: 2))
            }
        }
    }

    @Test func collectionLimitsRetainTheValuesAndWidgetOverrides() {
        typealias Names = IntentParameter<[String]>
        let labels = ["Box", "Tape"]
        let items = [
            Names(default: labels, size: bounds), Names(default: labels, size: families),
            Names(title: "Items", default: labels, size: bounds), Names(title: "Items", default: labels, size: families)
        ]
        verify(items)
        for field in items {
            #expect(field.defaultValue == labels && field.wrappedValue == labels)
            field.wrappedValue = ["Paper"]
            #expect(field.valueState == .set(["Paper"]) && field.defaultValue == labels)
        }

        typealias Racks = IntentParameter<[RackEntity]>
        let targets = [RackEntity(id: "s1")]
        let racks = [
            Racks(default: targets, size: bounds), Racks(default: targets, size: families),
            Racks(title: "Racks", default: targets, size: bounds), Racks(title: "Racks", default: targets, size: families)
        ]
        verify(racks)
        for field in racks { #expect(field.wrappedValue.map(\.id) == ["s1"]) }
    }

    @Test func recipientModesRemainAvailableWithAndWithoutADefault() {
        typealias People = IntentParameter<[IntentPerson]>
        let recipient = IntentPerson(handle: .init(phoneNumber: "5550100", label: .work))
        let options = [
            People(default: [recipient], mode: .phone, size: bounds),
            People(default: [recipient], mode: .phone, size: families),
            People(title: "Recipients", default: [recipient], mode: .phone, size: bounds),
            People(title: "Recipients", default: [recipient], mode: .phone, size: families),
            People(title: "Recipients", mode: .phone, size: bounds),
            People(title: "Recipients", mode: .phone, size: families)
        ]
        verify(options)
        for (index, field) in options.enumerated() {
            let mode: IntentPerson.ParameterMode? = field._context._options.value(for: "mode")
            #expect(mode == .phone)
            #expect(field.defaultValue == (index < 4 ? [recipient] : nil))
            field.wrappedValue = [recipient]
            #expect(field.wrappedValue.first?.handle == recipient.handle)
        }
        let person = IntentParameter<IntentPerson>(title: "Recipient", mode: .phone, requestValueDialog: "Who?")
        person.wrappedValue = recipient
        #expect(person.wrappedValue == recipient)
    }

    @Test func enumeratedChoicesAndPromptOnlyParametersKeepTheirDeclaredInputs() {
        let choices: [GenreEnum] = [.history, .poetry]
        let fields = [
            IntentParameter<GenreEnum>(default: .history, supportedValues: choices),
            IntentParameter<GenreEnum>(title: "Genre", default: .poetry, supportedValues: choices)
        ]
        for (index, field) in fields.enumerated() {
            let supported: [GenreEnum]? = field._context._options.value(for: "supportedValues")
            #expect(supported == choices && field.wrappedValue == choices[index])
        }
        let prompt: IntentDialog = "Please specify"
        let prompts: [IntentDialog?] = [
            IntentParameter<CLPlacemark>(title: "Place", displayStyle: .name, requestValueDialog: prompt).requestValueDialog,
            IntentParameter<Date>(title: "When", kind: .dateTime, requestValueDialog: prompt).requestValueDialog,
            IntentParameter<DateComponents>(title: "Time", kind: .dateTime, requestValueDialog: prompt).requestValueDialog,
            IntentParameter<Calendar.RecurrenceRule>(description: "Cycle", requestValueDialog: prompt).requestValueDialog,
            IntentParameter<Calendar.RecurrenceRule>(title: "Cycle", requestValueDialog: prompt).requestValueDialog,
            IntentParameter<StringSearchCriteria>(description: "Search", requestValueDialog: prompt).requestValueDialog,
            IntentParameter<StringSearchCriteria>(title: "Search", requestValueDialog: prompt).requestValueDialog
        ]
        #expect(prompts.allSatisfy { $0?.full == "Please specify" })
    }
}

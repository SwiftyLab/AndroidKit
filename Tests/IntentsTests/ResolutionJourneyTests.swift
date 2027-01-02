import CoreLocation
import Foundation
@testable import Intents
import Testing

/// A handler can narrow a list of candidates to one, ask for confirmation and then use that value.
/// Every result family has its own factory methods and must keep the concrete type and order.
@Suite struct ResolutionJourneyTests {
    private func accept<Value: Equatable, Result: INIntentResolutionResult>(
        _ value: Value, _ success: (Value) -> Result, _ confirm: (Value) -> Result
    ) throws {
        let prompt = confirm(value)
        #expect(prompt.outcome == .confirmationRequired && prompt.values.count == 1)
        let response = try #require(prompt.values.first as? Value)
        let selected = success(response)
        #expect(selected.outcome == .success && selected.values as? [Value] == [value])
    }

    private func choose<Value: Equatable, Result: INIntentResolutionResult>(
        _ first: Value, _ second: Value, _ choices: ([Value]) -> Result,
        _ success: (Value) -> Result, _ confirm: (Value?) -> Result
    ) throws {
        let alternatives = choices([first, second])
        #expect(alternatives.outcome == .disambiguation)
        let options = try #require(alternatives.values as? [Value])
        try #require(options == [first, second])
        #expect(confirm(nil).values.isEmpty)
        try accept(options[1], success, { confirm($0) })
    }

    @available(*, deprecated)
    @Test func resolveTaskAttributesAndPaymentDetails() throws {
        try accept(.byDueDate, INDateSearchTypeResolutionResult.success(with:),
                   INDateSearchTypeResolutionResult.confirmationRequired(with:))
        try accept(.byLocationTrigger, INLocationSearchTypeResolutionResult.success(with:),
                   INLocationSearchTypeResolutionResult.confirmationRequired(with:))
        try accept(.text, INNoteContentTypeResolutionResult.success(with:),
                   INNoteContentTypeResolutionResult.confirmationRequired(with:))
        try accept(.note, INNotebookItemTypeResolutionResult.success(with:),
                   INNotebookItemTypeResolutionResult.confirmationRequired(with:))
        try accept(.flagged, INTaskPriorityResolutionResult.success(with:),
                   INTaskPriorityResolutionResult.confirmationRequired(with:))
        try accept(.completed, INTaskStatusResolutionResult.success(with:),
                   INTaskStatusResolutionResult.confirmationRequired(with:))
        try accept(.checking, INAccountTypeResolutionResult.success(with:),
                   INAccountTypeResolutionResult.confirmationRequired(with:))
        try accept(.points, INBalanceTypeResolutionResult.success(with:),
                   INBalanceTypeResolutionResult.confirmationRequired(with:))
        try accept(.cable, INBillTypeResolutionResult.success(with:),
                   INBillTypeResolutionResult.confirmationRequired(with:))
        try accept(.pending, INPaymentStatusResolutionResult.success(with:),
                   INPaymentStatusResolutionResult.confirmationRequired(with:))
        try accept(.sendPayment, INVisualCodeTypeResolutionResult.success(with:),
                   INVisualCodeTypeResolutionResult.confirmationRequired(with:))
    }

    @available(*, deprecated)
    @Test func resolveVehicleAndWorkoutSettings() throws {
        try accept(.freshAir, INCarAirCirculationModeResolutionResult.success(with:),
                   INCarAirCirculationModeResolutionResult.confirmationRequired(with:))
        try accept(.sourceRadio, INCarAudioSourceResolutionResult.success(with:),
                   INCarAudioSourceResolutionResult.confirmationRequired(with:))
        try accept(.all, INCarDefrosterResolutionResult.success(with:),
                   INCarDefrosterResolutionResult.confirmationRequired(with:))
        try accept(.driver, INCarSeatResolutionResult.success(with:),
                   INCarSeatResolutionResult.confirmationRequired(with:))
        try accept([.visible, .audible], INCarSignalOptionsResolutionResult.success(with:),
                   INCarSignalOptionsResolutionResult.confirmationRequired(with:))
        try accept(.FM, INRadioTypeResolutionResult.success(with:),
                   INRadioTypeResolutionResult.confirmationRequired(with:))
        try accept(.next, INRelativeReferenceResolutionResult.success(with:),
                   INRelativeReferenceResolutionResult.confirmationRequired(with:))
        try accept(.higher, INRelativeSettingResolutionResult.success(with:),
                   INRelativeSettingResolutionResult.confirmationRequired(with:))
        try accept(.meter, INWorkoutGoalUnitTypeResolutionResult.success(with:),
                   INWorkoutGoalUnitTypeResolutionResult.confirmationRequired(with:))
        try accept(.outdoor, INWorkoutLocationTypeResolutionResult.success(with:),
                   INWorkoutLocationTypeResolutionResult.confirmationRequired(with:))
    }

    @available(*, deprecated)
    @Test func resolvePlaybackMessagesAndCallPreferences() throws {
        try accept(.next, INPlaybackQueueLocationResolutionResult.success(with:),
                   INPlaybackQueueLocationResolutionResult.confirmationRequired(with:))
        try accept(.all, INPlaybackRepeatModeResolutionResult.success(with:),
                   INPlaybackRepeatModeResolutionResult.confirmationRequired(with:))
        try accept(.like, INMediaAffinityTypeResolutionResult.success(with:),
                   INMediaAffinityTypeResolutionResult.confirmationRequired(with:))
        try accept([.flagged, .unread], INMessageAttributeOptionsResolutionResult.success(with:),
                   INMessageAttributeOptionsResolutionResult.confirmationRequired(with:))
        try accept(.flagged, INMessageAttributeResolutionResult.success(with:),
                   INMessageAttributeResolutionResult.confirmationRequired(with:))
        try accept(.outgoingMessageText, INOutgoingMessageTypeResolutionResult.success(with:),
                   INOutgoingMessageTypeResolutionResult.confirmationRequired(with:))
        try accept(.videoCall, INCallCapabilityResolutionResult.success(with:),
                   INCallCapabilityResolutionResult.confirmationRequired(with:))
        try accept(.normal, INCallDestinationTypeResolutionResult.success(with:),
                   INCallDestinationTypeResolutionResult.confirmationRequired(with:))
        try accept([.missed, .voicemail], INCallRecordTypeOptionsResolutionResult.success(with:),
                   INCallRecordTypeOptionsResolutionResult.confirmationRequired(with:))
        try accept(.missed, INCallRecordTypeResolutionResult.success(with:),
                   INCallRecordTypeResolutionResult.confirmationRequired(with:))
        try accept(2.5, INTimeIntervalResolutionResult.success(with:),
                   INTimeIntervalResolutionResult.confirmationRequired(with:))
        try accept(4, INIntegerResolutionResult.success(with:),
                   { INIntegerResolutionResult.confirmationRequired(with: $0) })
        try accept(1.25, INDoubleResolutionResult.success(with:),
                   { INDoubleResolutionResult.confirmationRequired(with: $0) })
        try accept(false, INBooleanResolutionResult.success(with:),
                   { INBooleanResolutionResult.confirmationRequired(with: $0) })
    }

    @available(*, deprecated)
    @Test func resolveDatesAndPhysicalMeasurements() throws {
        let morning = DateComponents(year: 2027, month: 5, day: 1, hour: 8)
        let evening = DateComponents(year: 2027, month: 5, day: 1, hour: 18)
        try choose(morning, evening,
            INDateComponentsResolutionResult.disambiguation(with:), INDateComponentsResolutionResult.success(with:),
            INDateComponentsResolutionResult.confirmationRequired(with:))
        try choose(INDateComponentsRange(start: morning, end: nil), INDateComponentsRange(start: evening, end: nil),
            INDateComponentsRangeResolutionResult.disambiguation(with:), INDateComponentsRangeResolutionResult.success(with:),
            INDateComponentsRangeResolutionResult.confirmationRequired(with:))
        try choose(Measurement(value: 8, unit: UnitTemperature.celsius), Measurement(value: 18, unit: UnitTemperature.celsius),
            INTemperatureResolutionResult.disambiguation(with:), INTemperatureResolutionResult.success(with:),
            INTemperatureResolutionResult.confirmationRequired(with:))
        try choose(Measurement(value: 8, unit: UnitSpeed.kilometersPerHour), Measurement(value: 18, unit: UnitSpeed.kilometersPerHour),
            INSpeedResolutionResult.disambiguation(with:), INSpeedResolutionResult.success(with:),
            INSpeedResolutionResult.confirmationRequired(with:))
        try choose(Measurement(value: 8, unit: UnitMass.kilograms), Measurement(value: 18, unit: UnitMass.kilograms),
            INMassResolutionResult.disambiguation(with:), INMassResolutionResult.success(with:),
            INMassResolutionResult.confirmationRequired(with:))
        try choose(Measurement(value: 8, unit: UnitLength.kilometers), Measurement(value: 18, unit: UnitLength.kilometers),
            INLengthResolutionResult.disambiguation(with:), INLengthResolutionResult.success(with:),
            INLengthResolutionResult.confirmationRequired(with:))
        try choose(Measurement(value: 8, unit: UnitVolume.liters), Measurement(value: 18, unit: UnitVolume.liters),
            INVolumeResolutionResult.disambiguation(with:), INVolumeResolutionResult.success(with:),
            INVolumeResolutionResult.confirmationRequired(with:))
        try choose(Measurement(value: 8, unit: UnitEnergy.kilojoules), Measurement(value: 18, unit: UnitEnergy.kilojoules),
            INEnergyResolutionResult.disambiguation(with:), INEnergyResolutionResult.success(with:),
            INEnergyResolutionResult.confirmationRequired(with:))
    }

    @available(*, deprecated)
    @Test func resolveFilesContactsMessagesAndPlaces() throws {
        let a = INSpeakableString(spokenPhrase: "North")
        let b = INSpeakableString(spokenPhrase: "South")
        let first = INRestaurantGuest(nameComponents: nil, phoneNumber: nil, emailAddress: "a@example.org")
        let second = INRestaurantGuest(nameComponents: nil, phoneNumber: nil, emailAddress: "b@example.org")
        let origin = CLPlacemark(location: nil, name: "North")
        let destination = CLPlacemark(location: nil, name: "South")
        try choose("North", "South",
            INStringResolutionResult.disambiguation(with:), INStringResolutionResult.success(with:),
            INStringResolutionResult.confirmationRequired(with:))
        try choose(a, b,
            INSpeakableStringResolutionResult.disambiguation(with:), INSpeakableStringResolutionResult.success(with:),
            INSpeakableStringResolutionResult.confirmationRequired(with:))
        try choose(first as INPerson, second as INPerson,
            INPersonResolutionResult.disambiguation(with:), INPersonResolutionResult.success(with:),
            INPersonResolutionResult.confirmationRequired(with:))
        try choose(first, second,
            INRestaurantGuestResolutionResult.disambiguation(with:), INRestaurantGuestResolutionResult.success(with:),
            INRestaurantGuestResolutionResult.confirmationRequired(with:))
        try choose(INCallRecord(identifier: "1", caller: first), INCallRecord(identifier: "2", caller: second),
            INCallRecordResolutionResult.disambiguation(with:), INCallRecordResolutionResult.success(with:),
            INCallRecordResolutionResult.confirmationRequired(with:))
        try choose(origin, destination,
            INPlacemarkResolutionResult.disambiguation(with:), INPlacemarkResolutionResult.success(with:),
            INPlacemarkResolutionResult.confirmationRequired(with:))
        try choose(INSpatialEventTrigger(placemark: origin, event: .depart), INSpatialEventTrigger(placemark: destination, event: .arrive),
            INSpatialEventTriggerResolutionResult.disambiguation(with:), INSpatialEventTriggerResolutionResult.success(with:),
            INSpatialEventTriggerResolutionResult.confirmationRequired(with:))
        try choose(INObject(identifier: "a", display: "North"), INObject(identifier: "b", display: "South"),
            INObjectResolutionResult.disambiguation(with:), INObjectResolutionResult.success(with:),
            INObjectResolutionResult.confirmationRequired(with:))
        try choose(URL(fileURLWithPath: "/a"), URL(fileURLWithPath: "/b"),
            INURLResolutionResult.disambiguation(with:), INURLResolutionResult.success(with:),
            INURLResolutionResult.confirmationRequired(with:))
        try choose(INFile(data: Data([1]), filename: "a", typeIdentifier: nil), INFile(data: Data([2]), filename: "b", typeIdentifier: nil),
            INFileResolutionResult.disambiguation(with:), INFileResolutionResult.success(with:),
            INFileResolutionResult.confirmationRequired(with:))
        try choose(INMediaDestination.library, INMediaDestination.playlist("Trip"),
            INMediaDestinationResolutionResult.disambiguation(with:), INMediaDestinationResolutionResult.success(with:),
            INMediaDestinationResolutionResult.confirmationRequired(with:))
        try choose(INMediaItem(identifier: "1", title: "One", type: .album, artwork: nil), INMediaItem(identifier: "2", title: "Two", type: .album, artwork: nil),
            INMediaItemResolutionResult.disambiguation(with:), INMediaItemResolutionResult.success(with:),
            INMediaItemResolutionResult.confirmationRequired(with:))
        try choose(INTextNoteContent(text: "North") as INNoteContent, INTextNoteContent(text: "South") as INNoteContent,
            INNoteContentResolutionResult.disambiguation(with:), INNoteContentResolutionResult.success(with:),
            INNoteContentResolutionResult.confirmationRequired(with:))
        let home = try #require(INBillPayee(nickname: a, number: "1", organizationName: nil))
        let work = try #require(INBillPayee(nickname: b, number: "2", organizationName: nil))
        try choose(home, work,
            INBillPayeeResolutionResult.disambiguation(with:), INBillPayeeResolutionResult.success(with:),
            INBillPayeeResolutionResult.confirmationRequired(with:))
    }

    @available(*, deprecated)
    @Test func resolvePaymentAmountsAndMethods() throws {
        let small = INCurrencyAmount(amount: 15, currencyCode: "CAD")
        let large = INCurrencyAmount(amount: 30, currencyCode: "CAD")
        try choose(small, large,
            INCurrencyAmountResolutionResult.disambiguation(with:), INCurrencyAmountResolutionResult.success(with:),
            INCurrencyAmountResolutionResult.confirmationRequired(with:))
        try choose(INPaymentAmount(amountType: .amountDue, amount: small), INPaymentAmount(amountType: .amountDue, amount: large),
            INPaymentAmountResolutionResult.disambiguation(with:), INPaymentAmountResolutionResult.success(with:),
            INPaymentAmountResolutionResult.confirmationRequired(with:))
        try choose(INPaymentMethod(type: .debit, name: "Personal", identificationHint: "12", icon: nil), INPaymentMethod(type: .credit, name: "Business", identificationHint: "23", icon: nil),
            INPaymentMethodResolutionResult.disambiguation(with:), INPaymentMethodResolutionResult.success(with:),
            INPaymentMethodResolutionResult.confirmationRequired(with:))
    }
}

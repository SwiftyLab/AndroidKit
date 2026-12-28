import CoreLocation
import Foundation
@testable import Intents
import Testing

/// An app can inspect both halves of an interaction and feed the reply to the next request locally.
@Suite struct InteractionJourneyTests {
    private let start = DateComponents(year: 2027, month: 3, day: 2, hour: 9)
    private let end = DateComponents(year: 2027, month: 3, day: 2, hour: 10)
    private var window: INDateComponentsRange { INDateComponentsRange(start: start, end: end) }
    private let origin = CLPlacemark(location: nil, name: "Library")
    private let destination = CLPlacemark(location: nil, name: "West station")

    private func value<Root, Value>(
        _ interaction: INInteraction, _ path: KeyPath<Root, Value?>
    ) throws -> Value {
        let parameter = try #require(INParameter(keyPath: path))
        return try #require(interaction.parameterValue(for: parameter) as? Value)
    }

    @available(*, deprecated)
    @Test func transferToAnAccountAndReadBackItsFee() throws {
        let institution = INSpeakableString(spokenPhrase: "Community")
        let balance = INBalanceAmount(amount: 75, currencyCode: "EUR")
        let points = try #require(INBalanceAmount(amount: 90, balanceType: .points))
        let source = INPaymentAccount(nickname: INSpeakableString(spokenPhrase: "Travel"), number: "001",
            accountType: .checking, organizationName: institution, balance: balance, secondaryBalance: points)
        let target = INPaymentAccount(nickname: INSpeakableString(spokenPhrase: "Savings"), number: "002",
            accountType: .saving, organizationName: institution, balance: nil, secondaryBalance: nil)
        let match = INPaymentAccountResolutionResult.disambiguation(with: [source, target])
        let accounts = try #require(match.values as? [INPaymentAccount])
        #expect(match.outcome == .disambiguation && accounts.map(\.accountNumber) == ["001", "002"])
        #expect(accounts.first?.secondaryBalance?.balanceType == .points)
        #expect(accounts.first?.balance?.currencyCode == "EUR")

        let currency = INCurrencyAmount(amount: 15, currencyCode: "EUR")
        let payment = INPaymentAmount(amountType: .amountDue, amount: currency)
        let request = INTransferMoneyIntent(from: source, to: target, transactionAmount: payment,
            transactionScheduledDate: window, transactionNote: "Supplies")
        let response = INTransferMoneyIntentResponse(code: .success, userActivity: nil)
        response.fromAccount = request.fromAccount
        response.toAccount = request.toAccount
        response.transactionAmount = request.transactionAmount
        response.transactionNote = request.transactionNote
        response.transactionScheduledDate = request.transactionScheduledDate
        response.transferFee = INCurrencyAmount(amount: 1, currencyCode: "EUR")
        let interaction = INInteraction(intent: request, response: response)
        let fee = try value(interaction, \INTransferMoneyIntentResponse.transferFee)
        let debit = try value(interaction, \INTransferMoneyIntent.transactionAmount)
        #expect(response.fromAccount?.nickname?.spokenPhrase == "Travel")
        #expect(response.toAccount?.accountType == .saving && response.transactionNote == "Supplies")
        #expect(response.transactionScheduledDate?.startDateComponents == start)
        #expect(debit.amountType == .amountDue && response.transactionAmount?.amount == currency)
        #expect(fee.currencyCode == debit.amount?.currencyCode && fee.amount == 1)
        #expect(INPaymentAmountResolutionResult.success(with: payment).values.first as? INPaymentAmount == debit)
        #expect(INPaymentStatusResolutionResult.confirmationRequired(with: .pending).outcome == .confirmationRequired)
    }

    @available(*, deprecated)
    @Test func paymentRequestAndReceiptDistinguishCurrencyAndAccountFailures() throws {
        let requested = INRequestPaymentIntent(payer: nil, currencyAmount: INCurrencyAmount(amount: 8, currencyCode: "CAD"),
                                               note: "Shared ride")
        let amount = try #require(requested.currencyAmount)
        let resolution = INCurrencyAmountResolutionResult.confirmationRequired(with: amount)
        let confirmation = INRequestPaymentCurrencyAmountResolutionResult(currencyAmountResolutionResult: resolution)
        #expect(confirmation.outcome == .confirmationRequired && confirmation.values.first as? INCurrencyAmount == amount)
        let method = INPaymentMethod(type: .debit, name: "Travel", identificationHint: "42", icon: nil)
        let send = INSendPaymentIntent(payee: requested.payer, currencyAmount: amount, note: requested.note)
        let record = try #require(INPaymentRecord(payee: send.payee, payer: nil, currencyAmount: send.currencyAmount,
            paymentMethod: method, note: send.note, status: .completed, feeAmount: INCurrencyAmount(amount: 1, currencyCode: "CAD")))
        let receipt = INSendPaymentIntentResponse(code: .success, userActivity: nil)
        receipt.paymentRecord = record
        let interaction = INInteraction(intent: send, response: receipt)
        let saved = try value(interaction, \INSendPaymentIntentResponse.paymentRecord)
        #expect(saved.paymentMethod?.identificationHint == "42" && saved.status == .completed)
        #expect(saved.note == requested.note && saved.currencyAmount?.amount == 8 && saved.feeAmount?.amount == 1)
        let refused = INRequestPaymentCurrencyAmountResolutionResult.unsupported(forReason: .paymentsCurrencyUnsupported)
        #expect(refused.outcome == .unsupported && refused.reason == INRequestPaymentCurrencyAmountUnsupportedReason.paymentsCurrencyUnsupported.rawValue)
        let missing = INSendPaymentPayeeResolutionResult.unsupported(forReason: .noAccount)
        #expect(missing.outcome == .unsupported && missing.reason == INSendPaymentPayeeUnsupportedReason.noAccount.rawValue)
    }

    @Test func fareQuoteSurvivesCodingAndFeedsRideRequest() throws {
        let pickup = Date(timeIntervalSince1970: 1_800_000_000)
        let query = INListRideOptionsIntent(pickupLocation: origin, dropOffLocation: destination)
        let fare = INPriceRange(firstPrice: 19, secondPrice: 12, currencyCode: "USD")
        let option = INRideOption(name: "Pool", estimatedPickupDate: pickup)
        option.identifier = "pool"
        option.usesMeteredFare = false
        option.priceRange = fare
        option.disclaimerMessage = "Estimate"
        option.specialPricing = "Off-peak"
        option.availablePartySizeOptionsSelectionPrompt = "Riders"
        option.availablePartySizeOptions = [
            INRidePartySizeOption(partySizeRange: NSRange(location: 1, length: 2), sizeDescription: "Pair", priceRange: fare)
        ]
        let line = try #require(INRideFareLineItem(title: "Base", price: 12, currencyCode: "USD"))
        option.fareLineItems = [line]
        let quote = INListRideOptionsIntentResponse(code: .success, userActivity: nil)
        quote.rideOptions = [option]
        quote.paymentMethods = [INPaymentMethod(type: .credit, name: "Card", identificationHint: "12", icon: nil)]
        quote.expirationDate = pickup.addingTimeInterval(60)
        let options = try value(INInteraction(intent: query, response: quote), \INListRideOptionsIntentResponse.rideOptions)
        let chosen = try #require(options.first)
        let party = try #require(chosen.availablePartySizeOptions?.first)
        #expect(NSLocationInRange(2, party.partySizeRange))
        #expect(chosen.fareLineItems?.first?.price == party.priceRange?.minimumPrice)
        let expiry = try #require(quote.expirationDate)
        #expect(chosen.priceRange?.maximumPrice == 19 && expiry > pickup)
        let data = try NSKeyedArchiver.archivedData(withRootObject: chosen, requiringSecureCoding: true)
        let decoded = try NSKeyedUnarchiver.unarchivedObject(ofClass: INRideOption.self, from: data)
        let restored = try #require(decoded)
        #expect(restored.identifier == "pool" && restored.usesMeteredFare == false)
        #expect(restored.estimatedPickupDate == pickup && restored.disclaimerMessage == "Estimate")
        #expect(restored.specialPricing == "Off-peak" && restored.availablePartySizeOptionsSelectionPrompt == "Riders")
        #expect(restored.priceRange == nil && restored.fareLineItems == nil)

        let request = INRequestRideIntent(pickupLocation: query.pickupLocation, dropOffLocation: query.dropOffLocation,
            rideOptionName: INSpeakableString(spokenPhrase: restored.name), partySize: 2,
            paymentMethod: quote.paymentMethods?.first, scheduledPickupTime: window)
        let status = INRideStatus()
        status.rideIdentifier = "ride-2"
        status.pickupLocation = request.pickupLocation
        status.dropOffLocation = request.dropOffLocation
        status.scheduledPickupTime = request.scheduledPickupTime
        status.rideOption = chosen
        status.phase = .confirmed
        let response = INRequestRideIntentResponse(code: .success, userActivity: nil)
        response.rideStatus = status
        let interaction = INInteraction(intent: request, response: response)
        let assigned = try value(interaction, \INRequestRideIntentResponse.rideStatus)
        #expect(assigned.pickupLocation == origin && assigned.dropOffLocation == destination)
        #expect(assigned.rideOption?.name == request.rideOptionName?.spokenPhrase && request.partySize == 2)
        #expect(assigned.scheduledPickupTime?.endDateComponents == end && request.paymentMethod?.type == .credit)
        let vehicle = INRideVehicle()
        vehicle.manufacturer = "Fleet"
        vehicle.registrationPlate = "XYZ"
        assigned.vehicle = vehicle
        assigned.phase = .completed
        assigned.completionStatus = .completed(feedbackType: [.rate, .tip])
        let feedback = INSendRideFeedbackIntent(rideIdentifier: try #require(assigned.rideIdentifier))
        feedback.rating = 5
        feedback.tip = INCurrencyAmount(amount: 2, currencyCode: "USD")
        #expect(status.vehicle?.registrationPlate == "XYZ" && status.phase == .completed)
        #expect(status.completionStatus?.feedbackType == [.tip, .rate])
        #expect(feedback.rideIdentifier == "ride-2" && feedback.rating == 5 && feedback.tip?.amount == 2)
    }

    @available(*, deprecated)
    @Test func listedVehicleReportsPowerAndAcceptsLockAndSignalCommands() throws {
        let car = INCar(carIdentifier: "van-5", displayName: "Van", year: "2025", make: "Fleet", model: "V",
            color: nil, headUnit: .init(bluetoothIdentifier: "head-1", iAP2Identifier: nil),
            supportedChargingConnectors: [.ccs2, .j1772])
        car.setMaximumPower(Measurement(value: 60, unit: UnitPower.kilowatts), for: .ccs2)
        car.setMaximumPower(Measurement(value: 7, unit: UnitPower.kilowatts), for: .j1772)
        let listing = INListCarsIntentResponse(code: .success, userActivity: nil)
        listing.cars = [car]
        let cars = try value(INInteraction(intent: INListCarsIntent(), response: listing), \INListCarsIntentResponse.cars)
        let selected = try #require(cars.first)
        let name = INSpeakableString(spokenPhrase: try #require(selected.displayName))
        #expect(selected.headUnit?.bluetoothIdentifier == "head-1" && selected.headUnit?.iAP2Identifier == nil)
        #expect(selected.year == "2025" && selected.make == "Fleet" && selected.model == "V")
        #expect(selected.maximumPower(for: .j1772)?.value == 7 && selected.maximumPower(for: .ccs1) == nil)

        let query = INGetCarPowerLevelStatusIntent(carName: name)
        let status = INGetCarPowerLevelStatusIntentResponse(code: .success, userActivity: nil)
        status.carIdentifier = selected.carIdentifier
        status.activeConnector = selected.supportedChargingConnectors.first
        status.currentBatteryCapacity = Measurement(value: 20, unit: UnitEnergy.kilowattHours)
        status.maximumBatteryCapacity = Measurement(value: 80, unit: UnitEnergy.kilowattHours)
        status.chargePercentRemaining = 0.25
        status.distanceRemainingElectric = Measurement(value: 100, unit: UnitLength.kilometers)
        status.charging = true
        status.minutesToFull = 60
        status.dateOfLastStateUpdate = start
        let reading = INInteraction(intent: query, response: status)
        let connector = try value(reading, \INGetCarPowerLevelStatusIntentResponse.activeConnector)
        let current = try value(reading, \INGetCarPowerLevelStatusIntentResponse.currentBatteryCapacity)
        let maximum = try value(reading, \INGetCarPowerLevelStatusIntentResponse.maximumBatteryCapacity)
        let power = try #require(selected.maximumPower(for: connector))
        #expect(Float(current.value / maximum.value) == status.chargePercentRemaining)
        #expect(Int((maximum.value - current.value) / power.value * 60) == status.minutesToFull)
        #expect(status.carIdentifier == "van-5" && status.charging == true && status.dateOfLastStateUpdate == start)
        #expect(status.distanceRemainingElectric?.value == 100 && status.distanceRemainingFuel == nil)

        let lock = INSetCarLockStatusIntent(locked: true, carName: query.carName)
        let check = INGetCarLockStatusIntent(carName: lock.carName)
        let reply = INGetCarLockStatusIntentResponse(code: .success, userActivity: nil)
        reply.locked = lock.locked
        let locked = try value(INInteraction(intent: check, response: reply), \INGetCarLockStatusIntentResponse.locked)
        #expect(locked && check.carName?.spokenPhrase == "Van")
        let signal = INActivateCarSignalIntent(carName: check.carName, signals: [.visible, .audible])
        let confirmation = INCarSignalOptionsResolutionResult.success(with: signal.signals)
        let result = INActivateCarSignalIntentResponse(code: .success, userActivity: nil)
        result.signals = try #require(confirmation.values.first as? INCarSignalOptions)
        #expect(result.signals.rawValue == 3 && signal.carName == name)
    }

    @available(*, deprecated)
    @Test func driverProfileAppliesClimateAndAudioPreferences() throws {
        let name = INSpeakableString(spokenPhrase: "Coupe")
        let profile = INSetProfileInCarIntent(profileNumber: 2, profileName: "Winter", isDefaultProfile: false, carName: name)
        #expect(profile.profileNumber == 2 && profile.profileName == "Winter" && profile.isDefaultProfile == false)
        let climate = INSetClimateSettingsInCarIntent(enableFan: true, enableAirConditioner: true,
            enableClimateControl: true, enableAutoMode: false, airCirculationMode: .freshAir, fanSpeedIndex: 2,
            fanSpeedPercentage: 0.5, relativeFanSpeedSetting: .higher,
            temperature: Measurement(value: 21, unit: UnitTemperature.celsius), relativeTemperatureSetting: .lower,
            climateZone: .driver, carName: profile.carName)
        let result = INSetClimateSettingsInCarIntentResponse(code: .success, userActivity: nil)
        let temperature = try value(INInteraction(intent: climate, response: result), \INSetClimateSettingsInCarIntent.temperature)
        #expect(temperature.value == 21 && temperature.unit == UnitTemperature.celsius)
        #expect(climate.enableFan == true && climate.enableAirConditioner == true)
        #expect(climate.enableClimateControl == true && climate.enableAutoMode == false)
        #expect(climate.fanSpeedIndex == 2 && climate.fanSpeedPercentage == 0.5)
        #expect(climate.relativeFanSpeedSetting == .higher && climate.relativeTemperatureSetting == .lower)
        let circulation = INCarAirCirculationModeResolutionResult.confirmationRequired(with: climate.airCirculationMode)
        #expect(circulation.values.first as? INCarAirCirculationMode == .freshAir)
        let zone = INCarSeatResolutionResult.success(with: climate.climateZone)
        let seat = INSetSeatSettingsInCarIntent(enableHeating: true, enableCooling: false, enableMassage: false,
            seat: try #require(zone.values.first as? INCarSeat), level: 2, relativeLevel: .higher, carName: climate.carName)
        #expect(seat.seat == .driver && seat.level == 2 && seat.relativeLevelSetting == .higher)
        #expect(seat.enableHeating == true && seat.enableCooling == false && seat.enableMassage == false)
        let defrost = INSetDefrosterSettingsInCarIntent(enable: true, defroster: .front, carName: seat.carName)
        #expect(defrost.carName == name && defrost.enable == true)
        #expect(INCarDefrosterResolutionResult.success(with: defrost.defroster).values.first as? INCarDefroster == .front)

        let source = INSetAudioSourceInCarIntent(audioSource: .sourceRadio, relativeAudioSourceReference: .next)
        let selection = INCarAudioSourceResolutionResult.success(with: source.audioSource)
        #expect(selection.values.first as? INCarAudioSource == .sourceRadio && source.relativeAudioSourceReference == .next)
        let station = INSetRadioStationIntent(radioType: .FM, frequency: 94.5, stationName: "City", channel: nil, presetNumber: 3)
        let tune = INInteraction(intent: station, response: INSetRadioStationIntentResponse(code: .success, userActivity: nil))
        let frequency = try value(tune, \INSetRadioStationIntent.frequency)
        #expect(frequency == 94.5 && station.stationName == "City" && station.channel == nil)
        #expect(station.presetNumber == 3 && station.radioType == .FM)
    }

    @available(*, deprecated)
    @Test func reminderTravelsFromAListThroughSnoozeCompletionAndDeletion() throws {
        let group = INSpeakableString(spokenPhrase: "Home")
        let create = INCreateTaskListIntent(title: INSpeakableString(spokenPhrase: "Errands"), taskTitles: [],
                                            groupName: group)
        let created = INCreateTaskListIntentResponse(code: .success, userActivity: nil)
        created.createdTaskList = INTaskList(title: try #require(create.title), tasks: [], groupName: create.groupName,
            createdDateComponents: start, modifiedDateComponents: nil, identifier: "list-1")
        let prepared = INInteraction(intent: create, response: created)
        let list = try value(prepared, \INCreateTaskListIntentResponse.createdTaskList)
        let resolution = INAddTasksTargetTaskListResolutionResult.confirmationRequired(with: list, forReason: .listShouldBeCreated)
        #expect(resolution.values.first as? INTaskList == list && resolution.outcome == .confirmationRequired)
        let selected = INAddTasksTargetTaskListResolutionResult(taskListResolutionResult: .success(with: list))
        let add = INAddTasksIntent(targetTaskList: try #require(selected.values.first as? INTaskList),
            taskTitles: [INSpeakableString(spokenPhrase: "Return book")],
            spatialEventTrigger: INSpatialEventTrigger(placemark: origin, event: .arrive),
            temporalEventTrigger: INTemporalEventTrigger(dateComponentsRange: window), priority: .flagged)
        let task = INTask(title: try #require(add.taskTitles?.first), status: .notCompleted, taskType: .completable,
            spatialEventTrigger: add.spatialEventTrigger, temporalEventTrigger: add.temporalEventTrigger,
            createdDateComponents: start, modifiedDateComponents: nil, identifier: "task-1", priority: add.priority)
        let added = INAddTasksIntentResponse(code: .success, userActivity: nil)
        added.addedTasks = [task]
        added.modifiedTaskList = INTaskList(title: list.title, tasks: list.tasks + [task], groupName: list.groupName,
            createdDateComponents: list.createdDateComponents, modifiedDateComponents: start, identifier: list.identifier)
        let update = INInteraction(intent: add, response: added)
        let changed = try value(update, \INAddTasksIntentResponse.modifiedTaskList)
        #expect(changed.identifier == add.targetTaskList?.identifier && changed.groupName == group)
        #expect(changed.title.spokenPhrase == "Errands" && list.tasks.isEmpty && changed.tasks == added.addedTasks)
        let pending = try #require(changed.tasks.first)
        #expect(pending.spatialEventTrigger?.event == .arrive && pending.spatialEventTrigger?.placemark == origin)
        #expect(pending.temporalEventTrigger?.dateComponentsRange.startDateComponents == start)
        #expect(pending.status == .notCompleted && pending.priority == .flagged)
        let invalid = INAddTasksTemporalEventTriggerResolutionResult.unsupported(forReason: .timeInPast)
        #expect(invalid.outcome == .unsupported && invalid.reason == INAddTasksTemporalEventTriggerUnsupportedReason.timeInPast.rawValue)

        let match = INSnoozeTasksTaskResolutionResult(taskResolutionResult: .success(with: pending))
        let snooze = INSnoozeTasksIntent(tasks: try #require(match.values as? [INTask]),
            nextTriggerTime: INDateComponentsRange(start: end, end: nil), all: false)
        let delayed = INSnoozeTasksIntentResponse(code: .success, userActivity: nil)
        delayed.snoozedTasks = snooze.tasks
        #expect(snooze.all == false && snooze.nextTriggerTime?.startDateComponents == end)
        let finish = INSetTaskAttributeIntent(targetTask: delayed.snoozedTasks?.first, taskTitle: pending.title,
            status: .completed, priority: .notFlagged, spatialEventTrigger: nil, temporalEventTrigger: nil)
        let done = INSetTaskAttributeIntentResponse(code: .success, userActivity: nil)
        done.modifiedTask = INTask(title: try #require(finish.taskTitle), status: finish.status, taskType: pending.taskType,
            spatialEventTrigger: finish.spatialEventTrigger, temporalEventTrigger: finish.temporalEventTrigger,
            createdDateComponents: pending.createdDateComponents, modifiedDateComponents: end,
            identifier: finish.targetTask?.identifier, priority: finish.priority)
        let finished = try value(INInteraction(intent: finish, response: done), \INSetTaskAttributeIntentResponse.modifiedTask)
        #expect(finished.identifier == "task-1" && finished.title.spokenPhrase == "Return book")
        #expect(finished.status == .completed && finished.priority == .notFlagged && finished.taskType == .completable)
        #expect(finished.createdDateComponents == start && finished.modifiedDateComponents == end)
        let removal = INDeleteTasksTaskResolutionResult(taskResolutionResult: .success(with: finished))
        let delete = INDeleteTasksIntent(taskList: changed, tasks: removal.values as? [INTask], all: false)
        let deleted = INDeleteTasksIntentResponse(code: .success, userActivity: nil)
        deleted.deletedTasks = delete.tasks
        #expect(delete.all == false && delete.taskList?.identifier == "list-1")
        #expect(deleted.deletedTasks?.map(\.identifier) == ["task-1"])
        let retry = INDeleteTasksTaskResolutionResult.unsupported(forReason: .noTasksFound)
        #expect(retry.outcome == .unsupported && retry.reason == INDeleteTasksTaskUnsupportedReason.noTasksFound.rawValue)
    }

    @available(*, deprecated)
    @Test func appendToANoteAndFindItsRevisedContents() throws {
        let group = INSpeakableString(spokenPhrase: "Travel")
        let create = INCreateNoteIntent(title: INSpeakableString(spokenPhrase: "Route"),
            content: INTextNoteContent(text: "Train"), groupName: group)
        let response = INCreateNoteIntentResponse(code: .success, userActivity: nil)
        response.createdNote = INNote(title: try #require(create.title), contents: [try #require(create.content)],
            groupName: create.groupName, createdDateComponents: start, modifiedDateComponents: nil, identifier: "n-7")
        let note = try value(INInteraction(intent: create, response: response), \INCreateNoteIntentResponse.createdNote)
        let content = INNoteContentResolutionResult.confirmationRequired(with: INTextNoteContent(text: "Bus"))
        let append = INAppendToNoteIntent(targetNote: note, content: content.values.first as? INNoteContent)
        let original = try #require(append.targetNote)
        let reply = INAppendToNoteIntentResponse(code: .success, userActivity: nil)
        reply.note = INNote(title: original.title, contents: original.contents + [try #require(append.content)],
            groupName: original.groupName, createdDateComponents: original.createdDateComponents,
            modifiedDateComponents: end, identifier: original.identifier)
        let revised = try value(INInteraction(intent: append, response: reply), \INAppendToNoteIntentResponse.note)
        #expect(original.contents.count == 1 && original.modifiedDateComponents == nil)
        let choices = INNoteResolutionResult.disambiguation(with: [original, revised])
        let search = INSearchForNotebookItemsIntent(title: original.title, content: "Bus", itemType: .note,
            status: .unknown, location: nil, locationSearchType: .unknown, dateTime: window, dateSearchType: .byModifiedDate,
            temporalEventTriggerTypes: [.notScheduled], taskPriority: .unknown, notebookItemIdentifier: original.identifier)
        let found = INSearchForNotebookItemsIntentResponse(code: .success, userActivity: nil)
        found.sortType = .byDate
        found.notes = choices.values.compactMap { $0 as? INNote }.filter {
            $0.identifier == search.notebookItemIdentifier && $0.modifiedDateComponents == search.dateTime?.endDateComponents
        }
        let notes = try value(INInteraction(intent: search, response: found), \INSearchForNotebookItemsIntentResponse.notes)
        #expect(search.itemType == .note && search.dateSearchType == .byModifiedDate && found.sortType == .byDate)
        #expect(notes.count == 1 && notes.first?.title.spokenPhrase == "Route" && notes.first?.groupName == group)
        let lines = try #require(notes.first?.contents as? [INTextNoteContent])
        #expect(lines.map(\.text) == ["Train", search.content])
    }
}

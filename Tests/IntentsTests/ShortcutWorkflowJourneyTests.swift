import CoreLocation
import Foundation
@testable import Intents
import Testing

@Suite struct ShortcutWorkflowJourneyTests {
    @available(*, deprecated)
    @Test func workoutShortcutsRetainTheirSpokenNameAndFocusContext() throws {
        let name = INSpeakableString(identifier: "evening", spokenPhrase: "Stretch", pronunciationHint: nil)
        #expect(name.identifier == "evening" && name.spokenPhrase == "Stretch")
        #expect(name.alternativeSpeakableMatches == nil)
        let paused = INPauseWorkoutIntent(workoutName: name)
        let resume = INResumeWorkoutIntent(workoutName: name)
        let end = INEndWorkoutIntent(workoutName: name)
        let cancel = INCancelWorkoutIntent(workoutName: name)
        let names = [paused.workoutName, resume.workoutName, end.workoutName, cancel.workoutName]
        #expect(Set(names.compactMap { $0 }) == [name])
        let reference = try #require(INShortcutReference(intent: resume))
        let copy = try #require(reference.copy(with: nil) as? INShortcutReference)
        #expect(copy !== reference && copy.intent === resume)
        let shortcut = try #require(INShortcut(intent: resume))
        #expect(Set([shortcut, .intent(resume)]).count == 1)
        #expect(INShareFocusStatusIntent(focusStatus: INFocusStatus(isFocused: true)).focusStatus?.isFocused == true)
        #expect(NSExtensionContext().intent == nil)
        let options: INShortcutAvailabilityOptions = [.sleepJournaling, .sleepMindfulness, .sleepPodcasts,
            .sleepReading, .sleepWrapUpYourDay, .sleepYogaAndStretching]
        #expect(options.rawValue == 123 && !options.contains(.sleepMusic))
    }

    @Test func shortcutSuggestionsUsePlaceTimeAndCardMetadata() {
        let area = CLCircularRegion(center: CLLocationCoordinate2D(latitude: 42, longitude: 12),
                                    radius: 200, identifier: "gym")
        let place = INLocationRelevanceProvider(region: area)
        #expect(place.region === area)
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let period = INDateRelevanceProvider(start: start, end: start.addingTimeInterval(3600))
        #expect(period.startDate == start && period.endDate?.timeIntervalSince(start) == 3600)
        #expect(INDateRelevanceProvider().endDate == nil)
        let providers: [INRelevanceProvider] = [INLocationRelevanceProvider(), INDailyRoutineRelevanceProvider()]
        #expect(providers.first is INLocationRelevanceProvider && providers.last is INDailyRoutineRelevanceProvider)
        let icon = INImage(named: "studio")
        let hint = INObject(identifier: "studio", display: "Studio", pronunciationHint: "studio")
        let label = INObject(identifier: "studio", display: "Studio", subtitle: "Floor 2", image: icon)
        let full = INObject(identifier: "studio", display: label.displayString, pronunciationHint: hint.pronunciationHint,
                            subtitle: label.subtitleString, image: label.displayImage)
        #expect(full.displayImage == icon && full.pronunciationHint == "studio")
        #expect(Set([hint, label, full]).count == 3)
        let card = INDefaultCardTemplate(title: full.displayString)
        let other = INDefaultCardTemplate(title: "Studio")
        #expect(card.isEqual(other) && card.hash == other.hash)
        card.subtitle = full.subtitleString
        #expect(card != other)
    }

    @Test func visualPassRequestAndMissingInputErrors() {
        let request = INGetVisualCodeIntent(visualCodeType: .transit)
        #expect(request.visualCodeType == .transit)
        let response = INGetVisualCodeIntentResponse(code: .success, userActivity: nil)
        let image = INImage(named: "pass")
        response.visualCodeImage = image
        #expect(response.visualCodeImage === image)
        let field = INParameter(for: INGetVisualCodeIntent.self, keyPath: "visualCodeType")
        let duplicate = INParameter(for: INGetVisualCodeIntent.self, keyPath: "visualCodeType")
        #expect(field.isEqual(to: duplicate) && field.isEqual(duplicate) && field.hash == duplicate.hash)
        let formatted = NSString.deferredLocalizedIntentsString(with: "Missing %d", table: "Travel", 2)
        let message = withVaList([2]) { NSString.deferredLocalizedIntentsString(with: "Missing %d", table: "Travel", arguments: $0) }
        #expect(formatted == message && formatted == "Missing 2")
        let error = INIntentError(.missingInformation, userInfo: ["field": field.parameterKeyPath])
        #expect(INIntentError.errorDomain == INIntentErrorDomain && error.errorCode == error.code.rawValue)
        #expect(error.errorUserInfo["field"] as? String == "visualCodeType")
        #expect(INPersonRelationship("guide").rawValue == "guide")
    }

    @available(*, deprecated)
    @Test func savedCarProfilesKeepNumericAndBooleanDefaultsSeparate() {
        final class Handler: NSObject, INSetProfileInCarIntentHandling, INGetCarPowerLevelStatusIntentHandling,
                             INGetCarPowerLevelStatusIntentResponseObserver {
            var updateCount = 0
            func handle(intent: INSetProfileInCarIntent,
                        completion: @escaping @Sendable (INSetProfileInCarIntentResponse) -> Void) {
                completion(INSetProfileInCarIntentResponse(code: .success, userActivity: nil))
            }
            func handle(intent: INGetCarPowerLevelStatusIntent,
                        completion: @escaping @Sendable (INGetCarPowerLevelStatusIntentResponse) -> Void) {
                completion(INGetCarPowerLevelStatusIntentResponse(code: .success, userActivity: nil))
            }
            func didUpdate(getCarPowerLevelStatus response: INGetCarPowerLevelStatusIntentResponse) {
                updateCount += 1
            }
        }
        let save = INSaveProfileInCarIntent(profileNumber: 2, profileLabel: "Driver")
        #expect(save.profileNumber == 2 && save.profileLabel == "Driver" && save.profileName == nil)
        let numbered = [
            INSetProfileInCarIntent(defaultProfile: 2),
            INSetProfileInCarIntent(profileLabel: "Driver", defaultProfile: 2),
            INSetProfileInCarIntent(profileName: "Driver", defaultProfile: 2),
            INSetProfileInCarIntent(profileNumber: 2, defaultProfile: 2),
            INSetProfileInCarIntent(profileNumber: 2, profileLabel: "Driver", defaultProfile: 2),
            INSetProfileInCarIntent(profileNumber: 2, profileName: "Driver", defaultProfile: 2)
        ]
        #expect(numbered.allSatisfy { $0.defaultProfile == 2 && $0.isDefaultProfile == nil })
        let named = [
            INSetProfileInCarIntent(profileLabel: save.profileLabel),
            INSetProfileInCarIntent(profileNumber: 2, profileLabel: save.profileLabel),
            INSetProfileInCarIntent(profileLabel: save.profileLabel, isDefaultProfile: true),
            INSetProfileInCarIntent(profileNumber: 2, profileLabel: save.profileLabel, isDefaultProfile: false)
        ]
        #expect(named.allSatisfy { $0.profileLabel == "Driver" && $0.defaultProfile == nil })
        #expect(named[2].isDefaultProfile == true && named[3].isDefaultProfile == false)
        let handler = Handler()
        handler.resolveDefaultProfile(forSetProfileInCar: named[0]) { result in
            #expect(result.outcome == .notRequired)
        }
        let power = INGetCarPowerLevelStatusIntent()
        handler.startSendingUpdates(for: power, to: handler)
        handler.stopSendingUpdates(for: power)
        #expect(handler.updateCount == 0)
    }
}

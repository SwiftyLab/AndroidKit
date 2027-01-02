@testable import AndroidJNIServices
import Foundation
import Testing
import UIKitPlatform

@Suite struct ProviderPlatformPathTests {
    @Test func missingCalendarFieldsDoNotGrantWriteAccess() {
        let payload = """
        [{"id":"readonly"},{"title":"Missing ID"},{"id":"local","color":-65536,"writable":true,"primary":true}]
        """
        let calendars = JNISystemApps.calendars(json: payload)
        #expect(calendars == [
            CalendarInfo(identifier: "readonly", title: "", allowsModifications: false),
            CalendarInfo(identifier: "local", title: "", color: 0xffff0000, isPrimary: true)
        ])
        #expect(JNISystemApps.calendars(json: nil).isEmpty)
        #expect(JNISystemApps.calendars(json: "{}").isEmpty)
    }

    @Test func incompleteDirectoryEntriesRetainTheirIdentifiers() throws {
        let group = try #require(JNIContacts.groups([["id": "12"], ["name": "No identifier"]]).first)
        #expect(group == ContactGroupRecord(identifier: "12", name: "", containerIdentifier: "local"))
        let accounts = JNIContacts.containers([["id": "other", "type": "unknown"], ["name": "No identifier"]])
        #expect(accounts == [ContactContainerRecord(identifier: "other", name: "", kind: .other)])
        let contact = try #require(JNISystemApps.contact(["identifier": "pat"]))
        #expect(contact.postalAddresses.isEmpty && !contact.hasDetails)
        #expect(JNIContacts.records(NSNull()).isEmpty)
        #expect(JNIContacts.groups(NSNull()).isEmpty)
        #expect(JNIContacts.containers(NSNull()).isEmpty)
        #expect(JNIContacts.savedIdentifiers(["ids": ["new": 12]]).isEmpty)
    }

    @Test func captureEventsUseFallbacksOnlyForMissingFailureMessages() {
        let decode = JNICameraSession.sessionEvent
        #expect(decode(1, -3, 0, nil) == .failed(code: -3, message: ""))
        #expect(decode(4, 43, 0, nil) == .photoFinished(token: 43, error: "Couldn't take the photo"))
        #expect(decode(4, 44, 1, nil) == .photoFinished(token: 44, error: nil))
        #expect(decode(6, 0, 0, nil) == .recordingFinished(error: "The recording failed"))
        #expect(decode(6, 1, 0, nil) == .recordingFinished(error: nil))
        guard case let .frameState(state) = decode(7, 3, 200, nil) else {
            Issue.record("Expected frame metadata")
            return
        }
        #expect(state.iso == 200 && state.isExposing && state.isFocusing)
        #expect(state.timestamp == 0 && state.greenGain == 1)
        #expect(state.grayWorldRedGain == 0 && state.grayWorldBlueGain == 0)
    }

    @Test func captureEventsCarryGrayWorldGainsAndSettledControls() {
        let decode = JNICameraSession.sessionEvent
        guard case let .frameState(state) = decode(7, 4, 100, "8000000 0.5 1.8 1.9 1 2.3 12.5 2.1 1.7") else {
            Issue.record("Expected frame metadata")
            return
        }
        #expect(state.exposureDuration == 0.008 && state.isBalancingWhite && state.timestamp == 12.5)
        #expect(state.grayWorldRedGain == 2.1 && state.grayWorldBlueGain == 1.7)
        #expect(decode(8, 5, 0, nil) == .controlsSettled(focus: true, exposure: false, whiteBalance: true))
    }

    @Test func missingCoordinatesAndMalformedDiscoveryPayloads() throws {
        let location = try #require(JNIMedia.coordinates("52.25,-0.5"))
        #expect(location.latitude == 52.25 && location.longitude == -0.5)
        #expect(JNIMedia.coordinates(nil) == nil)
        #expect(JNIMedia.coordinates("52.25,unknown") == nil)
        #expect(JNIServiceDiscovery.service("[]") == nil)
    }
}

@testable import AndroidJNIServices
import Foundation
import Testing
import UIKitPlatform

@Suite struct ContactAndPickerPayloadTests {
    @Test func savedContactCanBeReadByBothProviderAndPicker() throws {
        let fields: [String: Any] = [
            "identifier": "42", "givenName": "Rae", "hasImage": true, "imageData": "AAH/",
            "birthday": "--06-15", "phoneNumbers": [["label": "work", "value": "5550100"], ["value": "5550101"]],
            "emailAddresses": [["label": "broken"]],
            "postalAddresses": [["label": "home", "value": ["street": "10 Maple", "city": "Elm"]]],
            "instantMessageAddresses": [["label": "other", "value": ["username": "rae"]]]
        ]
        let contact = JNIContacts.record(fields)
        #expect(contact.imageData == [0, 1, 255] && contact.containerIdentifier == "local")
        #expect(contact.phoneNumbers.count == 2 && contact.phoneNumbers.last?.label == nil)
        #expect(contact.emailAddresses.isEmpty && contact.instantMessageAddresses.first?.value.service == "")
        let payload = JNIDocuments.json(JNIContacts.json(contact))
        let object = try #require(try JSONSerialization.jsonObject(with: Data(payload.utf8)) as? [String: Any])
        #expect(JNIContacts.record(object) == contact)
        let picked = try #require(JNISystemApps.contact(object))
        #expect(picked.givenName == "Rae" && picked.phoneNumbers == contact.phoneNumbers)
        #expect(picked.postalAddresses.first?.value.city == "Elm" && !picked.hasDetails)
        #expect(JNISystemApps.contact([:]) == nil)
        let incomplete = JNIContacts.record(["birthday": "", "imageData": "!"])
        #expect(incomplete.birthday == nil && incomplete.imageData == nil && incomplete.groupIdentifiers.isEmpty)
    }

    @Test func documentPickerHandlesPartialResultsCancellationAndFailure() {
        let payload = #"[{"path":"/drafts/a.pdf","mime":"application/pdf"},{"name":"missing"},{"path":"/b","dir":true,"name":"Archive","uri":"content://local/b"}]"#
        #expect(JNIDocuments.pickerResult(0, payload) == .picked([
            PickedFile(path: "/drafts/a.pdf", name: "a.pdf", mimeType: "application/pdf"),
            PickedFile(path: "/b", name: "Archive", sourceURI: "content://local/b", isDirectory: true)
        ]))
        #expect(JNIDocuments.pickerResult(1, payload) == .cancelled)
        #expect(JNIDocuments.pickerResult(-1, "offline") == .failed("offline"))
        #expect(JNIDocuments.files("malformed").isEmpty)
    }

    @Test func addressNamesPreferPremisesAndDoNotRepeatHouseNumbers() {
        let input = #"[{"feature":"10","subThoroughfare":"10","thoroughfare":"Maple"},{"premises":"Park"},{"lines":["Plaza"]},{"feature":"Inn"}]"#
        let results = JNILocation.addresses(input)
        #expect(results.compactMap(\.name) == ["10 Maple", "Park", "Plaza", "Inn"])
        #expect(results.flatMap(\.areasOfInterest) == ["Park"])
        #expect(JNILocation.addresses("{}").isEmpty)
    }

    @Test func cameraMetadataUsesNanosecondsAndDefaultsMissingColorChannels() {
        let complete = JNICameraSession.frameState(flags: 5, iso: 80, "250000000 1.5 2 3 1 4 123")
        #expect(complete.exposureDuration == 0.25 && complete.iso == 80 && complete.timestamp == 123)
        #expect(complete.isFocusing && !complete.isExposing && complete.isBalancingWhite)
        #expect(complete.redGain == 3 && complete.blueGain == 4)
        let partial = JNICameraSession.frameState(flags: 2, iso: 100, "unknown 0")
        #expect(partial.isExposing && partial.exposureDuration == 0)
        #expect(partial.redGain == 1 && partial.greenGain == 1 && partial.blueGain == 1)
    }

    @Test func spellingFlagsAndAccessibilityDefaults() {
        #expect(JNITextServices.result("2\tpear\t\tpair") == SpellCheckResult(isMisspelled: true, suggestions: ["pear", "pair"]))
        #expect(!JNITextServices.result("3\tpear").isMisspelled)
        #expect(JNITextServices.result("bad") == SpellCheckResult(isMisspelled: false))
        #expect(JNIAccessibility.daltonizerMode(nil) == 12)
        #expect(JNIAccessibility.daltonizerMode(-1) == 12)
        #expect(JNIAccessibility.daltonizerMode(0) == 0)
    }
}

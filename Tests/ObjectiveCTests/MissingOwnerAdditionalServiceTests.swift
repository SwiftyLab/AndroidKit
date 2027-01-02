@testable import ObjectiveC
import XCTest

extension RuntimeCompatibilityTests {
    func testMissingDictionaryOwnerReportsTheWholeKeyPath() {
        let profile = NSMutableDictionary(dictionary: ["name": "Draft"])
        var failures: [String] = []
        KeyValueCoding.undefinedKeyHandler = { owner, path in
            XCTAssertTrue((owner as? NSMutableDictionary) === profile)
            failures.append(path)
        }
        profile.setValue("Lobby", forKeyPath: "address.street")
        XCTAssertEqual(failures, ["address.street"])
        XCTAssertNil(profile["address"])
        XCTAssertEqual(profile["name"] as? String, "Draft")
    }

    func testUnsupportedWildcardObserverIsRejectedBeforeRegistration() {
        var failures: [String] = []
        SelectorDispatch.failureHandler = { failures.append($0.description) }
        let center = NotificationCenter()
        center.addObserver(NSObject(), selector: Selector("didUpdate:"), name: nil, object: nil)
        XCTAssertEqual(failures.count, 1)
        XCTAssertTrue(failures.first?.contains("notifications") == true)
        XCTAssertEqual(SelectorObservers.shared.count(center: center), 0)
    }
}

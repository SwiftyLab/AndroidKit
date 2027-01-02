import Foundation
import Intents
import Testing
import UIKitPlatform

final class FakeFocusStatus: FocusStatusService, @unchecked Sendable {
    var focused: Bool?
    init(_ focused: Bool?) { self.focused = focused }
    func isFocused() -> Bool? { focused }
}

@Suite(.serialized) struct FocusStatusTests {
    private let key = "AndroidKit.INFocusStatusCenter.authorized"

    @Test func theStatusNeedsAuthorizationFirst() async {
        UserDefaults.standard.removeObject(forKey: key)
        defer { UserDefaults.standard.removeObject(forKey: key) }
        let service = FakeFocusStatus(true)
        DeviceFeatureServices.focusStatusOverride = service
        defer { DeviceFeatureServices.focusStatusOverride = nil }
        let center = INFocusStatusCenter.default
        #expect(center.authorizationStatus == .notDetermined)
        #expect(center.focusStatus.isFocused == nil)

        let status = await center.requestAuthorization()
        #expect(status == .authorized)
        #expect(center.authorizationStatus == .authorized)
        #expect(center.focusStatus.isFocused == true)
        service.focused = false
        #expect(center.focusStatus.isFocused == false)

        await withCheckedContinuation { continuation in
            center.requestAuthorization { status in
                #expect(status == .authorized)
                continuation.resume()
            }
        }
    }

    @Test func withoutTheServiceTheStatusIsUnknown() {
        UserDefaults.standard.set(true, forKey: key)
        defer { UserDefaults.standard.removeObject(forKey: key) }
        DeviceFeatureServices.focusStatusOverride = nil
        #expect(INFocusStatusCenter.default.focusStatus.isFocused == nil)
    }
}

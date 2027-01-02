import AdSupport
import AppTrackingTransparency
import Foundation
import Testing
import UIKitPlatform

/// Google Play services' advertising ID service as a test sets it: its answer, and how often it was asked.
private final class FakeAdvertisingId: AdvertisingIdService, @unchecked Sendable {
    private let lock = NSLock()
    private var _answer: AdvertisingIdInfo?
    private var _asked = 0

    init(_ answer: AdvertisingIdInfo?) { _answer = answer }

    var answer: AdvertisingIdInfo? {
        get { lock.withLock { _answer } }
        set { lock.withLock { _answer = newValue } }
    }
    var asked: Int { lock.withLock { _asked } }

    func advertisingInfo() -> AdvertisingIdInfo? {
        lock.withLock {
            _asked += 1
            return _answer
        }
    }
}

/// A clock a test moves by hand.
private final class AdvertisingIdTestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var _now = Date(timeIntervalSince1970: 1_000_000)
    var now: Date { lock.withLock { _now } }
    func advance(_ seconds: TimeInterval) { lock.withLock { _now += seconds } }
}

private let personalID = "6F9619FF-8B86-4011-B42D-00C04FC964FF"
private let zeros = "00000000-0000-0000-0000-000000000000"

@Suite struct PlayServicesAdvertisingTests {
    private func cache(_ service: FakeAdvertisingId?, onMain: Bool = false, clock: AdvertisingIdTestClock = AdvertisingIdTestClock()) -> AdvertisingIdCache {
        AdvertisingIdCache(maximumAge: 60, isMainThread: { onMain }, now: { clock.now }, service: { service })
    }

    @Test func aPersonalizedIDIsAuthorizedAndGiven() async {
        let cache = cache(FakeAdvertisingId(AdvertisingIdInfo(id: personalID, isLimitAdTrackingEnabled: false)))
        #expect(PlayServicesTrackingAuthorizationProvider(cache: cache).trackingAuthorizationStatus == .authorized)
        #expect(PlayServicesAdvertisingIdentifierProvider(cache: cache).advertisingIdentifier.uuidString == personalID)
    }

    @Test func anOptOutIsDeniedAndGivesZeros() {
        let cache = cache(FakeAdvertisingId(AdvertisingIdInfo(id: personalID, isLimitAdTrackingEnabled: true)))
        #expect(PlayServicesTrackingAuthorizationProvider(cache: cache).trackingAuthorizationStatus == .denied)
        #expect(PlayServicesAdvertisingIdentifierProvider(cache: cache).advertisingIdentifier.uuidString == zeros)
    }

    @Test func aDeletedIDIsDenied() {
        // Android 12 and later give zeros once the user deletes the ID, as 13 does without the AD_ID permission.
        let cache = cache(FakeAdvertisingId(AdvertisingIdInfo(id: zeros, isLimitAdTrackingEnabled: false)))
        #expect(PlayServicesTrackingAuthorizationProvider(cache: cache).trackingAuthorizationStatus == .denied)
        #expect(PlayServicesAdvertisingIdentifierProvider(cache: cache).advertisingIdentifier.uuidString == zeros)
    }

    @Test func withoutPlayServicesTrackingIsRestricted() async {
        let missing = FakeAdvertisingId(nil)
        let answered = cache(missing)
        #expect(PlayServicesTrackingAuthorizationProvider(cache: answered).trackingAuthorizationStatus == .restricted)
        #expect(PlayServicesAdvertisingIdentifierProvider(cache: answered).advertisingIdentifier.uuidString == zeros)
        let none = cache(nil)
        #expect(none.current() == .unavailable)
        #expect(await PlayServicesTrackingAuthorizationProvider(cache: none).requestTrackingAuthorization() == .restricted)
    }

    @Test func anAnswerIsKeptForAMinute() {
        let service = FakeAdvertisingId(AdvertisingIdInfo(id: personalID, isLimitAdTrackingEnabled: false))
        let clock = AdvertisingIdTestClock()
        let cache = cache(service, clock: clock)
        _ = cache.current()
        clock.advance(59)
        _ = cache.current()
        #expect(service.asked == 1)
        // The user opts out in Settings: the next look after a minute sees it.
        service.answer = AdvertisingIdInfo(id: personalID, isLimitAdTrackingEnabled: true)
        clock.advance(2)
        #expect(PlayServicesTrackingAuthorizationProvider(cache: cache).trackingAuthorizationStatus == .denied)
        #expect(service.asked == 2)
    }

    @Test func askingReadsTheChoiceAgain() async {
        let service = FakeAdvertisingId(AdvertisingIdInfo(id: personalID, isLimitAdTrackingEnabled: true))
        let cache = cache(service)
        let provider = PlayServicesTrackingAuthorizationProvider(cache: cache)
        #expect(provider.trackingAuthorizationStatus == .denied)
        service.answer = AdvertisingIdInfo(id: personalID, isLimitAdTrackingEnabled: false)
        #expect(await provider.requestTrackingAuthorization() == .authorized)
        #expect(service.asked == 2)
    }

    @Test func theMainThreadIsntBlocked() async throws {
        // On the main thread the status is not determined until Play services first answers, in the background.
        let service = FakeAdvertisingId(AdvertisingIdInfo(id: personalID, isLimitAdTrackingEnabled: false))
        let cache = cache(service, onMain: true)
        let provider = PlayServicesTrackingAuthorizationProvider(cache: cache)
        #expect(provider.trackingAuthorizationStatus == .notDetermined)
        let deadline = Date().addingTimeInterval(5)
        while provider.trackingAuthorizationStatus != .authorized, Date() < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(provider.trackingAuthorizationStatus == .authorized)
        #expect(service.asked == 1)
    }

    @Test func theBridgesAnswerIsTheIDAndTheOptOut() {
        #expect(AdvertisingIdInfo(bridgeAnswer: "\(personalID)\n0") == AdvertisingIdInfo(id: personalID, isLimitAdTrackingEnabled: false))
        #expect(AdvertisingIdInfo(bridgeAnswer: "\(personalID)\n1")?.isLimitAdTrackingEnabled == true)
        #expect(AdvertisingIdInfo(bridgeAnswer: "") == nil)
        #expect(AdvertisingIdInfo(bridgeAnswer: "\n0") == nil)
        #expect(AdvertisingIdInfo(bridgeAnswer: personalID) == nil)
    }

    @Test func theDefaultsAskPlayServices() {
        #expect(ATTrackingManager.provider is PlayServicesTrackingAuthorizationProvider)
        #expect(ASIdentifierManager.provider is PlayServicesAdvertisingIdentifierProvider)
    }
}

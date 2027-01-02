import AdSupport
import AppTrackingTransparency
import Foundation
import Testing

/// Asks only in the expanded form, and calls the "learn more" action when it does.
final class ExpandedTrackingProvider: TrackingAuthorizationProvider, @unchecked Sendable {
    var trackingAuthorizationStatus: ATTrackingManager.AuthorizationStatus { .notDetermined }
    func requestTrackingAuthorization() async -> ATTrackingManager.AuthorizationStatus { .denied }
    func requestTrackingAuthorization(preferExpandedInterface: Bool,
                                      additionalInformationAction: (() -> Void)?) async -> ATTrackingManager.AuthorizationStatus {
        guard preferExpandedInterface else { return await requestTrackingAuthorization() }
        additionalInformationAction?()
        return .authorized
    }
}

final class FixedAdvertisingIdentifier: AdvertisingIdentifierProvider {
    let advertisingIdentifier = UUID(uuidString: "6F9619FF-8B86-4011-B42D-00C04FC964FF")!
}

@Suite(.serialized) struct TrackingTests {
    @Test func restrictedAndZeroByDefault() async {
        #expect(ATTrackingManager.trackingAuthorizationStatus == .restricted)
        #expect(await ATTrackingManager.requestTrackingAuthorization() == .restricted)
        #expect(ASIdentifierManager.shared().advertisingIdentifier.uuidString == "00000000-0000-0000-0000-000000000000")
    }

    @Test func callbackForm() async {
        let status = await withCheckedContinuation { (done: CheckedContinuation<ATTrackingManager.AuthorizationStatus, Never>) in
            ATTrackingManager.requestTrackingAuthorization { done.resume(returning: $0) }
        }
        #expect(status == .restricted)
    }

    @Test func providersAnswer() async {
        let original = ATTrackingManager.provider
        let originalID = ASIdentifierManager.provider
        defer {
            ATTrackingManager.provider = original
            ASIdentifierManager.provider = originalID
        }
        ATTrackingManager.provider = DefaultTrackingAuthorizationProvider(status: .authorized)
        ASIdentifierManager.provider = FixedAdvertisingIdentifier()
        let state: String = switch ATTrackingManager.trackingAuthorizationStatus {
        case .notDetermined: "notDetermined"
        case .restricted: "restricted"
        case .denied: "denied"
        case .authorized: "authorized"
        @unknown default: "unknown"
        }
        #expect(state == "authorized")
        #expect(ASIdentifierManager.shared().advertisingIdentifier.uuidString == "6F9619FF-8B86-4011-B42D-00C04FC964FF")
    }

    @Test func expandedInterfaceFallsBackToThePlainRequest() async {
        #expect(await ATTrackingManager.requestTrackingAuthorization(preferExpandedInterface: true,
                                                                     additionalInformationAction: nil) == .restricted)
    }

    @Test func expandedInterfaceReachesTheProvider() async {
        let original = ATTrackingManager.provider
        defer { ATTrackingManager.provider = original }
        ATTrackingManager.provider = ExpandedTrackingProvider()
        let calls = TrackingCallCounter()
        #expect(await ATTrackingManager.requestTrackingAuthorization(preferExpandedInterface: true,
                                                                     additionalInformationAction: { calls.add() }) == .authorized)
        #expect(calls.value == 1)
        let status = await withCheckedContinuation { (done: CheckedContinuation<ATTrackingManager.AuthorizationStatus, Never>) in
            ATTrackingManager.requestTrackingAuthorization(preferExpandedInterface: false, additionalInformationAction: { calls.add() }) {
                done.resume(returning: $0)
            }
        }
        #expect(status == .denied)
        #expect(calls.value == 1)
    }
}

final class TrackingCallCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    var value: Int { lock.withLock { count } }
    func add() { lock.withLock { count += 1 } }
}

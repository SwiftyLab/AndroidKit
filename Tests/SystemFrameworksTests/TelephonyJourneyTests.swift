@testable import CoreTelephony
import Foundation
import Testing
import UIKitPlatform

private final class ServiceDelegate: NSObject, CTTelephonyNetworkInfoDelegate {}

@Suite struct TelephonyJourneyTests {
    @Test(.sharedState) func typedRadioChangePreservesTheServiceIdentifier() {
        typealias Message = CTTelephonyNetworkInfo.RadioAccessTechnologyDidChangeMessage
        let original = _TelephonyWatcher.postsMessages
        defer { _TelephonyWatcher.postsMessages = original }
        _ = NotificationCenter.BaseMessageIdentifier<Message>.radioAccessTechnologyDidChange
        #expect(_TelephonyWatcher.postsMessages)
        let change = Message(serviceIdentifier: "mobile-data")
        let notification = Message.makeNotification(change)
        #expect(notification.name == .CTServiceRadioAccessTechnologyDidChange)
        #expect(Message.makeMessage(notification)?.serviceIdentifier == change.serviceIdentifier)
        #expect(Message.makeMessage(Notification(name: notification.name, object: nil)) == nil)
    }

    @available(*, deprecated)
    @Test func serviceAndCallHandlersPreserveTheSelectedCarrierAndCallIdentity() throws {
        let source = FakeTelephony(CellularProviderDetails(carrierName: "Local", mobileCountryCode: "001",
            mobileNetworkCode: "02", isoCountryCode: "xx"), type: 13)
        let info = CTTelephonyNetworkInfo(source: source)
        let carrier = try #require(info.subscriberCellularProvider)
        #expect(info.currentRadioAccessTechnology == CTRadioAccessTechnologyLTE)
        let delegate = ServiceDelegate()
        info.delegate = delegate
        info.delegate?.dataServiceIdentifierDidChange(try #require(info.dataServiceIdentifier))
        var received: String?
        info.subscriberCellularProviderDidUpdateNotifier = { received = $0.carrierName }
        info.subscriberCellularProviderDidUpdateNotifier?(carrier)
        #expect(received == "Local")
        info.subscriberCellularProviderDidUpdateNotifier = nil
        #expect(info.subscriberCellularProviderDidUpdateNotifier == nil)

        let center = CTCallCenter()
        let incoming = CTCall(callID: "call-1", callState: CTCallStateIncoming)
        let connected = CTCall(callID: incoming.callID, callState: CTCallStateConnected)
        var events = Set<CTCall>()
        center.callEventHandler = { events.insert($0) }
        center.callEventHandler?(incoming)
        center.callEventHandler?(CTCall(callID: incoming.callID, callState: incoming.callState))
        center.callEventHandler?(connected)
        center.callEventHandler = nil
        #expect(events.count == 2 && connected.callState == CTCallStateConnected)
        #expect(center.callEventHandler == nil && CTSubscriberInfo.subscriber().carrierToken == nil)
        #expect(CTTelephonyNetworkInfo().delegate == nil)
        let provisioning = CTCellularPlanProvisioning()
        #expect(provisioning.supportsCellularPlan() == provisioning.supportsEmbeddedSIM)
    }

    @Test func planExpirationSurvivesSecureCodingInUTC() throws {
        let lifecycle = CTCellularPlanProperties.lifecycle()
        lifecycle.expirationDate = DateComponents(year: 2027, month: 11, day: 6, hour: 14, minute: 15)
        #expect(CTCellularPlanProperties.lifecycle.supportsSecureCoding)
        let encoder = NSKeyedArchiver(requiringSecureCoding: true)
        lifecycle.encode(with: encoder)
        encoder.finishEncoding()
        let decoder = try NSKeyedUnarchiver(forReadingFrom: encoder.encodedData)
        defer { decoder.finishDecoding() }
        let saved = CTCellularPlanProperties.lifecycle(coder: decoder)
        let expiry = try #require(saved?.expirationDate)
        #expect(expiry.year == 2027 && expiry.month == 11 && expiry.day == 6)
        #expect(expiry.hour == 14 && expiry.minute == 15 && expiry.timeZone?.secondsFromGMT() == 0)
    }
}

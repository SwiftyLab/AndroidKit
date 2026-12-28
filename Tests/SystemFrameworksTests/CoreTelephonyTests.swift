// lint-allow: description: the enums' descriptions are their case names, as on iOS.
import Foundation
@testable import CoreTelephony
import Testing
import UIKitPlatform

final class FakeTelephony: TelephonyService, @unchecked Sendable {
    var provider: CellularProviderDetails?
    var type: Int32?
    var embedded = false
    init(_ provider: CellularProviderDetails?, type: Int32? = nil) {
        self.provider = provider
        self.type = type
    }
    func cellularProvider() -> CellularProviderDetails? { provider }
    func dataNetworkType() -> Int32? { type }
    func supportsEmbeddedSubscriptions() -> Bool { embedded }
}

/// Counts the notifications posted with a name.
final class NotificationCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var objects: [String] = []
    private var token: (any NSObjectProtocol)?
    init(_ name: Notification.Name) {
        token = NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { [weak self] note in
            let object = note.object as? String ?? ""
            self?.lock.withLock { self?.objects.append(object) }
        }
    }
    deinit { if let token { NotificationCenter.default.removeObserver(token) } }
    var all: [String] { lock.withLock { objects } }
}

@Suite struct CoreTelephonyTests {
    @Test func operatorValuesSplitIntoCodes() {
        let details = CellularProviderDetails(simOperatorName: "Example Mobile", simOperator: "310260", simCountryIso: "US")
        #expect(details.carrierName == "Example Mobile")
        #expect(details.mobileCountryCode == "310")
        #expect(details.mobileNetworkCode == "260")
        #expect(details.isoCountryCode == "us")
        let empty = CellularProviderDetails(simOperatorName: "", simOperator: "", simCountryIso: nil)
        #expect(empty == CellularProviderDetails())
    }

    @Test func carrierAndTechnologyOfTheOneService() throws {
        let info = CTTelephonyNetworkInfo(source: FakeTelephony(
            CellularProviderDetails(carrierName: "Example", mobileCountryCode: "001", mobileNetworkCode: "01", isoCountryCode: "xx"),
            type: 13))
        let providers = try #require(info.serviceSubscriberCellularProviders)
        #expect(providers.count == 1)
        let key = try #require(info.dataServiceIdentifier)
        #expect(providers[key]?.carrierName == "Example")
        #expect(providers[key]?.mobileNetworkCode == "01")
        #expect(info.serviceCurrentRadioAccessTechnology?[key] == CTRadioAccessTechnologyLTE)
    }

    @Test func noSimMeansNoCarrier() {
        let info = CTTelephonyNetworkInfo(source: FakeTelephony(nil))
        #expect(info.serviceSubscriberCellularProviders == nil)
        #expect(info.dataServiceIdentifier == nil)
        #expect(info.serviceCurrentRadioAccessTechnology == nil)
        #expect(CTTelephonyNetworkInfo(source: nil).serviceSubscriberCellularProviders == nil)
    }

    @Test func androidNetworkTypes() {
        #expect(CTTelephonyNetworkInfo.radioAccessTechnology(networkType: 20) == CTRadioAccessTechnologyNR)
        #expect(CTTelephonyNetworkInfo.radioAccessTechnology(networkType: 2) == CTRadioAccessTechnologyEdge)
        #expect(CTTelephonyNetworkInfo.radioAccessTechnology(networkType: 0) == nil)
    }

    @Test func cellularDataFollowsDataSaver() async {
        let connectivity = FakeConnectivity(nil)
        let data = CTCellularData(connectivity: connectivity)
        #expect(data.restrictedState == .restrictedStateUnknown)
        connectivity.change(to: NetworkPathSnapshot(isSatisfied: true, transports: [.cellular], isConstrained: true))
        #expect(data.restrictedState == .restricted)
        // Lets the change's own report run first.
        await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        let states: [CTCellularDataRestrictedState] = await withCheckedContinuation { continuation in
            nonisolated(unsafe) var seen: [CTCellularDataRestrictedState] = []
            data.cellularDataRestrictionDidUpdateNotifier = { state in
                seen.append(state)
                if seen.count == 2 { continuation.resume(returning: seen) }
            }
            // After the first call (the state now), a change.
            DispatchQueue.main.async {
                connectivity.change(to: NetworkPathSnapshot(isSatisfied: true, transports: [.cellular]))
            }
        }
        #expect(states == [.restricted, .notRestricted])
        #expect(CTCellularDataRestrictedState(rawValue: 2) == .notRestricted)
        #expect(CTCellularData(connectivity: nil).restrictedState == .restrictedStateUnknown)
    }

    @Test func oneSubscriberForTheDataSIM() {
        let subscriber = CTSubscriber(source: FakeTelephony(CellularProviderDetails(carrierName: "Example")))
        #expect(subscriber.isSIMInserted)
        #expect(subscriber.identifier == CTTelephonyNetworkInfo(source: FakeTelephony(CellularProviderDetails())).dataServiceIdentifier)
        #expect(subscriber.carrierToken == nil)
        #expect(!subscriber.refreshCarrierToken())
        #expect(!CTSubscriber(source: FakeTelephony(nil)).isSIMInserted)
        #expect(CTSubscriberInfo.subscribers().count == 1)
    }

    @Test func embeddedSIMSupportComesFromTheService() {
        let telephony = FakeTelephony(nil)
        let provisioning = CTCellularPlanProvisioning(source: telephony)
        #expect(!provisioning.supportsEmbeddedSIM)
        telephony.embedded = true
        #expect(provisioning.supportsEmbeddedSIM)
        #expect(provisioning.supportsCellularPlan())
        #expect(!CTCellularPlanProvisioning(source: nil).supportsEmbeddedSIM)
    }

    @Test func planValuesRoundTripThroughCoding() throws {
        let request = CTCellularPlanProvisioningRequest()
        request.address = "smdp.example.com"
        request.matchingID = "ABC-123"
        request.iccid = "8901"
        let data = try NSKeyedArchiver.archivedData(withRootObject: request, requiringSecureCoding: true)
        let decoded = try #require(try NSKeyedUnarchiver.unarchivedObject(ofClass: CTCellularPlanProvisioningRequest.self, from: data))
        #expect(decoded.address == "smdp.example.com")
        #expect(decoded.matchingID == "ABC-123")
        #expect(decoded.iccid == "8901")
        #expect(decoded.eid == nil)

        let properties = CTCellularPlanProperties()
        properties.simCapability = .dataOnly
        properties.supportedRegionCodes = [Locale.Region("US"), Locale.Region("CA")]
        let lifecycle = CTCellularPlanProperties.lifecycle()
        lifecycle.expirationDate = DateComponents(calendar: Calendar(identifier: .gregorian), timeZone: TimeZone(identifier: "UTC"),
                                                  year: 2030, month: 6, day: 1)
        properties.lifecycleProperties = lifecycle
        let archived = try NSKeyedArchiver.archivedData(withRootObject: properties, requiringSecureCoding: true)
        let back = try #require(try NSKeyedUnarchiver.unarchivedObject(ofClass: CTCellularPlanProperties.self, from: archived))
        #expect(back.simCapability == .dataOnly)
        #expect(back.supportedRegionCodes.map(\.identifier) == ["US", "CA"])
        #expect(back.lifecycleProperties?.expirationDate.year == 2030)
        #expect(back.lifecycleProperties?.expirationDate.month == 6)
    }

    @Test func errorsAndConstants() {
        let error = CTError(domain: Int32(kCTErrorDomainPOSIX), error: 2)
        #expect(error.domain == 1 && error.error == 2)
        #expect(CTError().domain == Int32(kCTErrorDomainNoError))
        #expect(kCTErrorDomainMach == 2)
        #expect(CTCellularPlanProvisioningAddPlanResult(rawValue: 2) == .success)
        #expect(CTQuickSwitchState.passive.rawValue == 3)
    }

    @Test func technologyAndCarrierChangesAreReported() {
        let telephony = FakeTelephony(CellularProviderDetails(carrierName: "One"), type: 13)
        let watcher = _TelephonyWatcher(telephony: telephony, connectivity: FakeConnectivity(nil))
        let info = CTTelephonyNetworkInfo(source: telephony)
        nonisolated(unsafe) var updated: [String] = []
        info.serviceSubscriberCellularProvidersDidUpdateNotifier = { updated.append($0) }
        watcher.add(info)
        let posts = NotificationCounter(.CTServiceRadioAccessTechnologyDidChange)
        watcher.check()
        #expect(posts.all.isEmpty && updated.isEmpty)
        telephony.type = 20
        watcher.check()
        #expect(posts.all == [CTTelephonyNetworkInfo.serviceKey])
        telephony.provider = CellularProviderDetails(carrierName: "Two")
        watcher.check()
        #expect(updated == [CTTelephonyNetworkInfo.serviceKey])
        #expect(posts.all.count == 1)

        let message = CTTelephonyNetworkInfo.RadioAccessTechnologyDidChangeMessage(serviceIdentifier: "x")
        let note = CTTelephonyNetworkInfo.RadioAccessTechnologyDidChangeMessage.makeNotification(message)
        #expect(note.name == .CTServiceRadioAccessTechnologyDidChange)
        #expect(CTTelephonyNetworkInfo.RadioAccessTechnologyDidChangeMessage.makeMessage(note)?.serviceIdentifier == "x")
    }
}


final class FakeSlicing: NetworkSlicingService, @unchecked Sendable {
    private let lock = NSLock()
    var offered: Set<NetworkSliceKind>?
    var outcome: Result<String, NetworkSliceFailure> = .success("rmnet2")
    private(set) var requested: [NetworkSliceKind] = []
    private(set) var deactivations = 0
    init(offered: Set<NetworkSliceKind>?) { self.offered = offered }
    func availableSlices() -> Set<NetworkSliceKind>? { lock.withLock { offered } }
    func activate(_ kind: NetworkSliceKind, completion: @escaping @Sendable (Result<String, NetworkSliceFailure>) -> Void) {
        let outcome = lock.withLock { requested.append(kind); return outcome }
        DispatchQueue.global().async { completion(outcome) }
    }
    func deactivate() { lock.withLock { deactivations += 1 } }
}

@Suite struct CTSlicingManagerTests {
    @Test func valuesMatchIOS() {
        #expect(CTSlicingManager.AppCategory.missionCritical.description == "missionCritical")
        #expect(CTSlicingManager.AppCategory.allCases.map(\.rawValue) == [6014, 9000, 9001, 9500])
        #expect(CTSlicingManager.TrafficClass.allCases.map(\.description).contains("responsiveAV"))
        let slice = CTSlicingManager.Slice(appCategory: .streaming, trafficClass: .video, networkInterfaceName: "rmnet1")
        #expect(slice == CTSlicingManager.Slice(appCategory: .streaming, trafficClass: .video, networkInterfaceName: "rmnet1"))
    }

    @Test func withoutSlicingNothingIsOffered() async throws {
        for service in [nil, FakeSlicing(offered: nil)] as [FakeSlicing?] {
            let manager = CTSlicingManager(service: { service })
            #expect(try await manager.availableSliceAppCategories.isEmpty)
            #expect(try await manager.activeSlices.isEmpty)
            do {
                try await manager.activatePreferredSliceForCategory(.gaming)
                Issue.record("Activating should throw")
            } catch let error as NSError {
                #expect(error.domain == NSPOSIXErrorDomain)
                #expect(error.code == Int(ENOTSUP))
            }
            try await manager.disableSlicing()
            #expect(service?.deactivations ?? 0 == 0)
        }
    }

    @Test func offeredKindsGiveTheirCategories() async throws {
        let manager = CTSlicingManager(service: { FakeSlicing(offered: [.lowLatency]) })
        #expect(try await manager.availableSliceAppCategories == [.gaming, .communication, .missionCritical])
        let streaming = CTSlicingManager(service: { FakeSlicing(offered: [.highBandwidth]) })
        #expect(try await streaming.availableSliceAppCategories == [.streaming])
    }

    @Test func activatingRoutesOverTheSlice() async throws {
        let fake = FakeSlicing(offered: [])
        let manager = CTSlicingManager(service: { fake })
        try await manager.activatePreferredSliceForCategory(.streaming)
        #expect(fake.requested == [.highBandwidth])
        #expect(try await manager.activeSlices == [CTSlicingManager.Slice(appCategory: .streaming, trafficClass: nil, networkInterfaceName: "rmnet2")])
        // The slice the app holds is offered.
        #expect(try await manager.availableSliceAppCategories == [.streaming])
        try await manager.activatePreferredSliceForCategory(.communication)
        #expect(fake.requested == [.highBandwidth, .lowLatency])
        #expect(try await manager.activeSlices.map(\.appCategory) == [.communication])
        try await manager.disableSlicing()
        #expect(fake.deactivations == 1)
        #expect(try await manager.activeSlices.isEmpty)
    }

    @Test func failuresAreIOSErrors() async throws {
        let cases: [(NetworkSliceFailure, Int32)] = [(.unavailable, ENETUNREACH), (.notPermitted, EPERM), (.declined, ECANCELED), (.unsupported, ENOTSUP)]
        for (failure, code) in cases {
            let fake = FakeSlicing(offered: [.lowLatency])
            fake.outcome = .failure(failure)
            let manager = CTSlicingManager(service: { fake })
            do {
                try await manager.activatePreferredSliceForCategory(.gaming)
                Issue.record("Activating should throw")
            } catch let error as NSError {
                #expect(error.domain == NSPOSIXErrorDomain)
                #expect(error.code == Int(code))
            }
            #expect(try await manager.activeSlices.isEmpty)
        }
    }
}

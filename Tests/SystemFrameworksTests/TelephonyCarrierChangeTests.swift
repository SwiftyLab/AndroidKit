@testable import CoreTelephony
import Foundation
import Testing
import UIKitPlatform

@Suite struct TelephonyCarrierChangeTests {
    @Test func anOlderArchiveWithNoAddressAndAnUnknownPlanFormatKeepsTheMatchingID() throws {
        let encoder = NSKeyedArchiver(requiringSecureCoding: true)
        encoder.encode("sample-plan" as NSString, forKey: "matchingID")
        encoder.encode(99, forKey: "simCapability")
        encoder.encode("GB" as NSString, forKey: "supportedRegionCodes")
        encoder.finishEncoding()
        let decoder = try NSKeyedUnarchiver(forReadingFrom: encoder.encodedData)
        defer { decoder.finishDecoding() }
        let request = try #require(CTCellularPlanProvisioningRequest(coder: decoder))
        let properties = try #require(CTCellularPlanProperties(coder: decoder))
        #expect(request.address.isEmpty && request.matchingID == "sample-plan")
        #expect(properties.simCapability == .dataAndVoice)
        #expect(properties.supportedRegionCodes.isEmpty)
        #expect(properties.lifecycleProperties == nil)
    }

    @MainActor @Test func carrierChangesReachOnlyTheLiveNetworkInfoInstances() async {
        let source = FakeTelephony(CellularProviderDetails(carrierName: "First"), type: 13)
        let path = FakeConnectivity(nil)
        var watcher: _TelephonyWatcher? = _TelephonyWatcher(telephony: source, connectivity: path)
        let updates = Inbox<String>()
        do {
            let retired = CTTelephonyNetworkInfo(source: source)
            retired.serviceSubscriberCellularProvidersDidUpdateNotifier = { _ in updates.put("retired") }
            watcher?.add(retired)
        }
        let live = CTTelephonyNetworkInfo(source: source)
        live.serviceSubscriberCellularProvidersDidUpdateNotifier = { updates.put($0) }
        watcher?.add(live)
        #expect(path.observerCount == 1)
        source.provider = CellularProviderDetails(carrierName: "Second")
        for _ in 0..<2 {
            path.change(to: NetworkPathSnapshot(isSatisfied: true, transports: [.cellular]))
        }
        await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } }
        let key = CTTelephonyNetworkInfo.serviceKey
        #expect(updates.all == [key])
        #expect(live.serviceSubscriberCellularProviders?[key]?.carrierName == "Second")
        watcher = nil
        #expect(path.observerCount == 0)
    }

    @Test func advertisedSlicingCategoriesAreUniqueAndRecognizedWithoutActivatingAny() async throws {
        let catalog = try await CTSlicingManager.shared.availableSliceAppCategories
        #expect(catalog == CTSlicingManager.AppCategory.allCases.filter { catalog.contains($0) })
    }

    @Test func incompleteFontFileNamesStillHaveStableFamilyKeys() {
        #expect(FontFile(path: "").family.isEmpty)
        #expect(FontFile(path: "...").family == "...")
        #expect(FontFile(path: "/fonts/---.ttf").family == "---")
        let narrow = FontFile(path: "/fonts/Book-Regular.ttf", axes: [.init(tag: 0x7764_7468, value: 80)])
        #expect(narrow.family == "Book Condensed")
    }
}

import Foundation
import Testing
@testable import UIKitFoundationShims

@Suite struct FieldMetadataEdgeTests {
    @Test func projectedKeysRetainPositionsOfMissingImportedValues() throws {
        let records: NSArray = [["name": "North"], ["code": "B"], ["name": "South"]]
        let names = try #require(KeyValueCoding.value(of: records, forKey: "name") as? NSArray)
        try #require(names.count == 3)
        #expect(names[0] as? String == "North")
        #expect(names[1] is NSNull)
        #expect(names[2] as? String == "South")
    }

    @Test func weakMembershipLooksPastReleasedObserversBeforeCompacting() {
        let observers = NSHashTable<NSObject>.weakObjects()
        var retired: NSObject? = NSObject()
        weak var weakRetired = retired
        let current = NSObject()
        observers.add(retired)
        observers.add(current)
        retired = nil
        #expect(weakRetired == nil)
        #expect(observers.member(current) === current)
        #expect(!observers.contains(NSObject()))
        #expect(observers.count == 1)
    }

    @Test func missingBundleUsesMainResourceLookupWithoutChangingDescriptionIdentity() {
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".bundle")
        let location = LocalizedStringResource.BundleDescription.atURL(missing)
        #expect(location.bundle.bundleURL == Bundle.main.bundleURL)
        #expect(location != .main)
    }

    @Test func ukTravelUsesMilesPerHourUnlessTheFormatExplicitlyPreservesInputUnits() {
        let locale = Locale(identifier: "en_GB")
        let speed = Measurement(value: 100, unit: UnitSpeed.kilometersPerHour)
        var style = Measurement<UnitSpeed>.FormatStyle(width: .abbreviated, locale: locale)
        let local = style.format(speed)
        #expect(local.contains(UnitSpeed.milesPerHour.symbol))
        style.usage = nil
        let source = style.format(speed)
        #expect(source.contains(UnitSpeed.kilometersPerHour.symbol))
        #expect(source != local)
        let distance = Measurement(value: 100, unit: UnitLength.meters)
        let lengths = Measurement<UnitLength>.FormatStyle(width: .abbreviated, locale: locale)
        #expect(lengths.format(distance).contains(UnitLength.meters.symbol))
    }
}

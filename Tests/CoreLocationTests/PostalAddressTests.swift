import Contacts
import Foundation
import Testing
import CoreLocation

/// A subclass whose address is set at creation and does not come from its parts.
private final class FixedAddressPlacemark: CLPlacemark, @unchecked Sendable {
    private let fixedAddress: CNPostalAddress?

    init(postalAddress: CNPostalAddress?) {
        fixedAddress = postalAddress
        super.init(placemark: CLPlacemark())
    }

    override var postalAddress: CNPostalAddress? { fixedAddress }
}

private final class RenamedStreetPlacemark: CLPlacemark, @unchecked Sendable {
    override var thoroughfare: String? { "New Road" }
}

private func requiresSendable<T: Sendable>(_ value: T) -> T { value }

private func address(street: String = "", city: String = "", state: String = "") -> CNMutablePostalAddress {
    let address = CNMutablePostalAddress()
    address.street = street
    address.city = city
    address.state = state
    return address
}

@Suite struct PostalAddressTests {
    @Test func placemarkPartsMakeTheAddress() throws {
        let placemark = CLPlacemark(
            location: CLLocation(latitude: 1, longitude: 2), name: "Corner Shop", thoroughfare: "Main Street",
            subThoroughfare: "12", locality: "Townsville", subLocality: "Old Quarter", administrativeArea: "ST",
            subAdministrativeArea: "Shire", postalCode: "12345", isoCountryCode: "XY", country: "Exampleland")
        let address = try #require(placemark.postalAddress)
        #expect(address.street == "12 Main Street")
        #expect(address.subLocality == "Old Quarter")
        #expect(address.city == "Townsville")
        #expect(address.subAdministrativeArea == "Shire")
        #expect(address.state == "ST")
        #expect(address.postalCode == "12345")
        #expect(address.country == "Exampleland")
        #expect(address.isoCountryCode == "XY")
        #expect(!(address is CNMutablePostalAddress))
    }

    @Test func placemarkWithoutAddressPartsHasNoAddress() {
        #expect(CLPlacemark().postalAddress == nil)
        #expect(CLPlacemark(location: CLLocation(latitude: 1, longitude: 2), name: "Only a name").postalAddress == nil)
        let streetOnly = CLPlacemark(location: nil, thoroughfare: "High Road")
        #expect(streetOnly.postalAddress?.street == "High Road")
        #expect(streetOnly.postalAddress?.city == "")
    }

    @Test func givenAddressComesBackAsACopy() {
        let given = address(street: "1 Main Street\nUnit 4", city: "Anytown", state: "")
        let placemark = CLPlacemark(location: CLLocation(latitude: 10, longitude: 20), name: "Sample", postalAddress: given)
        given.city = "Changed later"
        #expect(placemark.postalAddress?.street == "1 Main Street\nUnit 4")
        #expect(placemark.postalAddress?.city == "Anytown")
        #expect(placemark.thoroughfare == "1 Main Street\nUnit 4")
        #expect(placemark.locality == "Anytown")
        #expect(placemark.administrativeArea == nil)
        #expect(placemark.name == "Sample")
        #expect(CLPlacemark(location: CLLocation(latitude: 0, longitude: 0), name: nil, postalAddress: nil).postalAddress == nil)
        // An empty address is still an address.
        let empty = CLPlacemark(location: CLLocation(latitude: 0, longitude: 0), name: nil, postalAddress: CNPostalAddress())
        #expect(empty.postalAddress == CNPostalAddress())
    }

    @Test func copiesKeepTheAddress() {
        let original = CLPlacemark(location: CLLocation(latitude: 1, longitude: 1), name: nil,
                                   postalAddress: address(street: "2 Side Lane", city: "Village"))
        let copy = CLPlacemark(placemark: original)
        #expect(copy.postalAddress?.street == "2 Side Lane")
        #expect((original.copy() as? CLPlacemark)?.postalAddress == original.postalAddress)
        // A subclass's own address survives `init(placemark:)` too.
        let fixed = FixedAddressPlacemark(postalAddress: address(city: "Fixedville"))
        #expect(fixed.postalAddress?.city == "Fixedville")
        #expect(CLPlacemark(placemark: fixed).postalAddress?.city == "Fixedville")
        #expect(FixedAddressPlacemark(postalAddress: nil).postalAddress == nil)
        // A subclass that starts from a copy and overrides a part gets an address from its own parts.
        let renamed = RenamedStreetPlacemark(placemark: CLPlacemark(location: nil, thoroughfare: "Old Road", locality: "Town"))
        #expect(renamed.postalAddress?.street == "New Road")
        #expect(renamed.postalAddress?.city == "Town")
    }

    @Test func postalAddressIsSendable() async {
        let shared: CNPostalAddress = requiresSendable(address(city: "Anytown").copy() as! CNPostalAddress)
        let city = await Task.detached { shared.city }.value
        #expect(city == "Anytown")
    }
}

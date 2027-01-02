import Contacts
import Testing
@testable import MapKit

/// A placemark that replaces its address, built from another the way test doubles are.
private final class AddressedPlacemark: MKPlacemark, @unchecked Sendable {
    private let fixedAddress: CNPostalAddress?

    init(postalAddress: CNPostalAddress?) {
        fixedAddress = postalAddress
        super.init(placemark: MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: 0, longitude: 0)))
    }

    override var postalAddress: CNPostalAddress? { fixedAddress }
}

private func sampleAddress() -> CNMutablePostalAddress {
    let address = CNMutablePostalAddress()
    address.street = "1 Main St"
    address.city = "Springfield"
    address.state = "ST"
    address.postalCode = "12345"
    address.isoCountryCode = "XY"
    return address
}

@Suite struct PlacemarkPostalAddressTests {
    @Test func locationNameAndAddress() {
        let placemark = MKPlacemark(location: CLLocation(latitude: 3, longitude: 4), name: "Corner Shop", postalAddress: sampleAddress())
        #expect(placemark.coordinate.latitude == 3 && placemark.coordinate.longitude == 4)
        #expect(placemark.name == "Corner Shop")
        #expect(placemark.locality == "Springfield")
        #expect(placemark.countryCode == "XY")
        #expect(placemark.postalAddress == sampleAddress())
        #expect(placemark.title == "Corner Shop")
        #expect(placemark.subtitle == "1 Main St, Springfield, ST 12345")
        let bare = MKPlacemark(location: CLLocation(latitude: 5, longitude: 6), name: nil, postalAddress: nil)
        #expect(bare.postalAddress == nil)
        #expect(bare.coordinate.latitude == 5)
        #expect(!CLLocationCoordinate2DIsValid(MKPlacemark().coordinate))
    }

    @Test func coordinateAndAddress() {
        let address = sampleAddress()
        let placemark = MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: 1, longitude: 2), postalAddress: address)
        address.city = "Elsewhere"
        #expect(placemark.coordinate.longitude == 2)
        #expect(placemark.location?.coordinate.latitude == 1)
        #expect(placemark.thoroughfare == "1 Main St")
        #expect(placemark.postalAddress?.city == "Springfield")
        #expect(placemark.title == "1 Main St, Springfield, ST 12345")
        #expect(MKMapItem(placemark: placemark).placemark.postalAddress?.postalCode == "12345")
    }

    @Test func addressDictionariesMakeAnAddress() {
        let classic = MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: 1, longitude: 2),
                                  addressDictionary: ["Street": "1 Main St", "City": "Springfield", "ZIP": "12345"])
        #expect(classic.postalAddress?.street == "1 Main St")
        #expect(classic.postalAddress?.city == "Springfield")
        #expect(classic.postalAddress?.postalCode == "12345")
        let contactsKeys = MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: 1, longitude: 2), addressDictionary: [
            CNPostalAddressStreetKey: "2 High St", CNPostalAddressCityKey: "Shelbyville",
            CNPostalAddressStateKey: "ST", CNPostalAddressISOCountryCodeKey: "XY",
        ])
        #expect(contactsKeys.thoroughfare == "2 High St")
        #expect(contactsKeys.locality == "Shelbyville")
        #expect(contactsKeys.countryCode == "XY")
        #expect(MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: 1, longitude: 2)).postalAddress == nil)
    }

    @Test func subclassesOverrideTheAddress() {
        #expect(AddressedPlacemark(postalAddress: sampleAddress()).postalAddress?.city == "Springfield")
        #expect(AddressedPlacemark(postalAddress: nil).postalAddress == nil)
        #expect(cityOf(mapItem(at: CLLocation(latitude: 1, longitude: 1), named: "Spot")) == nil)
        #expect(cityOf(MKMapItem(placemark: MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: 1, longitude: 1),
                                                        postalAddress: sampleAddress()))) == "Springfield")
    }
}

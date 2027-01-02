// What a map marks: annotations (a coordinate with a title), the shapes and placemarks that are annotations, and
// the user's own location.

import Contacts
import Foundation
import CoreLocation

/// Something to mark on a map at a coordinate. `title` and `subtitle` are optional requirements on iOS; here
/// they're requirements with defaults that return nil, so a type that doesn't declare them still conforms.
public protocol MKAnnotation: NSObjectProtocol {
    var coordinate: CLLocationCoordinate2D { get }
    var title: String? { get }
    var subtitle: String? { get }
}

extension MKAnnotation {
    public var title: String? { nil }
    public var subtitle: String? { nil }
}

/// An annotation with a title and subtitle you set: the base of the point annotation and the overlay shapes.
open class MKShape: NSObject, MKAnnotation, @unchecked Sendable {
    open var title: String?
    open var subtitle: String?
    /// The shape's center; subclasses say where that is.
    open var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D() }
}

/// An annotation at a coordinate you set.
open class MKPointAnnotation: MKShape, @unchecked Sendable {
    private var _coordinate = CLLocationCoordinate2D()

    public override init() { super.init() }

    public init(coordinate: CLLocationCoordinate2D) {
        _coordinate = coordinate
        super.init()
    }

    public convenience init(coordinate: CLLocationCoordinate2D, title: String?, subtitle: String?) {
        self.init(coordinate: coordinate)
        self.title = title
        self.subtitle = subtitle
    }

    open override var coordinate: CLLocationCoordinate2D {
        get { _coordinate }
        set { _coordinate = newValue }
    }
}

/// The annotation for the device's location, which a map shows while `showsUserLocation` is on.
open class MKUserLocation: NSObject, MKAnnotation, @unchecked Sendable {
    var _location: CLLocation?
    var _updating = false

    public override init() { super.init() }

    /// Whether the map is getting location updates.
    open var isUpdating: Bool { _updating }
    /// The latest location, or nil before the first.
    open var location: CLLocation? { _location }
    /// Direction isn't tracked on Android; always nil.
    open var heading: CLHeading? { nil }
    open var coordinate: CLLocationCoordinate2D { location?.coordinate ?? kCLLocationCoordinate2DInvalid }
    open var title: String? = "My Location"
    open var subtitle: String?
}

/// A placemark that's also an annotation, so a map can show it.
open class MKPlacemark: CLPlacemark, MKAnnotation, @unchecked Sendable {
    private let _coordinate: CLLocationCoordinate2D

    public init(coordinate: CLLocationCoordinate2D) {
        _coordinate = coordinate
        super.init(location: CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude))
    }

    /// A placemark at a coordinate with an address, whose parts become the placemark's (the street is its
    /// `thoroughfare`, the city its `locality`…). `postalAddress` gives back a copy of the address.
    public init(coordinate: CLLocationCoordinate2D, postalAddress: CNPostalAddress) {
        _coordinate = coordinate
        func part(_ value: String) -> String? { value.isEmpty ? nil : value }
        super.init(location: CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude),
                   thoroughfare: part(postalAddress.street), locality: part(postalAddress.city),
                   subLocality: part(postalAddress.subLocality), administrativeArea: part(postalAddress.state),
                   subAdministrativeArea: part(postalAddress.subAdministrativeArea),
                   postalCode: part(postalAddress.postalCode), isoCountryCode: part(postalAddress.isoCountryCode),
                   country: part(postalAddress.country))
        _setPostalAddress(postalAddress)
    }

    /// CoreLocation's initializer from parts, at the location's coordinate (or an invalid one, without a location).
    /// Overriding it lets `MKPlacemark` inherit CoreLocation's convenience initializers, as
    /// `MKPlacemark(location:name:postalAddress:)` and `MKPlacemark()`.
    public override init(location: CLLocation?, name: String? = nil, thoroughfare: String? = nil,
                         subThoroughfare: String? = nil, locality: String? = nil, subLocality: String? = nil,
                         administrativeArea: String? = nil, subAdministrativeArea: String? = nil,
                         postalCode: String? = nil, isoCountryCode: String? = nil, country: String? = nil,
                         inlandWater: String? = nil, ocean: String? = nil, areasOfInterest: [String]? = nil,
                         region: CLRegion? = nil, timeZone: TimeZone? = nil) {
        _coordinate = location?.coordinate ?? kCLLocationCoordinate2DInvalid
        super.init(location: location, name: name, thoroughfare: thoroughfare, subThoroughfare: subThoroughfare,
                   locality: locality, subLocality: subLocality, administrativeArea: administrativeArea,
                   subAdministrativeArea: subAdministrativeArea, postalCode: postalCode,
                   isoCountryCode: isoCountryCode, country: country, inlandWater: inlandWater, ocean: ocean,
                   areasOfInterest: areasOfInterest, region: region, timeZone: timeZone)
    }

    /// A placemark with address parts under the keys iOS's address dictionaries use: "Name", "Street",
    /// "SubThoroughfare", "City", "SubLocality", "State", "SubAdministrativeArea", "ZIP", "Country" and
    /// "CountryCode", or else Contacts' `CNPostalAddress...Key` constants (`CNPostalAddressCityKey`…).
    public init(coordinate: CLLocationCoordinate2D, addressDictionary: [String: Any]?) {
        _coordinate = coordinate
        func text(_ key: String, _ contactsKey: String? = nil) -> String? {
            addressDictionary?[key] as? String ?? contactsKey.flatMap { addressDictionary?[$0] as? String }
        }
        super.init(location: CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude),
                   name: text("Name"), thoroughfare: text("Thoroughfare") ?? text("Street", CNPostalAddressStreetKey),
                   subThoroughfare: text("SubThoroughfare"), locality: text("City", CNPostalAddressCityKey),
                   subLocality: text("SubLocality", CNPostalAddressSubLocalityKey),
                   administrativeArea: text("State", CNPostalAddressStateKey),
                   subAdministrativeArea: text("SubAdministrativeArea", CNPostalAddressSubAdministrativeAreaKey),
                   postalCode: text("ZIP", CNPostalAddressPostalCodeKey),
                   isoCountryCode: text("CountryCode", CNPostalAddressISOCountryCodeKey),
                   country: text("Country", CNPostalAddressCountryKey))
    }

    /// A placemark taking another's address, at that placemark's coordinate.
    public override init(placemark: CLPlacemark) {
        _coordinate = placemark.location?.coordinate ?? kCLLocationCoordinate2DInvalid
        super.init(placemark: placemark)
    }

    open var coordinate: CLLocationCoordinate2D { _coordinate }
    open var title: String? { name ?? _formattedAddress }
    open var subtitle: String? { name == nil ? nil : _formattedAddress }
    open var countryCode: String? { isoCountryCode }

    /// The address on one line: street, city, state and postal code.
    var _formattedAddress: String? {
        let street = [subThoroughfare, thoroughfare].compactMap { $0 }.joined(separator: " ")
        let parts = [street.isEmpty ? nil : street, locality, [administrativeArea, postalCode].compactMap { $0 }.joined(separator: " ")]
            .compactMap { $0 }.filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }
}

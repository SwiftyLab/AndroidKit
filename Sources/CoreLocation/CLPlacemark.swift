import Contacts
import Foundation
import UIKitPlatform

/// A place's address and position, as a geocoder describes it.
///
/// Subclasses can override every property, as on iOS; `init(placemark:)` copies another placemark.
open class CLPlacemark: NSObject, NSCopying, @unchecked Sendable {
    private let fields: Fields
    /// The address given at creation (`init(location:name:postalAddress:)`, MapKit's `postalAddress:` forms), or
    /// copied from another placemark. Nil means `postalAddress` is made from the parts.
    private var givenPostalAddress: CNPostalAddress?

    struct Fields {
        var location: CLLocation?
        var region: CLRegion?
        var timeZone: TimeZone?
        var name, thoroughfare, subThoroughfare, locality, subLocality: String?
        var administrativeArea, subAdministrativeArea, postalCode, isoCountryCode, country: String?
        var inlandWater, ocean: String?
        var areasOfInterest: [String]?
    }

    /// A copy of another placemark.
    public init(placemark: CLPlacemark) {
        fields = Fields(
            location: placemark.location, region: placemark.region, timeZone: placemark.timeZone, name: placemark.name,
            thoroughfare: placemark.thoroughfare, subThoroughfare: placemark.subThoroughfare, locality: placemark.locality,
            subLocality: placemark.subLocality, administrativeArea: placemark.administrativeArea,
            subAdministrativeArea: placemark.subAdministrativeArea, postalCode: placemark.postalCode,
            isoCountryCode: placemark.isoCountryCode, country: placemark.country, inlandWater: placemark.inlandWater,
            ocean: placemark.ocean, areasOfInterest: placemark.areasOfInterest)
        // Keep the other's address only when it isn't the one its parts make, so that a subclass that starts from
        // a copy and overrides parts gets an address from its own parts.
        let address = placemark.postalAddress
        if address != placemark.addressFromParts {
            givenPostalAddress = address?.copy() as? CNPostalAddress
        }
    }

    /// A placemark from its parts. AndroidKit's own, as iOS has no public initializer like it: for geocoders and
    /// other frameworks (MapKit's `MKPlacemark`) built on CoreLocation.
    public init(location: CLLocation?, name: String? = nil, thoroughfare: String? = nil, subThoroughfare: String? = nil,
                locality: String? = nil, subLocality: String? = nil, administrativeArea: String? = nil,
                subAdministrativeArea: String? = nil, postalCode: String? = nil, isoCountryCode: String? = nil,
                country: String? = nil, inlandWater: String? = nil, ocean: String? = nil, areasOfInterest: [String]? = nil,
                region: CLRegion? = nil, timeZone: TimeZone? = nil) {
        fields = Fields(
            location: location, region: region, timeZone: timeZone, name: name, thoroughfare: thoroughfare,
            subThoroughfare: subThoroughfare, locality: locality, subLocality: subLocality,
            administrativeArea: administrativeArea, subAdministrativeArea: subAdministrativeArea, postalCode: postalCode,
            isoCountryCode: isoCountryCode, country: country, inlandWater: inlandWater, ocean: ocean,
            areasOfInterest: areasOfInterest)
    }

    /// A placemark with no location or address, as subclasses that override the properties start from.
    public override convenience init() {
        self.init(location: nil)
    }

    open var location: CLLocation? { fields.location }
    /// The area the place covers.
    open var region: CLRegion? { fields.region }
    /// Nil on Android: its geocoder doesn't report one.
    open var timeZone: TimeZone? { fields.timeZone }
    /// The place's name, e.g. a building's, or else its street address.
    open var name: String? { fields.name }
    /// The street.
    open var thoroughfare: String? { fields.thoroughfare }
    /// The number on the street.
    open var subThoroughfare: String? { fields.subThoroughfare }
    /// The city.
    open var locality: String? { fields.locality }
    /// The neighborhood or district.
    open var subLocality: String? { fields.subLocality }
    /// The state or province.
    open var administrativeArea: String? { fields.administrativeArea }
    /// The county.
    open var subAdministrativeArea: String? { fields.subAdministrativeArea }
    open var postalCode: String? { fields.postalCode }
    /// ISO 3166-1 alpha-2, e.g. "GB".
    open var isoCountryCode: String? { fields.isoCountryCode }
    open var country: String? { fields.country }
    open var inlandWater: String? { fields.inlandWater }
    open var ocean: String? { fields.ocean }
    open var areasOfInterest: [String]? { fields.areasOfInterest }

    /// The address as Contacts has it. A placemark made with an address gives that address back; any other gives
    /// one made from its parts (the street is the number then the street name, as `"1 Main Street"`), or nil if it
    /// has no address parts at all.
    open var postalAddress: CNPostalAddress? { givenPostalAddress ?? addressFromParts }

    /// The address that the placemark's parts (as its properties give them) make.
    private var addressFromParts: CNPostalAddress? {
        Self.postalAddress(
            subThoroughfare: subThoroughfare, thoroughfare: thoroughfare, subLocality: subLocality, locality: locality,
            subAdministrativeArea: subAdministrativeArea, administrativeArea: administrativeArea,
            postalCode: postalCode, country: country, isoCountryCode: isoCountryCode)
    }

    /// The address with the old Address Book keys: `Name`, `Street`, `SubThoroughfare`, `Thoroughfare`, `City`,
    /// `SubLocality`, `State`, `SubAdministrativeArea`, `ZIP`, `Country`, `CountryCode` and `FormattedAddressLines`.
    @available(*, deprecated, message: "Use postalAddress")
    open var addressDictionary: [AnyHashable: Any]? {
        var dictionary: [AnyHashable: Any] = [:]
        func put(_ key: String, _ value: String?) {
            if let value, !value.isEmpty { dictionary[key] = value }
        }
        put("Name", name)
        put("SubThoroughfare", subThoroughfare)
        put("Thoroughfare", thoroughfare)
        put("Street", [subThoroughfare, thoroughfare].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " "))
        put("SubLocality", subLocality)
        put("City", locality)
        put("SubAdministrativeArea", subAdministrativeArea)
        put("State", administrativeArea)
        put("ZIP", postalCode)
        put("Country", country)
        put("CountryCode", isoCountryCode)
        if let address = postalAddress {
            let lines = CNPostalAddressFormatter.string(from: address, style: .mailingAddress)
                .split(separator: "\n").map(String.init).filter { !$0.isEmpty }
            if !lines.isEmpty { dictionary["FormattedAddressLines"] = lines }
        }
        return dictionary.isEmpty ? nil : dictionary
    }

    /// One line of text for an address dictionary, for geocoding it.
    static func _addressString(from dictionary: [AnyHashable: Any]) -> String {
        if let lines = dictionary["FormattedAddressLines"] as? [String], !lines.isEmpty {
            return lines.joined(separator: ", ")
        }
        let street = (dictionary["Street"] as? String)
            ?? [dictionary["SubThoroughfare"], dictionary["Thoroughfare"]].compactMap { $0 as? String }.joined(separator: " ")
        let parts = [street] + ["SubLocality", "City", "SubAdministrativeArea", "State", "ZIP", "Country"].map {
            (dictionary[$0] as? String) ?? ""
        }
        return parts.filter { !$0.isEmpty }.joined(separator: ", ")
    }

    /// Makes `postalAddress` return `address` (a copy), for initializers in other modules of the package that take
    /// one. Call it only while initializing.
    package func _setPostalAddress(_ address: CNPostalAddress?) {
        givenPostalAddress = address?.copy() as? CNPostalAddress
    }

    open func copy(with zone: NSZone? = nil) -> Any { CLPlacemark(placemark: self) }

    open override var description: String {
        let parts = [name, thoroughfare, locality, administrativeArea, postalCode, country].compactMap { $0 }
        var text = parts.joined(separator: ", ")
        if let coordinate = location?.coordinate {
            text += " @ <\(String(format: "%+.8f,%+.8f", coordinate.latitude, coordinate.longitude))>"
        }
        return text
    }
}

extension CLPlacemark {
    /// A placemark at a location with a name and an address, as SiriKit's reservations and MapKit give their places.
    /// The address's parts become the placemark's (empty parts read as nil): its street is the `thoroughfare`, its
    /// city the `locality` and so on. `postalAddress` gives back a copy of `postalAddress`.
    ///
    /// On iOS this initializer comes with Intents; here it's CoreLocation's, so code that imports only CoreLocation
    /// or MapKit sees it too.
    public convenience init(location: CLLocation, name: String?, postalAddress: CNPostalAddress?) {
        func part(_ value: String?) -> String? { value.flatMap { $0.isEmpty ? nil : $0 } }
        self.init(location: location, name: name, thoroughfare: part(postalAddress?.street),
                  locality: part(postalAddress?.city), subLocality: part(postalAddress?.subLocality),
                  administrativeArea: part(postalAddress?.state),
                  subAdministrativeArea: part(postalAddress?.subAdministrativeArea),
                  postalCode: part(postalAddress?.postalCode), isoCountryCode: part(postalAddress?.isoCountryCode),
                  country: part(postalAddress?.country))
        _setPostalAddress(postalAddress)
    }

    /// An address from a placemark's parts, or nil when every part is nil or empty.
    static func postalAddress(subThoroughfare: String?, thoroughfare: String?, subLocality: String?, locality: String?,
                              subAdministrativeArea: String?, administrativeArea: String?, postalCode: String?,
                              country: String?, isoCountryCode: String?) -> CNPostalAddress? {
        let parts = [subThoroughfare, thoroughfare, subLocality, locality, subAdministrativeArea, administrativeArea,
                     postalCode, country, isoCountryCode]
        guard parts.contains(where: { !($0 ?? "").isEmpty }) else { return nil }
        let address = CNMutablePostalAddress()
        address.street = [subThoroughfare, thoroughfare].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ")
        address.subLocality = subLocality ?? ""
        address.city = locality ?? ""
        address.subAdministrativeArea = subAdministrativeArea ?? ""
        address.state = administrativeArea ?? ""
        address.postalCode = postalCode ?? ""
        address.country = country ?? ""
        address.isoCountryCode = isoCountryCode ?? ""
        return address.copy() as? CNPostalAddress
    }

    /// A placemark for a geocoder's address. Its region is a 100 m circle around it, named after the address.
    convenience init(address: GeocodedAddress) {
        var location: CLLocation?
        var region: CLRegion?
        if let latitude = address.latitude, let longitude = address.longitude {
            let coordinate = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
            location = CLLocation(latitude: latitude, longitude: longitude)
            let identifier = address.lines.isEmpty ? (address.name ?? "") : address.lines.joined(separator: ", ")
            region = CLCircularRegion(center: coordinate, radius: 100, identifier: identifier)
        }
        self.init(location: location, name: address.name, thoroughfare: address.thoroughfare,
                  subThoroughfare: address.subThoroughfare, locality: address.locality, subLocality: address.subLocality,
                  administrativeArea: address.administrativeArea, subAdministrativeArea: address.subAdministrativeArea,
                  postalCode: address.postalCode, isoCountryCode: address.countryCode, country: address.countryName,
                  areasOfInterest: address.areasOfInterest.isEmpty ? nil : address.areasOfInterest, region: region)
    }
}

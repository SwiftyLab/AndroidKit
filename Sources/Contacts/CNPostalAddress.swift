import Foundation

/// A postal address. Immutable; `CNMutablePostalAddress` is the one to build.
///
/// Sendable, as on iOS: share an immutable one across threads, not a `CNMutablePostalAddress` that's still changing.
open class CNPostalAddress: NSObject, NSCopying, NSMutableCopying, @unchecked Sendable {
    var _street = ""
    var _subLocality = ""
    var _city = ""
    var _subAdministrativeArea = ""
    var _state = ""
    var _postalCode = ""
    var _country = ""
    var _isoCountryCode = ""

    public override init() { super.init() }

    init(copying other: CNPostalAddress) {
        _street = other._street
        _subLocality = other._subLocality
        _city = other._city
        _subAdministrativeArea = other._subAdministrativeArea
        _state = other._state
        _postalCode = other._postalCode
        _country = other._country
        _isoCountryCode = other._isoCountryCode
        super.init()
    }

    /// The street, with any further lines after newlines.
    open var street: String { _street }
    open var subLocality: String { _subLocality }
    open var city: String { _city }
    open var subAdministrativeArea: String { _subAdministrativeArea }
    /// The state or province.
    open var state: String { _state }
    open var postalCode: String { _postalCode }
    open var country: String { _country }
    /// The ISO 3166-1 alpha-2 country code.
    open var isoCountryCode: String { _isoCountryCode }

    private var _fields: [String] {
        [street, subLocality, city, subAdministrativeArea, state, postalCode, country, isoCountryCode]
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? CNPostalAddress else { return false }
        return _fields == other._fields
    }

    open override var hash: Int { _fields.hashValue }

    open func copy(with zone: NSZone? = nil) -> Any { CNPostalAddress(copying: self) }
    open func mutableCopy(with zone: NSZone? = nil) -> Any { CNMutablePostalAddress(copying: self) }

    open override var description: String {
        "<CNPostalAddress street=\(street) city=\(city) state=\(state) postalCode=\(postalCode) country=\(country) countryCode=\(isoCountryCode)>"
    }

    /// The name of a property, for display ("Street", "City"…), for the property keys below.
    open class func localizedString(forKey key: String) -> String {
        switch key {
        case CNPostalAddressStreetKey: return "Street"
        case CNPostalAddressSubLocalityKey: return "Neighborhood"
        case CNPostalAddressCityKey: return "City"
        case CNPostalAddressSubAdministrativeAreaKey: return "County"
        case CNPostalAddressStateKey: return "State"
        case CNPostalAddressPostalCodeKey: return "Postal Code"
        case CNPostalAddressCountryKey: return "Country"
        case CNPostalAddressISOCountryCodeKey: return "Country Code"
        default: return key
        }
    }
}

/// A postal address to build.
open class CNMutablePostalAddress: CNPostalAddress, @unchecked Sendable {
    open override var street: String { get { _street } set { _street = newValue } }
    open override var subLocality: String { get { _subLocality } set { _subLocality = newValue } }
    open override var city: String { get { _city } set { _city = newValue } }
    open override var subAdministrativeArea: String { get { _subAdministrativeArea } set { _subAdministrativeArea = newValue } }
    open override var state: String { get { _state } set { _state = newValue } }
    open override var postalCode: String { get { _postalCode } set { _postalCode = newValue } }
    open override var country: String { get { _country } set { _country = newValue } }
    open override var isoCountryCode: String { get { _isoCountryCode } set { _isoCountryCode = newValue } }
}

public let CNPostalAddressStreetKey = "street"
public let CNPostalAddressSubLocalityKey = "subLocality"
public let CNPostalAddressCityKey = "city"
public let CNPostalAddressSubAdministrativeAreaKey = "subAdministrativeArea"
public let CNPostalAddressStateKey = "state"
public let CNPostalAddressPostalCodeKey = "postalCode"
public let CNPostalAddressCountryKey = "country"
public let CNPostalAddressISOCountryCodeKey = "ISOCountryCode"

/// In an attributed address, the property (`CNPostalAddressStreetKey`…) a run of text comes from.
public let CNPostalAddressPropertyAttribute = "postalAddressProperty"
/// In an attributed address, the display name of the property a run of text comes from.
public let CNPostalAddressLocalizedPropertyNameAttribute = "postalAddressLocalizedPropertyName"

/// How a formatter lays out an address.
public enum CNPostalAddressFormatterStyle: Int, Sendable {
    /// Lines as on an envelope.
    case mailingAddress = 0
}

/// Lays out an address as lines of text. It uses one layout for every country: the street, then the city, state
/// and postal code on one line, then the country.
open class CNPostalAddressFormatter: Formatter {
    open var style: CNPostalAddressFormatterStyle = .mailingAddress

    public override init() { super.init() }
    public required init?(coder: NSCoder) { super.init(coder: coder) }

    /// The address's lines, each a list of its parts with their keys; empty parts and lines left out.
    private static func lines(_ a: CNPostalAddress) -> [[(key: String, text: String)]] {
        let lines: [[(key: String, text: String)]] = [
            [(CNPostalAddressStreetKey, a.street)], [(CNPostalAddressSubLocalityKey, a.subLocality)],
            [(CNPostalAddressCityKey, a.city), (CNPostalAddressStateKey, a.state), (CNPostalAddressPostalCodeKey, a.postalCode)],
            [(CNPostalAddressCountryKey, a.country)],
        ]
        return lines.map { $0.filter { !$0.text.isEmpty } }.filter { !$0.isEmpty }
    }

    open class func string(from postalAddress: CNPostalAddress, style: CNPostalAddressFormatterStyle) -> String {
        lines(postalAddress).map { $0.map(\.text).joined(separator: " ") }.joined(separator: "\n")
    }

    /// The address with `CNPostalAddressPropertyAttribute` (the key) and
    /// `CNPostalAddressLocalizedPropertyNameAttribute` (its display name) on each part, and the attributes given
    /// on all of it.
    open class func attributedString(from postalAddress: CNPostalAddress, style: CNPostalAddressFormatterStyle,
                                     withDefaultAttributes attributes: [AnyHashable: Any] = [:]) -> NSAttributedString {
        let base = _attributes(attributes)
        let result = NSMutableAttributedString(string: "")
        for (n, line) in lines(postalAddress).enumerated() {
            if n > 0 { result.append(NSAttributedString(string: "\n", attributes: base)) }
            for (i, part) in line.enumerated() {
                if i > 0 { result.append(NSAttributedString(string: " ", attributes: base)) }
                var own = base
                own[NSAttributedString.Key(CNPostalAddressPropertyAttribute)] = part.key
                own[NSAttributedString.Key(CNPostalAddressLocalizedPropertyNameAttribute)] = CNPostalAddress.localizedString(forKey: part.key)
                result.append(NSAttributedString(string: part.text, attributes: own))
            }
        }
        return result
    }

    open func string(from postalAddress: CNPostalAddress) -> String {
        Self.string(from: postalAddress, style: style)
    }

    open func attributedString(from postalAddress: CNPostalAddress, withDefaultAttributes attributes: [AnyHashable: Any] = [:]) -> NSAttributedString {
        Self.attributedString(from: postalAddress, style: style, withDefaultAttributes: attributes)
    }

    open override func string(for obj: Any?) -> String? {
        (obj as? CNPostalAddress).map { string(from: $0) }
    }
}

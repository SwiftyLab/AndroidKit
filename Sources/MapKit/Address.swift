// Addresses as MapKit's newer API gives them (`MKAddress`, `MKAddressRepresentations`), map item identifiers, the
// map item annotation, and the scene-taking forms of opening the maps app.

import Foundation
import CoreLocation
import UIKit

/// A place's address as text, in full and short.
open class MKAddress: NSObject, @unchecked Sendable {
    open private(set) var fullAddress: String
    open private(set) var shortAddress: String?

    /// Nil when `fullAddress` is empty.
    public init?(fullAddress: String, shortAddress: String?) {
        guard !fullAddress.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        self.fullAddress = fullAddress
        self.shortAddress = shortAddress
        super.init()
    }
}

/// Ways to write a place's address, made from its placemark's parts.
open class MKAddressRepresentations: NSObject, @unchecked Sendable {
    /// How much context a city name gets.
    public enum ContextStyle: Int, Sendable {
        case automatic = 0
        case full = 1
        case short = 2
    }

    let placemark: CLPlacemark

    init?(placemark: CLPlacemark) {
        guard placemark.locality != nil || placemark.thoroughfare != nil || placemark.country != nil
                || placemark.administrativeArea != nil || placemark.postalCode != nil else { return nil }
        self.placemark = placemark
        super.init()
    }

    open var cityName: String? { placemark.locality ?? placemark.subAdministrativeArea }

    /// The city with its state, or its country when the place is in another country than the device's region.
    open var cityWithContext: String? { cityWithContext(.automatic) }

    open func cityWithContext(_ style: MKAddressRepresentations.ContextStyle) -> String? {
        guard let city = cityName else { return placemark.administrativeArea ?? placemark.country }
        let local = placemark.isoCountryCode.map { $0.uppercased() == (Locale.current.region?.identifier ?? "") } ?? true
        switch style {
        case .short:
            return city
        case .full:
            return [city, placemark.administrativeArea, placemark.country].compactMap { $0 }.joined(separator: ", ")
        case .automatic:
            let context = local ? placemark.administrativeArea : placemark.country
            return [city, context].compactMap { $0 }.joined(separator: ", ")
        }
    }

    open var region: Locale.Region? { placemark.isoCountryCode.map { Locale.Region($0) } }

    open var regionName: String? {
        if let country = placemark.country { return country }
        guard let code = placemark.isoCountryCode else { return nil }
        return Locale.current.localizedString(forRegionCode: code)
    }

    /// The address from the street to the postal code, and the country when `includingRegion`, on one line
    /// (commas between parts) or on several.
    open func fullAddress(includingRegion: Bool, singleLine: Bool) -> String? {
        let street = [placemark.subThoroughfare, placemark.thoroughfare].compactMap { $0 }.joined(separator: " ")
        let cityLine = [placemark.locality, [placemark.administrativeArea, placemark.postalCode].compactMap { $0 }
            .joined(separator: " ")].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
        var lines = [street, cityLine].filter { !$0.isEmpty }
        if includingRegion, let country = regionName { lines.append(country) }
        guard !lines.isEmpty else { return nil }
        return lines.joined(separator: singleLine ? ", " : "\n")
    }
}

extension MKMapItem {
    /// An identifier of a place in a maps service's catalog.
    open class Identifier: NSObject, RawRepresentable, @unchecked Sendable {
        public typealias RawValue = String
        public let rawValue: String

        public required init?(rawValue string: String) {
            guard !string.isEmpty else { return nil }
            rawValue = string
            super.init()
        }

        open override func isEqual(_ object: Any?) -> Bool { (object as? Identifier)?.rawValue == rawValue }
        open override var hash: Int { rawValue.hashValue }
    }

    /// The place's catalog identifier. Android's geocoder has no catalog, so it's nil.
    public var identifier: MKMapItem.Identifier? { nil }

    /// Other catalog identifiers for the place; empty, as for `identifier`.
    public var alternateIdentifiers: Set<MKMapItem.Identifier> { [] }

    /// The place's location, from its placemark.
    public var location: CLLocation {
        placemark.location ?? CLLocation(latitude: placemark.coordinate.latitude, longitude: placemark.coordinate.longitude)
    }

    /// The address given at creation, else the placemark's address written out.
    public var address: MKAddress? {
        if let _address { return _address }
        guard let representations = addressRepresentations,
              let full = representations.fullAddress(includingRegion: true, singleLine: true) else { return nil }
        return MKAddress(fullAddress: full, shortAddress: representations.fullAddress(includingRegion: false, singleLine: true))
    }

    /// The placemark's address in several forms; nil when it has no address parts.
    public var addressRepresentations: MKAddressRepresentations? { MKAddressRepresentations(placemark: placemark) }

    /// Opens the place in the maps app (see `openInMaps(launchOptions:)`); the scene is ignored, as Android
    /// starts the maps app's activity on its own.
    public func openInMaps(launchOptions: [String: Any]? = nil, from scene: UIScene?) async -> Bool {
        MKMapItem.openMaps(with: [self], launchOptions: launchOptions)
    }

    public func openInMaps(launchOptions: [String: Any]? = nil, from scene: UIScene?,
                         completionHandler completion: (@Sendable (Bool) -> Void)? = nil) {
        let opened = MKMapItem.openMaps(with: [self], launchOptions: launchOptions)
        if let completion { DispatchQueue.main.async { completion(opened) } }
    }

    public class func openMaps(with mapItems: [MKMapItem], launchOptions: [String: Any]? = nil, from scene: UIScene?) async -> Bool {
        openMaps(with: mapItems, launchOptions: launchOptions)
    }

    public class func openMaps(with mapItems: [MKMapItem], launchOptions: [String: Any]? = nil, from scene: UIScene?,
                             completionHandler completion: (@Sendable (Bool) -> Void)? = nil) {
        let opened = openMaps(with: mapItems, launchOptions: launchOptions)
        if let completion { DispatchQueue.main.async { completion(opened) } }
    }
}

/// An annotation for a map item, at its location and with its name.
open class MKMapItemAnnotation: NSObject, MKAnnotation, @unchecked Sendable {
    open private(set) var mapItem: MKMapItem

    /// Nil when the item has no valid coordinate.
    public init?(mapItem: MKMapItem) {
        guard CLLocationCoordinate2DIsValid(mapItem.location.coordinate) else { return nil }
        self.mapItem = mapItem
        super.init()
    }

    open var coordinate: CLLocationCoordinate2D { mapItem.location.coordinate }
    open var title: String? { mapItem.name }
    open var subtitle: String? { mapItem.address?.shortAddress }
}

/// An annotation that stands for several close together. The map doesn't cluster annotations on its own (see
/// docs/frameworks/mapkit.md), but apps can show one.
open class MKClusterAnnotation: NSObject, MKAnnotation, @unchecked Sendable {
    open private(set) var memberAnnotations: [any MKAnnotation]
    open var title: String?
    open var subtitle: String?

    public init(memberAnnotations: [any MKAnnotation]) {
        self.memberAnnotations = memberAnnotations
        super.init()
    }

    /// The average of the members' coordinates.
    open var coordinate: CLLocationCoordinate2D {
        guard !memberAnnotations.isEmpty else { return kCLLocationCoordinate2DInvalid }
        let n = Double(memberAnnotations.count)
        let latitude = memberAnnotations.map(\.coordinate.latitude).reduce(0, +) / n
        let longitude = memberAnnotations.map(\.coordinate.longitude).reduce(0, +) / n
        return CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

extension NSNotification.Name {
    /// Posted when an annotation's callout title or subtitle changes.
    public static let MKAnnotationCalloutInfoDidChange = NSNotification.Name("MKAnnotationCalloutInfoDidChangeNotification")
}

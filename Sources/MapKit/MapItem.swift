// MKMapItem: a place to hand to the device's maps app, which on Android is whichever app handles `geo:` URIs.

import Foundation
import CoreLocation
import UIKit

public let MKLaunchOptionsDirectionsModeKey = "MKLaunchOptionsDirectionsMode"
public let MKLaunchOptionsMapTypeKey = "MKLaunchOptionsMapType"
public let MKLaunchOptionsMapCenterKey = "MKLaunchOptionsMapCenter"
public let MKLaunchOptionsMapSpanKey = "MKLaunchOptionsMapSpan"
public let MKLaunchOptionsShowsTrafficKey = "MKLaunchOptionsShowsTraffic"
public let MKLaunchOptionsCameraKey = "MKLaunchOptionsCameraKey"
public let MKLaunchOptionsDirectionsModeDefault = "MKLaunchOptionsDirectionsModeDefault"
public let MKLaunchOptionsDirectionsModeDriving = "MKLaunchOptionsDirectionsModeDriving"
public let MKLaunchOptionsDirectionsModeWalking = "MKLaunchOptionsDirectionsModeWalking"
public let MKLaunchOptionsDirectionsModeTransit = "MKLaunchOptionsDirectionsModeTransit"
public let MKLaunchOptionsDirectionsModeCycling = "MKLaunchOptionsDirectionsModeCycling"
/// The uniform type identifier of a map item dragged or copied.
public let MKMapItemTypeIdentifier: String = "com.apple.mapkit.map-item"

/// A place: a placemark plus a name, phone number and web site.
open class MKMapItem: NSObject, @unchecked Sendable {
    public let placemark: MKPlacemark
    public let isCurrentLocation: Bool
    open var name: String?
    open var phoneNumber: String?
    open var url: URL?
    open var timeZone: TimeZone?
    open var pointOfInterestCategory: MKPointOfInterestCategory?
    var _address: MKAddress?

    public init(placemark: MKPlacemark) {
        self.placemark = placemark
        isCurrentLocation = false
        name = placemark.name
        super.init()
    }

    /// A place at a location, with an address made elsewhere (its parts aren't known).
    public init(location: CLLocation, address: MKAddress?) {
        placemark = MKPlacemark(location: location)
        isCurrentLocation = false
        _address = address
        super.init()
    }

    private init(currentLocation: Void) {
        placemark = MKPlacemark(coordinate: kCLLocationCoordinate2DInvalid)
        isCurrentLocation = true
        super.init()
    }

    public override convenience init() { self.init(placemark: MKPlacemark(coordinate: kCLLocationCoordinate2DInvalid)) }

    /// The device's location: maps apps start directions from it.
    open class func forCurrentLocation() -> MKMapItem { MKMapItem(currentLocation: ()) }

    /// Opens the place in the maps app. With a directions mode among the options, asks Google Maps for directions
    /// when it can tell it's installed; otherwise shows the place with a `geo:` intent. Returns false only when
    /// there's no place to open: Android reports no failure to start an intent.
    @discardableResult
    open func openInMaps(launchOptions: [String: Any]? = nil) -> Bool {
        MKMapItem.openMaps(with: [self], launchOptions: launchOptions)
    }

    /// Opens the first item that isn't the current location (the destination, for directions). Android's maps
    /// intents take one place, so other items are ignored.
    @discardableResult
    open class func openMaps(with mapItems: [MKMapItem], launchOptions: [String: Any]? = nil) -> Bool {
        guard let item = mapItems.first(where: { !$0.isCurrentLocation }) else { return false }
        let urls = item._mapsURLs(launchOptions: launchOptions ?? [:])
        guard !urls.isEmpty else { return false }
        let open: @MainActor @Sendable () -> Void = {
            let app = UIApplication.shared
            let url = urls.dropLast().first(where: { app.canOpenURL($0) }) ?? urls[urls.count - 1]
            app.open(url, options: [:], completionHandler: nil)
        }
        if Thread.isMainThread { MainActor.assumeIsolated(open) } else { DispatchQueue.main.async(execute: open) }
        return true
    }

    /// The URIs to try, best first: a navigation intent for directions, then `geo:` with the coordinate and a label.
    func _mapsURLs(launchOptions: [String: Any]) -> [URL] {
        let c = placemark.coordinate
        let lat = String(format: "%.6f", c.latitude), lon = String(format: "%.6f", c.longitude)
        var urls: [URL] = []
        if let mode = launchOptions[MKLaunchOptionsDirectionsModeKey] as? String {
            let letter: String
            switch mode {
            case MKLaunchOptionsDirectionsModeWalking: letter = "w"
            case MKLaunchOptionsDirectionsModeTransit: letter = "r"
            case MKLaunchOptionsDirectionsModeCycling: letter = "b"
            default: letter = "d"
            }
            if let url = URL(string: "google.navigation:q=\(lat),\(lon)&mode=\(letter)") { urls.append(url) }
        }
        var label = name ?? placemark.title ?? ""
        label = label.replacingOccurrences(of: "(", with: " ").replacingOccurrences(of: ")", with: " ")
        var query = "\(lat),\(lon)"
        if !label.isEmpty { query += "(\(label))" }
        let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed.subtracting(CharacterSet(charactersIn: "&+=?#"))) ?? query
        var geo = "geo:\(lat),\(lon)?q=\(encoded)"
        if let span = launchOptions[MKLaunchOptionsMapSpanKey] as? MKCoordinateSpan, span.longitudeDelta > 0 {
            geo += "&z=\(max(1, min(21, Int(log2(360 / span.longitudeDelta).rounded()))))"
        }
        if let url = URL(string: geo) { urls.append(url) }
        return urls
    }
}

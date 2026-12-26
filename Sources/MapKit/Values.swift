// Map values boxed in NSValue, and a map item carried by a user activity.

import Foundation
import CoreLocation
import UIKit

// Boxed as two doubles (swift-corelibs-foundation's NSValue holds no structs), latitude first.
extension NSValue {
    public convenience init(mkCoordinate coordinate: CLLocationCoordinate2D) {
        var value = coordinate
        self.init(bytes: &value, objCType: "[2d]")
    }

    public convenience init(mkCoordinateSpan span: MKCoordinateSpan) {
        var value = span
        self.init(bytes: &value, objCType: "[2d]")
    }

    @available(*, deprecated, renamed: "init(mkCoordinate:)")
    public convenience init(MKCoordinate coordinate: CLLocationCoordinate2D) { self.init(mkCoordinate: coordinate) }

    @available(*, deprecated, renamed: "init(mkCoordinateSpan:)")
    public convenience init(MKCoordinateSpan span: MKCoordinateSpan) { self.init(mkCoordinateSpan: span) }

    public var mkCoordinateValue: CLLocationCoordinate2D {
        var value = CLLocationCoordinate2D()
        getValue(&value)
        return value
    }

    public var mkCoordinateSpanValue: MKCoordinateSpan {
        var value = MKCoordinateSpan()
        getValue(&value)
        return value
    }
}

extension NSUserActivity {
    private static let _mapItemKey = "MKMapItem"

    /// The place the activity is about, kept in `userInfo` as a property list (name, coordinate, phone number,
    /// web site), so it survives archiving; reading it gives a new item with those details.
    public var mapItem: MKMapItem! {
        get {
            guard let info = userInfo?[Self._mapItemKey] as? [String: Any],
                  let latitude = info["latitude"] as? Double, let longitude = info["longitude"] as? Double else { return nil }
            let item = MKMapItem(placemark: MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: latitude, longitude: longitude)))
            item.name = info["name"] as? String
            item.phoneNumber = info["phoneNumber"] as? String
            item.url = (info["url"] as? String).flatMap(URL.init(string:))
            return item
        }
        set {
            var info = userInfo ?? [:]
            if let item = newValue {
                var entry: [String: Any] = ["latitude": item.placemark.coordinate.latitude,
                                            "longitude": item.placemark.coordinate.longitude]
                entry["name"] = item.name
                entry["phoneNumber"] = item.phoneNumber
                entry["url"] = item.url?.absoluteString
                info[Self._mapItemKey] = entry
            } else {
                info[Self._mapItemKey] = nil
            }
            userInfo = info
        }
    }
}

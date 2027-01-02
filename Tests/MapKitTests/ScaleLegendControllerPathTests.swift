import CoreLocation
import Foundation
@testable import MapKit
import SwiftUI
import Testing
import UIKitPlatform

@MainActor @Suite(.sharedState) struct ScaleLegendControllerPathTests {
    @Test func aScaleNearADecimalBoundaryPreservesDistanceAndFitsItsAvailableWidth() throws {
        let map = MKMapView(frame: CGRect(x: 0, y: 0, width: 360, height: 260))
        map.tileSource = SolidTileSource()
        map.region = MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 35, longitude: -79),
                                       latitudinalMeters: 9000, longitudinalMeters: 9000)
        map.layoutIfNeeded()
        let legend = MKScaleView(mapView: map)
        let metersPerPoint = map._scale * MKMetersPerMapPointAtLatitude(map._center.coordinate.latitude)
        let unit = MKDistanceFormatter()._usesMetric ? 1.0 : 1609.344
        for distance in [100.0, 1000.0, 10000.0] {
            let exact = CGFloat(distance * unit / metersPerPoint)
            // The logarithm of the adjacent representable value can round up to an integer.
            for width in [exact.nextDown.nextDown, exact.nextDown, exact, exact.nextUp] {
                let label = try #require(legend._legend(maxWidth: width))
                #expect(label.width <= width * (1 + 1e-12))
                #expect(label.width >= width * 0.49)
                #expect(abs(label.meters / Double(label.width) - metersPerPoint) < 1e-8)
            }
        }
        #expect(legend._legend(maxWidth: .infinity) == nil)
        #expect(legend._legend(maxWidth: .nan) == nil)
    }
}

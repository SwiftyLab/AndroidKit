import CoreLocation
import Foundation
@testable import MapKit
import SwiftUI
import Testing

@MainActor @Suite(.sharedState) struct AnnotationRenderingJourneyTests {
    private final class Station: NSObject, MKAnnotation {
        let coordinate = CLLocationCoordinate2D(latitude: 42, longitude: -71)
        let title: String? = "Station"
    }

    @Test func selectionAndDragStateDoNotChangeMarkerOrdering() throws {
        let frame = CGRect(x: 2, y: 4, width: 36, height: 54)
        let station = Station()
        let annotation = MKAnnotationView(frame: frame)
        annotation.annotation = station
        annotation.zPriority = MKAnnotationViewZPriority(600)
        annotation.displayPriority = MKFeatureDisplayPriority(700)
        annotation.isDraggable = true
        annotation.isSelected = true
        #expect(annotation.frame == frame && station.subtitle == nil)
        for state in [MKAnnotationView.DragState.starting, .dragging, .ending, .none] {
            annotation.setDragState(state, animated: false)
            #expect(annotation.dragState == state && annotation.isSelected)
        }
        #expect(annotation.zPriority > .defaultUnselected && annotation.displayPriority < .defaultHigh)
        let decoded = try #require(MKAnnotationView(coder: NSCoder()))
        #expect(decoded.annotation == nil && !decoded.isSelected && decoded.reuseIdentifier == nil)
        let marker = MKMarkerAnnotationView(annotation: station, reuseIdentifier: "station")
        marker.glyphText = "S"
        marker.frame = frame
        let dot = MKUserLocationView(annotation: nil, reuseIdentifier: "user")
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let images = try [marker, dot].map { (view: MKAnnotationView) in
            let image = UIGraphicsImageRenderer(size: view.bounds.size, format: format).image { _ in view.draw(view.bounds) }
            #expect(image.size == view.bounds.size)
            return try #require(image.pngData())
        }
        #expect(!images[0].isEmpty && !images[1].isEmpty && images[0] != images[1])
    }

    @Test func locationContentUsesTheFixSuppliedAtRenderTime() throws {
        var seen: [Double] = []
        func label(_ current: UserLocation) -> Text {
            if let location = current.location { seen.append(location.coordinate.latitude) }
            return Text(current.location == nil ? "Waiting" : "Here")
        }
        let marker = UserAnnotation(anchor: .bottom) { current in label(current) }
        let element = try #require(_mapElements(of: marker).first)
        guard case let .user(anchor, content) = element.kind else {
            Issue.record("Missing user annotation")
            return
        }
        let render = try #require(content)
        _ = render(UserLocation(location: nil, heading: nil))
        _ = render(UserLocation(location: CLLocation(latitude: 42, longitude: -71), heading: nil))
        #expect(anchor == .bottom && seen == [42])
    }
}

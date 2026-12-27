[AndroidKit](../../README.md) / [Other frameworks](README.md)

# MapKit

The `MapKit` module re-exports UIKit and CoreLocation, as on iOS, and has:

<details>
<summary>More about MapKit</summary>

- **Geometry**, in pure Swift: `MKMapPoint` (Web Mercator on a world 2^28 map points a side), `MKMapSize`,
  `MKMapRect` (with `null`, `world`, union, intersection, insets and the antimeridian helpers),
  `MKCoordinateSpan`, `MKCoordinateRegion` (with `init(center:latitudinalMeters:longitudinalMeters:)`, measured on
  the WGS 84 ellipsoid, and `init(_: MKMapRect)`), `MKMapPointsPerMeterAtLatitude`, `MKMetersPerMapPointAtLatitude`
  and `MKMetersBetweenMapPoints` (a geodesic on WGS 84, as is `CLLocation.distance(from:)`).
- **Annotations:** `MKAnnotation` (its `title` and `subtitle` are requirements with nil defaults, standing in for
  optional ones), `MKShape`, `MKPointAnnotation`, `MKPlacemark`, `MKUserLocation`, and the views:
  `MKAnnotationView` (image, `centerOffset`, selection, `zPriority`, `displayPriority`, `collisionMode`, callout
  accessories, reuse) and `MKMarkerAnnotationView` (tint, glyph text or image, title under it), drawn by AndroidKit.
- **Overlays:** `MKOverlay`, `MKPolyline`, `MKPolygon`, `MKCircle` and their path renderers, which the map draws over
  the tiles, and `MKTileOverlay` with `MKTileOverlayRenderer` (a tile overlay that doesn't replace the map's content
  draws over the base map, at the renderer's `alpha`).
- **`MKMapView`**, a `UIView`: `region`, `visibleMapRect`, `centerCoordinate` and `camera` with their animated
  setters and `edgePadding`, `regionThatFits` and `mapRectThatFits`, the four `convert` methods, annotations (add,
  remove, select, `view(for:)`, `register` and both `dequeueReusableAnnotationView` forms), overlays and renderers,
  `showsUserLocation`, `userLocation` and `userTrackingMode`, and the delegate (region changes, view for annotation,
  added views, selection, callout accessory taps, user location, renderers, map loading). One finger pans, two
  pinch to zoom, a double tap zooms in and a tap selects; panning turns off user tracking.
- **`MKMapSnapshotter`**, which draws the same tiles into a `UIImage` off the main thread: `Options` (region or map
  rect or camera, size, scale), `start(completionHandler:)`, `start(with:completionHandler:)`, `start() async`,
  `cancel()`, and `Snapshot.point(for:)`. `cancel()`, or cancelling the task awaiting `start()`, makes `start()`
  throw `CancellationError`.
- **`MKMapItem`**: `openInMaps(launchOptions:)` and `openMaps(with:launchOptions:)` send a `geo:` intent with the
  coordinate and name, so the user's maps app shows the place. With a directions mode it first tries Google Maps'
  `google.navigation:` intent, when `canOpenURL` says it's installed.
- `MKMapCamera`, `MKMapType`, `MKUserTrackingMode`, `MKPointOfInterestFilter`, every `MKPointOfInterestCategory`,
  and `MKError`.
- **Configurations and camera limits:** `preferredConfiguration` with `MKStandardMapConfiguration`,
  `MKImageryMapConfiguration` and `MKHybridMapConfiguration` (on the map and on snapshot options; they set
  `mapType`, `showsTraffic` and the point-of-interest filter), `cameraZoomRange` (clamps zooming, by camera distance)
  and `cameraBoundary` (keeps the center in a rect or region).
- **More shapes:** `MKMultiPolyline`, `MKMultiPolygon` and their renderers, `MKGeodesicPolyline` (split along the
  great circle, so it curves on the flat map), `MKGradientPolylineRenderer` (colors at locations along the line),
  `strokeStart` and `strokeEnd` on the polyline, polygon and circle renderers, a renderer's `blendMode`,
  `locations(at:)` and `location(atPointIndex:)`, and overlay ordering (`insertOverlay(_:above:)`, `below:`,
  `exchangeOverlay`).
- **GeoJSON:** `MKGeoJSONDecoder` reads features, feature collections and geometries (points, multi-points, lines,
  polygons with holes, their multi forms, geometry collections) into `MKGeoJSONFeature`s and MapKit's shapes.
- **Search and geocoding** through CoreLocation's `CLGeocoder`, that is Android's `android.location.Geocoder`:
  `MKLocalSearch` (with a `Request` or an `MKLocalPointsOfInterestRequest`), `MKLocalSearchCompleter` (it waits
  0.3 s after the last keystroke, then gives completions with highlight ranges), `MKGeocodingRequest` and
  `MKReverseGeocodingRequest`, `MKAddress` and `MKAddressRepresentations`, and `MKMapItem`'s `address`, `location`
  and `init(location:address:)`.
- **Directions:** `MKDirections` (`calculate`, `calculateETA`, both with a handler or `async`, `cancel`), its
  `Request` (also from a directions URL with `saddr`, `daddr` and `dirflg`), `Response`, `ETAResponse`, `MKRoute` and
  its steps. Android has no public routing service, so routes come from an Android addition: set
  `MKDirections.source` to an `MKDirectionsSource` (a routing server you use, an offline router); `MKRoute` and
  `MKRoute.Step` have public initializers for it. With no source, `calculate` fails with
  `MKError.directionsNotFound`, and `openInMaps` with a directions mode still hands directions to a maps app.
- **Controls:** `MKCompassButton`, `MKScaleView` (a round distance in the locale's units; `showsScale` adds one),
  `MKUserTrackingButton` and `MKUserTrackingBarButtonItem` (a tap steps none, follow, follow with heading),
  `MKMapItemDetailViewController` (a place card with an optional map, the details and an Open in Maps button),
  `MKUserLocationView`, `MKClusterAnnotation`, `MKMapItemAnnotation`, and the deprecated `MKPinAnnotationView`.
- **Formatting and helpers:** `MKDistanceFormatter` ("350 m", "1.2 km", "500 ft", "2.5 mi", with full names, and
  back), `MKStringFromMapPoint`/`Size`/`Rect`, the `Equal` functions, `MKMapRectDivide`, `MKRoadWidthAtZoomScale`,
  `NSValue(mkCoordinate:)` and `mkCoordinateSpan`, and `NSUserActivity.mapItem`.
- **SwiftUI's `Map`** (see below).

The base map is square raster tiles in the usual z/x/y scheme, drawn as layers. Where they come from is an
Android addition, the `MKTileSource` protocol: `MKMapView.defaultTileSource`, `mapView.tileSource` and the
snapshotter's `options.tileSource`. `MKTileOverlay` adopts it with a URL template (`{x}`, `{y}`, `{z}`, `{scale}`),
loads tiles with `URLSession`, keeps the last 512 in memory and sends a User-Agent naming the app. A tile overlay
added with `canReplaceMapContent` replaces the base map, as on iOS. While a tile loads, a cached tile from a lower
zoom is drawn scaled in its place. To use another backend (a commercial tile service, a vector renderer, an
offline store), adopt `MKTileSource`; nothing else in MapKit knows where tiles come from.

The default source is `MKTileOverlay.openStreetMap`, OpenStreetMap's standard tiles. Their data is under the ODbL,
which requires the attribution "© OpenStreetMap contributors" wherever the map is shown: the map view shows the
source's `attribution` in its bottom-right corner, and snapshots draw it in theirs. OpenStreetMap's tile servers are
run by volunteers and their [usage policy](https://operations.osmfoundation.org/policies/tiles/) forbids heavy use:
it's fine for development, but a shipping app has to set `MKMapView.defaultTileSource` to its own tile server or a
commercial one (and give that source's `attribution`) before it makes any map.

While `showsUserLocation` is on, maps take the user's location from a `CLLocationManager` (see
[CoreLocation](corelocation.md)) that every map shares, once the app has location permission; as on iOS, showing the
location never asks for it. To use another source, set `MKMapView.userLocationProvider` (an Android addition,
`MKUserLocationProvider`), or call `updateUserLocation(_:)` on the map yourself.

</details>

<details>
<summary>Limits (15 items)</summary>

- **Flat, north up.** The map doesn't rotate or tilt: `heading` and `pitch` are kept but ignored, and
  `isRotateEnabled` and `isPitchEnabled` change nothing. A camera's distance converts to a zoom with a 30° vertical
  field of view, so `camera` and `setCamera` round-trip but distances won't match iOS's exactly.
- **Raster tiles.** Map types, points of interest and buildings are whatever the tiles show: `mapType`,
  `pointOfInterestFilter`, `showsPointsOfInterest`, `showsBuildings` and `showsTraffic` are kept but don't change the
  tiles, and both overlay levels draw over the tiles' labels. Labels don't stay upright or keep their size between
  zoom levels, and tiles past zoom 19 are scaled up (the view zooms to 21).
- **Gestures.** No fling after a pan, no two-finger tap to zoom out, and zoom gestures don't animate.
- **Annotations.** Views are made for annotations near the screen and recycled when they move far off, as on iOS,
  but nothing animates (`animatesWhenAdded` is ignored). Clustering (`clusteringIdentifier`)
  and dragging aren't implemented. Views that collide are hidden by display priority, with no fading. The callout is
  AndroidKit's own bubble. `MKMarkerAnnotationView` doesn't grow its glyph when selected and hides its title only
  for `.hidden`.
- **Optional protocol methods are protocol-extension defaults.** `MKMapViewDelegate`'s methods and `MKAnnotation`'s
  `title` and `subtitle` are optional on iOS, where the Objective-C runtime finds them on any subclass. Here Swift
  binds them where the class adopts the protocol: a delegate method, `title` or `subtitle` declared only in a
  subclass of the adopting class is never called (the map sees nil for the title, and skips the callout). Declare
  them in the class that adopts the protocol (as `open`/overridable, if subclasses change them) and override them in
  subclasses.
- **`layoutMargins`** don't change where `setRegion` and `setVisibleMapRect` put things; pass `edgePadding`.
- **The user location** dot shows no accuracy circle or heading, and `followWithHeading` follows without turning. Updates stop
  (through the provider's `stopUpdatingLocation(for:)`) while the map is out of a window and when it's freed; the
  call from the deinitializer means a provider mustn't keep the map it's given.
- **Snapshots** draw tiles only (as on iOS, annotations are yours to draw), and fail with `MKError.serverFailure` when
  not every tile has answered by `options.timeout` (30 s, an Android addition), even if some loaded, or when every
  tile failed. After `cancel()`, a handler passed to `start(completionHandler:)` or `start(with:completionHandler:)`
  is never called. `traitCollection` doesn't make tiles dark. The
  default `scale` is the main screen's when the options are made on the main thread, else 2.
- **`openInMaps`** opens one place: `openMaps(with:)` uses the first item that isn't the current location, and map
  type, span and camera options are dropped (but `MKLaunchOptionsMapSpanKey` becomes a `geo:` zoom). Directions
  need Google Maps; on Android 11 and later, `canOpenURL` sees it only if the manifest's `<queries>` lists the
  `google.navigation` scheme, so without that the place is shown instead. It returns true whenever it sends an
  intent, as Android doesn't report whether an app took it.
- **Placemarks' addresses.** `MKPlacemark(coordinate:postalAddress:)` and the inherited
  `MKPlacemark(location:name:postalAddress:)` copy the address's parts into the placemark (the street becomes its
  `thoroughfare`) and give the address back from `postalAddress`; see CoreLocation's limits for addresses made from
  parts. `MKPlacemark(coordinate:addressDictionary:)` also reads Contacts' `CNPostalAddress...Key` keys. `import MapKit`
  doesn't bring Contacts along, as on iOS: name `CNPostalAddress` after `import Contacts`.
- **Search** finds what the device's geocoder finds: addresses and the places it knows by name. Result types,
  point-of-interest filters and address filters can't be told apart in its answers, so they're kept but don't
  filter; a points-of-interest request searches for its categories by name. Items have no Apple place
  `identifier`. Without a geocoder (`Geocoder.isPresent` false), searches fail.
- **Unavailable on Android** (marked `@available(Android, unavailable)`): Look Around (`MKLookAroundViewController`,
  its scene request, scene and snapshotter), as Android has no street-level imagery service apps can call, and
  `MKMapItemRequest`, which looks up Apple Maps place identifiers and map features.
- **Not provided:** the deprecated overlay views (`MKOverlayView`, `MKCircleView` and the rest; use renderers),
  `MKOverlay`'s optional `canReplaceMapContent()` method (it's a property here), and `PlaceDescriptor` (GeoToolbox).
  Clusters aren't made by the map (`mapView(_:clusterAnnotationForMemberAnnotations:)` is kept); a selection
  accessory is kept but the callout stays AndroidKit's. `NSValue`s hold two doubles, as swift-corelibs-foundation's
  `NSValue` holds no structs.
- **Permission granted later.** A map that started showing the user's location before the app was authorized
  picks it up only when `showsUserLocation` is turned on again or the map returns to a window.
- **Loading reports.** A tile source answers nil both for a tile it doesn't have and for one it couldn't load, so
  the map can't tell them apart: when every tile it asked for came back nil (no network, a server that refuses, or a
  device that doesn't trust the server's certificate, as behind a TLS-inspecting proxy) it calls
  `mapViewDidFailLoadingMap` with `MKError.serverFailure`; when only some did it calls `mapViewDidFinishLoadingMap`
  and `mapViewDidFinishRenderingMap` with `fullyRendered` false. Each round starts with
  `mapViewWillStartLoadingMap`, even when the source answered every tile at once. Changing the tile source while tiles load drops
  that round, which then gets no finish or failure.

</details>

## SwiftUI's Map

On iOS, MapKit for SwiftUI is a cross-import overlay (`_MapKit_SwiftUI`) that a file sees when it imports both
MapKit and SwiftUI. SwiftPM can't make cross-import overlays, so here it's part of the `MapKit` module, which
depends on SwiftUI (SwiftUI doesn't depend on MapKit, so there's no cycle). A file that imports MapKit and SwiftUI
compiles as on iOS; one that imports only MapKit sees these types too, and an app that uses MapKit links SwiftUI.

<details>
<summary>More about SwiftUI's Map</summary>

- **`Map`**: `Map(position:bounds:interactionModes:scope:content:)`, `Map(initialPosition:…)`, `Map(bounds:…)`, the
  `selection:` forms for a `Hashable` selection (set from the `.tag(_:)` of the annotation or marker tapped), and
  the deprecated `Map(coordinateRegion:…)` and `Map(mapRect:…)`, with or without `annotationItems:` and
  `MapAnnotation`, `MapMarker` and `MapPin`.
- **Content**, built with `MapContentBuilder` (`if`, `switch`, `ForEach`, `#available`, your own `MapContent`):
  `Annotation` (a SwiftUI view at a coordinate, anchored by its `anchor`), `Marker` (an `MKMarkerAnnotationView`
  with a title, monogram or image), `UserAnnotation` (the default dot, or your view, at the user's location),
  `MapCircle`, `MapPolyline` and `MapPolygon`, and the modifiers `tag`, `tint`, `stroke`, `strokeStyle`,
  `foregroundStyle`, `mapOverlayLevel` and `annotationTitles`.
- **Camera**: `MapCameraPosition` (`.automatic`, `.region`, `.rect`, `.camera`, `.item`,
  `.userLocation(followsHeading:fallback:)`, and the accessors), `MapCamera`, `MapCameraBounds` and
  `MapInteractionModes`. Setting the binding moves the map; when the user moves it, the binding is set to a
  position that's `positionedByUser`, whose `rect`, `region` and `camera` are nil, as on iOS.
- **`MapReader`** and `MapProxy`: `convert(_:to:)` and `convert(_:from:)` in `.local` (the map's own coordinates)
  and `.global` (the window's), and `camera(framing:)`.
- **Modifiers**: `mapStyle` (`.standard(elevation:emphasis:pointsOfInterest:showsTraffic:)`, `.imagery`,
  `.hybrid`), `mapControls` (`MapCompass`, `MapScaleView`, `MapUserLocationButton`, `MapPitchToggle`),
  `mapControlVisibility`, `onMapCameraChange(frequency:)` with a `MapCameraUpdateContext`, and
  `mapFeatureSelectionDisabled`.

The map is an `MKMapView` in a `UIViewRepresentable`. Each `Annotation`'s view is hosted in an annotation view, so
it moves with the map as it pans; it gets the environment of the views around the map, keeps its state while its
content id stays (the `ForEach` id, or its place in the content), and is sized to its ideal size.

</details>

<details>
<summary>Limits (7 items)</summary>

- **No animation.** As in the rest of SwiftUI here, a position set in `withAnimation` moves the map at once.
- **Map features.** The tiles are images, so the map has no selectable features (`MapFeature`):
  `mapFeatureSelectionDisabled` and `mapFeatureSelectionContent` change nothing, and the `selection:` forms that
  take a `MapFeature` or a `MapSelectable` aren't provided. `mapStyle` sets the map view's properties, which don't
  change the tiles (see above), and `elevation` is ignored.
- **Controls.** Of the controls, the map view draws `MapCompass` and `MapScaleView` as its `showsCompass` and
  `showsScale` do; `MapUserLocationButton` and `MapPitchToggle` aren't drawn, and controls outside a map
  (`mapScope`) do nothing.
- **Conversions.** `MapProxy` doesn't resolve named coordinate spaces (they give nil), and converts with the last
  `Map` shown inside the reader. Its conversions read the map on the main actor: called from elsewhere they give
  nil, and `camera(framing:)` frames the rect without fitting it to the map's shape.
- **Annotations.** Only `Annotation`s and `UserAnnotation`s with content are SwiftUI views; `Marker`s are
  `MKMarkerAnnotationView`s, which show a label's title only when the label is a `Text`. An `Annotation`'s `label`
  isn't drawn (its title only becomes the `MKAnnotation`'s `title`). A `UserAnnotation`'s
  `UserLocation` has no heading. Selection shows no accessory.
- **Camera positions.** `.item` shows about a kilometer around the item, `.automatic` fits the annotations and
  overlays with fixed padding (again each time content is added, removed or moved, until the user moves the map), and `MapCameraBounds` limits only the distance, not where the center goes.
  `MapPolyline`'s `.geodesic` contour is drawn straight.
- **Not provided:** `mapCameraKeyframeAnimator`, `LookAroundPreview` and `lookAroundViewer`, `mapItemDetailSheet`
  and the other map item detail views, `MapZoomStepper` and `SelectedMarker`.

</details>

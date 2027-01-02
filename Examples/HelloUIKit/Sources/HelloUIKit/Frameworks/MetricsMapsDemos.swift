import UIKit
import MapKit
import MetricKit

extension FrameworkDemo {
    /// This group's demos, listed on the Frameworks screen.
    @MainActor static var metricsMaps: [FrameworkDemo] {
        [
            FrameworkDemo(title: "MetricKit reports", subtitle: "Past exits, crashes and the daily report") {
                MetricsMapsReportsController()
            },
            FrameworkDemo(title: "Map shapes", subtitle: "GeoJSON, geodesic and gradient lines, scale and tracking") {
                MetricsMapsShapesController()
            },
            FrameworkDemo(title: "Place search", subtitle: "Completer, local search and the place card") {
                MetricsMapsSearchController()
            },
            FrameworkDemo(title: "Distances", subtitle: "MKDistanceFormatter in each unit system") {
                MetricsMapsDistanceController()
            },
        ]
    }
}

// MARK: - MetricKit

/// Subscribes to MetricKit and lists what it has delivered: diagnostics for earlier exits and daily metric payloads.
final class MetricsMapsReportsController: UIViewController, MXMetricManagerSubscriber {
    private let textView = UITextView()
    private static let dates: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "MetricKit"
        view.backgroundColor = .systemBackground
        textView.isEditable = false
        textView.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        textView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(textView)
        NSLayoutConstraint.activate([
            textView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            textView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 8),
            textView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -8),
            textView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Refresh", primaryAction: UIAction { [weak self] _ in
            self?.reload()
        })
        MXMetricManager.shared.add(self)
        reload()
    }

    deinit {
        MXMetricManager.shared.remove(self)
    }

    nonisolated func didReceive(_ payloads: [MXMetricPayload]) {
        Task { @MainActor in self.reload() }
    }

    nonisolated func didReceive(_ payloads: [MXDiagnosticPayload]) {
        Task { @MainActor in self.reload() }
    }

    private func reload() {
        var lines: [String] = []
        let diagnostics = MXMetricManager.shared.pastDiagnosticPayloads
        lines.append("Diagnostic payloads: \(diagnostics.count)")
        for payload in diagnostics.suffix(5) {
            let crashes = payload.crashDiagnostics ?? []
            let hangs = payload.hangDiagnostics ?? []
            lines.append("• \(Self.dates.string(from: payload.timeStampBegin)): "
                + "\(crashes.count) crash(es), \(hangs.count) hang(s)")
            for crash in crashes.prefix(3) {
                let reason = crash.terminationReason ?? crash.signal.map { "signal \($0)" } ?? "unknown"
                lines.append("    crash: \(reason)")
            }
            for hang in hangs.prefix(3) {
                lines.append("    hang: \(hang.hangDuration.converted(to: .seconds).value.description + " s")")
            }
        }
        let metrics = MXMetricManager.shared.pastPayloads
        lines.append("")
        lines.append("Metric payloads: \(metrics.count)")
        if let latest = metrics.last {
            lines.append("Latest covers \(Self.dates.string(from: latest.timeStampBegin)) – \(Self.dates.string(from: latest.timeStampEnd))")
            if let cpu = latest.cpuMetrics {
                lines.append("CPU time: \(String(format: "%.1f s", cpu.cumulativeCPUTime.converted(to: .seconds).value))")
            }
            if let memory = latest.memoryMetrics {
                lines.append("Peak memory: \(String(format: "%.1f MB", memory.peakMemoryUsage.converted(to: .megabytes).value))")
            }
            if let exits = latest.applicationExitMetrics {
                lines.append("Foreground crashes: \(exits.foregroundExitData.cumulativeAbnormalExitCount)")
                lines.append("Background crashes: \(exits.backgroundExitData.cumulativeAbnormalExitCount)")
            }
            lines.append("")
            lines.append(String(decoding: latest.jsonRepresentation(), as: UTF8.self))
        } else {
            lines.append("The first daily report arrives a day after the app first runs.")
        }
        textView.text = lines.joined(separator: "\n")
    }
}

// MARK: - Map shapes

/// A map with shapes decoded from GeoJSON, a geodesic flight path, a gradient route, a scale bar, a tracking
/// button, a zoom range and a configuration switcher.
final class MetricsMapsShapesController: UIViewController, MKMapViewDelegate {
    private let mapView = MKMapView()
    private let center = CLLocationCoordinate2D(latitude: 47.37, longitude: 8.54)

    private static let geoJSON = """
    {"type": "FeatureCollection", "features": [
      {"type": "Feature", "properties": {"name": "Park"}, "geometry": {"type": "Polygon", "coordinates":
        [[[8.530, 47.365], [8.550, 47.365], [8.550, 47.378], [8.530, 47.378], [8.530, 47.365]],
         [[8.537, 47.369], [8.543, 47.369], [8.543, 47.374], [8.537, 47.374], [8.537, 47.369]]]}},
      {"type": "Feature", "properties": {"name": "Ponds"}, "geometry": {"type": "MultiPolygon", "coordinates":
        [[[[8.555, 47.360], [8.560, 47.360], [8.560, 47.363], [8.555, 47.360]]],
         [[[8.562, 47.364], [8.567, 47.364], [8.567, 47.367], [8.562, 47.364]]]]}},
      {"type": "Feature", "properties": {"name": "Viewpoint"}, "geometry": {"type": "Point", "coordinates": [8.548, 47.380]}}
    ]}
    """

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Map shapes"
        view.backgroundColor = .systemBackground
        mapView.delegate = self
        mapView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(mapView)

        let styles = UISegmentedControl(items: ["Standard", "Imagery", "Hybrid"])
        styles.selectedSegmentIndex = 0
        styles.addAction(UIAction { [weak self, weak styles] _ in
            switch styles?.selectedSegmentIndex {
            case 1: self?.mapView.preferredConfiguration = MKImageryMapConfiguration()
            case 2: self?.mapView.preferredConfiguration = MKHybridMapConfiguration()
            default: self?.mapView.preferredConfiguration = MKStandardMapConfiguration()
            }
        }, for: .valueChanged)
        styles.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(styles)

        let scale = MKScaleView(mapView: mapView)
        scale.scaleVisibility = .visible
        scale.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scale)

        let tracking = MKUserTrackingButton(mapView: mapView)
        tracking.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tracking)

        NSLayoutConstraint.activate([
            styles.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            styles.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            mapView.topAnchor.constraint(equalTo: styles.bottomAnchor, constant: 8),
            mapView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            mapView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            mapView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            scale.leadingAnchor.constraint(equalTo: mapView.leadingAnchor, constant: 12),
            scale.topAnchor.constraint(equalTo: mapView.topAnchor, constant: 12),
            scale.widthAnchor.constraint(equalToConstant: 120),
            scale.heightAnchor.constraint(equalToConstant: 24),
            tracking.trailingAnchor.constraint(equalTo: mapView.trailingAnchor, constant: -12),
            tracking.bottomAnchor.constraint(equalTo: mapView.safeAreaLayoutGuide.bottomAnchor, constant: -32),
            tracking.widthAnchor.constraint(equalToConstant: 40),
            tracking.heightAnchor.constraint(equalToConstant: 40),
        ])

        addShapes()
        mapView.cameraZoomRange = MKMapView.CameraZoomRange(minCenterCoordinateDistance: 500, maxCenterCoordinateDistance: 8_000_000)
        mapView.region = MKCoordinateRegion(center: center, latitudinalMeters: 4000, longitudinalMeters: 4000)
    }

    private func addShapes() {
        if let objects = try? MKGeoJSONDecoder().decode(Data(Self.geoJSON.utf8)) {
            for case let feature as MKGeoJSONFeature in objects {
                for shape in feature.geometry {
                    if let overlay = shape as? MKOverlay {
                        mapView.addOverlay(overlay)
                    } else if let point = shape as? MKPointAnnotation {
                        point.title = "Viewpoint"
                        mapView.addAnnotation(point)
                    }
                }
            }
        }
        let route = [
            CLLocationCoordinate2D(latitude: 47.360, longitude: 8.525),
            CLLocationCoordinate2D(latitude: 47.366, longitude: 8.528),
            CLLocationCoordinate2D(latitude: 47.372, longitude: 8.526),
            CLLocationCoordinate2D(latitude: 47.381, longitude: 8.535),
            CLLocationCoordinate2D(latitude: 47.384, longitude: 8.552),
        ]
        mapView.addOverlay(MKPolyline(coordinates: route, count: route.count), level: .aboveLabels)
        let flight = [center, CLLocationCoordinate2D(latitude: 40.64, longitude: -73.78)]
        mapView.addOverlay(MKGeodesicPolyline(coordinates: flight, count: flight.count))
        mapView.addOverlay(MKCircle(center: center, radius: 300))
    }

    func mapView(_ mapView: MKMapView, rendererFor overlay: any MKOverlay) -> MKOverlayRenderer {
        switch overlay {
        case let line as MKGeodesicPolyline:
            let renderer = MKPolylineRenderer(polyline: line)
            renderer.strokeColor = .systemPurple
            renderer.lineWidth = 2
            renderer.lineDashPattern = [6, 4]
            return renderer
        case let line as MKPolyline:
            let renderer = MKGradientPolylineRenderer(polyline: line)
            renderer.setColors([.systemGreen, .systemYellow, .systemRed], locations: [0, 0.5, 1])
            renderer.lineWidth = 5
            return renderer
        case let polygons as MKMultiPolygon:
            let renderer = MKMultiPolygonRenderer(multiPolygon: polygons)
            renderer.fillColor = UIColor.systemBlue.withAlphaComponent(0.4)
            renderer.strokeColor = .systemBlue
            renderer.lineWidth = 1
            return renderer
        case let polygon as MKPolygon:
            let renderer = MKPolygonRenderer(polygon: polygon)
            renderer.fillColor = UIColor.systemGreen.withAlphaComponent(0.25)
            renderer.strokeColor = .systemGreen
            renderer.lineWidth = 2
            return renderer
        case let circle as MKCircle:
            let renderer = MKCircleRenderer(circle: circle)
            renderer.strokeColor = .systemOrange
            renderer.lineWidth = 3
            renderer.strokeEnd = 0.75
            return renderer
        default:
            return MKOverlayRenderer(overlay: overlay)
        }
    }
}

// MARK: - Place search

/// Suggestions from `MKLocalSearchCompleter` as you type; picking one runs an `MKLocalSearch` and shows the place
/// in an `MKMapItemDetailViewController`.
final class MetricsMapsSearchController: UIViewController, UITableViewDataSource, UITableViewDelegate,
    MKLocalSearchCompleterDelegate, MKMapItemDetailViewControllerDelegate {
    private let field = UITextField()
    private let table = UITableView()
    private let status = UILabel()
    private let completer = MKLocalSearchCompleter()
    private var search: MKLocalSearch?

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Place search"
        view.backgroundColor = .systemBackground
        field.placeholder = "Search for a place or address"
        field.borderStyle = .roundedRect
        field.clearButtonMode = .whileEditing
        field.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.completer.queryFragment = self.field.text ?? ""
        }, for: .editingChanged)
        status.font = .systemFont(ofSize: 13)
        status.textColor = .secondaryLabel
        status.numberOfLines = 0
        status.text = "Suggestions come from the device's geocoder."
        table.dataSource = self
        table.delegate = self
        for v in [field, status, table] as [UIView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(v)
        }
        NSLayoutConstraint.activate([
            field.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),
            field.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            field.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            status.topAnchor.constraint(equalTo: field.bottomAnchor, constant: 8),
            status.leadingAnchor.constraint(equalTo: field.leadingAnchor),
            status.trailingAnchor.constraint(equalTo: field.trailingAnchor),
            table.topAnchor.constraint(equalTo: status.bottomAnchor, constant: 8),
            table.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            table.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            table.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        completer.delegate = self
        completer.resultTypes = [.address, .pointOfInterest]
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { completer.results.count }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "completion")
            ?? UITableViewCell(style: .subtitle, reuseIdentifier: "completion")
        let completion = completer.results[indexPath.row]
        cell.textLabel?.text = completion.title
        cell.detailTextLabel?.text = completion.subtitle
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let request = MKLocalSearch.Request(completion: completer.results[indexPath.row])
        search?.cancel()
        let search = MKLocalSearch(request: request)
        self.search = search
        status.text = "Searching…"
        search.start { [weak self] response, error in
            guard let self else { return }
            guard let item = response?.mapItems.first else {
                self.status.text = "Nothing found: \(error?.localizedDescription ?? "no results")"
                return
            }
            self.status.text = "Found \(response?.mapItems.count ?? 0) place(s)."
            let detail = MKMapItemDetailViewController(mapItem: item)
            detail.delegate = self
            self.present(UINavigationController(rootViewController: detail), animated: true)
        }
    }

    func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        status.text = completer.results.isEmpty ? "No suggestions." : "\(completer.results.count) suggestion(s)."
        table.reloadData()
    }

    func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: any Error) {
        status.text = "Suggestions failed: \(error.localizedDescription)"
    }

    func mapItemDetailViewControllerDidFinish(_ detailViewController: MKMapItemDetailViewController) {
        detailViewController.dismiss(animated: true)
    }
}

// MARK: - Distances

/// A slider for a distance, shown by `MKDistanceFormatter` in each unit system and style, and parsed back.
final class MetricsMapsDistanceController: UIViewController {
    private let slider = UISlider()
    private let output = UILabel()
    private let units = UISegmentedControl(items: ["Locale", "Metric", "Imperial", "Yards"])
    private let style = UISegmentedControl(items: ["Default", "Abbreviated", "Full"])
    private let formatter = MKDistanceFormatter()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Distances"
        view.backgroundColor = .systemBackground
        slider.minimumValue = 0
        slider.maximumValue = 5   // log10 of meters: 1 m to 100 km
        slider.value = 2.5
        units.selectedSegmentIndex = 0
        style.selectedSegmentIndex = 0
        output.numberOfLines = 0
        output.font = .monospacedSystemFont(ofSize: 15, weight: .regular)
        for control in [slider, units, style] as [UIControl] {
            control.addAction(UIAction { [weak self] _ in self?.update() }, for: .valueChanged)
        }
        let stack = UIStackView(arrangedSubviews: [units, style, slider, output])
        stack.axis = .vertical
        stack.spacing = 16
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
        ])
        update()
    }

    private func update() {
        formatter.units = MKDistanceFormatter.Units(rawValue: UInt(units.selectedSegmentIndex)) ?? .default
        formatter.unitStyle = MKDistanceFormatter.DistanceUnitStyle(rawValue: UInt(style.selectedSegmentIndex)) ?? .default
        let meters = pow(10, Double(slider.value))
        let text = formatter.string(fromDistance: meters)
        output.text = """
        \(String(format: "%.1f", meters)) m
        → "\(text)"
        → back: \(String(format: "%.1f", formatter.distance(from: text))) m
        """
    }
}

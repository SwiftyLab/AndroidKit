import CoreLocation
import UIKit

/// Opens a `CLMonitor`, adds circles around the current location (one you're inside, one a few kilometres away)
/// and lists the events it sends. The monitor keeps its conditions between launches, so reopening the screen
/// shows what was being watched.
@available(iOS 18.0, *)
final class PlacesMonitorViewController: PlacesStackViewController, CLLocationManagerDelegate {
    private static let monitorName = "HelloUIKitGeofences"

    private let manager = CLLocationManager()
    private let whereLabel = UILabel()
    private let conditionsLabel = UILabel()
    private let eventsLabel = UILabel()
    private var monitor: CLMonitor?
    private var eventsTask: Task<Void, Never>?
    private var here: CLLocation?
    private var eventLines: [String] = []

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Geofence"
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        for label in [whereLabel, conditionsLabel, eventsLabel] {
            label.numberOfLines = 0
            label.font = .preferredFont(forTextStyle: .body)
        }

        addSection("Where you are")
        stack.addArrangedSubview(whereLabel)
        addButton("Find my location") { [weak self] in self?.locate() }

        addSection("Conditions")
        addButton("Watch 150 m around me") { [weak self] in self?.addCircle(offsetKilometres: 0, radius: 150) }
        addButton("Watch 200 m around a spot 3 km north") { [weak self] in
            self?.addCircle(offsetKilometres: 3, radius: 200)
        }
        addButton("Stop watching everything") { [weak self] in self?.removeAll() }
        stack.addArrangedSubview(conditionsLabel)

        addSection("Events")
        eventsLabel.text = "None yet."
        stack.addArrangedSubview(eventsLabel)

        whereLabel.text = "Permission: \(Self.describe(manager.authorizationStatus)). Find your location to start."
        Task { await self.open() }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if isMovingFromParent { eventsTask?.cancel() }
    }

    private func open() async {
        let monitor = await CLMonitor(Self.monitorName)
        self.monitor = monitor
        eventsTask = Task { [weak self] in
            do {
                for try await event in await monitor.events {
                    self?.record(event)
                }
            } catch {
                self?.eventsLabel.text = "Events ended: \(error)"
            }
        }
        await refreshConditions()
    }

    private func locate() {
        switch manager.authorizationStatus {
        case .notDetermined:
            whereLabel.text = "Asking for permission..."
            manager.requestWhenInUseAuthorization()
        case .denied, .restricted:
            whereLabel.text = "Location permission is \(Self.describe(manager.authorizationStatus))."
        default:
            whereLabel.text = "Finding you..."
            manager.requestLocation()
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        if manager.authorizationStatus == .authorizedWhenInUse || manager.authorizationStatus == .authorizedAlways {
            whereLabel.text = "Finding you..."
            manager.requestLocation()
        } else if manager.authorizationStatus != .notDetermined {
            whereLabel.text = "Location permission is \(Self.describe(manager.authorizationStatus))."
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        here = location
        whereLabel.text = String(format: "%@ (within %.0f m)", Self.describe(location.coordinate),
                                 location.horizontalAccuracy)
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) {
        whereLabel.text = "Couldn't find you: \(error.localizedDescription)"
    }

    private func addCircle(offsetKilometres: Double, radius: CLLocationDistance) {
        guard let here, let monitor else {
            whereLabel.text = "Find your location first."
            return
        }
        // About 111 km per degree of latitude.
        let center = CLLocationCoordinate2D(latitude: here.coordinate.latitude + offsetKilometres / 111,
                                            longitude: here.coordinate.longitude)
        let identifier = offsetKilometres == 0 ? "Around me" : "\(Int(offsetKilometres)) km north"
        let condition = CLMonitor.CircularGeographicCondition(center: center, radius: radius)
        Task {
            if offsetKilometres == 0 {
                await monitor.add(condition, identifier: identifier)
            } else {
                // It's far away, so start out assuming we're outside: an event comes only if that's wrong.
                await monitor.add(condition, identifier: identifier, assuming: .unsatisfied)
            }
            await refreshConditions()
        }
    }

    private func removeAll() {
        guard let monitor else { return }
        Task {
            for identifier in await monitor.identifiers {
                await monitor.remove(identifier)
            }
            await refreshConditions()
        }
    }

    private func refreshConditions() async {
        guard let monitor else { return }
        var lines: [String] = []
        for identifier in await monitor.identifiers {
            guard let record = await monitor.record(for: identifier) else { continue }
            var line = "\(identifier): \(Self.describe(record.lastEvent.state))"
            if let circle = record.condition as? CLMonitor.CircularGeographicCondition {
                line += String(format: ", %.0f m around %@", circle.radius, Self.describe(circle.center))
            }
            lines.append(line)
        }
        conditionsLabel.text = lines.isEmpty ? "Nothing watched." : lines.joined(separator: "\n")
    }

    private func record(_ event: CLMonitor.Event) {
        var line = "\(Self.timeFormatter.string(from: event.date)) \(event.identifier): \(Self.describe(event.state))"
        if event.authorizationDenied { line += " (permission denied)" }
        if event.accuracyLimited { line += " (approximate location)" }
        if event.conditionUnsupported { line += " (unsupported here)" }
        eventLines.insert(line, at: 0)
        eventsLabel.text = eventLines.prefix(12).joined(separator: "\n")
        Task { await refreshConditions() }
    }

    private static func describe(_ state: CLMonitor.Event.State) -> String {
        switch state {
        case .satisfied: return "inside"
        case .unsatisfied: return "outside"
        case .unmonitored: return "not monitored"
        case .unknown: return "unknown"
        @unknown default: return "unknown"
        }
    }
}

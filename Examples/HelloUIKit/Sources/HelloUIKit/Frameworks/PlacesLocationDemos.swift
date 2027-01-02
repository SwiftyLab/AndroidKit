import CoreLocation
import UIKit

/// Asks for location permission and shows the answer, streams `CLLocationUpdate.liveUpdates()` (with whether
/// the device is standing still), holds a `CLServiceSession` and prints its diagnostics, and turns the latest fix
/// into an address with `CLGeocoder`.
@available(iOS 18.0, *)
final class PlacesLocationViewController: PlacesStackViewController, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private let geocoder = CLGeocoder()
    private let statusLabel = UILabel()
    private let updateLabel = UILabel()
    private let sessionLabel = UILabel()
    private let addressLabel = UILabel()
    private var liveButton: UIButton?
    private var sessionButton: UIButton?
    private var updatesTask: Task<Void, Never>?
    private var session: CLServiceSession?
    private var sessionTask: Task<Void, Never>?
    private var firstLocation: CLLocation?
    private var lastLocation: CLLocation?
    private var updateCount = 0

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Location"
        manager.delegate = self

        addSection("Permission")
        for label in [statusLabel, updateLabel, sessionLabel, addressLabel] {
            label.numberOfLines = 0
            label.font = .preferredFont(forTextStyle: .body)
        }
        stack.addArrangedSubview(statusLabel)
        addButton("Ask for when-in-use permission") { [weak self] in self?.manager.requestWhenInUseAuthorization() }
        addButton("Ask for precise location once") { [weak self] in
            self?.manager.requestTemporaryFullAccuracyAuthorization(withPurposeKey: "HelloUIKitDemo") { error in
                self?.statusLabel.text = (self?.statusText() ?? "") + (error.map { "\nRequest failed: \($0)" } ?? "")
            }
        }

        addSection("Live updates")
        liveButton = addButton("Start live updates") { [weak self] in self?.toggleLiveUpdates() }
        updateLabel.text = "Not running."
        stack.addArrangedSubview(updateLabel)

        addSection("Service session")
        sessionButton = addButton("Hold a when-in-use session") { [weak self] in self?.toggleSession() }
        sessionLabel.text = "No session."
        stack.addArrangedSubview(sessionLabel)

        addSection("Address")
        addButton("Look up the address of the latest fix") { [weak self] in self?.lookUpAddress() }
        addressLabel.text = "Start live updates, then look the address up."
        stack.addArrangedSubview(addressLabel)

        statusLabel.text = statusText()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if isMovingFromParent {
            updatesTask?.cancel()
            sessionTask?.cancel()
            session?.invalidate()
            geocoder.cancelGeocode()
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        statusLabel.text = statusText()
    }

    private func statusText() -> String {
        let accuracy = manager.accuracyAuthorization == .fullAccuracy ? "precise" : "approximate"
        return """
        Location services: \(CLLocationManager.locationServicesEnabled() ? "on" : "off")
        Permission: \(Self.describe(manager.authorizationStatus))
        Accuracy: \(accuracy)
        """
    }

    private func toggleLiveUpdates() {
        if let task = updatesTask {
            task.cancel()
            updatesTask = nil
            liveButton?.setTitle("Start live updates", for: .normal)
            updateLabel.text = "Stopped after \(updateCount) updates."
            return
        }
        updateCount = 0
        firstLocation = nil
        liveButton?.setTitle("Stop live updates", for: .normal)
        updateLabel.text = "Waiting for the first update..."
        updatesTask = Task { [weak self] in
            do {
                for try await update in CLLocationUpdate.liveUpdates() {
                    guard let self else { return }
                    self.show(update)
                }
            } catch {
                self?.updateLabel.text = "Updates ended: \(error)"
            }
        }
    }

    private func show(_ update: CLLocationUpdate) {
        updateCount += 1
        var lines = ["Update \(updateCount)"]
        if let location = update.location {
            if firstLocation == nil { firstLocation = location }
            lastLocation = location
            lines.append("Where: \(Self.describe(location.coordinate))")
            lines.append(String(format: "Accuracy: %.0f m, speed: %.1f m/s", location.horizontalAccuracy,
                                max(0, location.speed)))
            if let first = firstLocation {
                lines.append(String(format: "Moved %.0f m since the first fix", location.distance(from: first)))
            }
            lines.append("At: \(Self.timeFormatter.string(from: location.timestamp))")
        }
        if update.stationary { lines.append("Standing still: updates pause until you move.") }
        if update.authorizationRequestInProgress { lines.append("Waiting for the permission dialog.") }
        if update.authorizationDenied { lines.append("Permission denied for this app.") }
        if update.authorizationDeniedGlobally { lines.append("Location services are off.") }
        if update.accuracyLimited { lines.append("Approximate location only.") }
        if update.locationUnavailable { lines.append("No location available right now.") }
        updateLabel.text = lines.joined(separator: "\n")
        statusLabel.text = statusText()
    }

    private func toggleSession() {
        if let session {
            session.invalidate()
            sessionTask?.cancel()
            self.session = nil
            sessionButton?.setTitle("Hold a when-in-use session", for: .normal)
            sessionLabel.text = "Session invalidated."
            return
        }
        let session = CLServiceSession(authorization: .whenInUse)
        self.session = session
        sessionButton?.setTitle("Invalidate the session", for: .normal)
        sessionLabel.text = "Session held; waiting for diagnostics..."
        sessionTask = Task { [weak self] in
            var count = 0
            do {
                for try await diagnostic in session.diagnostics {
                    count += 1
                    var flags: [String] = []
                    if diagnostic.authorizationRequestInProgress { flags.append("asking") }
                    if diagnostic.authorizationDenied { flags.append("denied") }
                    if diagnostic.authorizationDeniedGlobally { flags.append("services off") }
                    if diagnostic.authorizationRestricted { flags.append("restricted") }
                    if diagnostic.fullAccuracyDenied { flags.append("precise location denied") }
                    self?.sessionLabel.text = "Diagnostic \(count): "
                        + (flags.isEmpty ? "all requirements met" : flags.joined(separator: ", "))
                }
            } catch {
                self?.sessionLabel.text = "Diagnostics ended: \(error)"
            }
        }
    }

    private func lookUpAddress() {
        guard let location = lastLocation else {
            addressLabel.text = "No fix yet: start live updates first."
            return
        }
        addressLabel.text = "Looking up \(Self.describe(location.coordinate))..."
        geocoder.reverseGeocodeLocation(location) { [weak self] placemarks, error in
            guard let self else { return }
            if let error {
                self.addressLabel.text = "Lookup failed: \(error.localizedDescription)"
                return
            }
            guard let placemark = placemarks?.first else {
                self.addressLabel.text = "No address found here."
                return
            }
            let parts = [placemark.name, placemark.thoroughfare, placemark.locality, placemark.administrativeArea,
                         placemark.postalCode, placemark.country].compactMap { $0 }
            var text = parts.joined(separator: ", ")
            if let zone = placemark.timeZone { text += "\nTime zone: \(zone.identifier)" }
            self.addressLabel.text = text.isEmpty ? "The address has no details." : text
        }
    }
}

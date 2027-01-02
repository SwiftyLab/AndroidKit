import CoreLocation
import UIKit

/// A compass: `CLLocationManager`'s heading updates turn a needle, with the magnetic and true headings, the
/// accuracy and the raw field, a heading filter to pick, the edge the heading is for, and a note when the
/// magnetometer asks to be calibrated.
@available(iOS 18.0, *)
final class PlacesHeadingViewController: PlacesStackViewController, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private let dial = UIView()
    private let needle = UIView()
    private let headingLabel = UILabel()
    private let detailLabel = UILabel()
    private let calibrationLabel = UILabel()
    private let filters = UISegmentedControl(items: ["Every change", "1°", "10°"])
    private let edges = UISegmentedControl(items: ["Top", "Upside down", "Left landscape", "Right landscape"])
    private var startButton: UIButton?
    private var running = false
    private var count = 0

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Compass"
        manager.delegate = self

        addSection("Compass")
        addLabel(CLLocationManager.headingAvailable() ? "This device has a compass." : "This device has no compass: nothing is reported.",
                 style: .subheadline)
        dial.translatesAutoresizingMaskIntoConstraints = false
        dial.backgroundColor = .secondarySystemGroupedBackground
        dial.layer.cornerRadius = 90
        dial.layer.borderWidth = 2
        dial.layer.borderColor = UIColor.separator.cgColor
        needle.backgroundColor = .systemRed
        needle.layer.cornerRadius = 3
        needle.frame = CGRect(x: 87, y: 14, width: 6, height: 76)
        needle.layer.anchorPoint = CGPoint(x: 0.5, y: 1)
        needle.layer.position = CGPoint(x: 90, y: 90)
        dial.addSubview(needle)
        let north = UILabel()
        north.text = "N"
        north.font = .preferredFont(forTextStyle: .caption1)
        north.frame = CGRect(x: 84, y: -2, width: 12, height: 16)
        dial.addSubview(north)
        let holder = UIView()
        holder.addSubview(dial)
        NSLayoutConstraint.activate([
            dial.widthAnchor.constraint(equalToConstant: 180),
            dial.heightAnchor.constraint(equalToConstant: 180),
            dial.centerXAnchor.constraint(equalTo: holder.centerXAnchor),
            dial.topAnchor.constraint(equalTo: holder.topAnchor),
            dial.bottomAnchor.constraint(equalTo: holder.bottomAnchor),
        ])
        stack.addArrangedSubview(holder)

        for label in [headingLabel, detailLabel, calibrationLabel] {
            label.numberOfLines = 0
            label.font = .preferredFont(forTextStyle: .body)
            stack.addArrangedSubview(label)
        }
        headingLabel.font = .monospacedDigitSystemFont(ofSize: 28, weight: .semibold)
        headingLabel.text = "—"
        detailLabel.text = "Start the compass. The true heading needs location permission (ask on the Location demo)."
        calibrationLabel.textColor = .systemOrange
        startButton = addButton("Start the compass") { [weak self] in self?.toggle() }

        addSection("Heading filter")
        filters.selectedSegmentIndex = 1
        filters.addAction(UIAction { [weak self] _ in self?.applyFilter() }, for: .valueChanged)
        stack.addArrangedSubview(filters)

        addSection("Edge the heading is for")
        edges.selectedSegmentIndex = 0
        edges.addAction(UIAction { [weak self] _ in self?.applyOrientation() }, for: .valueChanged)
        stack.addArrangedSubview(edges)
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        manager.stopUpdatingHeading()
        running = false
        startButton?.setTitle("Start the compass", for: .normal)
    }

    private func toggle() {
        running.toggle()
        if running {
            applyFilter()
            applyOrientation()
            manager.startUpdatingHeading()
        } else {
            manager.stopUpdatingHeading()
        }
        startButton?.setTitle(running ? "Stop the compass" : "Start the compass", for: .normal)
    }

    private func applyFilter() {
        manager.headingFilter = [kCLHeadingFilterNone, 1, 10][filters.selectedSegmentIndex]
    }

    private func applyOrientation() {
        let orientations: [CLDeviceOrientation] = [.portrait, .portraitUpsideDown, .landscapeLeft, .landscapeRight]
        manager.headingOrientation = orientations[edges.selectedSegmentIndex]
    }

    func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        let magnetic = newHeading.magneticHeading, trueHeading = newHeading.trueHeading
        let accuracy = newHeading.headingAccuracy
        count += 1
        let shown = trueHeading >= 0 ? trueHeading : magnetic
        needle.transform = CGAffineTransform(rotationAngle: -shown * .pi / 180)
        headingLabel.text = String(format: "%.0f° %@", shown, Self.compassPoint(shown))
        let trueText = trueHeading >= 0 ? String(format: "%.1f°", trueHeading) : "unknown (no location yet)"
        let accuracyText = accuracy >= 0 ? String(format: "±%.0f°", accuracy) : "unknown"
        detailLabel.text = String(format: "Magnetic %.1f°, true %@\nAccuracy %@\nField x %.1f, y %.1f, z %.1f µT\n%d updates",
                                  magnetic, trueText, accuracyText, newHeading.x, newHeading.y, newHeading.z, count)
        if accuracy >= 0 && accuracy < 30 { calibrationLabel.text = nil }
    }

    func locationManagerShouldDisplayHeadingCalibration(_ manager: CLLocationManager) -> Bool {
        calibrationLabel.text = "The compass wants calibrating: move the device in a figure 8."
        return true
    }

    private static func compassPoint(_ degrees: Double) -> String {
        let points = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
        return points[Int((degrees + 22.5) / 45) % 8]
    }
}

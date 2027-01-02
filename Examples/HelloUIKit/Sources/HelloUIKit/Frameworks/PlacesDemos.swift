import CoreLocation
import EventKit
import UIKit

extension FrameworkDemo {
    /// This group's demos, listed on the Frameworks screen.
    @MainActor static var places: [FrameworkDemo] {
        guard #available(iOS 18.0, *) else { return [] }
        return [
            FrameworkDemo(
                title: "Location",
                subtitle: "CoreLocation: permission, live updates, a service session, reverse geocoding",
                make: { PlacesLocationViewController() }
            ),
            FrameworkDemo(
                title: "Compass",
                subtitle: "CoreLocation: heading updates, true north, heading filter and orientation, calibration",
                make: { PlacesHeadingViewController() }
            ),
            FrameworkDemo(
                title: "Geofence",
                subtitle: "CoreLocation: CLMonitor watching a circle around where you are",
                make: { PlacesMonitorViewController() }
            ),
            FrameworkDemo(
                title: "Calendar events",
                subtitle: "EventKit: access, calendars and sources, the next week's events",
                make: { PlacesCalendarViewController() }
            ),
            FrameworkDemo(
                title: "Add an event",
                subtitle: "EventKit: a weekly event with an alarm, one occurrence moved, then removed",
                make: { PlacesEventEditorViewController() }
            ),
        ]
    }
}

/// A scrolling column of section titles, labels and buttons that this group's demo screens are built from.
class PlacesStackViewController: UIViewController {
    let stack = UIStackView()
    private let scrollView = UIScrollView()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemGroupedBackground
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)
        stack.axis = .vertical
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(stack)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            stack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -16),
            stack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -16),
        ])
    }

    func addSection(_ title: String) {
        let label = UILabel()
        label.text = title.uppercased()
        // Read (and found by search) as written, not spelled out in capitals.
        label.accessibilityLabel = title
        label.accessibilityTraits = .header
        label.font = .preferredFont(forTextStyle: .caption1)
        label.textColor = .secondaryLabel
        stack.addArrangedSubview(label)
    }

    @discardableResult
    func addLabel(_ text: String = "", style: UIFont.TextStyle = .body) -> UILabel {
        let label = UILabel()
        label.numberOfLines = 0
        label.font = .preferredFont(forTextStyle: style)
        label.text = text
        stack.addArrangedSubview(label)
        return label
    }

    @discardableResult
    func addButton(_ title: String, action: @escaping () -> Void) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.contentHorizontalAlignment = .leading
        button.addAction(UIAction { _ in action() }, for: .touchUpInside)
        stack.addArrangedSubview(button)
        return button
    }

    static func describe(_ status: CLAuthorizationStatus) -> String {
        switch status {
        case .notDetermined: return "not determined"
        case .restricted: return "restricted"
        case .denied: return "denied"
        case .authorizedAlways: return "always"
        case .authorizedWhenInUse: return "when in use"
        @unknown default: return "unknown"
        }
    }

    @available(iOS 17.0, *)
    static func describe(_ status: EKAuthorizationStatus) -> String {
        switch status {
        case .notDetermined: return "not determined"
        case .restricted: return "restricted"
        case .denied: return "denied"
        case .fullAccess: return "full access"
        case .writeOnly: return "write only"
        @unknown default: return "unknown"
        }
    }

    static func describe(_ coordinate: CLLocationCoordinate2D) -> String {
        String(format: "%.5f, %.5f", coordinate.latitude, coordinate.longitude)
    }

    static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()
}

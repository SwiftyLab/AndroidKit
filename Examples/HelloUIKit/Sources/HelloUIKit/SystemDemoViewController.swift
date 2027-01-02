import UIKit

/// The system and its environment: what the device, screen and battery report, the app's bundle (its Info.plist,
/// a localized string in the device's language, a file and an asset catalog image, which `make apk PACKAGING=gradle`
/// packages from `Examples/HelloUIKit/Resources`), opening URLs and the app's settings, screen brightness, keeping
/// the screen on, live dark mode (try `adb shell cmd uimode night yes`), a grid of system symbols, a PNG and JPEG
/// round trip, and a landscape-only screen (presented full screen, which is what decides the orientations: a view
/// controller inside a navigation controller isn't asked).
final class SystemDemoViewController: UIViewController {
    private let scrollView = UIScrollView()
    private let stack = UIStackView()
    private let infoLabel = UILabel()
    private let appearanceLabel = UILabel()
    private let roundTripLabel = UILabel()
    private let roundTripImageView = UIImageView()
    private let keepOnButton = UIButton(type: .system)
    private var observers: [NSObjectProtocol] = []

    private static let symbolNames = [
        "star.fill", "heart.fill", "house", "person.circle", "gearshape", "magnifyingglass", "trash", "bell",
        "checkmark.circle.fill", "xmark.circle", "plus.circle.fill", "info.circle", "exclamationmark.triangle",
        "folder", "envelope", "camera", "photo", "play.fill", "pause.fill", "arrow.clockwise", "lock",
        "sun.max", "moon.fill", "globe", "calendar", "clock", "doc.text", "bookmark", "cart", "location.fill",
        "wifi", "battery.75", "bolt.fill", "eye", "paperplane", "square.and.arrow.up", "chevron.right",
        "list.bullet", "slider.horizontal.3", "speaker.wave.2", "hammer.fill", "giftcard", "gift.fill", "creditcard",
        "hourglass", "pin.fill", "doc.on.doc", "delete.left", "arrow.uturn.backward",
    ]

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "System"
        view.backgroundColor = .systemGroupedBackground

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)
        stack.axis = .vertical
        stack.spacing = 12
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

        infoLabel.numberOfLines = 0
        infoLabel.font = .preferredFont(forTextStyle: .footnote)
        appearanceLabel.numberOfLines = 0
        appearanceLabel.font = .preferredFont(forTextStyle: .headline)
        stack.addArrangedSubview(section("Device and screen"))
        stack.addArrangedSubview(infoLabel)
        stack.addArrangedSubview(appearanceLabel)

        stack.addArrangedSubview(section("Bundle"))
        stack.addArrangedSubview(bundleInfo())

        stack.addArrangedSubview(section("Open"))
        stack.addArrangedSubview(row([
            button("Open web page") { UIApplication.shared.open(URL(string: "https://www.swift.org")!) },
            button("App settings") { UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!) },
        ]))

        stack.addArrangedSubview(section("Screen"))
        stack.addArrangedSubview(row([
            button("Dimmer") { UIScreen.main.brightness = max(0, UIScreen.main.brightness - 0.2) },
            button("Brighter") { UIScreen.main.brightness = min(1, UIScreen.main.brightness + 0.2) },
        ]))
        keepOnButton.addAction(UIAction { [weak self] _ in
            UIApplication.shared.isIdleTimerDisabled.toggle()
            self?.updateKeepOn()
        }, for: .touchUpInside)
        updateKeepOn()
        stack.addArrangedSubview(keepOnButton)
        stack.addArrangedSubview(button("Show a landscape-only screen") { [weak self] in
            let landscape = LandscapeOnlyViewController()
            landscape.modalPresentationStyle = .fullScreen
            self?.present(landscape, animated: true)
        })

        stack.addArrangedSubview(section("Symbols"))
        stack.addArrangedSubview(symbolGrid())

        stack.addArrangedSubview(section("PNG and JPEG"))
        roundTripLabel.numberOfLines = 0
        roundTripLabel.font = .preferredFont(forTextStyle: .footnote)
        roundTripImageView.contentMode = .scaleAspectFit
        roundTripImageView.heightAnchor.constraint(equalToConstant: 60).isActive = true
        stack.addArrangedSubview(roundTripLabel)
        stack.addArrangedSubview(roundTripImageView)
        roundTrip()

        UIDevice.current.isBatteryMonitoringEnabled = true
        UIDevice.current.beginGeneratingDeviceOrientationNotifications()
        let names = [UIDevice.batteryLevelDidChangeNotification, UIDevice.batteryStateDidChangeNotification,
                     UIDevice.orientationDidChangeNotification, UIScreen.brightnessDidChangeNotification]
        observers = names.map { name in
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.updateInfo() }
            }
        }
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (self: Self, _: UITraitCollection) in
            self.updateAppearance()
        }
        updateInfo()
        updateAppearance()
    }

    deinit {
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
    }

    private func updateInfo() {
        let device = UIDevice.current, screen = UIScreen.main
        let battery = device.batteryLevel < 0 ? "unknown" : "\(Int(device.batteryLevel * 100))%"
        let state: String
        switch device.batteryState {
        case .charging: state = "charging"
        case .full: state = "full"
        case .unplugged: state = "on battery"
        default: state = "unknown"
        }
        infoLabel.text = """
        \(device.name) — \(device.model), \(device.systemName) \(device.systemVersion)
        Vendor ID: \(device.identifierForVendor?.uuidString.prefix(8) ?? "?")…
        Screen: \(Int(screen.bounds.width))×\(Int(screen.bounds.height)) pt at \(screen.scale)x, \
        native \(Int(screen.nativeBounds.width))×\(Int(screen.nativeBounds.height)) px, \(screen.maximumFramesPerSecond) fps
        Battery: \(battery), \(state)
        Device orientation: \(Self.name(device.orientation))
        Brightness: \(Int(screen.brightness * 100))%
        """
    }

    private func updateKeepOn() {
        let on = UIApplication.shared.isIdleTimerDisabled
        keepOnButton.setTitle(on ? "Keep screen on: on" : "Keep screen on: off", for: .normal)
    }

    private func updateAppearance() {
        let dark = traitCollection.userInterfaceStyle == .dark
        appearanceLabel.text = dark ? "Dark mode is on" : "Light mode is on"
        appearanceLabel.textColor = UIColor { $0.userInterfaceStyle == .dark ? .systemYellow : .systemBlue }
    }

    static func name(_ orientation: UIDeviceOrientation) -> String {
        switch orientation {
        case .portrait: return "portrait"
        case .portraitUpsideDown: return "upside down"
        case .landscapeLeft: return "landscape left"
        case .landscapeRight: return "landscape right"
        case .faceUp: return "face up"
        case .faceDown: return "face down"
        default: return "unknown"
        }
    }

    /// Draws an image, then decodes its PNG and JPEG files back.
    private func roundTrip() {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        let image = UIGraphicsImageRenderer(size: CGSize(width: 120, height: 60), format: format).image { context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 120, height: 60))
            UIColor.systemOrange.setFill()
            UIBezierPath(ovalIn: CGRect(x: 35, y: 5, width: 50, height: 50)).fill()
        }
        let png = image.pngData()
        let jpeg = image.jpegData(compressionQuality: 0.7)
        let decoded = png.flatMap { UIImage(data: $0, scale: 2) }
        roundTripImageView.image = decoded
        roundTripLabel.text = "PNG: \(png?.count ?? 0) bytes, decoded \(decoded.map { "\(Int($0.size.width))×\(Int($0.size.height)) pt" } ?? "failed")\n"
            + "JPEG: \(jpeg?.count ?? 0) bytes, decoded \(jpeg.flatMap { UIImage(data: $0) } != nil ? "OK" : "failed")"
    }

    // MARK: Building blocks

    private func symbolGrid() -> UIView {
        let grid = UIStackView()
        grid.axis = .vertical
        grid.spacing = 8
        let perRow = 8
        for start in stride(from: 0, to: Self.symbolNames.count, by: perRow) {
            let names = Self.symbolNames[start..<min(start + perRow, Self.symbolNames.count)]
            let line = UIStackView(arrangedSubviews: names.map { name in
                let imageView = UIImageView(image: UIImage(systemName: name))
                imageView.contentMode = .center
                imageView.tintColor = .label
                imageView.accessibilityLabel = name
                return imageView
            })
            line.distribution = .fillEqually
            grid.addArrangedSubview(line)
        }
        return grid
    }

    /// What `Bundle.main` finds: on Android, only in an APK packaged with the app's resources (`PACKAGING=gradle`).
    private func bundleInfo() -> UIView {
        let bundle = Bundle.main
        var lines = [
            NSLocalizedString("bundle.greeting", value: "No localized strings in this build", comment: "A greeting from the app's bundle"),
            "Identifier: \(bundle.bundleIdentifier ?? "none"), version \(bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "none")",
            "Localization: \(bundle.preferredLocalizations.first ?? "none") of \(bundle.localizations.joined(separator: ", "))",
            "Bundle(for:) this class is Bundle.main: \(Bundle(for: SystemDemoViewController.self).bundleURL == bundle.bundleURL)",
        ]
        // A .stringsdict plural: each count picks its own form.
        let photos = NSLocalizedString("bundle.photos", value: "%d photos", comment: "How many photos there are")
        lines.append([0, 1, 2, 5].map { String.localizedStringWithFormat(photos, $0) }.joined(separator: ", "))
        if let url = bundle.url(forResource: "sample", withExtension: "json"), let data = try? Data(contentsOf: url),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: String], let message = json["message"] {
            lines.append(message)
        } else {
            lines.append("No sample.json in the bundle")
        }
        #if canImport(SwiftJava)
        lines.append(SwiftJavaDemo.describeDevice())
        #endif
        let label = UILabel()
        label.numberOfLines = 0
        label.font = .preferredFont(forTextStyle: .footnote)
        label.text = lines.joined(separator: "\n")
        let badge = UIImageView(image: UIImage(named: "Badge"))
        badge.contentMode = .scaleAspectFit
        badge.widthAnchor.constraint(equalToConstant: 48).isActive = true
        badge.heightAnchor.constraint(equalToConstant: 48).isActive = true
        let row = UIStackView(arrangedSubviews: [badge, label])
        row.spacing = 12
        row.alignment = .center
        return row
    }

    private func section(_ title: String) -> UILabel {
        let label = UILabel()
        label.text = title.uppercased()
        // Read (and found by search) as written, not spelled out in capitals.
        label.accessibilityLabel = title
        label.accessibilityTraits = .header
        label.font = .preferredFont(forTextStyle: .caption1)
        label.textColor = .secondaryLabel
        return label
    }

    private func button(_ title: String, _ action: @escaping () -> Void) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.addAction(UIAction { _ in action() }, for: .touchUpInside)
        return button
    }

    private func row(_ views: [UIView]) -> UIStackView {
        let row = UIStackView(arrangedSubviews: views)
        row.distribution = .fillEqually
        row.spacing = 8
        return row
    }
}

/// A screen that only supports landscape: while it covers the screen the interface turns to landscape, and
/// goes back when it's closed.
private final class LandscapeOnlyViewController: UIViewController {
    private let label = UILabel()

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .landscape }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        label.numberOfLines = 0
        label.textAlignment = .center
        label.font = .preferredFont(forTextStyle: .title2)
        let close = UIButton(type: .system)
        close.setTitle("Close", for: .normal)
        close.addAction(UIAction { [weak self] _ in self?.dismiss(animated: true) }, for: .touchUpInside)
        let stack = UIStackView(arrangedSubviews: [UIImageView(image: UIImage(systemName: "lock")), label, close])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 16
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerYAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 16),
        ])
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let size = view.bounds.size
        label.text = "This screen only supports landscape.\n\(Int(size.width))×\(Int(size.height)) pt"
    }
}

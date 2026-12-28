// The place card for a map item, and the older pin annotation view.

import Foundation
import CoreLocation
import UIKit

// MARK: - Map item detail

@preconcurrency @MainActor public protocol MKMapItemDetailViewControllerDelegate: NSObjectProtocol {
    /// The person tapped Done.
    func mapItemDetailViewControllerDidFinish(_ detailViewController: MKMapItemDetailViewController)
}

/// A card for a place: its name, category, address, phone number and website, an optional small map, and a
/// button that opens the place in the maps app. Done (in a navigation bar) tells the delegate.
@preconcurrency @MainActor open class MKMapItemDetailViewController: UIViewController {
    open weak var delegate: (any MKMapItemDetailViewControllerDelegate)?
    open var mapItem: MKMapItem? { didSet { if isViewLoaded { _reload() } } }
    private let _displaysMap: Bool
    private let _stack = UIStackView()
    private var _map: MKMapView?

    public convenience init(mapItem: MKMapItem?) {
        self.init(mapItem: mapItem, displaysMap: true)
    }

    public init(mapItem: MKMapItem?, displaysMap: Bool) {
        self.mapItem = mapItem
        _displaysMap = displaysMap
        super.init(nibName: nil, bundle: nil)
    }

    public required init?(coder: NSCoder) {
        _displaysMap = true
        super.init(coder: coder)
    }

    open override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Done", primaryAction: UIAction { [weak self] _ in self?._done() })
        _stack.axis = .vertical
        _stack.spacing = 8
        _stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(_stack)
        NSLayoutConstraint.activate([
            _stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            _stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            _stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
        ])
        _reload()
    }

    private func _done() { delegate?.mapItemDetailViewControllerDidFinish(self) }

    private func _openInMaps() { _ = mapItem?.openInMaps(launchOptions: nil) }

    private func _label(_ text: String?, font: UIFont, color: UIColor = .label) {
        guard let text, !text.isEmpty else { return }
        let label = UILabel()
        label.text = text
        label.font = font
        label.textColor = color
        label.numberOfLines = 0
        _stack.addArrangedSubview(label)
    }

    private func _reload() {
        for view in _stack.arrangedSubviews {
            _stack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        guard let item = mapItem else { return }
        if _displaysMap {
            let map = _map ?? MKMapView()
            _map = map
            map.removeAnnotations(map.annotations)
            if let annotation = MKMapItemAnnotation(mapItem: item) { map.addAnnotation(annotation) }
            map.region = MKCoordinateRegion(center: item.location.coordinate, latitudinalMeters: 800, longitudinalMeters: 800)
            map.heightAnchor.constraint(equalToConstant: 180).isActive = true
            _stack.addArrangedSubview(map)
        }
        _label(item.name ?? "Unknown Place", font: .systemFont(ofSize: 22, weight: .bold))
        _label(item.pointOfInterestCategory.map(Self._categoryName), font: .systemFont(ofSize: 15), color: .secondaryLabel)
        _label(item.address?.fullAddress, font: .systemFont(ofSize: 15))
        _label(item.phoneNumber, font: .systemFont(ofSize: 15), color: .systemBlue)
        _label(item.url?.absoluteString, font: .systemFont(ofSize: 15), color: .systemBlue)
        let open = UIButton(type: .system)
        open.setTitle("Open in Maps", for: .normal)
        open.addAction(UIAction { [weak self] _ in self?._openInMaps() }, for: .touchUpInside)
        _stack.addArrangedSubview(open)
    }

    /// "MKPOICategoryNationalPark" → "National Park".
    static func _categoryName(_ category: MKPointOfInterestCategory) -> String {
        let name = category.rawValue.hasPrefix("MKPOICategory") ? String(category.rawValue.dropFirst(13)) : category.rawValue
        var words = ""
        for (i, c) in name.enumerated() {
            let previous = i > 0 ? name[name.index(name.startIndex, offsetBy: i - 1)] : " "
            if i > 0, c.isUppercase, previous.isLowercase { words.append(" ") }
            words.append(c)
        }
        return words
    }
}

// MARK: - Pin annotation view

@available(*, deprecated, message: "Set pinTintColor")
public enum MKPinAnnotationColor: UInt, @unchecked Sendable {
    case red = 0
    case green = 1
    case purple = 2
}

/// A pin with a round head on a needle, in `pinTintColor`.
@available(*, deprecated, message: "Use MKMarkerAnnotationView")
@preconcurrency @MainActor open class MKPinAnnotationView: MKAnnotationView {
    // Dynamic UIColors compare by identity. Keep each provider so pinColor can recover
    // the selection from pinTintColor without resolving it against a particular theme.
    private static let red = UIColor.systemRed
    private static let green = UIColor.systemGreen
    private static let purple = UIColor.systemPurple

    open class func redPinColor() -> UIColor { red }
    open class func greenPinColor() -> UIColor { green }
    open class func purplePinColor() -> UIColor { purple }

    open var pinTintColor: UIColor! = MKPinAnnotationView.redPinColor() { didSet { setNeedsDisplay() } }
    /// Kept: pins appear without a drop animation.
    open var animatesDrop = false

    @available(*, deprecated, message: "Set pinTintColor")
    open var pinColor: MKPinAnnotationColor {
        get {
            switch pinTintColor {
            case MKPinAnnotationView.greenPinColor(): return .green
            case MKPinAnnotationView.purplePinColor(): return .purple
            default: return .red
            }
        }
        set {
            switch newValue {
            case .red: pinTintColor = MKPinAnnotationView.redPinColor()
            case .green: pinTintColor = MKPinAnnotationView.greenPinColor()
            case .purple: pinTintColor = MKPinAnnotationView.purplePinColor()
            }
        }
    }

    override func _commonInit() {
        super._commonInit()
        bounds.size = CGSize(width: 16, height: 39)
        centerOffset = CGPoint(x: 0, y: -19.5)
    }

    open override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let w = bounds.width, h = bounds.height
        ctx.setStrokeColor(UIColor.darkGray.cgColor)
        ctx.setLineWidth(2)
        ctx.move(to: CGPoint(x: w / 2, y: w))
        ctx.addLine(to: CGPoint(x: w / 2, y: h))
        ctx.strokePath()
        ctx.setFillColor((pinTintColor ?? .systemRed).cgColor)
        ctx.fillEllipse(in: CGRect(x: 1, y: 1, width: w - 2, height: w - 2))
        ctx.setFillColor(UIColor(white: 1, alpha: 0.5).cgColor)
        ctx.fillEllipse(in: CGRect(x: w * 0.25, y: w * 0.2, width: w * 0.25, height: w * 0.25))
    }
}

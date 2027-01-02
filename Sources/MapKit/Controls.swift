// Map controls: the compass button.

import Foundation
import UIKit

/// A compass for a map. The map never rotates, so with `.adaptive` (the default) it stays hidden, as iOS's does
/// while north is up; `.visible` shows it pointing north.
@preconcurrency @MainActor open class MKCompassButton: UIView {
    open weak var mapView: MKMapView?
    open var compassVisibility: MKFeatureVisibility = .adaptive { didSet { _updateVisibility() } }

    public init(mapView: MKMapView?) {
        self.mapView = mapView
        super.init(frame: CGRect(x: 0, y: 0, width: 40, height: 40))
        backgroundColor = .clear
        _updateVisibility()
    }

    public override convenience init(frame: CGRect) {
        self.init(mapView: nil)
        self.frame = frame
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        _updateVisibility()
    }

    open override var intrinsicContentSize: CGSize { CGSize(width: 40, height: 40) }

    private func _updateVisibility() { isHidden = compassVisibility != .visible }

    open override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let b = bounds.insetBy(dx: 1, dy: 1)
        ctx.setFillColor(UIColor.systemBackground.withAlphaComponent(0.9).cgColor)
        ctx.fillEllipse(in: b)
        let c = CGPoint(x: b.midX, y: b.midY), r = b.width / 2 - 6
        let north = CGMutablePath()
        north.move(to: CGPoint(x: c.x, y: c.y - r))
        north.addLine(to: CGPoint(x: c.x + 4, y: c.y))
        north.addLine(to: CGPoint(x: c.x - 4, y: c.y))
        north.closeSubpath()
        ctx.addPath(north)
        ctx.setFillColor(UIColor.systemRed.cgColor)
        ctx.fillPath()
        let south = CGMutablePath()
        south.move(to: CGPoint(x: c.x, y: c.y + r))
        south.addLine(to: CGPoint(x: c.x + 4, y: c.y))
        south.addLine(to: CGPoint(x: c.x - 4, y: c.y))
        south.closeSubpath()
        ctx.addPath(south)
        ctx.setFillColor(UIColor.systemGray.cgColor)
        ctx.fillPath()
    }
}

// MARK: - Following a map

/// A control that redraws when its map moves or changes tracking mode.
@MainActor protocol _MKMapControl: AnyObject {
    func _mapViewChanged()
}

@MainActor final class _MKWeakControl {
    weak var control: (any _MKMapControl)?
    init(_ control: any _MKMapControl) { self.control = control }
}

// MARK: - Scale

/// A scale bar for a map: a round distance and a bar as long as that distance at the map's center.
/// With `.adaptive` visibility it shows for a moment after the map's zoom changes.
@preconcurrency @MainActor open class MKScaleView: UIView, _MKMapControl {
    public enum Alignment: Int, @unchecked Sendable {
        case leading = 0
        case center = 1
        case trailing = 2
    }

    open weak var mapView: MKMapView? {
        didSet {
            oldValue?._removeControl(self)
            mapView?._addControl(self)
            _mapViewChanged()
        }
    }
    open var scaleVisibility: MKFeatureVisibility = .adaptive { didSet { _updateVisibility() } }
    /// Where the bar and its label sit in the view.
    open var legendAlignment: Alignment = .leading { didSet { setNeedsDisplay() } }

    private let _formatter = MKDistanceFormatter()
    private var _lastScale = 0.0
    private var _pendingHide: DispatchWorkItem?

    public convenience init(mapView: MKMapView?) {
        self.init(frame: CGRect(x: 0, y: 0, width: 120, height: 24))
        self.mapView = mapView
        mapView?._addControl(self)
        _mapViewChanged()
    }

    public override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isUserInteractionEnabled = false
        _formatter.unitStyle = .abbreviated
        _updateVisibility()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        _updateVisibility()
    }

    open override func sizeThatFits(_ size: CGSize) -> CGSize { CGSize(width: 120, height: 24) }
    open override var intrinsicContentSize: CGSize { CGSize(width: 120, height: 24) }

    func _mapViewChanged() {
        let scale = mapView?._scale ?? 0
        if scale != _lastScale, _lastScale > 0, scaleVisibility == .adaptive {
            // Only the most recent zoom can hide the scale. Use the dispatch deadline alone so
            // a change to the wall clock cannot leave the scale visible indefinitely.
            _pendingHide?.cancel()
            let hide = DispatchWorkItem { [weak self] in
                MainActor.assumeIsolated {
                    self?._pendingHide = nil
                    self?._updateVisibility()
                }
            }
            _pendingHide = hide
            _scheduleHide(hide)
        }
        _lastScale = scale
        _updateVisibility()
        setNeedsDisplay()
    }

    func _scheduleHide(_ item: DispatchWorkItem) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6, execute: item)
    }

    private func _updateVisibility() {
        switch scaleVisibility {
        case .visible: isHidden = false
        case .hidden: isHidden = true
        case .adaptive: isHidden = _pendingHide == nil
        }
    }

    /// The distance the bar stands for and its length in points, for a bar at most `maxWidth` long.
    func _legend(maxWidth: CGFloat) -> (meters: CLLocationDistance, width: CGFloat)? {
        guard let mapView, mapView._scale > 0 else { return nil }
        let metersPerPoint = mapView._scale * MKMetersPerMapPointAtLatitude(mapView._center.coordinate.latitude)
        let maxMeters = metersPerPoint * Double(maxWidth)
        guard maxMeters > 0, maxMeters.isFinite else { return nil }
        let metric = _formatter._usesMetric
        // Round distances in the unit the label uses: meters, or feet (0.3048 m) and miles.
        let unit = metric ? 1.0 : (maxMeters < 1609.344 ? 0.3048 : 1609.344)
        let maxUnits = maxMeters / unit
        let magnitude = pow(10, floor(log10(maxUnits)))
        let step = [5.0, 2, 1].map { $0 * magnitude }.first { $0 <= maxUnits } ?? magnitude
        let meters = step * unit
        return (meters, CGFloat(meters / metersPerPoint))
    }

    open override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext(), let (meters, width) = _legend(maxWidth: bounds.width - 4) else { return }
        let x: CGFloat
        switch legendAlignment {
        case .leading: x = 2
        case .center: x = (bounds.width - width) / 2
        case .trailing: x = bounds.width - width - 2
        }
        let barY = bounds.height - 4
        ctx.setStrokeColor(UIColor.label.cgColor)
        ctx.setLineWidth(2)
        ctx.move(to: CGPoint(x: x, y: barY - 4))
        ctx.addLine(to: CGPoint(x: x, y: barY))
        ctx.addLine(to: CGPoint(x: x + width, y: barY))
        ctx.addLine(to: CGPoint(x: x + width, y: barY - 4))
        ctx.strokePath()
        let text = _formatter.string(fromDistance: meters) as NSString
        let attrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 11, weight: .medium), .foregroundColor: UIColor.label]
        text.draw(at: CGPoint(x: x, y: 0), withAttributes: attrs)
    }
}

// MARK: - User tracking

/// A button that steps its map through not following, following, and following with heading.
@preconcurrency @MainActor open class MKUserTrackingButton: UIView, _MKMapControl {
    open weak var mapView: MKMapView? {
        didSet {
            oldValue?._removeControl(self)
            mapView?._addControl(self)
            setNeedsDisplay()
        }
    }

    public convenience init(mapView: MKMapView?) {
        self.init(frame: CGRect(x: 0, y: 0, width: 40, height: 40))
        self.mapView = mapView
        mapView?._addControl(self)
    }

    public override init(frame: CGRect) {
        super.init(frame: frame)
        _setUp()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        _setUp()
    }

    private func _setUp() {
        backgroundColor = .clear
        isUserInteractionEnabled = true
    }

    open override var intrinsicContentSize: CGSize { CGSize(width: 40, height: 40) }
    open override func sizeThatFits(_ size: CGSize) -> CGSize { CGSize(width: 40, height: 40) }

    func _mapViewChanged() { setNeedsDisplay() }

    open override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {}

    open override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first, bounds.contains(touch.location(in: self)) else { return }
        _tapped()
    }

    func _tapped() {
        guard let mapView else { return }
        let next: MKUserTrackingMode
        switch mapView.userTrackingMode {
        case .none: next = .follow
        case .follow: next = .followWithHeading
        case .followWithHeading: next = .none
        }
        mapView.setUserTrackingMode(next, animated: true)
        setNeedsDisplay()
    }

    open override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let b = bounds.insetBy(dx: 1, dy: 1)
        ctx.setFillColor(UIColor.systemBackground.withAlphaComponent(0.9).cgColor)
        ctx.fillEllipse(in: b)
        let mode = mapView?.userTrackingMode ?? .none
        let color = tintColor ?? .systemBlue
        // A location arrow, filled while following; a heading tick above it with heading.
        let c = CGPoint(x: b.midX, y: b.midY), r = b.width * 0.28
        let arrow = CGMutablePath()
        arrow.move(to: CGPoint(x: c.x + r, y: c.y - r))
        arrow.addLine(to: CGPoint(x: c.x - r, y: c.y))
        arrow.addLine(to: CGPoint(x: c.x, y: c.y))
        arrow.addLine(to: CGPoint(x: c.x, y: c.y + r))
        arrow.closeSubpath()
        ctx.addPath(arrow)
        if mode == .none {
            ctx.setStrokeColor(color.cgColor)
            ctx.setLineWidth(1.5)
            ctx.strokePath()
        } else {
            ctx.setFillColor(color.cgColor)
            ctx.fillPath()
        }
        if mode == .followWithHeading {
            ctx.setFillColor(color.cgColor)
            ctx.fillEllipse(in: CGRect(x: c.x - 2, y: b.minY + 3, width: 4, height: 4))
        }
    }
}

/// A bar button item holding an `MKUserTrackingButton`.
@preconcurrency @MainActor open class MKUserTrackingBarButtonItem: UIBarButtonItem {
    private let _button: MKUserTrackingButton

    open var mapView: MKMapView? {
        get { _button.mapView }
        set { _button.mapView = newValue }
    }

    public init(mapView: MKMapView?) {
        _button = MKUserTrackingButton(mapView: mapView)
        super.init()
        customView = _button
    }

    public required init?(coder: NSCoder) {
        _button = MKUserTrackingButton(mapView: nil)
        super.init(coder: coder)
        customView = _button
    }
}

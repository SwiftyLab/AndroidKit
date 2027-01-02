import Foundation
import UIKit
import UIKitPlatform
import AVFoundation

/// Hears when the route picker shows the device's outputs and when the user is back. Both methods are optional.
public protocol AVRoutePickerViewDelegate: NSObjectProtocol {
    func routePickerViewWillBeginPresentingRoutes(_ routePickerView: AVRoutePickerView)
    func routePickerViewDidEndPresentingRoutes(_ routePickerView: AVRoutePickerView)
}

extension AVRoutePickerViewDelegate {
    public func routePickerViewWillBeginPresentingRoutes(_ routePickerView: AVRoutePickerView) {}
    public func routePickerViewDidEndPresentingRoutes(_ routePickerView: AVRoutePickerView) {}
}

/// A button that shows where audio plays. Tapping it opens Android's volume panel
/// (`android.settings.panel.action.VOLUME`), which lists the outputs (the speaker, headphones, Bluetooth and cast
/// devices) for the user to switch between; the delegate hears when the panel opens and when the app is active
/// again. The glyph is a speaker drawn in `tintColor`, or `activeTintColor` while the panel is up.
@preconcurrency @MainActor open class AVRoutePickerView: UIView {
    /// The panel the picker opens.
    static let outputPanel = "android.settings.panel.action.VOLUME"

    open weak var delegate: (any AVRoutePickerViewDelegate)?
    open var activeTintColor: UIColor! = .systemBlue {
        didSet { setNeedsDisplay() }
    }
    /// Kept for compatibility: Android's panel lists audio and cast devices together.
    open var prioritizesVideoDevices = false

    private var _presenting = false {
        didSet { setNeedsDisplay() }
    }
    private var _observer: NSObjectProtocol?

    public override init(frame: CGRect) {
        super.init(frame: frame)
        _setUp()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        _setUp()
    }

    private func _setUp() {
        isOpaque = false
        backgroundColor = .clear
        isAccessibilityElement = true
        accessibilityLabel = "Audio output"
        accessibilityTraits = .button
        let tap = UITapGestureRecognizer()
        tap.addTarget { [weak self] _ in self?._tapped() }
        addGestureRecognizer(tap)
    }

    /// Whether the device has the output panel to show.
    var _canPresent: Bool {
        guard let settings = SystemPlatforms.current?.system as? any SystemSettingsService else { return false }
        return settings.canOpenSystemSettings(action: Self.outputPanel)
    }

    private func _tapped() {
        guard !_presenting, let settings = SystemPlatforms.current?.system as? any SystemSettingsService,
              settings.canOpenSystemSettings(action: Self.outputPanel) else { return }
        delegate?.routePickerViewWillBeginPresentingRoutes(self)
        guard settings.openSystemSettings(action: Self.outputPanel) else {
            delegate?.routePickerViewDidEndPresentingRoutes(self)
            return
        }
        _presenting = true
        _observer = NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?._didReturn() }
        }
    }

    private func _didReturn() {
        guard _presenting else { return }
        if let observer = _observer { NotificationCenter.default.removeObserver(observer) }
        _observer = nil
        _presenting = false
        delegate?.routePickerViewDidEndPresentingRoutes(self)
    }

    open override var intrinsicContentSize: CGSize { CGSize(width: 30, height: 30) }

    /// A speaker with two sound waves, fitted to the bounds.
    open override func draw(_ rect: CGRect) {
        let side = min(bounds.width, bounds.height)
        guard side > 0 else { return }
        let origin = CGPoint(x: bounds.midX - side / 2, y: bounds.midY - side / 2)
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: origin.x + x * side, y: origin.y + y * side) }
        (_presenting ? activeTintColor ?? tintColor : tintColor)?.setFill()
        (_presenting ? activeTintColor ?? tintColor : tintColor)?.setStroke()
        let speaker = UIBezierPath()
        speaker.move(to: p(0.12, 0.38))
        speaker.addLine(to: p(0.3, 0.38))
        speaker.addLine(to: p(0.52, 0.18))
        speaker.addLine(to: p(0.52, 0.82))
        speaker.addLine(to: p(0.3, 0.62))
        speaker.addLine(to: p(0.12, 0.62))
        speaker.close()
        speaker.fill()
        for (radius, width) in [(0.16, 0.07), (0.3, 0.07)] as [(CGFloat, CGFloat)] {
            let wave = UIBezierPath(arcCenter: p(0.56, 0.5), radius: radius * side, startAngle: -.pi / 3.2, endAngle: .pi / 3.2, clockwise: true)
            wave.lineWidth = width * side
            wave.lineCapStyle = .round
            wave.stroke()
        }
    }
}

// MARK: Player item metadata

private final class _ExternalMetadata: @unchecked Sendable {
    private struct Entry {
        weak var item: AVPlayerItem?
        var metadata: [AVMetadataItem]
    }

    static let shared = _ExternalMetadata()
    private let lock = NSLock()
    private var entries: [ObjectIdentifier: Entry] = [:]

    func metadata(for item: AVPlayerItem) -> [AVMetadataItem] {
        lock.withLock {
            guard let entry = entries[ObjectIdentifier(item)], entry.item === item else { return [] }
            return entry.metadata
        }
    }

    func set(_ metadata: [AVMetadataItem], for item: AVPlayerItem) {
        lock.withLock {
            entries = entries.filter { $0.value.item != nil }
            entries[ObjectIdentifier(item)] = metadata.isEmpty ? nil : Entry(item: item, metadata: metadata)
        }
    }
}

extension AVPlayerItem {
    /// Metadata the app supplies for the item (its title and artwork, say), kept with it. The player's simple
    /// controls don't show it.
    public var externalMetadata: [AVMetadataItem] {
        get { _ExternalMetadata.shared.metadata(for: self) }
        set { _ExternalMetadata.shared.set(newValue, for: self) }
    }
}

extension AVPlayerViewController {
    /// The characteristics a custom media selection scheme can be offered for: none, as the controller shows no
    /// media selection menu.
    public class var mediaCharacteristicsForSupportedCustomMediaSelectionSchemes: [AVMediaCharacteristic] { [] }
}

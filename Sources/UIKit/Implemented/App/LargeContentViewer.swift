import Foundation
import CoreGraphics
import QuartzCore
import UIKitFoundationShims
import FoundationNetworking
import CoreImage
import CoreData
import CoreLocation
import CoreText
import LinkPresentation
import UniformTypeIdentifiers
import UserNotifications
import Symbols
import DeveloperToolsSupport

// The large content viewer: at accessibility text sizes, touching and holding a small control (a bar button,
// a tab) shows an enlarged copy of its image and title in the middle of the screen. Sliding moves between
// items; lifting the finger over one activates it.

extension UIView {
    func _largeContent<T>(_ key: String) -> T? { _axStorage?.values["largeContent." + key] as? T }

    func _setLargeContent(_ key: String, _ value: Any?) {
        let storage = _axStorage ?? _AccessibilityStorage()
        _axStorage = storage
        storage.values["largeContent." + key] = value
    }

    /// A button's title; else the accessibility label of a view that shows the viewer.
    var _largeContentDefaultTitle: String? {
        if let button = self as? UIButton, let title = button.currentTitle, !title.isEmpty { return title }
        if let label = self as? UILabel { return label.text }
        return showsLargeContentViewer ? accessibilityLabel : nil
    }

    /// A button's image, or an image view's.
    var _largeContentDefaultImage: UIImage? {
        if let button = self as? UIButton { return button.currentImage }
        if let imageView = self as? UIImageView { return imageView.image }
        return nil
    }
}

@preconcurrency @MainActor open class UILargeContentViewerInteraction: NSObject, UIInteraction {
    nonisolated public static let enabledStatusDidChangeNotification: NSNotification.Name = NSNotification.Name(rawValue: "UILargeContentViewerInteractionEnabledStatusDidChangeNotification")

    /// Whether the viewer shows: only at accessibility text sizes, as on iOS.
    open class var isEnabled: Bool { _AccessibilityState.contentSizeCategory.isAccessibilityCategory }

    private weak var _delegate: (any UILargeContentViewerInteractionDelegate)?
    private weak var _view: UIView?
    private var recognizer: UILongPressGestureRecognizer!
    private var hud: _LargeContentHUD?
    private weak var currentItem: (any UILargeContentViewerItem)?

    public init(delegate: (any UILargeContentViewerInteractionDelegate)?) {
        _delegate = delegate
        super.init()
        recognizer = UILongPressGestureRecognizer { [weak self] r in self?.handle(r as! UILongPressGestureRecognizer) }
        recognizer.minimumPressDuration = 0.3
        recognizer.allowableMovement = .greatestFiniteMagnitude
        recognizer.cancelsTouchesInView = true
        recognizer.delegate = _LargeContentRecognizerGate.shared
    }

    public override convenience init() { self.init(delegate: nil) }

    open var delegate: (any UILargeContentViewerInteractionDelegate)? { _delegate }
    open var view: UIView? { _view }
    /// The long press that shows the viewer, for `require(toFail:)` and friends.
    open var gestureRecognizerForExclusionRelationship: UIGestureRecognizer { recognizer }

    open func willMove(to view: UIView?) {
        _view?.removeGestureRecognizer(recognizer)
    }

    open func didMove(to view: UIView?) {
        _view = view
        view?.addGestureRecognizer(recognizer)
    }

    /// The item under a point in the view: the delegate's, else the deepest visible view that shows the
    /// large content viewer.
    func _item(at point: CGPoint) -> (any UILargeContentViewerItem)? {
        if let delegate = _delegate, let item = delegate.largeContentViewerInteraction(self, itemAt: point) { return item }
        guard let view = _view else { return nil }
        func deepest(_ v: UIView, _ p: CGPoint) -> UIView? {
            guard !v.isHidden, v.alpha >= 0.01, v.bounds.contains(p) else { return nil }
            for sub in v.subviews.reversed() {
                if let found = deepest(sub, sub.convert(p, from: v)) { return found }
            }
            return v.showsLargeContentViewer ? v : nil
        }
        return deepest(view, point)
    }

    private func handle(_ r: UILongPressGestureRecognizer) {
        guard let view = _view else { return }
        let point = r.location(in: view)
        switch r.state {
        case .began, .changed:
            let item = _item(at: point)
            if item !== currentItem || hud == nil { show(item) }
        case .ended:
            let item = _item(at: point)
            hideHUD()
            if let delegate = _delegate {
                delegate.largeContentViewerInteraction(self, didEndOn: item, at: point)
            } else if let control = item as? UIControl, control.isEnabled {
                // Lifting the finger over a control activates it, as letting go of a tap does.
                control.sendActions(for: .touchUpInside)
                control.sendActions(for: .primaryActionTriggered)
            }
        default:
            hideHUD()
        }
    }

    private func show(_ item: (any UILargeContentViewerItem)?) {
        currentItem = item
        guard let item, let view = _view else { hideHUD(); return }
        let host: UIView? = (_delegate.flatMap { d in _OptionalRequirement.probe { d.viewController(for: self) } })?.view ?? view.window
        guard let host else { return }
        let hud = self.hud ?? _LargeContentHUD()
        if hud.superview !== host { host.addSubview(hud) }
        hud.show(item, in: host.bounds)
        self.hud = hud
    }

    private func hideHUD() {
        currentItem = nil
        hud?.removeFromSuperview()
        hud = nil
    }

    // MARK: @generated stubs begin UILargeContentViewerInteraction
    // MARK: @generated stubs end
}

/// Lets the viewer's long press begin only at accessibility text sizes, over an item.
@MainActor final class _LargeContentRecognizerGate: NSObject, UIGestureRecognizerDelegate {
    static let shared = _LargeContentRecognizerGate()

    /// Whether the viewer is on as the finger lands (at accessibility text sizes).
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        UILargeContentViewerInteraction.isEnabled
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let view = gestureRecognizer.view else { return false }
        let interaction = view.interactions.lazy.compactMap { $0 as? UILargeContentViewerInteraction }
            .first { $0.gestureRecognizerForExclusionRelationship === gestureRecognizer }
        return interaction?._item(at: gestureRecognizer.location(in: view)) != nil
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
}

/// The enlarged item in the middle of the screen: its image above its title, on a rounded panel.
final class _LargeContentHUD: UIView {
    private let imageView = UIImageView()
    private let titleLabel = UILabel()

    init() {
        super.init(frame: .zero)
        backgroundColor = UIColor.secondarySystemBackground.withAlphaComponent(0.97)
        layer.cornerRadius = 20
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.25
        layer.shadowRadius = 16
        layer.shadowOffset = CGSize(width: 0, height: 4)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        imageView.contentMode = .scaleAspectFit
        imageView.tintColor = .label
        titleLabel.font = UIFont.systemFont(ofSize: 28, weight: .semibold)
        titleLabel.textColor = .label
        titleLabel.textAlignment = .center
        titleLabel.numberOfLines = 2
        titleLabel.adjustsFontSizeToFitWidth = true
        titleLabel.minimumScaleFactor = 0.6
        addSubview(imageView)
        addSubview(titleLabel)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// The panel's side: two fifths of the screen's shorter side, at least 180 points.
    static func side(in bounds: CGRect) -> CGFloat { max(180, min(bounds.width, bounds.height) * 0.4) }

    func show(_ item: any UILargeContentViewerItem, in bounds: CGRect) {
        let side = Self.side(in: bounds)
        frame = CGRect(x: bounds.midX - side / 2, y: bounds.midY - side / 2, width: side, height: side)
        let image = item.largeContentImage
        let title = item.largeContentTitle
        imageView.image = image
        imageView.isHidden = image == nil
        titleLabel.text = title
        titleLabel.isHidden = (title ?? "").isEmpty
        let padding: CGFloat = 16
        let titleHeight: CGFloat = titleLabel.isHidden ? 0 : (image == nil ? side - padding * 2 : 72)
        var imageBox = CGRect(x: padding, y: padding, width: side - padding * 2, height: side - padding * 2 - titleHeight)
        imageBox = imageBox.inset(by: item.largeContentImageInsets)
        if let image, !item.scalesLargeContentImage, !image.isSymbolImage {
            // Shown at its own size, unless that doesn't fit; symbols grow, as on iOS.
            let scale = min(1, imageBox.width / max(image.size.width, 1), imageBox.height / max(image.size.height, 1))
            let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
            imageBox = CGRect(x: imageBox.midX - size.width / 2, y: imageBox.midY - size.height / 2, width: size.width, height: size.height)
        }
        if image?.isSymbolImage == true, titleHeight > 0 {
            // A symbol fills about half the panel's height above the title.
            imageBox = imageBox.insetBy(dx: 0, dy: max(0, (imageBox.height - side * 0.4) / 2))
        }
        imageView.frame = imageBox
        titleLabel.frame = CGRect(x: padding, y: side - padding - titleHeight, width: side - padding * 2, height: titleHeight)
    }
}

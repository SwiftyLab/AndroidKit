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

/// The floating card a compact date picker opens, as iOS shows it in a popover: it covers the window, puts
/// the content in a rounded card with a shadow next to the control that opened it, and goes away on a tap
/// outside the card (or the screen reader's escape).
final class _PickerPopover: UIView {
    let card = UIView()
    let content: UIView
    let contentSize: CGSize
    private weak var _source: UIView?
    private let _onDismiss: () -> Void
    private(set) var isDismissed = false

    /// The popovers showing now, for tests and so a second one replaces the first.
    nonisolated(unsafe) static var current: _PickerPopover?

    @discardableResult
    static func present(_ content: UIView, size: CGSize, from source: UIView, onDismiss: @escaping () -> Void) -> _PickerPopover? {
        current?.dismiss(animated: false)
        guard let window = source.window else { return nil }
        let popover = _PickerPopover(content: content, size: size, source: source, onDismiss: onDismiss)
        popover.frame = window.bounds
        popover.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        window.addSubview(popover)
        popover.layoutIfNeeded()
        current = popover
        popover.card.alpha = 0
        popover.card.transform = CGAffineTransform(scaleX: 0.9, y: 0.9)
        UIView.animate(withDuration: 0.2, delay: 0, options: [.curveEaseOut], animations: {
            popover.card.alpha = 1
            popover.card.transform = .identity
        })
        UIAccessibility.post(notification: .screenChanged, argument: content)
        return popover
    }

    private init(content: UIView, size: CGSize, source: UIView, onDismiss: @escaping () -> Void) {
        self.content = content
        self.contentSize = size
        _source = source
        _onDismiss = onDismiss
        super.init(frame: .zero)
        isOpaque = false
        backgroundColor = UIColor(white: 0, alpha: 0.08)
        accessibilityViewIsModal = true
        card.backgroundColor = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0.17, alpha: 1) : .systemBackground }
        card.layer.cornerRadius = 13
        card.layer.shadowColor = UIColor.black.cgColor
        card.layer.shadowOpacity = 0.18
        card.layer.shadowRadius = 24
        card.layer.shadowOffset = CGSize(width: 0, height: 8)
        content.frame = CGRect(origin: .zero, size: size)
        card.addSubview(content)
        addSubview(card)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        let margin: CGFloat = 8
        let safe = bounds.inset(by: safeAreaInsets)
        var size = contentSize
        size.width = min(size.width, safe.width - margin * 2)
        size.height = min(size.height, safe.height - margin * 2)
        var origin = CGPoint(x: safe.midX - size.width / 2, y: safe.midY - size.height / 2)
        if let source = _source, source.window === window {
            let anchor = source.convert(source.bounds, to: self)
            origin.x = min(max(anchor.midX - size.width / 2, safe.minX + margin), safe.maxX - margin - size.width)
            if anchor.maxY + margin + size.height <= safe.maxY - margin {
                origin.y = anchor.maxY + margin
            } else if anchor.minY - margin - size.height >= safe.minY + margin {
                origin.y = anchor.minY - margin - size.height
            }
        }
        let t = card.transform
        card.transform = .identity
        card.frame = CGRect(origin: CGPoint(x: origin.x.rounded(), y: origin.y.rounded()), size: size)
        card.transform = t
        content.frame = card.bounds
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        if !card.frame.contains(touch.location(in: self)) { dismiss(animated: true) }
    }

    override func accessibilityPerformEscape() -> Bool {
        dismiss(animated: true)
        return true
    }

    func dismiss(animated: Bool) {
        guard !isDismissed else { return }
        isDismissed = true
        if Self.current === self { Self.current = nil }
        _onDismiss()
        if animated, window != nil {
            UIView.animate(withDuration: 0.15, animations: { self.alpha = 0 }, completion: { _ in self.removeFromSuperview() })
        } else {
            removeFromSuperview()
        }
        UIAccessibility.post(notification: .screenChanged, argument: _source)
    }
}

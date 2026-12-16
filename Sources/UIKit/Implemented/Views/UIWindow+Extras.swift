import Foundation
import CoreGraphics
import QuartzCore
import UIKitFoundationShims

// UIWindow's aspect-fit layout guide.

/// `UIWindow.safeAreaAspectFitLayoutGuide`: the largest rect of `aspectRatio` (width / height) centered in the
/// safe area, or the whole safe area while the ratio is 0.
@MainActor final class _AspectFitLayoutGuide: UILayoutGuide, UILayoutGuideAspectFitting {
    private var ratioConstraint: NSLayoutConstraint?
    private weak var host: UIView?

    var aspectRatio: CGFloat = 0 {
        didSet { if oldValue != aspectRatio { updateRatio() } }
    }

    func _install(in view: UIView) {
        host = view
        identifier = "UIWindowSafeAreaAspectFitLayoutGuide"
        view.addLayoutGuide(self)
        let safe = view.safeAreaLayoutGuide
        let fillWidth = widthAnchor.constraint(equalTo: safe.widthAnchor)
        fillWidth.priority = .defaultHigh
        let fillHeight = heightAnchor.constraint(equalTo: safe.heightAnchor)
        fillHeight.priority = .defaultHigh
        NSLayoutConstraint.activate([
            centerXAnchor.constraint(equalTo: safe.centerXAnchor),
            centerYAnchor.constraint(equalTo: safe.centerYAnchor),
            widthAnchor.constraint(lessThanOrEqualTo: safe.widthAnchor),
            heightAnchor.constraint(lessThanOrEqualTo: safe.heightAnchor),
            fillWidth, fillHeight,
        ])
        updateRatio()
    }

    private func updateRatio() {
        ratioConstraint?.isActive = false
        ratioConstraint = nil
        guard aspectRatio > 0, aspectRatio.isFinite else { return }
        let c = widthAnchor.constraint(equalTo: heightAnchor, multiplier: aspectRatio)
        c.priority = .required
        c.isActive = true
        ratioConstraint = c
        host?.setNeedsLayout()
    }
}

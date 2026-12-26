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

/// The part of a view the soft keyboard covers: a guide along the view's bottom whose top follows the
/// keyboard's top. While the keyboard is hidden it covers the bottom safe area (`usesBottomSafeArea`), so
/// content pinned above it stays clear of the home indicator. Its constants come from the keyboard height
/// the platform reports (see `_KeyboardFrames`); layout jumps rather than animating with the keyboard.
@preconcurrency @MainActor open class UIKeyboardLayoutGuide: UITrackingLayoutGuide {
    open var followsUndockedKeyboard = false
    /// Stored only: Android's keyboard can't be dismissed by dragging.
    open var keyboardDismissPadding: CGFloat = 0
    open var usesBottomSafeArea = true {
        didSet { if usesBottomSafeArea != oldValue { _owningView?._keyboardDidChange() } }
    }

    // MARK: @generated stubs begin UIKeyboardLayoutGuide
    // MARK: @generated stubs end
}

extension UIView {
    /// The keyboard moved: the keyboard guide's constraints change.
    func _keyboardDidChange() {
        _alInsetsDidChange(force: true)
        setNeedsLayout()
    }
}

extension _KeyboardFrames {
    /// Views with a keyboard layout guide, weakly.
    private static var trackedViews: [WeakView] = []

    private struct WeakView { weak var view: UIView? }

    static func track(_ view: UIView) {
        trackedViews.removeAll { $0.view == nil }
        trackedViews.append(WeakView(view: view))
    }

    /// Tells the views with keyboard guides that the keyboard moved.
    static func keyboardGuidesNeedUpdate() {
        trackedViews.removeAll { $0.view == nil }
        for entry in trackedViews { entry.view?._keyboardDidChange() }
    }

    /// The keyboard's frame in screen coordinates, or nil while it's hidden.
    static var frame: CGRect? {
        guard height > 0 else { return nil }
        let screen = UIScreen.main.bounds
        return CGRect(x: screen.minX, y: screen.maxY - height, width: screen.width, height: height)
    }

    /// How much of `view`'s bottom the keyboard covers, or, while it's hidden, the view's bottom safe area
    /// when its keyboard guide uses it.
    static func coveredHeight(of view: UIView) -> CGFloat {
        let usesSafeArea = view._alStorage?.keyboardGuide?.usesBottomSafeArea ?? true
        let safeBottom = usesSafeArea ? view.safeAreaInsets.bottom : 0
        guard let keyboard = frame, view.window != nil else { return safeBottom }
        let mine = view.convert(view.bounds, to: nil)
        return max(safeBottom, min(view.bounds.height, max(0, mine.maxY - keyboard.minY)))
    }
}

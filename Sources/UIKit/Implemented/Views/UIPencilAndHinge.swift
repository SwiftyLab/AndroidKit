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

// Apple Pencil's tap and squeeze, and foldable hinges. Android styluses have no double-tap or squeeze
// sensor UIKit can read, and Android reports a hinge only to Jetpack WindowManager, so these behave as on an
// iOS device without them: the interactions keep their settings and never fire. Stylus touches still arrive
// as `UITouch.TouchType.pencil` with force, altitude and azimuth.

@preconcurrency @MainActor open class UIPencilInteraction: NSObject, UIInteraction {
    open weak var delegate: (any UIPencilInteractionDelegate)?
    open var isEnabled = true
    private weak var _view: UIView?

    public override init() { super.init() }
    public init(delegate: any UIPencilInteractionDelegate) {
        self.delegate = delegate
        super.init()
    }

    /// No pencil is paired, so the user has chosen nothing: `.ignore`.
    open class var preferredTapAction: UIPencilPreferredAction { .ignore }
    open class var preferredSqueezeAction: UIPencilPreferredAction { .ignore }
    open class var prefersHoverToolPreview: Bool { false }
    /// False: fingers draw too, as on a device that has never paired a pencil.
    open class var prefersPencilOnlyDrawing: Bool { false }

    open var view: UIView? { _view }
    open func willMove(to view: UIView?) {}
    open func didMove(to view: UIView?) { _view = view }

    // MARK: @generated stubs begin UIPencilInteraction
    // MARK: @generated stubs end
}

extension UIPencilInteraction {
    /// A squeeze; never delivered here.
    @preconcurrency @MainActor open class Squeeze: NSObject {
        open var hoverPose: UIPencilHoverPose? { nil }
        open var phase: UIPencilInteraction.Phase { .ended }
        open var timestamp: TimeInterval { 0 }
    }

    /// A double tap; never delivered here.
    @preconcurrency @MainActor open class Tap: NSObject {
        open var hoverPose: UIPencilHoverPose? { nil }
        open var timestamp: TimeInterval { 0 }
    }
}

/// Where a hovering pencil was when tapped or squeezed; never made here. A pose reads as a pen upright at
/// the origin.
@preconcurrency @MainActor open class UIPencilHoverPose: NSObject {
    open var altitudeAngle: CGFloat { .pi / 2 }
    open var azimuthAngle: CGFloat { 0 }
    open var azimuthUnitVector: CGVector { CGVector(dx: 1, dy: 0) }
    open var location: CGPoint { .zero }
    open var rollAngle: CGFloat { 0 }
    open var zOffset: CGFloat { 0 }
}

/// A foldable's hinge; none is reported here (`status` `.unknown`).
@preconcurrency @MainActor open class UIHinge: NSObject {
    open var angle: CGFloat { 0 }
    open var status: UIHinge.Status { .unknown }
}

/// Reports hinge changes; with no hinge reported on Android, its handler never runs.
@preconcurrency @MainActor open class UIHingeInteraction: NSObject, UIInteraction {
    let _updateHandler: ((UIHingeInteraction, UIHingeInteraction.Update) -> Void)?
    open var isEnabled = true
    private weak var _view: UIView?

    public init(updateHandler: @escaping (UIHingeInteraction, UIHingeInteraction.Update) -> Void) {
        _updateHandler = updateHandler
        super.init()
    }

    public override init() {
        _updateHandler = nil
        super.init()
    }

    open var view: UIView? { _view }
    open func willMove(to view: UIView?) {}
    open func didMove(to view: UIView?) { _view = view }

    // MARK: @generated stubs begin UIHingeInteraction
    // MARK: @generated stubs end
}

extension UIHingeInteraction {
    @preconcurrency @MainActor open class Update: NSObject {
        open var hinge: UIHinge? { nil }
    }
}

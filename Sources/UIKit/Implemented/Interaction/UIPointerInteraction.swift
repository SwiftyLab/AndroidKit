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

/// Pointer effects (iPadOS's hover highlight and pointer shapes). Android draws its own mouse pointer and
/// has no such effects, so this interaction keeps its delegate and settings and does nothing.
@preconcurrency @MainActor open class UIPointerInteraction: NSObject, UIInteraction {
    private weak var _delegate: (any UIPointerInteractionDelegate)?
    private weak var _view: UIView?

    public override init() { super.init() }

    public init(delegate: (any UIPointerInteractionDelegate)?) {
        _delegate = delegate
        super.init()
    }

    open var delegate: (any UIPointerInteractionDelegate)? { _delegate }
    open var isEnabled = true
    open var view: UIView? { _view }
    open func invalidate() {}
    open func willMove(to view: UIView?) {}
    open func didMove(to view: UIView?) { _view = view }

    // MARK: @generated stubs begin UIPointerInteraction
    // MARK: @generated stubs end
}

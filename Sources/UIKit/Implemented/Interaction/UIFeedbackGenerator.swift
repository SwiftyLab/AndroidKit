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
import UIKitPlatform

/// Plays haptics through the platform (`HapticsProviding`, see UIKitPlatform/Haptics.swift).
@MainActor enum _Haptics {
    /// Set by tests to record effects; otherwise the platform's service.
    static var override: (any HapticsService)?
    static var service: (any HapticsService)? { override ?? (Platforms.current as? any HapticsProviding)?.haptics }

    static func perform(_ feedback: HapticFeedback) { service?.perform(feedback) }
}

/// The base of the feedback generators. As an interaction it can be attached to a view; `prepare()` has
/// nothing to warm up on Android.
@preconcurrency @MainActor open class UIFeedbackGenerator: NSObject, UIInteraction {
    private weak var _view: UIView?

    public override init() { super.init() }

    public convenience init(view: UIView) {
        self.init()
        view.addInteraction(self)
    }

    open func prepare() {}

    open var view: UIView? { _view }
    open func willMove(to view: UIView?) {}
    open func didMove(to view: UIView?) { _view = view }

    // MARK: @generated stubs begin UIFeedbackGenerator
    // MARK: @generated stubs end
}

@preconcurrency @MainActor open class UIImpactFeedbackGenerator: UIFeedbackGenerator {
    private var style: UIImpactFeedbackGenerator.FeedbackStyle = .medium

    public override init() { super.init() }

    public init(style: UIImpactFeedbackGenerator.FeedbackStyle) {
        self.style = style
        super.init()
    }

    public convenience init(style: UIImpactFeedbackGenerator.FeedbackStyle, view: UIView) {
        self.init(style: style)
        view.addInteraction(self)
    }

    open func impactOccurred() { impactOccurred(intensity: 1) }
    open func impactOccurred(at location: CGPoint) { impactOccurred(intensity: 1) }
    open func impactOccurred(intensity: CGFloat, at location: CGPoint) { impactOccurred(intensity: intensity) }

    open func impactOccurred(intensity: CGFloat) {
        _Haptics.perform(.impact(style: style.rawValue, intensity: Float(max(0, min(1, intensity)))))
    }

    // MARK: @generated stubs begin UIImpactFeedbackGenerator
    // MARK: @generated stubs end
}

@preconcurrency @MainActor open class UISelectionFeedbackGenerator: UIFeedbackGenerator {
    open func selectionChanged() { _Haptics.perform(.selection) }
    open func selectionChanged(at location: CGPoint) { selectionChanged() }

    // MARK: @generated stubs begin UISelectionFeedbackGenerator
    // MARK: @generated stubs end
}

@preconcurrency @MainActor open class UINotificationFeedbackGenerator: UIFeedbackGenerator {
    open func notificationOccurred(_ notificationType: UINotificationFeedbackGenerator.FeedbackType) {
        _Haptics.perform(.notification(type: notificationType.rawValue))
    }

    open func notificationOccurred(_ notificationType: UINotificationFeedbackGenerator.FeedbackType, at location: CGPoint) {
        notificationOccurred(notificationType)
    }

    // MARK: @generated stubs begin UINotificationFeedbackGenerator
    // MARK: @generated stubs end
}

/// Drawing feedback: a snap to a guide plays a selection tick, a finished stroke a light impact.
@preconcurrency @MainActor open class UICanvasFeedbackGenerator: UIFeedbackGenerator {
    open func alignmentOccurred(at location: CGPoint) { _Haptics.perform(.selection) }
    open func pathCompleted(at location: CGPoint) { _Haptics.perform(.impact(style: 0, intensity: 1)) }

    // MARK: @generated stubs begin UICanvasFeedbackGenerator
    // MARK: @generated stubs end
}

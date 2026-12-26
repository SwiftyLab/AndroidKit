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

/// A pan that starts at one of the window's `edges` and moves away from it, as iOS's interactive pop does
/// from the leading edge. It starts within 20 points of the top or bottom, and within 44 of the left or right,
/// since Android's gesture navigation takes the outer edge on those sides for its back gesture (the same
/// zone as the navigation controller's edge swipe).
@preconcurrency @MainActor open class UIScreenEdgePanGestureRecognizer: UIPanGestureRecognizer {
    open var edges: UIRectEdge = []

    /// How close to the top or bottom edge the touch must come down, in points.
    static let edgeWidth: CGFloat = 20
    /// How close to the left or right edge the touch must come down, in points.
    static let sideEdgeWidth: CGFloat = 44
    /// The edge the current touch started at.
    private var startEdge: UIRectEdge = []

    open override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        if state == .possible, _touches.count == touches.count {
            startEdge = []
            if let touch = touches.first, let window = touch.window {
                let p = touch._location, b = window.bounds
                if edges.contains(.left), p.x - b.minX <= Self.sideEdgeWidth { startEdge.insert(.left) }
                if edges.contains(.right), b.maxX - p.x <= Self.sideEdgeWidth { startEdge.insert(.right) }
                if edges.contains(.top), p.y - b.minY <= Self.edgeWidth { startEdge.insert(.top) }
                if edges.contains(.bottom), b.maxY - p.y <= Self.edgeWidth { startEdge.insert(.bottom) }
            }
            if startEdge.isEmpty {
                state = .failed
                return
            }
        }
        super.touchesBegan(touches, with: event)
    }

    /// The pan begins only when it heads away from its edge, more than along it.
    override func _canBegin(translation t: CGPoint) -> Bool {
        if startEdge.contains(.left), t.x > 0, abs(t.x) >= abs(t.y) { return true }
        if startEdge.contains(.right), t.x < 0, abs(t.x) >= abs(t.y) { return true }
        if startEdge.contains(.top), t.y > 0, abs(t.y) >= abs(t.x) { return true }
        if startEdge.contains(.bottom), t.y < 0, abs(t.y) >= abs(t.x) { return true }
        return false
    }

    open override func reset() {
        super.reset()
        startEdge = []
    }

    // MARK: @generated stubs begin UIScreenEdgePanGestureRecognizer
    // MARK: @generated stubs end
}

import Foundation
import Observation
import Testing
import UIKitPlatform
import DeveloperToolsSupport
import Symbols
import Rasterizer
@testable import UIKit

@MainActor private final class ShakeResponder: UIView {
    var events: [String] = []
    override var canBecomeFirstResponder: Bool { true }
    override func motionBegan(_ motion: UIEvent.EventSubtype, with event: UIEvent?) { events.append("began \(motion == .motionShake)") }
    override func motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) { events.append("ended \(event?.type == .motion)") }
    override func motionCancelled(_ motion: UIEvent.EventSubtype, with event: UIEvent?) { events.append("cancelled") }
    override func remoteControlReceived(with event: UIEvent?) { events.append("remote \(event?.subtype.rawValue ?? -1)") }
}

@MainActor private final class InvalidatingView: UIView {
    @Invalidating(.layout) var spacing: CGFloat = 0
    @Invalidating(.display, .layout) var tint: Int = 0
    var updates = 0
    var seen = 0
    var model: CounterModel?
    override func updateProperties() {
        updates += 1
        seen = model?.count ?? -1
    }
}

@Observable @MainActor final class CounterModel {
    var count = 0
}

@MainActor private final class TipDelegate: NSObject, UIToolTipInteractionDelegate {
    func toolTipInteraction(_ interaction: UIToolTipInteraction, configurationAt point: CGPoint) -> UIToolTipConfiguration? {
        UIToolTipConfiguration(toolTip: "At \(Int(point.x))")
    }
}

@MainActor private final class PointerDelegate: NSObject, UIPointerInteractionDelegate {
    var entered = 0
    func pointerInteraction(_ interaction: UIPointerInteraction, styleFor region: UIPointerRegion) -> UIPointerStyle? {
        UIPointerStyle(shape: .verticalBeam(length: 20))
    }
    func pointerInteraction(_ interaction: UIPointerInteraction, willEnter region: UIPointerRegion, animator: any UIPointerInteractionAnimating) {
        entered += 1
    }
}

private final class RecordingIcons: PointerIconService {
    var icons: [PointerIcon] = []
    func setPointerIcon(_ icon: PointerIcon) -> Bool { icons.append(icon); return true }
}

private final class UndoTarget: @unchecked Sendable {
    var value = 0
}

extension SharedStateTests {
@MainActor @Suite(.serialized) struct CoreViewsTests {
    let platform = HeadlessPlatform()

    init() {
        Platforms.current = platform
        _HoverRouter.shared._reset()
        _Accelerometer.override = nil
        _Accelerometer._reset()
    }

    private func window(_ size: CGSize = CGSize(width: 400, height: 800)) -> UIWindow {
        let w = UIWindow(frame: CGRect(origin: .zero, size: size))
        w.isHidden = false
        return w
    }

    private func pixel(_ image: CGImage, _ x: Int, _ y: Int) -> (Int, Int, Int, Int) {
        let i = (y * image.bitmap.width + x) * 4
        let p = image.bitmap.pixels
        return (Int(p[i]), Int(p[i + 1]), Int(p[i + 2]), Int(p[i + 3]))
    }

    // MARK: Snapshots

    @Test func snapshotDrawsTheViewHierarchy() throws {
        let w = window()
        let view = UIView(frame: CGRect(x: 10, y: 10, width: 40, height: 20))
        view.backgroundColor = .red
        let child = UIView(frame: CGRect(x: 20, y: 0, width: 20, height: 20))
        child.backgroundColor = .blue
        view.addSubview(child)
        w.addSubview(view)
        let snapshot = try #require(view.snapshotView(afterScreenUpdates: true))
        #expect(snapshot.bounds.size == view.bounds.size)
        let image = try #require(snapshot.layer.contents as! CGImage?)
        let scale = snapshot.layer.contentsScale
        #expect(image.width == Int((40 * scale).rounded(.up)))
        #expect(pixel(image, 2, 2).0 > 200 && pixel(image, 2, 2).2 < 50)
        let x = Int(30 * scale)
        #expect(pixel(image, x, 5).2 > 200 && pixel(image, x, 5).0 < 50)
    }

    @Test func drawHierarchyRendersIntoTheCurrentContext() {
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 10, height: 10))
        view.backgroundColor = .green
        var drew = false
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 10, height: 10), format: format).image { _ in
            drew = view.drawHierarchy(in: CGRect(x: 0, y: 0, width: 10, height: 10), afterScreenUpdates: true)
        }
        #expect(drew)
        let cg = image.cgImage!
        #expect(pixel(cg, 5, 5).1 > 200 && pixel(cg, 5, 5).0 < 50)
        // No context: nothing drawn.
        #expect(!view.drawHierarchy(in: view.bounds, afterScreenUpdates: false))
    }

    @Test func resizableSnapshotIsAnImageViewOfTheRect() throws {
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 50, height: 50))
        view.backgroundColor = .red
        let snap = try #require(view.resizableSnapshotView(from: CGRect(x: 10, y: 10, width: 20, height: 30), afterScreenUpdates: false, withCapInsets: .zero))
        #expect(snap.bounds.size == CGSize(width: 20, height: 30))
        #expect((snap as? UIImageView)?.image?.capInsets == .zero)
    }

    // MARK: Corners and shapes

    @Test func cornerConfigurationSetsTheLayersCorners() {
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 100, height: 40))
        view.cornerConfiguration = .corners(radius: 12)
        #expect(view.layer.cornerRadius == 12)
        #expect(view.effectiveRadius(corner: .topLeft) == 12)
        view.cornerConfiguration = .capsule()
        view.layoutIfNeeded()
        #expect(view.layer.cornerRadius == 20)
        view.cornerConfiguration = .corners(topLeftRadius: 4, topRightRadius: 8, bottomLeftRadius: nil, bottomRightRadius: nil)
        #expect(view.layer._cornerRadii == SIMD4<Float>(4, 8, 0, 0))
        #expect(view.effectiveRadius(corner: .topRight) == 8)
        #expect(view.effectiveRadius(corner: .bottomLeft) == 0)
    }

    @Test func concentricCornersFollowTheContainer() {
        let container = UIView(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
        container.cornerConfiguration = .corners(radius: 30)
        let inner = UIView(frame: CGRect(x: 10, y: 10, width: 100, height: 100))
        container.addSubview(inner)
        inner.cornerConfiguration = .corners(radius: .containerConcentric())
        inner.layoutIfNeeded()
        #expect(inner.effectiveRadius(corner: .topLeft) == 20)
        // Corners away from the container's get the minimum.
        inner.cornerConfiguration = .corners(radius: .containerConcentric(minimum: 6))
        #expect(inner.effectiveRadius(corner: .bottomRight) >= 6)
    }

    @Test func shapesResolveInARect() {
        let rect = CGRect(x: 0, y: 0, width: 100, height: 40)
        #expect(UIShape.capsule._resolved(in: rect).boundingRect == rect)
        let circle = UIShape.circle._resolved(in: rect)
        #expect(circle.boundingRect.width == 40)
        let inset = UIShape.rect(cornerRadius: 10).inset(by: 5)._resolved(in: rect)
        #expect(inset.boundingRect == rect.insetBy(dx: 5, dy: 5))
        #expect(UIShape.rect == UIShape.rect)
        #expect(UIShape.capsule != UIShape.circle)
    }

    // MARK: Tint dimming

    @Test func viewsBelowADimmingViewDimTheirTint() {
        let w = window()
        let below = UIButton(type: .system)
        w.addSubview(below)
        #expect(below.tintAdjustmentMode == .normal)
        let dimming = _DimmingView(frame: w.bounds)
        w.addSubview(dimming)
        #expect(below.tintAdjustmentMode == .dimmed)
        var white: CGFloat = 0, sat: CGFloat = 1, hue: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        below.tintColor.getHue(&hue, saturation: &sat, brightness: &b, alpha: &a)
        #expect(sat < 0.01)
        _ = white
        dimming.removeFromSuperview()
        #expect(below.tintAdjustmentMode == .normal)
        // An explicit mode wins.
        below.tintAdjustmentMode = .dimmed
        #expect(below.tintAdjustmentMode == .dimmed)
    }

    // MARK: Property updates and invalidation

    @Test func updatePropertiesRunsBeforeLayoutAndOnObservedChanges() async throws {
        let view = InvalidatingView(frame: CGRect(x: 0, y: 0, width: 10, height: 10))
        let model = CounterModel()
        view.model = model
        view.layoutIfNeeded()
        #expect(view.updates == 1)
        #expect(view.seen == 0)
        view.setNeedsUpdateProperties()
        view.updatePropertiesIfNeeded()
        #expect(view.updates == 2)
        model.count = 5
        // The update comes through the main queue, in two turns.
        for _ in 0..<500 where view.updates < 3 { try await Task.sleep(for: .milliseconds(10)) }
        #expect(view.updates == 3)
        #expect(view.seen == 5)
    }

    @Test func invalidatingInvalidatesOnChange() {
        let view = InvalidatingView(frame: CGRect(x: 0, y: 0, width: 10, height: 10))
        view.layoutIfNeeded()
        #expect(!view.layer.needsLayout())
        view.spacing = 0
        #expect(!view.layer.needsLayout())
        view.spacing = 4
        #expect(view.layer.needsLayout())
        #expect(view.spacing == 4)
        view.layoutIfNeeded()
        view.tint = 2
        #expect(view.layer.needsLayout())
    }

    // MARK: Layout regions and guides

    @Test func layoutRegionsGiveInsetsAndGuides() {
        let w = window()
        let view = UIView(frame: w.bounds)
        w.addSubview(view)
        view.layoutMargins = UIEdgeInsets(top: 1, left: 2, bottom: 3, right: 4)
        #expect(view.edgeInsets(for: .margins()) == view.layoutMargins)
        #expect(view.edgeInsets(for: .safeArea()) == view.safeAreaInsets)
        let bar = view.edgeInsets(for: .bar(onEdge: UIRectEdge.top, extent: 44))
        #expect(bar.top == 0)
        #expect(bar.bottom == view.bounds.height - view.safeAreaInsets.top - 44)
        #expect(view.layoutGuide(for: .safeArea()) === view.safeAreaLayoutGuide)
        let guide = view.layoutGuide(for: .bar(onEdge: NSDirectionalRectEdge.top, extent: 44))
        #expect(view.layoutGuide(for: .bar(onEdge: NSDirectionalRectEdge.top, extent: 44)) === guide)
        view.layoutIfNeeded()
        #expect(abs(guide.layoutFrame.height - (view.safeAreaInsets.top + 44)) < 0.5)
        #expect(view.reservedRegions(kind: .division).isEmpty)
        #expect(UIView.ReservedRegion.Kind.division != .occlusion)
    }

    @Test func trackingGuideSwapsConstraintsNearEdges() {
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 300, height: 300))
        let guide = UITrackingLayoutGuide()
        view.addLayoutGuide(guide)
        let height = guide.heightAnchor.constraint(equalToConstant: 50)
        NSLayoutConstraint.activate([
            guide.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            guide.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            guide.bottomAnchor.constraint(equalTo: view.bottomAnchor), height,
        ])
        let box = UIView()
        box.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(box)
        let near = box.widthAnchor.constraint(equalToConstant: 10)
        let away = box.widthAnchor.constraint(equalToConstant: 20)
        guide.setConstraints([near], activeWhenNearEdge: .bottom)
        guide.setConstraints([away], activeWhenAwayFrom: .bottom)
        view.layoutIfNeeded()
        #expect(near.isActive && !away.isActive)
        #expect(guide.constraints(activeWhenNearEdge: .bottom).count == 1)
        guide.removeAllTrackedConstraints()
        #expect(!near.isActive && !away.isActive)
        #expect(guide.constraints(activeWhenAwayFrom: .bottom).isEmpty)
    }

    @Test func viewConfigurationStateStoresValues() {
        var state = UIViewConfigurationState(traitCollection: UITraitCollection())
        state.isSelected = true
        let key = UIConfigurationStateCustomKey("tag")
        state[key] = 3
        #expect(state[key] == AnyHashable(3))
        #expect(state.description.contains("selected"))
        #expect(state != UIViewConfigurationState(traitCollection: UITraitCollection()))
    }

    // MARK: Motion effects

    @Test func interpolatingEffectsMapTheViewerOffset() {
        let effect = UIInterpolatingMotionEffect(keyPath: "center.x", type: .tiltAlongHorizontalAxis)
        effect.minimumRelativeValue = -10
        effect.maximumRelativeValue = 10
        #expect(effect.keyPathsAndRelativeValues(forViewerOffset: UIOffset(horizontal: 1, vertical: 0))?["center.x"] as? CGFloat == 10)
        #expect(effect.keyPathsAndRelativeValues(forViewerOffset: UIOffset(horizontal: 0, vertical: 1))?["center.x"] as? CGFloat == 0)
        let group = UIMotionEffectGroup()
        let vertical = UIInterpolatingMotionEffect(keyPath: "center.y", type: .tiltAlongVerticalAxis)
        vertical.minimumRelativeValue = CGPoint(x: 0, y: -4)
        vertical.maximumRelativeValue = CGPoint(x: 0, y: 4)
        group.motionEffects = [effect, vertical]
        let values = group.keyPathsAndRelativeValues(forViewerOffset: UIOffset(horizontal: -1, vertical: 1))
        #expect(values?["center.x"] as? CGFloat == -10)
        #expect(values?["center.y"] as? CGPoint == CGPoint(x: 0, y: 4))
    }

    @Test func motionEffectsOffsetThePresentationNotTheModel() throws {
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 20, height: 20))
        let effect = UIInterpolatingMotionEffect(keyPath: "center.x", type: .tiltAlongHorizontalAxis)
        effect.minimumRelativeValue = -10
        effect.maximumRelativeValue = 10
        let before = try #require(view.layer._renderNode(at: CACurrentMediaTime())).transform.m[12]
        view.addMotionEffect(effect)
        #expect(view.motionEffects.count == 1)
        _MotionEffects.apply(viewerOffset: UIOffset(horizontal: 1, vertical: 0))
        #expect(view.layer._motionOffsets?["position.x"] as? CGFloat == 10)
        #expect(view.center.x == 10)
        let node = try #require(view.layer._renderNode(at: CACurrentMediaTime()))
        #expect(abs(node.transform.m[12] - before - 10) < 0.01)
        view.removeMotionEffect(effect)
        #expect(view.layer._motionOffsets == nil)
        _MotionEffects.apply(viewerOffset: .zero)
    }

    @Test func accelerometerRunsForShakesAndFasterForEffects() {
        // Without an application object the app counts as active.
        let savedApp = UIApplication._shared
        UIApplication._shared = nil
        defer { UIApplication._shared = savedApp }
        let sensors = SimulatedMotionSensors()
        _Accelerometer.override = sensors
        _Accelerometer.windowBecameKey()
        #expect(sensors.isRunning)
        #expect(sensors.interval == _Accelerometer.shakeInterval)
        let view = UIView()
        let effect = UIInterpolatingMotionEffect(keyPath: "alpha", type: .tiltAlongVerticalAxis)
        effect.minimumRelativeValue = 0
        effect.maximumRelativeValue = 0.5
        view.addMotionEffect(effect)
        // Off screen, the effect doesn't need the faster rate.
        #expect(sensors.interval == _Accelerometer.shakeInterval)
        let w = window()
        w.addSubview(view)
        #expect(sensors.interval == _Accelerometer.effectsInterval)
        view.removeFromSuperview()
        #expect(sensors.interval == _Accelerometer.shakeInterval)
        w.addSubview(view)
        #expect(sensors.interval == _Accelerometer.effectsInterval)
        // Upright, then the right edge tipped down: the viewer offset moves right.
        sensors.send(AccelerometerSample(x: 0, y: 9.8, z: 0.5, timestamp: 1))
        sensors.send(AccelerometerSample(x: -3, y: 9.3, z: 0.5, timestamp: 1.02))
        #expect(_MotionEffects.viewerOffset.horizontal > 0.5)
        view.motionEffects = []
        #expect(sensors.interval == _Accelerometer.shakeInterval)
        _Accelerometer._reset()
        _Accelerometer.override = nil
        #expect(!sensors.isRunning)
    }

    // MARK: Shake

    @Test func shakesReachTheFirstResponder() {
        let w = window()
        let responder = ShakeResponder()
        w.addSubview(responder)
        #expect(responder.becomeFirstResponder())
        let detector = _ShakeDetector.shared
        detector.reset()
        var t = 0.0
        func send(_ x: Float) {
            t += 0.05
            detector.sample(AccelerometerSample(x: x, y: 9.8, z: 0, timestamp: t))
        }
        for _ in 0..<5 { send(0) }
        send(25); send(-25); send(25)
        #expect(responder.events == ["began true"])
        for _ in 0..<15 { send(0) }
        #expect(responder.events == ["began true", "ended true"])
        _ = responder.resignFirstResponder()
    }

    @Test func shakeToUndoOffersTheLastAction() {
        let manager = UndoManager()
        let target = UndoTarget()
        manager.beginUndoGrouping()
        target.value = 1
        manager.registerUndo(withTarget: target) { $0.value = 0 }
        manager.setActionName("Typing")
        manager.endUndoGrouping()
        let alert = _ShakeToEdit.alert(for: manager)
        #expect(alert.title == "Undo Typing")
        #expect(alert.actions.map(\.title) == ["Cancel", "Undo"])
    }

    // MARK: Undo manager

    @Test func undoManagerUndoesAndRedoesGroups() {
        let manager = UndoManager()
        manager.groupsByEvent = false
        let target = UndoTarget()
        func set(_ value: Int) {
            let old = target.value
            target.value = value
            manager.registerUndo(withTarget: target) { t in
                MainActor.assumeIsolated { _ = t }
                let current = t.value
                t.value = old
                manager.registerUndo(withTarget: t) { $0.value = current }
            }
        }
        manager.beginUndoGrouping(); set(1); manager.setActionName("One"); manager.endUndoGrouping()
        manager.beginUndoGrouping(); set(2); set(3); manager.endUndoGrouping()
        #expect(manager.canUndo && !manager.canRedo)
        #expect(manager.undoCount == 2)
        manager.undo()
        #expect(target.value == 1)
        #expect(manager.canRedo)
        #expect(manager.undoActionName == "One")
        #expect(manager.undoMenuItemTitle == "Undo One")
        manager.undo()
        #expect(target.value == 0)
        manager.redo()
        #expect(target.value == 1)
        manager.removeAllActions(withTarget: target)
        #expect(!manager.canUndo && !manager.canRedo)
        manager.levelsOfUndo = 1
        manager.disableUndoRegistration()
        manager.beginUndoGrouping(); set(5); manager.endUndoGrouping()
        #expect(!manager.canUndo)
        manager.enableUndoRegistration()
        #expect(manager.isUndoRegistrationEnabled)
    }

    @Test func windowsHaveUndoManagers() {
        let w = window()
        let view = UIView()
        w.addSubview(view)
        #expect(view.undoManager != nil)
        #expect(view.undoManager === w.undoManager)
        #expect(window().undoManager !== w.undoManager)
    }

    // MARK: Remote control

    @Test func mediaKeysBecomeRemoteControlEvents() {
        let w = window()
        let responder = ShakeResponder()
        w.addSubview(responder)
        _ = responder.becomeFirstResponder()
        let key = PlatformKey(code: 85, isDown: true, characters: "", modifiers: 0, timestamp: 1)
        #expect(!_RemoteControl.handle(key))
        UIApplication().beginReceivingRemoteControlEvents()
        #expect(_RemoteControl.handle(key))
        #expect(_RemoteControl.handle(PlatformKey(code: 90, isDown: false, characters: "", modifiers: 0, timestamp: 2)))
        #expect(responder.events == ["remote \(UIEvent.EventSubtype.remoteControlTogglePlayPause.rawValue)",
                                     "remote \(UIEvent.EventSubtype.remoteControlEndSeekingForward.rawValue)"])
        #expect(!_RemoteControl.handle(PlatformKey(code: 29, isDown: true, characters: "a", modifiers: 0, timestamp: 3)))
        UIApplication().endReceivingRemoteControlEvents()
        _ = responder.resignFirstResponder()
    }

    // MARK: Windows

    @Test func windowsPostKeyAndVisibilityNotifications() {
        let saved = UIApplication._shared
        let app = UIApplication()
        UIApplication._shared = app
        defer { UIApplication._shared = saved }
        var names: [String] = []
        let center = NotificationCenter.default
        let tokens = [UIWindow.didBecomeKeyNotification, UIWindow.didResignKeyNotification, UIWindow.didBecomeVisibleNotification,
                      UIWindow.didBecomeHiddenNotification].map { name in
            center.addObserver(forName: name, object: nil, queue: nil) { names.append($0.name.rawValue) }
        }
        defer { tokens.forEach(center.removeObserver) }
        let a = UIWindow(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        let b = UIWindow(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        b.windowLevel = .alert
        a.makeKeyAndVisible()
        b.makeKeyAndVisible()
        #expect(b.isKeyWindow && !a.isKeyWindow)
        #expect(app.windows.last === b)
        b.isHidden = true
        #expect(a.isKeyWindow)
        #expect(names == ["UIWindowDidBecomeKeyNotification", "UIWindowDidBecomeVisibleNotification",
                          "UIWindowDidResignKeyNotification", "UIWindowDidBecomeKeyNotification",
                          "UIWindowDidBecomeVisibleNotification", "UIWindowDidBecomeHiddenNotification",
                          "UIWindowDidResignKeyNotification", "UIWindowDidBecomeKeyNotification"])
        let message = UIWindow.DidBecomeKeyMessage.makeMessage(Notification(name: UIWindow.didBecomeKeyNotification, object: a))
        #expect(message?.window === a)
        #expect(UIWindow.DidBecomeKeyMessage.makeNotification(UIWindow.DidBecomeKeyMessage(window: b)).object as? UIWindow === b)
        #expect(UIWindow.Level.normal < .statusBar && UIWindow.Level.alert - 1 == UIWindow.Level(1999))
    }

    @Test func windowsConvertThroughTheScreen() {
        let a = UIWindow(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        let b = UIWindow(frame: CGRect(x: 50, y: 20, width: 100, height: 100))
        #expect(b.convert(CGPoint(x: 10, y: 10), to: a) == CGPoint(x: 60, y: 30))
        #expect(b.convert(CGPoint(x: 60, y: 30), from: a) == CGPoint(x: 10, y: 10))
        #expect(b.convert(CGRect(x: 0, y: 0, width: 5, height: 5), to: nil as UIWindow?).origin == CGPoint(x: 50, y: 20))
        b.canResizeToFitContent = true
        #expect(b.canResizeToFitContent)
    }

    @Test func aspectFitGuideKeepsItsRatio() {
        let w = window(CGSize(width: 400, height: 800))
        let guide = w.safeAreaAspectFitLayoutGuide
        guide.aspectRatio = 2
        w.layoutIfNeeded()
        let frame = guide.layoutFrame
        #expect(abs(frame.width - w.safeAreaLayoutGuide.layoutFrame.width) < 1)
        #expect(abs(frame.width / max(frame.height, 1) - 2) < 0.02)
    }

    // MARK: Responder

    @Test func responderMembersAndKeyboardMessages() {
        let responder = UIResponder()
        #expect(!responder.canPerformAction("captureTextFromCamera:", withSender: nil))
        responder.captureTextFromCamera(nil)
        #expect(responder.inputAssistantItem === responder.inputAssistantItem)
        #expect(responder.inputAccessoryView == nil && responder.textInputMode == nil)
        responder.pasteConfiguration = UIPasteConfiguration()
        #expect(responder.pasteConfiguration != nil)
        UIResponder.clearTextInputContextIdentifier("chat")
        let message = UIResponder.KeyboardWillShowMessage(beginFrame: .zero, endFrame: CGRect(x: 0, y: 500, width: 400, height: 300),
                                                         animationDuration: 0.25, animationCurve: .easeOut, isLocal: true, screen: .main)
        let note = UIResponder.KeyboardWillShowMessage.makeNotification(message)
        #expect(note.name == UIResponder.keyboardWillShowNotification)
        let back = UIResponder.KeyboardWillShowMessage.makeMessage(note)
        #expect(back?.endFrame == message.endFrame && back?.animationCurve == .easeOut)
        #expect(UIResponder.KeyboardDidHideMessage.makeMessage(note) == nil)
        let action = UIAction.captureTextFromCamera(responder: UITextField(), identifier: nil)
        #expect(action.attributes.contains(.disabled))
    }

    // MARK: Hover

    @Test func hoverDrivesRecognizersStylesAndToolTips() {
        let w = window()
        let view = UIView(frame: CGRect(x: 100, y: 100, width: 100, height: 50))
        w.addSubview(view)
        var states: [UIGestureRecognizer.State] = []
        let hover = UIHoverGestureRecognizer { states.append($0.state) }
        view.addGestureRecognizer(hover)
        view.hoverStyle = UIHoverStyle(effect: .highlight, shape: .capsule)
        let tips = UIToolTipInteraction(defaultToolTip: "Hello")
        view.addInteraction(tips)
        let router = _HoverRouter.shared
        router.handle(PlatformHover(phase: .entered, x: 120, y: 120, timestamp: 1), windows: [w], scale: 1)
        router.handle(PlatformHover(phase: .moved, x: 130, y: 120, timestamp: 1.1), windows: [w], scale: 1)
        #expect(states == [.began, .changed])
        #expect(hover.location(in: view) == CGPoint(x: 30, y: 20))
        #expect(view.layer.sublayers?.contains { $0.name == _HoverEffects.highlightName } == true)
        router.showToolTip()
        #expect(router.toolTipView?.text == "Hello")
        #expect(router.toolTipView?.superview === w)
        router.handle(PlatformHover(phase: .exited, x: 130, y: 120, timestamp: 1.2), windows: [w], scale: 1)
        #expect(states == [.began, .changed, .ended])
        #expect(hover.state == .possible)
        #expect(view.layer.sublayers?.contains { $0.name == _HoverEffects.highlightName } != true)
        #expect(router.toolTipView == nil)
    }

    @Test func toolTipShowsAfterThePointerRests() async throws {
        let w = window()
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        w.addSubview(view)
        view.addInteraction(UIToolTipInteraction(defaultToolTip: "Rest"))
        let router = _HoverRouter.shared
        router.handle(PlatformHover(phase: .moved, x: 10, y: 10, timestamp: 1), windows: [w], scale: 1)
        #expect(router.hasPendingToolTip)
        #expect(router.toolTipView == nil)
        // The delay runs on the main queue (Timer doesn't fire on Android's looper).
        try await Task.sleep(for: .seconds(_HoverRouter.toolTipDelay + 0.4))
        #expect(router.toolTipView?.text == "Rest")
        #expect(!router.hasPendingToolTip)
        router.handle(PlatformHover(phase: .exited, x: 10, y: 10, timestamp: 2), windows: [w], scale: 1)
        #expect(router.toolTipView == nil)
    }

    @Test func liftEffectAndPointerStyles() {
        let w = window()
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        w.addSubview(view)
        view.hoverStyle = UIHoverStyle(effect: .lift)
        let delegate = PointerDelegate()
        view.addInteraction(UIPointerInteraction(delegate: delegate))
        let icons = RecordingIcons()
        let router = _HoverRouter.shared
        router.pointerIconOverride = icons
        router.handle(PlatformHover(phase: .moved, x: 10, y: 10, timestamp: 1), windows: [w], scale: 1)
        #expect(view.layer._motionOffsets?["transform.scale"] != nil)
        #expect(delegate.entered == 1)
        #expect(icons.icons == [.text])
        router.handle(PlatformHover(phase: .exited, x: 10, y: 10, timestamp: 2), windows: [w], scale: 1)
        #expect(view.layer._motionOffsets == nil)
        #expect(icons.icons == [.text, .arrow])
        #expect(UIPointerStyle.hidden()._icon == .hidden)
        #expect(UIPointerShape.defaultCornerRadius == 8)
        if case .path = UIPointerAccessory.arrow(.top).shape {} else { Issue.record("arrow isn't a path") }
        #expect(!UIPointerLockState().isLocked)
    }

    @Test func toolTipDelegateAndControlToolTips() {
        let control = UIButton(type: .system)
        #expect(control.toolTipInteraction == nil)
        control.toolTip = "Save"
        #expect(control.toolTipInteraction?.defaultToolTip == "Save")
        #expect(control.interactions.contains { $0 === control.toolTipInteraction })
        let interaction = UIToolTipInteraction()
        let delegate = TipDelegate()
        interaction.delegate = delegate
        #expect(interaction._configuration(at: CGPoint(x: 7, y: 0))?.toolTip == "At 7")
        interaction.isEnabled = false
        #expect(interaction._configuration(at: .zero) == nil)
        control.isSymbolAnimationEnabled = true
        #expect(control.isSymbolAnimationEnabled)
    }

    // MARK: Pencil, stylus and hinge

    @Test func pencilAndHingeAreUnsupported() {
        #expect(!UIPencilInteraction.prefersPencilOnlyDrawing)
        #expect(UIPencilInteraction.preferredTapAction == .ignore)
        #expect(UIPencilInteraction.preferredSqueezeAction == .ignore)
        let view = UIView()
        let pencil = UIPencilInteraction()
        view.addInteraction(pencil)
        #expect(pencil.view === view)
        #expect(UIHinge().status == .unknown)
        var calls = 0
        let hinge = UIHingeInteraction { _, _ in calls += 1 }
        view.addInteraction(hinge)
        #expect(hinge.view === view && calls == 0)
        #expect(UIPencilHoverPose().altitudeAngle == .pi / 2)
    }

    @Test func stylusTouchesCarryTiltAndOrientation() {
        let w = window()
        var touch = PlatformTouch(id: 90_001, phase: .began, x: 10, y: 10, timestamp: 1, pressure: 0.5, majorRadius: 1, tool: .stylus)
        touch.tilt = .pi / 6
        touch.orientation = .pi / 2
        var seen: UITouch?
        _TouchRouter.shared.handle([touch], windows: [w], scale: 1) { seen = $0.allTouches?.first { $0.type == .pencil } }
        let t = seen!
        #expect(t.type == .pencil)
        #expect(abs(t.altitudeAngle - .pi / 3) < 0.001)
        #expect(abs(t.azimuthAngle(in: nil)) < 0.001)
        #expect(abs(t.azimuthUnitVector(in: nil).dx - 1) < 0.001)
        #expect(t.force == 0.5)
        touch.phase = .ended
        _TouchRouter.shared.handle([touch], windows: [w], scale: 1) { _ in }
    }

    @Test func anOverrideThatCallsSuperDrawStillDraws() throws {
        final class Filled: UIView {
            var color = UIColor.red
            override func draw(_ rect: CGRect) {
                super.draw(rect)
                color.setFill()
                UIBezierPath(rect: rect).fill()
            }
        }
        final class Plain: UIView {}
        let w = window()
        // The first view of the class draws only transparent pixels: the class still counts as drawing.
        let clear = Filled(frame: CGRect(x: 0, y: 30, width: 20, height: 20))
        clear.color = .clear
        let filled = Filled(frame: CGRect(x: 0, y: 0, width: 20, height: 20))
        let again = Filled(frame: CGRect(x: 30, y: 0, width: 20, height: 20))
        let plain = Plain(frame: CGRect(x: 60, y: 0, width: 20, height: 20))
        [clear, filled, again, plain].forEach { w.addSubview($0); $0.layer.displayIfNeeded() }
        // As on iOS, calling UIView's draw(_:) first doesn't stop the override's own drawing.
        #expect(filled.layer.contents != nil && again.layer.contents != nil)
        #expect(plain.layer.contents == nil)
        let image = try #require(filled.layer.contents as? CGImage)
        #expect(pixel(image, image.width / 2, image.height / 2).0 > 200)
    }

    @Test func aClassThatHasDrawnKeepsDrawingWhenOneOfItsViewsDrawsNothing() {
        // An override that calls UIView's draw(_:) and draws only sometimes (an image it may not have yet): once a
        // view of the class has drawn, one that draws nothing doesn't stop the class's views from drawing.
        final class Sometimes: UIView {
            var fills = true
            override func draw(_ rect: CGRect) {
                super.draw(rect)
                guard fills else { return }
                UIColor.red.setFill()
                UIBezierPath(rect: rect).fill()
            }
        }
        let w = window()
        let first = Sometimes(frame: CGRect(x: 0, y: 0, width: 20, height: 20))
        let empty = Sometimes(frame: CGRect(x: 30, y: 0, width: 20, height: 20))
        empty.fills = false
        let later = Sometimes(frame: CGRect(x: 60, y: 0, width: 20, height: 20))
        for v in [first, empty, later] {
            w.addSubview(v)
            v.layer.displayIfNeeded()
        }
        #expect(first.layer.contents != nil)
        #expect(later.layer.contents != nil)
        empty.fills = true
        empty.setNeedsDisplay()
        empty.layer.displayIfNeeded()
        #expect(empty.layer.contents != nil)
    }

    @Test func aViewThatChangesItselfWhileDrawingDrawsOnce() {
        // A label that swaps its text in drawText(in:) and back, as views that draw their text twice do: on iOS
        // the setNeedsDisplay that causes is ignored, so the display pass ends.
        final class TwiceDrawn: UILabel {
            var draws = 0
            override func drawText(in rect: CGRect) {
                draws += 1
                let original = text
                text = "other"
                super.drawText(in: rect)
                text = original
            }
        }
        let w = window()
        let label = TwiceDrawn(frame: CGRect(x: 0, y: 0, width: 80, height: 20))
        label.text = "text"
        w.addSubview(label)
        CATransaction.flush()
        #expect(label.draws == 1)
        #expect(!label.layer.needsDisplay())
        // Asked again after the pass, it draws again.
        label.text = "new"
        CATransaction.flush()
        #expect(label.draws == 2)
    }

    @Test func aWindowThatPassesTouchesThroughLetsTheOneBehindHaveThem() {
        final class PassThroughWindow: UIWindow {
            let button = UIView(frame: CGRect(x: 0, y: 0, width: 40, height: 40))
            override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
                button.frame.contains(point) ? super.hitTest(point, with: event) : nil
            }
        }
        let back = window()
        let content = UIView(frame: back.bounds)
        back.addSubview(content)
        let overlay = PassThroughWindow(frame: back.frame)
        overlay.isHidden = false
        overlay.addSubview(overlay.button)
        func target(_ x: Float, _ y: Float, _ id: Int) -> UIView? {
            var seen: UIView?
            let began = PlatformTouch(id: id, phase: .began, x: x, y: y, timestamp: 1)
            _TouchRouter.shared.handle([began], windows: [back, overlay], scale: 1) { seen = $0.allTouches?.first?.view }
            var ended = began
            ended.phase = .ended
            _TouchRouter.shared.handle([ended], windows: [back, overlay], scale: 1) { _ in }
            return seen
        }
        // As on iOS: the overlay's own button gets its touches, and everything else reaches the window behind.
        #expect(target(10, 10, 90_101) === overlay.button)
        #expect(target(200, 400, 90_102) === content)
    }

    // MARK: Scroll edge effects

    @Test func edgeElementContainersFadeContentScrolledUnderThem() {
        let w = window()
        let scroll = UIScrollView(frame: w.bounds)
        scroll.contentSize = CGSize(width: 400, height: 3000)
        w.addSubview(scroll)
        let bar = UIView(frame: CGRect(x: 0, y: 740, width: 400, height: 60))
        w.addSubview(bar)
        let container = UIScrollEdgeElementContainerInteraction()
        container.scrollView = scroll
        container.edge = .bottom
        bar.addInteraction(container)
        func effectLayer() -> CAGradientLayer? { scroll.layer.sublayers?.compactMap { $0 as? CAGradientLayer }.first { $0.name?.hasPrefix(_ScrollEdgeEffects.layerName) == true } }
        let layer = effectLayer()
        #expect(layer != nil)
        #expect(abs((layer?.frame.height ?? 0) - (60 + _ScrollEdgeEffects.fadeLength)) < 0.5)
        scroll.contentOffset = CGPoint(x: 0, y: 3000 - 800)
        #expect(effectLayer() == nil)
        scroll.contentOffset = .zero
        scroll.bottomEdgeEffect.isHidden = true
        #expect(effectLayer() == nil)
        scroll.bottomEdgeEffect.isHidden = false
        scroll.bottomEdgeEffect.style = .hard
        #expect(effectLayer()?.colors?.count == 3)
        #expect(scroll.topEdgeEffect !== scroll.bottomEdgeEffect)
        #expect(scroll.topEdgeEffect.style === UIScrollEdgeEffect.Style.automatic)
        #expect(!scroll.directionalPressGestureRecognizer.isEnabled)
        bar.removeInteraction(container)
        #expect(effectLayer() == nil)
        #expect(!_ScrollEdgeEffects.layered.contains(ObjectIdentifier(scroll)))
    }

    @Test func scrollViewsWithoutContainersSkipEdgeEffects() {
        let w = window()
        let scroll = UIScrollView(frame: w.bounds)
        scroll.contentSize = CGSize(width: 400, height: 3000)
        w.addSubview(scroll)
        let marker = CALayer()
        marker.name = _ScrollEdgeEffects.layerName + ".stale"
        scroll.layer.addSublayer(marker)
        // Scrolling a scroll view that no container names leaves its layers alone (and doesn't scan them).
        scroll.contentOffset = CGPoint(x: 0, y: 100)
        #expect(marker.superlayer === scroll.layer)
        #expect(!_ScrollEdgeEffects.layered.contains(ObjectIdentifier(scroll)))
    }

    @Test func backgroundExtensionPlacesContentInTheSafeArea() {
        let ext = UIBackgroundExtensionView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        let content = UIView()
        content.backgroundColor = .red
        ext.contentView = content
        ext.layoutIfNeeded()
        #expect(content.superview === ext)
        #expect(content.frame == ext.bounds.inset(by: ext.safeAreaInsets))
        ext.automaticallyPlacesContentView = false
        #expect(!ext.automaticallyPlacesContentView)
    }

    // MARK: Colors, fonts, images

    @Test func colorsCarryExposureProminenceAndNames() {
        let hdr = UIColor(red: 1, green: 0, blue: 0, alpha: 1, exposure: 1)
        #expect(hdr.linearExposure == 2)
        #expect(hdr.standardDynamicRange.linearExposure == 1)
        #expect(hdr.applyingContentHeadroom(1.5).linearExposure == 1.5)
        #expect(UIColor.red.withProminence(.secondary).prominence == .secondary)
        #expect(UIColor.red.prominence == .primary)
        #expect(UIColor.black.accessibilityName == "black")
        #expect(UIColor(red: 0, green: 0, blue: 1, alpha: 1).accessibilityName.hasSuffix("blue"))
        #expect(UIColor(white: 0.5, alpha: 1).accessibilityName == "gray")
        let ci = UIColor.green.ciColor
        var g: CGFloat = 0
        UIColor(ciColor: ci).getRed(nil, green: &g, blue: nil, alpha: nil)
        #expect(g == 1)
        let bitmap = Bitmap(width: 2, height: 1, pixels: [255, 0, 0, 255, 0, 0, 255, 255])
        var r: CGFloat = 0, b: CGFloat = 0
        UIColor(patternImage: UIImage(cgImage: CGImage(bitmap: bitmap))).getRed(&r, green: nil, blue: &b, alpha: nil)
        #expect(abs(r - 0.5) < 0.01 && abs(b - 0.5) < 0.01)
    }

    @Test func colorsAndDataComeFromAssetCatalogs() throws {
        let dir = NSTemporaryDirectory() + "uikit-assets-\(UUID().uuidString)"
        let fm = FileManager.default
        try fm.createDirectory(atPath: dir + "/Assets.xcassets/Brand.colorset", withIntermediateDirectories: true)
        try fm.createDirectory(atPath: dir + "/Assets.xcassets/Info.dataset", withIntermediateDirectories: true)
        defer { try? fm.removeItem(atPath: dir) }
        let colorJSON = """
        {"colors":[{"idiom":"universal","color":{"color-space":"srgb","components":{"red":"0xFF","green":"128","blue":"0.000","alpha":"1.000"}}},
        {"idiom":"universal","appearances":[{"appearance":"luminosity","value":"dark"}],"color":{"color-space":"srgb","components":{"red":"0","green":"0","blue":"1.0","alpha":"1"}}}]}
        """
        try colorJSON.write(toFile: dir + "/Assets.xcassets/Brand.colorset/Contents.json", atomically: true, encoding: .utf8)
        try #"{"data":[{"idiom":"universal","filename":"info.json","universal-type-identifier":"public.json"}]}"#
            .write(toFile: dir + "/Assets.xcassets/Info.dataset/Contents.json", atomically: true, encoding: .utf8)
        try "{\"a\":1}".write(toFile: dir + "/Assets.xcassets/Info.dataset/info.json", atomically: true, encoding: .utf8)
        try "plain".write(toFile: dir + "/notes.txt", atomically: true, encoding: .utf8)
        platform.assetDirectory = dir
        _ColorAssets.cache = [:]
        let brand = try #require(UIColor(named: "Brand"))
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0
        brand.resolvedColor(with: UITraitCollection(userInterfaceStyle: .light)).getRed(&r, green: &g, blue: &b, alpha: nil)
        #expect(r == 1 && abs(g - 128.0 / 255) < 0.001 && b == 0)
        brand.resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark)).getRed(&r, green: &g, blue: &b, alpha: nil)
        #expect(b == 1 && r == 0)
        #expect(UIColor(named: "Missing") == nil)
        UIColor(resource: ColorResource(name: "Brand", bundle: .main)).resolvedColor(with: UITraitCollection(userInterfaceStyle: .light)).getRed(&r, green: nil, blue: nil, alpha: nil)
        #expect(r == 1)
        let asset = try #require(NSDataAsset(name: "Info"))
        #expect(asset.data == Data("{\"a\":1}".utf8))
        #expect(asset.typeIdentifier == "public.json")
        #expect(NSDataAsset(name: "notes.txt")?.typeIdentifier == "public.plain-text")
        #expect(NSDataAsset(name: "nothing") == nil)
        #expect(UIImage(resource: ImageResource(name: "nothing", bundle: .main)).cgImage == nil)
        platform.assetDirectory = nil
        _ColorAssets.cache = [:]
    }

    @Test func archivedColorsAndFontsDecode() throws {
        let archiver = NSKeyedArchiver(requiringSecureCoding: false)
        archiver.encode(0.25, forKey: "UIRed")
        archiver.encode(0.5, forKey: "UIGreen")
        archiver.encode(1.0, forKey: "UIBlue")
        archiver.encode("Roboto-Bold" as NSString, forKey: "UIFontName")
        archiver.encode(20.0, forKey: "UIFontPointSize")
        archiver.encode(UIEdgeInsets(top: 1, left: 2, bottom: 3, right: 4), forKey: "insets")
        archiver.finishEncoding()
        let unarchiver = try NSKeyedUnarchiver(forReadingFrom: archiver.encodedData)
        let color = try #require(UIColor(coder: unarchiver))
        var g: CGFloat = 0
        color.getRed(nil, green: &g, blue: nil, alpha: nil)
        #expect(g == 0.5)
        let font = try #require(UIFont(coder: unarchiver))
        #expect(font.pointSize == 20)
        #expect(unarchiver.decodeUIEdgeInsets(forKey: "insets") == UIEdgeInsets(top: 1, left: 2, bottom: 3, right: 4))
        #expect(UIColor(coder: NSCoder()) == nil)
    }

    @Test func imagesFromCoreImageAndRendererData() {
        // (Core Image can't be imported next to Swift Testing here, so CIImage(image:) is reached through UIKit.)
        let bitmap = Bitmap(width: 1, height: 1, pixels: [0, 0, 255, 255])
        let image = UIImage(cgImage: CGImage(bitmap: bitmap))
        #expect(image.ciImage == nil)
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4))
        let png = renderer.pngData { ctx in UIColor.red.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: 4, height: 4)) }
        #expect(png.starts(with: [0x89, 0x50, 0x4E, 0x47]))
        // No JPEG encoder headless: empty.
        #expect(renderer.jpegData(withCompressionQuality: 0.8) { _ in }.isEmpty)
        let boundsRenderer = UIGraphicsImageRenderer(bounds: CGRect(x: 10, y: 10, width: 6, height: 3))
        // The bitmap is whole pixels at the screen's scale (2.625 headless), so the size is within a pixel.
        let size = boundsRenderer.image { _ in }.size
        let pixel = 1 / UIScreen.main.scale
        #expect(abs(size.width - 6) < pixel && abs(size.height - 3) < pixel)
    }

    @Test func nibsAreUnsupportedAndLog() {
        let nib = UINib(nibName: "Cell", bundle: nil)
        platform.logs = []
        #expect(nib.instantiate(withOwner: nil).isEmpty)
        #expect(Bundle.main.loadNibNamed("Cell", owner: nil) == nil)
        #expect(platform.logs.count == 2)
        let transition = UISymbolContentTransition(.replace)
        #expect(transition.options == .default)
    }

    // MARK: Value types

    @Test func coderStringsRoundTrip() {
        #expect(NSCoder.string(for: CGPoint(x: 1, y: 2.5)) == "{1, 2.5}")
        #expect(NSCoder.string(for: CGRect(x: 1, y: 2, width: 3, height: 4)) == "{{1, 2}, {3, 4}}")
        #expect(NSCoder.cgRect(for: "{{1, 2}, {3, 4}}") == CGRect(x: 1, y: 2, width: 3, height: 4))
        #expect(NSCoder.uiEdgeInsets(for: NSCoder.string(for: UIEdgeInsets(top: 1, left: 2, bottom: 3, right: 4))) == UIEdgeInsets(top: 1, left: 2, bottom: 3, right: 4))
        let t = CGAffineTransform(a: 1, b: 2, c: 3, d: 4, tx: 5, ty: 6)
        #expect(NSCoder.cgAffineTransform(for: NSCoder.string(for: t)) == t)
        #expect(NSCoder.uiOffset(for: "{3, -4}") == UIOffset(horizontal: 3, vertical: -4))
        #expect(NSCoder.cgPoint(for: "garbage") == .zero)
    }

    @Test func valuesWrapGeometry() {
        let insets = UIEdgeInsets(top: 1, left: 2, bottom: 3, right: 4)
        #expect(NSValue(uiEdgeInsets: insets).uiEdgeInsetsValue == insets)
        let d = NSDirectionalEdgeInsets(top: 1, leading: 2, bottom: 3, trailing: 4)
        #expect(NSValue(directionalEdgeInsets: d).directionalEdgeInsetsValue == d)
        #expect(NSValue(uiOffset: UIOffset(horizontal: 1, vertical: 2)).uiOffsetValue == UIOffset(horizontal: 1, vertical: 2))
        #expect(NSValue(cgVector: CGVector(dx: 3, dy: 4)).cgVectorValue == CGVector(dx: 3, dy: 4))
        let t = CGAffineTransform(a: 1, b: 2, c: 3, d: 4, tx: 5, ty: 6)
        #expect(NSValue(cgAffineTransform: t).cgAffineTransformValue == t)
        let path = NSIndexPath(row: 3, section: 1)
        #expect(path.row == 3 && path.section == 1 && path.item == 3)
        #expect(NSIndexPath(item: 2, section: 0).item == 2)
        #expect(UIOffsetEqualToOffset(UIOffset(horizontal: 1, vertical: 1), UIOffset(horizontal: 1, vertical: 1)))
        #expect(UIFloatRangeIsEqualToRange(.infinite, .infinite))
        #expect(UIMinimumKeepAliveTimeout == 600)
    }

    @Test func geometryIsCodable() throws {
        let insets = UIEdgeInsets(top: 1, left: 2, bottom: 3, right: 4)
        let data = try JSONEncoder().encode(insets)
        #expect(String(decoding: data, as: UTF8.self) == "[1,2,3,4]")
        #expect(try JSONDecoder().decode(UIEdgeInsets.self, from: data) == insets)
        let range = UIFloatRange(minimum: 1, maximum: 2)
        #expect(try JSONDecoder().decode(UIFloatRange.self, from: JSONEncoder().encode(range)) == range)
        #expect(UIFont.Weight.bold + 0.1 == UIFont.Weight(rawValue: UIFont.Weight.bold.rawValue + 0.1))
        #expect(UITouch.TouchType.stylus == .pencil)
        #expect(UIEvent.ButtonMask.button(2) == .secondary)
    }
}
}

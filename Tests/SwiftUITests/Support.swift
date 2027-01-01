import Foundation
import Testing
import UIKitPlatform
@testable import QuartzCore
@testable import SwiftUI
@testable import UIKit

/// The parent of every SwiftUI suite: SwiftUI shows its views through UIKit, which has one app, window and
/// platform per process, so these suites run one test at a time.
///
/// UIKitTests' `SharedStateTests` change the same state in the same process (SwiftPM runs every test target in
/// one), and `.serialized` doesn't order suites of different targets. So each test also holds `_SharedStateLock`,
/// which UIKit's suites take too: a UIKit test that awaits with a font scale or a platform of its own installed
/// can't change what a SwiftUI test measures or decodes with.
@Suite(.serialized, .sharedState) enum SwiftUISharedStateTests {}

/// Runs each test alone among those that use UIKit's process-wide state, in any target.
struct SharedStateTrait: SuiteTrait, TestTrait, TestScoping {
    var isRecursive: Bool { true }

    func provideScope(for test: Test, testCase: Test.Case?, performing function: @Sendable () async throws -> Void) async throws {
        guard testCase != nil else { return try await function() }
        try await _SharedStateLock.run(function)
    }
}

extension Trait where Self == SharedStateTrait {
    static var sharedState: Self { Self() }
}

/// A SwiftUI view in a hosting controller, in a window, for tests.
@MainActor final class Hosted<Content: View> {
    let window: UIWindow
    let controller: UIHostingController<Content>

    /// Shows `content` in a window of `size` on `platform`, which it installs.
    init(_ content: Content, size: CGSize = CGSize(width: 400, height: 800), platform: HeadlessPlatform = HeadlessPlatform()) {
        #expect(_SharedStateLock.isHeld, "Hosted views need the test to hold _SharedStateLock (nest it in SwiftUISharedStateTests)")
        Platforms.current = platform
        UITheme.current = .iOSCompatible
        window = UIWindow(frame: CGRect(origin: .zero, size: size))
        controller = UIHostingController(rootView: content)
        window.rootViewController = controller
        window.isHidden = false
        layout()
    }

    var view: UIView { controller.view }

    /// Applies pending updates and lays out.
    func layout() {
        controller.view.setNeedsLayout()
        controller.view.layoutIfNeeded()
    }

    /// Lets queued main-actor work run, then lays out.
    func settle() async {
        for _ in 0..<5 { await Task.yield() }
        layout()
    }

    /// Settles until `done` holds, for work that finishes off the main actor, such as loading. Gives up after
    /// `seconds`, which a loaded machine needs far less than: the caller then expects what it waited for.
    func settle(until done: () -> Bool, seconds: Double = 10) async {
        let deadline = Date().addingTimeInterval(seconds)
        while !done() && Date() < deadline {
            try? await Task.sleep(nanoseconds: 1_000_000)
            await settle()
        }
    }

    /// Runs `seconds` of animation frames, such as a push or a dismissal, then settles.
    func finishTransitions(_ seconds: Double = 1) async {
        let start = CACurrentMediaTime()
        var t = start
        while t < start + seconds {
            t += 1.0 / 60
            CADisplayLink._tick(timestamp: t, duration: 1.0 / 60)
            CALayer._advanceAnimations(to: t)
        }
        await settle()
        await settle()
    }

    /// Every label showing `text`, in window coordinates.
    func frames(of text: String) -> [CGRect] {
        labels().filter { $0.attributedText?.string == text && $0.window != nil }.map { $0.convert($0.bounds, to: window) }
    }

    func frame(of text: String) -> CGRect? { frames(of: text).first }

    func label(_ text: String) -> UILabel? { labels().first { $0.attributedText?.string == text } }

    /// The text of every label, in tree order.
    var texts: [String] { labels().compactMap { $0.attributedText?.string } }

    func labels() -> [UILabel] { all(UILabel.self) }

    func all<T: UIView>(_ type: T.Type, in root: UIView? = nil) -> [T] {
        var result: [T] = []
        func visit(_ view: UIView) {
            if let view = view as? T { result.append(view) }
            for subview in view.subviews { visit(subview) }
        }
        visit(root ?? window)
        return result
    }

    /// Frames of the shape views (colors and shapes), in window coordinates.
    func shapeFrames() -> [CGRect] {
        all(_ShapeHostView.self).filter { $0.window != nil }.map { $0.convert($0.bounds, to: window) }
    }

    private var time: TimeInterval = 2000

    private func send(_ id: Int, _ phase: TouchPhase, _ point: CGPoint) {
        let touch = PlatformTouch(id: id, phase: phase, x: Float(point.x), y: Float(point.y), timestamp: time)
        _TouchRouter.shared.handle([touch], windows: [window], scale: 1) { window.sendEvent($0) }
    }

    /// Taps the view at `point` (in window coordinates).
    func tap(_ point: CGPoint) async {
        TouchIDs.next += 1
        time += 1
        send(TouchIDs.next, .began, point)
        time += 0.08
        send(TouchIDs.next, .ended, point)
        await settle()
    }

    /// Presses at `point` without lifting, then lifts; `between` runs while the finger is down.
    func press(_ point: CGPoint, between: () -> Void) {
        TouchIDs.next += 1
        time += 1
        send(TouchIDs.next, .began, point)
        layout()
        between()
        time += 0.08
        send(TouchIDs.next, .ended, point)
        layout()
    }

    /// Presses at `from` until a drag lifts, moves to `to` and lets go, then runs the drop's animations.
    func drag(from: CGPoint, to: CGPoint) async throws {
        TouchIDs.next += 1
        let id = TouchIDs.next
        time += 1
        send(id, .began, from)
        try await Task.sleep(for: .milliseconds(650))
        for i in 1...10 {
            time += 0.02
            let f = CGFloat(i) / 10
            send(id, .moved, CGPoint(x: from.x + (to.x - from.x) * f, y: from.y + (to.y - from.y) * f))
        }
        send(id, .moved, to)
        send(id, .ended, to)
        await finishTransitions()
    }

    /// Slides a finger from `from` to `to` in ten moves a frame apart, lifts it, then runs the animations it starts.
    func swipe(from: CGPoint, to: CGPoint) async {
        TouchIDs.next += 1
        let id = TouchIDs.next
        time += 1
        send(id, .began, from)
        for i in 1...10 {
            time += 1.0 / 60
            let f = CGFloat(i) / 10
            send(id, .moved, CGPoint(x: from.x + (to.x - from.x) * f, y: from.y + (to.y - from.y) * f))
        }
        time += 1.0 / 60
        send(id, .ended, to)
        await finishTransitions()
    }

    func tap(text: String) async {
        guard let frame = frame(of: text) else { Issue.record("no \(text) on screen: \(texts)"); return }
        await tap(CGPoint(x: frame.midX, y: frame.midY))
    }
}

/// Ids for test touches, unique across tests.
@MainActor enum TouchIDs {
    static var next = 5000
}

/// A fixed-size view for layout tests: reports exactly its ideal size, or flexible when asked.
struct Box: View {
    var width: CGFloat? = 50
    var height: CGFloat? = 20
    var body: some View {
        Color.red.frame(width: width, height: height)
    }
}

extension CGRect {
    /// Rounded to tenths, so float noise doesn't fail comparisons.
    var rounded: CGRect {
        func r(_ v: CGFloat) -> CGFloat { (v * 10).rounded() / 10 }
        return CGRect(x: r(minX), y: r(minY), width: r(width), height: r(height))
    }
}
